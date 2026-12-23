import 'package:freezed_annotation/freezed_annotation.dart';

import 'book_format.dart';
import 'date_only_converter.dart';
import 'entry_status.dart';
import 'media_type.dart';
import 'entry_kind.dart';
import 'released.dart';
import 'season.dart';
import 'series.dart';
import 'tag_category.dart';
import 'track.dart';

part 'entry.freezed.dart';
part 'entry.g.dart';

/// One title in the library, of any type.
///
/// The field order here is the key order in `library.json`. Common fields are
/// always written, even when null, so an edit changes as few lines as
/// possible. Type-specific fields are omitted when absent.
@freezed
abstract class Entry with _$Entry {
  const Entry._();

  const factory Entry({
    required String id,
    required MediaType type,
    required String title,
    @ReleasedConverter() Released? released,
    String? creator,
    required EntryStatus status,
    int? rating,
    @Default([]) List<String> tags,

    /// Which of a tag's categories apply here, for a tag that is in more
    /// than one category of the tag list: "#clint-eastwood" as a director,
    /// an actor, or both. Keyed by tag, each a non-empty list in category
    /// order; only such tags have an entry, so the key is left out when the
    /// entry has none. A tag in one category never has an entry here. A tag
    /// in several that has none (a file edited by hand) counts in all of
    /// them.
    @JsonKey(name: 'tag_categories', includeIfNull: false)
    Map<String, List<TagCategory>>? tagCategories,
    @Default('') String note,
    @Default('') String description,
    @JsonKey(name: 'seasonal_only') @Default(false) bool seasonalOnly,
    @DateOnlyConverter() required DateTime added,

    /// The lookup id, "tmdb:movie:603", "deezer:album:302127",
    /// "openlibrary:OL45804W", or null until a match is picked in
    /// Add / edit entry › New entry: pick a match or "Look up again". Always
    /// written, like `rating`. Covers for entries without one are matched on
    /// the device and never stored here; an album without one is never
    /// matched by itself, only suggested a match that the owner connects
    /// (section 10c). Changing the type clears it; editing the title never
    /// does.
    String? source,

    /// For an anime that is not a movie: the TMDB show its episode titles
    /// come from, "tmdb:tv:209867" (section 10c), so every device reads
    /// the same show. Found when the anime is picked or looked up again,
    /// or by the daily check; left out while there is none. Changing the
    /// type clears it.
    @JsonKey(includeIfNull: false) String? tmdb,

    /// The lookup id of another match whose cover the entry shows (Add /
    /// edit entry › Pick a cover), "itunes:123456" or an Open Library
    /// edition, "openlibrary:OL7518154M"; or one of the owner's own files
    /// in the library repo, "repo:movies/the-mummy-1999.a3f9c2e.jpg" (the
    /// path under `covers/`). Left out while the cover is the match's own.
    /// The only cover data in the file: the image itself is found from it
    /// on the device. Changing the type clears a match's id; one of the
    /// owner's files moves to the new type's folder instead.
    @JsonKey(name: 'cover_from', includeIfNull: false) String? coverFrom,

    /// Beside one of the owner's own covers (a `cover_from` that starts
    /// with "repo:", `lib/data/covers/cover_files.dart`): the owner keeps
    /// their cover, and neither app points out an online one for the title
    /// again (Add / edit entry › Pick a cover: an online cover is new).
    /// Only ever true: left out otherwise, and dropped with the cover.
    @JsonKey(name: 'cover_keep_mine', includeIfNull: false) bool? coverKeepMine,
    // Games.
    @JsonKey(includeIfNull: false) String? platform,
    // Books.
    @JsonKey(includeIfNull: false) List<BookFormat>? formats,

    /// The page count, from the lookup or typed in Add / edit entry.
    @JsonKey(includeIfNull: false) int? pages,

    /// The series the entry is part of (movies, books, games and anime
    /// movies), from the lookup or typed in Add / edit entry.
    @JsonKey(includeIfNull: false) Series? series,
    // Music (album, song) and anime (series, movie).
    @JsonKey(includeIfNull: false) EntryKind? kind,
    @JsonKey(includeIfNull: false) String? album,

    /// The names the owner gave discs of the album, by number: "Bonus
    /// tracks" on disc 2. Only for discs that exist, and left out while none
    /// has a name.
    @JsonKey(name: 'disc_names', includeIfNull: false)
    Map<int, String>? discNames,
    @JsonKey(includeIfNull: false) List<Track>? tracks,

    /// Shows and anime series: which of the sources' splits the seasons
    /// are in (Add / edit entry › Split into: pick a split), so every
    /// device updates them within the same split: "anilist" (AniList's
    /// sequel chain), "tmdb:seasons" (the TMDB show's season list) or
    /// `tmdb:group:<id>` (one of its episode groups). Written when the
    /// seasons come from a lookup; left out on seasons set by hand and on
    /// an entry from before splits, whose split is told by its shape.
    @JsonKey(name: 'seasons_from', includeIfNull: false) String? seasonsFrom,
    // Shows and anime series: in season number order, omitted when the
    // show has none.
    @JsonKey(includeIfNull: false) List<Season>? seasons,
  }) = _Entry;

  factory Entry.fromJson(Map<String, Object?> json) => _$EntryFromJson(json);

  /// The release year. A show counts from its first season, so sorting
  /// and the decade filter place it where it began.
  int? get year => firstSeason?.released?.year ?? released?.year;

  /// Whether the album's tracks are its own list, made by hand: every track
  /// has its number. It wins over the online match's, whether the album has
  /// a match or not; the stored tracks of any other album are only its rated
  /// ones.
  bool get hasOwnTracks =>
      tracks != null && tracks!.isNotEmpty && tracks!.every((t) => t.n != null);

  /// An album no online match was connected to: the only entries a match is
  /// suggested for (section 10c).
  bool get isUnlinkedAlbum =>
      type == MediaType.music && kind != EntryKind.song && source == null;

  Season? get firstSeason =>
      seasons == null || seasons!.isEmpty ? null : seasons!.first;

  /// A show with more than one season: its status comes from the seasons
  /// and its screens list them. A show with one season looks like a movie.
  bool get hasSeasonList => (seasons?.length ?? 0) > 1;

  /// A show, or an anime series (`"kind": "series"`): its seasons carry the
  /// dates and statuses, and the seasons code (Show & seasons) applies to
  /// it. An anime movie, or an anime whose kind is not known yet, is like a
  /// movie: one date, no seasons.
  bool get usesSeasons =>
      type == MediaType.shows ||
      (type == MediaType.anime && kind == EntryKind.series);

  /// Whether an entry of [type] and [kind] can belong to a series (Library ›
  /// Movie in a series): movies, books, games and anime movies. Shows and
  /// anime series use seasons instead.
  static bool typeHasSeries(MediaType type, EntryKind? kind) => switch (type) {
    MediaType.movies || MediaType.books || MediaType.games => true,
    MediaType.anime => kind != EntryKind.series,
    MediaType.shows || MediaType.music => false,
  };

  bool get canHaveSeries => typeHasSeries(type, kind);

  /// The entry with [seasons] and, when it [usesSeasons], the status they
  /// give; an only season without a status takes the show's
  /// ([Season.settle]).
  Entry withSeasons(List<Season>? seasons, {DateTime? today}) {
    if (seasons == null || seasons.isEmpty) return copyWith(seasons: null);
    if (!usesSeasons) return copyWith(seasons: seasons);
    final settled = Season.settle(seasons, status, today ?? seasonClock());
    return copyWith(seasons: settled.seasons, status: settled.status);
  }

  /// The seasons as the screens show them: an only season saved without a
  /// status (by an older build) has the show's ([Season.settle]).
  List<Season> get settledSeasons {
    final list = seasons ?? const <Season>[];
    return usesSeasons
        ? Season.settle(list, status, seasonClock()).seasons
        : list;
  }

  /// Seasons set by hand (Add / edit entry › Split into: Set by hand): every
  /// season is marked manual, so no lookup changes them.
  bool get seasonsByHand =>
      seasons != null &&
      seasons!.isNotEmpty &&
      seasons!.every((s) => s.isManual);

  /// Whether the seasons are in a split nobody wrote down yet: a show or
  /// anime series with seasons, not all set by hand, and no
  /// `seasons_from`. Their split is told by their shape, and written with
  /// the next change to the entry once it is (DESIGN.md 10c).
  bool get lacksSplit =>
      usesSeasons &&
      seasonsFrom == null &&
      seasons != null &&
      seasons!.isNotEmpty &&
      !seasons!.every((s) => s.isManual);

  /// A season added by the daily check, out and with no status yet.
  bool hasNewSeasonOn(DateTime today) =>
      seasons?.any((s) => s.isNewOn(seasons!, today)) ?? false;

  /// The categories [tag] is picked in here, for a tag in more than one
  /// category: the entry's own pick, else [all], the tag's categories, which
  /// is also the answer for a tag in one category.
  List<TagCategory> categoriesOf(String tag, List<TagCategory> all) {
    if (all.length < 2) return all;
    final picked = tagCategories?[tag];
    if (picked == null || picked.isEmpty) return all;
    return [
      for (final c in all)
        if (picked.contains(c)) c,
    ];
  }

  /// Whether [tag] is on this entry as [category]: on it at all, and, for a
  /// tag with a pick, picked in that category. Used by the filter, which
  /// has no tag list at hand: an entry without a pick matches any category.
  bool hasTagAs(String tag, TagCategory category) {
    if (!tags.contains(tag)) return false;
    final picked = tagCategories?[tag];
    return picked == null || picked.isEmpty || picked.contains(category);
  }

  /// False only when a release date is known and still in the future.
  bool isReleasedOn(DateTime today) => released?.isReleasedOn(today) ?? true;

  /// Whether the entry is out on [today], going by [released] (its own date,
  /// or the one Settings picks for a movie). Without a date it is out once
  /// it was started, and not known otherwise.
  Standing standingBy(Released? released, DateTime today) {
    if (released != null) return Standing.of(released, today);
    return isStarted(status) ? Standing.out : Standing.unknown;
  }
}
