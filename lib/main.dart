import 'dart:io';

import 'package:flutter/services.dart'
    show DeviceOrientation, SystemChrome, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app_info.dart';
import 'data/covers/artist_photo_providers.dart';
import 'data/images/anime_cover_default.dart';
import 'data/images/artwork_providers.dart';
import 'data/images/large_cover_providers.dart';
import 'data/github/token_store.dart';
import 'data/library_codec.dart';
import 'data/library_providers.dart';
import 'data/lookup/lookup_providers.dart';
import 'data/net/network_kind.dart';
import 'data/preferences/preferences_store.dart';
import 'data/repository/fixture_library_repository.dart';
import 'data/storage/app_files.dart';
import 'data/storage/connection_store.dart';
import 'data/user_agent.dart';
import 'dev/long_lists.dart';
import 'features/first_run/first_run_flow.dart';
import 'features/library/recent_changes.dart';
import 'features/settings/display_preferences.dart';
import 'features/settings/third_party_licenses.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/shell_session.dart';
import 'features/sync/sync_state.dart';
import 'features/upcoming/upcoming_checks.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  listThirdPartyLicensesOnly();
  // Phone-first and portrait only; the manifest locks Android the same way.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  lookupUserAgent = userAgentFor((await PackageInfo.fromPlatform()).version);
  runApp(
    await bootstrap(
      await appDataDirectory(),
      cacheDirectory: await appCacheDirectory(),
    ),
  );
}

/// The app with its storage in [directory]: the cached `library.json`,
/// `pending.json`, `sync.json`, `connection.json`, `preferences.json` and
/// `changes.json`;
/// and its caches (images, track lists, the IGDB token) in
/// [cacheDirectory], a `cache` subfolder of [directory] when not given.
/// The integration tests pass a temporary folder, a memory [tokenStore]
/// and a fake [api], and keep the lookups off the network with [overrides]
/// (`fakeNetworkOverrides`), of providers not overridden here.
Future<Widget> bootstrap(
  Directory directory, {
  Directory? cacheDirectory,
  TokenStore? tokenStore,
  GitHubApiFactory? api,
  List<Override> overrides = const [],
}) async {
  File file(String name) =>
      File('${directory.path}${Platform.pathSeparator}$name');
  final preferences = FilePreferencesStore(file('preferences.json'));
  final prefs = DisplayPreferences.fromJson(await preferences.load());
  final changes = FilePreferencesStore(file('changes.json'));
  final changed = RecentChanges.fromJson(await changes.load());
  final tokens = tokenStore ?? SecureTokenStore();
  final connections = FileConnectionStore(file('connection.json'));

  String? token;
  try {
    token = await tokens.read();
  } on Object catch (e) {
    // Unreadable secure storage: ask for the token again (first run).
    debugPrint('Could not read the token: $e');
  }
  final stored = await connections.load();
  var connection = stored == null
      ? LibraryConnection.disconnected
      : LibraryConnection.fromJson(stored);
  if (token == null) connection = connection.copyWith(connected: false);
  // The generated entries are for looking only: in memory, no GitHub, and
  // no first run.
  if (longListsEnabled) connection = const LibraryConnection(connected: true);

  return ProviderScope(
    overrides: [
      appDataDirectoryProvider.overrideWithValue(directory),
      appCacheDirectoryProvider.overrideWithValue(
        cacheDirectory ??
            Directory('${directory.path}${Platform.pathSeparator}cache'),
      ),
      tokenStoreProvider.overrideWithValue(tokens),
      connectionStoreProvider.overrideWithValue(connections),
      initialTokenProvider.overrideWithValue(token),
      initialConnectionProvider.overrideWithValue(connection),
      preferencesStoreProvider.overrideWithValue(preferences),
      initialDisplayPreferencesProvider.overrideWithValue(prefs),
      recentChangesStoreProvider.overrideWithValue(changes),
      initialRecentChangesProvider.overrideWithValue(changed),
      if (api != null) gitHubApiFactoryProvider.overrideWithValue(api),
      artworkPrunerProvider.overrideWith(startArtworkPruner),
      artistPhotoFetchProvider.overrideWith(startArtistPhotoFetch),
      animeCoverCheckProvider.overrideWith(startAnimeCoverCheck),
      // Not for the generated entries, which no source knows.
      if (!longListsEnabled)
        largeCoverFetchProvider.overrideWith(startLargeCoverFetch),
      artistPhotosWifiOnlyProvider.overrideWith(
        (ref) => ref.watch(displayPreferencesProvider).upcomingWifiOnly,
      ),
      seasonCheckProvider.overrideWith(fileSeasonCheck),
      foundSplitStoreProvider.overrideWith(fileFoundSplitStore),
      findSplitProvider.overrideWith(knownFindSplit),
      splitChangedProvider.overrideWith(askAgainAfterSplitChange),
      releaseCheckProvider.overrideWith(fileReleaseCheck),
      movieDateStoreProvider.overrideWith(fileMovieDateStore),
      publicRatingStoreProvider.overrideWith(filePublicRatingStore),
      seriesCheckProvider.overrideWith(fileSeriesCheck),
      creatorCheckProvider.overrideWith(fileCreatorCheck),
      franchiseCheckDayProvider.overrideWith(fileFranchiseCheckDay),
      upcomingScheduleStoreProvider.overrideWith(fileUpcomingScheduleStore),
      linkCheckStoreProvider.overrideWith(fileLinkCheckStore),
      // Not for the generated entries, which no source knows.
      linkChecksRunProvider.overrideWithValue(!longListsEnabled),
      networkKindProvider.overrideWithValue(const InterfaceNetworkKind()),
      if (longListsEnabled)
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: _loadPaddedFixture),
        ),
      ...overrides,
    ],
    child: const LibraryApp(),
  );
}

/// The fixture with generated entries added, for trying long lists.
Future<String> _loadPaddedFixture() async {
  final json = await rootBundle.loadString(FixtureLibraryRepository.assetPath);
  return encodeLibrary(padForLongLists(decodeLibrary(json)));
}

/// Rebuilds its themes when the theme or the accent changes, so those
/// switches apply everywhere at once. No other display preference (a view, a
/// sort, the Coming soon tab) rebuilds the app: a new theme reaches every
/// widget that reads it.
class LibraryApp extends ConsumerWidget {
  const LibraryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (themeMode, accent) = ref.watch(
      displayPreferencesProvider.select((p) => (p.themeMode, p.accent)),
    );
    final showsLibrary = ref.watch(
      libraryConnectionProvider.select((c) => c.showsLibrary),
    );
    final startOver = ref.watch(startOverProvider);
    // A new library connection (First run › All set) starts the shell fresh, on
    // the library home; see ShellSessionNotifier.
    final session = ref.watch(shellSessionProvider);
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brightness: Brightness.light, accent: accent),
      darkTheme: buildTheme(brightness: Brightness.dark, accent: accent),
      themeMode: themeMode,
      // Until a library file is connected, or kept on the phone after a
      // disconnect (Settings › Disconnect: keep or delete), the app is the
      // first run. Deleting the library in Settings › Disconnect: keep or
      // delete brings it back at the welcome screen.
      home: showsLibrary
          ? AppShell(key: ValueKey(session))
          : FirstRunFlow(
              initialStep: startOver
                  ? FirstRunStep.welcome
                  : FirstRunStep.splash,
            ),
    );
  }
}
