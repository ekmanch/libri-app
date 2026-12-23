import 'package:freezed_annotation/freezed_annotation.dart';

import 'entry_status.dart';
import 'released.dart';

part 'season.freezed.dart';
part 'season.g.dart';

/// Whether something is out, as far as is known. A missing date alone says
/// neither (DESIGN.md section 8; owner's decision, 2026-12-23). The desktop
/// has the same three (`Standing`); both run `coming_titles.json`.
enum Standing {
  out,
  ahead,

  /// No date, and nothing else that tells.
  unknown;

  static Standing of(Released released, DateTime today) =>
      released.isReleasedOn(today) ? Standing.out : Standing.ahead;
}

/// Whether [status] says the owner has started it: then it is out, whatever
/// its date says.
bool isStarted(EntryStatus? status) => switch (status) {
  EntryStatus.inProgress || EntryStatus.done || EntryStatus.dnf => true,
  _ => false,
};

/// One season of a show entry. [season] is the season's number, unique
/// within the show; seasons are kept in number order. [status] is null when
/// not set. A show's own status comes from its seasons ([showStatus]), and
/// a show with one season shares one status with it ([settle]).
///
/// [fresh] (`"new"` in the file) is true on a season the daily check added
/// after the show was in the library, until the season gets a status.
/// [manual] is true on a season added in the form (or kept when the lookup
/// dropped it), which the daily check never removes. Both are written only
/// while true.
@freezed
abstract class Season with _$Season {
  const Season._();

  const factory Season({
    required int season,
    @ReleasedConverter() Released? released,
    EntryStatus? status,
    @JsonKey(name: 'new', includeIfNull: false) bool? fresh,
    @JsonKey(includeIfNull: false) bool? manual,
  }) = _Season;

  factory Season.fromJson(Map<String, Object?> json) => _$SeasonFromJson(json);

  /// Whether the season is out on [today], among the show's [seasons]. With
  /// a date, by the date. Without one it is out once it was started or a
  /// later season is; a season typed in by hand is not known; any other is
  /// one a lookup lists without a date, which it does only for a season that
  /// is announced ([listable]).
  Standing standing(List<Season> seasons, DateTime today) {
    if (released case final released?) return Standing.of(released, today);
    final laterOut = seasons.any(
      (s) =>
          s.season > season &&
          (s.released?.isReleasedOn(today) ?? isStarted(s.status)),
    );
    if (isStarted(status) || laterOut) return Standing.out;
    return isManual ? Standing.unknown : Standing.ahead;
  }

  /// Known to be out.
  bool isOut(List<Season> seasons, DateTime today) =>
      standing(seasons, today) == Standing.out;

  /// Known to be still to come.
  bool isAhead(List<Season> seasons, DateTime today) =>
      standing(seasons, today) == Standing.ahead;

  /// Shown with a "New" label, and the show with a "New season" badge: a
  /// season the daily check added, once it is out, until it has a status.
  bool isNewOn(List<Season> seasons, DateTime today) =>
      fresh == true && status == null && isOut(seasons, today);

  bool get isManual => manual == true;

  /// The seasons of [fetched] that belong in the library: every numbered
  /// season, in number order, without status or marks; specials (season 0)
  /// are left out. One without a date is an announced season (the sources
  /// leave out those that are not), but for the split [from] a TMDB episode
  /// group (`tmdb:group:`), which a user made and which announces nothing:
  /// there it needs a dated one after it.
  static List<Season> listable(Iterable<Season> fetched, {String? from}) {
    final group = from?.startsWith('tmdb:group:') ?? false;
    var last = 0;
    for (final s in fetched) {
      if (s.released != null && s.season > last) last = s.season;
    }
    return [
      for (final s in [
        ...fetched,
      ]..sort((a, b) => a.season.compareTo(b.season)))
        if (s.season > 0 && (s.released != null || !group || s.season < last))
          Season(season: s.season, released: s.released),
    ];
  }

  /// A show's seasons and its status, made to agree: the one place that
  /// says how the two go together, used by every change to a show
  /// ([Entry.withSeasons]) and by the screens ([Entry.settledSeasons]).
  ///
  /// A show with exactly one season is the same thing as its season, so
  /// they have one status: the season's, or the show's ([status]) while the
  /// season has none, which the season then takes. With more seasons the
  /// seasons stay as they are, not set included, and the show's status is
  /// [showStatus]. The desktop has the same rule (`Season::settle`); both
  /// run `season_status.json`.
  static ({List<Season> seasons, EntryStatus status}) settle(
    List<Season> seasons,
    EntryStatus status,
    DateTime today,
  ) {
    if (seasons.isEmpty) return (seasons: seasons, status: status);
    if (seasons.length > 1) {
      return (seasons: seasons, status: showStatus(seasons, today));
    }
    final only = seasons.single;
    if (only.status case final own?) return (seasons: seasons, status: own);
    return (
      seasons: [only.copyWith(status: status, fresh: null)],
      status: status,
    );
  }

  /// A show's status from its seasons. A show with one season has that
  /// season's status (Want while not set). With more, only seasons that
  /// are not still to come and have a status count: any In progress is In progress; else
  /// any DNF is DNF; all Done is Done; anything else (Done and Want
  /// together, all Want, nothing set) is Want. Only a season In progress
  /// makes the show In progress.
  static EntryStatus showStatus(List<Season> seasons, DateTime today) {
    if (seasons.length == 1) return seasons.single.status ?? EntryStatus.want;
    final set = {
      for (final s in seasons)
        if (s.status != null && !s.isAhead(seasons, today)) s.status!,
    };
    if (set.isEmpty) return EntryStatus.want;
    if (set.contains(EntryStatus.inProgress)) return EntryStatus.inProgress;
    if (set.contains(EntryStatus.dnf)) return EntryStatus.dnf;
    if (set.length == 1 && set.single == EntryStatus.done) {
      return EntryStatus.done;
    }
    return EntryStatus.want;
  }
}

/// Today for the season rules, so the tests can fix the day.
DateTime Function() seasonClock = DateTime.now;
