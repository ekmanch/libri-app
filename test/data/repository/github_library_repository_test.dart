import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/github/github_api.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/matches_codec.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/repository/github_library_repository.dart';
import 'package:library_app/data/repository/local_library_repository.dart';
import 'package:library_app/data/settings_codec.dart';
import 'package:library_app/data/sync/sync_meta.dart';
import 'package:library_app/data/sync/sync_status.dart';
import 'package:library_app/dev/fake_github_api.dart';

import '../../helpers/sample_library.dart';

void main() {
  late Directory dir;
  late FakeGitHubApi github;
  final seedText = encodeLibrary(sampleLibrary());
  const debounce = Duration(milliseconds: 20);
  final logged = <String>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('libri-github-');
    github = FakeGitHubApi(files: {'library.json': seedText});
    logged.clear();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  GitHubLibraryRepository repository({
    String name = 'ekmanch/library',
    String path = 'library.json',
  }) => GitHubLibraryRepository(
    directory: dir,
    api: github,
    repository: name,
    path: path,
    branch: 'main',
    debounce: debounce,
    log: logged.add,
  );

  /// GitHub's file as someone else would leave it: Dirt rated 5.
  final ratedElsewhere = encodeLibrary(
    sampleLibrary().copyWith(entries: [mummy, dirt.copyWith(rating: 5)]),
  );

  /// Lets the debounce fire and every sync finish.
  Future<void> settle(GitHubLibraryRepository repo) async {
    await Future<void>.delayed(debounce * 2);
    await repo.flush();
  }

  String pendingFile() => File('${dir.path}/pending.json').readAsStringSync();

  test('a new install downloads the file and checks once', () async {
    final repo = repository();
    expect(await repo.load(), sampleLibrary());
    await repo.flush();
    expect(File('${dir.path}/library.json').readAsStringSync(), seedText);
    expect(File('${dir.path}/sync.json').existsSync(), isTrue);
    expect(github.requests, [
      'GET library.json',
      'GET settings.json', // Not there: the defaults, with no file created.
      'GET matches.json', // Nor this one: nothing declined.
      startsWith('GET library.json "'), // Conditional: answered 304.
      'GET settings.json', // A missing file has no ETag to ask with.
      'GET matches.json',
    ]);
    expect(repo.status.phase, SyncPhase.idle);
    expect(repo.status.lastSynced, isNotNull);
    expect(repo.status.pendingCount, 0);
    repo.dispose();
  });

  test('watching alone loads the queue and checks, like the UI', () async {
    final repo = repository();
    final emitted = <Object>[];
    final sub = repo.watch().listen(emitted.add);
    // Nothing to await: the files it reads take real time. The last request
    // is the check's: the download alone sets `lastChecked` already.
    for (var i = 0; i < 1000 && github.requests.length < 6; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await repo.flush();
    await sub.cancel();
    expect(emitted, [sampleLibrary()]);
    // The download and the check, each with the two files beside it.
    expect(
      github.requests.where((r) => r.startsWith('GET library.json')),
      hasLength(2),
    );
    expect(github.requests, hasLength(6));
    expect(repo.status.lastChecked, isNotNull);
    repo.dispose();
  });

  test('watching the settings on a new install fetches the library first, '
      'so their base is kept', () async {
    final repo = repository();
    final sub = repo.watchSettings().listen((_) {});
    await repo.load();
    await repo.loadSettings();
    await pumpEventQueue();
    await repo.flush();
    await sub.cancel();
    expect(github.requests.take(2), ['GET library.json', 'GET settings.json']);
    final meta = await SyncMetaStore(File('${dir.path}/sync.json')).load();
    expect(meta!.settings, isNotNull);
    repo.dispose();
  });

  test('a restart shows the cache and only checks', () async {
    final first = repository();
    await first.load();
    await first.flush();
    first.dispose();
    github.requests.clear();

    final second = repository();
    expect(await second.load(), sampleLibrary());
    await second.flush();
    expect(github.requests, [
      startsWith('GET library.json "'),
      'GET settings.json',
      'GET matches.json',
    ]);
    second.dispose();
  });

  test('edits made within the debounce go out as one commit', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    final statuses = <SyncPhase>[];
    final sub = repo.statusChanges.listen((s) => statuses.add(s.phase));

    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await repo.apply(SetRating(mummy.id, 3));
    await repo.apply(SetPlanStarted(halloweenPlan.id, true));
    expect(repo.status.pendingCount, 3);
    expect(github.putCount, 0, reason: 'nothing goes out before the pause');
    await settle(repo);
    await sub.cancel();

    expect(github.putCount, 1);
    final library = await repo.load();
    expect(github.text('library.json'), encodeLibrary(library));
    expect(
      github.commits('library.json', branch: 'main'),
      completion([
        isA<CommitInfo>().having(
          (c) => c.message,
          'message',
          'Mark The Mummy as want and 2 other changes\n\n'
              '- Mark The Mummy as want\n'
              '- Rate The Mummy 3 of 10\n'
              '- Start Halloween 2026',
        ),
        isA<CommitInfo>(),
      ]),
    );
    expect(repo.status.pendingCount, 0);
    expect(repo.status.phase, SyncPhase.idle);
    expect(statuses, contains(SyncPhase.saving));
    expect(pendingFile(), contains('"operations": []'));
    repo.dispose();
  });

  test('one edit is committed with its summary', () async {
    final repo = repository();
    await repo.load();
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await settle(repo);
    final commits = await github.commits('library.json', branch: 'main');
    expect(commits.first.message, 'Mark The Mummy as want');
    repo.dispose();
  });

  test('a file changed only on GitHub is pulled', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    final emitted = <Object>[];
    final sub = repo.watch().skip(1).listen(emitted.add);
    await pumpEventQueue();

    // Someone rates Dirt on another device.
    github.setFile('library.json', ratedElsewhere);
    await repo.checkForChanges();
    await sub.cancel();

    final pulled = decodeLibrary(ratedElsewhere);
    expect(await repo.load(), pulled);
    expect(emitted.last, pulled);
    expect(github.putCount, 0);
    expect(repo.status.phase, SyncPhase.idle);
    expect(repo.status.lastSynced, isNotNull);
    repo.dispose();
  });

  test('changed on both sides, the sync stops at a conflict', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    github.setFile('library.json', ratedElsewhere);
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await settle(repo);

    expect(repo.status.phase, SyncPhase.conflict);
    expect(repo.status.pendingCount, 1);
    // Nothing moved: GitHub keeps its file, the phone keeps its edit.
    expect(github.putCount, 0);
    expect(github.text('library.json'), ratedElsewhere);
    final mine = await repo.load();
    expect(mine.entryById(mummy.id)!.status, EntryStatus.want);
    expect(mine.entryById(dirt.id)!.rating, isNot(5));
    expect(logged, contains(contains('waiting for a choice')));

    // Another check changes nothing either.
    await repo.checkForChanges();
    expect(repo.status.phase, SyncPhase.conflict);
    expect(github.putCount, 0);
    repo.dispose();
  });

  test(
    'a save refused for a stale sha is checked, not retried blindly',
    () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      await repo.apply(SetStatus(mummy.id, EntryStatus.want));
      // GitHub refuses the sha, yet the file turns out unchanged (a
      // spurious 409): no conflict, and the queue waits for the next round.
      github.failNextPut = GitHubFailure.conflict;
      await settle(repo);
      expect(github.putCount, 1);
      expect(repo.status.phase, SyncPhase.idle);
      expect(repo.status.pendingCount, 1);
      expect(logged, contains(contains('changed under the save')));

      await repo.syncNow();
      expect(github.putCount, 2);
      expect(repo.status.pendingCount, 0);
      expect(
        decodeLibrary(github.text('library.json')!).entryById(mummy.id)!.status,
        EntryStatus.want,
      );
      repo.dispose();
    },
  );

  test('"Keep mine" writes the phone\'s copy over GitHub\'s', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    github.setFile('library.json', ratedElsewhere);
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await settle(repo);
    expect(repo.status.phase, SyncPhase.conflict);

    await repo.resolveConflict(keepMine: true);
    expect(repo.status.phase, SyncPhase.idle);
    expect(repo.status.pendingCount, 0);
    expect(github.putCount, 1);
    final saved = decodeLibrary(github.text('library.json')!);
    expect(saved, await repo.load());
    expect(saved.entryById(mummy.id)!.status, EntryStatus.want);
    expect(saved.entryById(dirt.id)!.rating, isNot(5));
    final commits = await github.commits(
      'library.json',
      branch: 'main',
      limit: 1,
    );
    expect(commits.single.message, startsWith("Keep this phone's copy"));
    expect(commits.single.message, contains('Mark The Mummy as want'));
    // Back in step: the next check is quiet.
    await repo.checkForChanges();
    expect(repo.status.phase, SyncPhase.idle);
    expect(github.putCount, 1);
    repo.dispose();
  });

  test('"Keep GitHub\'s" takes its file and drops the queue', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    github.setFile('library.json', ratedElsewhere);
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await settle(repo);
    expect(repo.status.phase, SyncPhase.conflict);

    await repo.resolveConflict(keepMine: false);
    expect(repo.status.phase, SyncPhase.idle);
    expect(repo.status.pendingCount, 0);
    expect(github.putCount, 0);
    expect(await repo.load(), decodeLibrary(ratedElsewhere));
    expect(pendingFile(), isNot(contains('Mark The Mummy')));
    repo.dispose();
  });

  test('a split found from the seasons\' shape is queued with the next '
      'change to its entry, as a change of its own', () async {
    final show = Entry(
      id: 'shows/old',
      type: MediaType.shows,
      title: 'Old',
      status: EntryStatus.done,
      added: DateTime(2026, 1, 1),
      source: 'tmdb:tv:1',
      seasons: const [
        Season(season: 1, released: Released(2022), status: EntryStatus.done),
      ],
    );
    final library = sampleLibrary();
    github = FakeGitHubApi(
      files: {
        'library.json': encodeLibrary(
          library.copyWith(entries: [...library.entries, show]),
        ),
      },
    );
    final repo = repository()..findSplit = (entry) async => 'tmdb:seasons';
    await repo.load();
    await repo.flush();
    github.failure = GitHubFailure.offline;
    // Another entry's change writes nothing for the show.
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    expect(repo.status.pendingCount, 1);
    final after = await repo.apply(SetRating(show.id, 8));
    expect(after.entryById(show.id)!.seasonsFrom, 'tmdb:seasons');
    expect(repo.status.pendingCount, 3);
    expect(pendingFile(), contains('"op": "saveSeasonSplit"'));
    expect(
      pendingFile(),
      contains('Save the split of the seasons of Old (tmdb:seasons)'),
    );
    github.failure = null;
    await repo.syncNow();
    await settle(repo);
    expect(repo.status.pendingCount, 0);
    expect(
      decodeLibrary(github.text('library.json')!).entryById(show.id),
      show.copyWith(rating: 8, seasonsFrom: 'tmdb:seasons'),
    );
    repo.dispose();
  });

  test('offline edits wait in the queue and go out after a restart', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    github.failure = GitHubFailure.offline;
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await settle(repo);
    expect(repo.status.phase, SyncPhase.offline);
    expect(repo.status.pendingCount, 1);
    expect(github.putCount, 0);
    expect(pendingFile(), contains('"op": "setStatus"'));
    repo.dispose();

    github.failure = null;
    final again = repository();
    expect(
      (await again.load()).entryById(mummy.id)!.status,
      EntryStatus.want,
      reason: 'the cache has the edit',
    );
    await again.syncNow();
    expect(github.putCount, 1);
    expect(
      decodeLibrary(github.text('library.json')!).entryById(mummy.id)!.status,
      EntryStatus.want,
    );
    expect(again.status.phase, SyncPhase.idle);
    expect(again.status.pendingCount, 0);
    again.dispose();
  });

  test('a refused token is a token problem and keeps the queue', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    github.failure = GitHubFailure.unauthorized;
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await settle(repo);
    expect(repo.status.phase, SyncPhase.tokenProblem);
    expect(repo.status.pendingCount, 1);
    repo.dispose();
  });

  test('a rate limit is a failure that Retry sends again', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    github.failure = GitHubFailure.rateLimited;
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await settle(repo);
    expect(repo.status.phase, SyncPhase.failed);
    github.failure = null;
    await repo.syncNow();
    expect(repo.status.phase, SyncPhase.idle);
    expect(github.putCount, 1);
    repo.dispose();
  });

  group('a 404 is "not found", not a failed save', () {
    test('a deleted file; a restored one syncs again', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.deleteFile('library.json');
      await repo.apply(SetStatus(mummy.id, EntryStatus.want));
      await settle(repo);
      expect(repo.status.phase, SyncPhase.notFound);
      expect(repo.status.missing, MissingPart.file);
      expect(repo.status.pendingCount, 1);
      expect(logged, contains('Not found on GitHub: the file.'));

      github.setFile('library.json', seedText);
      await repo.syncNow();
      expect(repo.status.phase, SyncPhase.idle);
      expect(repo.status.pendingCount, 0);
      expect(github.putCount, 1);
      repo.dispose();
    });

    test('a deleted branch', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.deleteBranch('main');
      await repo.apply(SetStatus(mummy.id, EntryStatus.want));
      await settle(repo);
      expect(repo.status.phase, SyncPhase.notFound);
      expect(repo.status.missing, MissingPart.branch);
      expect(repo.status.pendingCount, 1);
      expect(github.putCount, 0);
      repo.dispose();
    });

    test('a repo that is gone, or that the token no longer sees', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.failure = GitHubFailure.notFound;
      await repo.checkForChanges();
      expect(repo.status.phase, SyncPhase.notFound);
      expect(repo.status.missing, MissingPart.repository);
      repo.dispose();
    });

    test('going offline while asking what is gone is offline', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.deleteFile('library.json');
      github.failAfter = 1;
      github.failure = GitHubFailure.offline;
      await repo.checkForChanges();
      expect(repo.status.phase, SyncPhase.offline);
      repo.dispose();
    });
  });

  group('a save whose answer was lost', () {
    test('that landed is not sent twice', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.loseNextPutResponse = GitHubFailure.offline;
      await repo.apply(SetStatus(mummy.id, EntryStatus.want));
      await settle(repo);
      expect(repo.status.phase, SyncPhase.offline);
      expect(pendingFile(), contains('"inFlight": {'));
      repo.dispose();

      final again = repository();
      await again.load();
      await again.syncNow();
      expect(github.putCount, 1);
      expect(again.status.phase, SyncPhase.idle);
      expect(again.status.pendingCount, 0);
      expect(logged, contains(contains('landed')));
      again.dispose();
    });

    test('that did not land is sent again', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.failNextPut = GitHubFailure.offline;
      await repo.apply(SetStatus(mummy.id, EntryStatus.want));
      await settle(repo);
      repo.dispose();

      final again = repository();
      await again.load();
      await again.syncNow();
      expect(github.putCount, 2);
      expect(
        decodeLibrary(github.text('library.json')!).entryById(mummy.id)!.status,
        EntryStatus.want,
      );
      expect(again.status.pendingCount, 0);
      again.dispose();
    });

    test('that landed under a later change is found in the commits', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.loseNextPutResponse = GitHubFailure.offline;
      await repo.apply(SetStatus(mummy.id, EntryStatus.want));
      await settle(repo);
      repo.dispose();
      // Then another device rates Dirt.
      final later = decodeLibrary(github.text('library.json')!);
      github.setFile(
        'library.json',
        encodeLibrary(
          later.copyWith(
            entries: [later.entries.first, dirt.copyWith(rating: 5)],
          ),
        ),
      );

      final again = repository();
      await again.load();
      await again.syncNow();
      expect(github.putCount, 1);
      expect(again.status.pendingCount, 0);
      final library = await again.load();
      expect(library.entryById(mummy.id)!.status, EntryStatus.want);
      expect(library.entryById(dirt.id)!.rating, 5);
      again.dispose();
    });
  });

  test('an operation that changes nothing is not queued', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    await repo.apply(const DeleteEntry('movies/missing'));
    await settle(repo);
    expect(repo.status.pendingCount, 0);
    expect(github.putCount, 0);
    expect(File('${dir.path}/pending.json').existsSync(), isFalse);
    repo.dispose();
  });

  test('an operation that is not allowed throws and is not queued', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    await expectLater(
      () => repo.apply(SetStatus(mummy.id, EntryStatus.inProgress)),
      throwsArgumentError,
    );
    expect(repo.status.pendingCount, 0);
    repo.dispose();
  });

  test('a cache that differs with nothing queued is pushed', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    repo.dispose();
    // Edits made while the library was kept on the phone (Settings ›
    // Disconnect: keep or delete), with no queue to say what they were.
    final mine = sampleLibrary().copyWith(entries: [mummy]);
    File('${dir.path}/library.json').writeAsStringSync(encodeLibrary(mine));

    final again = repository();
    expect(await again.load(), mine);
    await settle(again);
    expect(github.putCount, 1);
    expect(decodeLibrary(github.text('library.json')!), mine);
    final commits = await github.commits(
      'library.json',
      branch: 'main',
      limit: 1,
    );
    expect(commits.single.message, 'Save the changes made on this phone');
    expect(again.status.phase, SyncPhase.idle);
    again.dispose();
  });

  test('a kept library connected to the same file again is compared', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    await repo.discard(keepLibrary: true);
    repo.dispose();
    // Edited on the phone meanwhile, through the local repository.
    final local = LocalLibraryRepository(
      File('${dir.path}/library.json'),
      seed: () async => seedText,
    );
    await local.apply(SetStatus(mummy.id, EntryStatus.want));
    await local.flush();
    local.dispose();

    // Only the phone changed: pushed.
    final again = repository();
    await again.load();
    await settle(again);
    expect(github.putCount, 1);
    expect(
      decodeLibrary(github.text('library.json')!).entryById(mummy.id)!.status,
      EntryStatus.want,
    );
    again.dispose();
  });

  test('a base written for another file does not count', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    await repo.discard(keepLibrary: true);
    repo.dispose();
    final local = LocalLibraryRepository(
      File('${dir.path}/library.json'),
      seed: () async => seedText,
    );
    await local.apply(SetStatus(mummy.id, EntryStatus.want));
    await local.flush();
    local.dispose();

    // Connected to another repo: no base, so GitHub's copy is taken.
    github.setFile('library.json', ratedElsewhere);
    final other = repository(name: 'ekmanch/other');
    await other.load();
    await settle(other);
    expect(github.putCount, 0);
    expect(await other.load(), decodeLibrary(ratedElsewhere));
    expect(logged, contains(contains('no base')));
    other.dispose();
  });

  test('discard removes the cache, the queue and the meta', () async {
    final repo = repository();
    await repo.load();
    github.failure = GitHubFailure.offline;
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await repo.discard();
    await Future<void>.delayed(debounce * 2);
    expect(dir.listSync(), isEmpty);
    expect(github.putCount, 0);
    repo.dispose();
  });

  test('discard keeping the library leaves it and its base', () async {
    final repo = repository();
    await repo.load();
    await repo.flush();
    github.failure = GitHubFailure.offline;
    await repo.apply(SetStatus(mummy.id, EntryStatus.want));
    await repo.discard(keepLibrary: true);
    await Future<void>.delayed(debounce * 2);
    expect(dir.listSync().map((f) => f.uri.pathSegments.last).toSet(), {
      'library.json',
      'settings.json',
      'matches.json',
      'sync.json',
    });
    expect(github.putCount, 0);
    repo.dispose();
  });

  test(
    'the queue survives without a sync meta, costing one download',
    () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      repo.dispose();
      File('${dir.path}/sync.json').deleteSync();
      github.requests.clear();

      final again = repository();
      await again.load();
      await again.apply(SetStatus(mummy.id, EntryStatus.want));
      await settle(again);
      expect(github.requests.first, 'GET library.json');
      expect(github.putCount, 1);
      expect(again.status.pendingCount, 0);
      again.dispose();
    },
  );

  test(
    'pending.json keeps the queue even when the first load is offline',
    () async {
      github.failure = GitHubFailure.offline;
      final repo = repository();
      await expectLater(repo.load(), throwsA(isA<GitHubException>()));
      expect(repo.status.phase, SyncPhase.offline);
      repo.dispose();
    },
  );

  group('settings.json', () {
    const unfollowRowling = SetFollow(
      FollowKind.authors,
      'j-k-rowling',
      name: 'J. K. Rowling',
      on: false,
      defaultOn: true,
    );
    final rowlingUnfollowed = encodeSettings(
      const AppSettings(
        unfollowed: {
          FollowKind.authors: {'j-k-rowling'},
        },
      ),
    );

    test(
      'missing on GitHub means the defaults, created on the first save',
      () async {
        final repo = repository();
        await repo.load();
        await repo.flush();
        expect(await repo.loadSettings(), AppSettings.defaults);
        expect(github.text('settings.json'), isNull);
        expect(
          File('${dir.path}/settings.json').readAsStringSync(),
          emptySettingsText,
        );

        await repo.applySettings(unfollowRowling);
        expect(repo.status.pendingCount, 1);
        await settle(repo);
        expect(github.putCount, 1);
        expect(github.text('settings.json'), rowlingUnfollowed);
        expect(
          (await github.commits('settings.json', branch: 'main')).first.message,
          'Unfollow J. K. Rowling',
        );
        expect(repo.status.pendingCount, 0);
        expect(repo.status.phase, SyncPhase.idle);
        // The base knows the file now: the next check is conditional and cheap.
        github.requests.clear();
        await repo.syncNow();
        expect(github.requests, [
          startsWith('GET library.json "'),
          startsWith('GET settings.json "'),
          'GET matches.json',
        ]);
        expect(github.text('library.json'), seedText, reason: 'untouched');
        repo.dispose();
      },
    );

    test('a file on GitHub is downloaded, and its changes pulled', () async {
      github.setFile('settings.json', rowlingUnfollowed);
      final repo = repository();
      await repo.load();
      await repo.flush();
      final settings = await repo.loadSettings();
      expect(settings.unfollowedOf(FollowKind.authors), {'j-k-rowling'});
      expect(
        File('${dir.path}/settings.json').readAsStringSync(),
        rowlingUnfollowed,
      );

      // Someone else (the desktop app) changes it: pulled on the next check.
      final emitted = <AppSettings>[];
      final sub = repo.watchSettings().listen(emitted.add);
      github.setFile(
        'settings.json',
        encodeSettings(const AppSettings(timelineDefault: true)),
      );
      await repo.syncNow();
      await repo.flush();
      await pumpEventQueue();
      await sub.cancel();
      expect(emitted.last.timelineDefault, isTrue);
      expect(emitted.last.unfollowed, isEmpty);
      expect(github.putCount, 0);
      repo.dispose();
    });

    test('quick ticks go out as one commit, each file its own', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      SettingsOperation unfollow(String id, String name) => SetFollow(
        FollowKind.authors,
        id,
        name: name,
        on: false,
        defaultOn: true,
      );
      await repo.applySettings(unfollow('a', 'Ann Author'));
      await repo.applySettings(unfollow('b', 'Bob Books'));
      await repo.applySettings(unfollow('c', 'Cy Codex'));
      await repo.apply(SetStatus(mummy.id, EntryStatus.want));
      expect(repo.status.pendingCount, 4);
      await settle(repo);

      expect(github.putCount, 2);
      expect(
        (await github.commits('settings.json', branch: 'main')).first.message,
        'Unfollow 3 authors\n\n'
        '- Unfollow Ann Author\n- Unfollow Bob Books\n- Unfollow Cy Codex',
      );
      expect(
        (await github.commits('library.json', branch: 'main')).first.message,
        'Mark The Mummy as want',
      );
      expect(repo.status.pendingCount, 0);
      final settings = decodeSettings(github.text('settings.json')!);
      expect(settings.unfollowedOf(FollowKind.authors), {'a', 'b', 'c'});
      repo.dispose();
    });

    test('a change that leaves the settings as they are is dropped', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      // Ticking what is on by default changes nothing.
      await repo.applySettings(
        const SetFollow(
          FollowKind.authors,
          'stephen-king',
          name: 'Stephen King',
          on: true,
          defaultOn: true,
        ),
      );
      expect(repo.status.pendingCount, 0);
      await settle(repo);
      expect(github.putCount, 0);
      expect(github.text('settings.json'), isNull);
      repo.dispose();
    });

    test('changed on both sides, the queued changes go on top of GitHub\'s '
        'copy with no question', () async {
      github.setFile('settings.json', emptySettingsText);
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.failure = GitHubFailure.offline;
      await repo.applySettings(unfollowRowling);
      await repo.applySettings(OpenLibri(DateTime(2026, 12, 5)));
      await settle(repo);
      expect(repo.status.phase, SyncPhase.offline);
      github.failure = null;
      // The desktop meanwhile: a setting, its own open, a key from a newer
      // build.
      github.setFile(
        'settings.json',
        '{"version": 1, "timeline_default": true, '
            '"last_opened": "2026-12-04", "newer": [1]}\n',
      );
      await repo.syncNow();
      await repo.flush();
      expect(repo.status.phase, SyncPhase.idle);
      expect(repo.status.pendingCount, 0);
      expect(logged, contains(contains('re-applying the queued changes')));

      final settings = await repo.loadSettings();
      expect(settings.timelineDefault, isTrue, reason: "GitHub's change");
      expect(settings.unfollowedOf(FollowKind.authors), {'j-k-rowling'});
      expect(settings.lastOpened, DateTime(2026, 12, 5));
      // One save, of both sides' changes, the unknown key still there.
      expect(github.putCount, 1);
      expect(
        github.text('settings.json'),
        '{\n'
        '  "version": 1,\n'
        '  "timeline_default": true,\n'
        '  "upcoming": {\n'
        '    "unfollowed": {\n'
        '      "authors": [\n'
        '        "j-k-rowling"\n'
        '      ]\n'
        '    }\n'
        '  },\n'
        '  "last_opened": "2026-12-05",\n'
        '  "newer": [\n'
        '    1\n'
        '  ]\n'
        '}\n',
      );
      repo.dispose();
    });

    test('settings edited without the queue and changed on GitHub are still '
        'a conflict', () async {
      github.setFile('settings.json', emptySettingsText);
      var repo = repository();
      await repo.load();
      await repo.flush();
      repo.dispose();
      // Edited while the library was kept on the phone: no queue.
      File('${dir.path}/settings.json').writeAsStringSync(rowlingUnfollowed);
      github.setFile(
        'settings.json',
        encodeSettings(const AppSettings(timelineDefault: true)),
      );
      repo = repository();
      await repo.load();
      // A queued change on top does not make the unqueued one mergeable.
      await repo.applySettings(const SetSeasonalThemeDefault(false));
      await settle(repo);
      expect(repo.status.phase, SyncPhase.conflict);
      expect(github.putCount, 0);
      repo.dispose();
    });

    test('a conflict on the library: keep GitHub\'s drops the queued tick '
        'too', () async {
      github.setFile('settings.json', emptySettingsText);
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.failure = GitHubFailure.offline;
      await repo.applySettings(unfollowRowling);
      await repo.apply(SetStatus(mummy.id, EntryStatus.want));
      await settle(repo);
      expect(repo.status.phase, SyncPhase.offline);
      github.failure = null;
      github.setFile('library.json', ratedElsewhere);
      github.setFile(
        'settings.json',
        encodeSettings(const AppSettings(timelineDefault: true)),
      );
      await repo.syncNow();
      expect(repo.status.phase, SyncPhase.conflict);
      expect(github.putCount, 0);

      await repo.resolveConflict(keepMine: false);
      await repo.flush();
      expect(repo.status.phase, SyncPhase.idle);
      final settings = await repo.loadSettings();
      expect(settings.timelineDefault, isTrue);
      expect(settings.unfollowed, isEmpty, reason: 'the queued tick is gone');
      expect(repo.status.pendingCount, 0);
      expect(github.putCount, 0);
      repo.dispose();
    });

    test('a conflict on the library: keep mine puts the phone\'s settings '
        'over GitHub\'s', () async {
      github.setFile('settings.json', emptySettingsText);
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.failure = GitHubFailure.offline;
      await repo.applySettings(unfollowRowling);
      await repo.apply(SetStatus(mummy.id, EntryStatus.want));
      await settle(repo);
      github.failure = null;
      github.setFile('library.json', ratedElsewhere);
      github.setFile(
        'settings.json',
        encodeSettings(const AppSettings(timelineDefault: true)),
      );
      await repo.syncNow();
      expect(repo.status.phase, SyncPhase.conflict);

      await repo.resolveConflict(keepMine: true);
      await repo.flush();
      expect(repo.status.phase, SyncPhase.idle);
      // The settings had taken GitHub's change with the tick on top.
      final saved = decodeSettings(github.text('settings.json')!);
      expect(saved.timelineDefault, isTrue);
      expect(saved.unfollowedOf(FollowKind.authors), {'j-k-rowling'});
      expect(
        (await github.commits('settings.json', branch: 'main')).first.message,
        "Keep this phone's copy of the settings\n\n- Unfollow J. K. Rowling",
      );
      expect(github.putCount, 2);
      expect(repo.status.pendingCount, 0);
      repo.dispose();
    });

    test('a settings save whose answer was lost is not sent twice', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.loseNextPutResponse = GitHubFailure.offline;
      await repo.applySettings(unfollowRowling);
      await settle(repo);
      expect(github.text('settings.json'), rowlingUnfollowed);
      expect(repo.status.phase, SyncPhase.offline);
      expect(repo.status.pendingCount, 1);
      expect(pendingFile(), contains('"path": "settings.json"'));

      await repo.syncNow();
      await repo.flush();
      expect(repo.status.phase, SyncPhase.idle);
      expect(repo.status.pendingCount, 0);
      expect(github.putCount, 1, reason: 'the save landed; nothing goes again');
      repo.dispose();
    });

    test(
      'a start offline keeps the defaults and fetches the file later',
      () async {
        github.setFile('settings.json', rowlingUnfollowed);
        final first = repository();
        await first.load();
        await first.flush();
        first.dispose();

        // A second install (no files on the phone) that is offline when the
        // settings would be fetched: the library downloaded, then the line
        // dropped.
        final other = Directory.systemTemp.createTempSync('libri-github-2-');
        addTearDown(() => other.deleteSync(recursive: true));
        github.failAfter = 1;
        github.failure = GitHubFailure.offline;
        final repo = GitHubLibraryRepository(
          directory: other,
          api: github,
          repository: 'ekmanch/library',
          path: 'library.json',
          branch: 'main',
          debounce: debounce,
          log: logged.add,
        );
        await repo.load();
        await repo.flush();
        expect(await repo.loadSettings(), AppSettings.defaults);
        expect(repo.status.phase, SyncPhase.offline);

        github.failure = null;
        await repo.syncNow();
        await repo.flush();
        expect(repo.status.phase, SyncPhase.idle);
        expect((await repo.loadSettings()).unfollowedOf(FollowKind.authors), {
          'j-k-rowling',
        });
        repo.dispose();
      },
    );

    test('discard removes the settings cache too', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      await repo.discard();
      expect(File('${dir.path}/settings.json').existsSync(), isFalse);
      repo.dispose();
    });
  });

  group('matches.json', () {
    const declineOne = DeclineMatch(
      'music/dirt-alice-in-chains',
      'deezer:album:1',
    );
    final declined = encodeMatches(
      OnlineMatches.none.decline(dirt.id, 'deezer:album:1'),
    );

    test('is created on the first decline, in its own commit', () async {
      final repo = repository();
      await repo.load();
      await repo.flush();
      expect(await repo.loadMatches(), OnlineMatches.none);
      expect(github.text('matches.json'), isNull);
      await repo.applyMatches(declineOne);
      expect(repo.status.pendingCount, 1);
      await settle(repo);
      expect(github.putCount, 1);
      expect(github.text('matches.json'), declined);
      expect(
        (await github.commits('matches.json', branch: 'main')).first.message,
        'Decline an online match for Dirt',
      );
      expect(github.text('library.json'), seedText, reason: 'untouched');
      expect(repo.status.pendingCount, 0);
      repo.dispose();
    });

    test('deleting the entry removes its rows in the same round', () async {
      github.setFile('matches.json', declined);
      final repo = repository();
      await repo.load();
      await repo.flush();
      await repo.apply(DeleteEntry(dirt.id));
      expect((await repo.loadMatches()).isEmpty, isTrue);
      await settle(repo);
      expect(github.putCount, 2);
      expect(github.text('matches.json'), emptyMatchesText);
      expect(github.text('library.json'), isNot(contains(dirt.id)));
      expect(repo.status.pendingCount, 0);
      repo.dispose();
    });

    test('connecting removes the declined row and keeps the stop', () async {
      github.setFile(
        'matches.json',
        encodeMatches(
          OnlineMatches.none.decline(dirt.id, 'deezer:album:1').stop(dirt.id),
        ),
      );
      final repo = repository();
      await repo.load();
      await repo.flush();
      await repo.apply(ConnectAlbum(dirt.id, 'deezer:album:2'));
      await settle(repo);
      final matches = decodeMatches(github.text('matches.json')!);
      expect(matches.declined, isEmpty);
      expect(matches.isStopped(dirt.id), isTrue);
      expect(
        decodeLibrary(github.text('library.json')!).entryById(dirt.id)!.source,
        'deezer:album:2',
      );
      repo.dispose();
    });

    test('changed on both sides, the answers made here go on top', () async {
      github.setFile('matches.json', emptyMatchesText);
      final repo = repository();
      await repo.load();
      await repo.flush();
      github.failure = GitHubFailure.offline;
      await repo.applyMatches(declineOne);
      await settle(repo);
      expect(repo.status.phase, SyncPhase.offline);
      github.failure = null;
      github.setFile(
        'matches.json',
        encodeMatches(OnlineMatches.none.stop('music/other')),
      );
      await repo.syncNow();
      await repo.flush();
      expect(repo.status.phase, SyncPhase.idle);
      expect(
        github.text('matches.json'),
        encodeMatches(
          OnlineMatches.none
              .stop('music/other')
              .decline(dirt.id, 'deezer:album:1'),
        ),
      );
      repo.dispose();
    });

    test('a queued answer survives a restart', () async {
      final first = repository();
      await first.load();
      await first.flush();
      github.failure = GitHubFailure.offline;
      await first.applyMatches(const StopSuggesting('music/x'));
      await settle(first);
      first.dispose();
      github.failure = null;
      final second = repository();
      expect((await second.loadMatches()).isStopped('music/x'), isTrue);
      await second.syncNow();
      await second.flush();
      expect(github.text('matches.json'), contains('music/x'));
      second.dispose();
    });

    test(
      'a date that does not exist is refused, and its entry named',
      () async {
        final repo = repository();
        await repo.load();
        await repo.flush();
        final added = RegExp('"added": "[^"]*"');
        final broken = seedText.replaceFirst(added, '"added": "2026-02-30"');
        github.setFile('library.json', broken);
        await repo.syncNow();
        await repo.flush();
        expect(repo.status.phase, SyncPhase.failed);
        expect(
          repo.status.unreadable,
          allOf(contains(mummy.title), contains('2026-02-30')),
        );
        expect(github.text('library.json'), broken);
        expect((await repo.load()).entries.first.added, mummy.added);
        // Fixed on GitHub, the next check goes on.
        github.setFile('library.json', seedText);
        await repo.syncNow();
        await repo.flush();
        expect(repo.status.phase, SyncPhase.idle);
        expect(repo.status.unreadable, isNull);
        repo.dispose();
      },
    );

    test(
      'a file this version cannot read is reported, never replaced',
      () async {
        final repo = repository();
        await repo.load();
        await repo.flush();
        github.setFile('matches.json', '{"version": 2}\n');
        await repo.syncNow();
        await repo.flush();
        expect(repo.status.phase, isNot(SyncPhase.idle));
        expect(github.text('matches.json'), '{"version": 2}\n');
        expect(github.putCount, 0);
        repo.dispose();
      },
    );
  });
}
