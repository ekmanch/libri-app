import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/series_check.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/features/music/music_tab.dart';
import 'package:library_app/features/library/active_plan_card.dart';
import 'package:library_app/features/library/coming_soon_screen.dart';
import 'package:library_app/features/library/cover_grid_tile.dart';
import 'package:library_app/widgets/cover_placeholder.dart';
import 'package:library_app/features/library/entry_list_body.dart';
import 'package:library_app/features/library/entry_list_views.dart';
import 'package:library_app/features/library/filter_sheet.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/features/library/home_return_provider.dart';
import 'package:library_app/features/library/home_sections.dart';
import 'package:library_app/features/library/home_type_provider.dart';
import 'package:library_app/features/library/library_filter.dart';
import 'package:library_app/features/library/library_filter_provider.dart';
import 'package:library_app/features/library/library_home_screen.dart';
import 'package:library_app/features/library/home_pages.dart';
import 'package:library_app/features/library/library_sort.dart';
import 'package:library_app/features/library/library_search.dart';
import 'package:library_app/features/library/search_results.dart';
import 'package:library_app/widgets/search_field.dart';
import 'package:library_app/features/library/tag_list_screen.dart';
import 'package:library_app/features/library/upcoming.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/settings/entry_view.dart';
import 'package:library_app/features/library/view_menu.dart';
import 'package:library_app/widgets/chips.dart';
import 'package:library_app/widgets/underline_tabs.dart';
import 'package:library_app/widgets/cover_image.dart';
import 'package:library_app/widgets/page_header.dart';
import 'package:library_app/widgets/tag_group.dart';
import 'package:library_app/widgets/entry_row.dart';
import 'package:library_app/widgets/labels.dart';
import 'package:library_app/widgets/lifted_card.dart';
import 'package:library_app/widgets/sheet_frame.dart';

import 'package:library_app/dev/long_lists.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/sample_library.dart';

void main() {
  final fixture = loadFixture();
  List<String> visibleOf(MediaType type) => fixture
      .entriesOfType(type)
      .where((e) => !e.seasonalOnly)
      .map((e) => e.title)
      .toList();

  /// Scrolls the chip row (lazy, so a far chip is not built yet) and taps.
  Future<void> pickChip(WidgetTester tester, String label) async {
    final chip = find.widgetWithText(ScrollingTab, label);
    final row = find.byWidgetPredicate(
      (w) => w is ListView && w.scrollDirection == Axis.horizontal,
    );
    // "Home" is the first chip, so scroll back toward it.
    final dx = label == 'Home' ? 80.0 : -80.0;
    await tester.dragUntilVisible(chip, row, Offset(dx, 0));
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
  }

  /// The chip row's scroll position.
  ScrollPosition chipRow(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is ListView && w.scrollDirection == Axis.horizontal,
          ),
          matching: find.byType(Scrollable),
        ),
      )
      .position;

  /// The list of the page on screen.
  ScrollPosition pageList(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      )
      .position;

  /// Whether a chip is the picked one, wherever the row is scrolled.
  bool chipSelected(WidgetTester tester, String label) => tester
      .widget<ScrollingTab>(
        find.widgetWithText(ScrollingTab, label, skipOffstage: false),
      )
      .selected;

  /// A swipe on the content, well inside the screen edges.
  Future<void> swipe(WidgetTester tester, {required bool left}) async {
    await tester.dragFrom(const Offset(180, 600), Offset(left ? -250 : 250, 0));
    await tester.pumpAndSettle();
  }

  Finder inSegments(String label) =>
      find.descendant(of: find.byType(StatusChips), matching: find.text(label));

  /// The fixture as of October 11, 2026: the day the home tests look from, so
  /// Recently added (the last 30 days) has rows whatever today is.
  final homeDay = DateTime(2026, 10, 11);
  void fixHomeDay() {
    seasonClock = () => homeDay;
    addTearDown(() => seasonClock = DateTime.now);
  }

  testWidgets(
    'All: the plan, then Coming soon, In progress and Recently added',
    (tester) async {
      fixHomeDay();
      // In the text view, where the first rows of all three sections fit.
      await pumpApp(
        tester,
        const LibraryHomeScreen(),
        prefs: const DisplayPreferences(homeView: EntryView.text),
      );
      expect(find.text('ACTIVE PLAN'), findsOneWidget);
      expect(find.text('Halloween 2026'), findsOneWidget);
      // Lifted off the page, with room for its shadow on both sides.
      final card = tester.getRect(
        find.descendant(
          of: find.byType(ActivePlanCard),
          matching: find.byType(LiftedCard),
        ),
      );
      final width = tester.getSize(find.byType(LibraryHomeScreen)).width;
      expect(card.left, greaterThanOrEqualTo(LiftedCard.shadowReach.left));
      expect(
        width - card.right,
        greaterThanOrEqualTo(LiftedCard.shadowReach.right),
      );
      expect(find.text('Search titles and tags'), findsOneWidget);
      expect(find.byType(StatusChips), findsNothing);
      // No per-type headings or counts any more.
      expect(find.text('MOVIES'), findsNothing);
      expect(find.bySemanticsLabel('Show all movies'), findsNothing);

      final visible = fixture.entries.where((e) => !e.seasonalOnly).toList();
      final expected = homeSections(visible, today: homeDay);
      expect(expected.map((s) => s.kind), [
        HomeSectionKind.comingSoon,
        HomeSectionKind.inProgress,
        HomeSectionKind.recentlyAdded,
      ]);
      expect(find.text('COMING SOON'), findsOneWidget);
      expect(find.text('IN PROGRESS'), findsOneWidget);
      final going = expected[1];
      expect(find.text('See all ${going.total}'), findsOneWidget);
      final rows = tester.widgetList<HomeRow>(find.byType(HomeRow)).toList();
      // Coming soon: GTA VI's exact date before The Batman Part II's month.
      expect(rows[0].row.title, 'Grand Theft Auto VI');
      expect(rows[0].row.right, 'Nov 19');
      expect(rows[1].row.title, 'The Batman Part II');
      expect(rows[1].row.right, 'Oct 2027');
      expect(find.text('Game · Rockstar Games'), findsOneWidget);
      // In progress: newest added first with nothing changed on this phone.
      expect(
        rows.skip(2).take(going.rows.length).map((r) => r.row.id),
        going.rows.map((r) => r.id),
      );
      expect(find.text('Show · Season 2'), findsOneWidget);
      // Recently added: the newest in the fixture, added six days before, and
      // ten rows at most.
      final recent = expected[2];
      expect(recent.rows.length, lessThanOrEqualTo(HomeSection.limit));
      await tester.scrollUntilVisible(
        find.text('RECENTLY ADDED'),
        300,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      expect(find.text('RECENTLY ADDED'), findsOneWidget);
      expect(find.text('6 days ago'), findsOneWidget);
      expect(
        find.byKey(ValueKey('home-recentlyAdded-${recent.rows.first.id}')),
        findsOneWidget,
      );
    },
  );

  testWidgets('a home row opens the entry; See all opens In progress results', (
    tester,
  ) async {
    fixHomeDay();
    Entry? opened;
    final container = await pumpApp(
      tester,
      LibraryHomeScreen(onOpenEntry: (e) => opened = e),
    );
    await tester.tap(find.byType(HomeRow).first);
    await tester.pumpAndSettle();
    expect(opened?.title, 'Grand Theft Auto VI');

    final going = fixture.entries
        .where((e) => !e.seasonalOnly && e.status == EntryStatus.inProgress)
        .length;
    await tester.tap(find.text('See all $going'));
    await tester.pumpAndSettle();
    expect(
      container.read(libraryFilterProvider),
      const LibraryFilter(statuses: {EntryStatus.inProgress}),
    );
    expect(container.read(homeTypeProvider), isNull);
    expect(find.bySemanticsLabel('Remove In progress'), findsOneWidget);
    expect(find.text('Clear all'), findsOneWidget);
    expect(find.text('$going entries'), findsOneWidget);
    expect(find.text('SHOWS'), findsOneWidget);
    expect(find.text('GAMES'), findsOneWidget);
    expect(find.byType(HomeRow), findsNothing);
    expect(find.byType(EntryRow), findsNWidgets(going));

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.text('IN PROGRESS'), findsOneWidget);

    // "See all" on Coming soon opens the Coming soon screen on its Library
    // tab (Library › Coming soon: Library tab).
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    expect(find.byType(ComingSoonScreen), findsOneWidget);
    expect(find.text('Coming soon'), findsOneWidget);
    expect(find.text('Discover'), findsOneWidget);
    expect(find.text('Grand Theft Auto VI'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ComingSoonScreen), findsNothing);
  });

  testWidgets('the home opens as a list with covers; the view menu beside the '
      'gear offers that and Text, remembered for the home on its own', (
    tester,
  ) async {
    fixHomeDay();
    final container = await pumpApp(tester, const LibraryHomeScreen());
    DisplayPreferences prefs() => container.read(displayPreferencesProvider);
    expect(prefs().homeView, EntryView.listWithPhotos);

    // Every row has a cover on its left, 40 wide with 8 above and below.
    final rows = tester.widgetList<HomeRow>(find.byType(HomeRow)).toList();
    expect(rows, isNotEmpty);
    expect(find.byType(CoverImage), findsNWidgets(rows.length));
    for (final row in rows) {
      final cover = row.leading! as CoverImage;
      expect(cover.entry.id, row.row.id);
      // Without art: the placeholder with no text, the title being beside
      // it.
      expect(cover.text, CoverPlaceholderText.none);
      expect(row.padding, HomeRow.homeCoverPadding);
    }
    final first = find.byType(CoverImage).first;
    expect(tester.getSize(first).width, HomeRow.homeCoverWidth);
    expect(
      tester.getTopLeft(first).dx,
      lessThan(tester.getTopLeft(find.text('Grand Theft Auto VI')).dx),
    );
    // A row with a poster: its 60 and the 8s over the divider, not 56.
    expect(tester.getSize(find.byType(HomeRow).first).height, 77);

    // The button sits right before the gear.
    final button = find.byTooltip('Change view');
    expect(button, findsOneWidget);
    expect(
      tester.getTopRight(button).dx,
      lessThanOrEqualTo(tester.getTopLeft(find.byTooltip('Settings')).dx),
    );
    expect(
      tester.getCenter(button).dy,
      tester.getCenter(find.byTooltip('Settings')).dy,
    );

    // The menu: List with covers first, then Text, and no grid.
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('VIEW'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('List with covers')).dy,
      lessThan(tester.getTopLeft(find.text('Text')).dy),
    );
    expect(find.text('Grid with covers'), findsNothing);

    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    expect(prefs().homeView, EntryView.text);
    expect(find.byType(CoverImage), findsNothing);
    expect(find.byType(CoverPlaceholder), findsNothing);
    expect(tester.getSize(find.byType(HomeRow).first).height, 56);
    // On its own: the types and the Coming soon page keep their views.
    expect(prefs().viewByType, isEmpty);
    expect(prefs().comingSoonView, EntryView.text);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('List with covers'));
    await tester.pumpAndSettle();
    expect(prefs().homeView, EntryView.listWithPhotos);
    expect(find.byType(CoverImage), findsWidgets);
  });

  testWidgets('all three sections follow the home view', (tester) async {
    fixHomeDay();
    await pumpApp(tester, const LibraryHomeScreen());
    final scrollable = find.byType(Scrollable).first;
    final sections = homeSections(
      fixture.entries.where((e) => !e.seasonalOnly),
      today: homeDay,
    );
    expect(sections.map((s) => s.kind), HomeSectionKind.values);
    for (final section in sections) {
      final row = find.byKey(
        ValueKey('home-${section.kind.name}-${section.rows.first.id}'),
      );
      await tester.scrollUntilVisible(row, 200, scrollable: scrollable);
      expect(tester.widget<HomeRow>(row).leading, isA<CoverImage>());
    }
  });

  testWidgets('the home opens in the remembered view', (tester) async {
    fixHomeDay();
    await pumpApp(
      tester,
      const LibraryHomeScreen(),
      prefs: const DisplayPreferences(homeView: EntryView.text),
    );
    expect(find.byType(HomeRow), findsWidgets);
    expect(find.byType(CoverImage), findsNothing);
  });

  testWidgets('the header has the view button on Home only', (tester) async {
    fixHomeDay();
    final container = await pumpApp(tester, const LibraryHomeScreen());
    bool inHeader() => find
        .descendant(
          of: find.byType(PageHeader),
          matching: find.byType(ViewMenuButton),
        )
        .evaluate()
        .isNotEmpty;
    expect(inHeader(), isTrue);

    // A type has its own view button, in the count row.
    await pickChip(tester, 'Movies');
    expect(inHeader(), isFalse);
    expect(find.byTooltip('Change view'), findsOneWidget);
    await pickChip(tester, 'Home');
    expect(inHeader(), isTrue);

    // Filter results have none.
    container
        .read(libraryFilterProvider.notifier)
        .set(const LibraryFilter(statuses: {EntryStatus.inProgress}));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Change view'), findsNothing);
  });

  testWidgets('with nothing coming, going or new the home says so', (
    tester,
  ) async {
    fixHomeDay();
    final quiet = fixture.copyWith(
      entries: [
        for (final e in fixture.entries)
          if (e.status != EntryStatus.inProgress &&
              !ownUpcoming([e], today: homeDay).any((i) => i.wanted))
            e.copyWith(added: DateTime(2025, 1, 1)),
      ],
    );
    await pumpApp(tester, const LibraryHomeScreen(), library: quiet);
    expect(find.text('ACTIVE PLAN'), findsOneWidget);
    expect(find.text(HomeNothingToShow.text), findsOneWidget);
    expect(find.byType(HomeRow), findsNothing);
    expect(find.text('Your library is empty'), findsNothing);
  });

  testWidgets('a return to the home clears the type, status and filter', (
    tester,
  ) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    await pickChip(tester, 'Books');
    // Five segments scroll sideways at 360 dp.
    await tester.ensureVisible(inSegments('Done'));
    await tester.tap(inSegments('Done'));
    await tester.pumpAndSettle();
    expect(container.read(homeStatusProvider), {
      MediaType.books: EntryStatus.done,
    });

    container.read(homeReturnProvider.notifier).goHome();
    await tester.pumpAndSettle();
    expect(container.read(homeTypeProvider), isNull);
    expect(container.read(homeStatusProvider), isEmpty);
    expect(find.byType(StatusChips), findsNothing);
    // The chip row scrolled back to the start on its own, so All is in view.
    expect(chipRow(tester).pixels, 0);
    expect(
      tester
          .widget<ScrollingTab>(find.widgetWithText(ScrollingTab, 'Home'))
          .selected,
      isTrue,
    );
    expect(
      find.widgetWithText(ScrollingTab, 'Home').hitTestable(),
      findsOneWidget,
    );

    container
        .read(libraryFilterProvider.notifier)
        .set(const LibraryFilter(tags: {'horror'}));
    await tester.pumpAndSettle();
    expect(find.byType(ScrollingTab), findsNothing);
    container.read(homeReturnProvider.notifier).goHome();
    await tester.pumpAndSettle();
    expect(container.read(libraryFilterProvider).isActive, isFalse);
    expect(find.widgetWithText(ScrollingTab, 'Home'), findsOneWidget);
  });

  testWidgets('a return to the home scrolls All to the top', (tester) async {
    fixHomeDay();
    // Short enough that the All list scrolls.
    final container = await pumpApp(
      tester,
      const LibraryHomeScreen(),
      size: const Size(360, 420),
    );
    Finder allList() => find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    await tester.drag(find.byType(HomeRow).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(allList()).position.pixels,
      greaterThan(0),
    );

    container.read(homeReturnProvider.notifier).goHome();
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(allList()).position.pixels, 0);
  });

  testWidgets('a type chip shows that type in place with segments and count', (
    tester,
  ) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    // Shows: few enough that every row is on screen at once.
    await pickChip(tester, 'Shows');
    final shows = visibleOf(MediaType.shows);
    expect(container.read(homeTypeProvider), MediaType.shows);
    expect(find.text('MOVIES'), findsNothing);
    expect(find.text('SHOWS'), findsNothing);
    expect(find.text('ACTIVE PLAN'), findsNothing);
    expect(find.byType(StatusChips), findsOneWidget);
    expect(find.text('${shows.length} shows'), findsOneWidget);
    expect(find.byType(EntryRow), findsNWidgets(shows.length));
    expect(find.text('Search shows'), findsOneWidget);
    expect(find.text('Newest added'), findsOneWidget);
    expect(find.byTooltip('Change view'), findsOneWidget);

    await pickChip(tester, 'Home');
    expect(container.read(homeTypeProvider), isNull);
    expect(find.text('IN PROGRESS'), findsOneWidget);
    expect(find.text('ACTIVE PLAN'), findsOneWidget);
  });

  testWidgets(
    'the active plan card opens the plan (in place without a shell)',
    (tester) async {
      await pumpApp(tester, const LibraryHomeScreen());
      await tester.tap(find.text('Halloween 2026'));
      await tester.pumpAndSettle();
      expect(find.text('This plan'), findsOneWidget);
      expect(find.text('2 of 8 done'), findsOneWidget);
    },
  );

  group('the header scrolls with the list', () {
    Future<ProviderContainer> pumpLong(WidgetTester tester) => pumpApp(
      tester,
      const LibraryHomeScreen(),
      library: padForLongLists(fixture, perType: 60),
    );

    testWidgets(
      'the title, search box, chips and segments scroll away; the count row pins',
      (tester) async {
        await pumpLong(tester);
        await pickChip(tester, 'Movies');
        expect(find.text('Library'), findsOneWidget);
        expect(find.byType(StatusChips), findsOneWidget);
        await tester.drag(find.byType(EntryRow).first, const Offset(0, -700));
        await tester.pumpAndSettle();
        expect(find.text('Library'), findsNothing);
        expect(find.text('Search movies'), findsNothing);
        expect(find.byType(PillChip), findsNothing);
        expect(find.byType(StatusChips), findsNothing);
        // The count row sits at the top, with the sort and view buttons.
        final count = find.textContaining(RegExp(r'^\d+ movies$'));
        expect(tester.getTopLeft(count).dy, lessThan(30));
        expect(find.text('Newest added'), findsOneWidget);
        expect(find.byTooltip('Change view'), findsOneWidget);
        // The rail starts under the pinned row.
        expect(find.byKey(EntryListBody.railKey), findsOneWidget);
        expect(
          tester.getTopLeft(find.byKey(EntryListBody.railKey)).dy,
          countRowExtent(TextScaler.noScaling, top: 0),
        );
        // The pinned row still works: the sort sheet opens from it.
        await tester.tap(find.text('Newest added'));
        await tester.pumpAndSettle();
        expect(find.text('Title, A to Z'), findsOneWidget);
      },
    );

    testWidgets(
      'Library in the pill scrolls to the top first, then goes to All',
      (tester) async {
        final container = await pumpLong(tester);
        await pickChip(tester, 'Movies');
        final rail = find.byKey(EntryListBody.railKey);
        final railTopBefore = tester.getTopLeft(rail).dy;
        expect(railTopBefore, greaterThan(200));
        await tester.drag(find.byType(EntryRow).first, const Offset(0, -700));
        await tester.pumpAndSettle();
        expect(find.text('Library'), findsNothing);

        container.read(homeReturnProvider.notifier).goHome();
        await tester.pumpAndSettle();
        // Back at the top, still on Movies.
        expect(find.text('Library'), findsOneWidget);
        expect(container.read(homeTypeProvider), MediaType.movies);
        expect(find.byType(StatusChips), findsOneWidget);
        expect(tester.getTopLeft(rail).dy, railTopBefore);

        container.read(homeReturnProvider.notifier).goHome();
        await tester.pumpAndSettle();
        expect(container.read(homeTypeProvider), isNull);
        expect(find.byType(StatusChips), findsNothing);
      },
    );

    testWidgets('a short list leaves the header where it is', (tester) async {
      await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Shows');
      await tester.drag(find.byType(EntryRow).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      // Eight shows and the header fit on one screen: nothing to scroll.
      expect(find.text('Library'), findsOneWidget);
      expect(find.byType(StatusChips), findsOneWidget);
    });

    testWidgets('a rail jump lands with the header out of the way', (
      tester,
    ) async {
      await pumpLong(tester);
      await pickChip(tester, 'Movies');
      await tester.tap(
        find
            .descendant(
              of: find.byKey(EntryListBody.railKey),
              matching: find.text('Oct'),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Library'), findsNothing);
      expect(find.text('OCTOBER 2026'), findsOneWidget);
    });
  });

  testWidgets('segments filter by status; each type keeps its own', (
    tester,
  ) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    await pickChip(tester, 'Movies');
    await tester.tap(inSegments('Want'));
    await tester.pumpAndSettle();
    final wanted = fixture
        .entriesOfType(MediaType.movies)
        .where((e) => !e.seasonalOnly && e.status == EntryStatus.want)
        .length;
    expect(find.text('$wanted movies'), findsOneWidget);
    expect(find.byType(EntryRow), findsNWidgets(wanted));

    // Shows is on All, and Movies still on Want when it comes back.
    await pickChip(tester, 'Shows');
    final shows = visibleOf(MediaType.shows);
    expect(find.text('${shows.length} shows'), findsOneWidget);
    await pickChip(tester, 'Movies');
    expect(find.text('$wanted movies'), findsOneWidget);
    expect(container.read(homeStatusProvider), {
      MediaType.movies: EntryStatus.want,
    });
  });

  group('swiping between the types', () {
    Future<ProviderContainer> pumpLong(WidgetTester tester) => pumpApp(
      tester,
      const LibraryHomeScreen(),
      library: padForLongLists(fixture, perType: 60),
    );

    testWidgets('a swipe moves to the next and the previous chip, with no '
        'wrap-around', (tester) async {
      fixHomeDay();
      final container = await pumpApp(tester, const LibraryHomeScreen());
      // Nothing before Home.
      await swipe(tester, left: false);
      expect(container.read(homeTypeProvider), isNull);
      expect(find.text('IN PROGRESS'), findsOneWidget);

      for (final type in MediaType.values) {
        await swipe(tester, left: true);
        expect(container.read(homeTypeProvider), type);
        expect(chipSelected(tester, type.label), isTrue);
        expect(find.text(searchHint(type)), findsOneWidget);
      }
      // Anime is the last: nothing after it, and no way round to Home.
      await swipe(tester, left: true);
      expect(container.read(homeTypeProvider), MediaType.anime);
      expect(find.text('IN PROGRESS'), findsNothing);

      await swipe(tester, left: false);
      expect(container.read(homeTypeProvider), MediaType.music);
      expect(chipSelected(tester, 'Music'), isTrue);
      expect(chipSelected(tester, 'Anime'), isFalse);
    });

    testWidgets('the chip row follows: the picked chip slides into view', (
      tester,
    ) async {
      await pumpApp(tester, const LibraryHomeScreen());
      expect(chipRow(tester).pixels, 0);
      for (final _ in MediaType.values) {
        await swipe(tester, left: true);
      }
      expect(chipRow(tester).pixels, chipRow(tester).maxScrollExtent);
      expect(
        find.widgetWithText(ScrollingTab, 'Anime').hitTestable(),
        findsOneWidget,
      );
      // And back toward the start with the swipes back.
      for (final _ in MediaType.values) {
        await swipe(tester, left: false);
      }
      expect(chipRow(tester).pixels, 0);
      expect(
        find.widgetWithText(ScrollingTab, 'Home').hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('the chip follows the finger at halfway; the type is picked '
        'when the pages rest', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      final gesture = await tester.startGesture(const Offset(300, 600));
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-60, 0));
      await tester.pump();
      // Not halfway yet: still Home.
      expect(chipSelected(tester, 'Home'), isTrue);
      await gesture.moveBy(const Offset(-150, 0));
      await tester.pump();
      expect(chipSelected(tester, 'Movies'), isTrue);
      expect(chipSelected(tester, 'Home'), isFalse);
      // The header stays where it is while the pages move under it.
      expect(tester.getTopLeft(find.text('Library')).dx, 20);
      // Nothing is written on the way: the shell's "+" follows the type.
      expect(container.read(homeTypeProvider), isNull);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.movies);
    });

    testWidgets('each type keeps its scroll position, view and status', (
      tester,
    ) async {
      final container = await pumpLong(tester);
      await swipe(tester, left: true);
      expect(container.read(homeTypeProvider), MediaType.movies);
      await tester.tap(inSegments('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Change view'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('List with covers'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(EntryRow).first, const Offset(0, -700));
      await tester.pumpAndSettle();
      final scrolled = pageList(tester).pixels;
      expect(scrolled, greaterThan(300));
      expect(find.text('Library'), findsNothing);

      // Shows opens at its top, on All, in its own view, with the header
      // back in place.
      await swipe(tester, left: true);
      expect(container.read(homeTypeProvider), MediaType.shows);
      expect(pageList(tester).pixels, 0);
      expect(tester.getTopLeft(find.text('Library')).dy, greaterThan(0));
      expect(
        tester.widget<StatusChips>(find.byType(StatusChips)).selected,
        isNull,
      );
      expect(find.byType(CoverImage), findsNothing);

      // Movies is as it was left: Done, with covers, scrolled, the header
      // away.
      await swipe(tester, left: false);
      expect(container.read(homeTypeProvider), MediaType.movies);
      expect(pageList(tester).pixels, scrolled);
      expect(find.text('Library'), findsNothing);
      expect(find.byType(CoverImage), findsWidgets);
      expect(container.read(homeStatusProvider), {
        MediaType.movies: EntryStatus.done,
      });
      // A tap on a chip finds a page as it was left too.
      container.read(homeReturnProvider.notifier).goHome();
      await tester.pumpAndSettle();
      await pickChip(tester, 'Shows');
      await pickChip(tester, 'Movies');
      expect(
        tester.widget<StatusChips>(find.byType(StatusChips)).selected,
        EntryStatus.done,
      );
    });

    testWidgets('between a scrolled page and one at its top the header '
        'slides in with the swipe', (tester) async {
      await pumpLong(tester);
      await pickChip(tester, 'Movies');
      final title = find.text('Library', skipOffstage: false);
      final resting = tester.getTopLeft(title).dy;
      await tester.drag(find.byType(EntryRow).first, const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(find.text('Library'), findsNothing);

      final gesture = await tester.startGesture(const Offset(300, 600));
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-140, 0));
      await tester.pump();
      // Half the way to Shows: the header is half the way down.
      final halfway = tester.getTopLeft(title).dy;
      expect(halfway, lessThan(resting));
      expect(halfway, greaterThan(resting - 200));
      expect(tester.getTopLeft(title).dx, 20);
      await gesture.moveBy(const Offset(-150, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Library')).dy, resting);
    });

    testWidgets('a swipe that starts at a screen edge is left to the back '
        'gesture', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Shows');
      // From the left edge toward the right, and from the right edge.
      await tester.dragFrom(const Offset(10, 600), const Offset(250, 0));
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.shows);
      await tester.dragFrom(const Offset(350, 600), const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.shows);
      expect(find.text(searchHint(MediaType.shows)), findsOneWidget);
      // Just inside the edge it is a swipe again.
      await tester.dragFrom(const Offset(30, 600), const Offset(250, 0));
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.movies);
    });

    testWidgets('the system\'s wider back gesture area is kept clear', (
      tester,
    ) async {
      tester.view.systemGestureInsets = const FakeViewPadding(
        left: 60 * 3,
        right: 60 * 3,
      );
      addTearDown(tester.view.resetSystemGestureInsets);
      final container = await pumpApp(tester, const LibraryHomeScreen());
      final ratio = tester.view.devicePixelRatio;
      final inset = 60 * 3 / ratio;
      await tester.dragFrom(
        Offset(360 - inset + 5, 600),
        const Offset(-250, 0),
      );
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), isNull);
      await tester.dragFrom(
        Offset(360 - inset - 10, 600),
        const Offset(-250, 0),
      );
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.movies);
    });

    testWidgets('filtered results do not swipe', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      container
          .read(libraryFilterProvider.notifier)
          .set(const LibraryFilter(tags: {'horror'}));
      await tester.pumpAndSettle();
      await swipe(tester, left: true);
      expect(container.read(homeTypeProvider), isNull);
      expect(container.read(libraryFilterProvider).isActive, isTrue);
      expect(find.bySemanticsLabel('Remove #horror'), findsOneWidget);
      expect(find.byType(PageView), findsNothing);
    });

    testWidgets('a drag on the chip row scrolls the chips, not the pages', (
      tester,
    ) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await tester.drag(
        find.widgetWithText(ScrollingTab, 'Shows'),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      expect(chipRow(tester).pixels, greaterThan(0));
      expect(container.read(homeTypeProvider), isNull);
      expect(chipSelected(tester, 'Home'), isTrue);
    });

    testWidgets('a drag on the status chips is theirs, not the pages\'', (
      tester,
    ) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      // Books has the most chips (All, Want, Reading, Done, DNF).
      await pickChip(tester, 'Books');
      await tester.drag(inSegments('Want'), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.books);
      // Under the segments the swipe is the pages'.
      await swipe(tester, left: true);
      expect(container.read(homeTypeProvider), MediaType.games);
    });

    testWidgets('a drag that starts on the header scrolls the list', (
      tester,
    ) async {
      await pumpLong(tester);
      await pickChip(tester, 'Movies');
      await tester.drag(find.text('Library'), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(pageList(tester).pixels, greaterThan(200));
      expect(find.text('Library'), findsNothing);
    });

    testWidgets('a touch on the grid\'s fast-scroll thumb is the thumb\'s at '
        'once, not a swipe', (tester) async {
      final container = await pumpApp(
        tester,
        const LibraryHomeScreen(),
        library: padForLongLists(fixture, perType: 120),
        prefs: const DisplayPreferences(
          viewByType: {MediaType.movies: EntryView.grid},
        ),
      );
      await pickChip(tester, 'Movies');
      // Down on the thumb's zone, without moving: the list jumps there.
      final gesture = await tester.startGesture(const Offset(330, 400));
      await tester.pump();
      expect(pageList(tester).pixels, greaterThan(0));
      // Sideways from there moves no page.
      await gesture.moveBy(const Offset(-200, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.movies);
    });

    testWidgets('a swipe builds no page again', (tester) async {
      await pumpLong(tester);
      await pickChip(tester, 'Movies');
      var builds = 0;
      void count() => builds++;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is HomeTypePage ||
            element.widget is HomeSectionsPage ||
            element.widget is LibraryHomeScreen) {
          count();
        }
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      final gesture = await tester.startGesture(const Offset(300, 600));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(-25, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();
      // Books comes into reach beside Shows and is built ahead, once; the
      // pages seen so far are left alone.
      expect(builds, lessThanOrEqualTo(1));
    });
  });

  testWidgets('a status nothing has shows a line, not the empty state', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const LibraryHomeScreen(),
      library: fixture.copyWith(
        entries: [
          ...fixture.entries.where((e) => e.type != MediaType.movies),
          mummy,
        ],
      ),
    );
    await pickChip(tester, 'Movies');
    await tester.tap(inSegments('DNF'));
    await tester.pumpAndSettle();
    expect(find.text('0 movies'), findsOneWidget);
    expect(find.text('Nothing marked DNF yet.'), findsOneWidget);
    expect(find.byType(EntryRow), findsNothing);
  });

  testWidgets('the sort sheet changes the order and is remembered per type', (
    tester,
  ) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    await pickChip(tester, 'Movies');
    await tester.tap(find.text('Newest added'));
    await tester.pumpAndSettle();
    expect(find.text('Sort by'), findsOneWidget);
    // Library › Sort menu lists the rating order last.
    final labels = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(SheetFrame),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .whereType<String>()
        .where((t) => LibrarySort.values.any((s) => s.label == t))
        .toList();
    expect(labels.last, 'Rating, highest first');
    await tester.tap(find.text('Title, A to Z'));
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();

    final rows = tester
        .widgetList<EntryRow>(find.byType(EntryRow))
        .map((r) => r.title)
        .toList();
    expect(rows.first, 'Amélie');
    expect(
      container.read(displayPreferencesProvider).sortFor(MediaType.movies),
      LibrarySort.titleAz,
    );
    expect(
      container.read(displayPreferencesProvider).sortFor(MediaType.books),
      LibrarySort.newestAdded,
    );
  });

  testWidgets(
    'the view menu switches to covers and the grid, remembered per type',
    (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Movies');
      expect(find.byType(CoverPlaceholder), findsNothing);

      await tester.tap(find.byTooltip('Change view'));
      await tester.pumpAndSettle();
      expect(find.text('VIEW'), findsOneWidget);
      await tester.tap(find.text('List with covers'));
      await tester.pumpAndSettle();
      expect(find.byType(CoverPlaceholder), findsWidgets);
      expect(find.byType(EntryRow), findsWidgets);

      await tester.tap(find.byTooltip('Change view'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grid with covers'));
      await tester.pumpAndSettle();
      expect(find.byType(CoverGridTile), findsWidgets);
      expect(find.bySemanticsLabel('Done'), findsWidgets);
      expect(
        container.read(displayPreferencesProvider).viewFor(MediaType.movies),
        EntryView.grid,
      );
      expect(
        container.read(displayPreferencesProvider).viewFor(MediaType.shows),
        EntryView.text,
      );
    },
  );

  testWidgets('music has artist tabs instead of status segments', (
    tester,
  ) async {
    await pumpApp(tester, const LibraryHomeScreen());
    await pickChip(tester, 'Music');
    expect(find.byType(StatusChips), findsNothing);
    expect(find.text('Artists'), findsOneWidget);
    expect(find.text('Search music'), findsOneWidget);
  });

  testWidgets('an empty type shows its empty state', (tester) async {
    await pumpApp(
      tester,
      const LibraryHomeScreen(),
      library: fixture.copyWith(
        entries: fixture.entries
            .where((e) => e.type != MediaType.music)
            .toList(),
      ),
    );
    await pickChip(tester, 'Music');
    expect(find.text('No music yet'), findsOneWidget);
    expect(
      find.text('Albums and songs you add will show up here.'),
      findsOneWidget,
    );
    expect(find.text('Add music'), findsOneWidget);
    expect(find.byType(StatusChips), findsNothing);
  });

  testWidgets('a filter with several types shows removable chips, a count and '
      'results; with one type left it is that type\'s own view', (
    tester,
  ) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    container
        .read(libraryFilterProvider.notifier)
        .set(
          const LibraryFilter(
            types: {MediaType.movies, MediaType.books},
            tags: {'horror'},
          ),
        );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Remove Movies'), findsOneWidget);
    expect(find.bySemanticsLabel('Remove Books'), findsOneWidget);
    expect(find.bySemanticsLabel('Remove #horror'), findsOneWidget);
    expect(find.text('Clear all'), findsOneWidget);
    expect(find.text('ACTIVE PLAN'), findsNothing);
    expect(find.byType(ScrollingTab), findsNothing);
    expect(find.textContaining(RegExp(r'^\d+ entr')), findsOneWidget);
    expect(find.text('MOVIES'), findsOneWidget);
    expect(find.text('SHOWS'), findsNothing);
    expect(find.text('3'), findsOneWidget); // The badge on the filter button.

    // One type left: the movies' own view, narrowed in place, the tag a
    // filled chip in the Tags row.
    await tester.tap(find.bySemanticsLabel('Remove Books'));
    await tester.pumpAndSettle();
    expect(
      container.read(libraryFilterProvider),
      const LibraryFilter(types: {MediaType.movies}, tags: {'horror'}),
    );
    expect(container.read(homeTypeProvider), MediaType.movies);
    expect(find.text('Clear all'), findsNothing);
    expect(find.byType(StatusChips), findsOneWidget);
    expect(find.byType(SearchTagRow), findsOneWidget);
    final horror = fixture
        .entriesOfType(MediaType.movies)
        .where((e) => !e.seasonalOnly && e.tags.contains('horror'))
        .length;
    expect(
      find.text('$horror of ${visibleOf(MediaType.movies).length} movies'),
      findsOneWidget,
    );
    expect(find.text('1'), findsOneWidget); // The badge: the tag alone.

    // The filled chip lifts the tag, and the list is whole again.
    await tester.tap(find.bySemanticsLabel('Remove #horror'));
    await tester.pumpAndSettle();
    expect(container.read(libraryFilterProvider), LibraryFilter.none);
    expect(container.read(homeTypeProvider), MediaType.movies);
    expect(find.byType(SearchTagRow), findsNothing);
  });

  testWidgets('Clear all leaves a filter\'s results for Home', (tester) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    container
        .read(libraryFilterProvider.notifier)
        .set(const LibraryFilter(tags: {'horror'}));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Remove #horror'), findsOneWidget);
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(container.read(libraryFilterProvider), LibraryFilter.none);
    expect(find.text('ACTIVE PLAN'), findsOneWidget);
  });

  testWidgets(
    'the filter sheet lists tags A to Z; a long group is a row that opens its full list',
    (tester) async {
      // Twenty-five authors make a long group; genres stay inline chips.
      final authors = [
        for (var i = 0; i < 25; i++) 'author-${String.fromCharCode(0x61 + i)}',
      ];
      final library = fixture.copyWith(
        tags: {...fixture.tags, TagCategory.authors: authors},
        entries: [
          ...fixture.entries,
          for (final (i, tag) in authors.indexed)
            fixture.entries.first.copyWith(
              id: 'books/author-$i',
              type: MediaType.books,
              title: 'Book $i',
              tags: [tag],
            ),
        ],
      );
      final container = await pumpApp(
        tester,
        const LibraryHomeScreen(),
        library: library,
      );
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      // Genres are inline, A to Z (the fixture stores them unsorted).
      await tester.scrollUntilVisible(
        find.text('Genres'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      final adventure = tester.getTopLeft(
        find.widgetWithText(PillChip, '#adventure'),
      );
      final horror = tester.getTopLeft(
        find.widgetWithText(PillChip, '#horror'),
      );
      expect(adventure.dy <= horror.dy, isTrue);
      expect(find.widgetWithText(PillChip, '#author-a'), findsNothing);
      final row = find.bySemanticsLabel('Authors, 25 authors');
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(TagListScreen), findsOneWidget);
      expect(find.text('25 authors'), findsOneWidget);
      await tester.tap(find.text('Author B'));
      await tester.pumpAndSettle();
      expect(find.text('25 authors · 1 selected'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      // Back on the sheet, the row and the count know about the pick.
      expect(
        find.bySemanticsLabel('Authors, 25 authors · 1 selected'),
        findsOneWidget,
      );
      expect(find.text('Show 1 entry'), findsOneWidget);
      await tester.tap(find.text('Show 1 entry'));
      await tester.pumpAndSettle();
      expect(container.read(libraryFilterProvider).tags, {'author-b'});
      // A search shows a long group's matches inline.
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'author-c');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(PillChip, '#author-c'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Authors, 25 authors · 1 selected'),
        findsNothing,
      );
    },
  );

  testWidgets('a filter nothing matches shows the empty state', (tester) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    container
        .read(libraryFilterProvider.notifier)
        .set(const LibraryFilter(tags: {'horror', 'cozy', 'jazz'}));
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches these filters'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(container.read(libraryFilterProvider).isEmpty, isTrue);
  });

  testWidgets('the filter sheet applies a filter', (tester) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    expect(find.text('Filters'), findsOneWidget);
    await tester.tap(find.widgetWithText(PillChip, 'Games'));
    await tester.tap(find.widgetWithText(PillChip, 'Want'));
    await tester.tap(find.widgetWithText(PillChip, 'Done'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
    );
    await tester.pumpAndSettle();
    // One type: the games' own view, narrowed to the two statuses.
    expect(container.read(libraryFilterProvider).types, {MediaType.games});
    expect(container.read(libraryFilterProvider).statuses, {
      EntryStatus.want,
      EntryStatus.done,
    });
    expect(container.read(homeTypeProvider), MediaType.games);
    expect(find.byType(StatusChips), findsOneWidget);
    expect(find.text('GAMES'), findsNothing);
  });

  testWidgets('a lone type filter opens that type instead of results', (
    tester,
  ) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PillChip, 'Games'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(libraryFilterProvider).isActive, isFalse);
    expect(container.read(homeTypeProvider), MediaType.games);
  });

  group('the filter sheet and the home stay in sync', () {
    Finder sheetChip(String label) => find.descendant(
      of: find.byType(FilterSheet),
      matching: find.widgetWithText(PillChip, label),
    );
    bool selected(WidgetTester tester, String label) =>
        tester.widget<PillChip>(sheetChip(label)).selected;

    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
    }

    Future<void> show(WidgetTester tester) async {
      await tester.tap(
        find.descendant(
          of: find.byType(FilterSheet),
          matching: find.textContaining('Show '),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('it opens with the picked type chosen, and none on All', (
      tester,
    ) async {
      await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Movies');
      await openSheet(tester);
      expect(selected(tester, 'Movies'), isTrue);
      expect(selected(tester, 'Music'), isFalse);
      // Movies are never in progress, so the sheet does not offer it.
      expect(sheetChip('In progress'), findsNothing);
      expect(sheetChip('DNF'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20)); // Dismiss.
      await tester.pumpAndSettle();

      await pickChip(tester, 'Home');
      await openSheet(tester);
      for (final type in MediaType.values) {
        expect(selected(tester, type.label), isFalse);
      }
      expect(sheetChip('In progress'), findsOneWidget);
    });

    testWidgets('a tag in several categories is chosen per category', (
      tester,
    ) async {
      await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Movies');
      await openSheet(tester);
      Finder inGroup(String group, String tag) => find.descendant(
        of: find.widgetWithText(TagGroup, group),
        matching: find.widgetWithText(PillChip, tag),
      );
      await tester.scrollUntilVisible(
        find.text('Directors'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(FilterSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Directors'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(inGroup('Directors', '#clint-eastwood'));
      await tester.pumpAndSettle();
      await tester.tap(inGroup('Directors', '#clint-eastwood'));
      await tester.pumpAndSettle();
      expect(find.text('Show 1 movie'), findsOneWidget);
      // Ticked as the director only: the Actors group does not show it.
      await tester.ensureVisible(find.text('Actors'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Actors'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(inGroup('Actors', '#clint-eastwood'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<PillChip>(inGroup('Actors', '#clint-eastwood')).selected,
        isFalse,
      );
      await show(tester);
      expect(find.text('Million Dollar Baby'), findsOneWidget);
      expect(find.text('The Good, the Bad and the Ugly'), findsNothing);
      expect(
        find.bySemanticsLabel('Remove #clint-eastwood · Director'),
        findsOneWidget,
      );
    });

    testWidgets('it opens with the picked status segment chosen too', (
      tester,
    ) async {
      await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Movies');
      await tester.tap(inSegments('Done'));
      await tester.pumpAndSettle();
      await openSheet(tester);
      expect(selected(tester, 'Movies'), isTrue);
      expect(selected(tester, 'Done'), isTrue);
      expect(selected(tester, 'Want'), isFalse);
      final done = fixture
          .entriesOfType(MediaType.movies)
          .where((e) => !e.seasonalOnly && e.status == EntryStatus.done)
          .length;
      expect(find.text('Show ${countLabel(MediaType.movies, done)}'), findsOne);
    });

    testWidgets('one type and one status is the type view, not results', (
      tester,
    ) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await openSheet(tester);
      await tester.tap(sheetChip('Books'));
      await tester.tap(sheetChip('Done'));
      await tester.pumpAndSettle();
      await show(tester);
      expect(container.read(libraryFilterProvider).isActive, isFalse);
      expect(container.read(homeTypeProvider), MediaType.books);
      expect(
        container.read(homeStatusProvider)[MediaType.books],
        EntryStatus.done,
      );
      expect(
        tester.widget<StatusChips>(find.byType(StatusChips)).selected,
        EntryStatus.done,
      );
    });

    testWidgets(
      'several statuses narrow the type view until a chip is picked',
      (tester) async {
        final container = await pumpApp(tester, const LibraryHomeScreen());
        await pickChip(tester, 'Books');
        // Five segments scroll sideways at 360 dp.
        await tester.ensureVisible(inSegments('Done'));
        await tester.tap(inSegments('Done'));
        await tester.pumpAndSettle();
        await openSheet(tester);
        await tester.tap(sheetChip('Want'));
        await tester.pumpAndSettle();
        await show(tester);
        // The books view, on All, narrowed to the two statuses.
        expect(container.read(homeTypeProvider), MediaType.books);
        expect(container.read(homeStatusProvider)[MediaType.books], isNull);
        expect(container.read(libraryFilterProvider).statuses, {
          EntryStatus.want,
          EntryStatus.done,
        });
        final books = fixture
            .entriesOfType(MediaType.books)
            .where((e) => !e.seasonalOnly);
        final narrowed = books.where(
          (e) => e.status == EntryStatus.want || e.status == EntryStatus.done,
        );
        expect(
          find.text('${narrowed.length} of ${books.length} books'),
          findsOneWidget,
        );
        // The sheet opens with what narrows the list.
        await openSheet(tester);
        expect(selected(tester, 'Books'), isTrue);
        expect(selected(tester, 'Want'), isTrue);
        expect(selected(tester, 'Done'), isTrue);
        await tester.tapAt(const Offset(20, 20)); // Dismiss.
        await tester.pumpAndSettle();

        // A status chip picked takes the place of the filter's statuses.
        await tester.ensureVisible(inSegments('Done'));
        await tester.tap(inSegments('Done'));
        await tester.pumpAndSettle();
        expect(container.read(libraryFilterProvider).isActive, isFalse);
        expect(
          container.read(homeStatusProvider)[MediaType.books],
          EntryStatus.done,
        );
      },
    );

    Future<void> pickMusicTab(WidgetTester tester, String label) async {
      await tester.tap(
        find.descendant(
          of: find.byType(ChoiceChips<MusicTab>),
          matching: find.text(label),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Kind shows only with Music chosen', (tester) async {
      await pumpApp(tester, const LibraryHomeScreen());
      await openSheet(tester);
      expect(find.text('KIND'), findsNothing);
      await tester.tap(sheetChip('Music'));
      await tester.pumpAndSettle();
      expect(find.text('KIND'), findsOneWidget);
      await tester.tap(sheetChip('Songs'));
      await tester.tap(sheetChip('Music'));
      await tester.pumpAndSettle();
      expect(find.text('KIND'), findsNothing);
      // Unticking Music drops Songs too: nothing is chosen.
      final all = fixture.entries.where((e) => !e.seasonalOnly).length;
      expect(find.text('Show $all entries'), findsOneWidget);
    });

    testWidgets('the music tab and the kind follow each other', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Music');

      // Artists: Music only, no kind.
      await openSheet(tester);
      expect(selected(tester, 'Music'), isTrue);
      expect(selected(tester, 'Albums'), isFalse);
      expect(selected(tester, 'Songs'), isFalse);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      // Songs: Music + Songs, and back again lands on Songs (Library › Music:
      // songs (filter result)).
      await pickMusicTab(tester, 'Songs');
      await openSheet(tester);
      expect(selected(tester, 'Songs'), isTrue);
      expect(selected(tester, 'Albums'), isFalse);
      expect(find.text('Show 2 songs'), findsOneWidget);
      await tester.tap(sheetChip('Songs'));
      await tester.tap(sheetChip('Albums'));
      await tester.pumpAndSettle();
      await show(tester);

      // Music + Albums is the Albums tab, not results (Library › Music: albums
      // (filter result)).
      expect(container.read(libraryFilterProvider).isActive, isFalse);
      expect(container.read(homeTypeProvider), MediaType.music);
      expect(container.read(homeMusicTabProvider), MusicTab.albums);

      // Music alone goes to Artists.
      container
          .read(libraryFilterProvider.notifier)
          .set(const LibraryFilter(types: {MediaType.music}));
      await tester.pumpAndSettle();
      expect(container.read(homeMusicTabProvider), MusicTab.artists);
    });

    testWidgets('Music with both kinds is the Artists tab', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      container
          .read(libraryFilterProvider.notifier)
          .set(
            const LibraryFilter(
              types: {MediaType.music},
              kinds: {EntryKind.album, EntryKind.song},
            ),
          );
      await tester.pumpAndSettle();
      expect(container.read(libraryFilterProvider).isActive, isFalse);
      expect(container.read(homeTypeProvider), MediaType.music);
      expect(container.read(homeMusicTabProvider), MusicTab.artists);
    });

    testWidgets('music with a status narrows the music view in place', (
      tester,
    ) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      container
          .read(libraryFilterProvider.notifier)
          .set(
            const LibraryFilter(
              types: {MediaType.music},
              statuses: {EntryStatus.want},
              kinds: {EntryKind.album},
            ),
          );
      await tester.pumpAndSettle();
      expect(container.read(libraryFilterProvider).isActive, isTrue);
      expect(container.read(homeTypeProvider), MediaType.music);
      expect(container.read(homeMusicTabProvider), MusicTab.albums);
      final music = fixture
          .entriesOfType(MediaType.music)
          .where((e) => !e.seasonalOnly && e.kind != EntryKind.song);
      final wanted = music.where((e) => e.status == EntryStatus.want);
      expect(
        find.text('${wanted.length} of ${music.length} albums'),
        findsOneWidget,
      );
      expect(find.text(wanted.first.title), findsOneWidget);
      expect(find.text('Abbey Road'), findsNothing);
    });

    testWidgets('dropping the type in the sheet takes the home to All', (
      tester,
    ) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Movies');
      await openSheet(tester);
      await tester.tap(sheetChip('Movies'));
      await tester.tap(sheetChip('Want'));
      await tester.pumpAndSettle();
      await show(tester);
      expect(container.read(homeTypeProvider), isNull);
      container.read(libraryFilterProvider.notifier).clear();
      await tester.pumpAndSettle();
      expect(find.text('Search titles and tags'), findsOneWidget);
    });

    testWidgets('Clear all clears the types too', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Shows');
      // Five segments scroll sideways at 360 dp.
      await tester.ensureVisible(inSegments('Done'));
      await tester.tap(inSegments('Done'));
      await tester.pumpAndSettle();
      await openSheet(tester);
      await tester.tap(sheetChip('Movies'));
      await tester.pumpAndSettle();
      await show(tester);
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(container.read(libraryFilterProvider).isActive, isFalse);
      expect(container.read(homeTypeProvider), isNull);
    });
  });

  testWidgets('a filter with no matches spells itself out', (tester) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    container
        .read(libraryFilterProvider.notifier)
        .set(
          const LibraryFilter(
            types: {MediaType.books},
            statuses: {EntryStatus.inProgress},
            tags: {'christmas'},
          ),
        );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'No books are both in progress and tagged #christmas. '
        'Remove a filter to see more.',
      ),
      findsOneWidget,
    );
    expect(find.text('Clear all'), findsNothing);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(container.read(libraryFilterProvider).isActive, isFalse);
  });

  group('search in the list', () {
    Finder box() => find.descendant(
      of: find.byType(SearchField),
      matching: find.byType(TextField),
    );
    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(box(), text);
      await tester.pumpAndSettle();
    }

    Finder inTabs(String label) => find.descendant(
      of: find.byType(ChoiceChips<MusicTab>),
      matching: find.text(label),
    );

    testWidgets('a type list is narrowed in place: "2 of 11 books"', (
      tester,
    ) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Books');
      final books = visibleOf(MediaType.books).length;
      await type(tester, 'king');
      // No screen of its own: the tabs, the chips and the sort are there.
      expect(find.byType(ScrollingTabs<MediaType?>), findsOneWidget);
      expect(find.byType(StatusChips), findsOneWidget);
      expect(find.text('2 of $books books'), findsOneWidget);
      expect(find.text('The Shining'), findsOneWidget);
      expect(find.text('The Long Walk'), findsOneWidget);
      expect(find.text('Dracula'), findsNothing);
      // The status chips keep working, and keep the query.
      await tester.tap(inSegments('Want'));
      await tester.pumpAndSettle();
      expect(find.text('The Shining'), findsOneWidget);
      expect(find.text('The Long Walk'), findsNothing);
      expect(container.read(librarySearchProvider), 'king');
      // The clear button brings the list back.
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(container.read(librarySearchProvider), '');
      expect(find.textContaining(' of '), findsNothing);
    });

    testWidgets('the box has the accent outline while it holds a query', (
      tester,
    ) async {
      await pumpApp(tester, const LibraryHomeScreen());
      Color outline() =>
          ((tester
                              .widget<Container>(
                                find
                                    .descendant(
                                      of: find.byType(SearchField),
                                      matching: find.byType(Container),
                                    )
                                    .first,
                              )
                              .decoration!
                          as BoxDecoration)
                      .border!
                  as Border)
              .top
              .color;
      final theme = Theme.of(tester.element(find.byType(SearchField)));
      expect(outline(), theme.colorScheme.outline);
      await type(tester, 'king');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(outline(), theme.colorScheme.primary);
    });

    testWidgets('a long list searched has no rail and no series rows', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const LibraryHomeScreen(),
        library: padForLongLists(fixture),
      );
      await pickChip(tester, 'Movies');
      expect(find.byKey(EntryListBody.railKey), findsOneWidget);
      await type(tester, 'halloween');
      expect(find.textContaining(' of '), findsOneWidget);
      expect(find.byKey(EntryListBody.railKey), findsNothing);
      expect(find.byKey(EntryListBody.thumbKey), findsNothing);
    });

    testWidgets('other types with results are listed under the results', (
      tester,
    ) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Movies');
      await type(tester, 'king');
      expect(find.text('Paddington 2'), findsOneWidget);
      expect(find.text('IN OTHER TYPES'), findsOneWidget);
      expect(find.text('2 results in Books'), findsOneWidget);
      // Tapping one opens that type with the query kept.
      await tester.tap(find.text('2 results in Books'));
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.books);
      expect(container.read(librarySearchProvider), 'king');
      expect(find.text('The Long Walk'), findsOneWidget);
      expect(find.text('1 result in Movies'), findsOneWidget);
      // Another type picked the usual way clears it.
      await pickChip(tester, 'Games');
      expect(container.read(librarySearchProvider), '');
      expect(tester.widget<TextField>(box()).controller!.text, '');
    });

    testWidgets('a swipe to another type clears the query', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Movies');
      await type(tester, 'king');
      FocusManager.instance.primaryFocus?.unfocus();
      await swipe(tester, left: true);
      expect(container.read(homeTypeProvider), MediaType.shows);
      expect(container.read(librarySearchProvider), '');
    });

    testWidgets('nothing here: the other types and Add', (tester) async {
      MediaType? addedType;
      String? addedTitle;
      final container = await pumpApp(
        tester,
        LibraryHomeScreen(
          onAddEntry: ({type, title}) {
            addedType = type;
            addedTitle = title;
          },
        ),
      );
      await pickChip(tester, 'Games');
      await type(tester, 'King');
      expect(find.text('No games match “King”'), findsOneWidget);
      expect(
        find.text('There are matches under another type.'),
        findsOneWidget,
      );
      expect(find.text('1 result in Movies'), findsOneWidget);
      expect(find.text('2 results in Books'), findsOneWidget);
      expect(find.text('IN OTHER TYPES'), findsNothing);
      await tester.tap(find.text('Add “King”'));
      expect(addedType, MediaType.games);
      expect(addedTitle, 'King');
      await tester.tap(find.text('1 result in Movies'));
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.movies);
      expect(find.text('Paddington 2'), findsOneWidget);

      await type(tester, 'zzzz');
      expect(find.text('No movies match “zzzz”'), findsOneWidget);
      expect(
        find.text(
          'Check the spelling, or add it to your library as a new entry.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a matching tag is a chip above its entries; a tap narrows the '
        'list to that tag in place', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Movies');
      await type(tester, 'hallow');
      final tagged = fixture
          .entriesOfType(MediaType.movies)
          .where((e) => !e.seasonalOnly && e.tags.contains('halloween'))
          .toList();
      final movies = visibleOf(MediaType.movies).length;
      expect(find.byType(SearchTagRow), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SearchTagRow),
          matching: find.textContaining('#halloween  ${tagged.length}'),
        ),
        findsOneWidget,
      );
      expect(find.text(tagged.first.title), findsOneWidget);
      await tester.tap(find.textContaining('#halloween  '));
      await tester.pumpAndSettle();
      // No results screen: the same list, the chip filled, the query kept.
      expect(
        container.read(libraryFilterProvider),
        const LibraryFilter(types: {MediaType.movies}, tags: {'halloween'}),
      );
      expect(container.read(librarySearchProvider), 'hallow');
      expect(find.byType(StatusChips), findsOneWidget);
      expect(find.text('Clear all'), findsNothing);
      expect(find.bySemanticsLabel('Remove #halloween'), findsOneWidget);
      expect(find.text('${tagged.length} of $movies movies'), findsOneWidget);

      // The tag stays picked when the query is cleared.
      await type(tester, '');
      expect(find.bySemanticsLabel('Remove #halloween'), findsOneWidget);
      expect(find.text('${tagged.length} of $movies movies'), findsOneWidget);
      expect(find.text(tagged.first.title), findsOneWidget);

      // A second tap lifts it.
      await tester.tap(find.bySemanticsLabel('Remove #halloween'));
      await tester.pumpAndSettle();
      expect(container.read(libraryFilterProvider), LibraryFilter.none);
      expect(find.byType(SearchTagRow), findsNothing);
      expect(find.text('$movies movies'), findsOneWidget);
    });

    testWidgets('a picked tag leaves only its entries of what the query found, '
        'and another type clears it', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Music');
      // "ro" finds #rock and #electronic, and "Abbey Road" by its title.
      await type(tester, 'ro');
      final albums = fixture
          .entriesOfType(MediaType.music)
          .where((e) => !e.seasonalOnly && e.kind != EntryKind.song);
      final found = searchEntries(albums, 'ro');
      final rock = found.where((e) => e.tags.contains('rock')).length;
      expect(rock, inExclusiveRange(0, found.length));
      await tester.tap(inTabs('Albums ${found.length}'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Discovery'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.textContaining('#rock  '));
      await tester.pumpAndSettle();
      expect(inTabs('Albums $rock'), findsOneWidget);
      expect(find.text('Discovery'), findsNothing);
      expect(find.text('Abbey Road'), findsOneWidget);
      // The other matching tag is still offered, and takes its place.
      await tester.tap(find.textContaining('#electronic  '));
      await tester.pumpAndSettle();
      expect(container.read(libraryFilterProvider).tags, {'electronic'});
      expect(inTabs('Albums 1'), findsOneWidget);
      expect(find.text('Discovery'), findsOneWidget);

      // The tabs have scrolled away with the list; a swipe does the same.
      container.read(homeTypeProvider.notifier).set(MediaType.movies);
      await tester.pumpAndSettle();
      expect(container.read(libraryFilterProvider), LibraryFilter.none);
      expect(container.read(librarySearchProvider), '');
    });

    testWidgets('music: a tag finds the artists who have something tagged so, '
        'and stays picked across the tabs', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Music');
      final total = tester
          .widget<Text>(find.textContaining(RegExp(r'^\d+ artists$')))
          .data!
          .split(' ')
          .first;
      await type(tester, 'classic');
      // Metallica, Pink Floyd, The Beatles, 2Pac, Miles Davis by an album;
      // Creedence Clearwater Revival by a song.
      expect(inTabs('Artists 6'), findsOneWidget);
      expect(inTabs('Albums 5'), findsOneWidget);
      expect(inTabs('Songs 1'), findsOneWidget);
      expect(find.text('6 of $total artists'), findsOneWidget);
      expect(find.text('Metallica'), findsOneWidget);
      expect(find.text('Creedence Clearwater Revival'), findsOneWidget);
      expect(find.text('Radiohead'), findsNothing);

      await tester.tap(find.textContaining('#classic  '));
      await tester.pumpAndSettle();
      expect(container.read(homeMusicTabProvider), MusicTab.artists);
      expect(find.bySemanticsLabel('Remove #classic'), findsOneWidget);
      await type(tester, '');
      expect(inTabs('Artists 6'), findsOneWidget);
      expect(find.text('Radiohead'), findsNothing);
      await tester.tap(inTabs('Songs 1'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Remove #classic'), findsOneWidget);
      expect(find.text('Bad Moon Rising'), findsOneWidget);
      expect(find.text('Human Fly'), findsNothing);
    });

    testWidgets('music: an empty tab says which tabs have the matches', (
      tester,
    ) async {
      await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Music');
      await type(tester, 'human fly');
      // The Cramps are listed for their song.
      expect(inTabs('Artists 1'), findsOneWidget);
      expect(find.text('The Cramps'), findsOneWidget);
      await tester.tap(inTabs('Albums 0'));
      await tester.pumpAndSettle();
      expect(find.text('No albums match “human fly”'), findsOneWidget);
      expect(
        find.text('There are matches under Artists and Songs.'),
        findsOneWidget,
      );
    });

    testWidgets('Home: a tag narrows the results in place and comes along to '
        'a type', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await type(tester, 'hallow');
      await tester.tap(find.textContaining('#halloween  '));
      await tester.pumpAndSettle();
      // Home's own pick, not a filter: no results screen.
      expect(container.read(libraryFilterProvider), LibraryFilter.none);
      expect(find.bySemanticsLabel('Remove #halloween'), findsOneWidget);
      expect(find.byType(ScrollingTabs<MediaType?>), findsOneWidget);
      await type(tester, '');
      expect(find.bySemanticsLabel('Remove #halloween'), findsOneWidget);
      expect(find.text('ACTIVE PLAN'), findsNothing);
      final movies = fixture
          .entriesOfType(MediaType.movies)
          .where((e) => !e.seasonalOnly && e.tags.contains('halloween'))
          .length;
      await tester.tap(find.text('MOVIES · $movies'));
      await tester.pumpAndSettle();
      expect(
        container.read(libraryFilterProvider),
        const LibraryFilter(types: {MediaType.movies}, tags: {'halloween'}),
      );
      expect(find.bySemanticsLabel('Remove #halloween'), findsOneWidget);
    });

    testWidgets('music: the query follows the tabs, each with its count', (
      tester,
    ) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      await pickChip(tester, 'Music');
      final artists = find.textContaining(RegExp(r'^\d+ artists$'));
      final total = tester.widget<Text>(artists).data!.split(' ').first;
      await type(tester, 'pink');
      expect(inTabs('Artists 1'), findsOneWidget);
      expect(inTabs('Albums 1'), findsOneWidget);
      // Every track of the artist's album, from its fetched list.
      expect(inTabs('Songs 10'), findsOneWidget);
      expect(find.text('1 of $total artists'), findsOneWidget);
      expect(find.text('Pink Floyd'), findsOneWidget);
      await tester.tap(inTabs('Albums 1'));
      await tester.pumpAndSettle();
      expect(container.read(librarySearchProvider), 'pink');
      expect(find.text('The Dark Side of the Moon'), findsOneWidget);
      expect(find.text('Abbey Road'), findsNothing);
    });

    testWidgets('music: Songs lists the tracks of an artist the search names', (
      tester,
    ) async {
      Entry? opened;
      await pumpApp(
        tester,
        LibraryHomeScreen(onOpenEntry: (entry) => opened = entry),
      );
      await pickChip(tester, 'Music');
      await tester.tap(inTabs('Songs'));
      await tester.pumpAndSettle();
      // Unsearched, the tab lists the saved songs only.
      expect(find.text('Time'), findsNothing);
      await type(tester, 'pink');
      // Album tracks are not among the saved songs: no "of".
      expect(find.text('10 songs'), findsOneWidget);
      expect(find.text('Speak to Me'), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);
      // A rated track shows its rating; a tap opens its album.
      expect(find.text('10 / 10'), findsOneWidget);
      await tester.tap(find.text('Time'));
      expect(opened?.title, 'The Dark Side of the Moon');

      // A rated track found by its own title is that song alone.
      await type(tester, 'rooster');
      expect(find.text('1 song'), findsOneWidget);
      expect(find.text('Rooster'), findsOneWidget);
      expect(find.text('Them Bones'), findsNothing);

      await type(tester, 'zzzz');
      expect(find.text('No songs match “zzzz”'), findsOneWidget);
    });

    testWidgets('Home: one section per type with results, in type order', (
      tester,
    ) async {
      fixHomeDay();
      final container = await pumpApp(tester, const LibraryHomeScreen());
      expect(find.byType(ActivePlanCard), findsOneWidget);
      await type(tester, 'king');
      // The plan card and the sections give way to the results.
      expect(find.byType(ActivePlanCard), findsNothing);
      expect(find.text('COMING SOON'), findsNothing);
      expect(find.text('3 results'), findsOneWidget);
      expect(find.text('MOVIES · 1'), findsOneWidget);
      expect(find.text('BOOKS · 2'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('MOVIES · 1')).dy,
        lessThan(tester.getTopLeft(find.text('BOOKS · 2')).dy),
      );
      expect(find.text('Book · Stephen King'), findsNWidgets(2));
      // A heading opens its type with the query kept.
      await tester.tap(find.text('BOOKS · 2'));
      await tester.pumpAndSettle();
      expect(container.read(homeTypeProvider), MediaType.books);
      expect(container.read(librarySearchProvider), 'king');
      final books = visibleOf(MediaType.books).length;
      expect(find.text('2 of $books books'), findsOneWidget);
    });

    testWidgets('Home: music lists albums and songs, not artists', (
      tester,
    ) async {
      await pumpApp(tester, const LibraryHomeScreen());
      await type(tester, 'the cramps');
      expect(find.text('MUSIC · 1'), findsOneWidget);
      expect(find.text('Human Fly'), findsOneWidget);
      expect(find.text('Song · The Cramps'), findsOneWidget);
    });

    testWidgets('Home: no results anywhere', (tester) async {
      String? added;
      await pumpApp(
        tester,
        LibraryHomeScreen(onAddEntry: ({type, title}) => added = title),
      );
      await type(tester, 'zelda');
      expect(find.text('No results for “zelda”'), findsOneWidget);
      await tester.tap(find.text('Add “zelda”'));
      expect(added, 'zelda');
    });

    testWidgets('filtered results are narrowed too', (tester) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      container
          .read(libraryFilterProvider.notifier)
          .set(const LibraryFilter(tags: {'halloween'}));
      await tester.pumpAndSettle();
      final all = fixture.entries
          .where((e) => !e.seasonalOnly && e.tags.contains('halloween'))
          .length;
      await type(tester, 'king');
      expect(find.text('1 of $all entries'), findsOneWidget);
      expect(find.text('The Shining'), findsOneWidget);
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(container.read(librarySearchProvider), '');
    });
  });

  testWidgets('an empty library shows an empty state', (tester) async {
    await pumpApp(
      tester,
      const LibraryHomeScreen(),
      library: fixture.copyWith(entries: [], plans: []),
    );
    expect(find.text('Your library is empty'), findsOneWidget);
  });

  testWidgets('seasonal-only entries appear only when included', (
    tester,
  ) async {
    final container = await pumpApp(tester, const LibraryHomeScreen());
    await pickChip(tester, 'Shows');
    expect(find.text('Over the Garden Wall'), findsNothing);
    container
        .read(libraryFilterProvider.notifier)
        .set(
          const LibraryFilter(
            types: {MediaType.shows},
            includeSeasonalOnly: true,
          ),
        );
    await tester.pumpAndSettle();
    // The shows' own view, with them in it; the badge says a filter is on.
    expect(find.byType(StatusChips), findsOneWidget);
    expect(find.text('Over the Garden Wall'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  group('long filtered results', () {
    final long = padForLongLists(fixture);

    testWidgets('several types: type sections and a rail of dots', (
      tester,
    ) async {
      final container = await pumpApp(
        tester,
        const LibraryHomeScreen(),
        library: long,
      );
      container
          .read(libraryFilterProvider.notifier)
          .set(const LibraryFilter(types: {MediaType.movies, MediaType.shows}));
      await tester.pumpAndSettle();
      expect(find.text('MOVIES'), findsOneWidget);
      expect(find.byKey(EntryListBody.railKey), findsOneWidget);
      expect(find.byKey(const ValueKey('rail-dot-Movies')), findsOneWidget);
      expect(find.byKey(const ValueKey('rail-dot-Shows')), findsOneWidget);
      expect(find.text('20s'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('rail-dot-Shows')));
      await tester.pumpAndSettle();
      expect(find.text('SHOWS'), findsOneWidget);
      expect(tester.getTopLeft(find.text('SHOWS')).dy, lessThan(400));
    });

    testWidgets('one type: sections follow the sort, rail of labels', (
      tester,
    ) async {
      // A filter that names a type is that type's own view, so the results
      // are of one type only when the filter names none and one type matches.
      final container = await pumpApp(
        tester,
        const LibraryHomeScreen(),
        library: long.copyWith(
          entries: [
            for (final e in long.entries)
              e.type == MediaType.movies
                  ? e.copyWith(tags: [...e.tags, 'on-film'])
                  : e,
          ],
        ),
      );
      container
          .read(libraryFilterProvider.notifier)
          .set(const LibraryFilter(tags: {'on-film'}));
      container
          .read(displayPreferencesProvider.notifier)
          .setFilteredSort(LibrarySort.yearNewest);
      await tester.pumpAndSettle();
      expect(find.text('MOVIES'), findsNothing);
      expect(find.text('2020s'), findsOneWidget);
      expect(find.text('20s'), findsOneWidget);
      expect(find.byKey(const ValueKey('rail-dot-Movies')), findsNothing);
      // With the chip row hidden, search is not scoped to a chip.
      container.read(homeTypeProvider.notifier).set(MediaType.books);
      await tester.pumpAndSettle();
      expect(find.text('Search titles and tags'), findsOneWidget);
    });

    testWidgets('a short filtered list keeps type headings and no rail', (
      tester,
    ) async {
      final container = await pumpApp(tester, const LibraryHomeScreen());
      container
          .read(libraryFilterProvider.notifier)
          .set(const LibraryFilter(tags: {'clint-eastwood'}));
      await tester.pumpAndSettle();
      expect(find.text('MOVIES'), findsOneWidget);
      expect(find.byKey(EntryListBody.railKey), findsNothing);
    });
  });

  testWidgets(
    'Coming soon leaves out a part of a followed series that is not in the library',
    (tester) async {
      fixHomeDay();
      const gollum = UpcomingPart(
        type: MediaType.movies,
        seriesName: 'The Lord of the Rings',
        entryId: 'movies/the-lord-of-the-rings-the-fellowship-of-the-ring-2001',
        title: 'The Lord of the Rings: The Hunt for Gollum',
        released: Released(2027, 12, 17),
        number: 4,
        source: 'fake:the-lord-of-the-rings-the-hunt-for-gollum',
      );
      await pumpApp(
        tester,
        const LibraryHomeScreen(),
        lookupOverrides: fakeLookupOverrides(
          upcomingParts: MemoryUpcomingPartsStore(const [gollum]),
        ),
      );
      // The home lists only entries set Want (owner's decision, 2026-10-29);
      // the record is kept for the place that will list everything coming.
      expect(find.text('COMING SOON'), findsOneWidget);
      expect(find.text('The Hunt for Gollum'), findsNothing);
      expect(find.text('Movie · The Lord of the Rings'), findsNothing);
      for (final row in tester.widgetList<HomeRow>(find.byType(HomeRow))) {
        expect(row.row.entry!.status, isNot(EntryStatus.done));
      }
    },
  );
}
