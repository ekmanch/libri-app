import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/github/github_api.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/repository/github_library_repository.dart';
import 'package:library_app/data/repository/handover.dart';
import 'package:library_app/data/repository/library_repository.dart';
import 'package:library_app/data/repository/local_library_repository.dart';
import 'package:library_app/data/settings_codec.dart';
import 'package:library_app/data/sync/notice.dart';
import 'package:library_app/data/sync/pending_queue.dart';
import 'package:library_app/data/sync/sync_meta.dart';
import 'package:library_app/data/sync/sync_status.dart';
import 'package:library_app/dev/fake_github_api.dart';

import '../../helpers/sample_library.dart';

/// No change is lost, and no file on GitHub is written over, when a file
/// cannot be read or the repository goes while a change still runs
/// (DESIGN.md section 10b).
void main() {
  late Directory dir;
  late FakeGitHubApi github;
  late Handover handover;
  late List<Notice> notices;
  const debounce = Duration(milliseconds: 20);
  const timelineOn = SetTimelineDefault(true);
  const themeOff = SetSeasonalThemeDefault(false);
  const broken = '{"version": 2}\n';
  final want = SetStatus(mummy.id, EntryStatus.want);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('libri-keeping-');
    github = FakeGitHubApi(
      files: {
        'library.json': encodeLibrary(sampleLibrary()),
        'settings.json': emptySettingsText,
      },
    );
    handover = Handover();
    notices = [];
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File file(String name) => File('${dir.path}/$name');

  GitHubLibraryRepository connected() {
    final repo = GitHubLibraryRepository(
      directory: dir,
      api: github,
      repository: 'ekmanch/library',
      path: 'library.json',
      branch: 'main',
      debounce: debounce,
      log: (_) {},
      after: handover.settled,
      onNotice: notices.add,
    )..handover = handover;
    handover.take(repo);
    return repo;
  }

  LocalLibraryRepository kept() {
    final repo = LocalLibraryRepository(
      file('library.json'),
      seed: () async => encodeLibrary(const Library()),
      settingsFile: file('settings.json'),
      matchesFile: file('matches.json'),
      pending: PendingQueue(file('pending.json')),
      meta: SyncMetaStore(file('sync.json')),
      after: handover.settled,
      onAside: (aside) => notices.add(Notice.aside(aside, keptLocally: true)),
    )..handover = handover;
    handover.take(repo);
    return repo;
  }

  Future<void> settle(GitHubLibraryRepository repo) async {
    await Future<void>.delayed(debounce * 2);
    await repo.flush();
  }

  Library saved() => decodeLibrary(github.text('library.json')!);
  AppSettings savedSettings() => decodeSettings(github.text('settings.json')!);

  group('a settings.json on GitHub that cannot be read', () {
    test('is left as it is while the library syncs, and its changes wait '
        'until it can', () async {
      final repo = connected();
      await repo.load();
      await repo.flush();
      github.setFile('settings.json', broken);
      await repo.applySettings(timelineOn);
      await repo.apply(want);
      await settle(repo);

      expect(github.text('settings.json'), broken);
      expect(saved().entryById(mummy.id)!.status, EntryStatus.want);
      expect(repo.status.phase, SyncPhase.failed);
      expect(repo.status.unreadableFile, 'settings.json');
      expect(repo.status.unreadable, contains('version 2'));
      expect(repo.status.pendingCount, 1);
      expect((await repo.loadSettings()).timelineDefault, isTrue);

      github.setFile('settings.json', '{"version": 1, "newer": 1}\n');
      await repo.syncNow();
      await repo.flush();
      expect(repo.status.phase, SyncPhase.idle);
      expect(repo.status.unreadableFile, isNull);
      expect(repo.status.pendingCount, 0);
      expect(savedSettings().timelineDefault, isTrue);
      expect(github.text('settings.json'), contains('"newer"'));
      repo.dispose();
    });

    test('is not written over by either answer to a conflict', () async {
      for (final keepMine in [true, false]) {
        final repo = connected();
        await repo.load();
        await repo.flush();
        github.failure = GitHubFailure.offline;
        await repo.applySettings(keepMine ? timelineOn : themeOff);
        await repo.apply(SetRating(mummy.id, keepMine ? 3 : 4));
        await settle(repo);
        github
          ..failure = null
          ..setFile('settings.json', broken)
          ..setFile(
            'library.json',
            encodeLibrary(SetRating(dirt.id, keepMine ? 5 : 6).apply(saved())),
          );
        await repo.syncNow();
        expect(repo.status.phase, SyncPhase.conflict);
        await repo.resolveConflict(keepMine: keepMine);
        await repo.flush();
        expect(github.text('settings.json'), broken);
        expect(repo.status.phase, SyncPhase.failed);
        expect(repo.status.unreadableFile, 'settings.json');
        expect(repo.status.pendingCount, keepMine ? 1 : 2);
        repo.dispose();
        await repo.settled;
      }
    });
  });

  group('a file here that cannot be read', () {
    test('never puts the defaults over GitHub\'s, also when the start is '
        'offline', () async {
      github.setFile(
        'settings.json',
        encodeSettings(const AppSettings(timelineDefault: true)),
      );
      final first = connected();
      await first.load();
      await first.flush();
      github.failure = GitHubFailure.offline;
      await first.applySettings(themeOff);
      await settle(first);
      first.dispose();
      file('settings.json').writeAsStringSync('{ not json');

      final repo = connected();
      await repo.load();
      await repo.flush();
      expect(notices.single.title, "settings.json here can't be read");
      expect(notices.single.text, contains('.unreadable'));
      final aside = dir.listSync().whereType<File>().singleWhere(
        (f) => f.path.endsWith('.unreadable'),
      );
      expect(aside.readAsStringSync(), '{ not json');
      expect((await repo.loadSettings()).seasonalThemeDefault, isFalse);

      github.failure = null;
      await repo.syncNow();
      await repo.flush();
      expect(savedSettings().timelineDefault, isTrue);
      expect(savedSettings().seasonalThemeDefault, isFalse);
      expect(repo.status.phase, SyncPhase.idle);
      repo.dispose();
    });

    test('keeps what is queued when GitHub\'s copy comes at once', () async {
      final first = connected();
      await first.load();
      await first.flush();
      github.failure = GitHubFailure.offline;
      await first.applySettings(themeOff);
      await first.apply(want);
      await settle(first);
      first.dispose();
      github.failure = null;
      file('settings.json').writeAsStringSync('[]');
      file('library.json').writeAsStringSync('[]');

      final repo = connected();
      await repo.load();
      await settle(repo);
      expect(notices.map((n) => n.title), [
        "library.json here can't be read",
        "settings.json here can't be read",
      ]);
      expect(savedSettings().seasonalThemeDefault, isFalse);
      expect(saved().entryById(mummy.id)!.status, EntryStatus.want);
      expect(saved().entries, hasLength(sampleLibrary().entries.length));
      repo.dispose();
    });

    test('with the library kept on the phone, a reconnect takes GitHub\'s '
        'copies', () async {
      github.setFile(
        'settings.json',
        encodeSettings(const AppSettings(timelineDefault: true)),
      );
      final first = connected();
      await first.load();
      await first.flush();
      await first.discard(keepLibrary: true);
      first.dispose();
      file('settings.json').writeAsStringSync('[]');
      file('library.json').writeAsStringSync('[]');

      final local = kept();
      expect((await local.load()).entries, isEmpty);
      expect(await local.loadSettings(), AppSettings.defaults);
      await local.applySettings(themeOff);
      await local.flush();
      expect(notices, hasLength(2));
      local.dispose();

      final again = connected();
      await again.load();
      await settle(again);
      expect(saved(), sampleLibrary());
      expect(await again.load(), sampleLibrary());
      expect(savedSettings().timelineDefault, isTrue);
      expect(savedSettings().seasonalThemeDefault, isFalse);
      again.dispose();
    });
  });

  group('a disconnect that keeps the library', () {
    test('keeps the queued changes to the settings, and those made after, '
        'for the reconnect', () async {
      final first = connected();
      await first.load();
      await first.flush();
      github.failure = GitHubFailure.offline;
      await first.applySettings(timelineOn);
      await first.applyMatches(DeclineMatch(dirt.id, 'deezer:album:1'));
      await first.apply(want);
      await first.discard(keepLibrary: true);
      first.dispose();
      final queue = jsonDecode(file('pending.json').readAsStringSync());
      expect(
        [for (final o in queue['operations'] as List) (o as Map)['op']],
        ['settings.setTimelineDefault', 'matches.decline'],
      );

      final local = kept();
      expect((await local.loadSettings()).timelineDefault, isTrue);
      await local.applySettings(themeOff);
      await local.apply(SetRating(mummy.id, 3));
      await local.flush();
      local.dispose();

      // The desktop changed a setting meanwhile: no question is asked.
      github
        ..failure = null
        ..setFile('settings.json', '{"version": 1, "newer": 1}\n');
      final again = connected();
      await again.load();
      await settle(again);
      expect(again.status.phase, SyncPhase.idle);
      expect(again.status.pendingCount, 0);
      expect(savedSettings().timelineDefault, isTrue);
      expect(savedSettings().seasonalThemeDefault, isFalse);
      expect(github.text('settings.json'), contains('"newer"'));
      expect(github.text('matches.json'), contains('deezer:album:1'));
      expect(saved().entryById(mummy.id)!.status, EntryStatus.want);
      expect(saved().entryById(mummy.id)!.rating, 3);
      again.dispose();
    });

    test('takes a change that was still running', () async {
      final first = connected();
      await first.load();
      await first.flush();
      github.failure = GitHubFailure.offline;
      // Under way when the disconnect starts, and one that comes after it.
      final running = [first.applySettings(timelineOn), first.apply(want)];
      final discarding = first.discard(keepLibrary: true);
      final late = [
        first.applySettings(themeOff),
        first.apply(SetRating(mummy.id, 3)),
        first.applyMatches(DeclineMatch(dirt.id, 'deezer:album:1')),
      ];
      await discarding;
      first.dispose();
      final local = kept();
      await Future.wait([...running, ...late]);
      // And a check that held on to the old repository all along.
      await first.applySettings(const SetDefaultPlatform('Switch'));
      await local.flush();
      final settings = await local.loadSettings();
      expect(settings.timelineDefault, isTrue);
      expect(settings.seasonalThemeDefault, isFalse);
      final entry = (await local.load()).entryById(mummy.id)!;
      expect((entry.status, entry.rating), (EntryStatus.want, 3));

      // Back to GitHub, with a change still on the local one.
      github.failure = null;
      local.dispose();
      final again = connected();
      await local.apply(SetRating(dirt.id, 2));
      await again.load();
      await settle(again);
      expect(savedSettings().timelineDefault, isTrue);
      expect(savedSettings().seasonalThemeDefault, isFalse);
      expect(github.text('settings.json'), contains('Switch'));
      expect(github.text('matches.json'), contains('deezer:album:1'));
      expect(saved().entryById(mummy.id)!.rating, 3);
      expect(saved().entryById(dirt.id)!.rating, 2);
      again.dispose();
    });
  });

  test('a deleted library takes a late change with it', () async {
    final repo = connected();
    await repo.load();
    await repo.flush();
    final discarding = repo.discard();
    final late = [repo.applySettings(timelineOn), repo.apply(want)];
    await discarding;
    await Future.wait<Object>(late);
    repo.dispose();
    await Future<void>.delayed(debounce * 2);
    expect(dir.listSync(), isEmpty);
    expect(github.putCount, 0);
  });

  test('without a base the queue goes on GitHub\'s copy, and what is lost '
      'is told', () async {
    final first = connected();
    await first.load();
    await first.flush();
    github.failure = GitHubFailure.offline;
    final added = dirt.copyWith(
      id: 'movies/dune-2021',
      title: 'Dune',
      creator: 'Somebody',
      source: null,
    );
    await first.apply(AddEntry(added));
    await first.applySettings(SetHiddenReleased(added.id, title: 'Dune'));
    await first.apply(want);
    await settle(first);
    first.dispose();
    await first.settled;
    file('sync.json').deleteSync();
    github
      ..failure = null
      ..setFile(
        'library.json',
        encodeLibrary(
          sampleLibrary().copyWith(
            entries: [
              dirt,
              added.copyWith(creator: 'Another'),
            ],
          ),
        ),
      );
    final repo = connected();
    await repo.load();
    await settle(repo);
    expect(saved().entries.map((e) => e.id), [
      dirt.id,
      'movies/dune-2021',
      'movies/dune-2021-2',
    ]);
    expect(savedSettings().hiddenReleased, {'movies/dune-2021-2'});
    expect(notices.single.title, 'A change was not saved');
    expect(notices.single.rows.single.$1, 'Mark The Mummy as want');
    repo.dispose();
  });

  test('the handover waits for the next repository', () async {
    final old = connected();
    final next = handover.after(old);
    LibraryRepository? came;
    unawaited(next.then((repository) => came = repository));
    await pumpEventQueue();
    expect(came, isNull);
    final local = kept();
    expect(await next, same(local));
    expect(await local.loadMatches(), OnlineMatches.none);
    old.dispose();
    local.dispose();
  });
}
