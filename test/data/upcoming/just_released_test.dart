import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/movie_dates.dart';
import 'package:library_app/data/lookup/season_parts.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/models/just_released.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/plan.dart';
import 'package:library_app/data/models/plan_item.dart';
import 'package:library_app/data/models/release_dates.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/upcoming/just_released.dart';

Entry entry(
  String id, {
  MediaType type = MediaType.games,
  String? released,
  EntryStatus status = EntryStatus.want,
  List<Season>? seasons,
  String? source,
  EntryKind? kind,
}) => Entry(
  id: id,
  type: type,
  title: id.split('/').last,
  released: released == null ? null : Released.parse(released),
  status: status,
  added: DateTime(2026, 1, 1),
  seasons: seasons,
  source: source,
  kind: kind,
);

Season season(int n, String released, [EntryStatus? status]) =>
    Season(season: n, released: Released.parse(released), status: status);

void main() {
  final today = DateTime(2026, 12, 5);
  List<String> keys(Iterable<JustReleasedCandidate> c) =>
      [for (final x in c) x.key]..sort();

  /// What an open on [day] leaves waiting, from settings last opened on
  /// [lastOpened].
  AppSettings open(Library library, AppSettings settings, {DateTime? day}) {
    day ??= today;
    return OpenLibri(
      day,
      candidates: justReleasedCandidates(library, settings, today: day),
      gone: noLongerWaiting(settings.justReleased, library),
    ).apply(settings);
  }

  group('what counts', () {
    test('an entry set Want whose exact date has passed; a year or a month '
        'alone never does', () {
      final library = Library(
        entries: [
          entry('games/out', released: '2026-12-03'),
          entry('games/today', released: '2026-12-05'),
          entry('games/tomorrow', released: '2026-12-06'),
          entry('games/month', released: '2026-11'),
          entry('games/year', released: '2025'),
          entry('games/undated'),
          entry('games/done', released: '2026-12-03', status: EntryStatus.done),
        ],
      );
      expect(
        keys(
          justReleasedCandidates(library, AppSettings.defaults, today: today),
        ),
        ['games/out', 'games/today'],
      );
    });

    test('at most a month ago, however long since Libri was opened', () {
      final library = Library(
        entries: [
          entry('games/a-month', released: '2026-11-05'),
          entry('games/older', released: '2026-11-04'),
          entry('games/recent', released: '2026-12-01'),
        ],
      );
      final settings = AppSettings(lastOpened: DateTime(2026, 6, 1));
      expect(
        [for (final i in open(library, settings).justReleased) i.key],
        ['games/a-month', 'games/recent'],
      );
    });

    test('a new season of a followed show or anime, not only one set Want; '
        'not a dropped show, not a season already started', () {
      final library = Library(
        entries: [
          // Followed: linked to a lookup, being watched.
          entry(
            'shows/dark',
            type: MediaType.shows,
            status: EntryStatus.done,
            source: 'tmdb:tv:1',
            seasons: [
              season(1, '2017-12-01', EntryStatus.done),
              season(2, '2026-12-02'),
            ],
          ),
          entry(
            'anime/frieren',
            type: MediaType.anime,
            kind: EntryKind.series,
            status: EntryStatus.inProgress,
            source: 'anilist:1',
            seasons: [
              season(1, '2023-09-29', EntryStatus.done),
              season(2, '2026-11-28', EntryStatus.inProgress),
              season(3, '2026-12-04', EntryStatus.want),
            ],
          ),
          entry(
            'shows/dropped',
            type: MediaType.shows,
            status: EntryStatus.dnf,
            source: 'tmdb:tv:2',
            seasons: [
              season(1, '2020-01-01', EntryStatus.dnf),
              season(2, '2026-12-02'),
            ],
          ),
          // Not linked, so not followed, and nothing set Want.
          entry(
            'shows/by-hand',
            type: MediaType.shows,
            status: EntryStatus.done,
            seasons: [
              season(1, '2020-01-01', EntryStatus.done),
              season(2, '2026-12-02'),
            ],
          ),
          // Not linked, but the season is set Want.
          entry(
            'shows/wanted',
            type: MediaType.shows,
            status: EntryStatus.done,
            seasons: [
              season(1, '2020-01-01', EntryStatus.done),
              season(2, '2026-12-02', EntryStatus.want),
            ],
          ),
        ],
      );
      expect(
        keys(
          justReleasedCandidates(library, AppSettings.defaults, today: today),
        ),
        ['anime/frieren#3', 'shows/dark#2', 'shows/wanted#2'],
      );
      // Unticked in Settings › Upcoming releases, or the checks off: only
      // what is set Want.
      const unticked = AppSettings(
        unfollowed: {
          FollowKind.shows: {'shows/dark'},
        },
      );
      expect(keys(justReleasedCandidates(library, unticked, today: today)), [
        'anime/frieren#3',
        'shows/wanted#2',
      ]);
      expect(
        keys(
          justReleasedCandidates(
            library,
            const AppSettings(upcomingEnabled: false),
            today: today,
          ),
        ),
        ['anime/frieren#3', 'shows/wanted#2'],
      );
    });
  });

  group('since Libri was last opened, on either app', () {
    final library = Library(
      entries: [
        entry('games/before', released: '2026-12-01'),
        entry('games/that-day', released: '2026-12-02'),
        entry('games/after', released: '2026-12-03'),
        entry('games/today', released: '2026-12-05'),
      ],
    );

    test('only what came out after last_opened, which moves to today', () {
      // The desktop was opened on Dec 2; the phone has not been for weeks.
      final settings = AppSettings(lastOpened: DateTime(2026, 12, 2));
      final opened = open(library, settings);
      expect(
        [for (final i in opened.justReleased) i.key],
        ['games/after', 'games/today'],
      );
      expect(opened.justReleased.every((i) => i.shown == today), isTrue);
      expect(opened.lastOpened, today);
    });

    test('the first open ever only records the day', () {
      final opened = open(library, AppSettings.defaults);
      expect(opened.justReleased, isEmpty);
      expect(opened.lastOpened, today);
    });

    test('a dismissed title cannot come back, the same day or the next', () {
      var settings = open(
        library,
        AppSettings(lastOpened: DateTime(2026, 12, 4)),
      );
      expect([for (final i in settings.justReleased) i.key], ['games/today']);
      settings = const RemoveJustReleased(['games/today']).apply(settings);
      expect(settings.justReleased, isEmpty);
      expect(open(library, settings).justReleased, isEmpty);
      expect(
        open(library, settings, day: DateTime(2026, 12, 6)).justReleased,
        isEmpty,
      );
    });

    test('an open made with a stale copy is judged again on the copy it '
        'lands on', () {
      // The phone last synced when last_opened was Nov 30, and opens.
      final stale = AppSettings(lastOpened: DateTime(2026, 11, 30));
      final operation = OpenLibri(
        today,
        candidates: justReleasedCandidates(library, stale, today: today),
      );
      expect(operation.apply(stale).justReleased, hasLength(4));
      // Meanwhile the desktop was opened on Dec 4 and its titles dismissed.
      final theirs = AppSettings(lastOpened: DateTime(2026, 12, 4));
      expect(
        [for (final i in operation.apply(theirs).justReleased) i.key],
        ['games/today'],
      );
    });

    test('an older open never moves last_opened back', () {
      final settings = AppSettings(lastOpened: DateTime(2026, 12, 5));
      expect(
        OpenLibri(DateTime(2026, 12, 3)).apply(settings).lastOpened,
        DateTime(2026, 12, 5),
      );
    });
  });

  group('leaving the list', () {
    final item = JustReleasedItem(
      id: 'games/rayman',
      shown: DateTime(2026, 12, 1),
    );
    final library = Library(
      entries: [entry('games/rayman', released: '2026-12-01')],
    );

    test('seven days after it was first shown, whichever app opens', () {
      final settings = AppSettings(
        lastOpened: DateTime(2026, 12, 1),
        justReleased: [item],
      );
      expect(open(library, settings, day: DateTime(2026, 12, 7)).justReleased, [
        item,
      ]);
      final gone = open(library, settings, day: DateTime(2026, 12, 8));
      expect(gone.justReleased, isEmpty);
      // And it does not count again: it came out before last_opened.
      expect(
        open(library, gone, day: DateTime(2026, 12, 9)).justReleased,
        isEmpty,
      );
    });

    test('started, dropped or deleted', () {
      final items = [
        item,
        JustReleasedItem(id: 'shows/dark', season: 2, shown: today),
        JustReleasedItem(id: 'shows/dark', season: 3, shown: today),
        JustReleasedItem(id: 'games/deleted', shown: today),
      ];
      final started = Library(
        entries: [
          entry(
            'games/rayman',
            released: '2026-12-01',
            status: EntryStatus.inProgress,
          ),
          entry(
            'shows/dark',
            type: MediaType.shows,
            status: EntryStatus.inProgress,
            seasons: [
              season(2, '2026-12-02', EntryStatus.inProgress),
              season(3, '2026-12-03', EntryStatus.want),
            ],
          ),
        ],
      );
      expect(noLongerWaiting(items, started), [
        'games/rayman',
        'shows/dark#2',
        'games/deleted',
      ]);
    });

    test('added to a plan; already in one when it came out is no reason', () {
      final plan = Plan(
        id: 'p',
        name: 'Winter',
        items: const [PlanItem(entry: 'games/rayman')],
      );
      final planned = library.copyWith(plans: [plan]);
      expect(noLongerWaiting([item], planned), isEmpty);
      expect(noLongerWaiting([item], planned, previous: planned), isEmpty);
      expect(noLongerWaiting([item], planned, previous: library), [
        'games/rayman',
      ]);
    });
  });

  group('a date found late', () {
    test('counts from the day it is found, within the month', () {
      final before = Library(
        entries: [
          entry('games/month', released: '2026-11'),
          entry('games/moved', released: '2026-12-20'),
          entry('games/old', released: '2026'),
          entry('games/known', released: '2026-12-01'),
          entry(
            'shows/dark',
            type: MediaType.shows,
            status: EntryStatus.done,
            source: 'tmdb:tv:1',
            seasons: [season(1, '2017-12-01', EntryStatus.done)],
          ),
        ],
      );
      // The daily check: November got its day, a date moved back, a year
      // got a day long past, and a season was added with its day behind it.
      final after = Library(
        entries: [
          entry('games/month', released: '2026-11-20'),
          entry('games/moved', released: '2026-12-02'),
          entry('games/old', released: '2026-03-01'),
          entry('games/known', released: '2026-12-01'),
          entry(
            'shows/dark',
            type: MediaType.shows,
            status: EntryStatus.done,
            source: 'tmdb:tv:1',
            seasons: [
              season(1, '2017-12-01', EntryStatus.done),
              season(2, '2026-12-03'),
            ],
          ),
        ],
      );
      // Libri was opened yesterday, after all of them came out.
      final settings = AppSettings(lastOpened: DateTime(2026, 12, 4));
      final late = lateFound(before, after, settings, today: today);
      expect(keys(late), ['games/month', 'games/moved', 'shows/dark#2']);
      // The open alone would list none of them.
      expect(open(after, settings).justReleased, isEmpty);
      final added = AddJustReleased(today, late).apply(settings);
      expect(
        [for (final i in added.justReleased) i.key],
        ['games/month', 'games/moved', 'shows/dark#2'],
      );
      expect(added.justReleased.every((i) => i.shown == today), isTrue);
      // Applied twice (the phone and the desktop both found it): once.
      expect(AddJustReleased(today, late).apply(added), added);
    });
  });

  test('the operations survive the queue', () {
    final operations = <SettingsOperation>[
      OpenLibri(
        today,
        candidates: [
          JustReleasedCandidate(
            id: 'shows/dark',
            season: 2,
            released: DateTime(2026, 12, 3),
            title: 'Dark season 2',
          ),
        ],
        gone: const ['games/x'],
      ),
      AddJustReleased(today, [
        JustReleasedCandidate(id: 'games/y', released: DateTime(2026, 12, 1)),
      ]),
      const RemoveJustReleased(['games/y'], title: 'Y'),
    ];
    final settings = AppSettings(
      lastOpened: DateTime(2026, 12, 1),
      justReleased: [
        JustReleasedItem(id: 'games/x', shown: DateTime(2026, 12, 2)),
      ],
    );
    for (final operation in operations) {
      final decoded =
          decodeOperation(encodeOperation(operation)) as SettingsOperation;
      expect(decoded.runtimeType, operation.runtimeType);
      expect(decoded.apply(settings), operation.apply(settings));
      expect(decoded.summary(settings), operation.summary(settings));
    }
    expect(
      operations[0].summary(settings),
      'List Dark season 2 as just released',
    );
    expect(OpenLibri(today).summary(settings), 'Open Libri on 2026-12-05');
    expect(
      operations[2].summary(operations[1].apply(settings)),
      'Take Y off just released',
    );
  });

  group('movies count by the date picked in Settings', () {
    // In cinemas two months ago, digital since two days; `released` holds
    // the first of the two.
    final movie = entry(
      'movies/dune',
      type: MediaType.movies,
      released: '2026-10-02',
      source: 'tmdb:movie:1',
    );
    // A movie the phone has no dates by kind for: `released` it is.
    final plain = entry(
      'movies/plain',
      type: MediaType.movies,
      released: '2026-12-04',
      source: 'tmdb:movie:2',
    );
    // A game never looks at the setting.
    final game = entry('games/out', released: '2026-12-04');
    final library = Library(entries: [movie, plain, game]);
    const dates = DeviceDates(
      movieDates: {
        'tmdb:movie:1': MovieDates(
          cinema: Released(2026, 10, 2),
          digital: Released(2026, 12, 3),
        ),
      },
    );
    List<String> counted(ReleaseDates pick, {DeviceDates d = dates}) => keys(
      justReleasedCandidates(
        library,
        AppSettings(releaseDates: pick),
        today: today,
        dates: d,
      ),
    );

    test('cinema: the cinema date, long past here', () {
      expect(counted(ReleaseDates.cinema), ['games/out', 'movies/plain']);
    });

    test('digital: the digital date where the phone has it, released '
        'otherwise', () {
      expect(counted(ReleaseDates.digital), [
        'games/out',
        'movies/dune',
        'movies/plain',
      ]);
      final c = justReleasedCandidates(
        library,
        const AppSettings(releaseDates: ReleaseDates.digital),
        today: today,
        dates: dates,
      ).firstWhere((c) => c.id == 'movies/dune');
      expect(c.released, DateTime(2026, 12, 3));
      // No dates on the phone: `released`, which is out of the month.
      expect(counted(ReleaseDates.digital, d: DeviceDates.none), [
        'games/out',
        'movies/plain',
      ]);
    });

    test('both, the default: the earlier of the two, which is released', () {
      expect(counted(ReleaseDates.both), ['games/out', 'movies/plain']);
      // Digital first, cinema later: the digital day counts.
      final streamed = Library(
        entries: [movie.copyWith(released: Released.parse('2026-12-03'))],
      );
      expect(
        keys(
          justReleasedCandidates(
            streamed,
            AppSettings.defaults,
            today: today,
            dates: const DeviceDates(
              movieDates: {
                'tmdb:movie:1': MovieDates(
                  cinema: Released(2026, 12, 18),
                  digital: Released(2026, 12, 3),
                ),
              },
            ),
          ),
        ),
        ['movies/dune'],
      );
    });

    test('a digital date the check records already past counts from the day '
        'it is found', () {
      const settings = AppSettings(releaseDates: ReleaseDates.digital);
      final late = lateFound(
        library,
        library,
        settings,
        today: today,
        datesBefore: const DeviceDates(
          movieDates: {
            'tmdb:movie:1': MovieDates(cinema: Released(2026, 10, 2)),
          },
        ),
        datesAfter: dates,
      );
      expect(keys(late), ['movies/dune']);
      // Known before the check: nothing new.
      expect(
        lateFound(library, library, settings, today: today, datesBefore: dates),
        isEmpty,
      );
    });
  });

  group('later parts of a season', () {
    Entry frieren({
      EntryStatus? third,
      EntryStatus status = EntryStatus.inProgress,
    }) => entry(
      'anime/frieren',
      type: MediaType.anime,
      kind: EntryKind.series,
      status: status,
      source: 'anilist:1',
      seasons: [
        season(1, '2023-09-29', EntryStatus.done),
        season(3, '2026-07-10', third),
      ],
    );
    const part = ComingPart(
      entryId: 'anime/frieren',
      season: 3,
      part: 2,
      released: Released(2026, 12, 3),
    );
    const dates = DeviceDates(
      parts: [
        part,
        // Not out yet, a month alone, a season the show has not, a show
        // that is gone.
        ComingPart(
          entryId: 'anime/frieren',
          season: 3,
          part: 3,
          released: Released(2026, 12, 20),
        ),
        ComingPart(
          entryId: 'anime/frieren',
          season: 3,
          part: 4,
          released: Released(2026, 11),
        ),
        ComingPart(
          entryId: 'anime/frieren',
          season: 9,
          part: 2,
          released: Released(2026, 12, 3),
        ),
        ComingPart(
          entryId: 'anime/gone',
          season: 1,
          part: 2,
          released: Released(2026, 12, 3),
        ),
      ],
    );
    final settings = AppSettings(lastOpened: DateTime(2026, 12, 1));

    test('a part counts on its day, its season under way or not; the item '
        'carries the part and its date', () {
      for (final third in [null, EntryStatus.want, EntryStatus.inProgress]) {
        final library = Library(entries: [frieren(third: third)]);
        final candidates = justReleasedCandidates(
          library,
          settings,
          today: today,
          dates: dates,
        );
        expect(keys(candidates), ['anime/frieren#3.2'], reason: '$third');
        final opened = OpenLibri(today, candidates: candidates).apply(settings);
        expect(opened.justReleased.single.toJson(), {
          'id': 'anime/frieren',
          'season': 3,
          'part': 2,
          'released': '2026-12-03',
          'shown': '2026-12-05',
        });
        expect(opened.justReleasedKnown, hasLength(1));
      }
    });

    test('not for a season finished or dropped, a show dropped or one '
        'Upcoming releases does not follow', () {
      List<String> counted(Entry show, [AppSettings? s]) => keys(
        justReleasedCandidates(
          Library(entries: [show]),
          s ?? settings,
          today: today,
          dates: dates,
        ),
      );
      expect(counted(frieren(third: EntryStatus.done)), isEmpty);
      expect(counted(frieren(third: EntryStatus.dnf)), isEmpty);
      expect(counted(frieren(status: EntryStatus.dnf)), isEmpty);
      expect(
        counted(frieren(), const AppSettings(upcomingEnabled: false)),
        isEmpty,
      );
    });

    test('it leaves when its season is finished or dropped, not when the '
        'season is started', () {
      final item = JustReleasedItem(
        id: 'anime/frieren',
        season: 3,
        part: 2,
        released: DateTime(2026, 12, 3),
        shown: today,
      );
      List<String> gone(Entry show) =>
          noLongerWaiting([item], Library(entries: [show]));
      expect(gone(frieren(third: EntryStatus.inProgress)), isEmpty);
      expect(gone(frieren(third: EntryStatus.done)), ['anime/frieren#3.2']);
      expect(gone(frieren(status: EntryStatus.dnf)), ['anime/frieren#3.2']);
      // Dismiss takes the part, not the season beside it.
      final both = AppSettings(
        justReleased: [
          item,
          JustReleasedItem(id: 'anime/frieren', season: 3, shown: today),
        ],
      );
      expect(
        [
          for (final i in const RemoveJustReleased([
            'anime/frieren#3.2',
          ]).apply(both).justReleased)
            i.key,
        ],
        ['anime/frieren#3'],
      );
    });

    test('a part recorded as out is not found late again', () {
      final library = Library(entries: [frieren()]);
      expect(
        lateFound(library, library, settings, today: today, datesBefore: dates),
        isEmpty,
      );
    });

    test('the operations keep the part through the queue', () {
      final operation = AddJustReleased(today, [
        JustReleasedCandidate(
          id: 'anime/frieren',
          season: 3,
          part: 2,
          released: DateTime(2026, 12, 3),
        ),
      ]);
      final read = decodeOperation(encodeOperation(operation));
      expect(
        (read as SettingsOperation).apply(settings).justReleased.single.key,
        'anime/frieren#3.2',
      );
    });
  });
}
