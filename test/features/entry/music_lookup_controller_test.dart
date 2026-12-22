import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/lookup/lookup_source.dart';
import 'package:library_app/data/lookup/music_lookup.dart';
import 'package:library_app/data/lookup/music_source.dart';
import 'package:library_app/data/lookup/song_groups.dart';
import 'package:library_app/data/lookup/track_info.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/features/entry/music_lookup_controller.dart';
import 'package:library_app/features/entry/music_results.dart';

/// A music source that answers each page from [answer] and each album's
/// date from [dates], recording what was asked. [gate] holds the dates
/// until opened, [pageGate] the pages after the first. The second catalog's
/// pages come from [extended].
class _Scripted extends LookupSource
    implements MusicSource, ExtendedMusicSource {
  _Scripted(this.answer);

  MusicPage Function(MusicRequest request) answer;
  final dates = <String, Released>{};
  final asked = <MusicRequest>[];
  final datesAsked = <String>[];
  LookupFailure? failure;
  Completer<void>? gate;
  Completer<void>? pageGate;
  MusicPage Function(MusicRequest request) extended = (_) => const MusicPage();

  @override
  Future<MusicPage> extendedPage(MusicRequest request) async {
    asked.add(request);
    if (failure case final failure?) throw LookupException(failure);
    return extended(request);
  }

  @override
  Future<List<LookupMatch>> extendedSearch(
    String query,
    MusicScope scope,
  ) async => const [];

  @override
  Future<List<LookupMatch>> moreCovers(String title, {String? creator}) async =>
      const [];

  @override
  String get id => 'deezer';

  @override
  Set<MediaType> get types => const {MediaType.music};

  @override
  Future<MusicPage> musicPage(
    MusicRequest request, {
    int limit = musicPageSize,
  }) async {
    asked.add(request);
    if (request.cursor > 0) await pageGate?.future;
    if (failure case final failure?) throw LookupException(failure);
    return answer(request);
  }

  @override
  Future<Released?> releaseDate(
    String source, {
    List<String> platforms = const [],
  }) async {
    datesAsked.add(source);
    await gate?.future;
    return dates[source];
  }

  @override
  Future<List<LookupMatch>> search(
    String query, {
    required MediaType type,
    int limit = 10,
  }) async => const [];

  @override
  Future<LookupMatch?> match(
    String title, {
    required MediaType type,
    int? year,
    String? creator,
  }) async => null;

  @override
  Future<String?> coverUrl(String source, {required MediaType type}) async =>
      null;

  @override
  Future<List<TrackInfo>> albumTracks(String albumSource) async => const [];

  @override
  Future<List<TitledAlbum>> albumsTitled(
    String title, {
    String? artist,
  }) async => const [];

  @override
  Future<String?> artistPhotoUrl(String name) async => null;
}

LookupMatch _album(int n, {Released? released}) => LookupMatch(
  type: MediaType.music,
  title: 'Album $n',
  source: 'deezer:album:$n',
  released: released,
);

LookupMatch _song(
  int n,
  String title, {
  int album = 1,
  Released? released = const Released(2020),
  String? recordType = 'album',
}) => LookupMatch(
  type: MediaType.music,
  title: title,
  source: 'deezer:track:$n',
  album: 'Album $album',
  albumSource: 'deezer:album:$album',
  released: released,
  recordType: recordType,
);

/// Lets the pages and dates asked so far answer.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  const ghost = ArtistHit(source: 'deezer:artist:7', name: 'Ghost');
  const dated = Released(2020);

  /// A list of [total] dated albums, a full page at a time.
  MusicPage paged(MusicRequest request, {int total = 60}) {
    final end = (request.cursor + musicPageSize).clamp(0, total);
    return MusicPage(
      matches: [
        for (var n = request.cursor; n < end; n++) _album(n, released: dated),
      ],
      total: total,
      next: end < total ? end : null,
      artists: request.cursor == 0 ? const [ghost] : const [],
    );
  }

  (MusicLookupController, _Scripted) build(
    MusicPage Function(MusicRequest) answer,
  ) {
    final source = _Scripted(answer);
    final music = MusicLookupController(LookupService([source]));
    addTearDown(music.dispose);
    return (music, source);
  }

  test('pages of 25, the next only when asked, with the total and the '
      'artists of the first', () async {
    final (music, source) = build(paged);
    music.search(' ghost ');
    expect(music.current.searching, isTrue);
    await _settle();
    expect(music.query, 'ghost');
    expect(music.current.searching, isFalse);
    expect(music.current.matches, hasLength(25));
    expect(music.current.total, 60);
    expect(music.artists, [ghost]);
    expect(source.asked, hasLength(1));

    music.more();
    expect(music.current.loadingMore, isTrue);
    // Nothing is asked twice while a page is on its way.
    music.more();
    await _settle();
    expect(music.current.matches, hasLength(50));
    expect(source.asked.map((r) => r.cursor), [0, 25]);
    music.more();
    await _settle();
    expect(music.current.matches, hasLength(60));
    expect(music.current.next, isNull);
    music.more();
    await _settle();
    expect(source.asked, hasLength(3));
    // The same search again asks nothing.
    music.search('ghost');
    await _settle();
    expect(source.asked, hasLength(3));
  });

  test('a page under half full asks the next at once, from where the '
      'source says it starts', () async {
    final (music, source) = build(
      (request) => switch (request.cursor) {
        0 => MusicPage(
          matches: [for (var n = 0; n < 5; n++) _album(n, released: dated)],
          total: 40,
          next: 25,
        ),
        25 => MusicPage(
          matches: [for (var n = 5; n < 20; n++) _album(n, released: dated)],
          total: 40,
          next: 50,
        ),
        _ => const MusicPage(total: 40),
      },
    );
    music.search('ghost');
    await _settle();
    await _settle();
    // 5 rows brought the next page; its 15 are over half, so it stops.
    expect(source.asked.map((r) => r.cursor), [0, 25]);
    expect(music.current.matches, hasLength(20));
    expect(music.current.next, 50);
  });

  test(
    'the switch lists the other scope when first shown and keeps both',
    () async {
      final (music, source) = build(paged);
      music.search('ghost');
      await _settle();
      music.setScope(MusicScope.songs);
      expect(music.of(MusicScope.albums).matches, hasLength(25));
      await _settle();
      expect(source.asked.last.scope, MusicScope.songs);
      expect(music.current.matches, hasLength(25));
      music.setScope(MusicScope.albums);
      await _settle();
      expect(source.asked, hasLength(2));
    },
  );

  test("an artist's songs are listed once each and counted only when all "
      'are listed; back returns to the search', () async {
    final (music, source) = build((request) {
      if (request.list is MusicSearch) return paged(request);
      expect(
        request.list,
        const MusicArtist(source: 'deezer:artist:7', name: 'Ghost'),
      );
      return switch (request.cursor) {
        0 => MusicPage(
          matches: [
            for (var n = 0; n < 20; n++) _song(n, 'Song $n'),
            _song(20, 'Mary on a Cross'),
          ],
          next: 3,
        ),
        _ => MusicPage(
          matches: [
            // The single repeats its album's song.
            _song(21, 'Mary On A Cross', album: 2),
            _song(22, 'Rats', album: 2),
          ],
        ),
      };
    });
    music
      ..setScope(MusicScope.songs)
      ..search('ghost');
    await _settle();
    music.openArtist(ghost);
    expect(music.current.matches, isEmpty);
    await _settle();
    expect(music.artist, ghost);
    // The rest came without being asked for.
    expect(source.asked.last.cursor, 3);
    expect(music.current.next, isNull);
    expect(music.songs, hasLength(22));
    expect(musicCountLine(music, MusicScope.songs), 'Ghost · 22 songs');
    final mary = music.songs.singleWhere((s) => s.title == 'Mary on a Cross');
    expect(mary.found, hasLength(2));

    final asked = source.asked.length;
    music.closeArtist();
    await _settle();
    expect(music.artist, isNull);
    expect(music.current.matches, hasLength(25));
    // The search's page was remembered.
    expect(source.asked, hasLength(asked));
    // Other words leave the artist.
    music
      ..openArtist(ghost)
      ..search('opeth');
    await _settle();
    expect(music.artist, isNull);
    expect(source.asked.last.list, const MusicSearch('opeth'));
  });

  test('the years of rows without one are asked album by album, once, and '
      'stopped by another search', () async {
    final (music, source) = build(
      (request) => MusicPage(
        matches: request.list == const MusicSearch('ghost')
            ? [_album(1), _album(2), _album(4, released: dated)]
            : [_album(9)],
      ),
    );
    source.dates.addAll({
      'deezer:album:1': const Released(2025),
      'deezer:album:9': const Released(1999),
    });
    source.gate = Completer<void>();
    music.search('ghost');
    await _settle();
    // One at a time.
    expect(source.datesAsked, ['deezer:album:1']);
    expect(music.releasedOf(music.current.matches.first), isNull);

    music.search('opeth');
    source.gate!.complete();
    source.gate = null;
    await _settle();
    await _settle();
    // Album 2 was never asked: the search it was for is gone.
    expect(source.datesAsked, ['deezer:album:1', 'deezer:album:9']);
    expect(music.releasedOf(_album(9)), const Released(1999));
    expect(music.facts['deezer:album:1']?.released, const Released(2025));
  });

  test('two songs of one album ask its year once, and a dated row asks '
      'nothing', () async {
    final (music, source) = build(
      (request) => MusicPage(
        matches: [
          _song(31, 'A', album: 3, released: null),
          _song(32, 'B', album: 3, released: null),
          _song(33, 'C', album: 4),
        ],
      ),
    );
    source.dates['deezer:album:3'] = const Released(2018, 6, 1);
    music
      ..setScope(MusicScope.songs)
      ..search('ghost');
    await _settle();
    await _settle();
    expect(source.datesAsked, ['deezer:album:3']);
    expect(music.current.matches.map((m) => music.releasedOf(m)?.year), [
      2018,
      2018,
      2020,
    ]);
  });

  test('a first page that fails says why and can be asked again; a later '
      'one keeps the rows', () async {
    final (music, source) = build(paged);
    source.failure = LookupFailure.offline;
    music.search('ghost');
    await _settle();
    expect(music.current.failure, LookupFailure.offline);
    expect(music.current.loaded, isFalse);
    source.failure = null;
    music.retry();
    await _settle();
    expect(music.current.failure, isNull);
    expect(music.current.matches, hasLength(25));

    source.failure = LookupFailure.other;
    music.more();
    await _settle();
    expect(music.current.moreFailed, isTrue);
    expect(music.current.matches, hasLength(25));
    // Scrolling does not ask again by itself.
    music.more();
    await _settle();
    expect(source.asked, hasLength(3));
    source.failure = null;
    music.retry();
    await _settle();
    expect(music.current.moreFailed, isFalse);
    expect(music.current.matches, hasLength(50));
  });

  group('songs with versions', () {
    const weeknd = ArtistHit(source: 'deezer:artist:5', name: 'The Weeknd');

    /// The Hills on three albums, the best-of first, undated as a search is.
    LookupMatch hills(int album) =>
        _song(100 + album, 'The Hills', album: album, released: null);
    void dates(_Scripted source) => source.dates.addAll({
      'deezer:album:1': const Released(2021),
      'deezer:album:2': const Released(2015),
      'deezer:album:3': const Released(2024),
    });
    String count(MusicLookupController music) =>
        musicCountLine(music, MusicScope.songs);

    test('a row shows the release found first, with no versions, until all '
        'of its releases are checked', () async {
      final (music, source) = build(
        (request) => MusicPage(
          matches: [
            hills(1),
            hills(2),
            hills(3),
            _song(9, 'Other', album: 9, released: null),
          ],
          total: 4,
        ),
      );
      dates(source);
      source.gate = Completer<void>();
      music
        ..setScope(MusicScope.songs)
        ..search('the hills');
      await _settle();
      SongGroup row() => music.songs.first;
      expect(count(music), '2 songs · Checking releases…');
      expect(row().shown.albumSource, 'deezer:album:1');
      expect(row().settled, isFalse);
      expect(row().original, isNull);
      expect(row().versions.map(row().badgeOf), everyElement(isNull));

      final seen = <(String?, bool)>[];
      music.addListener(
        () => seen.add((row().shown.albumSource, row().settled)),
      );
      source.gate!.complete();
      source.gate = null;
      for (var i = 0; i < 6; i++) {
        await _settle();
      }
      // The original and the count come at once, never one before the other.
      expect(seen.toSet(), {
        ('deezer:album:1', false),
        ('deezer:album:2', true),
      });
      expect(count(music), '2 songs, best match first');
      expect(row().versions.map(row().badgeOf), ['Original', null, null]);
      expect(source.datesAsked.last, 'deezer:album:9', reason: 'by rank');
    });

    test('a release that could not be asked about leaves the row without '
        'versions', () async {
      final (music, source) = build(
        (request) => MusicPage(matches: [hills(1), hills(2)]),
      );
      source.gate = Completer<void>();
      music
        ..setScope(MusicScope.songs)
        ..search('the hills');
      await _settle();
      source.gate!.completeError(const LookupException(LookupFailure.offline));
      await _settle();
      await _settle();
      expect(music.current.checking, isFalse);
      expect(music.songs.single.settled, isFalse);
      expect(count(music), '1 song');
    });

    test('the release picked stays the one its row shows', () async {
      final (music, source) = build(
        (request) => MusicPage(matches: [hills(1), hills(2)]),
      );
      dates(source);
      source.gate = Completer<void>();
      music
        ..setScope(MusicScope.songs)
        ..search('the hills');
      await _settle();
      music.hold(music.songs.single.shown.source);
      source.gate!.complete();
      for (var i = 0; i < 4; i++) {
        await _settle();
      }
      expect(music.songs.single.settled, isTrue);
      expect(music.songs.single.shown.albumSource, 'deezer:album:1');
      music.hold(null);
      expect(music.songs.single.shown.albumSource, 'deezer:album:2');
    });

    test('the list of versions counts them so far while a page is on its '
        'way', () async {
      final (music, source) = build(
        (request) => request.cursor == 0
            ? MusicPage(matches: [hills(1), hills(3)], next: 25)
            : MusicPage(matches: [hills(2)]),
      );
      dates(source);
      source.pageGate = Completer<void>();
      music
        ..setScope(MusicScope.songs)
        ..search('the hills');
      for (var i = 0; i < 4; i++) {
        await _settle();
      }
      music.openVersions(music.songs.single);
      expect(count(music), 'The Hills · 2 versions so far');
      expect(music.versions!.versions.map(music.versions!.badgeOf), [
        null,
        null,
      ]);
      source.pageGate!.complete();
      for (var i = 0; i < 4; i++) {
        await _settle();
      }
      expect(count(music), 'The Hills · 3 versions');
      expect(music.versions!.versions.map((m) => m.albumSource), [
        'deezer:album:2',
        'deezer:album:3',
        'deezer:album:1',
      ]);
      expect(music.canGoBack, isTrue);
      music.back();
      expect(music.versions, isNull);
      expect(music.canGoBack, isFalse);
    });

    test("an artist's songs count up while they load and are filtered; their "
        'versions wait for the last page', () async {
      final (music, source) = build(
        (request) => switch ((request.list, request.cursor)) {
          (MusicSearch(), _) => const MusicPage(artists: [weeknd]),
          (_, 0) => MusicPage(
            matches: [
              _song(1, 'The Hills', album: 1),
              _song(2, 'Often', album: 1),
            ],
            total: 4,
            next: 25,
          ),
          _ => MusicPage(
            matches: [
              _song(3, 'The Hills', album: 2),
              _song(4, 'Hills Again', album: 2),
            ],
            total: 4,
          ),
        },
      );
      source.pageGate = Completer<void>();
      music
        ..setScope(MusicScope.songs)
        ..search('weeknd')
        ..openArtist(weeknd);
      await _settle();
      expect(count(music), 'The Weeknd · Loading songs… 2 of 4');
      expect(music.songs.map((s) => s.settled), everyElement(isFalse));
      music.setFilter('hills');
      expect(music.songs.map((s) => s.title), ['The Hills']);

      source.pageGate!.complete();
      await _settle();
      expect(count(music), 'The Weeknd · 3 songs · 2 match');
      expect(music.songs.first.settled, isTrue);
      expect(music.songs.first.found, hasLength(2));
      music.setFilter('often');
      expect(count(music), 'The Weeknd · 3 songs · 1 match');
      music.setFilter('hillz');
      expect(count(music), 'The Weeknd · 3 songs · No matches');
      // The filter goes with the artist.
      music.closeArtist();
      expect(music.filter, '');
    });

    test('a page that fails leaves the songs so far and nothing told of '
        'them', () async {
      final (music, source) = build(
        (request) => MusicPage(
          matches: [_song(1, 'The Hills'), _song(2, 'The Hills', album: 2)],
          next: 25,
        ),
      );
      source.pageGate = Completer<void>();
      music
        ..setScope(MusicScope.songs)
        ..search('weeknd')
        ..openArtist(weeknd);
      await _settle();
      source.failure = LookupFailure.other;
      source.pageGate!.complete();
      await _settle();
      expect(music.current.moreFailed, isTrue);
      expect(count(music), 'The Weeknd · 1 song so far');
      expect(music.songs.single.settled, isFalse);
    });

    test('extended search replaces the songs and Back to standard brings '
        'them back as they were', () async {
      final (music, source) = build(
        (request) => MusicPage(
          matches: [_song(1, 'Hill Song'), _song(2, 'The Hills', album: 2)],
          artists: const [
            ArtistHit(
              source: 'deezer:artist:5',
              name: 'The Weeknd',
              pictureUrl: 'photo',
              albums: 87,
            ),
          ],
        ),
      );
      source.extended = (request) => MusicPage(
        matches: [_song(7, 'The Hills', album: 7)],
        artists: request.list is MusicSearch
            ? const [ArtistHit(source: 'itunes:artist:1', name: 'The Weeknd')]
            : const [],
      );
      music
        ..setScope(MusicScope.songs)
        ..search('the hills');
      await _settle();
      final standard = music.current;
      expect(music.offersExtended, isTrue);
      await music.extendedSearch();
      expect(source.asked.last.catalog, MusicCatalog.extended);
      expect(music.isExtended, isTrue);
      expect(music.offersExtended, isFalse);
      expect(music.songs.single.shown.source, 'deezer:track:7');
      expect(music.artists.single.source, 'itunes:artist:1');
      expect(music.artists.single.pictureUrl, 'photo');

      // An artist opened there is the second catalog's.
      music.openArtist(music.artists.single);
      await _settle();
      expect(source.asked.last.catalog, MusicCatalog.extended);
      expect(source.asked.last.list, isA<MusicArtist>());
      music.closeArtist();
      expect(music.isExtended, isTrue);
      expect(music.songs, hasLength(1));

      final asked = source.asked.length;
      music.backToStandard();
      expect(music.isExtended, isFalse);
      expect(music.current, same(standard));
      expect(music.songs.first.title, 'The Hills');
      expect(music.artists.single.source, 'deezer:artist:5');
      expect(source.asked, hasLength(asked));
      expect(music.offersExtended, isTrue);
    });

    test('other words and the Albums side leave the extended songs; a '
        'failure keeps the standard ones', () async {
      final (music, source) = build(
        (request) => MusicPage(matches: [_song(1, 'The Hills')]),
      );
      source.extended = (_) => MusicPage(matches: [_song(7, 'The Hills')]);
      music
        ..setScope(MusicScope.songs)
        ..search('the hills');
      await _settle();
      await music.extendedSearch();
      expect(music.isExtended, isTrue);
      music.search('often');
      await _settle();
      expect(music.isExtended, isFalse);
      expect(source.asked.last.catalog, MusicCatalog.standard);

      await music.extendedSearch();
      music.setScope(MusicScope.albums);
      await _settle();
      expect(music.isExtended, isFalse);
      expect(source.asked.last.catalog, MusicCatalog.standard);

      music.setScope(MusicScope.songs);
      music.search('starboy');
      await _settle();
      source.failure = LookupFailure.offline;
      await music.extendedSearch();
      expect(music.isExtended, isFalse);
      expect(music.current.extended, ExtendedSearch.failed);
      expect(music.offersExtended, isTrue);
      expect(music.songs, hasLength(1));
    });
  });

  test('an empty search clears everything', () async {
    final (music, _) = build(paged);
    music.search('ghost');
    await _settle();
    music.search('  ');
    expect(music.query, '');
    expect(music.current.matches, isEmpty);
    expect(music.artists, isEmpty);
    expect(music.current.loaded, isFalse);
  });
}
