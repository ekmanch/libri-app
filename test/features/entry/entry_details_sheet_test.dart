import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/movie_dates.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/models/release_dates.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/features/entry/entry_details_sheet.dart';
import 'package:library_app/features/entry/public_rating_line.dart';
import 'package:library_app/features/entry/rating_sheet.dart';
import 'package:library_app/data/lookup/public_rating.dart';
import 'package:library_app/widgets/bordered_row.dart';
import 'package:library_app/widgets/cover_placeholder.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/settings/entry_view.dart';
import 'package:library_app/widgets/segmented_control.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/slow_save_repository.dart';

const _mummy = 'movies/the-mummy-1999';

class _Opener extends StatelessWidget {
  const _Opener(this.entryId);
  final String entryId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => showEntryDetailsSheet(context, entryId),
          child: const Text('Open'),
        ),
      ),
    );
  }
}

void main() {
  Future<ProviderContainer> open(
    WidgetTester tester, {
    String entryId = _mummy,
    List<Override>? lookupOverrides,
    Library? library,
  }) async {
    final container = await pumpApp(
      tester,
      _Opener(entryId),
      lookupOverrides: lookupOverrides,
      library: library,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return container;
  }

  FixtureLibraryRepository repo(ProviderContainer c) =>
      c.read(libraryRepositoryProvider) as FixtureLibraryRepository;

  Finder inSegments(String label) => find.descendant(
    of: find.byType(StatusSegmentedControl),
    matching: find.text(label),
  );

  testWidgets('shows kind, title, creator, rating, note, about, tags, plans', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('MOVIE · 1999'), findsOneWidget);
    expect(find.text('The Mummy'), findsOneWidget);
    expect(find.text('Stephen Sommers'), findsOneWidget);
    expect(find.text('9 / 10'), findsOneWidget);
    expect(find.text('NOTE'), findsOneWidget);
    expect(find.text('Perfect October comfort film.'), findsOneWidget);
    expect(find.text('ABOUT'), findsOneWidget);
    expect(find.text('#adventure'), findsOneWidget);
    expect(find.text('In plans'), findsOneWidget);
    expect(find.text('Halloween 2026'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.byType(CoverPlaceholder), findsNothing);
  });

  for (final (setting, shown) in [
    (ReleaseDates.both, findsOneWidget),
    (ReleaseDates.cinema, findsNothing),
  ]) {
    testWidgets('a movie with both dates recorded shows them under Both only '
        '(${setting.label})', (tester) async {
      const dates = MovieDates(
        cinema: Released(2026, 12, 18),
        digital: Released(2027, 2),
      );
      // The dates are kept by lookup id: give The Mummy one.
      final fixture = loadFixture();
      final mummy = fixture
          .entryById(_mummy)!
          .copyWith(source: 'tmdb:movie:564');
      final library = fixture.copyWith(
        entries: [for (final e in fixture.entries) e.id == _mummy ? mummy : e],
      );
      await pumpApp(
        tester,
        const _Opener(_mummy),
        library: library,
        settings: AppSettings(releaseDates: setting),
        lookupOverrides: fakeLookupOverrides(
          movieDates: MemoryMovieDateStore({'tmdb:movie:564': dates}),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('In cinemas Dec 18 · Digital Feb 2027'), shown);
    });
  }

  testWidgets('a tag in more than one category shows its roles here, and a '
      'creator\'s tag its follow state', (tester) async {
    await open(tester, entryId: 'movies/million-dollar-baby-2004');
    // Eastwood is followed as a director (on by default); actors are off
    // until ticked.
    expect(
      find.text('#clint-eastwood · Director, Actor · Following'),
      findsOneWidget,
    );
    expect(find.text('#hilary-swank · Follow'), findsOneWidget);
    expect(find.text('#drama'), findsOneWidget);
  });

  testWidgets('a tag picked in one of its categories shows that one', (
    tester,
  ) async {
    await open(tester, entryId: 'movies/the-good-the-bad-and-the-ugly-1966');
    expect(find.text('#clint-eastwood · Actor · Follow'), findsOneWidget);
  });

  testWidgets('tapping the follow mark toggles the follow', (tester) async {
    final container = await open(
      tester,
      entryId: 'movies/million-dollar-baby-2004',
    );
    await tester.ensureVisible(find.text('#hilary-swank · Follow'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#hilary-swank · Follow'));
    await tester.pumpAndSettle();
    expect(find.text('#hilary-swank · Following'), findsOneWidget);
    var settings = await container
        .read(libraryRepositoryProvider)
        .loadSettings();
    expect(settings.followedOf(FollowKind.actors), {'hilary-swank'});
    await tester.tap(
      find.text('#clint-eastwood · Director, Actor · Following'),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('#clint-eastwood · Director, Actor · Follow'),
      findsOneWidget,
    );
    settings = await container.read(libraryRepositoryProvider).loadSettings();
    expect(settings.unfollowedOf(FollowKind.directors), {'clint-eastwood'});
  });

  testWidgets('empty note and about are left out; no plans says so', (
    tester,
  ) async {
    await open(tester, entryId: 'movies/dune-part-two-2024');
    expect(find.text('NOTE'), findsNothing);
    expect(find.text('ABOUT'), findsNothing);
    expect(find.text('Not in any plan'), findsOneWidget);
  });

  testWidgets('a book shows its page count under the author', (tester) async {
    await open(tester, entryId: 'books/dracula-1897');
    expect(find.text('Bram Stoker'), findsOneWidget);
    expect(find.text('418 pages'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('418 pages')).dy,
      greaterThan(tester.getBottomLeft(find.text('Bram Stoker')).dy),
    );
  });

  testWidgets('a book without a page count leaves the line out', (
    tester,
  ) async {
    await open(tester, entryId: 'books/a-christmas-carol-1843');
    expect(find.text('Charles Dickens'), findsOneWidget);
    expect(find.textContaining('pages'), findsNothing);
  });

  testWidgets('a photo view shows the cover spot', (tester) async {
    final container = await pumpApp(tester, const _Opener(_mummy));
    container
        .read(displayPreferencesProvider.notifier)
        .setView(MediaType.movies, EntryView.grid);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(CoverPlaceholder), findsOneWidget);
  });

  testWidgets('a song offers only Want and Done', (tester) async {
    await open(tester, entryId: 'music/human-fly-the-cramps');
    expect(find.text('SONG · 1981'), findsOneWidget);
    expect(find.text('The Cramps · Bad Music for Bad People'), findsOneWidget);
    expect(inSegments('Want'), findsOneWidget);
    expect(inSegments('Done'), findsOneWidget);
    expect(inSegments('In progress'), findsNothing);
    expect(inSegments('DNF'), findsNothing);
  });

  group('album tracks (Music › Album with track ratings)', () {
    const dirt = 'music/dirt-alice-in-chains';

    testWidgets('a cached track list is numbered, rated and collapsible', (
      tester,
    ) async {
      final container = await open(tester, entryId: dirt);
      expect(find.text('ALBUM · 1992'), findsOneWidget);
      expect(find.text('Album rating'), findsOneWidget);
      expect(find.text('TRACKS'), findsOneWidget);
      expect(find.text('3 of 13 rated'), findsOneWidget);
      expect(find.text('Them Bones'), findsOneWidget);
      expect(
        find.text('9 / 10'),
        findsNWidgets(2),
      ); // Them Bones, Down in a Hole.
      expect(find.text('Rate'), findsNWidgets(3));
      expect(find.text('Would?'), findsNothing);
      await tester.ensureVisible(find.text('Show all 13 tracks'));
      await tester.tap(find.text('Show all 13 tracks'));
      await tester.pumpAndSettle();
      expect(find.text('Would?'), findsOneWidget);
      expect(find.text('Show all 13 tracks'), findsNothing);

      await tester.ensureVisible(find.text('Dam That River'));
      await tester.tap(find.text('Dam That River'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('5 out of 10'));
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      final tracks = repo(container).current!.entryById(dirt)!.tracks!;
      expect(tracks.length, 4);
      expect(tracks.last.title, 'Dam That River');
      expect(tracks.last.id, 'deezer:track:1016551');
      expect(tracks.last.rating, 5);
      expect(find.text('4 of 13 rated'), findsOneWidget);

      await tester.ensureVisible(find.text('Rooster'));
      await tester.tap(find.text('Rooster'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear rating'));
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(
        repo(container).current!.entryById(dirt)!.tracks!.map((t) => t.title),
        ['Them Bones', 'Down in a Hole', 'Dam That River'],
      );
    });

    testWidgets('an album the source has no list for shows the rated ones', (
      tester,
    ) async {
      await open(tester, entryId: 'music/master-of-puppets-metallica');
      expect(find.text('1 rated'), findsOneWidget);
      expect(find.text('Master of Puppets'), findsNWidgets(2)); // Title, track.
      expect(
        find.text('No track list was found for this album.'),
        findsOneWidget,
      );
      expect(find.text('Rate'), findsNothing);
    });

    testWidgets('a list that could not be loaded says so, with Retry', (
      tester,
    ) async {
      await open(
        tester,
        entryId: 'music/master-of-puppets-metallica',
        lookupOverrides: fakeLookupOverrides(failure: LookupFailure.offline),
      );
      expect(find.text('Couldn\u2019t load the track list.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('1 rated'), findsOneWidget);
      expect(find.text('Master of Puppets'), findsNWidgets(2)); // Title, track.
      expect(find.text('Loading the track list\u2026'), findsNothing);
    });

    testWidgets('an album without an online match gets its tracks by hand', (
      tester,
    ) async {
      const album = 'music/kind-of-blue-miles-davis';
      // The editor's fields in order: a title and a length per row, then
      // the paste box.
      Finder field(String label) {
        final fields = find.byType(EditableText);
        final row = RegExp(r'Track (\d) (title|length)').firstMatch(label);
        if (row == null) return fields.last;
        final at = (int.parse(row.group(1)!) - 1) * 2;
        return fields.at(row.group(2) == 'title' ? at : at + 1);
      }

      final container = await open(
        tester,
        entryId: album,
        library: loadFixture(),
      );
      expect(
        find.text(
          'This album has no online match, so its tracks aren\u2019t looked '
          'up.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining(RegExp(r'\d rated')), findsNothing);

      await tester.ensureVisible(find.text('Add tracks manually'));
      await tester.tap(find.text('Add tracks manually'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No tracks yet. Add them one by one, or paste a whole list below.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('+ Add track'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Track 1 title'), 'So What');
      await tester.enterText(field('Track 1 length'), '922');
      await tester.enterText(
        field('Paste a track list'),
        '2. Freddie Freeloader 9:46\n3. Blue in Green (5:37)',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Add 2 tracks'));
      await tester.tap(find.text('Add 2 tracks'));
      await tester.pumpAndSettle();
      expect(find.text('Add from paste'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      List<(int?, String, String?, int?)> stored() => [
        for (final t
            in repo(container).current!.entryById(album)!.tracks ?? const [])
          (t.n, t.title, t.length, t.rating),
      ];
      expect(stored(), [
        (1, 'So What', '9:22', null),
        (2, 'Freddie Freeloader', '9:46', null),
        (3, 'Blue in Green', '5:37', null),
      ]);
      expect(find.text('3 · added by hand'), findsOneWidget);
      expect(find.text('5:37'), findsOneWidget);

      // A rating sits on its track and follows a rename.
      await tester.ensureVisible(find.text('Blue in Green'));
      await tester.tap(find.text('Blue in Green'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('9 out of 10'));
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(stored().last, (3, 'Blue in Green', '5:37', 9));

      await tester.ensureVisible(find.text('Edit tracks'));
      await tester.tap(find.text('Edit tracks'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Track 3 title'), 'Blue in Green (take 5)');
      await tester.tap(find.byTooltip('Remove track 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(stored(), [
        (1, 'So What', '9:22', null),
        (2, 'Blue in Green (take 5)', '5:37', 9),
      ]);

      // Back with changes asks; saving with no titled rows stores none.
      await tester.ensureVisible(find.text('Edit tracks'));
      await tester.tap(find.text('Edit tracks'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove track 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove track 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(repo(container).current!.entryById(album)!.tracks, isNull);
      expect(find.text('Add tracks manually'), findsOneWidget);
    });

    testWidgets('a rating stored under another id still shows, by title', (
      tester,
    ) async {
      // The fixture's Dirt ratings carry "mb:" ids; the fake list has
      // Deezer ids.
      await open(tester, entryId: dirt);
      expect(find.text('3 of 13 rated'), findsOneWidget);
      expect(
        find.text('9 / 10'),
        findsNWidgets(2),
      ); // Them Bones, Down in a Hole.
      expect(find.text('10 / 10'), findsNWidgets(2)); // Album, Rooster.
    });

    testWidgets('a song has no track list', (tester) async {
      await open(tester, entryId: 'music/human-fly-the-cramps');
      expect(find.text('TRACKS'), findsNothing);
      expect(find.text('Rating'), findsOneWidget);
    });
  });

  testWidgets('changing the status applies at once', (tester) async {
    final container = await open(tester);
    await tester.tap(inSegments('Want'));
    await tester.pumpAndSettle();
    expect(
      repo(container).current!.entryById(_mummy)!.status,
      EntryStatus.want,
    );
  });

  testWidgets('the rating picker sets and clears the rating', (tester) async {
    final container = await open(tester);
    await tester.tap(find.text('9 / 10'));
    await tester.pumpAndSettle();
    expect(find.text('Rating'), findsWidgets);
    expect(find.text('1 is the lowest'), findsOneWidget);
    expect(find.bySemanticsLabel('9 out of 10'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('5 out of 10'));
    await tester.pump();
    expect(find.text('5 / 10'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(repo(container).current!.entryById(_mummy)!.rating, 5);
    expect(find.text('5 / 10'), findsOneWidget);

    await tester.tap(find.text('5 / 10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear rating'));
    await tester.pump();
    expect(find.text('Not rated'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(repo(container).current!.entryById(_mummy)!.rating, isNull);
    expect(find.text('Not rated'), findsOneWidget);
  });

  testWidgets('dismissing the rating picker changes nothing', (tester) async {
    final container = await open(tester);
    await tester.tap(find.text('9 / 10'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('2 out of 10'));
    await tester.tapAt(const Offset(195, 40)); // The scrim above the sheet.
    await tester.pumpAndSettle();
    expect(repo(container).current!.entryById(_mummy)!.rating, 9);
  });

  testWidgets('add to plan toggles plan items and marks repeats', (
    tester,
  ) async {
    final container = await open(tester);
    await tester.ensureVisible(find.text('Add to plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to plan'));
    await tester.pumpAndSettle();
    expect(find.text('Add to plan'), findsWidgets);
    await tester.ensureVisible(find.text('Christmas 2026'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Christmas 2026'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Christmas 2026'));
    await tester.pumpAndSettle();
    final christmas = repo(container).current!.planById('christmas-2026')!;
    final item = christmas.itemFor(_mummy)!;
    expect(item.repeat, isTrue); // The Mummy is already done.
    expect(item.done, isFalse);

    await tester.tap(find.bySemanticsLabel('Halloween 2026'));
    await tester.pumpAndSettle();
    expect(
      repo(container).current!.planById('halloween-2026')!.itemFor(_mummy),
      isNull,
    );
    expect(
      find.text('New plan'),
      findsOneWidget,
    ); // The Library › Add to plan link.
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text('Christmas 2026'), findsOneWidget); // Now in the sheet.
  });

  testWidgets('delete asks first, names the plans, then closes the sheet', (
    tester,
  ) async {
    final container = await open(tester);
    await tester.ensureVisible(find.text('Delete'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete The Mummy?'), findsOneWidget);
    expect(
      find.text(
        'It will be removed from your library and from the plan '
        'Halloween 2026.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo(container).current!.entryById(_mummy), isNotNull);
    expect(find.text('The Mummy'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Delete')),
    );
    await tester.pumpAndSettle();
    expect(repo(container).current!.entryById(_mummy), isNull);
    expect(find.text('The Mummy'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('delete with a slow save closes only the sheet', (tester) async {
    // The GitHub repository publishes the change before its apply returns.
    // The sheet closed itself on seeing the entry gone and then the delete
    // handler popped again, taking the screen underneath with it.
    final slow = SlowSaveRepository(
      FixtureLibraryRepository(
        loadJson: () async => encodeLibrary(loadFixture()),
      ),
    );
    await pumpApp(tester, const _Opener(_mummy), repository: slow);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Delete')),
    );
    // The dialog closes and the change is published; the sheet sees the
    // entry gone in the next frame; the save completes while the sheet is
    // still closing.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(slow.delay);
    await tester.pumpAndSettle();
    expect(find.text('The Mummy'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
    expect(slow.inner.current!.entryById(_mummy), isNull);
  });

  testWidgets('edit opens the form and the sheet shows the saved change', (
    tester,
  ) async {
    final container = await open(tester);
    await tester.ensureVisible(find.text('Edit'));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit entry'), findsOneWidget);
    final title = find.widgetWithText(TextField, 'The Mummy');
    expect(title, findsOneWidget);
    await tester.enterText(title, 'The Mummy (1999)');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final entry = repo(container).current!.entryById(_mummy)!;
    expect(entry.title, 'The Mummy (1999)');
    expect(entry.rating, 9);
    expect(entry.tags, ['adventure', 'lighthearted', 'halloween', 'favorite']);
    expect(find.text('The Mummy (1999)'), findsOneWidget);
    expect(find.text('Edit entry'), findsNothing);
  });

  group('public rating', () {
    Finder ratingRow() => find.ancestor(
      of: find.byType(PublicRatingLine),
      matching: find.byType(BorderedRow),
    );

    testWidgets('a line under Rating, your own rating still on the right', (
      tester,
    ) async {
      await open(tester);
      expect(find.byType(PublicRatingLine), findsOneWidget);
      expect(find.text('7.0'), findsOneWidget);
      expect(find.text('/ 10'), findsOneWidget);
      expect(find.text('9 / 10'), findsOneWidget);
      // No source name on the line.
      expect(find.text('TMDB'), findsNothing);
      // The line sits under the label, your rating centered on the two.
      final label = tester.getRect(find.text('Rating'));
      final line = tester.getRect(find.byType(PublicRatingLine));
      expect(line.top - label.bottom, 4);
      final block = label.expandToInclude(line);
      expect(
        tester.getRect(find.text('9 / 10')).center.dy,
        moreOrLessEquals(block.center.dy, epsilon: 0.5),
      );
      expect(
        tester.getSemantics(ratingRow()).label,
        contains('Public rating 7.0 out of 10, TMDB'),
      );
    });

    testWidgets('a long press shows the source beside the score and moves '
        'nothing; it goes after a moment', (tester) async {
      await open(tester);
      final before = tester.getRect(ratingRow());
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('7.0')),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      expect(find.text('TMDB'), findsOneWidget);
      expect(tester.getRect(ratingRow()), before);
      final scale = tester.getRect(find.text('/ 10'));
      final tip = tester.getRect(find.text('TMDB'));
      // The gap, then the tooltip's border and padding.
      expect(
        tip.left,
        moreOrLessEquals(
          scale.right + PublicRatingLine.tipGap + 11,
          epsilon: 0.5,
        ),
      );
      expect(tip.center.dy, moreOrLessEquals(scale.center.dy, epsilon: 1));
      await gesture.up();
      await tester.pump();
      expect(find.text('TMDB'), findsOneWidget);
      await tester.pump(PublicRatingLine.tipLinger);
      await tester.pump();
      expect(find.text('TMDB'), findsNothing);
      // The long press rated nothing.
      expect(find.byType(RatingSheet), findsNothing);
    });

    testWidgets('a fallback says what its number means', (tester) async {
      await open(
        tester,
        entryId: 'games/hades-2020',
        lookupOverrides: fakeLookupOverrides(
          source: FakeLookupSource(
            ratingsBySource: const {
              'Hades': PublicRating(
                score: 92,
                scale: 100,
                source: 'Steam',
                detail: '92% positive',
              ),
            },
          ),
        ),
      );
      expect(find.text('92'), findsOneWidget);
      expect(find.text('/ 100'), findsOneWidget);
      await tester.longPress(find.text('92'));
      await tester.pump();
      expect(find.text('Steam, 92% positive'), findsOneWidget);
      await tester.pump(PublicRatingLine.tipLinger);
    });

    testWidgets('a tap on the line still opens the rating picker', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('7.0'));
      await tester.pumpAndSettle();
      expect(find.byType(RatingSheet), findsOneWidget);
    });

    testWidgets('no rating anywhere: the row as it was, no placeholder', (
      tester,
    ) async {
      await open(
        tester,
        lookupOverrides: fakeLookupOverrides(
          source: FakeLookupSource(ratingsBySource: const {'The Mummy': null}),
        ),
      );
      expect(find.byType(PublicRatingLine), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final row = find.ancestor(
        of: find.text('Rating'),
        matching: find.byType(BorderedRow),
      );
      expect(tester.getSize(row).height, 48);
    });

    testWidgets('the sheet does not wait for it, and a failed lookup shows '
        'no line', (tester) async {
      await open(
        tester,
        lookupOverrides: fakeLookupOverrides(failure: LookupFailure.offline),
      );
      expect(find.text('The Mummy'), findsOneWidget);
      expect(find.byType(PublicRatingLine), findsNothing);
    });

    testWidgets('music has no public rating', (tester) async {
      await open(tester, entryId: 'music/dirt-alice-in-chains');
      expect(find.text('Album rating'), findsOneWidget);
      expect(find.byType(PublicRatingLine), findsNothing);
    });
  });
}
