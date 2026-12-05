import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:workmanager/workmanager.dart';

import '../../data/github/github_http_api.dart';
import '../../data/github/token_store.dart';
import '../../data/library_codec.dart';
import '../../data/library_providers.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/library.dart';
import '../../data/net/network_kind.dart';
import '../../data/operations/library_operation.dart';
import '../../data/operations/operation_json.dart';
import '../../data/operations/settings_operations.dart';
import '../../data/preferences/preferences_store.dart';
import '../../data/repository/github_library_repository.dart';
import '../../data/settings_codec.dart';
import '../../data/storage/app_files.dart';
import '../../data/storage/connection_store.dart';
import '../../data/storage/json_file.dart';
import '../../data/upcoming/just_released.dart';
import '../../data/upcoming/upcoming_scheduler.dart';
import '../../data/user_agent.dart';
import '../settings/display_preferences.dart';
import '../sync/sync_state.dart';
import 'just_released_state.dart';
import 'release_notifications.dart';

/// The daily background job behind the release notifications (DESIGN.md
/// section 4, Just released): with Libri closed it reads the library and
/// the settings, runs the day's release check, and tells about what comes
/// out today. It only ever reads GitHub. What it finds that needs writing
/// (a date found, a `just_released` title) is kept in
/// `background_found.json` and saved through the normal queue the next
/// time Libri is opened.

/// The two files as read, and the operations of [found] not yet saved.
typedef ReleaseJobCopies = ({Library library, AppSettings settings});

/// The job, with everything it touches passed in so it can be tested.
class ReleaseJob {
  ReleaseJob({
    required this.readLocal,
    required this.readRemote,
    required this.onMobileData,
    required this.wifiOnly,
    required this.runChecks,
    this.readDates,
    required this.foundFile,
    required this.notifiedFile,
    required this.show,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// The phone's own copies; null when there are none.
  final Future<ReleaseJobCopies?> Function() readLocal;

  /// GitHub's copies, read only; throws when GitHub cannot be reached.
  final Future<ReleaseJobCopies?> Function() readRemote;

  final Future<bool> Function() onMobileData;

  /// Only on Wi-Fi (Settings › Upcoming releases).
  final bool wifiOnly;

  /// The day's release check over a library: the operations it would
  /// apply, in order.
  final Future<List<LibraryOperation>> Function(
    Library library,
    AppSettings settings,
  )
  runChecks;

  /// The dates only the phone holds (the movies' dates by kind, the later
  /// parts of seasons), as recorded when it is called: before the checks
  /// and after them.
  final Future<DeviceDates> Function()? readDates;

  final JsonFile foundFile;
  final JsonFile notifiedFile;
  final Future<void> Function(ReleaseNotice notice) show;
  final DateTime Function() _now;

  /// Runs once. Returns the titles it told about.
  Future<List<ReleasedTitle>> run() async {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    // On mobile data with Only on Wi-Fi: no network at all, the phone's
    // copy as it is.
    final online = !(wifiOnly && await onMobileData());
    ReleaseJobCopies? copies;
    if (online) {
      try {
        copies = await readRemote();
      } on Object catch (e) {
        debugPrint('Release job: GitHub not reached, using the copy here: $e');
      }
    }
    copies ??= await readLocal();
    if (copies == null) return const [];

    // What earlier runs found and Libri has not saved yet goes on top, so
    // nothing is found twice.
    final kept = await _kept();
    var library = copies.library;
    var settings = copies.settings;
    for (final operation in kept.map(_decode)) {
      try {
        if (operation is LibraryOperation) library = operation.apply(library);
        if (operation is SettingsOperation) {
          settings = operation.apply(settings);
        }
      } on Object {
        // No longer applies: left for the app to drop.
      }
    }

    final found = <Object>[];
    final datesBefore = await _dates();
    var dates = datesBefore;
    if (online) {
      final before = library;
      try {
        for (final operation in await runChecks(library, settings)) {
          final next = operation.apply(library);
          // Found before and kept already: nothing new to keep.
          if (next == library) continue;
          library = next;
          found.add(operation);
        }
      } on Object catch (e) {
        debugPrint('Release job: the check stopped: $e');
      }
      dates = await _dates();
      final late = lateFound(
        before,
        library,
        settings,
        today: today,
        datesBefore: datesBefore,
        datesAfter: dates,
      );
      if (late.isNotEmpty) {
        final add = AddJustReleased(today, late);
        settings = add.apply(settings);
        found.add(add);
      }
    }
    if (found.isNotEmpty) {
      await foundFile.write({
        'operations': [...kept, for (final o in found) encodeOperation(o)],
      });
    }

    final notified = NotifiedRecord.fromJson(await notifiedFile.read());
    final titles = titlesToNotify(
      library,
      settings,
      notified: notified,
      today: today,
      dates: dates,
    );
    if (titles.isEmpty) return const [];
    await show(ReleaseNotice.of(titles));
    await notifiedFile.write(
      notified.told([for (final t in titles) t.key], today).toJson(),
    );
    return titles;
  }

  Future<DeviceDates> _dates() async {
    try {
      return await readDates?.call() ?? DeviceDates.none;
    } on Object {
      return DeviceDates.none;
    }
  }

  Future<List<Map<String, Object?>>> _kept() async {
    final operations = (await foundFile.read())?['operations'];
    return [
      if (operations is List)
        for (final o in operations)
          if (o is Map<String, Object?>) o,
    ];
  }

  static Object? _decode(Map<String, Object?> json) {
    try {
      return decodeOperation(json);
    } on Object {
      return null;
    }
  }
}

/// Where WorkManager starts the job: its own isolate, with Libri closed.
@pragma('vm:entry-point')
void releaseJobDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      await _runOnDevice();
    } on Object catch (e) {
      debugPrint('Release job failed: $e');
    }
    // Never retried: tomorrow's run is soon enough.
    return true;
  });
}

File _in(Directory directory, String name) =>
    File('${directory.path}${Platform.pathSeparator}$name');

Future<void> _runOnDevice() async {
  final data = await appDataDirectory();
  final cache = await appCacheDirectory();
  final prefs = DisplayPreferences.fromJson(
    await FilePreferencesStore(_in(data, 'preferences.json')).load(),
  );
  if (!prefs.notifyReleases) return;
  lookupUserAgent = userAgentFor((await PackageInfo.fromPlatform()).version);

  final stored = await FileConnectionStore(_in(data, 'connection.json')).load();
  final connection = stored == null
      ? LibraryConnection.disconnected
      : LibraryConnection.fromJson(stored);

  Future<ReleaseJobCopies?> readLocal() async {
    final library = _in(data, 'library.json');
    if (!await library.exists()) return null;
    final settings = _in(data, 'settings.json');
    return (
      library: decodeLibrary(await library.readAsString()),
      settings: await settings.exists()
          ? decodeSettings(await settings.readAsString())
          : AppSettings.defaults,
    );
  }

  final client = http.Client();
  final container = ProviderContainer(
    overrides: [
      appDataDirectoryProvider.overrideWithValue(data),
      appCacheDirectoryProvider.overrideWithValue(cache),
      httpClientProvider.overrideWithValue(client),
      seasonCheckProvider.overrideWith(fileSeasonCheck),
      foundSplitStoreProvider.overrideWith(fileFoundSplitStore),
      releaseCheckProvider.overrideWith(fileReleaseCheck),
      movieDateStoreProvider.overrideWith(fileMovieDateStore),
    ],
  );
  try {
    Future<ReleaseJobCopies?> readRemote() async {
      final target = connection.target;
      final token = await SecureTokenStore().read();
      if (target == null || token == null) return null;
      final api = GitHubHttpApi(
        client,
        token: token,
        repository: target.repository,
      );
      final library = await api.getFileRaw(target.file, branch: target.branch);
      if (library == null) return null;
      AppSettings settings;
      try {
        final raw = await api.getFileRaw(
          GitHubLibraryRepository.settingsPathFor(target.file),
          branch: target.branch,
        );
        settings = raw == null
            ? AppSettings.defaults
            : decodeSettings(raw.text);
      } on Object {
        // Not on GitHub yet, or not readable: the phone's, else defaults.
        settings = (await readLocal())?.settings ?? AppSettings.defaults;
      }
      return (library: decodeLibrary(library.text), settings: settings);
    }

    // The season check and the release date check only: what can come out
    // today. Its own record of the last run, so the weekly shares of the
    // checks made with Libri open are not counted as done.
    Future<List<LibraryOperation>> runChecks(
      Library library,
      AppSettings settings,
    ) async {
      final operations = <LibraryOperation>[];
      final scheduler = UpcomingScheduler(
        seasons: container.read(seasonCheckProvider),
        releases: container.read(releaseCheckProvider),
        store: MemoryUpcomingScheduleStore(
          await FileUpcomingScheduleStore(
            JsonFile(_in(cache, 'check_schedule.json')),
          ).read(),
        ),
      );
      try {
        await scheduler.run(
          library: library,
          settings: settings,
          // Decided already, from the interfaces, before anything was read.
          wifiOnly: false,
          apply: (operation) async => operations.add(operation),
        );
      } finally {
        scheduler.dispose();
      }
      return operations;
    }

    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(settings: releaseInitialization);
    await ReleaseJob(
      readLocal: readLocal,
      readRemote: readRemote,
      onMobileData: const InterfaceNetworkKind().isOnMobileData,
      wifiOnly: prefs.upcomingWifiOnly,
      runChecks: runChecks,
      readDates: () async => DeviceDates(
        movieDates: await container.read(movieDateStoreProvider).read(),
        parts:
            await container.read(seasonCheckProvider)?.parts.read() ?? const [],
      ),
      foundFile: JsonFile(_in(data, backgroundFoundName)),
      notifiedFile: JsonFile(_in(data, 'notified.json')),
      show: (notice) => showReleaseNotice(plugin, notice),
    ).run();
  } finally {
    container.dispose();
    client.close();
  }
}
