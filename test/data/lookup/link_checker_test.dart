import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/lookup/album_match_service.dart';
import 'package:library_app/data/lookup/link_check_store.dart';
import 'package:library_app/data/lookup/link_checker.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/data/models/track.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/dev/demo_links.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_music.dart';

const _gone = LookupException(LookupFailure.other, status: 404);
const _evilUrges = 'music/evil-urges-my-morning-jacket';
const _strangerThings = 'shows/stranger-things-2016';

void main() {
  var now = DateTime(2026, 12, 22, 12);
  setUp(() => now = DateTime(2026, 12, 22, 12));

  late FixtureLibraryRepository repository;
  late LinkCheckStore store;

  LinkChecker checker(
    Library library, {
    OnlineMatches matches = OnlineMatches.none,
    FakeLookupSource? fake,
    LinkCheckStore? kept,
  }) {
    repository = FixtureLibraryRepository(
      loadJson: () async => encodeLibrary(library),
      matches: matches,
    );
    store = kept ?? LinkCheckStore();
    final lookups = LookupService([fake ?? FakeLookupSource()]);
    return LinkChecker(
      repository: repository,
      lookups: lookups,
      albums: AlbumMatchService(lookups: lookups, now: () => now),
      store: store,
      now: () => now,
    );
  }

  final demo = DemoLinks.of(const Library(), today: DateTime(2026, 12, 22));
  Entry demoEntry(String id) => demo.library.entryById(id)!;
  Library only(String id) => Library(entries: [demoEntry(id)]);

  void days(int count) => now = now.add(Duration(days: count));

  test(
    'three days of "not found" make one broken link, and no write before',
    () async {
      final movie = demoEntry('movies/alien-romulus-2024');
      final c = checker(
        Library(entries: [movie]),
        fake: FakeLookupSource(
          records: {movie.source!: _gone},
          noMatches: const {'alien: romulus'},
        ),
      );
      expect(await c.checkNext(), isTrue);
      // Checked today: nothing is due.
      expect(await c.checkNext(), isFalse);
      days(2);
      await c.checkNext();
      expect(repository.currentMatches, OnlineMatches.none);
      days(2);
      await c.checkNext();
      final row = repository.currentMatches.broken[movie.id]!;
      expect(row.notFound, [
        DateTime(2026, 12, 22),
        DateTime(2026, 12, 24),
        DateTime(2026, 12, 26),
      ]);
      expect(row.lastSeen.title, 'Alien: Romulus');
      expect(row.replacement, isNull);
      // The entry is as it was.
      expect(repository.current!.entries.single, movie);
    },
  );

  test('a failure leaves the title due, after a pause', () async {
    final movie = demoEntry('movies/alien-romulus-2024');
    final c = checker(
      Library(entries: [movie]),
      fake: FakeLookupSource(failure: LookupFailure.offline),
    );
    await c.checkNext();
    expect(await c.checkNext(), isFalse);
    now = now.add(const Duration(minutes: 16));
    expect(await c.checkNext(), isTrue);
    expect(store.misses(movie.id, movie.source!), isEmpty);
    expect(repository.currentMatches, OnlineMatches.none);
  });

  test('an album without a link gets its likely match suggested; a quiet '
      'one is left alone', () async {
    final album = irishPubSongs();
    var c = checker(Library(entries: [album]));
    await c.checkNext();
    expect(
      repository.currentMatches.suggestions[album.id]!.source,
      'fake:album:irish-pub-songs',
    );
    expect(repository.current!.entries.single, album);
    for (final quiet in [
      OnlineMatches.none.stop(album.id),
      OnlineMatches.none.decline(album.id, 'deezer:album:9'),
    ]) {
      c = checker(Library(entries: [album]), matches: quiet);
      expect(await c.checkNext(), isFalse);
      expect(repository.currentMatches, quiet);
    }
  });

  test(
    'a pass ends with its counts, and the next begins after two weeks',
    () async {
      final library = Library(
        entries: [irishPubSongs(), demoEntry('movies/alien-romulus-2024')],
      );
      final c = checker(
        library,
        fake: FakeLookupSource(
          records: const {
            'tmdb:movie:4': {'id': 4, 'title': 'Alien: Romulus'},
          },
        ),
      );
      expect(await c.checkNext(), isTrue);
      expect(store.full, isNull);
      expect(await c.checkNext(), isTrue);
      expect(await c.checkNext(), isFalse);
      expect(store.full!.counts, {MediaType.music: 1, MediaType.movies: 1});
      days(13);
      expect(await c.checkNext(), isFalse);
      days(1);
      expect(await c.checkNext(), isTrue);
    },
  );

  test('two hundred titles a day', () async {
    final album = irishPubSongs();
    final c = checker(
      Library(
        entries: [
          for (var i = 0; i < 205; i++)
            album.copyWith(id: 'music/$i', title: '$i'),
        ],
      ),
    );
    var checked = 0;
    while (await c.checkNext()) {
      checked++;
    }
    expect(checked, linkChecksADay);
    days(1);
    expect(await c.checkNext(), isTrue);
  });

  test('a merged show keeps its seasons, and the split is flagged', () async {
    final show = demoEntry(_strangerThings).copyWith(source: 'tmdb:tv:3');
    final c = checker(
      Library(entries: [show]),
      fake: FakeLookupSource(
        records: const {
          // The old id answers with the record it is part of now.
          'tmdb:tv:3': {'id': 4, 'name': 'Stranger Things'},
          'tmdb:tv:4': {'id': 4, 'name': 'Stranger Things'},
        },
        seasonsBySource: {
          'tmdb:tv:4': [show.seasons!.first],
        },
      ),
    );
    await c.checkNext();
    final now = repository.current!.entries.single;
    expect(now.source, 'tmdb:tv:4');
    expect(now.seasons, show.seasons);
    final row = repository.currentMatches.relinked[show.id]!;
    expect(
      (row.from, row.to, row.split, row.seen),
      ('tmdb:tv:3', 'tmdb:tv:4', true, false),
    );
    expect(repository.currentMatches.awaitsSplit(now), isTrue);
  });

  group('the answers', () {
    test('Use replacement keeps what is the owner\'s', () async {
      final rated = demoEntry(_evilUrges).copyWith(
        rating: 9,
        coverFrom: 'repo:music/evil-urges.jpg',
        tracks: const [Track(n: 1, title: 'Evil Urges', rating: 8)],
      );
      final c = checker(Library(entries: [rated]), matches: demo.matches);
      await c.useReplacement(_evilUrges);
      final now = repository.current!.entries.single;
      expect(now.source, 'deezer:album:2');
      expect((now.rating, now.coverFrom), (9, 'repo:music/evil-urges.jpg'));
      expect(now.tracks!.single.rating, 8);
      expect(repository.currentMatches.broken, isNot(contains(_evilUrges)));
    });

    test('Keep anyway keeps the link and the peace', () async {
      final c = checker(only(_evilUrges), matches: demo.matches);
      await c.keepAnyway(_evilUrges);
      expect(repository.current!.entries.single, demoEntry(_evilUrges));
      expect(repository.currentMatches.kept[_evilUrges], 'deezer:album:1');
      expect(repository.currentMatches.brokenIn(repository.current!), isEmpty);
    });

    test('Unlink clears the link and what came with it', () async {
      final album = demoEntry(_evilUrges)
          .copyWith(coverFrom: 'deezer:album:1', rating: 7);
      final c = checker(Library(entries: [album]), matches: demo.matches);
      await c.unlink(_evilUrges);
      expect(
        repository.current!.entries.single,
        album.copyWith(source: null, coverFrom: null),
      );
      expect(repository.currentMatches.broken, isNot(contains(_evilUrges)));
    });

    test('Undo brings the old link back, under Broken links', () async {
      final c = checker(only(_strangerThings), matches: demo.matches);
      await c.undoRelink(_strangerThings);
      final show = repository.current!.entries.single;
      expect(show.source, 'tmdb:tv:3');
      expect(show.seasons, demoEntry(_strangerThings).seasons);
      final matches = repository.currentMatches;
      expect(matches.relinked, isNot(contains(_strangerThings)));
      final row = matches.brokenOf(show)!;
      expect(row.replacement!.source, 'tmdb:tv:4');
      expect(row.seen, isTrue);
    });

    test('looking at them marks everything seen, once', () async {
      final c = checker(demo.library, matches: demo.matches);
      expect(demo.matches.unseenIn(demo.library), hasLength(8));
      await c.markSeen();
      final seen = repository.currentMatches;
      expect(seen.unseenIn(demo.library), isEmpty);
      await c.markSeen();
      expect(repository.currentMatches, same(seen));
    });
  });

  test('the record is kept on the phone', () async {
    final directory = Directory.systemTemp.createTempSync('libri-links');
    addTearDown(() => directory.deleteSync(recursive: true));
    final movie = demoEntry('movies/alien-romulus-2024');
    final records = {
      movie.source!: const {'id': 4, 'title': 'Alien: Romulus'},
    };
    final first = LinkCheckStore(directory: directory);
    await checker(
      Library(entries: [movie]),
      kept: first,
      fake: FakeLookupSource(records: records),
    ).checkNext();
    first.mentioned(now);
    await first.flush();
    final again = LinkCheckStore(directory: directory);
    await again.load();
    expect(again.nudged, DateTime(2026, 12, 22));
    expect(again.text, first.text);
    expect(
      (await again.snapshot(movie.id, movie.source!))!.title,
      'Alien: Romulus',
    );
    expect(await again.snapshot(movie.id, 'tmdb:movie:9'), isNull);
  });
}
