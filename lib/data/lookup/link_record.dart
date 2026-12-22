/// What each source says about one of its ids: the record is there, it was
/// merged into another one, or there is no such record. Everything that is
/// particular to a source is read here, as the desktop reads it
/// (`link_check/source.rs` in `libri-kde`): keep the two identical.
/// Anything but a clear answer (no network, a timeout, a rate limit, a 5xx,
/// a refusal) is a [LookupException], from which nothing is concluded.
///
/// - TMDB answers 404 for an id it does not have, and never redirects: a
///   record merged into another is found by its IMDb ID.
/// - AniList has no `Media` for it, and never redirects either: a merged
///   record is found by its MyAnimeList id.
/// - IGDB answers with an empty list, Deezer with its error 800 ("no
///   data"), Apple with no results in either store asked.
/// - Open Library answers 404, or with a record of the type "redirect" (and
///   where to) or "delete".
/// - Google Books answers 404.
library;

import '../models/day.dart';
import '../models/entry.dart';
import '../models/link_snapshot.dart';
import '../models/media_type.dart';
import '../models/released.dart';
import '../models/season.dart';
import 'http_lookup_source.dart';
import 'itunes_books.dart';
import 'lookup_failure.dart';
import 'lookup_match.dart';
import 'lookup_service.dart';
import 'lookup_source.dart';

/// What a source says about an id.
sealed class LinkVerdict {
  const LinkVerdict();
}

class LinkAlive extends LinkVerdict {
  const LinkAlive(this.snapshot);

  final LinkSnapshot snapshot;
}

/// The record is another one's now: its lookup id.
class LinkMoved extends LinkVerdict {
  const LinkMoved(this.to);

  final String to;
}

class LinkGone extends LinkVerdict {
  const LinkGone();
}

/// How much of the cast a snapshot keeps.
const _castKept = 5;

/// Asks the source of [source] for its record; [entry] is the title it is
/// the link of, or would be. Throws [LookupException].
Future<LinkVerdict> checkLink(
  LookupService lookups,
  String source,
  Entry entry,
) async {
  final asked = lookups.sourceOf(source);
  if (asked == null || !asked.isConfigured) {
    throw const LookupException(
      LookupFailure.notConfigured,
      message: 'no source for this link',
    );
  }
  final verdict = await askRecord(asked, source);
  // AniList's record is one season's: the series is its chain, split as the
  // entry has it.
  if (verdict case LinkAlive(:final snapshot)
      when entry.type == MediaType.anime && entry.usesSeasons) {
    if (snapshot.seasons.isNotEmpty) return verdict;
    final seasons = <SeenSeason>[];
    for (final season in await seasonsIn(lookups, source, entry) ?? const []) {
      final episodes = await asked.seasonEpisodes(
        source,
        season.season,
        anime: true,
        tmdb: entry.tmdb,
        from: entry.seasonsFrom,
      );
      seasons.add(
        SeenSeason(season.season, [
          for (final e in episodes ?? const [])
            SeenEpisode(
              e.number,
              title: e.title,
              aired: e.aired?.day == null ? null : e.aired!.availableFrom,
            ),
        ]),
      );
    }
    return LinkAlive(snapshot.withSeasons(seasons));
  }
  return verdict;
}

/// The seasons of the record [source] in the split the entry's are in, or
/// the source's own when the entry names none; null when the record has no
/// such split.
Future<List<Season>?> seasonsIn(
  LookupService lookups,
  String source,
  Entry entry,
) async {
  final asked = lookups.sourceOf(source);
  if (asked == null) return null;
  final anime = entry.type == MediaType.anime;
  final show = switch (entry.seasonsFrom) {
    final from? => await asked.splitSeasons(
      source,
      from,
      anime: anime,
      tmdb: entry.tmdb,
    ),
    null => await asked.seasons(source, anime: anime),
  };
  return show?.seasons;
}

/// Asks [asked] for the record [source] and reads the answer. Throws
/// [LookupException].
Future<LinkVerdict> askRecord(LookupSource asked, String source) async {
  final Object? json;
  try {
    json = await asked.rawRecord(source);
  } on LookupException catch (e) {
    // The sources that say it with the status alone.
    final says = const {
      'tmdb',
      'openlibrary',
      'googlebooks',
    }.contains(LookupMatch.providerOf(source));
    if (says && e.failure == LookupFailure.other && e.status == 404) {
      return const LinkGone();
    }
    rethrow;
  }
  return readRecord(source, json);
}

/// Reads a source's answer about [source].
LinkVerdict readRecord(String source, Object? json) {
  Never unread() => throw LookupException(
    LookupFailure.other,
    message: 'an answer without the record $source',
  );
  final object = json is Map<String, Object?>
      ? json
      : const <String, Object?>{};
  final LinkSnapshot? snapshot;
  switch (LookupMatch.providerOf(source)) {
    case 'tmdb':
      snapshot = _tmdb(source, object);
    case 'anilist':
      if (!object.containsKey('Media')) unread();
      final media = object['Media'];
      if (media == null) return const LinkGone();
      snapshot = media is Map<String, Object?> ? _aniList(media) : null;
    case 'igdb':
      if (json is! List) unread();
      if (json.isEmpty) return const LinkGone();
      final game = json.first;
      snapshot = game is Map<String, Object?> ? _igdb(game) : null;
    case 'deezer':
      if (_int(_object(object, 'error'), 'code') == 800) {
        return const LinkGone();
      }
      snapshot = _deezer(source, object);
    case 'itunes':
      if (_int(object, 'resultCount') == 0) return const LinkGone();
      snapshot = _apple(source, object);
    case 'openlibrary':
      switch (stringAt(_object(object, 'type'), 'key')) {
        case '/type/redirect':
          final to = stringAt(object, 'location') ?? '';
          if (!to.startsWith(_works)) unread();
          return LinkMoved('openlibrary:${to.substring(_works.length)}');
        case '/type/delete':
          return const LinkGone();
      }
      snapshot = _openLibrary(source, object);
    case 'googlebooks':
      snapshot = _google(source, object);
    default:
      snapshot = null;
  }
  if (snapshot == null) unread();
  // A source that answers an old id with the record it is part of now.
  return snapshot.source == source
      ? LinkAlive(snapshot)
      : LinkMoved(snapshot.source);
}

/// The lookup ids in an answer to [LookupSource.rawBy].
List<String> externalIds(Object? json, MediaType type) {
  if (json is! Map<String, Object?>) return const [];
  List<String> of(Map<String, Object?> json, String key, String prefix) => [
    for (final item in objectsAt(json, key))
      if (_int(item, 'id') case final id?) '$prefix$id',
  ];
  return switch (type) {
    MediaType.movies => of(json, 'movie_results', 'tmdb:movie:'),
    MediaType.shows => of(json, 'tv_results', 'tmdb:tv:'),
    MediaType.anime => of(_object(json, 'Page'), 'media', 'anilist:'),
    _ => const [],
  };
}

const _works = '/works/';

Map<String, Object?> _object(Map<String, Object?> json, String key) =>
    switch (json[key]) {
      final Map<String, Object?> value => value,
      _ => const {},
    };

int? _int(Map<String, Object?> json, String key) => switch (json[key]) {
  final num value => value.toInt(),
  _ => null,
};

int? _count(Map<String, Object?> json, String key) => switch (_int(json, key)) {
  final value? when value > 0 => value,
  _ => null,
};

List<String> _strings(Map<String, Object?> json, String key) => [
  if (json[key] case final List<Object?> items)
    for (final item in items)
      if (item is String && item.isNotEmpty) item,
];

Released? _date(String? date) => date == null ? null : Released.tryParse(date);

/// The names in a list of objects, one line; null for an empty list.
String? _names(Iterable<Map<String, Object?>> items) {
  final names = [for (final item in items) ?stringAt(item, 'name')];
  return names.isEmpty ? null : names.join(', ');
}

LinkSnapshot? _tmdb(String source, Map<String, Object?> json) {
  final show = source.startsWith('tmdb:tv:');
  final id = _int(json, 'id');
  final title = stringAt(json, show ? 'name' : 'title');
  if (id == null || title == null) return null;
  final credits = _object(json, 'credits');
  final director = _names(
    objectsAt(credits, 'crew').where((c) => c['job'] == 'Director'),
  );
  final seasons = <SeenSeason>[];
  for (final season in objectsAt(json, 'seasons')) {
    final number = _int(season, 'season_number');
    if (number == null || number < 0) continue;
    final episodes = [
      for (final e in objectsAt(_object(json, 'season/$number'), 'episodes'))
        if (_count(e, 'episode_number') case final n?)
          SeenEpisode(
            n,
            title: switch (stringAt(e, 'name')) {
              final name when name != 'Episode $n' => name,
              _ => null,
            },
            aired: tryDay(e['air_date']),
          ),
    ];
    if (episodes.isNotEmpty) seasons.add(SeenSeason(number, episodes));
  }
  return LinkSnapshot(
    source: 'tmdb:${show ? 'tv' : 'movie'}:$id',
    title: title,
    creator: show ? _names(objectsAt(json, 'created_by')) : director,
    released: _date(stringAt(json, show ? 'first_air_date' : 'release_date')),
    cover: stringAt(json, rawCover),
    seasons: seasons,
    runtime: show ? null : _count(json, 'runtime'),
    director: show ? null : director,
    cast: show
        ? const []
        : [for (final c in objectsAt(credits, 'cast')) ?stringAt(c, 'name')]
              .take(_castKept)
              .toList(),
    imdb:
        stringAt(json, 'imdb_id') ??
        stringAt(_object(json, 'external_ids'), 'imdb_id'),
  );
}

LinkSnapshot? _aniList(Map<String, Object?> media) {
  final id = _int(media, 'id');
  final titles = _object(media, 'title');
  final title = stringAt(titles, 'english') ?? stringAt(titles, 'romaji');
  if (id == null || title == null) return null;
  final date = _object(media, 'startDate');
  final year = _int(date, 'year');
  final film = const {'MOVIE', 'SPECIAL', 'MUSIC'}.contains(media['format']);
  return LinkSnapshot(
    source: 'anilist:$id',
    title: title,
    creator: _names(objectsAt(_object(media, 'studios'), 'nodes')),
    released: year == null
        ? null
        : Released(year, _int(date, 'month'), _int(date, 'day')),
    cover: stringAt(media, rawCover),
    runtime: film ? _count(media, 'duration') : null,
    mal: _int(media, 'idMal'),
  );
}

LinkSnapshot? _igdb(Map<String, Object?> game) {
  final id = _int(game, 'id');
  final title = stringAt(game, 'name');
  if (id == null || title == null) return null;
  final developer = _names([
    for (final company in objectsAt(game, 'involved_companies'))
      if (company['developer'] == true) _object(company, 'company'),
  ]);
  final date = switch (_int(game, 'first_release_date')) {
    final at? => DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true),
    null => null,
  };
  return LinkSnapshot(
    source: 'igdb:$id',
    title: title,
    creator: developer,
    released: date == null ? null : Released(date.year, date.month, date.day),
    cover: stringAt(game, rawCover),
    developer: developer,
    platforms: [
      // "PC (Microsoft Windows)": the note says nothing here.
      for (final p in objectsAt(game, 'platforms'))
        ?stringAt(p, 'name')?.split(' (').first,
    ],
  );
}

/// The tracks with their discs as the desktop counts them: from 1 without a
/// gap on every track, or on none when they are all on one; in disc order.
List<SeenTrack> _tidy(List<SeenTrack> tracks) {
  final discs = {for (final track in tracks) track.disc ?? 1}.toList()..sort();
  return [
    for (final (i, disc) in discs.indexed)
      for (final track in tracks)
        if ((track.disc ?? 1) == disc)
          SeenTrack(
            disc: discs.length < 2 ? null : i + 1,
            title: track.title,
            length: track.length,
            id: track.id,
          ),
  ];
}

LinkSnapshot? _deezer(String source, Map<String, Object?> json) {
  final song = source.contains(':track:');
  final id = _int(json, 'id');
  final title = stringAt(json, 'title');
  if (id == null || title == null) return null;
  String? length(Map<String, Object?> item) =>
      switch (_count(item, 'duration')) {
        final seconds? => minutesText(seconds),
        null => null,
      };
  return LinkSnapshot(
    source: 'deezer:${song ? 'track' : 'album'}:$id',
    title: title,
    creator: stringAt(_object(json, 'artist'), 'name'),
    released: _date(stringAt(json, 'release_date')),
    cover: stringAt(json, rawCover),
    album: song ? stringAt(_object(json, 'album'), 'title') : null,
    length: song ? length(json) : null,
    tracks: _tidy([
      for (final track in objectsAt(_object(json, 'tracks'), 'data'))
        if ((stringAt(track, 'title'), _int(track, 'id')) case (
          final title?,
          final id?,
        ))
          SeenTrack(
            disc: _count(track, 'disk_number'),
            title: title,
            length: length(track),
            id: 'deezer:track:$id',
          ),
    ]),
  );
}

LinkSnapshot? _apple(String source, Map<String, Object?> json) {
  final results = objectsAt(json, 'results');
  String? length(Map<String, Object?> item) {
    final millis = _int(item, 'trackTimeMillis');
    final seconds = millis == null ? 0 : (millis + 500) ~/ 1000;
    return seconds > 0 ? minutesText(seconds) : null;
  }

  Released? released(Map<String, Object?> item) =>
      _date(stringAt(item, 'releaseDate')?.split('T').first);
  String? cover(Map<String, Object?> item) =>
      switch (stringAt(item, 'artworkUrl100')) {
        final art? => ITunesBooks.artworkAt(art, ITunesBooks.largeArtwork),
        null => null,
      };
  // "Boss Bitch - Single": the note is no part of the title.
  String plain(String title) => title
      .replaceFirst(RegExp(r' - Single$'), '')
      .replaceFirst(RegExp(r' - EP$'), '');

  if (source.contains(':album:')) {
    final album = results
        .where((item) => item['wrapperType'] == 'collection')
        .firstOrNull;
    if (album == null) return null;
    final id = _int(album, 'collectionId');
    final title = stringAt(album, 'collectionName');
    if (id == null || title == null) return null;
    final songs =
        [
          for (final item in results)
            if (item['wrapperType'] == 'track') item,
        ].indexed.toList()..sort((a, b) {
          int by(String key) =>
              (_int(a.$2, key) ?? -1).compareTo(_int(b.$2, key) ?? -1);
          final disc = by('discNumber');
          final track = disc != 0 ? disc : by('trackNumber');
          return track != 0 ? track : a.$1 - b.$1;
        });
    return LinkSnapshot(
      source: 'itunes:album:$id',
      title: plain(title),
      creator: stringAt(album, 'artistName'),
      released: released(album),
      cover: cover(album),
      tracks: _tidy([
        for (final (_, song) in songs)
          if ((stringAt(song, 'trackName'), _int(song, 'trackId')) case (
            final title?,
            final id?,
          ))
            SeenTrack(
              disc: _count(song, 'discNumber'),
              title: title,
              length: length(song),
              id: 'itunes:track:$id',
            ),
      ]),
    );
  }
  final item = results.firstOrNull;
  if (item == null) return null;
  final id = _int(item, 'trackId');
  final title = stringAt(item, 'trackName');
  if (id == null || title == null) return null;
  final song = source.contains(':track:');
  return LinkSnapshot(
    source: song ? 'itunes:track:$id' : 'itunes:$id',
    title: title,
    creator: stringAt(item, 'artistName'),
    released: released(item),
    cover: cover(item),
    album: switch (stringAt(item, 'collectionName')) {
      final album? when song => plain(album),
      _ => null,
    },
    length: song ? length(item) : null,
    edition: song ? null : 'Ebook',
  );
}

LinkSnapshot? _openLibrary(String source, Map<String, Object?> json) {
  final title = stringAt(json, 'title');
  if (title == null) return null;
  // The edition that says the most stands for the work.
  int said(Map<String, Object?> edition) => const [
    'number_of_pages',
    'publishers',
    'physical_format',
    'isbn_13',
  ].where(edition.containsKey).length;
  Map<String, Object?> best = const {};
  for (final (i, edition) in objectsAt(json, 'editions').indexed) {
    if (i == 0 || said(edition) > said(best)) best = edition;
  }
  final key = stringAt(json, 'key') ?? '';
  return LinkSnapshot(
    source: key.startsWith(_works)
        ? 'openlibrary:${key.substring(_works.length)}'
        : source,
    title: title,
    creator: stringAt(json, 'creator'),
    released: _date(stringAt(json, 'released')),
    cover: stringAt(json, rawCover),
    pages: _count(best, 'number_of_pages'),
    publisher: _strings(best, 'publishers').firstOrNull,
    edition:
        stringAt(best, 'edition_name') ?? stringAt(best, 'physical_format'),
    isbn:
        _strings(best, 'isbn_13').firstOrNull ??
        _strings(best, 'isbn_10').firstOrNull,
  );
}

LinkSnapshot? _google(String source, Map<String, Object?> json) {
  final info = _object(json, 'volumeInfo');
  final title = stringAt(info, 'title');
  if (title == null) return null;
  String? isbn(bool Function(String type) wanted) => [
    for (final id in objectsAt(info, 'industryIdentifiers'))
      if (wanted(stringAt(id, 'type') ?? '')) ?stringAt(id, 'identifier'),
  ].firstOrNull;
  final authors = _strings(info, 'authors');
  final id = stringAt(json, 'id');
  return LinkSnapshot(
    source: id == null ? source : 'googlebooks:$id',
    title: title,
    creator: authors.isEmpty ? null : authors.join(', '),
    released: _date(stringAt(info, 'publishedDate')),
    cover: stringAt(
      _object(info, 'imageLinks'),
      'thumbnail',
    )?.replaceAll('http://', 'https://'),
    pages: _count(info, 'pageCount'),
    publisher: stringAt(info, 'publisher'),
    isbn:
        isbn((type) => type == 'ISBN_13') ??
        isbn((type) => type.startsWith('ISBN')),
  );
}
