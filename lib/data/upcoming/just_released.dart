import 'package:flutter/foundation.dart';

import '../lookup/movie_dates.dart';
import '../lookup/season_check.dart';
import '../lookup/season_parts.dart';
import '../models/app_settings.dart';
import '../models/entry.dart';
import '../models/entry_status.dart';
import '../models/follow_kind.dart';
import '../models/just_released.dart';
import '../models/library.dart';
import '../models/released.dart';
import '../models/season.dart';
import '../operations/settings_operations.dart';

/// The counting rules of Just released (DESIGN.md section 4 and 8; the
/// canvas note of that name on Library). Pure: the operations
/// (`OpenLibri`, `AddJustReleased`, `RemoveJustReleased`) do the writing.

/// The dates only this device holds, which Just released counts by as
/// well: a movie's dates by kind ([movieDates], by lookup id;
/// `movie_dates.json`) and the later parts of seasons the season check
/// recorded ([parts]; `season_parts.json`).
@immutable
class DeviceDates {
  const DeviceDates({this.movieDates = const {}, this.parts = const []});

  static const none = DeviceDates();

  final Map<String, MovieDates> movieDates;
  final List<ComingPart> parts;
}

/// The date [entry] counts by: for a movie the one picked in Settings ›
/// Movies › Release dates (`movies.release_dates`: the cinema date, the
/// digital date, or with Both the earlier of the two, which is `released`),
/// where this device has it, and `released` otherwise; `released` for
/// everything else.
Released? countedRelease(
  Entry entry,
  AppSettings settings, [
  DeviceDates dates = DeviceDates.none,
]) => shownRelease(
  entry.released,
  entry.source == null ? null : dates.movieDates[entry.source],
  settings.releaseDates,
);

/// The exact day of [released], or null for a year or a month alone: only
/// an exact date counts.
DateTime? exactDay(Released? released) =>
    released == null || released.day == null
    ? null
    : DateTime(released.year, released.month!, released.day!);

/// Whether Upcoming releases follows [show] for new seasons, which is
/// whether the season check asks about it: linked to a lookup, not
/// dropped ([SeasonCheck.isAsked]; a seasonal-only show counts), the
/// checks on and the show not unticked.
bool followsShow(Entry show, AppSettings settings) =>
    settings.upcomingEnabled &&
    SeasonCheck.isAsked(show) &&
    settings.isFollowed(
      FollowKind.shows,
      show.id,
      defaultOn: FollowKind.shows.defaultOn,
    );

/// Whether [season] of [show] can be a just released title: not started
/// (no status, or Want) on a show that is followed or set Want, the show
/// itself not dropped.
bool _seasonWaits(Entry show, Season season, AppSettings settings) =>
    show.status != EntryStatus.dnf &&
    (season.status == null || season.status == EntryStatus.want) &&
    (followsShow(show, settings) ||
        show.status == EntryStatus.want ||
        season.status == EntryStatus.want);

/// Whether a later part of [season] of [show] can be a just released
/// title: the show followed or set Want and not dropped, the season
/// neither finished nor dropped. Its earlier part may well be under way.
bool _partWaits(Entry show, Season season, AppSettings settings) =>
    show.status != EntryStatus.dnf &&
    season.status != EntryStatus.done &&
    season.status != EntryStatus.dnf &&
    (followsShow(show, settings) ||
        show.status == EntryStatus.want ||
        season.status == EntryStatus.want);

/// Every title of [library] that came out with an exact date in the month
/// up to [today]: an entry set Want (a movie by the date picked in
/// Settings, [countedRelease]), a season not started yet of a show or
/// anime series that Upcoming releases follows (or that is set Want), and
/// a later part of such a show's season ([dates]). Whether one came out
/// since Libri was last opened is the operation's to judge
/// (`OpenLibri.apply`).
List<JustReleasedCandidate> justReleasedCandidates(
  Library library,
  AppSettings settings, {
  required DateTime today,
  DeviceDates dates = DeviceDates.none,
}) {
  final day = DateTime(today.year, today.month, today.day);
  final from = OpenLibri.monthBefore(day);
  bool counts(DateTime? released) =>
      released != null && !released.isAfter(day) && !released.isBefore(from);
  final result = <JustReleasedCandidate>[];
  for (final entry in library.entries) {
    if (entry.usesSeasons) {
      for (final season in entry.seasons ?? const <Season>[]) {
        final released = exactDay(season.released);
        if (!counts(released) || !_seasonWaits(entry, season, settings)) {
          continue;
        }
        result.add(
          JustReleasedCandidate(
            id: entry.id,
            season: season.season,
            released: released!,
            title: '${entry.title} season ${season.season}',
          ),
        );
      }
      continue;
    }
    final released = exactDay(countedRelease(entry, settings, dates));
    if (entry.status != EntryStatus.want || !counts(released)) continue;
    result.add(
      JustReleasedCandidate(
        id: entry.id,
        released: released!,
        title: entry.title,
      ),
    );
  }
  for (final part in dates.parts) {
    // New episodes with no place in the show's split have no season to
    // wait on: Coming soon lists them, Just released does not.
    if (part.isUnplaced) continue;
    final released = exactDay(part.released);
    if (!counts(released)) continue;
    final show = library.entryById(part.entryId);
    if (show == null || !show.usesSeasons) continue;
    final season = show.seasons
        ?.where((s) => s.season == part.season)
        .firstOrNull;
    if (season == null || !_partWaits(show, season, settings)) continue;
    result.add(
      JustReleasedCandidate(
        id: show.id,
        season: part.season,
        part: part.part,
        released: released!,
        title: '${show.title} season ${part.season} part ${part.part}',
      ),
    );
  }
  return result;
}

/// Everything in [library] whose exact release day has come by [today],
/// whatever its status: its key and that day.
Map<String, DateTime> _exactOut(
  Library library,
  AppSettings settings,
  DeviceDates dates,
  DateTime today,
) {
  final days = <String, DateTime>{};
  void note(String key, Released? released) {
    final day = exactDay(released);
    if (day != null && !day.isAfter(today)) days[key] = day;
  }

  for (final entry in library.entries) {
    if (entry.usesSeasons) {
      for (final season in entry.seasons ?? const <Season>[]) {
        note(JustReleasedItem.keyOf(entry.id, season.season), season.released);
      }
    } else {
      note(entry.id, countedRelease(entry, settings, dates));
    }
  }
  for (final part in dates.parts) {
    if (part.isUnplaced) continue;
    note(
      JustReleasedItem.keyOf(part.entryId, part.season, part.part),
      part.released,
    );
  }
  return days;
}

/// The titles a daily check found late: candidates of [after] (the library
/// once the check has written its dates) that had no exact date already
/// out in [before] (the library the check started from). "2026-12" that
/// got a day already past, a date moved back, a season added with its day
/// behind it, a movie's digital date recorded already past with only an
/// old cinema date known before ([datesBefore] and [datesAfter], the
/// device's dates around the check). They count
/// from [today], the day they are found (`AddJustReleased`).
List<JustReleasedCandidate> lateFound(
  Library before,
  Library after,
  AppSettings settings, {
  required DateTime today,
  DeviceDates datesBefore = DeviceDates.none,
  DeviceDates? datesAfter,
}) {
  final day = DateTime(today.year, today.month, today.day);
  final known = _exactOut(before, settings, datesBefore, day);
  final from = OpenLibri.monthBefore(day);
  return [
    for (final c in justReleasedCandidates(
      after,
      settings,
      today: day,
      dates: datesAfter ?? datesBefore,
    ))
      // Out within the month before the check: it had its turn. Out longer
      // ago by the date known then (a movie's cinema date, before its
      // digital date was recorded) is as good as not out.
      if (known[c.key] case final was? when !was.isBefore(from))
        ...const <JustReleasedCandidate>[]
      else
        c,
  ];
}

/// The keys of the [items] that no longer wait in [library]: the entry is
/// gone, or no longer Want; the season is gone or has been started, or its
/// show dropped. With [previous], the library before the change, also an
/// entry that has been added to a plan since (being in a plan already when
/// it came out is no reason to hide it).
List<String> noLongerWaiting(
  Iterable<JustReleasedItem> items,
  Library library, {
  Library? previous,
}) {
  Set<String> planned(Library l) => {
    for (final plan in l.plans)
      for (final item in plan.items) item.entry,
  };
  final newlyPlanned = previous == null
      ? const <String>{}
      : planned(library).difference(planned(previous));
  final gone = <String>[];
  for (final item in items) {
    if (!item.isKnown) continue;
    final entry = library.entryById(item.id);
    final bool waits;
    if (entry == null) {
      waits = false;
    } else if (item.season case final number?) {
      final season = entry.seasons
          ?.where((s) => s.season == number)
          .firstOrNull;
      waits =
          season != null &&
          entry.status != EntryStatus.dnf &&
          (item.part == null
              ? season.status == null || season.status == EntryStatus.want
              // A part's season is often under way already: only finishing
              // or dropping it takes the part off.
              : season.status != EntryStatus.done &&
                    season.status != EntryStatus.dnf);
    } else {
      waits = entry.status == EntryStatus.want;
    }
    if (!waits || newlyPlanned.contains(item.id)) gone.add(item.key);
  }
  return gone;
}
