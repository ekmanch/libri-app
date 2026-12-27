import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/plan_item.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/features/plans/plan_screen.dart';
import 'package:library_app/features/plans/plans_screen.dart';

import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('groups plans by state with progress and what is next', (
    tester,
  ) async {
    await pumpApp(tester, const PlansScreen());
    expect(find.text('Plans'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('FINISHED'), findsOneWidget);
    // Christmas has entries but is not started and has no dates yet.
    expect(find.text('NOT STARTED'), findsOneWidget);
    expect(find.text('Halloween 2026'), findsOneWidget);
    expect(find.text('2 of 8 done'), findsOneWidget);
    expect(find.textContaining('Next up: Mononoke, The Mummy'), findsOneWidget);
    expect(find.text('Christmas 2026'), findsOneWidget);
    expect(find.text('Halloween 2025'), findsOneWidget);
    expect(find.text('Finished Nov 1 · Linked to #halloween'), findsOneWidget);
  });

  testWidgets('a plan opens its screen', (tester) async {
    await pumpApp(tester, const PlansScreen());
    await tester.tap(find.text('Halloween 2025'));
    await tester.pumpAndSettle();
    expect(find.byType(PlanScreen), findsOneWidget);
    // In the header, and on the card of the finished plan.
    expect(find.text('3 of 3 done'), findsNWidgets(2));
  });

  testWidgets('a long press on a plan has its actions', (tester) async {
    final container = await pumpApp(tester, const PlansScreen());
    Library library() => (container.read(
      libraryRepositoryProvider,
    ) as FixtureLibraryRepository).current!;
    await tester.longPress(find.text('Halloween 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Active · 2 of 8 done'), findsOneWidget);
    for (final label in [
      'Open',
      'Edit plan…',
      'Finish plan',
      'Copy to a new year…',
      'Delete plan…',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    // At once, with items left.
    await tester.tap(find.text('Finish plan'));
    await tester.pumpAndSettle();
    expect(library().planById('halloween-2026')!.finished, isNotNull);
    expect(find.text('Halloween 2026 finished'), findsOneWidget);
    expect(find.text('No active plan.'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(library().planById('halloween-2026')!.finished, isNull);

    // A finished one is reopened from the same place.
    await tester.longPress(find.text('Halloween 2025'));
    await tester.pumpAndSettle();
    expect(find.text('Finished Nov 1 · 3 of 3 done'), findsOneWidget);
    await tester.tap(find.text('Reopen plan'));
    await tester.pumpAndSettle();
    expect(library().planById('halloween-2025')!.finished, isNull);

    // Delete still asks.
    await tester.longPress(find.text('Christmas 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete plan…'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Christmas 2026?'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete plan'));
    await tester.pumpAndSettle();
    expect(library().planById('christmas-2026'), isNull);
  });

  testWidgets('no plans shows an empty state', (tester) async {
    await pumpApp(
      tester,
      const PlansScreen(),
      library: loadFixture().copyWith(plans: []),
    );
    expect(find.text('No plans yet'), findsOneWidget);
    await tester.tap(find.text('New plan'));
    await tester.pumpAndSettle();
    expect(find.text('Create'), findsOneWidget);
  });

  testWidgets('an active card shows the plan\'s dates, or its items\' range', (
    tester,
  ) async {
    seasonClock = () => DateTime(2026, 12, 12);
    addTearDown(() => seasonClock = DateTime.now);
    final fixture = loadFixture();
    final library = fixture.copyWith(
      plans: [
        for (final p in fixture.plans)
          if (p.id == 'christmas-2026')
            p.copyWith(
              when: PlanWhen(
                from: DateTime(2026, 12, 1),
                to: DateTime(2026, 12, 24),
              ),
            )
          else
            p,
      ],
    );
    await pumpApp(tester, const PlansScreen(), library: library);
    // Christmas is active from its first day, with its own dates under
    // the name.
    expect(find.text('NOT STARTED'), findsNothing);
    final dates = find.text('Dec 1–24');
    expect(dates, findsOneWidget);
    expect(
      tester.getTopLeft(dates).dy,
      greaterThan(tester.getBottomLeft(find.text('Christmas 2026')).dy - 1),
    );
    // Halloween 2026 has none of its own: the range of its items' dates.
    expect(find.text('Oct 1–31'), findsOneWidget);
    // The rows of the other groups keep their one line.
    expect(find.text('Finished Nov 1 · Linked to #halloween'), findsOneWidget);
  });

  testWidgets('a card without any dates shows the name alone', (tester) async {
    final fixture = loadFixture();
    final library = fixture.copyWith(
      plans: [
        for (final p in fixture.plans)
          if (p.id == 'christmas-2026') p.copyWith(started: true),
      ],
    );
    await pumpApp(tester, const PlansScreen(), library: library);
    expect(find.text('Christmas 2026'), findsOneWidget);
    expect(find.text('0 of 6 done'), findsOneWidget);
    expect(find.textContaining('Dec'), findsNothing);
  });
}
