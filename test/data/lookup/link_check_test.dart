import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/link_check.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/lookup/music_lookup.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/link_snapshot.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/dev/demo_links.dart';
import 'package:library_app/dev/fake_lookup.dart';

const _gone = LookupException(LookupFailure.other, status: 404);
const _noData = {
  'error': {'type': 'DataException', 'message': 'no data', 'code': 800},
};

void main() {
  final today = DateTime(2026, 12, 22);
  DateTime ago(int days) => DateTime(2026, 12, 22 - days);

  Entry entry(MediaType type, String source, {EntryKind? kind}) => Entry(
    id: '${type.name}/x',
    type: type,
    kind: kind,
    title: 'X',
    status: EntryStatus.done,
    added: DateTime(2026),
    source: source,
  );

  Future<LinkOutcome> look(
    FakeLookupSource fake,
    Entry entry, {
    LinkSnapshot? last,
    List<DateTime>? misses,
    LinkStanding standing = LinkStanding.confirmed,
  }) => lookAtLink(
    LookupService([fake]),
    LinkAsk(
      entry: entry,
      today: today,
      last: last,
      // Two clear answers before today's, far enough apart.
      misses: misses ?? [ago(8), ago(4)],
      standing: standing,
    ),
  );

  group('dead or down', () {
    test('three clear answers, days apart, and no fewer', () {
      expect(countMiss([], today), [today]);
      expect(countMiss([today], today), [today]);
      expect(countMiss([ago(1)], today), [ago(1)]);
      expect(countMiss([ago(2)], today), [ago(2), today]);
      expect(countMiss([ago(9), ago(6), ago(3)], today), [
        ago(9),
        ago(3),
        today,
      ]);
      expect(isDead([ago(8), today]), isFalse);
      expect(isDead([ago(4), ago(2), today]), isTrue);
      expect(isDead([ago(2), ago(1), today]), isFalse);
    });

    test('no source\'s trouble counts against a link', () async {
      final album = entry(
        MediaType.music,
        'deezer:album:1',
        kind: EntryKind.album,
      );
      for (final failure in const [
        LookupException(LookupFailure.offline),
        LookupException(LookupFailure.rateLimited, status: 429),
        LookupException(LookupFailure.notConfigured),
        LookupException(LookupFailure.other, status: 503),
        LookupException(LookupFailure.other, status: 403),
        // Deezer says it with an answer, not with the status.
        LookupException(LookupFailure.other, status: 404),
      ]) {
        final fake = FakeLookupSource(records: {'deezer:album:1': failure});
        await expectLater(
          look(fake, album),
          throwsA(isA<LookupException>()),
          reason: '$failure',
        );
      }
      // An answer that says something else is no verdict either.
      final fake = FakeLookupSource(
        records: const {
          'deezer:album:1': {
            'error': {'code': 4},
          },
        },
      );
      await expectLater(look(fake, album), throwsA(isA<LookupException>()));
    });

    test('each source\'s own "not found" is one', () async {
      for (final (type, source, answer) in <(MediaType, String, Object?)>[
        (MediaType.movies, 'tmdb:movie:1', _gone),
        (MediaType.anime, 'anilist:1', const {'Media': null}),
        (MediaType.games, 'igdb:1', const <Object?>[]),
        (MediaType.music, 'deezer:album:1', _noData),
        (MediaType.music, 'itunes:album:1', const {'resultCount': 0}),
        (MediaType.books, 'openlibrary:OL1W', _gone),
        (
          MediaType.books,
          'openlibrary:OL1W',
          const {
            'type': {'key': '/type/delete'},
          },
        ),
        (MediaType.books, 'googlebooks:a', _gone),
      ]) {
        final outcome = await look(
          FakeLookupSource(records: {source: answer}),
          entry(type, source),
          misses: const [],
        );
        expect(
          outcome,
          isA<LinkMissing>().having((o) => o.misses, 'misses', [today]),
          reason: source,
        );
      }
    });

    test('a link that works again has no misses', () async {
      final fake = FakeLookupSource(
        records: {
          'deezer:album:1': deezerAlbum(
            'deezer:album:1',
            'X',
            'Y',
            '2008',
            const [('A', 100)],
          ),
        },
      );
      final outcome = await look(
        fake,
        entry(MediaType.music, 'deezer:album:1', kind: EntryKind.album),
      );
      final seen = (outcome as LinkWorks).snapshot;
      expect((seen.title, seen.seenOn), ('X', today));
    });
  });

  group('an album', () {
    final album = entry(
      MediaType.music,
      'deezer:album:1',
      kind: EntryKind.album,
    ).copyWith(title: 'Evil Urges', creator: 'My Morning Jacket');
    final last = demoAlbum(12, 'deezer:album:1', 'Evil Urges');

    LookupMatch hit(int id, {String title = 'Evil Urges'}) => LookupMatch(
      type: MediaType.music,
      title: title,
      source: 'deezer:album:$id',
      creator: 'My Morning Jacket',
    );
    Map<String, Object?> record(int id, List<(String, int)> tracks) =>
        deezerAlbum(
          'deezer:album:$id',
          'Evil Urges',
          'My Morning Jacket',
          '2021-01-01',
          tracks,
        );
    final same = demoTracks.take(12).toList();

    FakeLookupSource fake(Map<int, List<(String, int)>> albums) =>
        FakeLookupSource(
          titled: [
            for (final MapEntry(key: id, value: tracks) in albums.entries)
              (album: hit(id), tracks: tracks.length),
          ],
          records: {
            'deezer:album:1': _noData,
            for (final MapEntry(key: id, value: tracks) in albums.entries)
              'deezer:album:$id': record(id, tracks),
          },
        );

    test('the one near-identical album takes the link over', () async {
      final outcome = await look(fake({2: same}), album, last: last);
      expect(
        outcome,
        isA<LinkReplaced>()
            .having((o) => o.to.source, 'to', 'deezer:album:2')
            .having((o) => o.reason, 'reason', RelinkReason.reissued)
            .having((o) => o.split, 'split', isFalse),
      );
    });

    test('two of them, or another length, are for the owner', () async {
      final two = await look(fake({2: same, 3: same}), album, last: last);
      expect(
        two,
        isA<LinkBroken>()
            .having((o) => o.replacement!.source, 'found', 'deezer:album:2')
            .having((o) => o.notFound, 'days', [ago(8), ago(4), today]),
      );
      final longer = await look(fake({2: demoTracks}), album, last: last);
      expect((longer as LinkBroken).replacement!.tracks, hasLength(15));
      final other = await look(
        fake({
          2: [for (var i = 0; i < 12; i++) ('Else $i', 100)],
        }),
        album,
        last: last,
      );
      expect((other as LinkBroken).replacement, isNull);
    });

    test('one track may differ, and a few seconds', () {
      final off = [for (final (title, seconds) in same) (title, seconds + 3)];
      LinkSnapshot of(List<(String, int)> tracks) => LinkSnapshot(
        source: 'deezer:album:2',
        title: 'Evil Urges',
        creator: 'My Morning Jacket',
        released: const Released(2021),
        tracks: [
          for (final (title, seconds) in tracks)
            SeenTrack(title: title, length: minutesText(seconds)),
        ],
      );
      expect(nearIdentical(last, of(off)), isTrue);
      expect(
        nearIdentical(last, of([...same.take(11), ('Another', 20)])),
        isTrue,
      );
      expect(
        nearIdentical(
          last,
          of([...same.take(10), ('Another', 20), ('One more', 20)]),
        ),
        isFalse,
      );
      expect(
        nearIdentical(last, of([for (final (t, s) in same) (t, s + 10)])),
        isFalse,
      );
      expect(nearIdentical(last, of(demoTracks)), isFalse);
    });

    test('flagged, put there by Libri or kept: never without asking', () async {
      for (final (standing, matcher) in [
        (LinkStanding.unseen, isA<LinkBroken>()),
        (LinkStanding.broken, isA<LinkBroken>()),
        (LinkStanding.brokenWithReplacement, isA<LinkMissing>()),
        (LinkStanding.kept, isA<LinkMissing>()),
      ]) {
        final outcome = await look(
          fake({2: same}),
          album,
          last: last,
          standing: standing,
        );
        expect(outcome, matcher, reason: '$standing');
      }
    });
  });

  group('a movie or a show', () {
    final movie = entry(MediaType.movies, 'tmdb:movie:1');
    Map<String, Object?> record(int id, String imdb) => {
      'id': id,
      'title': 'X',
      'release_date': '2024-08-16',
      'imdb_id': imdb,
    };
    const last = LinkSnapshot(source: 'tmdb:movie:1', title: 'X', imdb: 'tt1');

    test('the record with the same IMDb ID takes over', () async {
      final fake = FakeLookupSource(
        records: {'tmdb:movie:1': _gone, 'tmdb:movie:2': record(2, 'tt1')},
        recordsByExternal: const {
          'imdb:tt1': {
            'movie_results': [
              {'id': 2},
            ],
          },
        },
      );
      final outcome = await look(fake, movie, last: last);
      expect(
        outcome,
        isA<LinkReplaced>()
            .having((o) => o.to.source, 'to', 'tmdb:movie:2')
            .having((o) => o.reason, 'reason', RelinkReason.merged),
      );
    });

    test('a title match alone is only a possible replacement', () async {
      final fake = FakeLookupSource(
        records: {'tmdb:movie:1': _gone, 'tmdb:movie:2': record(2, 'tt2')},
        matchesByTitle: const {
          'X': LookupMatch(
            type: MediaType.movies,
            title: 'X',
            source: 'tmdb:movie:2',
          ),
        },
      );
      for (final known in [last, null]) {
        final outcome = await look(fake, movie, last: known);
        expect(
          (outcome as LinkBroken).replacement!.source,
          'tmdb:movie:2',
          reason: '${known?.source}',
        );
      }
    });

    test('no answer about a replacement still counts the day', () async {
      final fake = FakeLookupSource(
        records: {'tmdb:movie:1': _gone},
        matchesByTitle: const {
          'X': LookupMatch(
            type: MediaType.movies,
            title: 'X',
            source: 'tmdb:movie:2',
          ),
        },
      );
      final outcome = await look(fake, movie, last: last);
      expect((outcome as LinkMissing).misses, [ago(8), ago(4), today]);
    });
  });

  test('a game and a book are never replaced without asking', () async {
    for (final (type, dead, gone, found, record)
        in <(MediaType, String, Object?, String, Object?)>[
          (
            MediaType.games,
            'igdb:1',
            const <Object?>[],
            'igdb:2',
            const [
              {'id': 2, 'name': 'X'},
            ],
          ),
          (
            MediaType.books,
            'openlibrary:OL1W',
            _gone,
            'openlibrary:OL2W',
            const {'key': '/works/OL2W', 'title': 'X'},
          ),
        ]) {
      final fake = FakeLookupSource(
        records: {dead: gone, found: record},
        matchesByTitle: {
          'X': LookupMatch(type: type, title: 'X', source: found),
        },
      );
      final outcome = await look(
        fake,
        entry(type, dead),
        last: LinkSnapshot(source: dead, title: 'X'),
      );
      expect((outcome as LinkBroken).replacement!.source, found);
    }
  });

  group('a merged record', () {
    const moved = {
      'type': {'key': '/type/redirect'},
      'location': '/works/OL2W',
    };
    final book = entry(MediaType.books, 'openlibrary:OL1W');

    test('is followed on the first answer', () async {
      final fake = FakeLookupSource(
        records: const {
          'openlibrary:OL1W': moved,
          'openlibrary:OL2W': {'key': '/works/OL2W', 'title': 'X'},
        },
      );
      final outcome = await look(fake, book, misses: const []);
      expect(
        outcome,
        isA<LinkReplaced>()
            .having((o) => o.to.source, 'to', 'openlibrary:OL2W')
            .having((o) => o.reason, 'reason', RelinkReason.merged),
      );
    });

    test('is left alone while the owner keeps the link', () async {
      final fake = FakeLookupSource(records: const {'openlibrary:OL1W': moved});
      final outcome = await look(fake, book, standing: LinkStanding.kept);
      expect((outcome as LinkMissing).misses, [ago(8), ago(4)]);
    });

    test('of a show asks for a look at the split when that is another', () {
      const own = [
        Season(season: 1, released: Released(2016, 7, 15)),
        Season(season: 2, released: Released(2017, 10, 27)),
      ];
      expect(splitDiffers(own, own), isFalse);
      // A month's difference is a premiere abroad.
      expect(
        splitDiffers(own, const [
          Season(season: 1, released: Released(2016, 8)),
          Season(season: 2, released: Released(2017, 10)),
          Season(season: 3, released: Released(2019, 7)),
        ]),
        isFalse,
      );
      expect(splitDiffers(own, own.sublist(0, 1)), isTrue);
      expect(
        splitDiffers(own, const [
          Season(season: 1, released: Released(2016, 7)),
          Season(season: 2, released: Released(2019, 7)),
        ]),
        isTrue,
      );
    });
  });

  test('the home mentions ten rows, or one of two months, once a month', () {
    List<(String, DateTime)> rows(int count, int days) => [
      for (var i = 0; i < count; i++) ('$i', ago(days)),
    ];
    expect(mentionsLinks(rows(9, 1), null, today), isFalse);
    expect(mentionsLinks(rows(10, 1), null, today), isTrue);
    expect(mentionsLinks(rows(1, 60), null, today), isFalse);
    expect(mentionsLinks(rows(1, 61), null, today), isTrue);
    expect(mentionsLinks(rows(10, 1), ago(29), today), isFalse);
    expect(mentionsLinks(rows(10, 1), ago(30), today), isTrue);
    expect(mentionsLinks(const [], null, today), isFalse);
  });

  test('a song is looked up by its title and artist', () async {
    // The request goes through the music lookup's songs.
    final fake = FakeLookupSource(records: const {'deezer:track:1': _noData});
    final outcome = await look(
      fake,
      entry(MediaType.music, 'deezer:track:1', kind: EntryKind.song),
      last: const LinkSnapshot(
        source: 'deezer:track:1',
        title: 'Rooster',
        creator: 'Alice in Chains',
      ),
    );
    expect(outcome, isA<LinkBroken>());
    expect(
      fake.calls,
      contains('music:${MusicScope.songs.name}:alice in chains rooster:0'),
    );
  });
}
