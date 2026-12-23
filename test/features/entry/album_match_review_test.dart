import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/track_info.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/data/models/track.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/dev/fake_music.dart';
import 'package:library_app/features/entry/album_match_card.dart';
import 'package:library_app/features/entry/album_match_review_screen.dart';
import 'package:library_app/features/entry/entry_details_sheet.dart';
import 'package:library_app/widgets/app_buttons.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/music/music_tab.dart';
import 'package:library_app/features/settings/entry_view.dart';
import 'package:library_app/widgets/cached_image.dart';
import 'package:library_app/widgets/check_box_mark.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fonts.dart';
import '../../helpers/pump_app.dart';

const _match = 'fake:album:irish-pub-songs';
const _cover = 'fake://cover/square/$_match';

void main() {
  // Real text widths: the square test glyphs are far wider.
  setUpAll(loadAppFonts);
  late FakeLookupSource fake;

  setUp(() => fake = FakeLookupSource());

  /// The details of [album], open.
  Future<FixtureLibraryRepository> open(
    WidgetTester tester,
    Entry album, {
    OnlineMatches matches = OnlineMatches.none,
    DisplayPreferences? prefs,
  }) async {
    final repository = FixtureLibraryRepository(
      loadJson: () async => encodeLibrary(Library(entries: [album])),
      matches: matches,
    );
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showEntryDetailsSheet(context, album.id),
            child: const Text('Open'),
          ),
        ),
      ),
      repository: repository,
      prefs: prefs,
      lookupOverrides: fakeLookupOverrides(source: fake),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return repository;
  }

  /// Scrolls the Review screen, whose list builds only what is near, until
  /// [label] is there.
  Future<void> reach(WidgetTester tester, String label) async {
    if (find.text(label).evaluate().isNotEmpty) return;
    await tester.scrollUntilVisible(
      find.text(label),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await reach(tester, label);
    final finder = find.text(label).last;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Entry stored(FixtureLibraryRepository repo) => repo.current!.entries.single;

  bool ticked(WidgetTester tester, String label) => tester
      .widget<CheckBoxMark>(
        find.descendant(
          of: find
              .ancestor(of: find.text(label), matching: find.byType(Row))
              .first,
          matching: find.byType(CheckBoxMark),
        ),
      )
      .checked;

  final titles = [for (final t in irishPubSongs().tracks!) t.title];

  group('the card in the details (Entry › Details: album, possible match)', () {
    testWidgets('shows the match and its evidence, and nothing is written', (
      tester,
    ) async {
      final album = irishPubSongs();
      final repo = await open(tester, album);
      expect(find.text('Possible online match'), findsOneWidget);
      expect(find.text('Various Artists · 1999 · 16 tracks'), findsOneWidget);
      expect(find.text('14 of 16 tracks match'), findsOneWidget);
      expect(find.text('16 · added by hand'), findsOneWidget);
      expect(find.text('Not linked online.'), findsNothing);
      expect(
        tester.getTopLeft(find.byType(AlbumMatchCard)).dy,
        lessThan(tester.getTopLeft(find.text('STATUS')).dy),
      );
      expect(stored(repo), album);
      expect(repo.currentMatches, OnlineMatches.none);
    });

    testWidgets('the suggested cover is never the album\'s', (tester) async {
      await open(
        tester,
        irishPubSongs(),
        prefs: const DisplayPreferences(
          musicViewByTab: {MusicTab.albums: EntryView.grid},
        ),
      );
      final shown = [
        for (final image in tester.widgetList<CachedImage>(
          find.byType(CachedImage),
        ))
          (image.width, image.url),
      ];
      expect(shown.where((image) => image.$2 == _cover), [(52, _cover)]);
    });

    testWidgets('Not this one declines it for good, and the card goes', (
      tester,
    ) async {
      final repo = await open(tester, irishPubSongs());
      await tap(tester, 'Not this one');
      expect(find.text('Possible online match'), findsNothing);
      expect(find.text('Not linked online.'), findsOneWidget);
      expect(repo.currentMatches.declined, {
        'music/irish-pub-songs-various-artists': [_match],
      });
      expect(stored(repo).source, isNull);
    });

    testWidgets('Stop suggesting ends it; Find online match… is the way '
        'back', (tester) async {
      final repo = await open(tester, irishPubSongs());
      await tap(tester, 'Stop suggesting for this album');
      expect(find.text('Possible online match'), findsNothing);
      expect(repo.currentMatches.noSuggestions, [
        'music/irish-pub-songs-various-artists',
      ]);
      await tap(tester, 'Find online match…');
      expect(find.text('Is this the same album?'), findsOneWidget);
      expect(find.text('Stop suggesting'), findsNothing, reason: 'it is');
    });

    testWidgets('a linked album and one with stopped suggestions are not '
        'looked for', (tester) async {
      await open(
        tester,
        irishPubSongs(),
        matches: OnlineMatches.none.stop(
          'music/irish-pub-songs-various-artists',
        ),
      );
      expect(find.text('Not linked online.'), findsOneWidget);
      expect(fake.calls.where((c) => c.startsWith('titled')), isEmpty);
    });

    testWidgets('a linked album shows neither', (tester) async {
      await open(tester, irishPubSongs().copyWith(source: 'fake:x'));
      expect(find.text('Not linked online.'), findsNothing);
      expect(find.text('Possible online match'), findsNothing);
      // Its own list still wins over the fetched one.
      expect(find.text('16 · added by hand'), findsOneWidget);
      expect(find.text('Edit tracks'), findsOneWidget);
      expect(fake.calls.where((c) => c.startsWith('tracks')), isEmpty);
    });
  });

  group('the Review screen (Entry › Album match review)', () {
    testWidgets('compares the two and marks the differences', (tester) async {
      final repo = await open(
        tester,
        irishPubSongs(ratings: const {'Whiskey in the Jar': 9}),
      );
      await tap(tester, 'Review…');
      expect(find.text('YOUR ALBUM'), findsOneWidget);
      expect(find.text('ONLINE MATCH'), findsOneWidget);
      expect(find.text('1999 · 16 tracks · 1 rated'), findsOneWidget);
      expect(find.text('1999 · 16 tracks'), findsOneWidget);
      expect(
        find.text('14 of 16 tracks match. Differences are marked in orange.'),
        findsOneWidget,
      );
      expect(find.text("Online: Dirty Ol' Town"), findsOneWidget);
      expect(find.text('Molly Malone').hitTestable(), findsNothing);
      await tap(tester, '12 more');
      expect(find.text('Not on the online album'), findsNWidgets(2));
      await tap(tester, 'Show fewer');
      expect(find.text('Not on the online album'), findsNothing);
      // No cover of its own: nothing to keep.
      await reach(tester, 'Keep my track list and ratings');
      expect(find.text('Keep my cover'), findsNothing);
      expect(
        find.text('Your 16 tracks and 1 rating stay as you entered them.'),
        findsOneWidget,
      );
      expect(ticked(tester, 'Keep my track list and ratings'), isTrue);
      await tester.drag(find.byType(ListView).last, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Possible online match'), findsOneWidget);
      expect(stored(repo).source, isNull);
      expect(repo.currentMatches, OnlineMatches.none);
    });

    for (final (keepCover, keepTracks) in const [
      (true, true),
      (true, false),
      (false, true),
      (false, false),
    ]) {
      testWidgets('Connect with the cover ${keepCover ? 'kept' : 'replaced'} '
          'and the tracks ${keepTracks ? 'kept' : 'replaced'}', (tester) async {
        const file = 'repo:music/irish-pub-songs-various-artists.jpg';
        final album = irishPubSongs(
          coverFrom: file,
          ratings: const {'Whiskey in the Jar': 9, 'Dirty Old Town': 8},
        );
        final repo = await open(tester, album);
        await tap(tester, 'Review…');
        await reach(tester, 'Keep my cover');
        expect(ticked(tester, 'Keep my cover'), isTrue);
        if (!keepCover) await tap(tester, 'Keep my cover');
        if (!keepTracks) await tap(tester, 'Keep my track list and ratings');
        expect(find.textContaining('can’t be moved'), findsNothing);
        expect(stored(repo).source, isNull, reason: 'not before Connect');
        await tap(tester, 'Connect');
        final after = stored(repo);
        expect(after.source, _match);
        expect(after.coverFrom, keepCover ? file : null);
        expect(after.coverKeepMine, keepCover ? true : null);
        expect(
          after.tracks,
          keepTracks
              ? album.tracks
              : const [
                  Track(
                    title: 'Whiskey in the Jar',
                    id: 'fake:track:fake-album-irish-pub-songs:2',
                    rating: 9,
                  ),
                  Track(
                    title: "Dirty Ol' Town",
                    id: 'fake:track:fake-album-irish-pub-songs:4',
                    rating: 8,
                  ),
                ],
        );
        expect(find.text('Is this the same album?'), findsNothing);
        expect(find.text('Possible online match'), findsNothing);
        expect(
          find.text(keepTracks ? 'Edit tracks' : '2 of 16 rated'),
          findsOneWidget,
        );
      });
    }

    testWidgets('a picked cover is not kept unless asked for', (tester) async {
      final repo = await open(
        tester,
        irishPubSongs(coverFrom: 'deezer:album:9'),
      );
      await tap(tester, 'Review…');
      await reach(tester, 'Keep my cover');
      expect(ticked(tester, 'Keep my cover'), isFalse);
      await tap(tester, 'Keep my cover');
      await tap(tester, 'Connect');
      expect(stored(repo).coverFrom, 'deezer:album:9');
      expect(stored(repo).coverKeepMine, isNull);
    });

    testWidgets('a rating with no counterpart is said before Connect', (
      tester,
    ) async {
      final repo = await open(
        tester,
        irishPubSongs(ratings: const {'The Parting Glass': 7, 'Danny Boy': 6}),
      );
      await tap(tester, 'Review…');
      const line = '1 rating can’t be moved: The Parting Glass';
      expect(find.text(line), findsNothing);
      await tap(tester, 'Keep my track list and ratings');
      expect(find.text(line), findsOneWidget);
      await tap(tester, 'Connect');
      expect(stored(repo).tracks!.map((t) => t.title), ['Danny Boy']);
    });

    testWidgets('rated tracks alone move to the match\'s ids with no box', (
      tester,
    ) async {
      final repo = await open(
        tester,
        irishPubSongs().copyWith(
          tracks: const [Track(title: 'Danny Boy', id: 'mb:1', rating: 6)],
        ),
      );
      expect(find.text('1 of 1 rated track matches'), findsOneWidget);
      await tap(tester, 'Review…');
      expect(find.text('Keep my track list and ratings'), findsNothing);
      await tap(tester, 'Connect');
      expect(stored(repo).tracks, const [
        Track(
          title: 'Danny Boy',
          id: 'fake:track:fake-album-irish-pub-songs:8',
          rating: 6,
        ),
      ]);
    });

    testWidgets('Not this one and Stop suggesting answer and close', (
      tester,
    ) async {
      final repo = await open(tester, irishPubSongs());
      await tap(tester, 'Review…');
      await tap(tester, 'Stop suggesting');
      expect(find.text('Is this the same album?'), findsNothing);
      expect(repo.currentMatches.noSuggestions, hasLength(1));
      await tap(tester, 'Find online match…');
      await tap(tester, 'Not this one');
      expect(find.text('Is this the same album?'), findsNothing);
      expect(repo.currentMatches.declined.values.single, [_match]);
      expect(stored(repo).source, isNull);
    });

    testWidgets('the footer is four buttons in two rows, and the last box '
        'scrolls clear of it', (tester) async {
      await open(tester, irishPubSongs(coverFrom: 'repo:music/a.jpg'));
      await tap(tester, 'Review…');
      final screen = find.byType(AlbumMatchReviewScreen);
      expect(
        find.descendant(of: screen, matching: find.byType(TextButton)),
        findsNothing,
      );
      Rect drawn(String label) => tester.getRect(
        find.descendant(
          of: find.widgetWithText(AppButton, label),
          matching: find.byType(Material),
        ),
      );
      final decline = drawn('Not this one');
      final connect = drawn('Connect');
      final another = drawn('Look for another…');
      final stop = drawn('Stop suggesting');
      for (final button in [decline, connect]) {
        expect(button.height, 48);
      }
      for (final button in [another, stop]) {
        expect(button.height, 44);
      }
      for (final button in [connect, another, stop]) {
        expect(button.width, decline.width);
      }
      expect(connect.left - decline.right, 10);
      expect(stop.left - another.right, 10);
      expect(another.top - decline.bottom, 10);
      expect(tester.getRect(screen).bottom - another.bottom, 30);

      await tester.drag(
        find.descendant(of: screen, matching: find.byType(ListView)),
        const Offset(0, -2000),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .getRect(find.text('Your 16 tracks stay as you entered them.'))
            .bottom,
        lessThan(decline.top - 12),
      );
    });

    testWidgets('Look for another… opens the album lookup, and the pick '
        'comes back as the candidate', (tester) async {
      final repo = await open(tester, irishPubSongs());
      await tap(tester, 'Review…');
      await tap(tester, 'Look for another…');
      expect(find.text('Find online match'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Irish Pub Songs'), findsOneWidget);
      expect(find.text('Songs'), findsNothing);
      expect(find.text('Movies'), findsNothing);
      expect(find.text('Extended search'), findsOneWidget);
      final year = find.textContaining('2012');
      await tester.tap(year.first);
      await tester.pumpAndSettle();
      expect(find.text('Is this the same album?'), findsOneWidget);
      expect(find.text('2012 · 4 tracks'), findsOneWidget);
      expect(
        find.text('1 of 16 tracks match. Differences are marked in orange.'),
        findsOneWidget,
      );
      await tap(tester, 'Connect');
      expect(stored(repo).source, 'fake:album:irish-pub-songs-2012');
      expect(stored(repo).tracks!.map((t) => t.title), titles);
    });

    testWidgets('without a clear winner Find online match… opens the lookup; '
        'closing it links nothing', (tester) async {
      fake = FakeLookupSource(titled: const []);
      final repo = await open(tester, irishPubSongs());
      await tap(tester, 'Find online match…');
      expect(find.text('Find online match'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Not linked online.'), findsOneWidget);
      expect(find.text('Find online match…'), findsOneWidget);
      expect(stored(repo).source, isNull);
    });

    testWidgets('a match whose tracks do not load can still be linked with '
        'both kept', (tester) async {
      fake = _NoTracks();
      final repo = await open(tester, irishPubSongs());
      await tap(tester, 'Find online match…');
      await tester.tap(find.textContaining('1999').last);
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t load the track list.'), findsOneWidget);
      FilledButton connect() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Connect'),
      );
      expect(connect().onPressed, isNotNull);
      await tap(tester, 'Keep my track list and ratings');
      expect(connect().onPressed, isNull, reason: 'no list to replace it');
      await tap(tester, 'Keep my track list and ratings');
      await tap(tester, 'Connect');
      expect(stored(repo).source, _match);
    });

    testWidgets('large text fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, irishPubSongs(coverFrom: 'repo:music/a.jpg'));
      await tap(tester, 'Review…');
      expect(find.byType(AlbumMatchReviewScreen), findsOneWidget);
      await reach(tester, 'Keep my track list and ratings');
    });
  });
}

/// Finds albums but cannot list their tracks.
class _NoTracks extends FakeLookupSource {
  @override
  Future<List<TrackInfo>> albumTracks(String albumSource) async =>
      throw const LookupException(LookupFailure.offline);
}
