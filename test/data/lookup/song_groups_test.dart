import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/lookup/song_groups.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';

var _ids = 0;

LookupMatch _hit(
  String title,
  String album, {
  String artist = 'The Weeknd',
  Released? on,
  String? type = 'album',
  String? id,
  String? albumId,
}) => LookupMatch(
  type: MediaType.music,
  title: title,
  source: id ?? 'x:track:${++_ids}',
  creator: artist,
  album: album,
  albumSource: albumId ?? 'x:album:$album',
  released: on,
  recordType: type,
);

final _madness = _hit(
  'The Hills',
  'Beauty Behind the Madness',
  on: const Released(2015, 8, 28),
);
final _highlights = _hit(
  'The Hills',
  'The Highlights',
  on: const Released(2021, 2, 5),
);
final _deluxe = _hit(
  'The Hills',
  'The Highlights (Deluxe)',
  on: const Released(2024, 2, 9),
);

List<SongGroup> _group(
  List<LookupMatch> hits, {
  bool Function(LookupMatch)? known,
  bool complete = true,
  String? held,
}) => groupSongs(
  hits,
  known: known ?? (_) => true,
  complete: complete,
  held: held,
);

void main() {
  group('ranking', () {
    List<String> ranked(
      String query,
      List<LookupMatch> hits, {
      Set<String> fieldHits = const {},
    }) => [
      for (final song in rankSongs(_group(hits), query, fieldHits: fieldHits))
        '${song.title} · ${song.shown.creator}',
    ];

    test('a song named with its artist comes before other versions and other '
        'songs', () {
      expect(
        ranked('the hills weeknd', [
          _hit("Can't Feel My Face", 'Beauty Behind the Madness'),
          _hit('Hills', 'Hills', artist: 'Lana Del Rey'),
          _hit('The Hills (Remix)', 'The Hills (Remixes)'),
          _madness,
        ]),
        [
          'The Hills · The Weeknd',
          'The Hills (Remix) · The Weeknd',
          "Can't Feel My Face · The Weeknd",
          'Hills · Lana Del Rey',
        ],
      );
    });

    test('an exact title is at the top, then titles that start with the '
        'words, then the words anywhere', () {
      expect(
        ranked('ghost', [
          _hit('Rats', 'Prequelle', artist: 'Ghost'),
          _hit('Ghost Town', 'ye', artist: 'Kanye West'),
          _hit('Nothing Alike', 'Other', artist: 'Someone'),
          _hit('Ghost', 'Justice', artist: 'Justin Bieber'),
        ]),
        [
          'Ghost · Justin Bieber',
          'Ghost Town · Kanye West',
          'Rats · Ghost',
          'Nothing Alike · Someone',
        ],
      );
    });

    test('the last word may still be being typed, the artist first or last, '
        'and accents and a remaster note do not count', () {
      final hills = _madness;
      expect(songScore('the hills week', hills), 95);
      expect(songScore('weeknd the hills', hills), 95);
      expect(songScore('hills the weeknd', hills), 95);
      expect(
        songScore(
          'under bridge chili',
          _hit('Under the Bridge', 'A', artist: 'Red Hot Chili Peppers'),
        ),
        95,
      );
      expect(songScore('The Hills', hills), 100);
      expect(songScore('hills madness', hills), 60);
      expect(songScore('hills adele', hills), inExclusiveRange(0, 60));
      expect(songScore('adele', hills), 0);
      expect(songScore('', hills), 0);
      expect(
        songScore('dreams', _hit('Dreams (2004 Remaster)', 'Rumours')),
        100,
      );
      expect(songScore('skeleta', _hit('Skeletá', 'Skeletá')), 100);
    });

    test('equals keep the order they came in, but for those the title and '
        'artist search found', () {
      final (a, b, c) = (
        _hit('Halo', 'A', artist: 'One'),
        _hit('Halo', 'B', artist: 'Two'),
        _hit('Halo', 'C', artist: 'Three'),
      );
      expect(ranked('halo', [a, b, c]), [
        'Halo · One',
        'Halo · Two',
        'Halo · Three',
      ]);
      expect(
        ranked('halo', [a, b, c], fieldHits: {c.source}).first,
        'Halo · Three',
      );
    });

    test('the ways the words are a title and an artist', () {
      // "the" alone is no title and no artist.
      expect(titleArtistSplits('the hills weeknd'), [
        (title: 'the hills', artist: 'weeknd'),
        (title: 'weeknd', artist: 'the hills'),
      ]);
      expect(titleArtistSplits('halo beyonce'), [
        (title: 'halo', artist: 'beyonce'),
        (title: 'beyonce', artist: 'halo'),
      ]);
      expect(titleArtistSplits('ghost'), isEmpty);
      expect(titleArtistSplits('say "it" ain\'t so weezer').length, 4);
    });
  });

  group('versions', () {
    test('one row per song and artist, showing the original', () {
      final song = _group([_deluxe, _highlights, _madness]).single;
      expect(song.shown, _madness);
      expect(song.original, _madness);
      expect(song.found, hasLength(3));
      // The original first, the rest newest first.
      expect(song.versions, [_madness, _deluxe, _highlights]);
      expect(song.versions.map(song.badgeOf), [
        'Original',
        'Compilation',
        'Compilation',
      ]);
    });

    test('a studio album before anything earlier that is not one', () {
      final single = _hit(
        'The Hills',
        'The Hills',
        type: 'single',
        on: const Released(2015, 5, 27),
      );
      final live = _hit(
        'The Hills',
        'Live At SoFi Stadium',
        on: const Released(2014),
      );
      final expanded = _hit(
        'The Hills',
        'Beauty Behind the Madness (Deluxe Edition)',
        on: const Released(2015, 8, 27),
      );
      final song = _group([single, live, expanded, _madness]).single;
      expect(song.original, _madness);
      expect(
        {for (final v in song.versions) v.album: song.badgeOf(v)},
        {
          'Beauty Behind the Madness': 'Original',
          'Beauty Behind the Madness (Deluxe Edition)': 'Deluxe',
          'The Hills': 'Single',
          'Live At SoFi Stadium': 'Live',
        },
      );
    });

    test('then the earliest date, one without a date last', () {
      final undated = _hit('Halo', 'Unknown Year');
      final later = _hit('Halo', 'Second', on: const Released(2009));
      final first = _hit('Halo', 'First', on: const Released(2008, 11));
      final song = _group([undated, later, first]).single;
      expect(song.versions, [first, later, undated]);
      // Another plain album has no badge.
      expect(song.versions.map(song.badgeOf), ['Original', null, null]);
    });

    test('nothing is the original until every release is known and in', () {
      final hits = [_highlights, _madness, _deluxe];
      for (final song in [
        _group(hits, known: (m) => m != _deluxe).single,
        _group(hits, complete: false).single,
        _group(hits).single.unsettled,
      ]) {
        expect(song.settled, isFalse);
        expect(song.original, isNull);
        expect(song.versions, hits, reason: 'in the order found');
        expect(song.versions.map(song.badgeOf), everyElement(isNull));
      }
      expect(
        _group(hits, complete: false).single.shown,
        _highlights,
        reason: 'the release found first',
      );
    });

    test('a picked release stays the one shown', () {
      final hits = [_highlights, _madness, _deluxe];
      final song = _group(hits, held: _deluxe.source).single;
      expect(song.shown, _deluxe);
      expect(song.original, _madness);
    });

    test('a remaster and guests are the same song; a remix, a live take and '
        'another artist are not', () {
      final songs = _group([
        _hit('Dreams', 'Rumours', artist: 'Fleetwood Mac'),
        _hit(
          'Dreams (2004 Remaster)',
          'Rumours (Remaster)',
          artist: 'Fleetwood Mac',
        ),
        _hit('Dreams - Remastered', 'Hits', artist: 'Fleetwood Mac'),
        _hit(
          'Dreams (feat. A Friend)',
          'Duets',
          artist: 'Fleetwood Mac feat. A Friend',
        ),
        _hit('Dreams (Live; 2004 Remaster)', 'Live', artist: 'Fleetwood Mac'),
        _hit('Dreams (Remix)', 'Remixes', artist: 'Fleetwood Mac'),
        _hit('Dreams', 'Dreams', artist: 'The Cranberries'),
      ]);
      expect(songs.map((s) => s.found.length), [4, 1, 1, 1]);
      expect(songs.first.title, 'Dreams');
    });

    test('a release listed twice counts once', () {
      final again = _hit(
        'The Hills',
        'The Highlights',
        on: const Released(2021, 2, 5),
        albumId: 'x:album:other-market',
      );
      final song = _group([_highlights, again, _madness]).single;
      expect(song.found, [_highlights, _madness]);
      expect(song.hits, hasLength(3));
    });

    test('the kind of a release is told by its record and its name', () {
      ReleaseKind kind(String album, [String? type = 'album']) =>
          releaseKindOf(album, type);
      expect(kind('Live Through This'), ReleaseKind.album);
      expect(kind('Long Live'), ReleaseKind.album);
      expect(kind('MTV Unplugged in New York'), ReleaseKind.live);
      expect(kind('Folklore: Live'), ReleaseKind.live);
      expect(kind('Alive (Live in Paris)'), ReleaseKind.live);
      expect(kind('Greatest Hits'), ReleaseKind.compilation);
      expect(kind('Now 60', 'compile'), ReleaseKind.compilation);
      expect(kind('Rumours (35th Anniversary)'), ReleaseKind.deluxe);
      expect(kind('Popestar', 'ep'), ReleaseKind.single);
      expect(kind('Hills', null), ReleaseKind.album);
      expect(
        releaseKindOf('Rumours', 'album', song: 'Dreams (Live)'),
        ReleaseKind.live,
      );
    });
  });

  test("an artist's songs: albums oldest first, singles and EPs, then "
      'compilations and live', () {
    final songs = songsBySection(
      _group([
        _hit('On Tour', 'Live in Paris', on: const Released(2001)),
        _hit('Loose', 'Loose', type: 'single', on: const Released(2003)),
        _hit('New', 'Later Album', on: const Released(2020)),
        _hit('Old', 'First Album', on: const Released(2010)),
        // Also on an album, so it is listed there.
        _hit('Old', 'Old', type: 'single', on: const Released(2009)),
      ]),
    );
    expect(songs.map((s) => (s.section.label, s.title)), [
      ('Albums', 'Old'),
      ('Albums', 'New'),
      ('Singles and EPs', 'Loose'),
      ('Compilations and Live', 'On Tour'),
    ]);
  });

  test('the filter finds every word in the title, in any order, accents and '
      'apostrophes aside', () {
    bool holds(String title, String words) =>
        songTitleHolds(_group([_hit(title, 'A')]).single, words);
    expect(holds('The Hills', 'hill'), isTrue);
    expect(holds('The Hills (Remix)', 'remix hills'), isTrue);
    expect(holds('The Hills', 'hillz'), isFalse);
    expect(holds("Can't Feel My Face", 'cant feel'), isTrue);
    expect(holds('Skeletá', 'SKELETA'), isTrue);
    expect(holds('Anything', '  '), isTrue);
  });
}
