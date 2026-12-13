import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/plan_item.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/features/plans/plan_screen.dart';
import 'package:library_app/features/plans/plans_screen.dart';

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
    expect(find.text('Linked to #halloween'), findsOneWidget);
  });

  testWidgets('a plan opens its screen', (tester) async {
    await pumpApp(tester, const PlansScreen());
    await tester.tap(find.text('Halloween 2025'));
    await tester.pumpAndSettle();
    expect(find.byType(PlanScreen), findsOneWidget);
    expect(find.text('3 of 3 done'), findsOneWidget);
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
    expect(find.text('Linked to #halloween'), findsOneWidget);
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
