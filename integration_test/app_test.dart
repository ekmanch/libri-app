import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:library_app/data/github/github_api.dart';
import 'package:library_app/data/github/token_store.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/dev/fake_github_api.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/features/first_run/first_run_flow.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/upcoming/upcoming_checks.dart';
import 'package:library_app/main.dart';
import 'package:material_ui/material_ui.dart';

// Run on the Linux dev target:
//   tool/test_headless.sh integration_test/app_test.dart
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late FakeGitHubApi github;
  final leaked = <Uri>[];
  final dirs = <Directory>[];
  setUp(() async {
    leaked.clear();
    dir = Directory.systemTemp.createTempSync('libri-app-');
    dirs.add(dir);
    github = FakeGitHubApi(
      files: {
        'library.json': await File(FixtureLibraryRepository.assetPath)
            .readAsString(),
      },
    );
  });
  tearDown(() {
    expect(leaked, isEmpty, reason: 'requests that went past the fakes');
  });
  // Not after each test: the checks of a closed app may still be writing.
  tearDownAll(() {
    for (final dir in dirs) {
      dir.deleteSync(recursive: true);
    }
  });

  /// The commits of the library. The first run also saves the languages
  /// read, to `settings.json`.
  int librarySaves() =>
      github.requests.where((r) => r == 'PUT library.json').length;

  /// The app on [dir], with the fake GitHub and the fake lookups. A request
  /// that gets past them is refused and fails the test.
  Future<Widget> app(TokenStore tokens) => bootstrap(
    dir,
    tokenStore: tokens,
    api: ({required token, required repository}) => github,
    overrides: [
      ...fakeNetworkOverrides(),
      httpClientProvider.overrideWithValue(
        MockClient((request) async {
          leaked.add(request.url);
          return http.Response('', 503);
        }),
      ),
    ],
  );

  /// A phone that was connected on an earlier run.
  void storeConnection() {
    File('${dir.path}/connection.json').writeAsStringSync(
      '{"repository": "ekmanch/library", "file": "library.json", '
      '"branch": "main"}\n',
    );
  }

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(LibraryApp)));

  /// Starts the app on [dir] and waits until the library is loaded, which
  /// is real file I/O and takes more than one frame, and until the day's
  /// check for new releases is over, so no test ends in the middle of it.
  Future<void> launch(WidgetTester tester, {String? token = 'x'}) async {
    await tester.pumpWidget(await app(MemoryTokenStore(token)));
    // Refreshed at the end of the check.
    var checked = false;
    final schedule = container(tester)
        .listen(upcomingScheduleProvider, (_, next) {
          if (next.value?.lastChecked != null) checked = true;
        });
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('ACTIVE PLAN').evaluate().isNotEmpty) break;
      if (find.byType(FirstRunFlow).evaluate().isNotEmpty) break;
    }
    if (find.text('ACTIVE PLAN').evaluate().isNotEmpty) {
      for (var i = 0; i < 50 && !checked; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(checked, isTrue, reason: 'the check for new releases ended');
    }
    schedule.close();
    await tester.pumpAndSettle();
  }

  testWidgets('a new install starts with the first run', (tester) async {
    await launch(tester, token: null);
    expect(find.byType(FirstRunFlow), findsOneWidget);
    expect(File('${dir.path}/library.json').existsSync(), isFalse);
  });

  testWidgets('a connected phone loads the library from GitHub', (
    tester,
  ) async {
    storeConnection();
    await launch(tester);

    // Title and the navigation item.
    expect(find.text('Library'), findsNWidgets(2));
    expect(find.text('Plans'), findsOneWidget);
    expect(find.text('ACTIVE PLAN'), findsOneWidget);
    expect(File('${dir.path}/library.json').existsSync(), isTrue);
    expect(File('${dir.path}/sync.json').existsSync(), isTrue);
    expect(github.requests.first, 'GET library.json');
  });

  testWidgets('an unreadable token means the first run', (tester) async {
    storeConnection();
    await tester.pumpWidget(await app(_BrokenTokenStore()));
    await tester.pumpAndSettle();
    expect(find.byType(FirstRunFlow), findsOneWidget);
  });

  testWidgets('offline changes and display choices survive a restart', (
    tester,
  ) async {
    storeConnection();
    await launch(tester);
    final first = container(tester);
    final entry = first.read(libraryProvider).value!.entries.first;
    final status = entry.status == EntryStatus.want
        ? EntryStatus.done
        : EntryStatus.want;
    github.failure = GitHubFailure.offline;
    await first
        .read(libraryRepositoryProvider)
        .apply(SetStatus(entry.id, status));
    first
        .read(displayPreferencesProvider.notifier)
        .setThemeMode(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(librarySaves(), 0);

    // A fresh app on the same folder, as after a restart, back online.
    await tester.pumpWidget(const SizedBox());
    github.failure = null;
    await launch(tester);
    final second = container(tester);
    expect(
      second.read(libraryProvider).value!.entryById(entry.id)!.status,
      status,
    );
    expect(second.read(displayPreferencesProvider).themeMode, ThemeMode.light);
    expect(
      Theme.of(tester.element(find.text('Plans'))).brightness,
      Brightness.light,
    );
    // The queued change went out on load.
    for (var i = 0; i < 50 && librarySaves() == 0; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(librarySaves(), 1);
    expect(
      decodeLibrary(github.text('library.json')!).entryById(entry.id)!.status,
      status,
    );
    final text = File('${dir.path}/library.json').readAsStringSync();
    expect(encodeLibrary(decodeLibrary(text)), text);
  });
}

class _BrokenTokenStore implements TokenStore {
  @override
  Future<String?> read() => throw StateError('keystore unavailable');

  @override
  Future<void> write(String token) async {}

  @override
  Future<void> delete() async {}
}
