import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/lookup/public_rating.dart';
import 'package:library_app/data/lookup/public_rating_service.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/storage/json_file.dart';
import 'package:library_app/dev/fake_lookup.dart';

const _tmdb = PublicRating(score: 7.04, scale: 10, source: 'TMDB');

Entry _entry({
  String id = 'movies/the-mummy-1999',
  MediaType type = MediaType.movies,
  String title = 'The Mummy',
  String? source = 'tmdb:movie:564',
  EntryKind? kind,
}) => Entry(
  id: id,
  type: type,
  title: title,
  released: const Released(1999),
  status: EntryStatus.done,
  added: DateTime(2026, 1, 1),
  source: source,
  kind: kind,
);

LookupMatch _hit(String title, int? year, String source) => LookupMatch(
  type: MediaType.movies,
  title: title,
  source: source,
  released: year == null ? null : Released(year),
);

/// A lookup that fails while [failing], and counts what it was asked.
class _Flaky extends FakeLookupSource {
  bool failing = true;
  int asked = 0;

  @override
  Future<PublicRating?> publicRating(RatingAsk ask) async {
    asked++;
    if (failing) throw const LookupException(LookupFailure.offline);
    return _tmdb;
  }
}

void main() {
  var now = DateTime(2026, 12, 19, 12);
  setUp(() {
    now = DateTime(2026, 12, 19, 12);
    seasonClock = () => now;
  });
  tearDown(() => seasonClock = DateTime.now);

  group('labels', () {
    test('out of 10 and of 5 with one decimal, out of 100 whole', () {
      expect(_tmdb.scoreLabel, '7.0');
      expect(_tmdb.scaleLabel, '/ 10');
      const igdb = PublicRating(score: 88.6, scale: 100, source: 'IGDB');
      expect('${igdb.scoreLabel} ${igdb.scaleLabel}', '89 / 100');
      const apple = PublicRating(score: 4.3, scale: 5, source: 'Apple Books');
      expect('${apple.scoreLabel} ${apple.scaleLabel}', '4.3 / 5');
      // Halves round up, as on the desktop.
      const half = PublicRating(score: 8.35, scale: 10, source: 'TMDB');
      expect(half.scoreLabel, '8.4');
    });

    test('the tooltip is the source, with what the number means for Steam', () {
      expect(_tmdb.sourceLabel, 'TMDB');
      const steam = PublicRating(
        score: 92,
        scale: 100,
        source: 'Steam',
        detail: '92% positive',
      );
      expect(steam.sourceLabel, 'Steam, 92% positive');
      expect(PublicRating.fromJson(steam.toJson()), steam);
    });
  });

  group('clearMatch', () {
    final hits = [
      _hit('The Mummy', 1999, 'a'),
      _hit('The Mummy', 2017, 'b'),
      _hit('The Mummy Returns', 2001, 'c'),
    ];

    test('the one of that title from that year, or within one of it', () {
      expect(clearMatch(hits, 'The Mummy', year: 1999)?.source, 'a');
      expect(clearMatch(hits, 'The Mummy', year: 2016)?.source, 'b');
      expect(clearMatch(hits, 'The Mummy', year: 1980), isNull);
    });

    test('two of the title from one year are not clear', () {
      final twins = [_hit('Crash', 2004, 'a'), _hit('Crash', 2004, 'b')];
      expect(clearMatch(twins, 'Crash', year: 2004), isNull);
    });
  });

  test('a search is trusted only with a year, or a book\'s author', () {
    RatingAsk ask(MediaType type, {int? year, String? creator}) => (
      type: type,
      kind: null,
      source: null,
      tmdb: null,
      title: 'Alien',
      year: year,
      creator: creator,
    );
    expect(ratingAskIsClear(ask(MediaType.movies, year: 1979)), isTrue);
    expect(
      ratingAskIsClear(ask(MediaType.movies, creator: 'Ridley Scott')),
      isFalse,
    );
    expect(
      ratingAskIsClear(ask(MediaType.books, creator: 'A. Writer')),
      isTrue,
    );
    expect(ratingAskIsClear(ask(MediaType.books, creator: '')), isFalse);
  });

  group('service', () {
    late FakeLookupSource fake;
    late MemoryPublicRatingStore store;
    PublicRatingService service() =>
        PublicRatingService(lookups: LookupService([fake]), store: store);
    int asks() => fake.calls.where((c) => c.startsWith('rating:')).length;

    setUp(() {
      fake = FakeLookupSource(ratingsBySource: {'tmdb:movie:564': _tmdb});
      store = MemoryPublicRatingStore();
    });

    test('asks once, then serves the kept rating for a week', () async {
      expect(await service().load(_entry()).toList(), [_tmdb]);
      now = now.add(const Duration(days: 6));
      expect(await service().load(_entry()).toList(), [_tmdb]);
      expect(asks(), 1);
      now = now.add(const Duration(days: 2));
      expect(await service().load(_entry()).toList(), [_tmdb, _tmdb]);
      expect(asks(), 2);
    });

    test('no rating anywhere is kept for a week too', () async {
      fake = FakeLookupSource(ratingsBySource: {'tmdb:movie:564': null});
      expect(await service().load(_entry()).toList(), [null]);
      now = now.add(const Duration(days: 6));
      expect(await service().load(_entry()).toList(), [null]);
      expect(asks(), 1);
      now = now.add(const Duration(days: 1));
      await service().load(_entry()).toList();
      expect(asks(), 2);
    });

    test('the answer belongs to the lookup ids: a rename keeps it, another '
        'TMDB show asks again', () async {
      await service().load(_entry()).toList();
      await service().load(_entry(title: 'The Mummy (1999)')).toList();
      expect(asks(), 1);
      final anime = Entry(
        id: 'anime/frieren',
        type: MediaType.anime,
        title: 'Frieren',
        status: EntryStatus.want,
        added: DateTime(2026, 1, 1),
        source: 'anilist:154587',
        tmdb: 'tmdb:tv:209867',
      );
      expect(PublicRatingService.keyOf(anime), 'anilist:154587 tmdb:tv:209867');
      await service().load(anime).toList();
      await service().load(anime.copyWith(tmdb: 'tmdb:tv:1')).toList();
      expect(asks(), 3);
    });

    test('without a lookup id it belongs to title, year and creator', () async {
      final loose = _entry(source: null);
      expect(PublicRatingService.keyOf(loose), 'The Mummy|1999|');
      await service().load(loose).toList();
      await service().load(loose).toList();
      expect(asks(), 1);
      await service().load(_entry(source: null, title: 'Mummy')).toList();
      await service().load(loose.copyWith(creator: 'Stephen Sommers')).toList();
      expect(asks(), 3);
    });

    test(
      'another lookup id asks again and never shows the old score',
      () async {
        await service().load(_entry()).toList();
        final other = _entry(source: 'tmdb:movie:282035');
        expect(await service().load(other).toList(), [
          fakePublicRating(MediaType.movies),
        ]);
        expect(asks(), 2);
      },
    );

    test('a failure keeps the kept rating, records nothing, and the entry is '
        'left alone until the app restarts', () async {
      await service().load(_entry()).toList();
      now = now.add(const Duration(days: 8));
      final flaky = _Flaky();
      final session = PublicRatingService(
        lookups: LookupService([flaky]),
        store: store,
      );
      expect(await session.load(_entry()).toList(), [_tmdb]);
      expect(
        (await store.read(_entry().id))!.fetched,
        DateTime(2026, 12, 19, 12),
      );
      // The source answers again, but this session does not ask.
      flaky.failing = false;
      expect(await session.load(_entry()).toList(), [_tmdb]);
      expect(flaky.asked, 1);
      // Matched again, it is another ask.
      await session.load(_entry(source: 'tmdb:movie:1')).toList();
      expect(flaky.asked, 2);
      // After a restart it is asked again.
      final restarted = PublicRatingService(
        lookups: LookupService([flaky]),
        store: store,
      );
      await restarted.load(_entry()).toList();
      expect(flaky.asked, 3);
      // With nothing kept there is nothing to show.
      flaky.failing = true;
      final fresh = PublicRatingService(
        lookups: LookupService([flaky]),
        store: MemoryPublicRatingStore(),
      );
      expect(await fresh.load(_entry()).toList(), [null]);
    });

    test('music is never asked', () async {
      final album = _entry(
        id: 'music/dirt',
        type: MediaType.music,
        title: 'Dirt',
        source: 'deezer:album:1',
        kind: EntryKind.album,
      );
      expect(await service().load(album).toList(), [null]);
      expect(asks(), 0);
    });

    test('prune drops the ratings of entries that are gone', () async {
      await service().load(_entry()).toList();
      // A title Discover found has no entry: kept until it is due again.
      await service().prune([_entry(id: 'movies/other')]);
      expect(await store.read(_entry().id), isNotNull);
      final asked = seasonClock();
      seasonClock = () => asked.add(const Duration(days: 8));
      await service().prune([_entry(id: 'movies/other')]);
      expect(await store.read(_entry().id), isNull);
    });

    test('a title Discover found is kept under its lookup id', () async {
      final ask = ratingAskOf(_entry());
      expect((await service().loadAsk(ask.source!, ask).toList()).last, _tmdb);
      expect((await store.read(ask.source!))?.asked, ask.source);
      await service().loadAsk(ask.source!, ask).toList();
      expect(asks(), 1);
    });
  });

  test('the file store keeps ratings and misses across instances', () async {
    final dir = await Directory.systemTemp.createTemp('ratings');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/public_ratings.json');
    final at = DateTime.utc(2026, 12, 19, 12);
    final first = FilePublicRatingStore(JsonFile(file));
    await first.write('a', (asked: 'k', fetched: at, rating: _tmdb));
    await first.write('b', (asked: 'k2', fetched: at, rating: null));
    final second = FilePublicRatingStore(JsonFile(file));
    expect(await second.read('a'), (asked: 'k', fetched: at, rating: _tmdb));
    expect(await second.read('b'), (asked: 'k2', fetched: at, rating: null));
    await second.prune({'b'});
    expect(await FilePublicRatingStore(JsonFile(file)).read('a'), isNull);
  });
}
