import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/plan_item.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/features/entry/entry_details_sheet.dart';
import 'package:library_app/features/plans/plan_actions_sheet.dart';
import 'package:library_app/features/plans/plan_entry_sheet.dart';
import 'package:library_app/features/plans/plan_progress.dart';
import 'package:library_app/features/plans/plan_screen.dart';
import 'package:library_app/features/plans/plan_timeline.dart';
import 'package:library_app/features/plans/seasonal_art.dart';
import 'package:library_app/features/plans/when_sheet.dart';
import 'package:library_app/features/shell/fab_action.dart';
import 'package:library_app/features/shell/floating_nav_bar.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:library_app/widgets/chips.dart';

import 'package:library_app/features/library/larger_cover.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fonts.dart';
import '../../helpers/pump_app.dart';

void main() {
  // Real glyph widths: the test font's square glyphs would never fit a
  // plan's name. Before any widget is up: loaded inside a test, the engine's
  // "fonts changed" message leaves a callback behind when the test ends.
  setUpAll(loadAppFonts);

  FixtureLibraryRepository repo(ProviderContainer c) =>
      c.read(libraryRepositoryProvider) as FixtureLibraryRepository;

  Future<ProviderContainer> open(WidgetTester tester, String planId) =>
      pumpApp(tester, PlanScreen(planId: planId, tab: ShellTab.plans));

  Finder check(String title) =>
      find.byWidgetPredicate((w) => w is PlanCheck && w.title == title);

  group('checklist', () {
    testWidgets('groups by type, with progress, tabs and the year chip', (
      tester,
    ) async {
      final container = await open(tester, 'christmas-2026');
      expect(find.text('Christmas'), findsOneWidget);
      expect(find.bySemanticsLabel('Choose year'), findsOneWidget);
      expect(find.text('0 of 6 done'), findsOneWidget);
      expect(find.text('This plan'), findsOneWidget);
      expect(find.text('All Christmas'), findsOneWidget);
      expect(find.text('MOVIES'), findsOneWidget);
      expect(find.text('BOOKS'), findsOneWidget);
      expect(find.text('Die Hard'), findsOneWidget);
      expect(find.textContaining('Rewatch'), findsWidgets);
      expect(find.byKey(const Key('timeline-today')), findsNothing);
      // The "+" button is claimed for the pool.
      expect(
        container.read(fabActionProvider)?.label,
        'Add from All Christmas',
      );
    });

    testWidgets('the check marks the item and the entry done', (tester) async {
      final container = await open(tester, 'christmas-2026');
      await tester.tap(check('Klaus'));
      await tester.pumpAndSettle();
      final library = repo(container).current!;
      final plan = library.planById('christmas-2026')!;
      expect(plan.itemFor('movies/klaus-2019')!.done, isTrue);
      expect(library.entryById('movies/klaus-2019')!.status, EntryStatus.done);
      expect(find.text('1 of 6 done'), findsOneWidget);
      await tester.tap(check('Klaus'));
      await tester.pumpAndSettle();
      expect(
        repo(container).current!
            .planById('christmas-2026')!
            .itemFor('movies/klaus-2019')!
            .done,
        isFalse,
      );
    });

    testWidgets('ticking a show marks its aired seasons; unticking undoes', (
      tester,
    ) async {
      const id = 'shows/over-the-garden-wall-2014';
      final fixture = loadFixture();
      const seasons = [
        Season(season: 1, released: Released(2014), status: EntryStatus.done),
        Season(season: 2, released: Released(2015)),
        Season(season: 3, released: Released(2099), status: EntryStatus.want),
      ];
      final show = fixture
          .entryById(id)!
          .copyWith(status: EntryStatus.done, seasons: seasons);
      final container = await pumpApp(
        tester,
        PlanScreen(planId: 'halloween-2026', tab: ShellTab.plans),
        library: fixture.copyWith(
          entries: [for (final e in fixture.entries) e.id == id ? show : e],
        ),
      );
      await tester.ensureVisible(check('Over the Garden Wall'));
      await tester.pumpAndSettle();
      await tester.tap(check('Over the Garden Wall'));
      await tester.pumpAndSettle();
      // Already Done by its seasons: ticking leaves it as it is.
      expect(repo(container).current!.entryById(id)!.seasons, seasons);
      await tester.tap(check('Over the Garden Wall'));
      await tester.pumpAndSettle();

      final watching = show.copyWith(
        status: EntryStatus.inProgress,
        seasons: [
          seasons[0],
          seasons[1].copyWith(status: EntryStatus.inProgress),
          seasons[2],
        ],
      );
      await repo(container).apply(UpdateEntry(watching));
      await tester.pumpAndSettle();
      await tester.tap(check('Over the Garden Wall'));
      await tester.pumpAndSettle();
      final ticked = repo(container).current!.entryById(id)!;
      expect(
        [for (final s in ticked.seasons!) s.status],
        [EntryStatus.done, EntryStatus.done, EntryStatus.want],
      );
      expect(ticked.status, EntryStatus.done);
      await tester.tap(check('Over the Garden Wall'));
      await tester.pumpAndSettle();
      final unticked = repo(container).current!.entryById(id)!;
      expect(unticked.seasons, watching.seasons);
      expect(unticked.status, EntryStatus.inProgress);
    });

    testWidgets('ticking a one-season show marks both Done, out or not; '
        'unticking puts both back', (tester) async {
      const id = 'shows/over-the-garden-wall-2014';
      final fixture = loadFixture();
      // Saved without a status on the season, by an older build.
      final show = fixture
          .entryById(id)!
          .copyWith(
            status: EntryStatus.want,
            seasons: const [Season(season: 1, released: Released(2099))],
          );
      final container = await pumpApp(
        tester,
        PlanScreen(planId: 'halloween-2026', tab: ShellTab.plans),
        library: fixture.copyWith(
          entries: [for (final e in fixture.entries) e.id == id ? show : e],
        ),
      );
      if (fixture.planById('halloween-2026')!.itemFor(id)!.done) {
        await tester.ensureVisible(check('Over the Garden Wall'));
        await tester.pumpAndSettle();
        await tester.tap(check('Over the Garden Wall'));
        await tester.pumpAndSettle();
      }
      for (final status in [EntryStatus.done, EntryStatus.want]) {
        await tester.ensureVisible(check('Over the Garden Wall'));
        await tester.pumpAndSettle();
        await tester.tap(check('Over the Garden Wall'));
        await tester.pumpAndSettle();
        final now = repo(container).current!.entryById(id)!;
        expect(now.status, status);
        expect(now.seasons!.single.status, status);
      }
    });

    testWidgets('a row opens the entry in the plan', (tester) async {
      await open(tester, 'christmas-2026');
      await tester.tap(find.text('Die Hard'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanEntrySheet), findsOneWidget);
      expect(find.text('Mark as done'), findsOneWidget);
      expect(find.text('When'), findsNothing); // No timeline on this plan.
    });

    testWidgets('a long press on a row opens its actions, not its cover', (
      tester,
    ) async {
      await open(tester, 'christmas-2026');
      await tester.longPress(find.text('Die Hard'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanEntryActionsSheet), findsOneWidget);
      expect(find.byType(PlanEntrySheet), findsNothing);
      expect(find.byType(LargerCoverView), findsNothing);
    });
  });

  for (final (planId, name) in const [
    ('halloween-2026', 'Halloween'),
    ('christmas-2026', 'Christmas'),
  ]) {
    testWidgets('$name fits in full on a narrow phone', (tester) async {
      await pumpApp(
        tester,
        PlanScreen(planId: planId, tab: ShellTab.plans),
        size: const Size(360, 780),
      );
      final paragraph = tester.renderObject<RenderParagraph>(find.text(name));
      expect(paragraph.didExceedMaxLines, isFalse);
      // Short names keep the full size now that the year chip has moved.
      expect(tester.widget<Text>(find.text(name)).style!.fontSize, 32);
    });
  }

  testWidgets('at text scale 1.3 the name still fits on one line', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(
      tester,
      const PlanScreen(planId: 'halloween-2026', tab: ShellTab.plans),
      size: const Size(360, 780),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text('Halloween'),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.widget<Text>(find.text('Halloween')).maxLines, 1);
  });

  testWidgets('a longer name steps down, the longest is cut off', (
    tester,
  ) async {
    final fixture = loadFixture();
    Future<Text> titled(String name) async {
      await pumpApp(
        tester,
        const PlanScreen(planId: 'christmas-2026', tab: ShellTab.plans),
        size: const Size(360, 780),
        library: fixture.copyWith(
          plans: [
            for (final p in fixture.plans)
              p.id == 'christmas-2026' ? p.copyWith(name: name) : p,
          ],
        ),
      );
      return tester.widget<Text>(find.text(name));
    }

    final medium = await titled('Christmas classics');
    expect(medium.style!.fontSize, anyOf(28, 24));
    expect(
      tester
          .renderObject<RenderParagraph>(find.text('Christmas classics'))
          .didExceedMaxLines,
      isFalse,
    );
  });

  testWidgets('the longest names are cut off at the smallest size', (
    tester,
  ) async {
    final fixture = loadFixture();
    const name = 'Christmas movies, books and albums for the whole family';
    await pumpApp(
      tester,
      const PlanScreen(planId: 'christmas-2026', tab: ShellTab.plans),
      size: const Size(360, 780),
      library: fixture.copyWith(
        plans: [
          for (final p in fixture.plans)
            p.id == 'christmas-2026' ? p.copyWith(name: name) : p,
        ],
      ),
    );
    final text = tester.widget<Text>(find.text(name));
    expect(text.style!.fontSize, 24);
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(
      tester.renderObject<RenderParagraph>(find.text(name)).didExceedMaxLines,
      isTrue,
    );
  });

  /// A one-entry plan from Halloween 2026's first undone item, Mononoke,
  /// dated October 10 to 17, 2026; its end date is October 17.
  Future<(ProviderContainer, String)> openMovieNight(
    WidgetTester tester,
  ) async {
    final fixture = loadFixture();
    final halloween = fixture.planById('halloween-2026')!;
    final one = halloween.copyWith(
      id: 'one',
      name: 'Movie night',
      year: null,
      started: false,
      timeline: false,
      seasonalTheme: false,
      tags: [],
      items: [halloween.items.firstWhere((i) => !i.done)],
    );
    expect(one.lastDate, DateTime(2026, 10, 17));
    final container = await pumpApp(
      tester,
      Scaffold(
        body: PlanScreen(planId: 'one', tab: ShellTab.plans),
      ),
      library: fixture.copyWith(plans: [one]),
    );
    return (container, fixture.entryById(one.items.single.entry)!.title);
  }

  testWidgets(
    'ticking the last entry after the end date finishes the plan, with Undo',
    (tester) async {
      seasonClock = () => DateTime(2026, 10, 29);
      addTearDown(() => seasonClock = DateTime.now);
      final (container, title) = await openMovieNight(tester);
      await tester.tap(check(title));
      await tester.pumpAndSettle();
      final ticked = repo(container).current!.planById('one')!;
      expect(ticked.started, isTrue);
      expect(planState(ticked), PlanState.finished);
      expect(find.text('Movie night finished'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      final undone = repo(container).current!.planById('one')!;
      expect(undone.items.single.done, isFalse);
      // Unticking leaves it active, not back to not started.
      expect(planState(undone), PlanState.active);
    },
  );

  testWidgets('the finished message leaves on its own, or on a swipe', (
    tester,
  ) async {
    seasonClock = () => DateTime(2026, 10, 29);
    addTearDown(() => seasonClock = DateTime.now);
    final (container, title) = await openMovieNight(tester);
    await tester.tap(check(title));
    await tester.pumpAndSettle();
    expect(find.text('Movie night finished'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Movie night finished'), findsNothing);
    // Left alone, the plan stays finished.
    expect(
      planState(repo(container).current!.planById('one')!),
      PlanState.finished,
    );

    // Untick and tick again for a second message, and swipe it away.
    await tester.tap(check(title));
    await tester.pumpAndSettle();
    await tester.tap(check(title));
    await tester.pumpAndSettle();
    expect(find.text('Movie night finished'), findsOneWidget);
    await tester.drag(find.text('Movie night finished'), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Movie night finished'), findsNothing);
  });

  testWidgets(
    'ticking the last entry before the end date keeps the plan active',
    (tester) async {
      seasonClock = () => DateTime(2026, 10, 15);
      addTearDown(() => seasonClock = DateTime.now);
      final (container, title) = await openMovieNight(tester);
      await tester.tap(check(title));
      await tester.pumpAndSettle();
      final ticked = repo(container).current!.planById('one')!;
      expect(ticked.items.single.done, isTrue);
      expect(ticked.started, isTrue);
      // Still Active on the end date itself, with no message; it finishes on
      // its own the day after.
      expect(planState(ticked), PlanState.active);
      expect(find.text('Movie night finished'), findsNothing);
      expect(find.text('Undo'), findsNothing);
      expect(
        planState(ticked, today: DateTime(2026, 10, 17)),
        PlanState.active,
      );
      expect(
        planState(ticked, today: DateTime(2026, 10, 18)),
        PlanState.finished,
      );
    },
  );

  group('timeline', () {
    testWidgets('a long press on a card opens its actions', (tester) async {
      await open(tester, 'halloween-2026');
      final card = find.byWidgetPredicate(
        (w) => w is InkWell && w.onLongPress != null,
      );
      expect(card, findsWidgets);
      await tester.longPress(card.first);
      await tester.pumpAndSettle();
      expect(find.byType(PlanEntryActionsSheet), findsOneWidget);
      expect(find.byType(LargerCoverView), findsNothing);
    });

    testWidgets('dated groups with the rail and today, then Whenever', (
      tester,
    ) async {
      await open(tester, 'halloween-2026');
      expect(find.text('Halloween'), findsOneWidget);
      expect(find.text('MOVIE'), findsWidgets);
      // The buckets depend on today's date; the widget shows what the
      // grouping (tested on its own in plan_logic_test) returns.
      final plan = loadFixture().planById('halloween-2026')!;
      final groups = timelineGroups(plan);
      expect(find.text(groups.first.title), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Whenever'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No date'), findsOneWidget);
      expect(find.text('Hereditary'), findsOneWidget);
      expect(
        find.byKey(const Key('timeline-today')),
        groups.any((g) => g.state == TimelineState.current)
            ? findsOneWidget
            : findsNothing,
      );
    });

    testWidgets('the rail is one continuous line through the gaps', (
      tester,
    ) async {
      // Fixed, so there are three groups with a rail whatever the date.
      seasonClock = () => DateTime(2026, 10, 15);
      addTearDown(() => seasonClock = DateTime.now);
      await open(tester, 'halloween-2026');
      final rails = find.byWidgetPredicate(
        (w) =>
            w is CustomPaint &&
            w.painter.runtimeType.toString() == '_RailPainter',
      );
      expect(rails, findsAtLeastNWidgets(3));
      final rects = [for (var i = 0; i < 3; i++) tester.getRect(rails.at(i))];
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i].top, closeTo(rects[i - 1].bottom, 0.01));
        expect(rects[i].left, rects[i - 1].left);
      }
    });

    testWidgets('the entry sheet has a When row that opens the picker', (
      tester,
    ) async {
      // The picker opens on today's month: fixed, so the days tapped below
      // are on it whatever the date (2026-11-04: it opened on November).
      seasonClock = () => DateTime(2026, 10, 15);
      addTearDown(() => seasonClock = DateTime.now);
      final container = await open(tester, 'halloween-2026');
      await tester.scrollUntilVisible(
        find.text('Hereditary'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Hereditary'));
      await tester.pumpAndSettle();
      expect(find.text('When'), findsOneWidget);
      await tester.tap(find.text('When'));
      await tester.pumpAndSettle();
      expect(find.text('Selected'), findsOneWidget);
      await tester.tap(find.widgetWithText(PillChip, 'No date'));
      await tester.pump();
      expect(find.text('No date (Whenever)'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Sat Oct 17'));
      await tester.tap(find.bySemanticsLabel('Sat Oct 31'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(WhenSheet),
          matching: find.text('Oct 17–31'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      final item = repo(container).current!
          .planById('halloween-2026')!
          .itemFor('movies/hereditary-2018')!;
      expect(item.when!.from, DateTime(2026, 10, 17));
      expect(item.when!.to, DateTime(2026, 10, 31));
      expect(
        find.descendant(
          of: find.byType(PlanEntrySheet),
          matching: find.text('Oct 17–31'),
        ),
        findsOneWidget,
      );
    });
  });

  group('seasonal theme', () {
    testWidgets('Halloween: orange accent, strip, web, icon and marker', (
      tester,
    ) async {
      await open(tester, 'halloween-2026');
      final context = tester.element(find.text('Halloween'));
      expect(
        Theme.of(context).colorScheme.primaryContainer,
        SeasonalAccents.halloween,
      );
      expect(find.byType(SeasonalArtView), findsNWidgets(4));
    });

    testWidgets('Christmas: green accent, strip, icon and marker', (
      tester,
    ) async {
      await open(tester, 'christmas-2026');
      final xmas = tester.element(find.text('Christmas'));
      expect(
        Theme.of(xmas).colorScheme.primaryContainer,
        SeasonalAccents.christmas,
      );
      expect(find.byType(SeasonalArtView), findsNWidgets(3));
    });

    testWidgets('with the theme off the plan looks like any other', (
      tester,
    ) async {
      final fixture = loadFixture();
      await pumpApp(
        tester,
        const PlanScreen(planId: 'halloween-2026', tab: ShellTab.plans),
        library: fixture.copyWith(
          plans: [
            for (final p in fixture.plans)
              p.id == 'halloween-2026' ? p.copyWith(seasonalTheme: false) : p,
          ],
        ),
      );
      expect(find.byType(SeasonalArtView), findsNothing);
      final context = tester.element(find.text('Halloween'));
      expect(
        Theme.of(context).colorScheme.primaryContainer,
        accentFor(AccentPick.defaultPick, Brightness.dark).accent,
      );
    });
  });

  group('pool', () {
    Finder toggle(String title) =>
        find.byWidgetPredicate((w) => w is PlanToggle && w.title == title);

    Future<ProviderContainer> openPool(WidgetTester tester) async {
      final container = await open(tester, 'christmas-2026');
      await tester.tap(find.text('All Christmas'));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('lists everything with the tag; the toggle adds', (
      tester,
    ) async {
      final container = await openPool(tester);
      expect(container.read(fabActionProvider)?.label, 'New Christmas entry');
      // The progress row stays on the pool tab too.
      expect(find.text('0 of 6 done'), findsOneWidget);
      expect(find.text('The Nightmare Before Christmas'), findsOneWidget);
      expect(find.textContaining('only in Christmas'), findsWidgets);
      // One button per row: no chip, no Add pill and no ⋮.
      expect(find.text('In 2026'), findsNothing);
      expect(find.text('Add'), findsNothing);
      expect(find.byTooltip('More actions: Klaus'), findsNothing);
      expect(
        find.bySemanticsLabel('Remove from plan: Die Hard'),
        findsOneWidget,
      );

      await tester.tap(
        find.bySemanticsLabel('Add to plan: The Nightmare Before Christmas'),
      );
      await tester.pumpAndSettle();
      final items = repo(container).current!.planById('christmas-2026')!.items;
      // At the end, and a repeat, since it is already Done.
      expect(items.last.entry, 'movies/the-nightmare-before-christmas-1993');
      expect(items.last.repeat, isTrue);
      expect(
        find.bySemanticsLabel(
          'Remove from plan: The Nightmare Before Christmas',
        ),
        findsOneWidget,
      );
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('the toggle removes at once; Undo puts the item back', (
      tester,
    ) async {
      const id = 'movies/klaus-2019';
      final fixture = loadFixture();
      final item = PlanItem(
        entry: id,
        done: true,
        repeat: true,
        note: 'With cocoa',
        when: PlanWhen(
          from: DateTime(2026, 12, 20),
          to: DateTime(2026, 12, 21),
        ),
      );
      final container = await pumpApp(
        tester,
        const PlanScreen(planId: 'christmas-2026', tab: ShellTab.plans),
        library: SetPlanItem('christmas-2026', item).apply(fixture),
      );
      List<PlanItem> items() =>
          repo(container).current!.planById('christmas-2026')!.items;
      final before = items();
      expect(before[1], item);
      await tester.tap(find.text('All Christmas'));
      await tester.pumpAndSettle();
      await tester.tap(toggle('Klaus'));
      await tester.pumpAndSettle();
      expect(items().map((i) => i.entry), isNot(contains(id)));
      expect(repo(container).current!.entryById(id), isNotNull);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Removed Klaus from Christmas 2026'), findsOneWidget);
      // The row stays, with a + now.
      expect(tester.widget<PlanToggle>(toggle('Klaus')).inPlan, isFalse);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(items(), before);
      expect(tester.widget<PlanToggle>(toggle('Klaus')).inPlan, isTrue);
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('the toast leaves after six seconds; a new one replaces it', (
      tester,
    ) async {
      final container = await openPool(tester);
      await tester.tap(toggle('Die Hard'));
      await tester.pumpAndSettle();
      await tester.tap(toggle('Klaus'));
      await tester.pumpAndSettle();
      expect(find.text('Removed Die Hard from Christmas 2026'), findsNothing);
      expect(find.text('Removed Klaus from Christmas 2026'), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
      expect(
        repo(container).current!.planById('christmas-2026')!.items,
        hasLength(4),
      );
    });

    testWidgets('the toggle is 40 dp in the picked accent, or an outline', (
      tester,
    ) async {
      await openPool(tester);
      Material box(String title) => tester.widget<Material>(
        find.descendant(of: toggle(title), matching: find.byType(Material)),
      );
      expect(
        tester.getSize(
          find.descendant(of: toggle('Klaus'), matching: find.byType(Material)),
        ),
        const Size(40, 40),
      );
      final picked = accentFor(AccentPick.defaultPick, Brightness.dark);
      expect(box('Klaus').color, picked.accent);
      final out = box('The Nightmare Before Christmas');
      expect(out.color, Colors.transparent);
      expect(
        (out.shape! as RoundedRectangleBorder).side.color,
        LibraryColors.dark.buttonOutline,
      );
    });
  });

  group('the actions sheet', () {
    Finder inSheet(String text) => find.descendant(
      of: find.byType(PlanEntryActionsSheet),
      matching: find.text(text),
    );

    /// The labels and values of the sheet's rows, top to bottom.
    List<String> texts(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(
        find.descendant(
          of: find.byType(PlanEntryActionsSheet),
          matching: find.byType(Text),
        ),
      ))
        text.data!,
    ];

    Future<ProviderContainer> press(
      WidgetTester tester,
      String title, {
      bool all = false,
    }) async {
      final container = await open(tester, 'christmas-2026');
      if (all) {
        await tester.tap(find.text('All Christmas'));
        await tester.pumpAndSettle();
      }
      await tester.longPress(find.text(title));
      await tester.pumpAndSettle();
      return container;
    }

    Future<void> pick(WidgetTester tester, String label) async {
      await tester.ensureVisible(inSheet(label));
      await tester.tap(inSheet(label));
      await tester.pumpAndSettle();
    }

    PlanItem? itemOf(ProviderContainer container, String plan, String entry) =>
        repo(container).current!.planById(plan)!.itemFor(entry);

    testWidgets('in the plan: the plan\'s actions, then the title\'s', (
      tester,
    ) async {
      await press(tester, 'Klaus');
      expect(texts(tester), [
        'Klaus',
        'Movie · 2019 · Christmas 2026',
        'Mark as done',
        'Rewatch',
        'Plan note…',
        'Dates…',
        'Move to plan',
        'Remove from this plan',
        'Open details',
        'Edit…',
        'Status',
        'Want',
        'Rate…',
        'Not rated',
        'Also add to plan',
        'Delete everywhere…',
      ]);
      expect(
        tester.widget<Text>(inSheet('Remove from this plan')).style!.color,
        LibraryColors.dark.dangerText,
      );
    });

    testWidgets('All tab, not in the plan: Add in place of the plan\'s', (
      tester,
    ) async {
      const id = 'movies/the-nightmare-before-christmas-1993';
      final container = await press(
        tester,
        'The Nightmare Before Christmas',
        all: true,
      );
      expect(texts(tester), [
        'The Nightmare Before Christmas',
        'Movie · 1993 · not in this plan',
        'Add to Christmas 2026',
        'Add as rewatch',
        'Open details',
        'Edit…',
        'Status',
        'Done',
        'Rate…',
        '8 / 10',
        'Also add to plan',
        'Remove #christmas',
        'Delete everywhere…',
      ]);
      await pick(tester, 'Add to Christmas 2026');
      expect(itemOf(container, 'christmas-2026', id), isNotNull);
    });

    testWidgets('All tab, in the plan: the plan\'s actions and Remove #tag', (
      tester,
    ) async {
      final container = await press(tester, 'Klaus', all: true);
      expect(inSheet('Mark as done'), findsOneWidget);
      expect(inSheet('Add to Christmas 2026'), findsNothing);
      await pick(tester, 'Remove #christmas');
      expect(
        repo(container).current!.entryById('movies/klaus-2019')!.tags,
        isNot(contains('christmas')),
      );
      expect(find.text('Klaus'), findsNothing);
    });

    testWidgets('Add as rewatch marks a wanted title as a repeat', (
      tester,
    ) async {
      const id = 'music/now-thats-what-i-call-christmas-various-artists';
      final container = await open(tester, 'christmas-2026');
      await tester.tap(find.text('All Christmas'));
      await tester.pumpAndSettle();
      final row = find.text(loadFixture().entryById(id)!.title);
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.longPress(row);
      await tester.pumpAndSettle();
      await pick(tester, 'Add as relisten');
      expect(itemOf(container, 'christmas-2026', id)!.repeat, isTrue);
    });

    testWidgets('Mark as done ticks it, and then offers the reverse', (
      tester,
    ) async {
      final container = await press(tester, 'Klaus');
      await pick(tester, 'Mark as done');
      expect(
        itemOf(container, 'christmas-2026', 'movies/klaus-2019')!.done,
        isTrue,
      );
      await tester.longPress(find.text('Klaus'));
      await tester.pumpAndSettle();
      await pick(tester, 'Mark as not done');
      expect(
        itemOf(container, 'christmas-2026', 'movies/klaus-2019')!.done,
        isFalse,
      );
    });

    testWidgets(
      'the Rewatch switch applies in the open sheet; a book rereads',
      (tester) async {
        final container = await press(tester, 'Klaus');
        await pick(tester, 'Rewatch');
        expect(find.byType(PlanEntryActionsSheet), findsOneWidget);
        expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
        expect(
          itemOf(container, 'christmas-2026', 'movies/klaus-2019')!.repeat,
          isTrue,
        );
        Navigator.pop(tester.element(find.byType(PlanEntryActionsSheet)));
        await tester.pumpAndSettle();
        await tester.longPress(find.text('A Christmas Carol'));
        await tester.pumpAndSettle();
        expect(inSheet('Reread'), findsOneWidget);
      },
    );

    testWidgets('Plan note and Dates save on the item', (tester) async {
      seasonClock = () => DateTime(2026, 12, 15);
      addTearDown(() => seasonClock = DateTime.now);
      const id = 'movies/klaus-2019';
      final container = await press(tester, 'Klaus');
      await pick(tester, 'Plan note…');
      await tester.enterText(find.byType(TextField), 'With cocoa');
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Klaus'));
      await tester.pumpAndSettle();
      await pick(tester, 'Dates…');
      await tester.tap(find.bySemanticsLabel('Sun Dec 20'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      final item = itemOf(container, 'christmas-2026', id)!;
      expect(item.note, 'With cocoa');
      expect(item.when!.from, DateTime(2026, 12, 20));
    });

    testWidgets('Move to plan keeps done, repeat, note and when', (
      tester,
    ) async {
      const id = 'movies/klaus-2019';
      final item = PlanItem(
        entry: id,
        done: true,
        repeat: true,
        note: 'With cocoa',
        when: PlanWhen(
          from: DateTime(2026, 12, 20),
          to: DateTime(2026, 12, 20),
        ),
      );
      final container = await pumpApp(
        tester,
        const PlanScreen(planId: 'christmas-2026', tab: ShellTab.plans),
        library: SetPlanItem('christmas-2026', item).apply(loadFixture()),
      );
      await tester.longPress(find.text('Klaus'));
      await tester.pumpAndSettle();
      await pick(tester, 'Move to plan');
      // The other plans, not this one.
      expect(find.text('Halloween 2026'), findsOneWidget);
      expect(find.text('Halloween 2025'), findsOneWidget);
      expect(find.text('Christmas 2026'), findsNothing);
      await tester.tap(find.text('Halloween 2025'));
      await tester.pumpAndSettle();
      expect(itemOf(container, 'christmas-2026', id), isNull);
      expect(
        repo(container).current!.planById('halloween-2025')!.items.last,
        item,
      );
    });

    testWidgets('leaving Move to plan changes nothing; the sheet opens again', (
      tester,
    ) async {
      final container = await press(tester, 'Klaus');
      final before = repo(container).current;
      await pick(tester, 'Move to plan');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Halloween 2025'), findsNothing);
      expect(repo(container).current, before);
      await tester.longPress(find.text('Klaus'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanEntryActionsSheet), findsOneWidget);
    });

    testWidgets('a plan that has the title is no place to move it to', (
      tester,
    ) async {
      // The Thing is in both Halloween plans.
      await open(tester, 'halloween-2025');
      await tester.longPress(find.text('The Thing'));
      await tester.pumpAndSettle();
      await pick(tester, 'Move to plan');
      expect(find.text('Christmas 2026'), findsOneWidget);
      expect(find.text('Halloween 2026'), findsNothing);
    });

    testWidgets('Remove from this plan removes at once, with Undo', (
      tester,
    ) async {
      final container = await press(tester, 'Klaus');
      final before = repo(container).current!;
      await pick(tester, 'Remove from this plan');
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Klaus'), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repo(container).current, before);
      expect(find.text('Klaus'), findsOneWidget);
    });

    testWidgets('Status and Rate change the entry', (tester) async {
      const id = 'movies/klaus-2019';
      final container = await press(tester, 'Klaus');
      await pick(tester, 'Status');
      // A movie is never in progress.
      expect(find.text('In progress'), findsNothing);
      await tester.tap(find.text('DNF'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Klaus'));
      await tester.pumpAndSettle();
      expect(inSheet('DNF'), findsOneWidget);
      await pick(tester, 'Rate…');
      await tester.tap(find.bySemanticsLabel('7 out of 10'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      final entry = repo(container).current!.entryById(id)!;
      expect(entry.status, EntryStatus.dnf);
      expect(entry.rating, 7);
    });

    testWidgets('a show with several seasons has no Status row', (
      tester,
    ) async {
      const id = 'shows/the-haunting-of-hill-house-2018';
      final fixture = loadFixture();
      final show = fixture
          .entryById(id)!
          .copyWith(
            seasons: const [
              Season(season: 1, status: EntryStatus.done),
              Season(season: 2, status: EntryStatus.done),
            ],
          );
      await pumpApp(
        tester,
        const PlanScreen(planId: 'halloween-2025', tab: ShellTab.plans),
        library: fixture.copyWith(
          entries: [for (final e in fixture.entries) e.id == id ? show : e],
        ),
      );
      await tester.longPress(find.text(show.title));
      await tester.pumpAndSettle();
      expect(inSheet('Status'), findsNothing);
      expect(inSheet('Rate…'), findsOneWidget);
    });

    testWidgets('Open details: the plan\'s sheet, or the entry\'s outside it', (
      tester,
    ) async {
      await press(tester, 'Klaus');
      await pick(tester, 'Open details');
      expect(find.byType(PlanEntrySheet), findsOneWidget);
      Navigator.pop(tester.element(find.byType(PlanEntrySheet)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Christmas'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('The Nightmare Before Christmas'));
      await tester.pumpAndSettle();
      await pick(tester, 'Open details');
      expect(find.byType(EntryDetailsSheet), findsOneWidget);
    });

    testWidgets('Delete everywhere asks first', (tester) async {
      final container = await press(tester, 'Klaus');
      await pick(tester, 'Delete everywhere…');
      expect(find.text('Delete Klaus?'), findsOneWidget);
      expect(
        repo(container).current!.entryById('movies/klaus-2019'),
        isNotNull,
      );
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('Delete')),
      );
      await tester.pumpAndSettle();
      final library = repo(container).current!;
      expect(library.entryById('movies/klaus-2019'), isNull);
      expect(
        library.planById('christmas-2026')!.itemFor('movies/klaus-2019'),
        isNull,
      );
    });
  });

  group('header menus', () {
    testWidgets('the year chip switches to a sibling plan', (tester) async {
      await open(tester, 'halloween-2026');
      await tester.tap(find.bySemanticsLabel('Choose year'));
      await tester.pumpAndSettle();
      expect(find.text('2025'), findsOneWidget);
      expect(find.text('New year…'), findsOneWidget);
      await tester.tap(find.text('2025'));
      await tester.pumpAndSettle();
      expect(find.text('3 of 3 done'), findsOneWidget);
      expect(find.text('Hill House'), findsNothing);
      expect(find.text('The Haunting of Hill House'), findsOneWidget);
    });

    testWidgets('"New year…" opens a copy for the next year', (tester) async {
      final container = await open(tester, 'halloween-2026');
      await tester.tap(find.bySemanticsLabel('Choose year'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New year…'));
      await tester.pumpAndSettle();
      expect(find.text('New plan'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Halloween'), findsWidgets);
      expect(find.widgetWithText(TextField, '2027'), findsWidgets);
      expect(find.text('Copy from Halloween 2026'), findsOneWidget);
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      final plan = repo(container).current!.planById('halloween-2027')!;
      expect(plan.items.length, 6); // The unfinished ones, without dates.
      expect(plan.items.every((i) => !i.done && i.when == null), isTrue);
      expect(plan.timeline, isTrue);
      expect(find.text('0 of 6 done'), findsOneWidget); // Switched to it.
    });

    testWidgets('the plan menu deletes the plan', (tester) async {
      final container = await open(tester, 'christmas-2026');
      await tester.tap(find.byTooltip('Plan options'));
      await tester.pumpAndSettle();
      expect(find.text('Edit plan'), findsOneWidget);
      expect(find.text('Copy to a new year'), findsOneWidget);
      await tester.tap(find.text('Delete plan'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Christmas 2026?'), findsOneWidget);
      expect(find.text('Its 6 entries stay in your library.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repo(container).current!.planById('christmas-2026'), isNotNull);
      await tester.tap(find.byTooltip('Plan options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Delete plan').last);
      await tester.pumpAndSettle();
      expect(repo(container).current!.planById('christmas-2026'), isNull);
      expect(find.byType(PlanScreen), findsNothing);
    });
  });

  group('the dates in the header', () {
    const key = Key('plan-dates');
    // Wide enough for the name and the dates in the test font's square
    // glyphs too, so these do not depend on the real fonts being loaded.
    const wide = Size(800, 780);

    testWidgets('the plan\'s own dates follow the name, timeline on or off', (
      tester,
    ) async {
      final fixture = loadFixture();
      for (final timeline in [false, true]) {
        final library = fixture.copyWith(
          plans: [
            for (final p in fixture.plans)
              if (p.id == 'christmas-2026')
                p.copyWith(
                  timeline: timeline,
                  when: PlanWhen(
                    from: DateTime(2026, 12, 1),
                    to: DateTime(2026, 12, 24),
                  ),
                )
              else
                p,
          ],
        );
        await pumpApp(
          tester,
          const PlanScreen(planId: 'christmas-2026', tab: ShellTab.plans),
          library: library,
          size: wide,
        );
        final dates = find.byKey(key);
        expect(tester.widget<Text>(dates).data, 'Dec 1–24');
        final style = tester.widget<Text>(dates).style!;
        expect(style.fontSize, 15);
        expect(style.fontWeight, FontWeight.w500);
        expect(style.color, LibraryColors.of(tester.element(dates)).muted);
        // Right after the name, on its line.
        final name = find.text('Christmas');
        expect(
          tester.getTopLeft(dates).dx,
          closeTo(tester.getTopRight(name).dx + 8, 0.5),
        );
        expect(
          tester.getCenter(dates).dy,
          closeTo(tester.getCenter(name).dy, 2),
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('without them the items\' range shows; with neither, nothing', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const PlanScreen(planId: 'halloween-2026', tab: ShellTab.plans),
        size: wide,
      );
      expect(tester.widget<Text>(find.byKey(key)).data, 'Oct 1–31');
      await tester.pumpWidget(const SizedBox());
      await pumpApp(
        tester,
        const PlanScreen(planId: 'christmas-2026', tab: ShellTab.plans),
        size: wide,
      );
      expect(find.byKey(key), findsNothing);
    });

    testWidgets('a name too long to fit beside the dates keeps its line, the '
        'dates go under it', (tester) async {
      final fixture = loadFixture();
      // Too long at 24 px in the real fonts and in the test font alike.
      const name = 'Christmas classics for everyone';
      await pumpApp(
        tester,
        const PlanScreen(planId: 'christmas-2026', tab: ShellTab.plans),
        library: fixture.copyWith(
          plans: [
            for (final p in fixture.plans)
              if (p.id == 'christmas-2026')
                p.copyWith(
                  name: name,
                  when: PlanWhen(
                    from: DateTime(2026, 12, 1),
                    to: DateTime(2026, 12, 24),
                  ),
                )
              else
                p,
          ],
        ),
      );
      expect(tester.widget<Text>(find.text(name)).style!.fontSize, 24);
      final dates = find.byKey(key);
      expect(tester.widget<Text>(dates).data, 'Dec 1–24');
      // Under the name, starting where the name starts.
      expect(
        tester.getTopLeft(dates).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text(name)).dy),
      );
      expect(
        tester.getTopLeft(dates).dx,
        tester.getTopLeft(find.text(name)).dx,
      );
    });
  });
}
