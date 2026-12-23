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
      pairTracks([ListedTrack(a)], [ListedTrack(b)]).single != null;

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
    ListedTrack of(String title) => ListedTrack(title);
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

  group('several discs', () {
    const monster = [
      'Bad Romance',
      'Alejandro',
      'Monster',
      'Speechless',
      'Dance in the Dark',
      'Telephone',
      'So Happy I Could Die',
      'Teeth',
    ];
    const fame = [
      'Just Dance',
      'LoveGame',
      'Paparazzi',
      'Poker Face',
      'Money Honey',
      'The Fame',
    ];

    /// A candidate with a disc of each list.
    AlbumCandidate online(String source, List<List<String>> discs) =>
        candidate(source, const []).copyWith(
          tracks: [
            for (final (disc, titles) in discs.indexed)
              for (final title in titles)
                TrackInfo(
                  id: 'deezer:track:$title',
                  title: title,
                  disc: discs.length > 1 ? disc + 1 : null,
                ),
          ],
        );

    /// An album of the owner's with them.
    Entry onDiscs(List<List<String>> discs) => album(const []).copyWith(
      tracks: [
        for (final (disc, titles) in discs.indexed)
          for (final (i, title) in titles.indexed)
            Track(
              disc: discs.length > 1 ? disc + 1 : null,
              n: i + 1,
              title: title,
            ),
      ],
    );

    ({List<String> said, String? extra}) evidence(Entry own, TrackFit fit) =>
        discEvidence(
          own.tracks!.map((track) => track.disc),
          fit,
          'the online album',
        );

    test('one disc matches the first of a deluxe edition', () {
      final own = onDiscs([monster]);
      final deluxe = online('deezer:album:2', [monster, fame]);
      final fit = fitAlbum(own, deluxe);
      expect(fit.discs, [(own: 1, their: 1)]);
      expect(fit.matched, 8);
      expect(fit.extra, [2]);
      // The disc too many costs nothing.
      expect(scoreOf(own, deluxe), (share: 100.0, score: 100.0, extra: 1));
      expect(suggested(own, [deluxe]), deluxe.source);
      // The edition of one disc is the album when both are there, and two
      // deluxe ones are no clear winner.
      final plain = online('deezer:album:1', [monster]);
      expect(suggested(own, [deluxe, plain]), plain.source);
      final other = online('deezer:album:3', [monster, fame]);
      expect(suggested(own, [deluxe, other]), isNull);
      // Nor is a poorer one of one disc the album before a better deluxe.
      final poorer = online('deezer:album:4', [monster.sublist(0, 7)]);
      expect(suggested(own, [deluxe, poorer]), isNull);

      final (:said, :extra) = evidence(own, fit);
      expect(said, ['Disc 1: 8 of 8 tracks match.']);
      expect(extra, 'Disc 2 is only in the online album');
    });

    test('a disc missing online counts against the match', () {
      final own = onDiscs([monster, fame]);
      final plain = online('deezer:album:1', [monster]);
      final of = scoreOf(own, plain);
      expect(of.extra, 0);
      expect(of.score, closeTo(100 * 8 / 14, 0.01));
      expect(suggested(own, [plain]), isNull);
      final (:said, :extra) = evidence(own, fitAlbum(own, plain));
      expect(said, [
        'Disc 1: 8 of 8 tracks match.',
        'Disc 2 isn’t in the online album.',
      ]);
      expect(extra, isNull);
      // The whole album is the clear winner over it.
      final whole = online('deezer:album:2', [monster, fame]);
      expect(suggested(own, [plain, whole]), whole.source);
    });

    test('discs in another order are paired by what is on them', () {
      final own = onDiscs([monster, fame]);
      final turned = online('deezer:album:1', [fame, monster]);
      final fit = fitAlbum(own, turned);
      expect(fit.discs, [(own: 1, their: 2), (own: 2, their: 1)]);
      expect(fit.matched, 14);
      expect(fit.places.first, 6, reason: 'its place in the whole list');
      expect(scoreOf(own, turned).score, 100);
      expect(evidence(own, fit).said, [
        'Disc 1: 8 of 8 tracks match Disc 2 of the online album.',
        'Disc 2: 6 of 6 tracks match Disc 1 of the online album.',
      ]);
    });

    test('the lengths tell discs with the same titles apart', () {
      List<ListedTrack> timed(List<String> lengths) => [
        for (final (i, length) in lengths.indexed)
          ListedTrack(
            i.isEven ? 'Allegro' : 'Largo',
            length: length,
            disc: i ~/ 2 + 1,
          ),
      ];
      final fit = fitLists(
        timed(['3:00', '4:00', '5:00', '6:00']),
        timed(['5:01', '6:00', '3:00', '3:59']),
        whole: true,
      );
      expect(fit.discs, [(own: 1, their: 2), (own: 2, their: 1)]);
      expect(fit.places, [2, 3, 0, 1]);
    });

    test('a list typed without discs is compared as one', () {
      final own = onDiscs([
        [...monster, ...fame],
      ]);
      final deluxe = online('deezer:album:2', [monster, fame]);
      final fit = fitAlbum(own, deluxe);
      expect(fit.byDisc, isFalse);
      expect(fit.extra, isEmpty);
      expect(fit.matched, 14);
      expect(scoreOf(own, deluxe).score, 100);
      // Its work headings are no part of what is compared.
      final headed = own.copyWith(
        tracks: [
          for (final track in own.tracks!)
            track.copyWith(work: 'Symphony No. 9'),
        ],
      );
      expect(fitAlbum(headed, deluxe).places, fit.places);
    });

    test('a moved rating has its disc on an album of several', () {
      final list = onDiscs([
        monster,
        ['Just Dance', 'My Own Song'],
      ]);
      final own = list.copyWith(
        tracks: [
          for (final track in list.tracks!)
            track.copyWith(
              rating: const {'Teeth', 'Just Dance'}.contains(track.title)
                  ? 9
                  : null,
            ),
        ],
      );
      List<(String, int?)> places(AlbumCandidate candidate) => [
        for (final track in moveRatings(own, candidate).tracks)
          (track.title, track.disc),
      ];
      expect(places(online('a:album:1', [monster, fame])), [
        ('Teeth', 1),
        ('Just Dance', 2),
      ]);
      expect(places(online('a:album:2', [monster])), [('Teeth', null)]);
    });
  });

  test('a candidate survives the cache', () {
    final before = candidate('deezer:album:1', irish);
    final after = AlbumCandidate.fromJson(before.toJson())!;
    expect(after.toJson(), before.toJson());
    expect(AlbumCandidate.fromJson(const {'title': 'x'}), isNull);
  });
}
