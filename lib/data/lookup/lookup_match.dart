import 'package:flutter/foundation.dart';

import '../models/entry_kind.dart';
import '../models/media_type.dart';
import '../models/released.dart';
import '../models/season.dart';
import '../models/series.dart';
import 'announced.dart';

/// One candidate from a title lookup (Add / edit entry › New entry: pick a
/// match), or the match a cover was resolved from. Filled by the sources in
/// `lib/data/lookup/`; the fake in `lib/dev/fake_lookup.dart` serves a fixed
/// catalog for tests and demos.
@immutable
class LookupMatch {
  const LookupMatch({
    required this.type,
    required this.title,
    required this.source,
    this.released,
    this.releasedFromEbook = false,
    this.creator,
    this.description = '',
    this.album,
    this.albumSource,
    this.recordType,
    this.duration,
    this.platforms = const [],
    this.platformReleases = const {},
    this.companies = const [],
    this.cast = const [],
    this.tags = const [],
    this.seasons = const [],
    this.pages,
    this.kind,
    this.tmdb,
    this.series,
    this.language,
    this.languages = const [],
    this.network,
    this.coverUrl,
    this.largeCoverUrl,
    this.coverSource,
    this.edition,
    this.editionYear,
    this.searchedPlatform,
    this.creditRole,
    this.stage,
  });

  final MediaType type;
  final String title;

  /// The lookup id, as stored on the entry: "tmdb:movie:603",
  /// "deezer:album:302127", "openlibrary:OL45804W".
  final String source;

  final Released? released;

  /// For a book: [released] is the year of the Apple Books ebook, with no
  /// Open Library year to go by, so it may be a reprint's. The add form
  /// says so under the date; it is never stored.
  final bool releasedFromEbook;

  final String? creator;
  final String description;

  /// For a song: the album it is on, and that album's lookup id.
  final String? album;
  final String? albumSource;

  /// For an album: what kind of record the lookup calls it, "album", "ep",
  /// "single" or "compile" as Deezer does, for the label of its row in the
  /// music lookup; for a song, what its album is. Null when the lookup does
  /// not say. Never stored.
  final String? recordType;

  /// For a song: how long it is, for the list of its versions. Never stored.
  final Duration? duration;

  /// For a game: the platforms it is out on, as the lookup lists them.
  final List<String> platforms;

  /// For a game: its first release on each of [platforms], by the
  /// platform's spelled-out name, null for one the lookup lists without a
  /// date. The form dates a new game by the platforms picked
  /// (`releaseOn`); empty from a lookup that does not say. Never stored.
  final Map<String, Released?> platformReleases;

  /// The companies behind it, as the lookup names them: production
  /// companies for a movie or show, studios for an anime, developers for a
  /// game. The form reads the studio's tag from them (#pixar).
  final List<String> companies;

  /// The top-billed cast of a movie or show, in billing order, as the
  /// lookup names them. The form suggests the first three as actor tags.
  final List<String> cast;

  /// Tag names the lookup suggests (genres, themes). The form matches them
  /// to the library's tags and offers the rest as new ones.
  final List<String> tags;

  /// For a show: every season the lookup lists with its release date,
  /// specials left out. The form keeps those [Season.listable] today.
  final List<Season> seasons;

  /// For a book: its page count, when the lookup knows it.
  final int? pages;

  /// For an anime: a series (seasons, like a show) or a movie, as the
  /// lookup's format says (AniList: TV, TV short, ONA and OVA are series;
  /// a movie, a special or a music video is a movie); null when it does
  /// not say. Music tells albums from songs by [album] instead.
  final EntryKind? kind;

  /// The series the title belongs to and its number in it, when the lookup
  /// knows (TMDB collections, IGDB collections, Wikidata for books, or a
  /// "Vol. 43" in a manga's title).
  final Series? series;

  /// The language the work is in, as a code ("ja", "jpn", "ja-JP"), when the
  /// lookup says: TMDB's original language, the one language of an Open
  /// Library work, a game's only audio language on IGDB, an anime's country
  /// of origin on AniList. The form suggests its tag (see `languages.dart`).
  final String? language;

  /// For an anime series: the TMDB show its episode titles come from
  /// (`Entry.tmdb`), when one was found with [LookupSource.details].
  final String? tmdb;

  /// For a book: the languages its editions are in, as the lookup gives
  /// them (Open Library's three-letter codes), translations included;
  /// empty when the lookup does not say. The add-a-book search ranks the
  /// works with an edition in the languages the owner reads first.
  final List<String> languages;

  /// The network a show first aired on, as TMDB names it ("Netflix",
  /// "HBO"): the first of its networks. The form suggests its Streaming tag
  /// when the library has one (see `streamingTags`).
  final String? network;

  /// A cover or artwork image, sized for a list row.
  final String? coverUrl;

  /// The same image at the size the cache keeps (a details header on a 3x
  /// screen), when the provider offers one; else [coverUrl] serves.
  final String? largeCoverUrl;

  String? get cacheCoverUrl => largeCoverUrl ?? coverUrl;

  /// The id the cover image is found by when it is picked for another
  /// entry (Add / edit entry › Pick a cover), when it is not [source]: an
  /// Open Library edition's, "openlibrary:OL7518154M", for the edition's
  /// cover a work row shows. Read through [coverFrom].
  final String? coverSource;

  String get coverFrom => coverSource ?? source;

  /// For a book in the cover picker: the edition the cover is of, as the
  /// picker captions it ("Hardcover", "Ebook", "TV tie-in"), and its year
  /// when that is not [released]'s.
  final String? edition;
  final int? editionYear;

  /// For a game found in a search on one platform (Add / edit entry › Game
  /// search on a platform): that platform's name, which the form picks in
  /// Platforms. Never stored.
  final String? searchedPlatform;

  /// For a release found for a followed creator: what they are credited
  /// with when it is not directing or creating it ("Executive producer",
  /// "Writer"), which the row's reason then says; null for the director or
  /// creator, and from every lookup but the creator check's.
  final String? creditRole;

  /// For a game: how far along it is, as the lookup says; null when it does
  /// not. Never stored.
  final Stage? stage;

  /// The provider part of a lookup id: "tmdb" for "tmdb:movie:603".
  static String providerOf(String source) =>
      source.substring(0, source.indexOf(':').clamp(0, source.length));

  /// [undated] takes the date away: a game with none for the platform the
  /// owner plays on.
  LookupMatch copyWith({
    String? title,
    Released? released,
    bool undated = false,
    bool? releasedFromEbook,
    String? creator,
    String? description,
    String? album,
    String? albumSource,
    String? recordType,
    Duration? duration,
    List<String>? platforms,
    Map<String, Released?>? platformReleases,
    List<String>? companies,
    List<String>? cast,
    List<String>? tags,
    List<Season>? seasons,
    int? pages,
    EntryKind? kind,
    String? tmdb,
    Series? series,
    String? language,
    List<String>? languages,
    String? network,
    String? coverUrl,
    String? largeCoverUrl,
    String? coverSource,
    String? edition,
    int? editionYear,
    String? searchedPlatform,
    String? creditRole,
  }) => LookupMatch(
    type: type,
    title: title ?? this.title,
    source: source,
    released: undated ? null : released ?? this.released,
    releasedFromEbook: releasedFromEbook ?? this.releasedFromEbook,
    creator: creator ?? this.creator,
    description: description ?? this.description,
    album: album ?? this.album,
    albumSource: albumSource ?? this.albumSource,
    recordType: recordType ?? this.recordType,
    duration: duration ?? this.duration,
    platforms: platforms ?? this.platforms,
    platformReleases: platformReleases ?? this.platformReleases,
    companies: companies ?? this.companies,
    cast: cast ?? this.cast,
    tags: tags ?? this.tags,
    seasons: seasons ?? this.seasons,
    pages: pages ?? this.pages,
    kind: kind ?? this.kind,
    tmdb: tmdb ?? this.tmdb,
    series: series ?? this.series,
    language: language ?? this.language,
    languages: languages ?? this.languages,
    network: network ?? this.network,
    coverUrl: coverUrl ?? this.coverUrl,
    largeCoverUrl: largeCoverUrl ?? this.largeCoverUrl,
    coverSource: coverSource ?? this.coverSource,
    edition: edition ?? this.edition,
    editionYear: editionYear ?? this.editionYear,
    searchedPlatform: searchedPlatform ?? this.searchedPlatform,
    creditRole: creditRole ?? this.creditRole,
    stage: stage,
  );

  @override
  bool operator ==(Object other) =>
      other is LookupMatch &&
      other.type == type &&
      other.title == title &&
      other.source == source &&
      other.released == released &&
      other.releasedFromEbook == releasedFromEbook &&
      other.creator == creator &&
      other.description == description &&
      other.album == album &&
      other.albumSource == albumSource &&
      other.recordType == recordType &&
      other.duration == duration &&
      listEquals(other.platforms, platforms) &&
      mapEquals(other.platformReleases, platformReleases) &&
      listEquals(other.companies, companies) &&
      listEquals(other.cast, cast) &&
      listEquals(other.tags, tags) &&
      listEquals(other.seasons, seasons) &&
      other.pages == pages &&
      other.kind == kind &&
      other.series == series &&
      other.tmdb == tmdb &&
      other.language == language &&
      listEquals(other.languages, languages) &&
      other.network == network &&
      other.coverUrl == coverUrl &&
      other.largeCoverUrl == largeCoverUrl &&
      other.coverSource == coverSource &&
      other.edition == edition &&
      other.editionYear == editionYear &&
      other.searchedPlatform == searchedPlatform &&
      other.creditRole == creditRole;

  @override
  int get hashCode => Object.hash(type, title, source, released, coverUrl);

  @override
  String toString() => 'LookupMatch($source, $title)';
}
