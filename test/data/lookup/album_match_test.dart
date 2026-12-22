import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/album_match.dart';
import 'package:library_app/data/lookup/track_info.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/track.dart';
import 'package:library_app/dev/fake_music.dart';

/// The desktop's cases (`album_match.rs` in `libri-kde`), so the two apps
/// keep suggesting the same.
void main() {
  final irish = [for (final track in irishPubSongs().tracks!) track.title];

  Entry album(List<String> tracks) => irishPubSongs().copyWith(
    tracks: tracks.isEmpty
        ? null
        : [
            for (final (i, title) in tracks.indexed)
              Track(n: i + 1, title: title),
          ],
  );

  AlbumCandidate candidate(
    String source,
    List<String> tracks, {
    String title = 'Irish Pub Songs',
    String artist = 'Various Artists',
    Released? released = const Released(1999),
  }) => AlbumCandidate(
    source: source,
    title: title,
    artist: artist,
    released: released,
    count: tracks.length,
    tracks: [
      for (final (i, title) in tracks.indexed)
        TrackInfo(id: 'deezer:track:${i + 1}', title: title),
    ],
  );

  String? suggested(
    Entry album,
    List<AlbumCandidate> candidates, {
    List<String> declined = const [],
  }) => suggestMatch(album, candidates, declined: declined)?.source;

  bool alike(String a, String b) =>
      pairTracks(
        [(title: a, artist: null)],
        [(title: b, artist: null)],
      ).single !=
      null;

  test('a typo or another spelling is still the same track', () {
    for (final (a, b) in const [
      ('Dirty Old Town', "Dirty Ol' Town"),
      ('Whiskey in the Jar', 'Whisky in the Jar'),
      ("Finnegan's Wake", 'Finnegan’s Wake'),
      ('The Fields of Athenry', 'Fields of Athenry (Live)'),
      ('Molly Malone', 'Moly Malone'),
      ('Rock & Roll', 'Rock and Roll'),
      ('Skeletá', 'Skeleta'),
      ('Dirty Old Town', 'Dirty Old Town - Remastered'),
    ]) {
      expect(alike(a, b), isTrue, reason: '$a / $b');
    }
  });

  test('another track is not', () {
    for (final (a, b) in const [
      ('Danny Boy', 'Galway Bay'),
      ('Part 1', 'Part 2'),
      ('Black Velvet Band', 'Black Velvet Boots'),
      ('The Wild Rover', 'The Irish Rover'),
    ]) {
      expect(alike(a, b), isFalse, reason: '$a / $b');
    }
  });

  test('each track is used once, the nearest place among equals', () {
    ListedTrack of(String title) => (title: title, artist: null);
    expect(
      pairTracks(
        [of('Intro'), of('Danny Boy'), of('Intro')],
        [of('Intro'), of('Danny Boy'), of('Intro')],
      ),
      [0, 1, 2],
    );
    expect(pairTracks([of('Intro'), of('Intro')], [of('Intro')]), [0, null]);
  });

  test('a different edition with the same title loses to the right one', () {
    final own = album(irish);
    final right = candidate('deezer:album:1', irish);
    final other = candidate('deezer:album:2', const [
      'The Foggy Dew',
      'Carrickfergus',
      'The Irish Rover',
      'Raglan Road',
    ]);
    expect(suggested(own, [other, right]), 'deezer:album:1');
    // All the tracks and as many more: the longer list scores lower.
    final deluxe = candidate('deezer:album:3', [
      ...irish,
      for (var i = 0; i < 8; i++) 'Bonus reel number ${'abcdefgh'[i]}',
    ]);
    expect(suggested(own, [deluxe, right]), 'deezer:album:1');
  });

  test('too close to call, or too few tracks, gives no suggestion', () {
    final own = album(irish);
    final first = candidate('deezer:album:1', irish);
    final nearly = candidate('deezer:album:2', [
      'The Foggy Dew',
      ...irish.skip(1),
    ]);
    expect(suggested(own, [first, nearly]), isNull);
    expect(suggested(own, [candidate('c', irish.sublist(0, 11))]), isNull);
    expect(suggested(own, [candidate('d', irish.sublist(0, 12))]), 'd');
    expect(suggested(own, const []), isNull);
  });

  test('a declined candidate is skipped', () {
    final own = album(irish);
    final both = [
      candidate('deezer:album:1', irish),
      candidate('deezer:album:2', irish.sublist(0, 13)),
    ];
    expect(suggested(own, both), 'deezer:album:1');
    const declined = ['deezer:album:1'];
    expect(suggested(own, both, declined: declined), 'deezer:album:2');
    expect(suggested(own, [both.first], declined: declined), isNull);
  });

  test('the year may be one off and no more', () {
    final own = album(irish);
    for (final (released, found) in const [
      (Released(1997), false),
      (Released(1998), true),
      (Released(1999, 12, 1), true),
      (Released(2000), true),
      (Released(2001), false),
      (null, true),
    ]) {
      final of = [candidate('a', irish, released: released)];
      expect(suggested(own, of) != null, found, reason: '$released');
    }
    final undated = own.copyWith(released: null);
    expect(
      suggested(undated, [
        candidate('a', irish, released: const Released(2020)),
      ]),
      'a',
    );
  });

  test('the title and the artist must be the album\'s', () {
    bool of(String title, String artist) =>
        suggested(album(irish), [
          candidate('a', irish, title: title, artist: artist),
        ]) !=
        null;
    expect(of('IRISH PUB SONGS [Remastered]', 'various artists'), isTrue);
    expect(of('Irish Pub-Songs (Live)', 'Various'), isTrue);
    expect(of('Irish Pub Songs', 'The Irish Travelers'), isFalse);
    expect(
      of('Irish Pub Songs: Drinking Songs from Ireland', 'Various Artists'),
      isFalse,
    );
    final bjork = album(irish).copyWith(creator: 'Björk');
    expect(suggested(bjork, [candidate('a', irish, artist: 'BJORK')]), 'a');
  });

  test('without tracks only the one candidate is suggested', () {
    final own = album(const []);
    final a = candidate('deezer:album:1', irish);
    final b = candidate('deezer:album:2', const ['Danny Boy']);
    expect(suggested(own, [a]), a.source);
    expect(suggested(own, [a, b]), isNull);
    expect(suggested(own, [a, b], declined: [a.source]), b.source);
    expect(suggested(own.copyWith(creator: null), [a]), isNull);
  });

  test('the evidence counts the album\'s tracks', () {
    expect(matchEvidence(album(irish), 14), '14 of 16 tracks match');
    expect(matchEvidence(album(const ['A']), 1), '1 of 1 track matches');
    expect(matchEvidence(album(const []), 0), 'Title and artist match');
    final rated = album(const []).copyWith(
      tracks: const [
        Track(title: 'A', rating: 1),
        Track(title: 'B', rating: 2),
      ],
    );
    expect(matchEvidence(rated, 2), '2 of 2 rated tracks match');
  });

  test('ratings move to the track of the same name; one without is said', () {
    final own = irishPubSongs().copyWith(
      tracks: const [
        Track(n: 1, title: 'Dirty Old Town', rating: 9),
        Track(n: 2, title: 'Danny Boy'),
        Track(n: 3, title: 'My Own Bonus Song', rating: 7),
      ],
    );
    final theirs = candidate('a', const ['Danny Boy', "Dirty Ol' Town"]);
    final moved = moveRatings(own, theirs);
    expect(moved.tracks, const [
      Track(title: "Dirty Ol' Town", id: 'deezer:track:2', rating: 9),
    ]);
    expect(moved.lost, ['My Own Bonus Song']);
    expect(
      lostRatingsLine(moved.lost),
      '1 rating can’t be moved: My Own Bonus Song',
    );
    expect(lostRatingsLine(const ['A', 'B']), '2 ratings can’t be moved: A, B');
    expect(lostRatingsLine(const []), isNull);
    // Rated tracks alone are no list to replace: what has no counterpart
    // stays.
    const alone = [Track(title: 'My Own Bonus Song', rating: 7)];
    final kept = moveRatings(own.copyWith(tracks: alone), theirs);
    expect(kept.tracks, alone);
    expect(kept.lost, isEmpty);
  });

  test('a candidate survives the cache', () {
    final before = candidate('deezer:album:1', irish);
    final after = AlbumCandidate.fromJson(before.toJson())!;
    expect(after.toJson(), before.toJson());
    expect(AlbumCandidate.fromJson(const {'title': 'x'}), isNull);
  });
}
