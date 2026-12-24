import '../models/entry_kind.dart';
import '../models/media_type.dart';
import '../models/released.dart';
import '../models/season.dart';
import '../models/season_split.dart';
import '../upcoming/creator_lookup.dart';
import '../upcoming/series_evidence.dart';
import 'announced.dart';
import 'episode_info.dart';
import 'lookup_failure.dart';
import 'lookup_match.dart';
import 'movie_dates.dart';
import 'music_lookup.dart';
import 'public_rating.dart';

/// Where [LookupSource.rawRecord] puts the cover it built.
const rawCover = '_cover';

/// One provider of matches: TMDB, AniList, Open Library, IGDB, Deezer, or
/// the fake. Every method throws [LookupException] on failure and never
/// returns a match of a type outside [types].
abstract class LookupSource {
  /// The provider part of the ids it issues: "tmdb" for "tmdb:movie:603".
  String get id;

  /// The provider's name for the credit under a season's episodes: "TMDB".
  String get name => id;

  Set<MediaType> get types;

  /// False when a needed key is missing from this build; then nothing is
  /// asked and the screen says the lookup is not set up.
  bool get isConfigured => true;

  /// Whether [source] ("tmdb:movie:603") is one of this source's ids. The
  /// fake answers for every provider.
  bool issued(String source) => LookupMatch.providerOf(source) == id;

  /// The languages the owner reads (Settings › Books › Languages you read;
  /// DESIGN.md 10c), as ISO 639-1 codes, set by [LookupService]: a book
  /// search ranks the works with an edition in them first. Empty means no
  /// preference.
  Set<String> readingLanguages = const {};

  /// The lookup that says when a creator died or a band or studio
  /// dissolved (Settings › Follow: authors, "No longer active"): the source
  /// itself when it is one (the fake), Wikidata behind Open Library, else
  /// null.
  InactiveLookup? get inactiveLookup => switch (this) {
    final InactiveLookup lookup => lookup,
    _ => null,
  };

  /// Candidates for what the user typed (Add / edit entry › New entry: pick a
  /// match), in the provider's order.
  Future<List<LookupMatch>> search(
    String query, {
    required MediaType type,
    int limit = 10,
  });

  /// [search] in steps, for a source that asks more than one provider:
  /// each event is the matches so far, the last one is what [search] gives,
  /// and a failure ends the stream as it fails [search]. One step by
  /// default.
  Stream<List<LookupMatch>> searchSteps(
    String query, {
    required MediaType type,
    int limit = 10,
  }) => Stream.fromFuture(search(query, type: type, limit: limit));

  /// [early], a match from an early step of [searchSteps], as the complete
  /// answer lists it ([complete]), so a pick made before the search was done
  /// takes what the later sources added; null when it is not listed.
  LookupMatch? sameMatch(LookupMatch early, List<LookupMatch> complete) {
    for (final match in complete) {
      if (match.source == early.source) return match;
    }
    return null;
  }

  /// The game platforms a search can be narrowed to (Add / edit entry ›
  /// Platform picker), A to Z by name; empty from a source without games.
  Future<List<GamePlatform>> platforms() async => const [];

  /// Candidates for what the user typed among the games released on
  /// [platform] (Add / edit entry › Game search on a platform), each dated
  /// by its release there rather than its first release anywhere. Plain
  /// [search] from a source that cannot narrow by platform.
  Future<List<LookupMatch>> searchOnPlatform(
    String query,
    GamePlatform platform, {
    int limit = 10,
  }) => search(query, type: MediaType.games, limit: limit);

  /// The one best hit for an entry that was never looked up, so its cover
  /// can be found: same title, and the same year when one is known.
  Future<LookupMatch?> match(
    String title, {
    required MediaType type,
    int? year,
    String? creator,
  });

  /// The match with what the search left out (a director, a release date,
  /// genres), fetched once when it is picked. Defaults to the match itself.
  Future<LookupMatch> details(LookupMatch match) async => match;

  /// What tells whether [match], a title named after a series, is of it
  /// ([belongsToSeries]): who it is by and what the provider groups it
  /// with.
  Future<TitleFacts> evidence(LookupMatch match) async =>
      TitleFacts.of(await details(match));

  /// The release date of the title with [source] as the provider has it
  /// now, for the daily check of entries not out yet (Library › Home:
  /// Coming soon): as precise as the provider says, or null when it has no
  /// date or cannot answer by id (a show, whose seasons carry the dates).
  /// Null means nothing learned: the entry keeps its date. For a game,
  /// [platforms] are the ones the entry counts (`datedPlatforms`): the
  /// date is its first release on them, and null while the provider lists
  /// one of them without a date; a game the provider lists on none of
  /// them, like every other type, gets its first release anywhere.
  Future<Released?> releaseDate(
    String source, {
    List<String> platforms = const [],
  }) async => null;

  /// When the albums with the ids [albumSources] came out and what kind of
  /// record each is, for the song search (DESIGN.md 10c): every id is in the
  /// answer, with nulls for what the provider does not say. Asked with
  /// [factsAtOnce] ids at most.
  Future<Map<String, AlbumFacts>> albumFacts(List<String> albumSources) async =>
      {
        for (final source in albumSources)
          source: (released: await releaseDate(source), recordType: null),
      };

  /// How far along the title with [source] is, for one the lists give no
  /// date for (DESIGN.md 10c), with the date its own record has; a game as
  /// it stands on [platform]. Null when the provider does not know the title
  /// or cannot say.
  Future<Announced?> announced(String source, {String? platform}) async => null;

  /// How many albums one [albumFacts] request can answer.
  int get factsAtOnce => 1;

  /// A movie's release dates by kind (in cinemas, digital), for the daily
  /// check and Settings › Movies › Release dates (DESIGN.md 10c); null from
  /// a source without movies, or for anything that is not a movie. Null
  /// means nothing learned.
  Future<MovieDates?> movieDates(String source) async => null;

  /// A book's release among its editions in the [languages] the owner reads
  /// (DESIGN.md 10c): whether any edition is in them, and the earliest date
  /// of those. Null from a source without books, for a book whose editions
  /// the source cannot list, or with no [languages]. Null means nothing
  /// learned: the book keeps its date and is listed.
  Future<EditionRelease?> editionRelease(
    String source, {
    required Set<String> languages,
  }) async => null;

  /// The seasons of the show with [source] as the provider's own list
  /// splits them (TMDB's season list, AniList's sequel chain), as in
  /// [LookupMatch.seasons], whether the show is canceled, and for an anime
  /// whether it is a series or a movie, for the daily check. [anime] is
  /// true for an anime entry. Null from a source without shows.
  Future<ShowSeasons?> seasons(String source, {bool anime = false}) async =>
      null;

  /// Every way the sources split the show with [source] into seasons (Add
  /// / edit entry › Split into: pick a split; section 10c), the provider's
  /// own list first, then the TMDB show's list and its episode groups,
  /// one entry per source, alike ones not yet folded
  /// ([SeasonSplit.distinct]). [tmdb] is an anime's TMDB show as the entry
  /// has it (`Entry.tmdb`). Null from a source without shows.
  Future<List<SeasonSplit>?> seasonSplits(
    String source, {
    String? tmdb,
  }) async => null;

  /// The seasons of the show with [source] in the split [from]
  /// (`Entry.seasonsFrom`: "anilist", "tmdb:seasons", `tmdb:group:<id>`),
  /// for the daily check, which updates and adds within the chosen split
  /// and never re-splits. Null when the provider has no such split now (a
  /// group removed on TMDB): nothing learned. [anime] and [tmdb] as for
  /// [seasonSplits].
  Future<ShowSeasons?> splitSeasons(
    String source,
    String from, {
    bool anime = false,
    String? tmdb,
  }) async => null;

  /// Whether [from] names this provider's own season list (or is null): the
  /// episodes are then kept under the show's id alone, as before splits.
  bool isOwnSplit(String? from) => from == null;

  /// The parts of the show's seasons still to come in the provider's own
  /// split, for Coming soon ("Season 3, Part 2"; section 10c): AniList's
  /// chain has them. Empty from every other source.
  Future<List<ComingSeasonPart>> seasonParts(String source) async => const [];

  /// The id the seasons' episodes are read under: [source] itself, unless
  /// the provider keeps them under another id.
  Future<String> seasonSource(String source) async => source;

  /// The episodes of [season] of the show with [source], in number order, for
  /// the season screen (Show & seasons › Season episodes (all out) and Season
  /// episodes (airing weekly)); empty when the show has no such season.
  /// [anime] as for [seasons]; [tmdb] is an anime's TMDB show as the entry
  /// has it (`Entry.tmdb`), which AniList takes the titles from; [from] is
  /// the split the entry's seasons are in (`Entry.seasonsFrom`), null for
  /// the provider's own. Null from a source without shows. Never asked by
  /// the daily check.
  Future<List<EpisodeInfo>?> seasonEpisodes(
    String source,
    int season, {
    bool anime = false,
    String? tmdb,
    String? from,
  }) async => null;

  /// For an anime: the TMDB show its episode titles come from, for an entry
  /// without one (`Entry.tmdb`), found by the daily check. Null when there
  /// is none, from a source that does not link anime to TMDB, or when TMDB
  /// cannot answer now.
  Future<String?> tmdbShow(String source) async => null;

  /// Who the episodes last read for [source] came from, for the credit
  /// under them ("Episode details from TMDB."): this provider's [name],
  /// unless it took some of them from another (AniList's titles from TMDB).
  String episodesProvider(String source) => name;

  /// The series the title with [source] belongs to, with every part in the
  /// series' own order (Library › Movie in a series; All volumes in a series),
  /// or null when the provider knows no series for it. [name] is the series
  /// name the entry carries, for a provider that lists parts by name (Open
  /// Library's manga volumes).
  Future<SeriesParts?> seriesParts(String source, {String? name}) async => null;

  /// What the public thinks of the title [ask] names (Entry › Details: the
  /// line under "Rating"; DESIGN.md 10f): the score of this provider's
  /// preferred service, or of its fallback only when the preferred one
  /// does not have the title or has no rating for it, never a mix. Found
  /// by the lookup id when [ask] has one, else by title and year, and then
  /// only when the match is clear. Null when there is no rating; throws
  /// [LookupException] when a service did not answer, which is no reason
  /// to fall back.
  Future<PublicRating?> publicRating(RatingAsk ask) async => null;

  /// The provider's own record of [source] as it answers it, for the link
  /// check (`link_record.dart` reads it: does the id still exist, and what
  /// does it show?), with its cover sized for the cache under [rawCover].
  /// "No such record" comes back as the provider says it: a 404, an empty
  /// list, Deezer's error 800. Throws [LookupException].
  Future<Object?> rawRecord(String source) async => throw const LookupException(
    LookupFailure.notConfigured,
    message: 'this source shows no records',
  );

  /// The provider's answer about the records with the id another catalog
  /// knows them by, "imdb:tt0111161" or "mal:52991" ([externalIds] in
  /// `link_record.dart` reads it): how a record merged into another is
  /// found. Null from a source that keeps no such ids.
  Future<Object?> rawBy(String external) async => null;

  /// A cover image for an entry with [source], sized for the cache, or
  /// null when the provider has none.
  Future<String?> coverUrl(String source, {required MediaType type});

  /// Matches to take a cover from for an entry titled [title] (Add / edit
  /// entry › Pick a cover), each with a cover, the id its image is found by
  /// ([LookupMatch.coverFrom]) and the edition when the provider says.
  /// Defaults to [search] for the title.
  Future<List<LookupMatch>> coverChoices(
    String title, {
    required MediaType type,
    String? creator,
  }) => search(title, type: type, limit: 20);

  /// The image of a cover picked in [coverChoices], by its
  /// [LookupMatch.coverFrom] id, sized for the cache. Defaults to
  /// [coverUrl], for a provider whose id stands for one image.
  Future<String?> pickedCoverUrl(String id, {required MediaType type}) =>
      coverUrl(id, type: type);
}

/// A show's seasons as the lookup lists them, whether it is canceled, and
/// for an anime its kind (null for a show, or when the lookup cannot say).
typedef ShowSeasons = ({List<Season> seasons, bool canceled, EntryKind? kind});

/// A later part of a season that is not out yet, as the lookup dates it
/// ([LookupSource.seasonParts]): the season's number, the part's within it
/// (2 for a "Part 2") and its date.
typedef ComingSeasonPart = ({int season, int part, Released released});

/// One part of a series as the lookup lists it: its number in the series
/// (null when the source gives none), its title, its year, its release date
/// as precise as the source has it (null when it has none; the year then
/// stands alone, as in a list stored before dates were kept), its lookup id
/// (so a part in the library is matched to it, and "+ Add" can look it up),
/// its authors when the source names them (Wikidata does, so Choose what
/// to show can say which parts someone else wrote), its cover image at the
/// size the cache keeps when the source's list carries one (TMDB's poster,
/// IGDB's cover, Open Library's; Apple's artwork first for a book still to
/// come; null when it has none yet, so Library › Coming soon: add an
/// upcoming entry shows the placeholder), and whether the
/// automatic rules count it as an extra (Library › Book series after the
/// automatic rules): hidden until the owner shows it.
typedef SeriesPart = ({
  int? number,
  String title,
  int? year,
  Released? released,
  String? source,
  String? creator,
  String? cover,
  bool extra,
});

/// A part's release as a date: its [SeriesPart.released], else its year
/// alone (a list stored before dates were kept), else null.
Released? seriesPartRelease(SeriesPart part) =>
    part.released ?? (part.year == null ? null : Released(part.year!));

/// A series: its name and its parts in the source's order.
typedef SeriesParts = ({String name, List<SeriesPart> parts});

/// A game platform as the lookup lists it (Add / edit entry › Platform
/// picker): the lookup's own id for it, the name the app shows and saves,
/// spelled as `normalizePlatform` spells it ("Super Nintendo", "PC"), and
/// the other names it goes by ("SNES", "Super Nintendo Entertainment
/// System"), which a search in the picker matches too.
typedef GamePlatform = ({int id, String name, List<String> aka});
