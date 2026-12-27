import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/models/plan.dart';
import 'package:library_app/data/models/plan_item.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/features/plans/plan_form_screen.dart';
import 'package:library_app/features/plans/when_sheet.dart';
import 'package:library_app/widgets/chips.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  FixtureLibraryRepository repo(ProviderContainer c) =>
      c.read(libraryRepositoryProvider) as FixtureLibraryRepository;

  Finder hinted(String hint) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == hint,
  );

  /// Scrolls the form until [finder] is built and clear of the edges.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('new plan: a free-form plan with the Settings defaults', (
    tester,
  ) async {
    final container = await pumpApp(tester, const PlanFormScreen.create());
    expect(find.text('New plan'), findsOneWidget);
    expect(find.text('Seasonal theme'), findsNothing);
    expect(find.text('Start with'), findsOneWidget);
    final create = find.widgetWithText(FilledButton, 'Create');
    expect(tester.widget<FilledButton>(create).onPressed, isNull);
    await tester.enterText(hinted('Summer vacation'), 'Summer vacation');
    await tester.pump();
    const timelineHelp =
        'A plain checklist without dates. Starts off, as set in Settings.';
    await reveal(tester, find.text(timelineHelp));
    expect(find.text(timelineHelp), findsOneWidget);
    await tester.tap(create);
    await tester.pumpAndSettle();
    final plan = repo(container).current!.planById('summer-vacation')!;
    expect(plan.year, isNull);
    expect(plan.tags, isEmpty);
    expect(plan.timeline, isFalse);
    expect(plan.seasonalTheme, isTrue);
    expect(plan.items, isEmpty);
  });

  testWidgets('linked tags reveal the seasonal switch', (tester) async {
    final container = await pumpApp(tester, const PlanFormScreen.create());
    await tester.enterText(hinted('Summer vacation'), 'Spooky');
    await tester.enterText(hinted('2027'), '2027');
    await tester.tap(find.text('Choose from your tags'));
    await tester.pumpAndSettle();
    expect(find.text('Linked hashtags'), findsOneWidget);
    await tester.enterText(hinted('Search tags'), 'hallo');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(PillChip, '#christmas'), findsNothing);
    await tester.tap(find.widgetWithText(PillChip, '#halloween'));
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text('#halloween'), findsOneWidget);
    expect(find.text('Seasonal theme'), findsOneWidget);
    expect(
      find.text('Halloween artwork and an orange accent inside this plan.'),
      findsOneWidget,
    );
    await reveal(tester, find.byType(Switch).last);
    await tester.tap(find.byType(Switch).last); // Timeline on.
    await tester.pump();
    expect(
      find.text('Entries sit on a timeline, each with a day or a period.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    final plan = repo(container).current!.planById('spooky-2027')!;
    expect(plan.tags, ['halloween']);
    expect(plan.year, 2027);
    expect(plan.timeline, isTrue);
  });

  testWidgets('a plan name stops at 60 characters', (tester) async {
    await pumpApp(tester, const PlanFormScreen.create());
    await tester.enterText(hinted('Summer vacation'), 'x' * 80);
    await tester.pump();
    expect(
      tester
          .widget<TextField>(hinted('Summer vacation'))
          .controller!
          .text
          .length,
      60,
    );
    expect(find.text('60/60'), findsNothing); // No counter.
  });

  testWidgets('a bad year blocks Create', (tester) async {
    await pumpApp(tester, const PlanFormScreen.create());
    await tester.enterText(hinted('Summer vacation'), 'X');
    await tester.enterText(hinted('2027'), '27');
    await tester.pump();
    expect(find.text('A year like 2027'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Create'))
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    '"Copy a plan" offers the latest plan and copies its open items',
    (tester) async {
      final container = await pumpApp(tester, const PlanFormScreen.create());
      await tester.tap(find.text('Copy a plan'));
      await tester.pumpAndSettle();
      // The most recent plan is offered and fills the form.
      expect(find.widgetWithText(TextField, 'Christmas'), findsWidgets);
      expect(find.widgetWithText(TextField, '2027'), findsWidgets);
      await reveal(tester, find.text('Copy from Christmas 2026'));
      expect(find.text('Copy from Christmas 2026'), findsOneWidget);
      expect(find.text('#christmas'), findsOneWidget);
      // The sheet can change it.
      await tester.tap(find.text('Copy from Christmas 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Copy from'), findsOneWidget);
      await tester.tap(find.text('Halloween 2025'));
      await tester.pumpAndSettle();
      expect(find.text('Copy from Halloween 2025'), findsOneWidget);
      expect(find.text('#halloween'), findsOneWidget);
      await tester.tap(find.text('Copy from Halloween 2025'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Christmas 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pumpAndSettle();
      final plan = repo(container).current!.planById('christmas-2027')!;
      expect(plan.items.length, 6);
      expect(plan.tags, ['christmas']);
    },
  );

  testWidgets('edit plan: edit saves, and Delete plan removes it', (
    tester,
  ) async {
    final fixture = loadFixture();
    final plan = fixture.planById('christmas-2026')!;
    final container = await pumpApp(tester, PlanFormScreen.edit(plan));
    expect(find.text('Edit plan'), findsOneWidget);
    expect(find.text('Start with'), findsNothing);
    expect(find.widgetWithText(TextField, 'Christmas'), findsWidgets);
    await tester.enterText(
      find.widgetWithText(TextField, 'Christmas').first,
      'Yule',
    );
    await tester.scrollUntilVisible(
      find.text('Timeline'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Scroll the switch well clear of the pinned Delete plan button.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).last); // Timeline on.
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = repo(container).current!.planById('christmas-2026')!;
    expect(saved.name, 'Yule');
    expect(saved.timeline, isTrue);
    expect(saved.items.length, 6);
  });

  testWidgets('edit plan: Delete plan asks and removes it', (tester) async {
    final plan = loadFixture().planById('christmas-2026')!;
    final container = await pumpApp(tester, PlanFormScreen.edit(plan));
    await tester.scrollUntilVisible(
      find.text('Delete plan'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Delete plan'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Christmas 2026?'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete plan').last);
    await tester.pumpAndSettle();
    expect(repo(container).current!.planById('christmas-2026'), isNull);
    expect(find.byType(PlanFormScreen), findsNothing);
  });

  testWidgets('edit plan: the Started switch shows the state and saves it', (
    tester,
  ) async {
    final plan = loadFixture().planById('christmas-2026')!;
    final container = await pumpApp(tester, PlanFormScreen.edit(plan));
    expect(find.text('Started'), findsOneWidget);
    expect(find.textContaining('Turns on by itself'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(
      find.textContaining('Stays active until you finish it'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      repo(container).current!.planById('christmas-2026')!.started,
      isTrue,
    );
  });

  testWidgets('edit plan: Finish plan acts at once, and a save keeps it', (
    tester,
  ) async {
    final plan = loadFixture().planById('christmas-2026')!;
    final container = await pumpApp(tester, PlanFormScreen.edit(plan));
    Plan now() => repo(container).current!.planById('christmas-2026')!;
    await tester.tap(find.text('Finish plan'));
    await tester.pumpAndSettle();
    expect(now().finished, isNotNull);
    expect(find.text('Christmas 2026 finished'), findsOneWidget);
    // The form stays, with nothing to start on a finished plan.
    expect(find.byType(PlanFormScreen), findsOneWidget);
    expect(find.text('Started'), findsNothing);
    expect(find.text('Reopen plan'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Yule');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(now().name, 'Yule');
    expect(now().finished, isNotNull);
    expect(now().started, isFalse);
  });

  testWidgets('new plan: a new plan has no Started switch', (tester) async {
    await pumpApp(tester, PlanFormScreen.create());
    expect(find.text('Started'), findsNothing);
  });

  group('dates', () {
    setUp(() {
      seasonClock = () => DateTime(2026, 12, 12);
      addTearDown(() => seasonClock = DateTime.now);
    });

    const help =
        'When the plan runs. It starts by itself on the first day and stays '
        "active until you finish it. Leave empty to use the titles' dates.";

    testWidgets('edit plan: a period picked in the sheet is saved, right '
        'after started', (tester) async {
      final plan = loadFixture().planById('christmas-2026')!;
      final container = await pumpApp(tester, PlanFormScreen.edit(plan));
      expect(find.text('Dates (optional)'), findsOneWidget);
      expect(find.text('No dates'), findsOneWidget);
      expect(find.text(help), findsOneWidget);
      expect(find.byTooltip('Clear dates'), findsNothing);
      // The field sits right under Name and Year, above Started.
      expect(
        tester.getTopLeft(find.text('Dates (optional)')).dy,
        lessThan(tester.getTopLeft(find.text('Started')).dy),
      );

      await tester.tap(find.text('No dates'));
      await tester.pumpAndSettle();
      final sheet = find.byType(WhenSheet);
      Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
      expect(inSheet(find.text('Plan dates')), findsOneWidget);
      expect(inSheet(find.text('December 2026')), findsOneWidget);
      expect(
        inSheet(find.text('Tap a day, then a later one for a period.')),
        findsOneWidget,
      );
      // The item sheet's quick picks are left out.
      expect(find.text('This week'), findsNothing);
      expect(find.text('Next week'), findsNothing);
      expect(find.text('No date'), findsNothing);
      expect(inSheet(find.text('No dates')), findsOneWidget);
      await tester.tap(inSheet(find.bySemanticsLabel('Tue Dec 1')));
      await tester.pump();
      expect(inSheet(find.text('Tue Dec 1')), findsOneWidget);
      await tester.tap(inSheet(find.bySemanticsLabel('Thu Dec 24')));
      await tester.pump();
      expect(inSheet(find.text('Dec 1–24')), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();

      expect(find.text('Dec 1–24'), findsOneWidget);
      expect(find.text('No dates'), findsNothing);
      final clear = find.byTooltip('Clear dates');
      expect(clear, findsOneWidget);
      final target = find.ancestor(
        of: clear,
        matching: find.byType(IconButton),
      );
      expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final saved = repo(container).current!;
      expect(
        saved.planById('christmas-2026')!.when,
        PlanWhen(from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 24)),
      );
      expect(
        encodeLibrary(saved),
        contains(
          '      "started": false,\n'
          '      "when": {\n'
          '        "from": "2026-12-01",\n'
          '        "to": "2026-12-24"\n'
          '      },\n'
          '      "items": [',
        ),
      );
    });

    testWidgets('edit plan: the clear button removes the dates and the key', (
      tester,
    ) async {
      final fixture = loadFixture();
      final dated = fixture.copyWith(
        plans: [
          for (final p in fixture.plans)
            if (p.id == 'christmas-2026')
              p.copyWith(
                when: PlanWhen(
                  from: DateTime(2026, 12, 5),
                  to: DateTime(2026, 12, 5),
                ),
              )
            else
              p,
        ],
      );
      final container = await pumpApp(
        tester,
        PlanFormScreen.edit(dated.planById('christmas-2026')!),
        library: dated,
      );
      // One day reads with its weekday.
      expect(find.text('Sat Dec 5'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear dates'));
      await tester.pump();
      expect(find.text('No dates'), findsOneWidget);
      expect(find.byType(WhenSheet), findsNothing);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final saved = repo(container).current!;
      expect(saved.planById('christmas-2026')!.when, isNull);
      // Without dates the plan is written exactly as the fixture has it.
      expect(encodeLibrary(saved), encodeLibrary(fixture));
    });

    testWidgets('edit plan: a plan without dates saves byte-identical', (
      tester,
    ) async {
      final fixture = loadLinkedFixture();
      final container = await pumpApp(
        tester,
        PlanFormScreen.edit(fixture.planById('christmas-2026')!),
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(encodeLibrary(repo(container).current!), encodeLibrary(fixture));
    });

    testWidgets('edit plan: Clear in the sheet empties the selection; the year '
        'shows only when it is not the plan\'s', (tester) async {
      final fixture = loadFixture();
      final plan = fixture
          .planById('christmas-2026')!
          .copyWith(
            when: PlanWhen(
              from: DateTime(2027, 1, 2),
              to: DateTime(2027, 1, 6),
            ),
          );
      await pumpApp(tester, PlanFormScreen.edit(plan));
      expect(find.text('Jan 2–6 2027'), findsOneWidget);
      await tester.tap(find.text('Jan 2–6 2027'));
      await tester.pumpAndSettle();
      final sheet = find.byType(WhenSheet);
      // The sheet opens on the month of the dates.
      expect(
        find.descendant(of: sheet, matching: find.text('January 2027')),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(OutlinedButton, 'Clear'));
      await tester.pump();
      expect(
        find.descendant(of: sheet, matching: find.text('No dates')),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(find.text('No dates'), findsOneWidget);
    });

    testWidgets('new plan: the dates are saved with the plan', (tester) async {
      final container = await pumpApp(tester, const PlanFormScreen.create());
      expect(find.text('Dates (optional)'), findsOneWidget);
      expect(find.text(help), findsOneWidget);
      await tester.enterText(hinted('Summer vacation'), 'Advent');
      await tester.pump();
      await tester.tap(find.text('No dates'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Tue Dec 1'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Thu Dec 24'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pumpAndSettle();
      expect(
        repo(container).current!.planById('advent')!.when,
        PlanWhen(from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 24)),
      );
    });
  });
}
