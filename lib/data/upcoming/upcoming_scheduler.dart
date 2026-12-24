import 'package:flutter/foundation.dart';

import '../lookup/check_day_store.dart';
import '../lookup/release_check.dart';
import '../lookup/season_check.dart';
import '../lookup/series_check.dart';
import '../lookup/text_clean.dart';
import '../models/app_settings.dart';
import '../models/entry.dart';
import '../models/entry_status.dart';
import '../models/follow_kind.dart';
import '../models/library.dart';
import '../models/season.dart';
import '../net/network_kind.dart';
import '../operations/library_operation.dart';
import '../storage/json_file.dart';
import 'check_control.dart';
import 'creator_check.dart';
import 'follows.dart';
import 'franchise_check.dart';
import 'just_released.dart';

/// What the scheduler remembers on the device (`check_schedule.json` under
/// the cache folder): the last day a run completed, when the checks last
/// asked anything, and how many releases that run found that were new.
@immutable
class UpcomingSchedule {
  const UpcomingSchedule({
    this.lastRun,
    this.lastChecked,
    this.newCount = 0,
    this.rules = currentRules,
  });

  static const none = UpcomingSchedule();

  /// The rules this build asks the lookups by. A device whose records were
  /// made by older ones is asked everything again at once, since a rule
  /// that lists more would otherwise reach each title only in the week's
  /// share of its follow, and two devices would differ until then (owner's
  /// report, 2026-12-24: titles without a date, listed since the day
  /// before). 2: a title named after a series needs evidence that it is of
  /// it (the desktop's record version 5).
  static const currentRules = 2;

  /// The last day every check completed, so the weekly shares of the days
  /// since are caught up.
  final DateTime? lastRun;

  /// When the checks last ran (complete or not), for "Last checked".
  final DateTime? lastChecked;

  /// Releases that run found that were not recorded before ("3 new").
  final int newCount;

  /// The rules the records were made by.
  final int rules;

  factory UpcomingSchedule.fromJson(Map<String, Object?> json) =>
      UpcomingSchedule(
        lastRun: _date(json['lastRun']),
        lastChecked: _date(json['lastChecked']),
        newCount: (json['newCount'] as num?)?.toInt() ?? 0,
        rules: (json['rules'] as num?)?.toInt() ?? 1,
      );

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;

  Map<String, Object?> toJson() => {
    'lastRun': lastRun == null ? null : _day(lastRun!),
    'lastChecked': lastChecked?.toIso8601String(),
    'newCount': newCount,
    'rules': rules,
  };

  static String _day(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is UpcomingSchedule &&
      other.lastRun == lastRun &&
      other.lastChecked == lastChecked &&
      other.newCount == newCount &&
      other.rules == rules;

  @override
  int get hashCode => Object.hash(lastRun, lastChecked, newCount, rules);
}

abstract class UpcomingScheduleStore {
  Future<UpcomingSchedule> read();

  Future<void> write(UpcomingSchedule schedule);
}

class FileUpcomingScheduleStore implements UpcomingScheduleStore {
  FileUpcomingScheduleStore(this._file);

  final JsonFile _file;

  @override
  Future<UpcomingSchedule> read() async {
    final json = await _file.read();
    return json == null
        ? UpcomingSchedule.none
        : UpcomingSchedule.fromJson(json);
  }

  @override
  Future<void> write(UpcomingSchedule schedule) =>
      _file.write(schedule.toJson());
}

class MemoryUpcomingScheduleStore implements UpcomingScheduleStore {
  MemoryUpcomingScheduleStore([UpcomingSchedule? schedule])
    : _schedule = schedule ?? UpcomingSchedule.none;

  UpcomingSchedule _schedule;

  @override
  Future<UpcomingSchedule> read() async => _schedule;

  @override
  Future<void> write(UpcomingSchedule schedule) async => _schedule = schedule;
}

/// Why a run did nothing, or what it did.
enum UpcomingRunOutcome {
  /// The master switch is off: nothing is followed, nothing is fetched.
  disabled,

  /// Only on Wi-Fi is on and the phone is on mobile data.
  onMobileData,

  /// Every check already ran today.
  alreadyRan,

  /// The checks ran (some may have stopped short; see [UpcomingRunResult]).
  ran,
}

/// What a run of the scheduler did, for the shell: the operations the
/// checks produced are applied through the callback as they come; the
/// dropped seasons are for Show & seasons › Announced season dropped.
typedef UpcomingRunResult = ({
  UpcomingRunOutcome outcome,
  List<DroppedSeason> dropped,
  bool partsChanged,
  bool releasesChanged,
  bool complete,

  /// Whether the shows to ask again (`again`) were all asked: the season
  /// check went through. They are asked again later otherwise.
  bool askedAgain,
});

/// Runs the checks for new releases on their schedule (DESIGN.md 10c): on
/// the first open of each day (and each return to the foreground until a
/// run completed that day), what the owner wants and what is dated every
/// day, the rest once a week, a seventh of it each day, with the sevenths of
/// missed days caught up on the next open. Check now runs the whole set at
/// once, with progress and Stop. Only on Wi-Fi skips the scheduled run on
/// mobile data; the master switch off stops every check.
///
/// The season check asks about the shows that are followed (every show and
/// anime series linked to a lookup but the DNF ones, less those unticked
/// under Settings › Upcoming releases; [followsShow]): daily about those
/// with a season still to come,
/// the release date check about entries set Want or dated, the series check
/// about series with a dated part recorded, the franchise check about
/// series with a dated title of another type recorded; everything else,
/// and every creator, takes its turn by a stable share of its id.
///
/// A show whose split just changed is asked again at once (`again`),
/// whatever its share and even when everything ran today; nothing else is
/// asked twice.
class UpcomingScheduler {
  UpcomingScheduler({
    this.seasons,
    this.releases,
    this.series,
    this.franchises,
    this.creators,
    required this.store,
    this.network = const FixedNetworkKind(),
    DateTime Function()? now,
  }) : _now = now ?? (() => seasonClock());

  final SeasonCheck? seasons;
  final ReleaseCheck? releases;
  final SeriesCheck? series;
  final FranchiseCheck? franchises;
  final CreatorCheck? creators;
  final UpcomingScheduleStore store;
  final NetworkKind network;
  final DateTime Function() _now;

  /// How far the current run has come, for Settings › Upcoming releases.
  final progress = ValueNotifier<CheckProgress>(CheckProgress.idle);

  bool _stop = false;
  bool _running = false;
  bool _disposed = false;

  bool get isRunning => _running;

  /// Stops the run in progress after the item being asked about; the
  /// checks record no day, so the next open takes them up again.
  void stop() => _stop = true;

  void dispose() {
    _disposed = true;
    progress.dispose();
  }

  /// Sets the progress unless the scheduler is gone: a run can outlive
  /// its scope (the app disconnecting while a check runs).
  void _report(CheckProgress value) {
    if (!_disposed) progress.value = value;
  }

  /// Which of the seven weekly shares [id] is in: a stable hash of the id,
  /// so the same item is always asked on the same weekday.
  static int shareOf(String id) {
    var hash = 0;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash % 7;
  }

  /// The share whose turn it is on [day].
  static int shareOn(DateTime day) =>
      DateTime(day.year, day.month, day.day).difference(_epoch).inDays % 7;

  static final _epoch = DateTime(2026);

  /// The shares due on [today]: today's, and those of the days since the
  /// last completed run that were missed (all seven after a week away). A
  /// first run, with no completed run to count from, does all seven, so a
  /// new install learns its library's state at once.
  static Set<int> dueShares(DateTime? lastRun, DateTime today) {
    final day = DateTime(today.year, today.month, today.day);
    if (lastRun == null) return {0, 1, 2, 3, 4, 5, 6};
    final last = DateTime(lastRun.year, lastRun.month, lastRun.day);
    final missed = day.difference(last).inDays;
    if (missed >= 7) return {0, 1, 2, 3, 4, 5, 6};
    return {
      for (var i = 0; i < missed; i++) shareOn(day.subtract(Duration(days: i))),
    };
  }

  /// Whether [show] has a season still to come on [today].
  static bool hasComingSeason(Entry show, DateTime today) =>
      show.seasons?.any(
        (s) => s.released != null && !s.released!.isReleasedOn(today),
      ) ??
      false;

  /// Runs what is due ([everything]: all of it, now, whatever the day or
  /// the network). Operations the checks produce go to [apply] as they
  /// come, so the library shows them at once. [languages] are the ones the
  /// owner reads, for the books the checks find.
  ///
  /// The shows in [again] (entry ids: their split, TMDB show or lookup id
  /// just changed, `SeasonCheck.splitChange`) are asked by the season
  /// check in this run whatever their share. When nothing else is due
  /// (everything ran today), or Only on Wi-Fi holds the scheduled run back
  /// on mobile data, they alone are asked: the edit is the owner's own and
  /// costs a few requests, as the lookups of the form it was made in did.
  /// No other check runs then and the schedule is left as it was.
  Future<UpcomingRunResult> run({
    required Library library,
    required AppSettings settings,
    required bool wifiOnly,
    bool everything = false,
    Set<String> languages = const {},
    Set<String> again = const {},
    required Future<void> Function(LibraryOperation operation) apply,
  }) async {
    const none = <DroppedSeason>[];
    UpcomingRunResult outcome(UpcomingRunOutcome o) => (
      outcome: o,
      dropped: none,
      partsChanged: false,
      releasesChanged: false,
      complete: false,
      askedAgain: false,
    );
    if (_running) return outcome(UpcomingRunOutcome.alreadyRan);
    if (!settings.upcomingEnabled) return outcome(UpcomingRunOutcome.disabled);
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    var schedule = await store.read();
    if (schedule.rules != UpcomingSchedule.currentRules) {
      schedule = await _startOver(schedule);
    }
    var onlyAgain = false;
    if (!everything) {
      final due = await _anyDue(today);
      if (!due && again.isEmpty) return outcome(UpcomingRunOutcome.alreadyRan);
      final held = due && wifiOnly && await network.isOnMobileData();
      if (held && again.isEmpty) {
        return outcome(UpcomingRunOutcome.onMobileData);
      }
      onlyAgain = !due || held;
    }
    _running = true;
    _stop = false;
    try {
      if (onlyAgain) {
        bool asked(Entry show) =>
            again.contains(show.id) && followsShow(show, settings);
        final total = library.entries
            .where(SeasonCheck.isAsked)
            .where(asked)
            .length;
        _report(CheckProgress(running: true, done: 0, total: total));
        var done = 0;
        final result = await seasons?.run(
          library,
          now,
          daily: false,
          again: {
            for (final show in library.entries)
              if (asked(show)) show.id,
          },
          control: CheckControl(
            onTick: () => _report(
              CheckProgress(running: true, done: ++done, total: total),
            ),
            cancelled: () => _stop,
          ),
        );
        for (final operation in result?.operations ?? const []) {
          await apply(operation);
        }
        return (
          outcome: UpcomingRunOutcome.ran,
          dropped: result?.dropped ?? none,
          partsChanged: false,
          releasesChanged: false,
          complete: false,
          // With no shows left to ask (unticked, dropped) there is
          // nothing to wait for either.
          askedAgain: total == 0 || (result?.complete ?? true),
        );
      }
      final shares = everything
          ? const {0, 1, 2, 3, 4, 5, 6}
          : dueShares(schedule.lastRun, today);
      bool inShare(String id) => shares.contains(shareOf(id));
      final statuses = await creators?.statuses.read() ?? const {};
      final follows = deriveFollows(library, settings, statuses: statuses);
      final recordedParts = await series?.upcoming.read() ?? const [];
      final movieDates = await releases?.movieDates.read() ?? const {};
      final datedSeries = {
        for (final p in recordedParts)
          if (p.released?.day != null || p.released?.month != null)
            '${p.type.name}/${titleKey(p.seriesName)}',
      };

      // A show unticked under Settings › Upcoming releases is not asked.
      bool showDue(Entry show) =>
          followsShow(show, settings) &&
          (hasComingSeason(show, today) ||
              inShare(show.id) ||
              again.contains(show.id));
      // Daily: what the owner wants and what is dated but not out; a movie
      // out already, asked for its digital date, waits for its share.
      bool entryDue(Entry entry) =>
          entry.status == EntryStatus.want ||
          (entry.released != null && !entry.released!.isReleasedOn(today)) ||
          inShare(entry.id);
      bool releaseAsked(Entry e) =>
          ReleaseCheck.isAsked(e, today, dates: movieDates[e.source]);
      // Nor is a series unticked there: its parts are not listed.
      bool seriesDue(String key, List<Entry> parts) =>
          settings.isFollowed(
            FollowKind.series,
            key,
            defaultOn: FollowKind.series.defaultOn,
          ) &&
          (datedSeries.contains(key) || inShare(key));
      bool creatorDue(Follow f) => inShare(f.key);
      // Daily: a series with a dated title of another type recorded.
      final recordedReleases = await franchises?.releases.read() ?? const [];
      final datedFranchises = {
        for (final r in recordedReleases)
          if (r.isFranchise &&
              (r.match.released?.day != null ||
                  r.match.released?.month != null))
            r.creatorId,
      };
      bool franchiseDue(Follow f) =>
          datedFranchises.contains(f.id) || inShare(f.key);

      final total =
          library.entries.where(SeasonCheck.isAsked).where(showDue).length +
          library.entries.where(releaseAsked).where(entryDue).length +
          SeriesCheck.seriesOf(library).entries
              .where((e) => SeriesCheck.isFollowed(e.value))
              .where((e) => seriesDue(e.key, e.value))
              .length +
          (franchises == null
              ? 0
              : follows
                    .of(FollowKind.series)
                    .where(FranchiseCheck.isAsked)
                    .where(franchiseDue)
                    .length) +
          [
            for (final kind in FollowKind.values)
              if (kind.isCreator) ...follows.of(kind),
          ].where(creatorDue).length;
      _report(CheckProgress(running: true, done: 0, total: total));
      var done = 0;
      final control = CheckControl(
        onTick: () =>
            _report(CheckProgress(running: true, done: ++done, total: total)),
        cancelled: () => _stop,
      );

      var dropped = none;
      var partsChanged = false;
      var releasesChanged = false;
      var askedAgain = true;
      if (seasons case final check?) {
        final result = await check.run(
          library,
          now,
          force: everything,
          include: showDue,
          again: {
            for (final show in library.entries)
              if (again.contains(show.id) && followsShow(show, settings))
                show.id,
          },
          control: control,
        );
        for (final operation in result.operations) {
          await apply(operation);
        }
        dropped = result.dropped;
        askedAgain = result.complete;
      }
      if (releases case final check?) {
        final operations = await check.run(
          library,
          now,
          force: everything,
          include: entryDue,
          languages: languages,
          defaultPlatform: settings.defaultPlatform,
          control: control,
        );
        for (final operation in operations) {
          await apply(operation);
        }
      }
      if (series case final check?) {
        partsChanged = await check.run(
          library,
          now,
          force: everything,
          include: seriesDue,
          languages: languages,
          platform: settings.defaultPlatform,
          control: control,
        );
      }
      var found = 0;
      if (franchises case final check?) {
        final result = await check.run(
          library,
          follows,
          now,
          force: everything,
          include: franchiseDue,
          notInterested: settings.notInterested,
          languages: languages,
          platform: settings.defaultPlatform,
          control: control,
        );
        releasesChanged = result.wrote;
        found = result.found;
      }
      if (creators case final check?) {
        final result = await check.run(
          follows,
          now,
          force: everything,
          include: creatorDue,
          languages: languages,
          platform: settings.defaultPlatform,
          library: library,
          control: control,
        );
        releasesChanged = releasesChanged || result.wrote;
        found += result.found;
      }
      final complete = !_stop && await _allRanOn(today);
      await store.write(
        UpcomingSchedule(
          lastRun: complete ? today : schedule.lastRun,
          lastChecked: now,
          newCount: found,
        ),
      );
      return (
        outcome: UpcomingRunOutcome.ran,
        dropped: dropped,
        partsChanged: partsChanged,
        releasesChanged: releasesChanged,
        complete: complete,
        askedAgain: askedAgain,
      );
    } finally {
      _running = false;
      _report(CheckProgress.idle);
    }
  }

  /// Takes the days the checks last ran back, so every check is due and
  /// asks everything as on a new install, and drops the titles recorded
  /// for the name of a series alone, which are searched again.
  Future<UpcomingSchedule> _startOver(UpcomingSchedule old) async {
    final long = DateTime(2000);
    // A season must be missing on two days to be asked about, so what this
    // day found missing does not count.
    if (seasons case final check?) await check.store.recordRun(long, const {});
    for (final days in _dayStores) {
      await days.recordRun(long);
    }
    if (franchises?.releases case final releases?) {
      final recorded = await releases.read();
      await releases.write([
        for (final r in recorded)
          if (!r.isFranchise) r,
      ]);
    }
    final schedule = UpcomingSchedule(
      lastChecked: old.lastChecked,
      newCount: old.newCount,
    );
    await store.write(schedule);
    return schedule;
  }

  List<CheckDayStore> get _dayStores => [
    ?releases?.store,
    ?series?.store,
    ?franchises?.store,
    ?creators?.store,
  ];

  /// Whether any check has not run today yet.
  Future<bool> _anyDue(DateTime today) async {
    if (seasons case final check?) {
      if (checkDueOn(await check.store.lastRun(), today)) return true;
    }
    for (final store in _dayStores) {
      if (checkDueOn(await store.lastRun(), today)) return true;
    }
    return false;
  }

  Future<bool> _allRanOn(DateTime today) async => !await _anyDue(today);
}
