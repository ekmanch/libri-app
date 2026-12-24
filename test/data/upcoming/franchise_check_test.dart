import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/images/artwork_resolver.dart';
import 'package:library_app/data/lookup/check_day_store.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/lookup/series_service.dart';
import 'package:library_app/data/lookup/series_store.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/series.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/data/upcoming/creator_check.dart';
import 'package:library_app/data/upcoming/creator_lookup.dart';
import 'package:library_app/data/upcoming/creator_status.dart';
import 'package:library_app/data/upcoming/follows.dart';
import 'package:library_app/data/upcoming/franchise_check.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/features/library/upcoming.dart';
import 'package:library_app/features/settings/display_preferences.dart';

void main() {
  final now = DateTime(2026, 11, 20, 9, 30);
  final today = DateTime(2026, 11, 20);

  Entry movie(
    String id,
    String title, {
    required String series,
    int? number,
    EntryStatus status = EntryStatus.done,
    MediaType type = MediaType.movies,
    List<String> tags = const [],
  }) => Entry(
    id: id,
    type: type,
    title: title,
    status: status,
    tags: tags,
    source: 'fake:$id',
    series: Series(name: series, number: number),
    added: DateTime(2026, 1, 1),
  );

  // The owner's case: both Blade Runner movies Done, in the series "Blade
  // Runner", Ridley Scott a followed director.
  final library = Library(
    tags: const {
      TagCategory.directors: ['ridley-scott'],
    },
    entries: [
      movie(
        'movies/blade-runner',
        'Blade Runner',
        series: 'Blade Runner',
        number: 1,
        tags: const ['ridley-scott'],
      ),
      movie(
        'movies/blade-runner-2049',
        'Blade Runner 2049',
        series: 'Blade Runner',
        number: 2,
      ),
    ],
  );

  const show = LookupMatch(
    type: MediaType.shows,
    title: 'Blade Runner 2099',
    source: 'fake:tv:2099',
    released: Released(2026, 12, 4),
    description: 'Fifty years after the events of Blade Runner 2049.',
  );

  late MemoryFoundReleaseStore releases;
  late MemoryCheckDayStore days;

  setUp(() {
    releases = MemoryFoundReleaseStore();
    days = MemoryCheckDayStore();
  });

  FranchiseCheck check(FakeLookupSource fake) {
    final lookups = LookupService([fake]);
    return FranchiseCheck(
      series: SeriesService(
        lookups: lookups,
        resolver: ArtworkResolver(lookups: lookups),
        store: MemorySeriesStore(),
      ),
      releases: releases,
      store: days,
    );
  }

  Follows followsOf(Library library) =>
      deriveFollows(library, AppSettings.defaults);

  List<UpcomingItem> discover(
    Library library,
    List<FoundRelease> found, {
    DateTime? on,
  }) => upcomingItems(
    library.entries,
    parts: const [],
    releases: found,
    prefs: const DisplayPreferences(),
    today: on ?? today,
  ).where((item) => !item.wanted).toList();

  test('a show named after a followed series of movies comes up in Discover, '
      'the series as its detail', () async {
    final fake = FakeLookupSource(searchExtras: const [show]);
    final result = await check(fake)
        .run(library, followsOf(library), now, force: true);
    expect(result, (wrote: true, found: 1));
    // The other types were searched by the series' name, movies not.
    expect(fake.calls.where((c) => c.startsWith('search:')), [
      'search:blade runner:shows',
      'search:blade runner:games',
      'search:blade runner:books',
    ]);
    final found = await releases.read();
    expect(found.single.kind, FollowKind.series);
    expect(found.single.creatorId, 'movies/bladerunner');
    expect(found.single.match.source, 'fake:tv:2099');
    expect(await days.lastRun(), today);

    final row = discover(library, found).single;
    expect(row.title, 'Blade Runner 2099');
    expect(row.type, MediaType.shows);
    expect(row.detail, 'Blade Runner');
    expect(row.reason, 'In the Blade Runner series you follow.');
    expect(row.source, 'fake:tv:2099');
  });

  test('found by the franchise check and as Ridley Scott’s, an executive '
      'producer: one row with both reasons', () async {
    final fake = FakeLookupSource(
      searchExtras: const [show],
      releasesByCreator: {
        'fake:creator:ridley-scott': [
          show.copyWith(creditRole: 'Executive producer'),
        ],
      },
    );
    final follows = followsOf(library);
    await check(fake).run(library, follows, now, force: true);
    final creators = CreatorCheck(
      lookups: LookupService([fake]),
      statuses: MemoryCreatorStatusStore(),
      releases: releases,
      store: MemoryCheckDayStore(),
    );
    await creators.run(follows, now, force: true);

    // Both checks keep their own record of it, side by side.
    final found = await releases.read();
    expect(found.map((r) => r.kind), [FollowKind.series, FollowKind.directors]);
    expect(found.last.match.creditRole, 'Executive producer');

    final row = discover(library, found).single;
    expect(row.title, 'Blade Runner 2099');
    expect(row.detail, 'Blade Runner');
    expect(row.creator, 'Ridley Scott');
    expect(
      row.reason,
      'In the Blade Runner series you follow. '
      'A new show from a director you follow: '
      'Ridley Scott · Executive producer.',
    );
    // The same whichever was recorded first.
    expect(
      discover(library, found.reversed.toList()).single.reason,
      row.reason,
    );

    // A second run of either check leaves the other's record alone.
    await check(fake).run(library, follows, now, force: true);
    await creators.run(follows, now, force: true);
    expect(await releases.read(), found);
  });

  test(
    'a series named with a short or an everyday word is not searched',
    () async {
      final it = Library(
        entries: [
          movie('movies/it', 'It', series: 'It', number: 1),
          movie('movies/cars', 'Cars', series: 'Cars Collection', number: 1),
          movie('movies/up', 'Saw', series: 'Saw', number: 1),
        ],
      );
      final fake = FakeLookupSource(
        searchExtras: const [
          LookupMatch(
            type: MediaType.shows,
            title: 'It: Welcome to Derry',
            source: 'fake:tv:derry',
            released: Released(2026, 12, 1),
          ),
        ],
      );
      final result = await check(fake).run(it, followsOf(it), now, force: true);
      expect(fake.calls.where((c) => c.startsWith('search:')), isEmpty);
      expect(result, (wrote: false, found: 0));
      expect(await releases.read(), isEmpty);
      expect(await days.lastRun(), today);

      expect(FranchiseCheck.isSearched('It'), isFalse);
      expect(FranchiseCheck.isSearched('Saw'), isFalse);
      expect(FranchiseCheck.isSearched('Cars'), isFalse);
      expect(FranchiseCheck.isSearched('Home Collection'), isFalse);
      expect(FranchiseCheck.isSearched('Dune'), isTrue);
      expect(FranchiseCheck.isSearched('Blade Runner'), isTrue);
      expect(FranchiseCheck.isSearched('The Lord of the Rings'), isTrue);
      // Two everyday words are a name.
      expect(FranchiseCheck.isSearched('Star Wars'), isTrue);
    },
  );

  test('a title is of a series when it holds the name as whole words', () {
    bool named(String title, String name) =>
        FranchiseCheck.namesSeries(title, name);
    expect(named('Blade Runner 2099', 'Blade Runner'), isTrue);
    expect(named('Dune: Prophecy', 'Dune'), isTrue);
    expect(named('The Art of Blade Runner 2049', 'Blade Runner'), isTrue);
    expect(named('The Lord of the Rings: X', 'The Lord of the Rings'), isTrue);
    expect(named('Dune', 'Dune Collection'), isTrue);
    expect(named('Duneland', 'Dune'), isFalse);
    expect(named('Sand Dunes', 'Dune'), isFalse);
    expect(named('Runner Blade', 'Blade Runner'), isFalse);
    expect(named('Blade of the Runner', 'Blade Runner'), isFalse);
  });

  test('keeps only what is ahead or just out, not a part, not in the '
      'library and not hidden', () async {
    LookupMatch hit(String id, String title, Released released) => LookupMatch(
      type: MediaType.games,
      title: title,
      source: 'fake:$id',
      released: released,
      description: 'Based on the Blade Runner movies.',
    );
    final owned = Library(
      entries: [
        ...library.entries,
        Entry(
          id: 'games/owned',
          type: MediaType.games,
          title: 'Blade Runner: Owned',
          status: EntryStatus.want,
          source: 'fake:owned',
          added: DateTime(2026, 1, 1),
        ),
      ],
    );
    final fake = FakeLookupSource(
      searchExtras: [
        hit('old', 'Blade Runner (1997)', const Released(1997, 11, 14)),
        hit('recent', 'Blade Runner: Recent', const Released(2026, 11, 2)),
        // The word alone, and nothing that says it is of the series.
        const LookupMatch(
          type: MediaType.games,
          title: 'My Blade Runner Diary',
          source: 'fake:word',
          released: Released(2027, 1),
          creator: 'Someone Else',
          description: 'A game about sharpening skates.',
        ),
        hit('stale', 'Blade Runner: Stale', const Released(2026, 10, 1)),
        hit('ahead', 'Blade Runner 2033: Labyrinth', const Released(2027)),
        const LookupMatch(
          type: MediaType.games,
          title: 'Blade Runner: Undated',
          source: 'fake:undated',
        ),
        hit('owned', 'Blade Runner: Owned', const Released(2027, 2)),
        hit('hidden', 'Blade Runner: Hidden', const Released(2027, 3)),
        hit('other', 'Runner Runner', const Released(2027, 4)),
      ],
    );
    await check(fake).run(
      owned,
      followsOf(owned),
      now,
      force: true,
      notInterested: const {'fake:hidden'},
    );
    expect((await releases.read()).map((r) => r.key), [
      'fake:recent',
      'fake:ahead',
    ]);
  });

  test('offline, nothing more is asked, the record stays and no day is '
      'recorded', () async {
    final recorded = FoundRelease(
      kind: FollowKind.series,
      creatorId: 'movies/bladerunner',
      creatorName: 'Blade Runner',
      match: show,
      foundOn: now,
    );
    releases = MemoryFoundReleaseStore([recorded]);
    final fake = FakeLookupSource(failure: LookupFailure.offline);
    final result = await check(fake)
        .run(library, followsOf(library), now, force: true);
    expect(result, (wrote: false, found: 0));
    expect(fake.calls.where((c) => c.startsWith('search:')), hasLength(1));
    expect(await releases.read(), [recorded]);
    expect(await days.lastRun(), isNull);
  });

  test(
    'a series no longer followed loses its rows; a creator’s stay',
    () async {
      final theirs = FoundRelease(
        kind: FollowKind.directors,
        creatorId: 'ridley-scott',
        creatorName: 'Ridley Scott',
        match: show,
        foundOn: now,
      );
      final gone = FoundRelease(
        kind: FollowKind.series,
        creatorId: 'movies/alien',
        creatorName: 'Alien',
        match: show.copyWith(title: 'Alien: Earth'),
        foundOn: now,
      );
      releases = MemoryFoundReleaseStore([gone, theirs]);
      await check(FakeLookupSource(searchExtras: const []))
          .run(library, followsOf(library), now, force: true);
      expect(await releases.read(), [theirs]);
    },
  );

  test('a title is of the series by its franchise, by who made it, or not '
      'at all; the makers are asked once', () async {
    LookupMatch hit(String id, {String? by}) => LookupMatch(
      type: MediaType.games,
      title: 'Blade Runner: $id',
      source: 'fake:$id',
      released: const Released(2027, 2),
      creator: by,
    );
    final fake = FakeLookupSource(
      searchExtras: [
        hit('grouped'),
        hit('ridley', by: 'Ridley Scott'),
        hit('nobody', by: 'Donna Grant'),
        hit('neither', by: 'Someone Else'),
      ],
      groupsBySource: const {'fake:grouped': 'Blade Runner'},
    );
    await check(fake).run(library, followsOf(library), now, force: true);
    expect((await releases.read()).map((r) => r.key), [
      'fake:grouped',
      'fake:ridley',
    ]);
    expect(fake.calls.where((c) => c.startsWith('details:')), [
      'details:fake:movies/blade-runner',
    ]);
  });

  test('what came out within the last month is still listed, whatever its '
      'type', () async {
    FoundRelease found(LookupMatch match) => FoundRelease(
      kind: FollowKind.series,
      creatorId: 'movies/bladerunner',
      creatorName: 'Blade Runner',
      match: match,
      foundOn: now,
    );
    final premiered = found(
      show.copyWith(released: const Released(2026, 11, 16)),
    );
    final game = found(
      const LookupMatch(
        type: MediaType.games,
        title: 'Blade Runner: The Game',
        source: 'fake:game',
        released: Released(2026, 11, 16),
      ),
    );
    final rows = discover(library, [premiered, game]);
    expect(rows.map((i) => i.title), [
      'Blade Runner 2099',
      'Blade Runner: The Game',
    ]);
    expect(rows.every((i) => i.isOut(today)), isTrue);
    expect(rows.first.rightLabel(today), 'Out Nov 16');
    // A month to the day it is there, a day later gone.
    expect(
      discover(library, [premiered], on: DateTime(2026, 12, 16)),
      hasLength(1),
    );
    expect(discover(library, [premiered], on: DateTime(2026, 12, 17)), isEmpty);
  });
}
