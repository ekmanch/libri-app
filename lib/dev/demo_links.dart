import '../data/lookup/link_check_store.dart';
import '../data/lookup/lookup_source.dart' show rawCover;
import '../data/models/entry.dart';
import '../data/models/entry_kind.dart';
import '../data/models/entry_status.dart';
import '../data/models/library.dart';
import '../data/models/link_snapshot.dart';
import '../data/models/media_type.dart';
import '../data/models/online_matches.dart';
import '../data/models/released.dart';
import '../data/models/season.dart';
import '../data/models/track.dart';
import 'fake_music.dart';

/// The online links of the mockups (Settings › Library data and the screens
/// behind it), for the tests and the captures: five suggestions with Irish
/// Pub Songs the third, two broken links, three relinked titles and four
/// albums without suggestions. Dev and tests only.
class DemoLinks {
  DemoLinks._(this.library, this.matches, this.records, this.full);

  /// The links put into [library] as they are on [today].
  factory DemoLinks.of(Library library, {required DateTime today}) {
    DateTime ago(int days) =>
        DateTime(today.year, today.month, today.day - days);
    final entries = {for (final e in library.entries) e.id: e};
    void put(Entry entry) => entries[entry.id] = entry;
    final records = <String, Object?>{};
    var matches = OnlineMatches.none;

    // The suggestions; the oldest has waited two months, so the home
    // mentions them.
    final suggested = [
      _album('At Dawn', 'My Morning Jacket', 2001, tracks: 14),
      _album('Live 1975–85', 'Bruce Springsteen', 1986, tracks: 40),
      _timed(irishPubSongs()),
      _album('Roots Radicals', 'Rancid', 1995, tracks: 8),
      _album('Winter Songs', 'Various Artists', 2004, tracks: 12),
    ];
    for (final (i, album) in suggested.indexed) {
      final source = 'deezer:album:${101 + i}';
      final online = fakeCompilationTracks('fake:album:irish-pub-songs')!;
      records[source] = deezerAlbum(
        source,
        album.title,
        album.creator!,
        '${album.released!.year}',
        i == 2
            ? [for (final track in online) (track.title, 200)]
            : [for (final track in album.tracks!) (track.title, 200)],
      );
      put(album);
      matches = matches.suggest(album.id, source, ago(i == 0 ? 61 : 20 - i));
    }

    // The broken links.
    final evilUrges = demoAlbum(12, 'deezer:album:1', 'Evil Urges');
    final album = _album('Evil Urges', 'My Morning Jacket', 2008);
    put(album.copyWith(source: evilUrges.source, tracks: null));
    matches = matches.breakLink(
      album.id,
      BrokenLink(
        source: evilUrges.source,
        notFound: [ago(8), ago(4), ago(1)],
        lastSeen: evilUrges,
        replacement: demoAlbum(15, 'deezer:album:2', 'Evil Urges (Deluxe)'),
      ),
    );
    final severance = demoShow('tmdb:tv:1');
    final show =
        _entry(
          MediaType.shows,
          'shows/severance-2022',
          'Severance',
          null,
          null,
        ).copyWith(
          source: severance.source,
          seasons: const [
            Season(season: 1, released: Released(2022, 2, 18), status: _done),
            Season(season: 2, released: Released(2025, 1, 17), status: _done),
          ],
        );
    put(show);
    matches = matches.breakLink(
      show.id,
      BrokenLink(
        source: severance.source,
        notFound: [ago(13), ago(9), ago(5)],
        lastSeen: severance,
        replacement: demoShow('tmdb:tv:2', special: true),
      ),
    );

    // The relinked ones, one of them new.
    void relinked(Entry entry, String from, RelinkReason reason, int days) {
      put(entry);
      final news = entry.type == MediaType.shows;
      matches = matches.relink(
        entry.id,
        Relinked(
          from: from,
          to: entry.source!,
          reason: reason,
          date: ago(days),
          split: news,
          seen: !news,
        ),
      );
    }

    relinked(
      _entry(
        MediaType.movies,
        'movies/alien-romulus-2024',
        'Alien: Romulus',
        'Fede Álvarez',
        2024,
      ).copyWith(source: 'tmdb:movie:4'),
      'tmdb:movie:3',
      RelinkReason.merged,
      20,
    );
    relinked(
      _album('Sky City', 'Amason', 2015).copyWith(source: 'deezer:album:4'),
      'deezer:album:3',
      RelinkReason.reissued,
      2,
    );
    relinked(
      _entry(
        MediaType.shows,
        'shows/stranger-things-2016',
        'Stranger Things',
        null,
        null,
      ).copyWith(
        source: 'tmdb:tv:4',
        seasons: const [
          Season(season: 1, released: Released(2016, 7, 15), status: _done),
          Season(season: 2, released: Released(2017, 10, 27), status: _done),
        ],
      ),
      'tmdb:tv:3',
      RelinkReason.merged,
      4,
    );

    // The albums without suggestions.
    for (final (title, artist, days) in const [
      ('Fourth of July', 'Various Artists', 1),
      ('Mixtape 2004', 'Various Artists', 20),
      ('Live at Roskilde', 'Kent', 22),
      ('Bootlegs', 'Pearl Jam', 40),
    ]) {
      final album = _album(title, artist, 2004);
      put(album);
      matches = matches.stop(album.id, date: ago(days));
    }
    return DemoLinks._(
      library.copyWith(entries: entries.values.toList()),
      matches,
      records,
      (
        day: ago(1),
        counts: const {
          MediaType.music: 577,
          MediaType.movies: 268,
          MediaType.shows: 115,
          MediaType.books: 105,
          MediaType.games: 96,
          MediaType.anime: 16,
        },
      ),
    );
  }

  final Library library;
  final OnlineMatches matches;

  /// What the suggested ids answer, for `FakeLookupSource.records`.
  final Map<String, Object?> records;
  final FullLinkCheck full;
}

const _done = EntryStatus.done;

Entry _entry(
  MediaType type,
  String id,
  String title,
  String? creator,
  int? year,
) => Entry(
  id: id,
  type: type,
  title: title,
  creator: creator,
  released: year == null ? null : Released(year),
  status: EntryStatus.done,
  added: DateTime(2026, 12),
);

/// An album without a link, with [tracks] tracks entered by hand.
Entry _album(String title, String artist, int year, {int tracks = 0}) {
  String slug(String text) => text
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  return _entry(
    MediaType.music,
    'music/${slug(title)}-${slug(artist)}',
    title,
    artist,
    year,
  ).copyWith(
    kind: EntryKind.album,
    tracks: tracks == 0
        ? null
        : [for (var n = 1; n <= tracks; n++) Track(n: n, title: 'Track $n')],
  );
}

/// An album as Deezer answers for its id: each track's title and its length
/// in seconds.
Map<String, Object?> deezerAlbum(
  String source,
  String title,
  String artist,
  String released,
  List<(String, int)> tracks,
) => {
  'id': int.parse(source.split(':').last),
  'title': title,
  'artist': {'name': artist},
  'release_date': released,
  rawCover: 'fake://cover/square/$source',
  'tracks': {
    'data': [
      for (final (i, (title, seconds)) in tracks.indexed)
        {
          'id': int.parse(source.split(':').last) * 1000 + i,
          'title': title,
          'duration': seconds,
        },
    ],
  },
};

/// The tracks of the mockup's album, the last three on the reissue alone.
const demoTracks = [
  ('Evil Urges', 321),
  ("Touch Me I'm Going to Scream Pt. 1", 237),
  ('Highly Suspicious', 187),
  ("I'm Amazed", 274),
  ('Thank You Too!', 252),
  ('Sec Walkin', 219),
  ('Two Halves', 157),
  ('Librarian', 261),
  ('Look at You', 221),
  ('Aluminum Park', 223),
  ('Remnants', 377),
  ("Touch Me I'm Going to Scream Pt. 2", 531),
  ('Evil Urges (Live)', 348),
  ("I'm Amazed (Demo)", 242),
  ('Librarian (Demo)', 112),
];

/// The album the mockup compares, with its first [tracks] tracks.
LinkSnapshot demoAlbum(int tracks, String source, String title) => LinkSnapshot(
  source: source,
  title: title,
  creator: 'My Morning Jacket',
  released: const Released(2008),
  cover: 'fake://cover/square/$source',
  tracks: [
    for (final (title, seconds) in demoTracks.take(tracks))
      SeenTrack(title: title, length: minutesText(seconds)),
  ],
);

/// The show the mockup compares, with a special or without.
LinkSnapshot demoShow(String source, {bool special = false}) => LinkSnapshot(
  source: source,
  title: 'Severance',
  released: const Released(2022),
  cover: 'fake://cover/poster/$source',
  seasons: [
    SeenSeason(1, [
      for (final (i, title) in const [
        'Good News About Hell',
        'Half Loop',
        'In Perpetuity',
        'The You You Are',
        'The Grim Barbarity of Optics and Design',
        'Hide and Seek',
        'Defiant Jazz',
        "What's for Dinner?",
        'The We We Are',
      ].indexed)
        SeenEpisode(
          i + 1,
          title: title,
          aired: DateTime(2022, 2, 11 + 7 * (i == 0 ? 1 : i)),
        ),
    ]),
    SeenSeason(2, [
      for (final (i, title) in const [
        'Hello, Ms. Cobel',
        'Goodbye, Mrs. Selvig',
        'Who Is Alive?',
        "Woe's Hollow",
        "Trojan's Horse",
        'Attila',
        'Chikhai Bardo',
        'Sweet Vitriol',
        'The After Hours',
        'Cold Harbor',
      ].indexed)
        SeenEpisode(i + 1, title: title, aired: DateTime(2025, 1, 17 + 7 * i)),
    ]),
    if (special)
      const SeenSeason(0, [SeenEpisode(1, title: 'Lumon Is Listening')]),
  ],
);

/// [album] with the lengths of the mockup's first four tracks, as a list made
/// by hand has them.
Entry _timed(Entry album) => album.copyWith(
  tracks: [
    for (final (i, track) in album.tracks!.indexed)
      track.copyWith(
        length: i < 4 ? const ['3:12', '4:05', '2:58', '3:40'][i] : '3:20',
      ),
  ],
);
