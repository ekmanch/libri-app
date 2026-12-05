import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/movie_dates.dart';
import 'package:library_app/data/lookup/season_parts.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/just_released.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/release_dates.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/storage/json_file.dart';
import 'package:library_app/data/upcoming/just_released.dart';
import 'package:library_app/features/upcoming/just_released_state.dart';
import 'package:library_app/features/upcoming/release_job.dart';
import 'package:library_app/features/upcoming/release_notifications.dart';

Entry _entry(
  String id,
  String title,
  MediaType type, {
  String? released,
  EntryStatus status = EntryStatus.want,
  EntryKind? kind,
  List<Season>? seasons,
  String? source,
}) => Entry(
  id: id,
  type: type,
  title: title,
  released: released == null ? null : Released.parse(released),
  status: status,
  added: DateTime(2026, 1, 1),
  kind: kind,
  seasons: seasons,
  source: source,
);

void main() {
  final today = DateTime(2026, 12, 5);
  final rayman = _entry(
    'games/rayman',
    'Rayman Legends Retold',
    MediaType.games,
    released: '2026-12-05',
  );
  final frieren = _entry(
    'anime/frieren',
    'Frieren',
    MediaType.anime,
    kind: EntryKind.series,
    status: EntryStatus.inProgress,
    source: 'anilist:1',
    seasons: [
      Season(
        season: 1,
        released: Released.parse('2023-09-29'),
        status: EntryStatus.done,
      ),
      Season(season: 2, released: Released.parse('2026-12-05')),
    ],
  );

  group('what a notification says', () {
    test('one title: its name, its type, Open and the action that fits', () {
      final notice = ReleaseNotice.of([ReleasedTitle(rayman)]);
      expect(notice.title, 'Rayman Legends Retold is out');
      expect(notice.body, 'Game · from your Coming soon list');
      expect(notice.actions, [('open', 'Open'), ('start', 'Start playing')]);
      expect(notice.tap, const ReleaseTap(entryId: 'games/rayman'));
      expect(notice.id, isNot(ReleaseNotice.groupId));
    });

    test('a new season: Start watching, which sets that season', () {
      final notice = ReleaseNotice.of([ReleasedTitle(frieren, season: 2)]);
      expect(notice.title, 'Frieren · Season 2 is out');
      expect(notice.body, 'Anime · new season · from your Coming soon list');
      expect(notice.actions.last, ('start', 'Start watching'));
      expect(notice.tap, const ReleaseTap(entryId: 'anime/frieren', season: 2));
      final operation = releaseActionOperation(frieren, season: 2);
      expect(
        operation
            .apply(Library(entries: [frieren]))
            .entryById(frieren.id)!
            .seasons!
            .last
            .status,
        EntryStatus.inProgress,
      );
    });

    test('a later part: its season and part, Start watching', () {
      final notice = ReleaseNotice.of([
        ReleasedTitle(frieren, season: 2, part: 2),
      ]);
      expect(notice.title, 'Frieren · Season 2, Part 2 is out');
      expect(notice.body, 'Anime · new part · from your Coming soon list');
      expect(notice.actions.last, ('start', 'Start watching'));
      const tap = ReleaseTap(entryId: 'anime/frieren', season: 2, part: 2);
      expect(notice.tap, tap);
      expect(ReleaseTap.parse(tap.payload), tap);
      // Not the season's notification.
      expect(
        notice.id,
        isNot(ReleaseNotice.of([ReleasedTitle(frieren, season: 2)]).id),
      );
    });

    test('the action by type, with no pronouns', () {
      String label(MediaType type, {EntryKind? kind}) =>
          releaseAction(_entry('x/y', 'Y', type, kind: kind)).label;
      EntryStatus status(MediaType type, {EntryKind? kind}) =>
          releaseAction(_entry('x/y', 'Y', type, kind: kind)).status;
      expect(label(MediaType.books), 'Start reading');
      expect(label(MediaType.games), 'Start playing');
      expect(label(MediaType.shows), 'Start watching');
      expect(label(MediaType.anime, kind: EntryKind.series), 'Start watching');
      expect(label(MediaType.movies), 'Watched');
      expect(label(MediaType.anime, kind: EntryKind.movie), 'Watched');
      expect(label(MediaType.music, kind: EntryKind.album), 'Listened');
      expect(label(MediaType.music, kind: EntryKind.song), 'Listened');
      expect(status(MediaType.books), EntryStatus.inProgress);
      expect(status(MediaType.movies), EntryStatus.done);
      expect(status(MediaType.music, kind: EntryKind.album), EntryStatus.done);
    });

    test('two or more on one day: the count, the titles, See them', () {
      final notice = ReleaseNotice.of([
        ReleasedTitle(frieren, season: 2),
        ReleasedTitle(rayman),
      ]);
      expect(notice.id, ReleaseNotice.groupId);
      expect(notice.title, '2 out today');
      expect(notice.body, 'Frieren · Season 2, Rayman Legends Retold');
      expect(notice.lines, ['Frieren · Season 2', 'Rayman Legends Retold']);
      expect(notice.actions, [('open', 'See them')]);
      // No entry: Home, with the popover down.
      expect(notice.tap.entryId, isNull);
    });

    test('a tap carries what to open, and Start only from its button', () {
      const tap = ReleaseTap(entryId: 'anime/frieren', season: 2);
      expect(ReleaseTap.parse(tap.payload), tap);
      expect(ReleaseTap.parse(tap.payload, actionId: 'open'), tap);
      expect(
        ReleaseTap.parse(tap.payload, actionId: 'start'),
        const ReleaseTap(entryId: 'anime/frieren', season: 2, start: true),
      );
      expect(ReleaseTap.parse(const ReleaseTap().payload), const ReleaseTap());
      expect(ReleaseTap.parse('not json'), isNull);
      expect(ReleaseTap.parse(null), isNull);
    });
  });

  group('what is told', () {
    final library = Library(
      entries: [
        rayman,
        frieren,
        _entry(
          'games/out',
          'Yesterday',
          MediaType.games,
          released: '2026-12-04',
        ),
        _entry(
          'games/soon',
          'Tomorrow',
          MediaType.games,
          released: '2026-12-06',
        ),
        _entry('games/month', 'Month', MediaType.games, released: '2026-12'),
      ],
    );

    test('what comes out today, and nothing twice', () {
      var notified = NotifiedRecord({});
      final titles = titlesToNotify(
        library,
        AppSettings.defaults,
        notified: notified,
        today: today,
      );
      expect(
        [for (final t in titles) t.key],
        ['anime/frieren#2', 'games/rayman'],
      );
      notified = notified.told([for (final t in titles) t.key], today);
      expect(
        titlesToNotify(
          library,
          AppSettings.defaults,
          notified: notified,
          today: today,
        ),
        isEmpty,
      );
      // The record survives the file, and forgets after two months.
      final read = NotifiedRecord.fromJson(notified.toJson());
      expect(read.has('games/rayman'), isTrue);
      expect(
        read.told(const [], DateTime(2027, 3, 1)).has('games/rayman'),
        isFalse,
      );
    });

    group('a movie, by the date picked in Settings', () {
      // In cinemas today, digital on Dec 20; another the other way round.
      final cinemaToday = _entry(
        'movies/cinema',
        'In Cinemas Today',
        MediaType.movies,
        released: '2026-12-05',
        source: 'tmdb:movie:1',
      );
      final digitalToday = _entry(
        'movies/digital',
        'Digital Today',
        MediaType.movies,
        released: '2026-10-02',
        source: 'tmdb:movie:2',
      );
      // No dates by kind on the phone: `released`.
      final plain = _entry(
        'movies/plain',
        'Plain',
        MediaType.movies,
        released: '2026-12-05',
        source: 'tmdb:movie:3',
      );
      const dates = DeviceDates(
        movieDates: {
          'tmdb:movie:1': MovieDates(
            cinema: Released(2026, 12, 5),
            digital: Released(2026, 12, 20),
          ),
          'tmdb:movie:2': MovieDates(
            cinema: Released(2026, 10, 2),
            digital: Released(2026, 12, 5),
          ),
        },
      );
      final movies = Library(entries: [cinemaToday, digitalToday, plain]);
      List<String> told(ReleaseDates pick) => [
        for (final t in titlesToNotify(
          movies,
          AppSettings(releaseDates: pick),
          notified: NotifiedRecord({}),
          today: today,
          dates: dates,
        ))
          t.entry.id,
      ];

      test('cinema', () {
        expect(told(ReleaseDates.cinema), ['movies/cinema', 'movies/plain']);
      });

      test('digital, falling back to released', () {
        expect(told(ReleaseDates.digital), ['movies/digital', 'movies/plain']);
      });

      test('both: the earlier of the two', () {
        expect(told(ReleaseDates.both), ['movies/cinema', 'movies/plain']);
      });

      test('the permission counts a digital date ahead', () {
        final later = Library(entries: [digitalToday]);
        expect(
          couldNotify(
            later,
            const AppSettings(releaseDates: ReleaseDates.digital),
            today,
            dates,
          ),
          isTrue,
        );
        expect(couldNotify(later, AppSettings.defaults, today, dates), isFalse);
      });
    });

    test('a later part of a season, on its day', () {
      const dates = DeviceDates(
        parts: [
          ComingPart(
            entryId: 'anime/frieren',
            season: 2,
            part: 2,
            released: Released(2026, 12, 5),
          ),
        ],
      );
      expect(
        [
          for (final t in titlesToNotify(
            Library(entries: [frieren]),
            AppSettings.defaults,
            notified: NotifiedRecord({}),
            today: today,
            dates: dates,
          ))
            t.key,
        ],
        ['anime/frieren#2', 'anime/frieren#2.2'],
      );
    });

    test('not what was dismissed in Libri earlier today', () {
      final settings = AppSettings(
        lastOpened: today,
        justReleased: [
          JustReleasedItem(id: 'anime/frieren', season: 2, shown: today),
        ],
      );
      expect(
        [
          for (final t in titlesToNotify(
            library,
            settings,
            notified: NotifiedRecord({}),
            today: today,
          ))
            t.key,
        ],
        ['anime/frieren#2'],
      );
    });

    test('the permission is needed once something wanted has a day ahead', () {
      expect(couldNotify(library, AppSettings.defaults, today), isTrue);
      expect(
        couldNotify(
          Library(
            entries: [
              _entry(
                'games/month',
                'Month',
                MediaType.games,
                released: '2027-03',
              ),
              _entry(
                'games/past',
                'Past',
                MediaType.games,
                released: '2026-12-01',
              ),
              _entry(
                'games/done',
                'Done',
                MediaType.games,
                released: '2027-01-01',
                status: EntryStatus.done,
              ),
            ],
          ),
          AppSettings.defaults,
          today,
        ),
        isFalse,
      );
    });

    test('the job first runs at the next 9:00', () {
      expect(
        untilNextNine(DateTime(2026, 12, 5, 7, 30)),
        const Duration(hours: 1, minutes: 30),
      );
      expect(
        untilNextNine(DateTime(2026, 12, 5, 9)),
        const Duration(hours: 24),
      );
      expect(
        untilNextNine(DateTime(2026, 12, 5, 21)),
        const Duration(hours: 12),
      );
    });
  });

  group('the background job', () {
    late Directory dir;
    late JsonFile found;
    late JsonFile notified;
    late List<ReleaseNotice> shown;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('libri-job-');
      found = JsonFile(File('${dir.path}/background_found.json'));
      notified = JsonFile(File('${dir.path}/notified.json'));
      shown = [];
    });
    tearDown(() => dir.deleteSync(recursive: true));

    final month = _entry(
      'games/month',
      'Month',
      MediaType.games,
      released: '2026-12',
    );
    final local = Library(entries: [month]);
    // GitHub has a title the phone has not pulled yet.
    final remote = Library(entries: [month, rayman]);

    ReleaseJob job({
      bool remoteFails = false,
      bool wifiOnly = false,
      bool mobile = false,
      List<LibraryOperation> checks = const [],
      List<String>? calls,
      Future<DeviceDates> Function()? readDates,
    }) => ReleaseJob(
      readDates: readDates,
      readLocal: () async {
        calls?.add('local');
        return (library: local, settings: AppSettings.defaults);
      },
      readRemote: () async {
        calls?.add('remote');
        if (remoteFails) throw const SocketException('offline');
        return (library: remote, settings: AppSettings.defaults);
      },
      onMobileData: () async => mobile,
      wifiOnly: wifiOnly,
      runChecks: (library, settings) async {
        calls?.add('checks');
        return checks;
      },
      foundFile: found,
      notifiedFile: notified,
      show: (notice) async => shown.add(notice),
      now: () => DateTime(2026, 12, 5, 9, 4),
    );

    test('reads GitHub, tells about what is out today, once', () async {
      final calls = <String>[];
      final told = await job(calls: calls).run();
      expect(calls, ['remote', 'checks']);
      expect([for (final t in told) t.key], ['games/rayman']);
      expect(shown.single.title, 'Rayman Legends Retold is out');
      // Nothing needed writing.
      expect(await found.read(), isNull);
      // The next run, the same day or later: not again.
      expect(await job().run(), isEmpty);
      expect(shown, hasLength(1));
    });

    test('a movie is told on its digital day with Digital picked, by the '
        'dates the check has just recorded', () async {
      final movie = _entry(
        'movies/dune',
        'Dune: Part Three',
        MediaType.movies,
        released: '2026-10-02',
        source: 'tmdb:movie:1',
      );
      var checked = false;
      final told = await ReleaseJob(
        readLocal: () async => null,
        readRemote: () async => (
          library: Library(entries: [movie]),
          settings: const AppSettings(releaseDates: ReleaseDates.digital),
        ),
        onMobileData: () async => false,
        wifiOnly: false,
        runChecks: (library, settings) async {
          checked = true;
          return const [];
        },
        // The digital date arrives with this run's check.
        readDates: () async => DeviceDates(
          movieDates: {
            'tmdb:movie:1': MovieDates(
              cinema: const Released(2026, 10, 2),
              digital: checked ? const Released(2026, 12, 5) : null,
            ),
          },
        ),
        foundFile: found,
        notifiedFile: notified,
        show: (notice) async => shown.add(notice),
        now: () => DateTime(2026, 12, 5, 9, 4),
      ).run();
      expect([for (final t in told) t.key], ['movies/dune']);
      expect(shown.single.title, 'Dune: Part Three is out');
      expect(shown.single.actions.last, ('start', 'Watched'));
    });

    test('GitHub out of reach: the copy on the phone', () async {
      final calls = <String>[];
      expect(await job(remoteFails: true, calls: calls).run(), isEmpty);
      expect(calls, ['remote', 'local', 'checks']);
      expect(shown, isEmpty);
    });

    test(
      'Only on Wi-Fi on mobile data: no network, the copy on the phone',
      () async {
        final calls = <String>[];
        await job(wifiOnly: true, mobile: true, calls: calls).run();
        expect(calls, ['local']);
        // On Wi-Fi the switch changes nothing.
        calls.clear();
        await job(wifiOnly: true, calls: calls).run();
        expect(calls, ['remote', 'checks']);
      },
    );

    test('a date the check finds is kept for the next open, with the title '
        'it makes just released, and never pushed', () async {
      // The check gives December its day: yesterday, already past.
      final checks = [SetReleased('games/month', Released.parse('2026-12-04'))];
      await job(checks: checks).run();
      final kept = (await found.read())!['operations'] as List;
      final operations = [
        for (final o in kept) decodeOperation(o as Map<String, Object?>),
      ];
      expect(operations, hasLength(2));
      expect(operations[0], isA<SetReleased>());
      final add = operations[1] as AddJustReleased;
      expect([for (final c in add.candidates) c.key], ['games/month']);
      // Told about today's title only: Month came out yesterday.
      expect(shown.single.title, 'Rayman Legends Retold is out');

      // The next run starts from what was kept and finds nothing new.
      await job(checks: checks).run();
      expect(((await found.read())!['operations'] as List), hasLength(2));
    });

    test('a date found to be today is told the same run', () async {
      final told = await job(
        checks: [SetReleased('games/month', Released.parse('2026-12-05'))],
      ).run();
      expect([for (final t in told) t.key], ['games/month', 'games/rayman']);
      expect(shown.single.title, '2 out today');
      expect(shown.single.actions, [('open', 'See them')]);
    });
  });
}
