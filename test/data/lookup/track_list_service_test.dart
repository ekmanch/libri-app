import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:library_app/data/lookup/itunes_books.dart';
import 'package:library_app/data/lookup/itunes_music.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/lookup/track_info.dart';
import 'package:library_app/data/lookup/track_list_service.dart';
import 'package:library_app/data/lookup/track_list_store.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/track.dart';
import 'package:library_app/dev/fake_lookup.dart';

Entry album(String id, {String? title, String? source}) => Entry(
  id: id,
  type: MediaType.music,
  title: title ?? id,
  creator: 'Alice in Chains',
  status: EntryStatus.done,
  added: DateTime(2026),
  kind: EntryKind.album,
  source: source,
);

void main() {
  late FakeLookupSource fake;
  late TrackListStore store;

  TrackListService service() =>
      TrackListService(lookups: LookupService([fake]), store: store);

  setUp(() {
    fake = FakeLookupSource();
    store = MemoryTrackListStore();
  });

  test(
    'an album with a source is fetched once, then served from the store',
    () async {
      final s = service();
      final dirt = album(
        'music/dirt',
        title: 'Dirt',
        source: 'deezer:album:91627',
      );
      final first = await s.load(dirt);
      expect(first!.fromCache, isFalse);
      expect(first.tracks.length, 13);
      expect(
        first.tracks.first,
        const TrackInfo(id: 'deezer:track:1016550', title: 'Them Bones'),
      );
      final again = await s.load(dirt);
      expect(again!.fromCache, isTrue);
      expect(fake.calls.where((c) => c.startsWith('tracks:')).length, 1);
      // No cover lookup was needed: the source was known.
      expect(fake.calls.where((c) => c.startsWith('match:')), isEmpty);
    },
  );

  test('a list kept from before lists had discs is fetched again, and stands '
      'while it cannot be', () async {
    final directory = Directory.systemTemp.createTempSync('libri-lists');
    addTearDown(() => directory.deleteSync(recursive: true));
    store = FileTrackListStore(directory);
    const source = 'deezer:album:91627';
    final dirt = album('music/dirt', title: 'Dirt', source: source);
    File('${directory.path}/tracks/deezer-album-91627.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode({
          'version': 1,
          'source': source,
          'tracks': [
            {'id': 'deezer:track:1016550', 'title': 'Them Bones'},
          ],
        }),
      );
    fake = FakeLookupSource(failure: LookupFailure.offline);
    expect((await service().load(dirt))!.tracks, hasLength(1));
    fake = FakeLookupSource();
    expect((await service().load(dirt))!.tracks, hasLength(13));
    expect((await service().load(dirt))!.fromCache, isTrue);
  });

  test('an album from the second catalog is listed by that catalog, never '
      'by the music source', () async {
    final apple = ITunesMusicSource(
      ITunesBooks(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'results': [
                {
                  'wrapperType': 'track',
                  'kind': 'song',
                  'trackId': 1,
                  'trackName': 'Sundance Kid',
                  'trackNumber': 1,
                },
              ],
            }),
            200,
          ),
        ),
        minGap: Duration.zero,
      ),
    );
    // The fake answers for every id, so the catalog stands before it.
    final lookups = LookupService([apple, fake]);
    final s = TrackListService(lookups: lookups, store: store);
    final list = await s.load(
      album('music/vapen', title: 'Vapen', source: 'itunes:album:10'),
    );
    expect(list!.tracks, const [
      TrackInfo(id: 'itunes:track:1', title: 'Sundance Kid'),
    ]);
    expect(fake.calls.where((c) => c.startsWith('tracks:')), isEmpty);
  });

  test('an album without a source is not looked up: its tracks are its '
      'own', () async {
    final list = await service().load(
      album('music/dirt-alice-in-chains', title: 'Dirt'),
    );
    expect(list!.own, isTrue);
    expect(fake.calls, isEmpty);
  });

  test('a list made by hand wins on a linked album, rated tracks alone do '
      'not', () async {
    final dirt = album('music/d', title: 'Dirt', source: 'deezer:album:91627');
    final own = await service().load(
      dirt.copyWith(tracks: const [Track(n: 1, title: 'Them Bones')]),
    );
    expect(own!.own, isTrue);
    expect(fake.calls, isEmpty);
    final fetched = await service().load(
      dirt.copyWith(tracks: const [Track(title: 'Them Bones', rating: 9)]),
    );
    expect(fetched!.own, isFalse);
    expect(fetched.tracks.length, 13);
  });

  test('no list at the source is null; offline is an error', () async {
    final s = service();
    expect(
      await s.load(
        album('music/x', title: 'Nothing Here', source: 'fake:nothing-here'),
      ),
      isNull,
    );
    fake = FakeLookupSource(failure: LookupFailure.offline);
    expect(
      service().load(
        album('music/d', title: 'Dirt', source: 'deezer:album:91627'),
      ),
      throwsA(isA<LookupException>()),
    );
  });

  test('prune keeps the lists of the albums given', () async {
    final s = service();
    final dirt = album(
      'music/dirt',
      title: 'Dirt',
      source: 'deezer:album:91627',
    );
    final dark = album(
      'music/dark',
      title: 'The Dark Side of the Moon',
      source: 'fake:the-dark-side-of-the-moon',
    );
    await s.load(dirt);
    await s.load(dark);
    await s.prune([dirt]);
    expect(await store.read('deezer:album:91627'), isNotNull);
    expect(await store.read('fake:the-dark-side-of-the-moon'), isNull);
  });

  test('the file store round-trips and prunes by album id', () async {
    final dir = await Directory.systemTemp.createTemp('tracks');
    addTearDown(() => dir.delete(recursive: true));
    final files = FileTrackListStore(dir);
    await files.write('deezer:album:91627', const [
      TrackInfo(
        id: 'deezer:track:1',
        title: 'Them Bones',
        artist: 'Alice in Chains',
      ),
    ]);
    expect(
      FileTrackListStore.fileNameFor('deezer:album:91627'),
      'deezer-album-91627.json',
    );
    expect(await files.read('deezer:album:91627'), const [
      TrackInfo(
        id: 'deezer:track:1',
        title: 'Them Bones',
        artist: 'Alice in Chains',
      ),
    ]);
    expect(await files.read('deezer:album:2'), isNull);
    await files.write('fake:dirt', const [TrackInfo(id: 't', title: 'Dirt')]);
    await files.prune({'fake:dirt'});
    expect(await files.read('deezer:album:91627'), isNull);
    expect(await files.read('fake:dirt'), isNotNull);
  });
}
