import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/entry.dart';
import '../models/entry_kind.dart';
import '../models/entry_status.dart';
import '../models/library.dart';
import '../models/media_type.dart';
import '../models/released.dart';
import '../models/season.dart';
import '../models/season_span.dart';
import '../models/season_split.dart';
import '../operations/entry_operations.dart';
import '../operations/library_operation.dart';
import '../operations/season_operations.dart';
import '../storage/json_file.dart';
import '../upcoming/check_control.dart';
import 'found_split.dart';
import 'lookup_failure.dart';
import 'lookup_service.dart';
import 'lookup_source.dart';
import 'season_parts.dart';

/// What the daily check keeps on the device (never in `library.json`):
/// the day it last ran, and the seasons it found missing from the lookup
/// on that run, as `"<entry id>#<season>"`.
abstract class SeasonCheckStore {
  Future<DateTime?> lastRun();

  Future<Set<String>> missing();

  Future<void> recordRun(DateTime day, Set<String> missing);
}

/// `season_check.json` under the cache folder:
/// `{"checked": "2026-10-18", "missing": ["shows/carrie-2026#2"]}`. A
/// cleared cache only means one extra check, and a dropped season waiting
/// one more day.
class FileSeasonCheckStore implements SeasonCheckStore {
  FileSeasonCheckStore(Directory cache)
    : _file = JsonFile(
        File('${cache.path}${Platform.pathSeparator}season_check.json'),
      );

  final JsonFile _file;

  @override
  Future<DateTime?> lastRun() async {
    final checked = (await _file.read())?['checked'];
    return checked is String ? DateTime.tryParse(checked) : null;
  }

  @override
  Future<Set<String>> missing() async {
    final missing = (await _file.read())?['missing'];
    return {
      if (missing is List)
        for (final key in missing)
          if (key is String) key,
    };
  }

  @override
  Future<void> recordRun(DateTime day, Set<String> missing) => _file.write({
    'checked':
        '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}',
    'missing': [...missing]..sort(),
  });
}

class MemorySeasonCheckStore implements SeasonCheckStore {
  DateTime? _day;
  Set<String> _missing = {};

  @override
  Future<DateTime?> lastRun() async => _day;

  @override
  Future<Set<String>> missing() async => _missing;

  @override
  Future<void> recordRun(DateTime day, Set<String> missing) async {
    _day = day;
    _missing = missing;
  }
}

/// A season the lookup dropped that has a status, so the user is asked
/// whether to keep it (Show & seasons › Announced season dropped).
typedef DroppedSeason = ({String entryId, int season, EntryStatus status});

/// What one daily check found: operations to apply at once, and seasons
/// to ask about; [complete] when every show it set out to ask answered
/// (no lookup offline or rate limited, not stopped), false for a check
/// that did not run.
typedef SeasonCheckResult = ({
  List<LibraryOperation> operations,
  List<DroppedSeason> dropped,
  bool complete,
});

/// The daily check (DESIGN.md 10c). Once a day it asks the lookup about
/// every show linked to TMDB, and every anime linked to AniList (or, with
/// no AniList id, to a TMDB show) that is not a movie, that is not DNF (a
/// seasonal-only one too; the scheduler leaves out the shows unticked
/// under Settings › Upcoming releases, as the desktop does: decided
/// 2026-12-05 for both apps):
///
/// - An anime stored without a kind learns it from the lookup: a movie is
///   marked so and left alone from then on; a series is marked so and gets
///   its seasons like a show.
/// - An anime series without its TMDB show (`Entry.tmdb`) gets the one the
///   lookup finds ([SetTmdbShow]).
/// - The seasons are read in the split the show's are in ([_inSplit]:
///   its `seasons_from`, or the split its seasons' shape fits); the check
///   never re-splits or merges. A show with no seasons yet gets the split
///   Libri picks on its own, written as its `seasons_from`. Seasons set by
///   hand (every season manual) are not asked about.
/// - A split told by the seasons' shape (seasons and no `seasons_from`)
///   is recorded in [splits] (`found_splits.json`), for the next change
///   saved to the show to write as its `seasons_from`; the check makes no
///   change just to write it.
/// - Seasons numbered above the show's highest that have a date are added,
///   marked New on a show that had seasons; a show that had none gets them
///   quietly, its own date dropped and its status carried over.
/// - Seasons not out yet that Libri added get the lookup's new date.
/// - A season not out yet that Libri added, missing from the lookup or on
///   a show marked Canceled there on two checks in a row, is removed when
///   it has no status, and asked about when it has one.
/// - A show whose stored status differs from what its seasons give (a
///   season has come out) gets it written.
/// - An anime series in AniList's own split (its `seasons_from`, or the
///   split told by its seasons' shape) has the parts of its seasons still
///   to come recorded in [parts] (`season_parts.json`), for Coming soon's
///   "Season 3, Part 2" rows; in any other split (TMDB's, or set by hand)
///   no numbered part is recorded and those it had go. A show not asked
///   keeps its parts, a show gone from the library loses them.
/// - A show in a split that is not its provider's own has the episodes
///   the provider dates that the split has no season for recorded there
///   too, without a number, for a "New episodes" row
///   ([ComingPart.newEpisodes]): a season or a part is only ever numbered
///   in the entry's split, and no season is added for these.
///
/// Seasons added in the form, kept when asked, or already out are never
/// removed. The day is recorded only when no lookup was offline or rate
/// limited, so a check without a connection runs again on the next open.
///
/// A show whose split just changed is asked again at once ([run]'s
/// `again`), so what is coming is recorded in the new split and not in
/// the show's week ([splitChange]).
class SeasonCheck {
  SeasonCheck({
    required this.lookups,
    required this.store,
    ComingPartsStore? parts,
    FoundSplitStore? splits,
  }) : parts = parts ?? MemoryComingPartsStore(),
       splits = splits ?? MemoryFoundSplitStore();

  final LookupService lookups;
  final SeasonCheckStore store;

  /// The coming parts of seasons as last recorded.
  final ComingPartsStore parts;

  /// The split each show's seasons were found to be in from their shape,
  /// for a show that names none, until its next change writes it.
  final FoundSplitStore splits;

  bool _running = false;

  static const SeasonCheckResult _none = (
    operations: <LibraryOperation>[],
    dropped: <DroppedSeason>[],
    complete: false,
  );

  /// The show [operation] moves into another split, when it is an edit
  /// ([UpdateEntry]) of a show or anime series in [before] that changes
  /// its `seasons_from`, its TMDB show or its lookup id; null for anything
  /// else. What is coming was recorded in the old split, so the show is
  /// asked again at once ([run]'s `again`; the desktop's `App::resplit`).
  static String? splitChange(LibraryOperation operation, Library before) {
    if (operation is! UpdateEntry) return null;
    final entry = operation.entry;
    if (!entry.usesSeasons) return null;
    final old = before.entryById(entry.id);
    if (old == null) return null;
    return old.seasonsFrom != entry.seasonsFrom ||
            old.tmdb != entry.tmdb ||
            old.source != entry.source
        ? entry.id
        : null;
  }

  /// The show an operation of the check is about.
  static String? showOf(LibraryOperation operation) => switch (operation) {
    AddSeasons(:final entryId) ||
    SetSeasonDates(:final entryId) ||
    RemoveSeason(:final entryId) ||
    RefreshShowStatus(:final entryId) ||
    SetKind(:final entryId) ||
    SetTmdbShow(:final entryId) => entryId,
    _ => null,
  };

  /// Whether the check asks the lookup about [entry]: a show linked to
  /// TMDB, or an anime linked to AniList or a TMDB show that is not a movie
  /// (a series, or one whose kind is not known yet), that is not DNF. A
  /// DNF show is never asked, not even once for its first seasons; a
  /// seasonal-only one is asked like any other.
  static bool isAsked(Entry entry) {
    final source = entry.source ?? '';
    final linked = switch (entry.type) {
      MediaType.shows => source.startsWith('tmdb:tv:'),
      MediaType.anime =>
        entry.kind != EntryKind.movie &&
            (source.startsWith('anilist:') || source.startsWith('tmdb:tv:')),
      _ => false,
    };
    return linked && entry.status != EntryStatus.dnf;
  }

  static String _key(String entryId, int season) => '$entryId#$season';

  /// Runs the check when it is due today (always with [force]: Check now),
  /// asking about every show [isAsked], or with [include] only those it
  /// says (the scheduler's daily and weekly shares, DESIGN.md 10c: the
  /// rest keep what the last run knew). [control] hears of each show asked
  /// and can stop the run, which then records no day.
  ///
  /// The shows in [again] (entry ids: those whose split, TMDB show or
  /// lookup id just changed, [splitChange]) are asked whatever [include]
  /// says and even when the check ran today already; then they alone are
  /// asked, and the day recorded stays the one it was. With [daily] false
  /// the run is never the day's check: it asks [again] alone (the
  /// scheduler on mobile data with Only on Wi-Fi on). A season of such a
  /// show missing now is noted but never counted as its second miss, so
  /// nothing is removed or asked about for being asked twice in a day.
  Future<SeasonCheckResult> run(
    Library library,
    DateTime now, {
    bool force = false,
    bool daily = true,
    bool Function(Entry show)? include,
    Set<String> again = const {},
    CheckControl? control,
  }) async {
    if (_running) return _none;
    final today = DateTime(now.year, now.month, now.day);
    final last = await store.lastRun();
    final ranToday = last != null && !last.isBefore(today);
    // The day's check, or only the shows to ask again.
    final isDaily = daily && (force || !ranToday);
    if (!isDaily && again.isEmpty) return _none;
    bool asks(Entry show) =>
        again.contains(show.id) ||
        (isDaily && (include == null || include(show)));
    final ctl = control ?? CheckControl.none;
    _running = true;
    try {
      final previous = await store.missing();
      final missing = <String>{};
      final operations = <LibraryOperation>[];
      final dropped = <DroppedSeason>[];
      final touched = <String>{};
      final kept = await parts.read();
      final ids = {for (final e in library.entries) e.id};
      final coming = [
        for (final p in kept)
          if (ids.contains(p.entryId)) p,
      ];
      var partsChanged = coming.length != kept.length;
      final foundBefore = await splits.read();
      final found = {...foundBefore};
      var complete = true;
      for (final show in library.entries.where(isAsked)) {
        if (!asks(show)) {
          // Not this show's day: what was missing stays missing.
          missing.addAll(previous.where((k) => k.startsWith('${show.id}#')));
          continue;
        }
        if (ctl.cancelled) {
          complete = false;
          break;
        }
        final source = lookups.sourceOf(show.source!);
        if (source == null || !source.isConfigured) continue;
        // Seasons set by hand (Add / edit entry › Split into: Set by hand):
        // no source touches them.
        if (show.seasonsByHand) {
          found.remove(show.id);
          ctl.tick();
          continue;
        }
        final anime = show.type == MediaType.anime;
        final ShowSeasons? fetched;
        _InSplit? inSplit;
        try {
          fetched = await source.seasons(show.source!, anime: anime);
          if (fetched != null &&
              (!anime || (show.kind ?? fetched.kind) == EntryKind.series)) {
            inSplit = await _inSplit(source, show, fetched, today);
          }
        } on LookupException catch (e) {
          if (e.failure == LookupFailure.offline ||
              e.failure == LookupFailure.rateLimited) {
            complete = false;
            break;
          }
          // Not found or a bad answer: nothing learned, so a season it
          // missed before stays missed. A server error (5xx) is not an
          // answer either, and leaves the day's check to run again.
          if (e.isTransient) complete = false;
          missing.addAll(previous.where((k) => k.startsWith('${show.id}#')));
          ctl.tick();
          continue;
        }
        ctl.tick();
        if (fetched == null) continue;
        // An anime stored without a kind: the lookup's. A movie has no
        // seasons to add; a series goes on like a show.
        if (anime && show.kind == null) {
          final kind = fetched.kind;
          if (kind == null) continue;
          operations.add(SetKind(show.id, kind));
          if (kind == EntryKind.movie) continue;
        }
        // An anime series without its TMDB show (the episode titles come
        // from there): the lookup's, written so every device reads the same.
        if (anime &&
            show.tmdb == null &&
            (show.kind ?? fetched.kind) == EntryKind.series) {
          if (await source.tmdbShow(show.source!) case final linked?) {
            operations.add(SetTmdbShow(show.id, linked));
          }
        }
        // The split the seasons are in could not be told: the show is
        // left as it is until a split is picked in the form.
        if (inSplit == null) {
          missing.addAll(previous.where((k) => k.startsWith('${show.id}#')));
          continue;
        }
        // A split told by the seasons' shape is kept for the show's next
        // change to write, so it is not guessed again.
        if (inSplit.found case final from?) {
          found[show.id] = from;
        } else {
          found.remove(show.id);
        }
        // The coming parts of its seasons, in the lookup's own split only
        // (a part is its own season elsewhere): the split the seasons are
        // in, not the one the entry happens to name or leave out.
        if (anime && inSplit.own) {
          final found = await source.seasonParts(show.source!);
          final mine = [
            for (final p in found)
              ComingPart(
                entryId: show.id,
                season: p.season,
                part: p.part,
                released: p.released,
              ),
          ];
          final before = [
            for (final p in coming)
              if (p.entryId == show.id) p,
          ];
          // The lookup lists a part only until it is out. One that came
          // out in the last month stays recorded, for Just released
          // (DESIGN.md 10c); Coming soon lists only what is still ahead.
          final oldest = DateTime(today.year, today.month - 1, today.day);
          mine.insertAll(0, [
            for (final p in before)
              if (p.released.day != null &&
                  p.released.isReleasedOn(today) &&
                  !p.released.availableFrom.isBefore(oldest) &&
                  !mine.any((m) => m.season == p.season && m.part == p.part))
                p,
          ]);
          if (!listEquals(before, mine)) {
            coming
              ..removeWhere((p) => p.entryId == show.id)
              ..addAll(mine);
            partsChanged = true;
          }
        } else {
          // In another split a source's "season 3, part 2" is not this
          // show's season 3: no numbered part is recorded, and those it
          // had go. Episodes the source dates that the split has no
          // season for are recorded without a number ("New episodes").
          final before = [
            for (final p in coming)
              if (p.entryId == show.id) p,
          ];
          List<ComingPart> mine;
          try {
            mine = [?await _newEpisodes(source, show, fetched, inSplit, today)];
          } on LookupException {
            // No answer about the parts: the show keeps what it had.
            mine = before;
          }
          if (!listEquals(before, mine)) {
            coming
              ..removeWhere((p) => p.entryId == show.id)
              ..addAll(mine);
            partsChanged = true;
          }
        }
        final existing = show.seasons ?? const <Season>[];
        final highest = existing.isEmpty ? 0 : existing.last.season;
        final listed = {for (final s in inSplit.seasons) s.season: s};

        final lookedUp = Season.listable(
          inSplit.seasons,
          from: show.seasonsFrom ?? inSplit.from ?? inSplit.found,
        );
        final added = [
          for (final s in lookedUp)
            if (s.season > highest &&
                // Nothing of a canceled show is on its way.
                !(fetched.canceled && s.isAhead(lookedUp, today)))
              existing.isEmpty ? s : s.copyWith(fresh: true),
        ];
        if (added.isNotEmpty) {
          operations.add(
            AddSeasons(
              show.id,
              added,
              from: existing.isEmpty ? inSplit.from : null,
            ),
          );
        }

        final redated = <Season>[];
        for (final s in existing) {
          if (s.isManual || !s.isAhead(existing, today)) continue;
          final date = listed[s.season]?.released;
          if (date != null && date != s.released) {
            redated.add(Season(season: s.season, released: date));
          }
        }
        if (redated.isNotEmpty) {
          operations.add(SetSeasonDates(show.id, redated));
        }

        for (final s in existing) {
          if (s.isManual || !s.isAhead(existing, today)) continue;
          if (!fetched.canceled && listed.containsKey(s.season)) continue;
          final key = _key(show.id, s.season);
          missing.add(key);
          if (!previous.contains(key) || again.contains(show.id)) continue;
          if (s.status case final status?) {
            dropped.add((entryId: show.id, season: s.season, status: status));
          } else {
            operations.add(RemoveSeason(show.id, s.season));
          }
        }
        if (added.isNotEmpty || redated.isNotEmpty) touched.add(show.id);
      }
      if (complete) {
        // A show whose status its seasons no longer give: a season came
        // out. The operations above write it already for their shows.
        for (final show in library.entries) {
          if (!touched.contains(show.id) && hasStaleShowStatus(show, today)) {
            operations.add(RefreshShowStatus(show.id));
          }
        }
        // Asking a show again is not the day's check: the day stays.
        if (isDaily) {
          await store.recordRun(today, missing);
        } else if (last != null) {
          await store.recordRun(last, missing);
        }
      }
      if (partsChanged) await parts.write(coming);
      // Only shows still without a split have one waiting to be written.
      found.removeWhere(
        (id, _) => !(library.entryById(id)?.lacksSplit ?? false),
      );
      if (!mapEquals(found, foundBefore)) await splits.write(found);
      return (operations: operations, dropped: dropped, complete: complete);
    } finally {
      _running = false;
    }
  }

  /// The episodes on their way that [show]'s split has no season for, for
  /// a show in a split that is not the provider's own (section 10c;
  /// owner's decision, 2026-12-05): the earliest season of the provider's
  /// own list ([regular]) or later part of one ([LookupSource.seasonParts])
  /// that is dated, not out, and dated unlike every season still to come
  /// of the split and of the show ([sameRelease]). A source's number never
  /// leaves here: the row is "New episodes" with the date. Null when the
  /// split places everything.
  Future<ComingPart?> _newEpisodes(
    LookupSource source,
    Entry show,
    ShowSeasons regular,
    _InSplit inSplit,
    DateTime today,
  ) async {
    final found = <Released>[
      for (final s in regular.seasons)
        if (s.season > 0)
          if (s.released case final date? when !date.isReleasedOn(today)) date,
      if (show.type == MediaType.anime)
        for (final p in await source.seasonParts(show.source!))
          if (!p.released.isReleasedOn(today)) p.released,
    ];
    final placed = [
      for (final s in [...inSplit.seasons, ...?show.seasons])
        if (s.released case final date? when !date.isReleasedOn(today)) date,
    ];
    Released? first;
    for (final date in found) {
      if (placed.any((p) => sameRelease(date, p))) continue;
      if (first == null || date.availableFrom.isBefore(first.availableFrom)) {
        first = date;
      }
    }
    return first == null
        ? null
        : ComingPart.newEpisodes(entryId: show.id, released: first);
  }

  /// Whether two sources' dates are the same release: an unknown date is
  /// any; two exact days within a week of each other (the sources differ
  /// by a time zone, or by a premiere and its broadcast); else agreeing as
  /// far as both go ([SeasonSplit.agree]).
  static bool sameRelease(Released a, Released? b) {
    if (b == null) return true;
    if (a.day != null && b.day != null) {
      return a.availableFrom.difference(b.availableFrom).inDays.abs() <= 7;
    }
    return SeasonSplit.agree(a, b);
  }

  /// The seasons of [show] as the split its seasons are in has them now,
  /// the split's id to write with a show's first seasons (section 10c),
  /// whether the split is the provider's own list, and the split's id when
  /// it was told by the seasons' shape. [regular] is the provider's own
  /// list, read already.
  ///
  /// - `seasons_from` names the split: that split's seasons, or null when
  ///   the provider no longer has it (nothing learned).
  /// - No seasons yet: the split Libri picks on its own
  ///   ([SeasonSplit.automatic]) among every split the sources offer, its
  ///   id written with the seasons; the provider's own list when there
  ///   are none.
  /// - Seasons from before splits: the provider's own list when it fits
  ///   them ([SeasonSplit.fits]); for an anime that fits with seasons
  ///   beyond them, the TMDB show's own list is asked for first, in case
  ///   it fits exactly (seasons still the TMDB show's one season, not
  ///   AniList's two: adding AniList's would re-split them by stealth),
  ///   else the own list stands and its new seasons are added; when the
  ///   own list does not fit at all, the split among every one the sources
  ///   offer that fits best ([SeasonSplit.fitting]), else null and the
  ///   show is left alone.
  ///
  /// Checks never re-split or merge: they update and add within the split
  /// found here.
  Future<_InSplit?> _inSplit(
    LookupSource source,
    Entry show,
    ShowSeasons regular,
    DateTime today,
  ) async {
    final anime = show.type == MediaType.anime;
    final existing = show.seasons ?? const <Season>[];
    bool isOwn(SeasonSplit s) => s.ids.any(source.isOwnSplit);
    List<Season> seasonsOf(SeasonSplit s) =>
        isOwn(s) ? regular.seasons : s.toSeasons();
    _InSplit ownList({String? found}) =>
        (seasons: regular.seasons, from: null, own: true, found: found);
    // The own list, told by the seasons' shape.
    final ownId = SeasonSplit.regularIdOf(show.source!);
    _InSplit other(List<Season> seasons, {String? found}) =>
        (seasons: seasons, from: null, own: false, found: found);

    if (show.seasonsFrom case final from?) {
      if (source.isOwnSplit(from)) return ownList();
      final split = await source.splitSeasons(
        show.source!,
        from,
        anime: anime,
        tmdb: show.tmdb,
      );
      return split == null ? null : other(split.seasons);
    }
    Future<List<SeasonSplit>> splits() async {
      final found = await source.seasonSplits(show.source!, tmdb: show.tmdb);
      return found == null ? const [] : SeasonSplit.distinct(found);
    }

    if (existing.isEmpty) {
      final auto = SeasonSplit.automatic(await splits());
      if (auto == null) return ownList();
      return (
        seasons: seasonsOf(auto),
        from: auto.id,
        own: isOwn(auto),
        found: null,
      );
    }
    final own = SeasonSplit(
      ids: const ['own'],
      seasons: [
        for (final s in Season.listable(regular.seasons))
          SeasonSpan(season: s.season, released: s.released),
      ],
    );
    final fitsOwn = own.fits(existing, today);
    // A show has one regular list, TMDB's: nothing else could fit it
    // exactly, so the groups are not read for it.
    if (fitsOwn && (!anime || own.beyond(existing) == 0)) {
      return ownList(found: ownId);
    }
    final all = await splits();
    if (fitsOwn) {
      for (final s in all) {
        if (!isOwn(s) &&
            s.ids.any(SeasonSplit.isRegular) &&
            s.fits(existing, today) &&
            s.beyond(existing) == 0) {
          return other(s.toSeasons(), found: s.id);
        }
      }
      return ownList(found: ownId);
    }
    final fit = SeasonSplit.fitting(all, existing, today);
    if (fit == null) return null;
    return isOwn(fit)
        ? ownList(found: ownId ?? fit.id)
        : other(fit.toSeasons(), found: fit.id);
  }
}

/// What [SeasonCheck._inSplit] tells of a show: its [seasons] in the split
/// they are in; [from], that split's id when it is to be written with the
/// show's first seasons; [own], whether it is the provider's own list, the
/// only one the later parts of a season are numbered in; and [found], the
/// split's id when it was worked out from the seasons' shape (seasons and
/// no `seasons_from`), for the show's next change to write.
typedef _InSplit = ({
  List<Season> seasons,
  String? from,
  bool own,
  String? found,
});
