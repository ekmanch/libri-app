import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/album_match_service.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/data/storage/json_file.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_music.dart';

void main() {
  late FakeLookupSource fake;
  var now = DateTime(2026, 12, 22, 12);
  final album = irishPubSongs();
  const none = OnlineMatches.none;
  const right = 'fake:album:irish-pub-songs';

  AlbumMatchService service({JsonFile? cache}) => AlbumMatchService(
    lookups: LookupService([fake]),
    cache: cache,
    now: () => now,
  );

  setUp(() {
    fake = FakeLookupSource();
    now = DateTime(2026, 12, 22, 12);
  });

  test('finds the clear winner, and asks once', () async {
    final s = service();
    final found = await s.suggest(album, none);
    expect(found!.candidate.source, right);
    expect(found.matched, 14);
    // A compilation is searched by its title alone; the album of 2012 is
    // out by its year, so its tracks are not asked for.
    expect(fake.calls, ['titled:Irish Pub Songs:', 'tracks:$right']);
    await s.suggest(album, none);
    expect(fake.calls, hasLength(2));
    now = now.add(const Duration(days: 15));
    await s.suggest(album, none);
    expect(fake.calls, hasLength(4));
  });

  test('a decline or another track list asks again; the declined one is '
      'never suggested', () async {
    final s = service();
    await s.suggest(album, none);
    final declined = none.decline(album.id, right);
    expect(s.suggestion(album, declined), isNull);
    expect(await s.suggest(album, declined), isNull);
    expect(fake.calls.where((c) => c.startsWith('titled')), hasLength(2));
    final shorter = album.copyWith(tracks: album.tracks!.sublist(0, 14));
    await s.suggest(shorter, none);
    expect(fake.calls.where((c) => c.startsWith('titled')), hasLength(3));
  });

  test('a stopped or a linked album is not looked for, but can be on '
      'request', () async {
    final s = service();
    final stopped = none.stop(album.id);
    expect(await s.suggest(album, stopped), isNull);
    expect(
      await s.suggest(album.copyWith(source: 'deezer:album:1'), none),
      isNull,
    );
    expect(fake.calls, isEmpty);
    expect((await s.look(album, stopped))!.source, right);
    expect(s.suggestion(album, stopped), isNull);
    expect(s.found(album, stopped)!.candidate.source, right);
  });

  test(
    'a failed look suggests nothing, is not remembered, and waits',
    () async {
      fake = FakeLookupSource(failure: LookupFailure.offline);
      final s = service();
      expect(await s.suggest(album, none), isNull);
      expect(await s.suggest(album, none), isNull);
      expect(fake.calls, hasLength(1));
      now = now.add(const Duration(minutes: 11));
      await s.suggest(album, none);
      expect(fake.calls, hasLength(2));
      expect(s.look(album, none), throwsA(isA<LookupException>()));
    },
  );

  test('the answer is kept in the cache and pruned with its entry', () async {
    final dir = Directory.systemTemp.createTempSync('album-matches');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = JsonFile(File('${dir.path}/album_matches.json'));
    await service(cache: file).suggest(album, none);
    await file.flush();
    fake.calls.clear();
    final again = service(cache: file);
    final found = await again.suggest(album, none);
    expect((found!.candidate.source, found.matched), (right, 14));
    expect(fake.calls, isEmpty);
    expect(await again.prune({album.id}), {'fake://cover/square/$right'});
    expect(await again.prune(const {}), isEmpty);
    expect(again.found(album, none), isNull);
  });
}
