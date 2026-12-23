import '../data/lookup/lookup_match.dart';
import '../data/lookup/music_lookup.dart';
import '../data/lookup/music_source.dart';
import '../data/lookup/track_info.dart';
import '../data/models/entry.dart';
import '../data/models/entry_id.dart';
import '../data/models/entry_kind.dart';
import '../data/models/entry_status.dart';
import '../data/models/media_type.dart';
import '../data/models/released.dart';
import '../data/models/track.dart';
import 'disc_albums.dart';
import 'fake_lookup.dart';

/// The music lookup of the fake (Add / edit entry › Music search), with the
/// mockup's "ghost" search: three artists, 412 albums and 2,960 songs (the
/// mockup's rows first, generated ones after, so the paging has pages to
/// ask), and Ghost's 38 records newest first. Any other search answers
/// from [fakeCatalog], and its artists are the catalog's. "the hills
/// weeknd" is the mockup's song search with versions (New entry: song
/// results, versions grouped, and the frames after it), standard and extended.

/// The mockup's artists with their album counts, most fans first.
const _ghostArtists = [
  ('Ghost', 38),
  ('Ghostface Killah', 27),
  ('Ghostemane', 45),
];

/// (record type, title, artist, year).
const _ghostAlbums = [
  ('album', 'Skeletá', 'Ghost', 2025),
  ('album', 'Impera', 'Ghost', 2022),
  ('album', 'Ghost Stories', 'Coldplay', 2014),
  ('album', 'Prequelle', 'Ghost', 2018),
  ('album', 'Meliora', 'Ghost', 2015),
  ('album', 'Ghosts V: Together', 'Nine Inch Nails', 2020),
  ('album', 'Infestissumam', 'Ghost', 2013),
];

/// (title, artist, album, year).
const _ghostSongs = [
  ('Ghost', 'Justin Bieber', 'Justice', 2021),
  ('Mary On A Cross', 'Ghost', 'Seven Inches of Satanic Panic', 2019),
  ('Ghost Town', 'Kanye West', 'ye', 2018),
  ('Square Hammer', 'Ghost', 'Popestar', 2016),
  ('Dance Macabre', 'Ghost', 'Prequelle', 2018),
  ('Ghostbusters', 'Ray Parker Jr.', 'Ghostbusters', 1984),
  ('Ghost', 'Ella Henderson', 'Chapter One', 2014),
];

/// Ghost's records as the mockup lists them, newest first: (record type,
/// title, year, songs).
const _ghostRecords = <(String, String, int, List<String>)>[
  ('album', 'Skeletá', 2025, ['Satanized', 'Lachryma', 'Peacefield']),
  ('album', 'Rite Here Rite Now (Original Soundtrack)', 2024, []),
  ('ep', 'Phantomime', 2023, []),
  (
    'album',
    'Impera',
    2022,
    ['Spillways', 'Call Me Little Sunshine', 'Kaisarion'],
  ),
  ('single', 'Seven Inches of Satanic Panic', 2019, ['Mary On A Cross']),
  ('album', 'Prequelle', 2018, ['Rats', 'Dance Macabre']),
  ('ep', 'Popestar', 2016, ['Square Hammer']),
  ('album', 'Meliora', 2015, []),
  ('album', 'Infestissumam', 2013, []),
];

const _ghostAlbumTotal = 412;
const _ghostSongTotal = 2960;

LookupMatch _album(String type, String title, String artist, int year) {
  final id = 'fake:album:${slugify('$artist $title')}';
  return LookupMatch(
    type: MediaType.music,
    title: title,
    source: id,
    creator: artist,
    released: Released(year),
    recordType: type,
    coverUrl: 'fake://cover/square/$id',
  );
}

LookupMatch _song(String title, String artist, String album, int year) {
  final albumId = 'fake:album:${slugify('$artist $album')}';
  return LookupMatch(
    type: MediaType.music,
    title: title,
    source: 'fake:track:${slugify('$artist $title')}',
    creator: artist,
    album: album,
    albumSource: albumId,
    released: Released(year),
    coverUrl: 'fake://cover/square/$albumId',
  );
}

ArtistHit _artist(String name, int albums) => ArtistHit(
  source: 'fake:artist:${slugify(name)}',
  name: name,
  pictureUrl: 'fake://cover/square/artist:${slugify(name)}',
  albums: albums,
);

/// Row [i] of the "ghost" search: the mockup's, then generated ones.
LookupMatch _ghostRow(MusicScope scope, int i) {
  if (scope == MusicScope.albums) {
    if (i < _ghostAlbums.length) {
      final (type, title, artist, year) = _ghostAlbums[i];
      return _album(type, title, artist, year);
    }
    return _album(
      'album',
      'Ghost Notes, Vol. ${i - 6}',
      'The Night Shift',
      2010,
    );
  }
  if (i < _ghostSongs.length) {
    final (title, artist, album, year) = _ghostSongs[i];
    return _song(title, artist, album, year);
  }
  return _song('Ghost Light ${i - 6}', 'The Night Shift', 'Ghost Notes', 2010);
}

/// An artist's records, newest first: Ghost's are the mockup's and older
/// singles up to 38, anyone else's are theirs in the catalog, else
/// generated ones as many as their row counts.
List<LookupMatch> _artistAlbums(String name) {
  final count = _ghostArtists.where((a) => a.$1 == name).firstOrNull?.$2;
  if (name == 'Ghost') {
    return [
      for (final (type, title, year, _) in _ghostRecords)
        _album(type, title, name, year),
      for (var n = 1; n <= count! - _ghostRecords.length; n++)
        _album('single', 'Ritual Sessions, No. $n', name, 2012 - n ~/ 6),
    ];
  }
  if (count == null) {
    return [
      for (final match in fakeCatalog)
        if (match.type == MediaType.music &&
            match.album == null &&
            match.creator == name)
          match,
    ];
  }
  return [
    for (var n = count; n >= 1; n--)
      _album('album', '$name, Vol. $n', name, 1995 + n ~/ 2),
  ];
}

/// An artist's songs, album by album, newest first.
List<LookupMatch> _artistSongs(String name) {
  if (name == 'Ghost') {
    final albums = _artistAlbums(name);
    return [
      for (final (_, title, year, songs) in _ghostRecords)
        for (final song in songs) _song(song, name, title, year),
      for (final single in albums.skip(_ghostRecords.length))
        _song(single.title, name, single.title, single.released!.year),
    ];
  }
  final albums = _artistAlbums(name);
  if (albums.any((album) => album.source.startsWith('fake:album:'))) {
    return [
      for (final album in albums)
        _song('${album.title}: Intro', name, album.title, album.released!.year),
    ];
  }
  return [
    for (final match in fakeCatalog)
      if (match.type == MediaType.music &&
          match.album != null &&
          match.creator == name)
        match,
  ];
}

/// The Weeknd's records in the "the hills weeknd" search, by a short name:
/// (id, title, record type, date). The search names no date, as Deezer's
/// does not; [fakeAlbumFacts] knows them.
const _weekndRecords = {
  'madness': (
    'weeknd-madness',
    'Beauty Behind the Madness',
    'album',
    Released(2015, 8, 28),
  ),
  'highlights': (
    'weeknd-highlights',
    'The Highlights',
    'album',
    Released(2021, 2, 5),
  ),
  'deluxe': (
    'weeknd-highlights-deluxe',
    'The Highlights (Deluxe)',
    'album',
    Released(2024, 2, 9),
  ),
  'remixes': (
    'weeknd-hills-remixes',
    'The Hills (Remixes)',
    'single',
    Released(2015, 10, 9),
  ),
  'hills': ('lana-hills', 'Hills', 'single', Released(2020)),
  'nights': ('weeknd-nights', 'Night Drives', 'single', Released(2012)),
};

/// What [FakeLookupSource.albumFacts] answers, by album id.
final fakeAlbumFacts = <String, AlbumFacts>{
  for (final (id, _, type, released) in _weekndRecords.values)
    for (final album in ['fake:album:$id', 'itunes:album:$id'])
      album: (released: released, recordType: type),
};

/// A song hit on one of [_weekndRecords], undated as a search's are.
LookupMatch _hit(
  String title,
  String record, {
  String artist = 'The Weeknd',
  String provider = 'fake',
  int seconds = 242,
}) {
  final (id, album, _, _) = _weekndRecords[record]!;
  return LookupMatch(
    type: MediaType.music,
    title: title,
    source: '$provider:track:${slugify('$title $id')}',
    creator: artist,
    album: album,
    albumSource: '$provider:album:$id',
    duration: Duration(seconds: seconds),
    coverUrl: 'fake://cover/square/fake:album:$id',
  );
}

List<LookupMatch> _nightDrives(int count, {String provider = 'fake'}) => [
  for (var n = 1; n <= count; n++)
    _hit('Night Drive $n', 'nights', provider: provider),
];

/// "the hills weeknd": 24 songs, the best-of's copy of The Hills found
/// before the original.
List<LookupMatch> _hillsHits() => [
  _hit('The Hills', 'highlights'),
  _hit('The Hills', 'deluxe'),
  _hit('The Hills', 'madness'),
  _hit('The Hills (Remix)', 'remixes', artist: 'The Weeknd, Eminem'),
  _hit("Can't Feel My Face", 'madness', seconds: 213),
  _hit("Can't Feel My Face", 'highlights', seconds: 213),
  _hit('Hills', 'hills', artist: 'Lana Del Rey'),
  ..._nightDrives(20),
];

/// The Weeknd's 412 songs, dated and typed as an artist's list is, 180 on
/// the first page.
List<LookupMatch> _weekndSongs() => [
  for (final hit in [
    _hit('The Hills', 'madness'),
    _hit("Can't Feel My Face", 'madness', seconds: 213),
    ..._nightDrives(_weekndFirstPage - 2),
    _hit('The Hills', 'highlights'),
    _hit('The Hills', 'deluxe'),
    _hit('The Hills (Remix)', 'remixes'),
    ..._nightDrives(_weekndTotal - 3).skip(_weekndFirstPage - 2),
  ])
    hit.copyWith(
      released: fakeAlbumFacts[hit.albumSource]!.released,
      recordType: fakeAlbumFacts[hit.albumSource]!.recordType,
    ),
];

const _weekndFirstPage = 180;
const _weekndTotal = 412;

/// The Weeknd's songs, or the "the hills…" song search: with "weeknd" typed
/// all in one page, without it the original only on the second. Null for
/// any other list.
MusicPage? _hillsPage(MusicRequest request) {
  if (request.scope != MusicScope.songs) return null;
  final first = request.cursor == 0;
  switch (request.list) {
    case MusicArtist(name: 'The Weeknd'):
      final songs = _weekndSongs();
      return MusicPage(
        matches: first
            ? songs.take(_weekndFirstPage).toList()
            : songs.skip(_weekndFirstPage).toList(),
        total: _weekndTotal,
        next: first ? _weekndFirstPage : null,
      );
    case MusicSearch(:final query) when query.toLowerCase() == 'the hills':
      return first
          ? MusicPage(
              matches: _hillsHits().take(2).toList(),
              total: 5,
              next: musicPageSize,
              artists: [_artist('The Weeknd', 87)],
            )
          : MusicPage(matches: _hillsHits().skip(2).take(3).toList(), total: 5);
    case MusicSearch(:final query)
        when query.toLowerCase().startsWith('the hills week'):
      final hits = _hillsHits();
      return MusicPage(
        matches: hits,
        total: hits.length,
        artists: [_artist('The Weeknd', 87)],
      );
    default:
      return null;
  }
}

/// The second catalog's songs for "the hills weeknd" (18 of them) and for
/// The Weeknd; null for any other list.
MusicPage? fakeExtendedPage(MusicRequest request) {
  if (request.scope != MusicScope.songs) return null;
  final hits = [
    _hit('The Hills', 'highlights', provider: 'itunes'),
    _hit('The Hills', 'madness', provider: 'itunes'),
    _hit(
      'The Hills (Remix)',
      'remixes',
      artist: 'The Weeknd, Eminem',
      provider: 'itunes',
    ),
    _hit('Often', 'madness', provider: 'itunes', seconds: 249),
    ..._nightDrives(15, provider: 'itunes'),
  ];
  return switch (request.list) {
    MusicArtist(name: 'The Weeknd') => MusicPage(
      matches: hits,
      total: hits.length,
    ),
    MusicSearch(:final query)
        when query.toLowerCase().startsWith('the hills week') =>
      MusicPage(
        matches: hits,
        total: hits.length,
        artists: const [
          ArtistHit(source: 'itunes:artist:479756766', name: 'The Weeknd'),
        ],
      ),
    _ => null,
  };
}

/// The compilations the fake suggests as an album's online match
/// (`album_match.dart`), the desktop's: Irish Pub Songs as the owner of
/// [irishPubSongs] has it but for two songs and one spelling, and another
/// album of the same name. The year, the id and the tracks.
const _compilations = <(int, String, List<String>)>[
  (
    1999,
    'fake:album:irish-pub-songs',
    [
      'The Irish Rover',
      'Whiskey in the Jar',
      'The Wild Rover',
      "Dirty Ol' Town",
      'Molly Malone',
      'The Fields of Athenry',
      'The Black Velvet Band',
      'Danny Boy',
      'The Leaving of Liverpool',
      "Finnegan's Wake",
      'Seven Drunken Nights',
      'The Rocky Road to Dublin',
      'Galway Bay',
      "I'll Tell Me Ma",
      'Star of the County Down',
      "Whiskey, You're the Devil",
    ],
  ),
  (
    2012,
    'fake:album:irish-pub-songs-2012',
    ['The Foggy Dew', 'Carrickfergus', 'The Irish Rover', 'Raglan Road'],
  ),
];

/// The mockup's example (Entry › Album match review) as its owner saved it:
/// a compilation of 1999 with 16 tracks entered by hand and no online
/// match. The first of [_compilations] is its match. Dev and tests only; it
/// is not in the fixture.
Entry irishPubSongs({Map<String, int> ratings = const {}, String? coverFrom}) =>
    Entry(
      id: 'music/irish-pub-songs-various-artists',
      type: MediaType.music,
      kind: EntryKind.album,
      title: 'Irish Pub Songs',
      creator: 'Various Artists',
      released: const Released(1999),
      status: EntryStatus.done,
      added: DateTime(2026, 12),
      coverFrom: coverFrom,
      tracks: [
        for (final (i, title) in const [
          'The Irish Rover',
          'Whiskey in the Jar',
          'The Wild Rover',
          'Dirty Old Town',
          'Molly Malone',
          'The Fields of Athenry',
          'Black Velvet Band',
          'Danny Boy',
          'The Leaving of Liverpool',
          "Finnegan's Wake",
          'Seven Drunken Nights',
          'The Rocky Road to Dublin',
          'Galway Bay',
          "I'll Tell Me Ma",
          'The Holy Ground',
          'The Parting Glass',
        ].indexed)
          Track(n: i + 1, title: title, rating: ratings[title]),
      ],
    );

LookupMatch _compilation(int year, String id) => LookupMatch(
  type: MediaType.music,
  title: 'Irish Pub Songs',
  source: id,
  creator: 'Various Artists',
  released: Released(year),
  recordType: 'compilation',
  coverUrl: 'fake://cover/square/$id',
);

/// The compilations titled [title], and Lady Gaga's album of two discs.
List<TitledAlbum> fakeTitledAlbums(String title) => [
  if (title.toLowerCase().startsWith('the fame monster'))
    (
      album: const LookupMatch(
        type: MediaType.music,
        title: 'The Fame Monster (Deluxe Edition)',
        source: fameMonsterMatch,
        creator: 'Lady Gaga',
        released: Released(2009),
        recordType: 'album',
        coverUrl: 'fake://cover/square/$fameMonsterMatch',
      ),
      tracks: fameMonsterTracks.length,
    ),
  if (title.toLowerCase() == 'irish pub songs')
    for (final (year, id, tracks) in _compilations)
      (album: _compilation(year, id), tracks: tracks.length),
];

/// The track list of the compilation with the id [source], or null.
List<TrackInfo>? fakeCompilationTracks(String source) {
  if (source == fameMonsterMatch) return fameMonsterTracks;
  for (final (_, id, tracks) in _compilations) {
    if (id != source) continue;
    return [
      for (final (i, title) in tracks.indexed)
        TrackInfo(id: 'fake:track:${slugify(id)}:${i + 1}', title: title),
    ];
  }
  return null;
}

/// A music page of the fake.
MusicPage fakeMusicPage(MusicRequest request, {int limit = musicPageSize}) {
  if (_hillsPage(request) case final page?) return page;
  final cursor = request.cursor;
  final songs = request.scope == MusicScope.songs;
  MusicPage slice(
    List<LookupMatch> rows, {
    List<ArtistHit> artists = const [],
  }) {
    final end = (cursor + limit).clamp(0, rows.length);
    return MusicPage(
      matches: rows.skip(cursor).take(limit).toList(),
      total: rows.length,
      next: end < rows.length ? end : null,
      artists: cursor == 0 ? artists : const [],
    );
  }

  switch (request.list) {
    case MusicArtist(:final name):
      return slice(songs ? _artistSongs(name) : _artistAlbums(name));
    case MusicSearch(:final query):
      final q = query.trim().toLowerCase();
      if (q.startsWith('ghost')) {
        final total = songs ? _ghostSongTotal : _ghostAlbumTotal;
        final end = (cursor + limit).clamp(0, total);
        return MusicPage(
          matches: [
            for (var i = cursor; i < end; i++) _ghostRow(request.scope, i),
          ],
          total: total,
          next: end < total ? end : null,
          artists: cursor == 0
              ? [
                  for (final (name, albums) in _ghostArtists)
                    _artist(name, albums),
                ]
              : const [],
        );
      }
      if (!songs && q.contains('irish pub songs')) {
        return slice([
          for (final (year, id, _) in _compilations) _compilation(year, id),
        ]);
      }
      final music = fakeCatalog.where((m) => m.type == MediaType.music);
      final names = <String>{
        for (final match in music)
          if (match.creator case final creator?
              when creator.toLowerCase().contains(q))
            creator,
      };
      return slice(
        [
          for (final match in FakeLookupSource.catalogSearch(
            query,
            type: MediaType.music,
          ))
            if ((match.album != null) == songs) match,
        ],
        artists: [
          for (final name in names.take(matchingArtists))
            _artist(name, _artistAlbums(name).length),
        ],
      );
  }
}
