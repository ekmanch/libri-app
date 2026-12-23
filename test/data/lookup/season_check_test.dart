import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/found_split.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/lookup/lookup_source.dart';
import 'package:library_app/data/lookup/season_check.dart';
import 'package:library_app/data/lookup/season_parts.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/models/season_span.dart';
import 'package:library_app/data/models/season_split.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/data/models/entry_kind.dart';

void main() {
  final now = DateTime(2026, 10, 18, 9, 30);
  final today = DateTime(2026, 10, 18);
  setUp(() => seasonClock = () => today);
  tearDown(() => seasonClock = DateTime.now);

  const fetched = [
    Season(season: 1, released: Released(2022, 11, 23)),
    Season(season: 2, released: Released(2025, 8, 6)),
    // Announced: added, shown "Coming 2027".
    Season(season: 3, released: Released(2027)),
    // Listed with no date yet: waits.
    Season(season: 4),
  ];

  Entry show(
    String slug,
    EntryStatus status, {
    List<Season>? seasons,
    Released? released,
  }) => Entry(
    id: 'shows/$slug',
    type: MediaType.shows,
    title: slug,
    status: status,
    released: released,
    added: DateTime(2026, 1, 1),
    source: 'tmdb:tv:$slug',
    seasons: seasons,
  );

  const two = [
    Season(season: 1, released: Released(2022), status: EntryStatus.done),
    Season(season: 2, released: Released(2025), status: EntryStatus.done),
  ];

  late FakeLookupSource fake;
  late MemorySeasonCheckStore store;
  late SeasonCheck check;

  void setUpCheck({
    LookupFailure? failure,
    bool configured = true,
    Map<String, List<Season>> seasons = const {},
    Set<String> canceled = const {},
    MemorySeasonCheckStore? keep,
  }) {
    fake = FakeLookupSource(
      failure: failure,
      configured: configured,
      seasonsBySource: {
        for (final slug in ['watching', 'done', 'want', 'dnf', 'empty-dnf'])
          'tmdb:tv:$slug': fetched,
        ...seasons,
      },
      canceledSources: canceled,
    );
    store = keep ?? MemorySeasonCheckStore();
    check = SeasonCheck(lookups: LookupService([fake]), store: store);
  }

  Library library(List<Entry> entries) => Library(entries: entries);

  test(
    'asks every linked show but the DNF ones, seasonal-only ones too; a '
    'DNF show not even once for its first seasons (decided 2026-12-05)',
    () async {
      setUpCheck();
      await check.run(
        library([
          show('watching', EntryStatus.inProgress, seasons: two),
          show(
            'done',
            EntryStatus.done,
            seasons: two,
          ).copyWith(seasonalOnly: true),
          show('want', EntryStatus.want, seasons: two),
          show('dnf', EntryStatus.dnf, seasons: two),
          show('empty-dnf', EntryStatus.dnf),
          Entry(
            id: 'shows/no-source',
            type: MediaType.shows,
            title: 'No source',
            status: EntryStatus.done,
            added: DateTime(2026),
          ),
        ]),
        now,
      );
      expect(fake.calls, [
        'seasons:tmdb:tv:watching',
        'seasons:tmdb:tv:done',
        'seasons:tmdb:tv:want',
      ]);
      expect(SeasonCheck.isAsked(show('empty-dnf', EntryStatus.dnf)), isFalse);
      expect(
        SeasonCheck.isAsked(
          show('done', EntryStatus.done).copyWith(seasonalOnly: true),
        ),
        isTrue,
      );
    },
  );

  test('adds seasons above the highest as New, announced too', () async {
    setUpCheck();
    final watching = show('want', EntryStatus.done, seasons: two);
    final result = await check.run(library([watching]), now);
    final added = result.operations.single as AddSeasons;
    expect(added.seasons, const [
      Season(season: 3, released: Released(2027), fresh: true),
      // Announced without a date.
      Season(season: 4, fresh: true),
    ]);
    final after = added.apply(library([watching])).entries.single;
    // Not out yet: no badge, and the show stays Done.
    expect(after.hasNewSeasonOn(today), isFalse);
    expect(after.hasNewSeasonOn(DateTime(2028)), isTrue);
    expect(after.status, EntryStatus.done);
  });

  test(
    'a show without seasons gets them quietly, its status carried',
    () async {
      setUpCheck();
      final old = show(
        'watching',
        EntryStatus.inProgress,
        released: const Released(2022),
      );
      final result = await check.run(library([old]), now);
      expect(fake.calls, [
        'seasons:tmdb:tv:watching',
        // A show without seasons is asked for every split, to pick one.
        'splits:tmdb:tv:watching',
      ]);
      final added = result.operations.single as AddSeasons;
      expect(
        [for (final s in added.seasons) s.fresh],
        [null, null, null, null],
      );
      final after = added.apply(library([old])).entries.single;
      expect(after.released, isNull);
      // In progress goes to the latest season out, the earlier ones are
      // Done.
      expect(
        [for (final s in after.seasons!) s.status],
        [EntryStatus.done, EntryStatus.inProgress, null, null],
      );
      expect(after.status, EntryStatus.inProgress);
    },
  );

  test('an announced season gets the lookup\'s new date', () async {
    setUpCheck(
      seasons: {
        'tmdb:tv:want': const [
          ...two,
          Season(season: 3, released: Released(2027, 3, 4)),
        ],
      },
    );
    final watching = show(
      'want',
      EntryStatus.done,
      seasons: const [
        ...two,
        Season(season: 3, released: Released(2027)),
      ],
    );
    final result = await check.run(library([watching]), now);
    final redated = result.operations.single as SetSeasonDates;
    expect(redated.dates, const [
      Season(season: 3, released: Released(2027, 3, 4)),
    ]);
  });

  group('a dropped season', () {
    const announced = Season(season: 3, released: Released(2027));
    final listedWithout = {'tmdb:tv:want': two};

    Future<SeasonCheckResult> twoChecks(
      Entry show, {
      Map<String, List<Season>>? seasons,
      Set<String> canceled = const {},
    }) async {
      setUpCheck(seasons: seasons ?? listedWithout, canceled: canceled);
      final first = await check.run(library([show]), now);
      expect(first.operations, isEmpty, reason: 'one miss is not enough');
      expect(first.dropped, isEmpty);
      return check.run(library([show]), now.add(const Duration(days: 1)));
    }

    test('without a status is removed on the second miss', () async {
      final result = await twoChecks(
        show('want', EntryStatus.done, seasons: const [...two, announced]),
      );
      final removed = result.operations.single as RemoveSeason;
      expect(removed.season, 3);
    });

    test('with a status is asked about', () async {
      final result = await twoChecks(
        show(
          'want',
          EntryStatus.done,
          seasons: [
            ...two,
            announced.copyWith(status: EntryStatus.want),
          ],
        ),
      );
      expect(result.operations, isEmpty);
      expect(result.dropped, [
        (entryId: 'shows/want', season: 3, status: EntryStatus.want),
      ]);
    });

    test('a show marked Canceled drops its announced seasons', () async {
      final result = await twoChecks(
        show('want', EntryStatus.done, seasons: const [...two, announced]),
        seasons: {
          'tmdb:tv:want': const [...two, announced],
        },
        canceled: {'tmdb:tv:want'},
      );
      expect((result.operations.single as RemoveSeason).season, 3);
    });

    test('a miss, then a listing, starts over', () async {
      final watching = show(
        'want',
        EntryStatus.done,
        seasons: const [...two, announced],
      );
      setUpCheck(seasons: listedWithout);
      await check.run(library([watching]), now);
      expect(await store.missing(), {'shows/want#3'});
      setUpCheck(
        seasons: {
          'tmdb:tv:want': const [...two, announced],
        },
        keep: store,
      );
      final again = await check.run(
        library([watching]),
        now.add(const Duration(days: 1)),
      );
      expect(again.operations, isEmpty);
      expect(await store.missing(), isEmpty);
    });

    test('manual seasons and seasons out are never touched', () async {
      final result = await twoChecks(
        show(
          'want',
          EntryStatus.done,
          seasons: [
            two.first,
            // Out, and gone from the lookup.
            const Season(season: 2, released: Released(2025)),
            announced.copyWith(manual: true),
          ],
        ),
        seasons: {
          'tmdb:tv:want': [two.first],
        },
      );
      expect(result.operations, isEmpty);
      expect(result.dropped, isEmpty);
    });
  });

  test('a status the seasons no longer give is written', () async {
    setUpCheck(configured: false);
    final stale = Entry(
      id: 'shows/stale',
      type: MediaType.shows,
      title: 'Stale',
      // Season 2 came out today and is Want: the show is In progress now.
      status: EntryStatus.done,
      added: DateTime(2026),
      seasons: const [
        Season(season: 1, released: Released(2025), status: EntryStatus.done),
        Season(
          season: 2,
          released: Released(2026, 10, 18),
          status: EntryStatus.want,
        ),
      ],
    );
    final result = await check.run(library([stale]), now);
    expect(result.operations.single, isA<RefreshShowStatus>());
  });

  test('runs once a day', () async {
    setUpCheck();
    final watching = show('want', EntryStatus.done, seasons: two);
    await check.run(library([watching]), now);
    expect(await store.lastRun(), DateTime(2026, 10, 18));
    final again = await check.run(
      library([watching]),
      now.add(const Duration(hours: 8)),
    );
    expect(again.operations, isEmpty);
    expect(fake.calls, hasLength(1));
    final tomorrow = await check.run(
      library([watching]),
      DateTime(2026, 10, 19, 7),
    );
    expect(tomorrow.operations, hasLength(1));
  });

  group('a show whose split just changed is asked again (2026-12-06; the '
      'desktop\'s `Options::again`)', () {
    test('an edit that changes the split, the TMDB show or the lookup id '
        'of a show is one; nothing else is', () {
      final before = show('watching', EntryStatus.inProgress, seasons: two);
      final lib = library([
        before,
        Entry(
          id: 'movies/film',
          type: MediaType.movies,
          title: 'Film',
          status: EntryStatus.done,
          added: DateTime(2026),
          source: 'tmdb:movie:1',
        ),
      ]);
      String? change(LibraryOperation op) => SeasonCheck.splitChange(op, lib);
      expect(change(UpdateEntry(before.copyWith(title: 'Renamed'))), isNull);
      expect(
        change(UpdateEntry(before.copyWith(seasonsFrom: 'tmdb:group:a'))),
        before.id,
      );
      expect(
        change(UpdateEntry(before.copyWith(tmdb: 'tmdb:tv:9'))),
        before.id,
      );
      expect(
        change(UpdateEntry(before.copyWith(source: 'tmdb:tv:other'))),
        before.id,
      );
      // Another operation, a type without seasons, an entry not there.
      expect(change(SetStatus(before.id, EntryStatus.done)), isNull);
      expect(
        change(UpdateEntry(lib.entries.last.copyWith(source: 'tmdb:movie:2'))),
        isNull,
      );
      expect(
        change(
          UpdateEntry(
            before.copyWith(id: 'shows/new', seasonsFrom: 'tmdb:group:a'),
          ),
        ),
        isNull,
      );
    });

    test('later the same day, it alone, and the day stays', () async {
      setUpCheck();
      final lib = library([
        show('watching', EntryStatus.inProgress, seasons: two),
        show('done', EntryStatus.done, seasons: two),
      ]);
      final first = await check.run(lib, now);
      expect(first.complete, isTrue);
      expect(fake.calls, hasLength(2));
      fake.calls.clear();
      // Nothing to ask again: the day is done.
      expect((await check.run(lib, now)).complete, isFalse);
      expect(fake.calls, isEmpty);
      final again = await check.run(lib, now, again: {'shows/done'});
      expect(again.complete, isTrue);
      expect(fake.calls, ['seasons:tmdb:tv:done']);
      expect(
        again.operations.whereType<AddSeasons>().single.entryId,
        'shows/done',
      );
      expect(await store.lastRun(), today);
    });

    test('whatever the share says, with the day\'s check', () async {
      setUpCheck();
      final lib = library([
        show('watching', EntryStatus.inProgress, seasons: two),
        show('done', EntryStatus.done, seasons: two),
      ]);
      await check.run(
        lib,
        now,
        include: (show) => show.id == 'shows/watching',
        again: {'shows/done'},
      );
      expect(fake.calls, ['seasons:tmdb:tv:watching', 'seasons:tmdb:tv:done']);
      expect(await store.lastRun(), today);
    });

    test('alone and not as the day\'s check when the day\'s is held back; '
        'offline it is not complete', () async {
      setUpCheck();
      final lib = library([
        show('watching', EntryStatus.inProgress, seasons: two),
        show('done', EntryStatus.done, seasons: two),
      ]);
      final result = await check.run(
        lib,
        now,
        daily: false,
        again: {'shows/done'},
      );
      expect(result.complete, isTrue);
      expect(fake.calls, ['seasons:tmdb:tv:done']);
      expect(await store.lastRun(), isNull, reason: 'the day is still due');
      // Nothing to ask again and not the day's check: nothing runs.
      fake.calls.clear();
      await check.run(lib, now, daily: false);
      expect(fake.calls, isEmpty);

      setUpCheck(failure: LookupFailure.offline);
      final offline = await check.run(
        lib,
        now,
        daily: false,
        again: {'shows/done'},
      );
      expect(offline.complete, isFalse);
    });

    test(
      'a season missing again the same day is not its second miss',
      () async {
        const announced = [...two, Season(season: 3, released: Released(2027))];
        setUpCheck(seasons: {'tmdb:tv:watching': fetched.sublist(0, 2)});
        final lib = library([
          show('watching', EntryStatus.inProgress, seasons: announced),
        ]);
        await check.run(lib, now);
        final again = await check.run(lib, now, again: {'shows/watching'});
        expect(again.operations.whereType<RemoveSeason>(), isEmpty);
        expect(await store.missing(), {'shows/watching#3'});
        // The next day's check is the second.
        final next = await check.run(lib, now.add(const Duration(days: 1)));
        expect(next.operations.whereType<RemoveSeason>(), hasLength(1));
      },
    );
  });

  test('offline is tried again; no key records the day', () async {
    setUpCheck(failure: LookupFailure.offline);
    final watching = show('want', EntryStatus.done, seasons: two);
    expect((await check.run(library([watching]), now)).operations, isEmpty);
    expect(await store.lastRun(), isNull);

    setUpCheck(configured: false);
    expect((await check.run(library([watching]), now)).operations, isEmpty);
    expect(fake.calls, isEmpty);
    expect(await store.lastRun(), DateTime(2026, 10, 18));
  });

  test('a server error is tried again; a bad answer records the day', () async {
    final watching = show('want', EntryStatus.done, seasons: two);
    for (final (status, recorded) in [
      (503, false),
      (500, false),
      (404, true),
    ]) {
      final source = _FailingSeasons(status);
      final memory = MemorySeasonCheckStore();
      final failing = SeasonCheck(
        lookups: LookupService([source]),
        store: memory,
      );
      expect((await failing.run(library([watching]), now)).operations, isEmpty);
      expect(source.asked, 1, reason: '$status');
      expect(
        await memory.lastRun(),
        recorded ? DateTime(2026, 10, 18) : isNull,
        reason: '$status',
      );
    }
  });

  test('the file store keeps the day and the missed seasons', () async {
    final dir = Directory.systemTemp.createTempSync('libri-season-check-');
    addTearDown(() => dir.deleteSync(recursive: true));
    await FileSeasonCheckStore(dir)
        .recordRun(DateTime(2026, 10, 18), {'shows/b#2', 'shows/a#3'});
    final text = File('${dir.path}/season_check.json').readAsStringSync();
    expect(text, contains('"checked": "2026-10-18"'));
    expect(text.indexOf('shows/a#3'), lessThan(text.indexOf('shows/b#2')));
    final store = FileSeasonCheckStore(dir);
    expect(await store.lastRun(), DateTime(2026, 10, 18));
    expect(await store.missing(), {'shows/a#3', 'shows/b#2'});
  });

  group('anime', () {
    Entry anime(
      String slug,
      EntryStatus status, {
      EntryKind? kind,
      List<Season>? seasons,
      Released? released,
    }) => Entry(
      id: 'anime/$slug',
      type: MediaType.anime,
      title: slug,
      status: status,
      released: released,
      added: DateTime(2026, 1, 1),
      source: 'anilist:$slug',
      kind: kind,
      seasons: seasons,
    );

    test(
      'a series linked to AniList is asked like a show; a movie is not',
      () async {
        setUpCheck(
          seasons: {'anilist:series': fetched, 'anilist:unknown': fetched},
        );
        await check.run(
          library([
            anime(
              'series',
              EntryStatus.inProgress,
              kind: EntryKind.series,
              seasons: two,
            ),
            anime('movie', EntryStatus.done, kind: EntryKind.movie),
            anime('unknown', EntryStatus.done, released: const Released(2022)),
            anime('dnf', EntryStatus.dnf, kind: EntryKind.series, seasons: two),
          ]),
          now,
        );
        // An anime with a season to add is asked for its other splits
        // first, in case its seasons are still its TMDB show's.
        expect(fake.calls, [
          'seasons:anilist:series',
          'splits:anilist:series',
          'parts:anilist:series',
          'seasons:anilist:unknown',
        ]);
      },
    );

    test(
      'an anime without a kind learns it: a series gets its seasons',
      () async {
        setUpCheck(seasons: {'anilist:frieren': fetched});
        fake = FakeLookupSource(
          seasonsBySource: {'anilist:frieren': fetched},
          kindBySource: {'anilist:frieren': EntryKind.series},
        );
        check = SeasonCheck(lookups: LookupService([fake]), store: store);
        final entry = anime(
          'frieren',
          EntryStatus.done,
          released: const Released(2023),
        );
        final result = await check.run(library([entry]), now);
        expect(result.operations.map((o) => o.runtimeType), [
          SetKind,
          AddSeasons,
        ]);
        var lib = library([entry]);
        for (final op in result.operations) {
          lib = op.apply(lib);
        }
        final after = lib.entries.single;
        expect(after.kind, EntryKind.series);
        expect(after.usesSeasons, isTrue);
        expect(after.released, isNull);
        // Done carried into the seasons out; the show stays Done.
        expect(after.seasons!.map((s) => s.status), [
          EntryStatus.done,
          EntryStatus.done,
          null,
          null,
        ]);
        expect(after.status, EntryStatus.done);
      },
    );

    test(
      'an anime without a kind that is a movie is marked so and left alone',
      () async {
        fake = FakeLookupSource(
          seasonsBySource: {'anilist:akira': const []},
          kindBySource: {'anilist:akira': EntryKind.movie},
        );
        store = MemorySeasonCheckStore();
        check = SeasonCheck(lookups: LookupService([fake]), store: store);
        final entry = anime(
          'akira',
          EntryStatus.done,
          released: const Released(1988),
        );
        final result = await check.run(library([entry]), now);
        final op = result.operations.single as SetKind;
        expect(op.kind, EntryKind.movie);
        final after = op.apply(library([entry])).entries.single;
        expect(after.released, const Released(1988));
        expect(after.seasons, isNull);
        // Known a movie now: never asked again.
        store = MemorySeasonCheckStore();
        check = SeasonCheck(lookups: LookupService([fake]), store: store);
        fake.calls.clear();
        await check.run(library([after]), now);
        expect(fake.calls, isEmpty);
      },
    );

    test(
      'a lookup that cannot say the kind leaves the anime as it is',
      () async {
        fake = FakeLookupSource(seasonsBySource: {'anilist:x': fetched});
        store = MemorySeasonCheckStore();
        check = SeasonCheck(lookups: LookupService([fake]), store: store);
        final result = await check.run(
          library([
            anime('x', EntryStatus.done, released: const Released(2022)),
          ]),
          now,
        );
        expect(result.operations, isEmpty);
      },
    );

    test('an anime with only a TMDB id is asked as an anime', () async {
      fake = FakeLookupSource(
        seasonsBySource: {'tmdb:tv:7': fetched},
        kindBySource: {'tmdb:tv:7': EntryKind.series},
      );
      store = MemorySeasonCheckStore();
      check = SeasonCheck(lookups: LookupService([fake]), store: store);
      final entry = anime(
        'tmdb-only',
        EntryStatus.want,
        kind: EntryKind.series,
        seasons: two,
      ).copyWith(source: 'tmdb:tv:7');
      final result = await check.run(library([entry]), now);
      expect(fake.calls, [
        'seasons:tmdb:tv:7',
        'splits:tmdb:tv:7',
        'parts:tmdb:tv:7',
      ]);
      expect(result.operations.single, isA<AddSeasons>());
    });

    test('an anime series without its TMDB show is linked to it', () async {
      fake = FakeLookupSource(
        seasonsBySource: {
          'anilist:linked': fetched,
          'anilist:unlinked': fetched,
        },
        kindBySource: {
          'anilist:linked': EntryKind.series,
          'anilist:unlinked': EntryKind.series,
        },
        tmdbBySource: {
          'anilist:linked': 'tmdb:tv:2',
          'anilist:unlinked': 'tmdb:tv:1',
        },
      );
      store = MemorySeasonCheckStore();
      check = SeasonCheck(lookups: LookupService([fake]), store: store);
      final result = await check.run(
        library([
          anime(
            'unlinked',
            EntryStatus.done,
            kind: EntryKind.series,
            seasons: fetched.sublist(0, 3),
          ),
          anime(
            'linked',
            EntryStatus.done,
            kind: EntryKind.series,
            seasons: fetched.sublist(0, 3),
          ).copyWith(tmdb: 'tmdb:tv:2'),
        ]),
        now,
      );
      final linked = result.operations.whereType<SetTmdbShow>().single;
      expect(linked.entryId, 'anime/unlinked');
      expect(linked.tmdb, 'tmdb:tv:1');
    });

    group('splits (section 10c)', () {
      // Frieren as AniList splits it, two seasons and an announced third,
      // and as its TMDB show does, one season of 38.
      const chain = [
        Season(season: 1, released: Released(2023, 9, 29)),
        Season(season: 2, released: Released(2026, 1, 16)),
        Season(season: 3, released: Released(2027, 10)),
      ];
      const anilistSplit = SeasonSplit(
        ids: [SeasonSplit.anilistId],
        seasons: [
          SeasonSpan(season: 1, episodes: 28, released: Released(2023, 9, 29)),
          SeasonSpan(season: 2, episodes: 10, released: Released(2026, 1, 16)),
          SeasonSpan(season: 3, released: Released(2027, 10)),
        ],
      );
      const tmdbSplit = SeasonSplit(
        ids: [SeasonSplit.tmdbSeasonsId],
        seasons: [
          SeasonSpan(season: 1, episodes: 38, released: Released(2023, 9, 29)),
        ],
      );
      const arcs = SeasonSplit(
        ids: ['tmdb:group:arcs'],
        arcs: true,
        seasons: [
          SeasonSpan(
            season: 1,
            name: 'Journey',
            episodes: 20,
            released: Released(2023, 9, 29),
          ),
          SeasonSpan(
            season: 2,
            name: 'Exam',
            episodes: 18,
            released: Released(2024, 1, 5),
          ),
        ],
      );

      Entry frieren(List<Season>? seasons, {String? from}) => anime(
        'frieren',
        EntryStatus.done,
        kind: EntryKind.series,
        seasons: seasons,
      ).copyWith(seasonsFrom: from);

      late MemoryComingPartsStore comingParts;
      late MemoryFoundSplitStore foundSplits;
      const part = (season: 2, part: 2, released: Released(2027, 1, 10));

      void setUpFrieren({
        List<SeasonSplit> splits = const [anilistSplit, tmdbSplit],
        List<ComingPart> recorded = const [],
        Map<String, String> found = const {},
      }) {
        fake = FakeLookupSource(
          seasonsBySource: {'anilist:frieren': chain},
          kindBySource: {'anilist:frieren': EntryKind.series},
          splitsBySource: {'anilist:frieren': splits},
          partsBySource: {
            'anilist:frieren': const [part],
          },
        );
        store = MemorySeasonCheckStore();
        comingParts = MemoryComingPartsStore(recorded);
        foundSplits = MemoryFoundSplitStore(found);
        check = SeasonCheck(
          lookups: LookupService([fake]),
          store: store,
          parts: comingParts,
          splits: foundSplits,
        );
      }

      // Frieren in AniList's two seasons, and in the TMDB show's one.
      const inChain = [
        Season(
          season: 1,
          released: Released(2023, 9, 29),
          status: EntryStatus.done,
        ),
        Season(
          season: 2,
          released: Released(2026, 1, 16),
          status: EntryStatus.done,
        ),
        Season(season: 3, released: Released(2027, 10)),
      ];
      const inTmdb = [
        Season(
          season: 1,
          released: Released(2023, 9, 29),
          status: EntryStatus.done,
        ),
      ];
      const recordedPart = ComingPart(
        entryId: 'anime/frieren',
        season: 2,
        part: 2,
        released: Released(2027, 1, 10),
      );

      test('a split told by the seasons\' shape is kept for the next change '
          'to write, and no change is made to write it (decided '
          '2026-12-05)', () async {
        setUpFrieren();
        final result = await check.run(library([frieren(inChain)]), now);
        expect(result.operations, isEmpty);
        expect(await foundSplits.read(), {
          'anime/frieren': SeasonSplit.anilistId,
        });

        // The TMDB show's one season: that split, not AniList's.
        setUpFrieren();
        await check.run(library([frieren(inTmdb)]), now);
        expect(await foundSplits.read(), {
          'anime/frieren': SeasonSplit.tmdbSeasonsId,
        });
      });

      test('nothing is kept for an entry that names its split, for seasons '
          'all set by hand, or for an entry that is gone', () async {
        const before = {
          'anime/frieren': SeasonSplit.anilistId,
          'anime/gone': SeasonSplit.anilistId,
        };
        setUpFrieren(found: before);
        await check.run(
          library([frieren(inChain, from: SeasonSplit.anilistId)]),
          now,
        );
        expect(await foundSplits.read(), isEmpty);

        setUpFrieren(found: before);
        await check.run(
          library([
            frieren([for (final s in inChain) s.copyWith(manual: true)]),
          ]),
          now,
        );
        expect(await foundSplits.read(), isEmpty);
        expect(fake.calls, isEmpty);

        // A show without seasons has its split written with them.
        setUpFrieren(found: before);
        final result = await check.run(library([frieren(null)]), now);
        expect(
          result.operations.whereType<AddSeasons>().single.from,
          SeasonSplit.anilistId,
        );
        expect(await foundSplits.read(), isEmpty);
      });

      test('later parts are recorded in AniList\'s own split alone, named or '
          'told by the seasons\' shape (decided 2026-12-05)', () async {
        // Named.
        setUpFrieren();
        await check.run(
          library([frieren(inChain, from: SeasonSplit.anilistId)]),
          now,
        );
        expect(await comingParts.read(), const [recordedPart]);

        // Told by the shape.
        setUpFrieren();
        await check.run(library([frieren(inChain)]), now);
        expect(await comingParts.read(), const [recordedPart]);
      });

      // What a source dates that the entry's split has no season for:
      // never a numbered part or season, only "New episodes" with the date
      // (owner's decision, 2026-12-05, after One Punch Man in a TMDB group
      // of two arcs got AniList's "season 5").
      const newEpisodes = ComingPart(
        entryId: 'anime/frieren',
        season: 0,
        part: 0,
        released: Released(2027, 1, 10),
      );

      test('in a TMDB split no numbered part is recorded, named or told by '
          'the seasons\' shape: what the split has no season for is "New '
          'episodes", and a part recorded before the split changed '
          'goes', () async {
        setUpFrieren(recorded: const [recordedPart]);
        final named = await check.run(
          library([frieren(inTmdb, from: SeasonSplit.tmdbSeasonsId)]),
          now,
        );
        expect(await comingParts.read(), const [newEpisodes]);
        expect(newEpisodes.isUnplaced, isTrue);
        expect(newEpisodes.key, 'anime/frieren#new');
        // No season is added for them, in any numbering.
        expect(named.operations, isEmpty);

        setUpFrieren(recorded: const [recordedPart]);
        final shaped = await check.run(library([frieren(inTmdb)]), now);
        expect(await comingParts.read(), const [newEpisodes]);
        expect(shaped.operations, isEmpty);

        setUpFrieren(
          splits: const [anilistSplit, tmdbSplit, arcs],
          recorded: const [recordedPart],
        );
        final inArcs = await check.run(
          library([
            frieren(const [
              Season(
                season: 1,
                released: Released(2023, 9, 29),
                status: EntryStatus.done,
              ),
              Season(
                season: 2,
                released: Released(2024, 1, 5),
                status: EntryStatus.done,
              ),
            ], from: 'tmdb:group:arcs'),
          ]),
          now,
        );
        expect(await comingParts.read(), const [newEpisodes]);
        expect(inArcs.operations, isEmpty);
      });

      test('what the split has a season for is that season, not "New '
          'episodes": a season still to come dated as the source dates '
          'it, in the split or on the show', () async {
        // The TMDB show lists the season AniList announced for October
        // 2027 as its season 2, and a season 3 in January (AniList's part).
        const tmdbAhead = SeasonSplit(
          ids: [SeasonSplit.tmdbSeasonsId],
          seasons: [
            SeasonSpan(
              season: 1,
              episodes: 38,
              released: Released(2023, 9, 29),
            ),
            SeasonSpan(season: 2, released: Released(2027, 1, 11)),
            SeasonSpan(season: 3, released: Released(2027, 10, 2)),
          ],
        );
        setUpFrieren(
          splits: const [anilistSplit, tmdbAhead],
          recorded: const [newEpisodes],
        );
        final result = await check.run(
          library([frieren(inTmdb, from: SeasonSplit.tmdbSeasonsId)]),
          now,
        );
        // The split's own seasons 2 and 3 are added, numbered as it
        // numbers them; nothing is left over.
        expect(
          result.operations.whereType<AddSeasons>().single.seasons.map(
            (s) => s.season,
          ),
          [2, 3],
        );
        expect(await comingParts.read(), isEmpty);

        // A season the show already has coming on that date (written by
        // an older build in another numbering) is not listed twice.
        setUpFrieren();
        await check.run(
          library([
            frieren(const [
              ...inTmdb,
              Season(
                season: 5,
                released: Released(2027, 1, 10),
                status: EntryStatus.want,
              ),
            ], from: SeasonSplit.tmdbSeasonsId),
          ]),
          now,
        );
        expect(await comingParts.read(), const [
          ComingPart(
            entryId: 'anime/frieren',
            season: 0,
            part: 0,
            released: Released(2027, 10),
          ),
        ]);
      });

      test('two sources\' dates are one release within a week, or as far as '
          'both go', () {
        const jan10 = Released(2027, 1, 10);
        expect(
          SeasonCheck.sameRelease(jan10, const Released(2027, 1, 9)),
          isTrue,
        );
        expect(
          SeasonCheck.sameRelease(jan10, const Released(2027, 1, 17)),
          isTrue,
        );
        expect(
          SeasonCheck.sameRelease(jan10, const Released(2027, 1, 18)),
          isFalse,
        );
        expect(SeasonCheck.sameRelease(jan10, const Released(2027, 1)), isTrue);
        expect(SeasonCheck.sameRelease(jan10, const Released(2027)), isTrue);
        expect(
          SeasonCheck.sameRelease(jan10, const Released(2027, 2)),
          isFalse,
        );
        expect(SeasonCheck.sameRelease(jan10, null), isTrue);
      });

      test(
        'seasons still split as the TMDB show\'s are left so: no re-split',
        () async {
          setUpFrieren();
          final entry = frieren(const [
            Season(
              season: 1,
              released: Released(2023, 9, 29),
              status: EntryStatus.done,
            ),
          ]);
          final result = await check.run(library([entry]), now);
          // AniList's season 2 would re-split it by stealth: nothing added.
          expect(result.operations, isEmpty);
          // In the TMDB show's split: the parts are asked for only to
          // tell what the split has no season for.
          expect(fake.calls, [
            'seasons:anilist:frieren',
            'splits:anilist:frieren',
            'parts:anilist:frieren',
          ]);
          expect(await comingParts.read(), const [newEpisodes]);
        },
      );

      test('seasons in the chain\'s split get its new seasons', () async {
        setUpFrieren();
        final entry = frieren(const [
          Season(
            season: 1,
            released: Released(2023, 9, 29),
            status: EntryStatus.done,
          ),
          Season(
            season: 2,
            released: Released(2026, 1, 16),
            status: EntryStatus.done,
          ),
        ]);
        final result = await check.run(library([entry]), now);
        final added = result.operations.whereType<AddSeasons>().single;
        expect(added.seasons, const [
          Season(season: 3, released: Released(2027, 10), fresh: true),
        ]);
        expect(added.from, isNull);
      });

      test('a chosen split is read as such and updated within', () async {
        setUpFrieren(splits: const [anilistSplit, tmdbSplit, arcs]);
        final entry = frieren(const [
          Season(
            season: 1,
            released: Released(2023, 9, 29),
            status: EntryStatus.done,
          ),
        ], from: 'tmdb:group:arcs');
        final result = await check.run(library([entry]), now);
        final added = result.operations.whereType<AddSeasons>().single;
        expect(added.seasons, const [
          Season(season: 2, released: Released(2024, 1, 5), fresh: true),
        ]);
        expect(fake.calls, [
          'seasons:anilist:frieren',
          'split:anilist:frieren:tmdb:group:arcs',
          'parts:anilist:frieren',
        ]);
        // The chosen split gone from the source: nothing learned.
        final gone = frieren(entry.seasons, from: 'tmdb:group:gone');
        final nothing = await check.run(library([gone]), now, force: true);
        expect(nothing.operations, isEmpty);
      });

      test(
        'a long run without seasons gets the arcs split Libri picks, written',
        () async {
          // One long entry on AniList, as Hunter x Hunter is.
          final long = SeasonSplit(
            ids: const [SeasonSplit.anilistId],
            long: true,
            seasons: const [
              SeasonSpan(
                season: 1,
                episodes: 148,
                released: Released(2023, 9, 29),
              ),
            ],
          );
          setUpFrieren(splits: [long, tmdbSplit, arcs]);
          final result = await check.run(library([frieren(null)]), now);
          final added = result.operations.whereType<AddSeasons>().single;
          expect(added.from, 'tmdb:group:arcs');
          expect(added.seasons, arcs.toSeasons());
          final after = added.apply(library([frieren(null)])).entries.single;
          expect(after.seasonsFrom, 'tmdb:group:arcs');
          expect(after.seasons, hasLength(2));
        },
      );

      test('a seasonal anime without seasons gets the chain\'s split, arcs '
          'or not (owner\'s decision, 2026-11-04)', () async {
        setUpFrieren(splits: const [anilistSplit, tmdbSplit, arcs]);
        final result = await check.run(library([frieren(null)]), now);
        final added = result.operations.whereType<AddSeasons>().single;
        expect(added.from, SeasonSplit.anilistId);
        expect(added.seasons, chain);
      });

      test('the coming parts of seasons are recorded, numbered in the chain\'s '
          'split only (owner\'s decision, 2026-11-04)', () async {
        const part = (season: 2, part: 2, released: Released(2027, 1, 10));
        fake = FakeLookupSource(
          seasonsBySource: {'anilist:frieren': chain, 'anilist:other': chain},
          kindBySource: {
            'anilist:frieren': EntryKind.series,
            'anilist:other': EntryKind.series,
          },
          splitsBySource: {
            'anilist:frieren': const [anilistSplit, tmdbSplit],
            'anilist:other': const [anilistSplit, tmdbSplit],
          },
          partsBySource: {
            'anilist:frieren': const [part],
            'anilist:other': const [part],
          },
        );
        store = MemorySeasonCheckStore();
        final parts = MemoryComingPartsStore(const [
          ComingPart(
            entryId: 'anime/gone',
            season: 1,
            part: 2,
            released: Released(2027),
          ),
        ]);
        check = SeasonCheck(
          lookups: LookupService([fake]),
          store: store,
          parts: parts,
        );
        final watching = frieren(const [
          Season(
            season: 1,
            released: Released(2023, 9, 29),
            status: EntryStatus.done,
          ),
          Season(
            season: 2,
            released: Released(2026, 1, 16),
            status: EntryStatus.inProgress,
          ),
        ], from: SeasonSplit.anilistId);
        final other = anime(
          'other',
          EntryStatus.done,
          kind: EntryKind.series,
          seasons: watching.seasons,
        ).copyWith(seasonsFrom: SeasonSplit.tmdbSeasonsId);
        await check.run(library([watching, other]), now);
        // Numbered for the show in AniList's split alone: in the TMDB
        // show's split the same part is "New episodes", with no number.
        // The gone show's parts are dropped.
        expect(fake.calls.where((c) => c.startsWith('parts:')), [
          'parts:anilist:frieren',
          'parts:anilist:other',
        ]);
        expect(await parts.read(), const [
          ComingPart(
            entryId: 'anime/frieren',
            season: 2,
            part: 2,
            released: Released(2027, 1, 10),
          ),
          ComingPart(
            entryId: 'anime/other',
            season: 0,
            part: 0,
            released: Released(2027, 1, 10),
          ),
        ]);
      });

      test('a part that came out stays recorded for a month, for Just '
          'released', () async {
        fake = FakeLookupSource(
          seasonsBySource: {'anilist:frieren': chain},
          kindBySource: {'anilist:frieren': EntryKind.series},
          splitsBySource: {
            'anilist:frieren': const [anilistSplit, tmdbSplit],
          },
          // The lookup lists a part only until it is out: none now.
          partsBySource: {'anilist:frieren': const []},
        );
        const out = ComingPart(
          entryId: 'anime/frieren',
          season: 2,
          part: 2,
          released: Released(2027, 1, 10),
        );
        const month = ComingPart(
          entryId: 'anime/frieren',
          season: 2,
          part: 3,
          released: Released(2026, 12),
        );
        final parts = MemoryComingPartsStore(const [out, month]);
        final watching = frieren(const [
          Season(
            season: 1,
            released: Released(2023, 9, 29),
            status: EntryStatus.done,
          ),
          Season(
            season: 2,
            released: Released(2026, 1, 16),
            status: EntryStatus.inProgress,
          ),
        ], from: SeasonSplit.anilistId);
        Future<List<ComingPart>> runOn(DateTime day) async {
          await SeasonCheck(
            lookups: LookupService([fake]),
            store: MemorySeasonCheckStore(),
            parts: parts,
          ).run(library([watching]), day);
          return parts.read();
        }

        // Out since yesterday: kept; the part with a month alone is not.
        expect(await runOn(DateTime(2027, 1, 11)), const [out]);
        expect(await runOn(DateTime(2027, 2, 10)), const [out]);
        expect(await runOn(DateTime(2027, 2, 11)), isEmpty);
      });

      test('seasons set by hand are not asked about', () async {
        setUpFrieren();
        final entry = frieren(const [
          Season(
            season: 1,
            released: Released(2023),
            status: EntryStatus.done,
            manual: true,
          ),
        ]);
        final result = await check.run(library([entry]), now);
        expect(result.operations, isEmpty);
        expect(fake.calls, isEmpty);
      });
    });

    test('a drifted status is written for an anime series too', () async {
      setUpCheck();
      final entry = anime(
        'drift',
        EntryStatus.want,
        kind: EntryKind.series,
        seasons: const [
          Season(season: 1, released: Released(2022), status: EntryStatus.done),
        ],
      ).copyWith(source: null);
      final result = await check.run(library([entry]), now);
      expect(result.operations.single, isA<RefreshShowStatus>());
    });
  });
}

/// A show source whose seasons fail with [status].
class _FailingSeasons extends FakeLookupSource {
  _FailingSeasons(this.status);

  final int status;
  var asked = 0;

  @override
  Future<ShowSeasons?> seasons(String source, {bool anime = false}) async {
    asked++;
    throw LookupException(LookupFailure.other, status: status);
  }
}
