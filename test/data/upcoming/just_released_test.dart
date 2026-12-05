import 'package:flutter_test/flutter_test.dart';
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
}
