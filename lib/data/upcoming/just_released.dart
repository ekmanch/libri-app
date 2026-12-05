import '../lookup/season_check.dart';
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

/// The exact day of [released], or null for a year or a month alone: only
/// an exact date counts.
DateTime? exactDay(Released? released) =>
    released == null || released.day == null
    ? null
    : DateTime(released.year, released.month!, released.day!);

/// Whether Upcoming releases follows [show] for new seasons: linked to a
/// lookup, not dropped, the checks on and the show not unticked.
bool followsShow(Entry show, AppSettings settings) =>
    settings.upcomingEnabled &&
    SeasonCheck.isAsked(show) &&
    show.status != EntryStatus.dnf &&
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

/// Every title of [library] that came out with an exact date in the month
/// up to [today]: an entry set Want, and a season not started yet of a
/// show or anime series that Upcoming releases follows (or that is set
/// Want). Whether one came out since Libri was last opened is the
/// operation's to judge (`OpenLibri.apply`).
List<JustReleasedCandidate> justReleasedCandidates(
  Library library,
  AppSettings settings, {
  required DateTime today,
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
    final released = exactDay(entry.released);
    if (entry.status != EntryStatus.want || !counts(released)) continue;
    result.add(
      JustReleasedCandidate(
        id: entry.id,
        released: released!,
        title: entry.title,
      ),
    );
  }
  return result;
}

/// The keys of everything in [library] whose exact release day has come by
/// [today], whatever its status.
Set<String> _exactOut(Library library, DateTime today) {
  final keys = <String>{};
  bool out(Released? released) {
    final day = exactDay(released);
    return day != null && !day.isAfter(today);
  }

  for (final entry in library.entries) {
    if (entry.usesSeasons) {
      for (final season in entry.seasons ?? const <Season>[]) {
        if (out(season.released)) {
          keys.add(JustReleasedItem.keyOf(entry.id, season.season));
        }
      }
    } else if (out(entry.released)) {
      keys.add(entry.id);
    }
  }
  return keys;
}

/// The titles a daily check found late: candidates of [after] (the library
/// once the check has written its dates) that had no exact date already
/// out in [before] (the library the check started from). "2026-12" that
/// got a day already past, a date moved back, a season added with its day
/// behind it. They count from [today], the day they are found
/// (`AddJustReleased`).
List<JustReleasedCandidate> lateFound(
  Library before,
  Library after,
  AppSettings settings, {
  required DateTime today,
}) {
  final day = DateTime(today.year, today.month, today.day);
  final known = _exactOut(before, day);
  return [
    for (final c in justReleasedCandidates(after, settings, today: day))
      if (!known.contains(c.key)) c,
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
          (season.status == null || season.status == EntryStatus.want);
    } else {
      waits = entry.status == EntryStatus.want;
    }
    if (!waits || newlyPlanned.contains(item.id)) gone.add(item.key);
  }
  return gone;
}
