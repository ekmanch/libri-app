import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_providers.dart';
import '../../data/lookup/iso_languages.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/lookup/season_check.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/library.dart';
import '../../data/models/season.dart';
import '../../data/operations/settings_operations.dart';
import '../../data/repository/library_repository.dart';
import '../../data/upcoming/not_interested.dart';
import '../../data/upcoming/check_control.dart';
import '../../data/upcoming/upcoming_scheduler.dart';
import '../library/upcoming.dart';
import '../settings/display_preferences.dart';
import 'just_released_state.dart';

/// Runs the checks for new releases (DESIGN.md 10c) for the shell (on the
/// first open of the day and each return to the foreground) and for Check
/// now in Settings › Upcoming releases, applying what they find to the
/// library and telling the screens to read the records again. Seasons the
/// lookup dropped go to [droppedSeasonsProvider], which the shell asks
/// about (Show & seasons › Announced season dropped). A show an edit just
/// moved into another split is asked again at once ([UpcomingChecks.askAgain]).
final upcomingChecksProvider = Provider<UpcomingChecks>(
  (ref) => UpcomingChecks(ref),
);

class UpcomingChecks {
  UpcomingChecks(this._ref);

  final Ref _ref;
  bool _carriedOver = false;

  /// The shows (entry ids) whose split, TMDB show or lookup id changed
  /// since the season check last asked them: the next run asks them
  /// whatever their share. Not kept across a restart; Check now asks
  /// everything.
  final _again = <String>{};

  /// Asks the show [entryId] again at once: an edit moved it into another
  /// split (DESIGN.md 10c "After a re-split"; the desktop's
  /// `App::resplit`), and what is coming was recorded in the old one.
  /// With a run under way it is asked right after it; offline, with the
  /// next run.
  void askAgain(String entryId) {
    _again.add(entryId);
    unawaited(run().then((_) {}, onError: (Object _) {}));
  }

  /// Runs what is due, or with [everything] the whole set now. Null when
  /// the library is not loaded.
  Future<UpcomingRunResult?> run({bool everything = false}) async {
    final repository = _ref.read(libraryRepositoryProvider);
    final again = {..._again};
    // After an edit the repository has the change before the provider
    // hears of it.
    final library = again.isEmpty
        ? _ref.read(libraryProvider).value
        : await repository.load();
    if (library == null) return null;
    await carryOver();
    final AppSettings settings;
    try {
      settings = await repository.loadSettings();
    } on Object {
      // Not connected, or the settings cannot be read: nothing to follow.
      return null;
    }
    final scheduler = _ref.read(upcomingSchedulerProvider);
    var after = library;
    final keeper = _ref.read(justReleasedKeeperProvider);
    final datesBefore = await keeper.deviceDates();
    final result = await scheduler.run(
      library: library,
      settings: settings,
      wifiOnly: _ref.read(displayPreferencesProvider).upcomingWifiOnly,
      everything: everything,
      again: again,
      languages: readingLanguages(settings, _ref.read(systemLanguagesProvider)),
      apply: (operation) async {
        if (await _awaitsSplit(SeasonCheck.showOf(operation), after)) return;
        after = operation.apply(after);
        await repository.apply(operation);
      },
    );
    // A date found only after it had passed counts as just released from
    // today (DESIGN.md section 4, Just released).
    // The check also records dates on the device alone (a movie's
    // digital date), so it is asked after every run that ran.
    if (result.outcome == UpcomingRunOutcome.ran ||
        !identical(after, library)) {
      await keeper.found(library, after, datesBefore: datesBefore);
    }
    if (result.outcome == UpcomingRunOutcome.ran) {
      if (result.partsChanged) _ref.invalidate(upcomingPartsProvider);
      _ref.invalidate(comingPartsProvider);
      if (result.releasesChanged) _ref.invalidate(foundReleasesProvider);
      _ref.invalidate(movieDatesProvider);
      _ref.invalidate(creatorStatusesProvider);
      _ref.invalidate(upcomingScheduleProvider);
      final dropped = [
        for (final season in result.dropped)
          if (!await _awaitsSplit(season.entryId, after)) season,
      ];
      if (dropped.isNotEmpty) {
        _ref.read(droppedSeasonsProvider.notifier).add(dropped);
      }
      await _forgetStale(repository, settings);
      if (result.askedAgain) _again.removeAll(again);
      // A show edited while this run was under way is asked now.
      if (_again.any((id) => !again.contains(id))) {
        unawaited(run().then((_) {}, onError: (Object _) {}));
      }
    }
    return result;
  }

  /// Whether the show's link was replaced by one that splits its seasons in
  /// another way, which the owner has not looked at yet (Settings › Library
  /// data › Relinked automatically): its seasons stay as they are until
  /// then.
  Future<bool> _awaitsSplit(String? entryId, Library library) async {
    final entry = entryId == null ? null : library.entryById(entryId);
    if (entry == null || !entry.usesSeasons) return false;
    final matches = await _ref.read(libraryRepositoryProvider).loadMatches();
    return matches.awaitsSplit(entry);
  }

  /// Not interested keys whose rows are out or gone leave the settings, so
  /// the list does not grow for ever (`staleNotInterested`).
  Future<void> _forgetStale(
    LibraryRepository repository,
    AppSettings settings,
  ) async {
    final library = _ref.read(libraryProvider).value;
    final scheduler = _ref.read(upcomingSchedulerProvider);
    if (library == null ||
        (settings.notInterested.isEmpty && settings.hiddenReleased.isEmpty)) {
      return;
    }
    final now = await repository.loadSettings();
    final comingParts = await _ref.read(comingPartsProvider.future);
    final movieDates = await _ref.read(movieDatesProvider.future);
    final stale = staleNotInterested(
      now,
      library,
      parts: await scheduler.series?.upcoming.read() ?? const [],
      releases: await scheduler.creators?.releases.read() ?? const [],
      comingParts: comingParts,
      movieDates: movieDates,
      today: seasonClock(),
    );
    final released = staleHiddenReleased(
      now,
      library,
      comingParts: comingParts,
      movieDates: movieDates,
      today: seasonClock(),
    );
    if (stale.isNotEmpty || released.isNotEmpty) {
      await repository.applySettings(
        ForgetNotInterested(stale, released: released),
      );
    }
  }

  /// Stops the run in progress (Stop in Settings › Upcoming releases).
  void stop() => _ref.read(upcomingSchedulerProvider).stop();

  /// Once per session: the plan defaults, the default platform and the Not
  /// interested rows a `preferences.json` from before `settings.json` holds
  /// go into the synced settings, then leave the preferences; and a
  /// `settings.json` with no languages yet gets the phone's languages plus
  /// English (Settings › Books › Languages you read; DESIGN.md section 8),
  /// so every device reads the same list from then on.
  Future<void> carryOver() async {
    if (_carriedOver) return;
    final prefs = _ref.read(displayPreferencesProvider);
    final repository = _ref.read(libraryRepositoryProvider);
    final library = _ref.read(libraryProvider).value;
    try {
      if ((await repository.loadSettings()).languages == null) {
        await repository.applySettings(
          SetReadingLanguages(
            defaultReadingLanguages(_ref.read(systemLanguagesProvider)),
          ),
        );
      }
    } on Object {
      // Not connected yet: tried again on the next run.
      return;
    }
    if (prefs.legacy.isEmpty && prefs.hiddenUpcoming.isEmpty) {
      _carriedOver = true;
      return;
    }
    try {
      final legacy = prefs.legacy;
      if (legacy.timelineDefault case final on?) {
        await repository.applySettings(SetTimelineDefault(on));
      }
      if (legacy.seasonalThemeDefault case final on?) {
        await repository.applySettings(SetSeasonalThemeDefault(on));
      }
      if (legacy.hasDefaultPlatform) {
        await repository.applySettings(SetDefaultPlatform(legacy.platform));
      }
      for (final key in prefs.hiddenUpcoming) {
        await repository.applySettings(
          SetNotInterested(key, title: _titleOf(key, library)),
        );
      }
    } on Object {
      // Not connected yet: tried again on the next run.
      return;
    }
    _carriedOver = true;
    _ref.read(displayPreferencesProvider.notifier).clearLegacy();
  }

  /// "Stranger Things, Season 5" for a season key, the entry's title for an
  /// entry's id, else the key itself.
  static String _titleOf(String key, library) {
    final hash = key.indexOf('#');
    final entryId = hash < 0 ? key : key.substring(0, hash);
    final title = library?.entryById(entryId)?.title;
    if (title == null) return key;
    return hash < 0 ? title : '$title, Season ${key.substring(hash + 1)}';
  }
}

/// What `main` gives `splitChangedProvider`: the show is asked again by
/// the checks at once.
void Function(String entryId) askAgainAfterSplitChange(Ref ref) =>
    (entryId) => ref.read(upcomingChecksProvider).askAgain(entryId);

/// Seasons the daily check found dropped that the owner gave a status, to
/// be asked about one at a time (Show & seasons › Announced season dropped).
final droppedSeasonsProvider =
    NotifierProvider<DroppedSeasonsNotifier, List<DroppedSeason>>(
      DroppedSeasonsNotifier.new,
    );

class DroppedSeasonsNotifier extends Notifier<List<DroppedSeason>> {
  @override
  List<DroppedSeason> build() => const [];

  void add(List<DroppedSeason> dropped) => state = [...state, ...dropped];

  /// Takes every season queued, leaving none.
  List<DroppedSeason> take() {
    final taken = state;
    state = const [];
    return taken;
  }
}

/// How far the run in progress has come, for Settings › Upcoming releases
/// ("Checking 184 of 423…", Stop).
final upcomingProgressProvider = StreamProvider<CheckProgress>((ref) {
  final progress = ref.watch(upcomingSchedulerProvider).progress;
  final controller = StreamController<CheckProgress>();
  controller.add(progress.value);
  void listen() => controller.add(progress.value);
  progress.addListener(listen);
  ref.onDispose(() {
    progress.removeListener(listen);
    controller.close();
  });
  return controller.stream;
});

/// When the checks last ran and what they found ("Last checked · Today 07:12
/// · 3 new"). Read again after each run.
final upcomingScheduleProvider = FutureProvider<UpcomingSchedule>(
  (ref) => ref.watch(upcomingScheduleStoreProvider).read(),
);

/// The key a season is hidden by, as `UpcomingItem.seasonKey` forms it.
String upcomingSeasonKey(String entryId, int season) =>
    UpcomingItem.seasonKey(entryId, season);
