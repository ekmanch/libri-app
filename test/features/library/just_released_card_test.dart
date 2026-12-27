import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/movie_dates.dart';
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
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/features/library/just_released_card.dart';
import 'package:library_app/features/library/library_home_screen.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/upcoming/just_released_state.dart';
import 'package:library_app/widgets/lifted_card.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

Entry _entry(
  String id,
  String title,
  MediaType type,
  String released, {
  List<Season>? seasons,
  EntryKind? kind,
}) => Entry(
  id: id,
  type: type,
  title: title,
  released: seasons == null ? Released.parse(released) : null,
  status: EntryStatus.want,
  added: DateTime(2026, 1, 1),
  seasons: seasons,
  kind: kind,
);

void main() {
  final today = DateTime(2026, 12, 5);
  final library = Library(
    entries: [
      _entry(
        'books/berserk-43',
        'Berserk Vol. 43',
        MediaType.books,
        '2026-11-24',
      ),
      _entry(
        'movies/cliff-booth',
        'The Further Mis-Adventures of Cliff Booth',
        MediaType.movies,
        '2026-11-24',
      ),
      _entry(
        'games/rayman',
        'Rayman Legends Retold',
        MediaType.games,
        '2026-12-03',
      ),
      _entry(
        'anime/frieren',
        'Frieren',
        MediaType.anime,
        '',
        kind: EntryKind.series,
        seasons: [
          Season(
            season: 1,
            released: Released.parse('2023-09-29'),
            status: EntryStatus.done,
          ),
          Season(season: 2, released: Released.parse('2026-11-28')),
        ],
      ),
      // Something still ahead, so Home has a Coming soon section too.
      _entry('games/later', 'Later', MediaType.games, '2027-02-01'),
    ],
  );
  final settings = AppSettings(
    lastOpened: today,
    // Off Coming soon, so each title is on Home in the card alone.
    hiddenReleased: const {
      'books/berserk-43',
      'movies/cliff-booth',
      'games/rayman',
      'anime/frieren#2',
    },
    justReleased: [
      JustReleasedItem(id: 'books/berserk-43', shown: today),
      JustReleasedItem(id: 'movies/cliff-booth', shown: today),
      JustReleasedItem(id: 'games/rayman', shown: today),
      JustReleasedItem(id: 'anime/frieren', season: 2, shown: today),
    ],
  );

  setUp(() => justReleasedClock = () => today);
  tearDown(() => justReleasedClock = DateTime.now);

  Future<(FixtureLibraryRepository, List<Entry>)> pumpHome(
    WidgetTester tester, {
    AppSettings? withSettings,
    DisplayPreferences? prefs,
  }) async {
    final repository = FixtureLibraryRepository(
      loadJson: () async => encodeLibrary(library),
      settings: withSettings ?? settings,
    );
    final opened = <Entry>[];
    await pumpApp(
      tester,
      LibraryHomeScreen(onOpenEntry: opened.add),
      library: library,
      repository: repository,
      prefs: prefs,
    );
    return (repository, opened);
  }

  testWidgets('the card counts the titles and names the first, above Coming '
      'soon', (tester) async {
    await pumpHome(tester);
    expect(find.byType(JustReleasedCardFace), findsOneWidget);
    expect(find.text('4 just released'), findsOneWidget);
    // The latest release first.
    expect(find.text('Rayman Legends Retold and 3 more'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(JustReleasedCardFace)).dy,
      lessThan(tester.getTopLeft(find.text('COMING SOON')).dy),
    );
    // Closed: no rows yet.
    expect(find.text('Dismiss all'), findsNothing);
  });

  testWidgets('the card is lifted, with room for its shadow; the popover is '
      'not', (tester) async {
    await pumpHome(tester);
    final width = tester.getSize(find.byType(LibraryHomeScreen)).width;
    final cards = find.byType(LiftedCard);
    expect(cards, findsOneWidget);
    final rect = tester.getRect(find.byType(JustReleasedCardFace));
    expect(tester.getRect(cards), rect);
    expect(rect.left, greaterThanOrEqualTo(LiftedCard.shadowReach.left));
    expect(
      width - rect.right,
      greaterThanOrEqualTo(LiftedCard.shadowReach.right),
    );

    // Opened: the card again above the dim, and a popover that floats.
    await tester.tap(find.byType(JustReleasedCardFace));
    await tester.pumpAndSettle();
    expect(find.text('Dismiss all'), findsOneWidget);
    expect(cards, findsNWidgets(2));
  });

  testWidgets('no card with nothing waiting', (tester) async {
    await pumpHome(tester, withSettings: AppSettings(lastOpened: today));
    expect(find.byType(JustReleasedCardFace), findsNothing);
  });

  testWidgets('no card with Show on Home off', (tester) async {
    await pumpHome(
      tester,
      prefs: const DisplayPreferences(justReleasedOnHome: false),
    );
    expect(find.byType(JustReleasedCardFace), findsNothing);
  });

  testWidgets('a tap drops the popover: a row per title with its type and '
      'date, Dismiss on each, the hint and Dismiss all', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byType(JustReleasedCardFace));
    await tester.pumpAndSettle();
    expect(find.text('Game · out Dec 3'), findsOneWidget);
    expect(find.text('Anime · new season · out Nov 28'), findsOneWidget);
    expect(find.text('Frieren · Season 2'), findsOneWidget);
    expect(find.text('Book · out Nov 24'), findsOneWidget);
    expect(find.text('Movie · out Nov 24'), findsOneWidget);
    expect(find.text('Dismiss'), findsNWidgets(4));
    expect(find.text('Tap a title to open it'), findsOneWidget);
    expect(find.text('Dismiss all'), findsOneWidget);
    // The popover hangs under the card, as wide as it.
    final cards = find.byType(JustReleasedCardFace);
    final card = tester.getRect(cards.last);
    final first = tester.getRect(find.text('Rayman Legends Retold'));
    expect(first.top, greaterThan(card.bottom));
    // Every Dismiss is a full touch target.
    for (final dismiss in find.text('Dismiss').evaluate()) {
      final box = tester.getSize(
        find
            .ancestor(
              of: find.byWidget(dismiss.widget),
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(box.height, greaterThanOrEqualTo(48));
      expect(box.width, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('closing dismisses nothing: outside, the card, Back', (
    tester,
  ) async {
    final (repository, _) = await pumpHome(tester);
    Future<void> openIt() async {
      await tester.tap(find.byType(JustReleasedCardFace));
      await tester.pumpAndSettle();
      expect(find.text('Dismiss all'), findsOneWidget);
    }

    await openIt();
    await tester.tapAt(const Offset(180, 760));
    await tester.pumpAndSettle();
    expect(find.text('Dismiss all'), findsNothing);

    await openIt();
    // The chevron, on the card drawn above the dim.
    await tester.tap(find.byType(JustReleasedCardFace).last);
    await tester.pumpAndSettle();
    expect(find.text('Dismiss all'), findsNothing);

    await openIt();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dismiss all'), findsNothing);

    await openIt();
    await tester.fling(
      find.text('Tap a title to open it'),
      const Offset(0, -300),
      1500,
    );
    await tester.pumpAndSettle();
    expect(find.text('Dismiss all'), findsNothing);

    expect(repository.currentSettings.justReleased, hasLength(4));
    expect(find.text('4 just released'), findsOneWidget);
  });

  testWidgets('Dismiss takes one title out and the popover stays', (
    tester,
  ) async {
    final (repository, _) = await pumpHome(tester);
    await tester.tap(find.byType(JustReleasedCardFace));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('just-games/rayman')),
        matching: find.text('Dismiss'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rayman Legends Retold'), findsNothing);
    expect(find.text('Dismiss all'), findsOneWidget);
    expect(find.text('3 just released'), findsWidgets);
    expect(
      [for (final i in repository.currentSettings.justReleased) i.key],
      ['anime/frieren#2', 'books/berserk-43', 'movies/cliff-booth'],
    );
  });

  testWidgets('Dismiss all closes the popover and the card goes away', (
    tester,
  ) async {
    final (repository, _) = await pumpHome(tester);
    await tester.tap(find.byType(JustReleasedCardFace));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dismiss all'));
    await tester.pumpAndSettle();
    expect(find.text('Dismiss all'), findsNothing);
    expect(find.byType(JustReleasedCardFace), findsNothing);
    expect(repository.currentSettings.justReleased, isEmpty);
  });

  testWidgets('a tap on a title opens its details and dismisses nothing', (
    tester,
  ) async {
    final (repository, opened) = await pumpHome(tester);
    await tester.tap(find.byType(JustReleasedCardFace));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Frieren · Season 2'));
    await tester.pumpAndSettle();
    expect([for (final e in opened) e.id], ['anime/frieren']);
    expect(find.text('Dismiss all'), findsNothing);
    expect(repository.currentSettings.justReleased, hasLength(4));
  });

  testWidgets('more than five titles scroll inside the popover', (
    tester,
  ) async {
    final many = Library(
      entries: [
        for (var i = 1; i <= 9; i++)
          _entry(
            'games/g$i',
            'Game $i',
            MediaType.games,
            '2026-12-0${i > 5 ? 5 : i}',
          ),
      ],
    );
    final repository = FixtureLibraryRepository(
      loadJson: () async => encodeLibrary(many),
      settings: AppSettings(
        lastOpened: today,
        hiddenReleased: {for (final e in many.entries) e.id},
        justReleased: [
          for (final e in many.entries)
            JustReleasedItem(id: e.id, shown: today),
        ],
      ),
    );
    await pumpApp(
      tester,
      const LibraryHomeScreen(),
      library: many,
      repository: repository,
    );
    await tester.tap(find.byType(JustReleasedCardFace));
    await tester.pumpAndSettle();
    final footer = tester.getRect(find.text('Dismiss all'));
    final card = tester.getRect(find.byType(JustReleasedCardFace).last);
    expect(footer.bottom - card.bottom, lessThanOrEqualTo(430));
    // About five rows show; the rest is reached by scrolling.
    expect(
      find.text('Dismiss').hitTestable().evaluate().length,
      inInclusiveRange(5, 6),
    );
    expect(find.text('Game 1').hitTestable(), findsNothing);
    await tester.drag(find.text('Game 7'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Dismiss all'), findsOneWidget);
    expect(find.text('Game 1').hitTestable(), findsOneWidget);
  });

  testWidgets('the card and the popover meet the tap target, label and '
      'contrast guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHome(tester);
    await tester.tap(find.byType(JustReleasedCardFace));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  // In cinemas Oct 2, digital Dec 3; `released` holds the first.
  for (final (pick, shown) in [
    (ReleaseDates.cinema, 'Movie · out Oct 2'),
    (ReleaseDates.digital, 'Movie · out Dec 3'),
    (ReleaseDates.both, 'Movie · out Oct 2'),
  ]) {
    testWidgets('a movie shows the date picked in Settings: ${pick.key}', (
      tester,
    ) async {
      final movie = _entry(
        'movies/dune',
        'Dune: Part Three',
        MediaType.movies,
        '2026-10-02',
      ).copyWith(source: 'tmdb:movie:1');
      final movies = Library(entries: [movie]);
      final withMovie = AppSettings(
        lastOpened: today,
        releaseDates: pick,
        justReleased: [JustReleasedItem(id: movie.id, shown: today)],
      );
      await pumpApp(
        tester,
        LibraryHomeScreen(onOpenEntry: (_) {}),
        library: movies,
        repository: FixtureLibraryRepository(
          loadJson: () async => encodeLibrary(movies),
          settings: withMovie,
        ),
        lookupOverrides: fakeLookupOverrides(
          movieDates: MemoryMovieDateStore(const {
            'tmdb:movie:1': MovieDates(
              cinema: Released(2026, 10, 2),
              digital: Released(2026, 12, 3),
            ),
          }),
        ),
      );
      expect(find.text('1 just released'), findsOneWidget);
      await tester.tap(find.byType(JustReleasedCardFace));
      await tester.pumpAndSettle();
      expect(find.text(shown), findsOneWidget);
    });
  }

  testWidgets('a later part of a season: its own row, with the date its item '
      'carries; Dismiss takes the part alone', (tester) async {
    final withPart = AppSettings(
      lastOpened: today,
      justReleased: [
        JustReleasedItem(id: 'anime/frieren', season: 2, shown: today),
        JustReleasedItem(
          id: 'anime/frieren',
          season: 2,
          part: 2,
          released: DateTime(2026, 12, 3),
          shown: today,
        ),
      ],
    );
    final (repository, opened) = await pumpHome(tester, withSettings: withPart);
    expect(find.text('2 just released'), findsOneWidget);
    expect(find.text('Frieren · Season 2, Part 2 and 1 more'), findsOneWidget);
    await tester.tap(find.byType(JustReleasedCardFace));
    await tester.pumpAndSettle();
    expect(find.text('Anime · new part · out Dec 3'), findsOneWidget);
    expect(find.text('Anime · new season · out Nov 28'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('just-anime/frieren#2.2')),
        matching: find.text('Dismiss'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      [for (final i in repository.currentSettings.justReleased) i.key],
      ['anime/frieren#2'],
    );
    // The title opens the show.
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('just-anime/frieren#2')),
        matching: find.text('Frieren · Season 2'),
      ),
    );
    await tester.pumpAndSettle();
    expect(opened.single.id, 'anime/frieren');
  });

  testWidgets('See them on the notification opens the popover', (tester) async {
    final repository = FixtureLibraryRepository(
      loadJson: () async => encodeLibrary(library),
      settings: settings,
    );
    final container = await pumpApp(
      tester,
      const LibraryHomeScreen(),
      library: library,
      repository: repository,
    );
    container.read(justReleasedOpenRequestProvider.notifier).request();
    await tester.pumpAndSettle();
    expect(find.text('Dismiss all'), findsOneWidget);
  });
}
