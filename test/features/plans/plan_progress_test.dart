import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/plan.dart';
import 'package:library_app/data/models/plan_item.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/features/plans/plan_dates.dart';
import 'package:library_app/features/plans/plan_progress.dart';

import '../../helpers/pump_app.dart';

void main() {
  final today = DateTime(2026, 10, 11);

  test('plan state from Started, its dates and its items', () {
    const empty = Plan(id: 'a', name: 'A');
    expect(planState(empty, today: today), PlanState.notStarted);
    // An empty plan is never finished, even when started.
    expect(
      planState(empty.copyWith(started: true), today: today),
      PlanState.active,
    );
    const some = Plan(
      id: 'b',
      name: 'B',
      items: [
        PlanItem(entry: 'x', done: true),
        PlanItem(entry: 'y'),
      ],
    );
    expect(planState(some, today: today), PlanState.notStarted);
    expect(
      planState(some.copyWith(started: true), today: today),
      PlanState.active,
    );
    expect(doneCount(some), 1);
    const all = Plan(
      id: 'c',
      name: 'C',
      year: 2025,
      items: [PlanItem(entry: 'x', done: true)],
    );
    expect(planState(all), PlanState.finished);
    expect(planTitle(all), 'C 2025');
    expect(planTitle(empty), 'A');
  });

  test('the first date makes a plan active and turns Started on', () {
    final dated = Plan(
      id: 'd',
      name: 'D',
      items: [
        PlanItem(
          entry: 'x',
          when: PlanWhen(
            from: DateTime(2026, 10, 20),
            to: DateTime(2026, 10, 22),
          ),
        ),
      ],
    );
    expect(planState(dated, today: today), PlanState.notStarted);
    final onTheDay = DateTime(2026, 10, 20);
    expect(planState(dated, today: onTheDay), PlanState.active);
    // Long after the end date it stays active until every entry is done.
    expect(planState(dated, today: DateTime(2027, 3, 1)), PlanState.active);
    final library = loadFixture().copyWith(plans: [dated]);
    expect(dueStarts(library, today: today), isEmpty);
    final starts = dueStarts(library, today: onTheDay);
    expect(starts.single.planId, 'd');
    final started = starts.single.apply(library).planById('d')!;
    expect(started.started, isTrue);
    expect(dueStarts(starts.single.apply(library), today: onTheDay), isEmpty);
  });

  test('a plan with everything done finishes only after its end date', () {
    final plan = Plan(
      id: 'e',
      name: 'E',
      started: true,
      items: [
        PlanItem(
          entry: 'x',
          done: true,
          when: PlanWhen(
            from: DateTime(2026, 10, 1),
            to: DateTime(2026, 10, 3),
          ),
        ),
        PlanItem(
          entry: 'y',
          done: true,
          when: PlanWhen(
            from: DateTime(2026, 10, 19),
            to: DateTime(2026, 10, 31),
          ),
        ),
        const PlanItem(entry: 'z', done: true),
      ],
    );
    expect(plan.lastDate, DateTime(2026, 10, 31));
    // Before and on the end date it stays Active: more may be added.
    expect(planState(plan, today: DateTime(2026, 10, 23)), PlanState.active);
    expect(planState(plan, today: DateTime(2026, 10, 31)), PlanState.active);
    // The first day after the end date finishes it on its own.
    expect(planState(plan, today: DateTime(2026, 11, 1)), PlanState.finished);
    // The default day is the app clock.
    seasonClock = () => DateTime(2026, 10, 30);
    addTearDown(() => seasonClock = DateTime.now);
    expect(planState(plan), PlanState.active);
    seasonClock = () => DateTime(2026, 11, 1);
    expect(planState(plan), PlanState.finished);
    // An entry left to do keeps it Active after the end date too.
    final open = plan.copyWith(
      items: [
        ...plan.items.take(2),
        const PlanItem(entry: 'z'),
      ],
    );
    expect(planState(open, today: DateTime(2026, 11, 1)), PlanState.active);
    // No dates: finished as soon as everything is done.
    final undated = plan.copyWith(
      items: [for (final i in plan.items) i.copyWith(when: null)],
    );
    expect(undated.lastDate, isNull);
    expect(
      planState(undated, today: DateTime(2026, 10, 23)),
      PlanState.finished,
    );
    // The home card keeps a plan that is all done until its end date.
    final library = loadFixture().copyWith(plans: [plan]);
    expect(activePlan(library, today: DateTime(2026, 10, 31))?.id, 'e');
    expect(activePlan(library, today: DateTime(2026, 11, 1)), isNull);
  });

  test('the fixture has Halloween 2026 as the active plan', () {
    final plan = activePlan(loadFixture());
    expect(plan?.id, 'halloween-2026');
  });

  test('a plan\'s own dates start and finish it, ahead of its items\'', () {
    PlanWhen days(int from, int to) =>
        PlanWhen(from: DateTime(2026, 12, from), to: DateTime(2026, 12, to));
    final items = Plan(
      id: 'f',
      name: 'F',
      items: [
        PlanItem(entry: 'x', done: true, when: days(9, 9)),
        PlanItem(entry: 'y', done: true, when: days(10, 20)),
      ],
    );
    final plan = items.copyWith(when: days(1, 24));
    // Without dates of its own the plan runs over its items' range.
    expect(items.firstDate, DateTime(2026, 12, 9));
    expect(items.lastDate, DateTime(2026, 12, 20));
    expect(items.dates, days(9, 20));
    expect(planIsDue(items, today: DateTime(2026, 12, 8)), isFalse);
    expect(planIsDue(items, today: DateTime(2026, 12, 9)), isTrue);
    expect(planState(items, today: DateTime(2026, 12, 20)), PlanState.active);
    expect(planState(items, today: DateTime(2026, 12, 21)), PlanState.finished);
    // With them, they decide: it starts on the 1st, before any item's day,
    // and finishes after the 24th, not after the last item's.
    expect(plan.firstDate, DateTime(2026, 12, 1));
    expect(plan.lastDate, DateTime(2026, 12, 24));
    expect(plan.dates, days(1, 24));
    final open = plan.copyWith(
      items: [for (final i in plan.items) i.copyWith(done: false)],
    );
    expect(planIsDue(open, today: DateTime(2026, 11, 30)), isFalse);
    expect(
      planState(open, today: DateTime(2026, 11, 30)),
      PlanState.notStarted,
    );
    expect(planIsDue(open, today: DateTime(2026, 12, 1)), isTrue);
    expect(planState(open, today: DateTime(2026, 12, 1)), PlanState.active);
    final library = loadFixture().copyWith(plans: [open]);
    expect(dueStarts(library, today: DateTime(2026, 11, 30)), isEmpty);
    expect(dueStarts(library, today: DateTime(2026, 12, 1)).single.planId, 'f');
    expect(planState(plan, today: DateTime(2026, 12, 21)), PlanState.active);
    expect(planState(plan, today: DateTime(2026, 12, 24)), PlanState.active);
    expect(planState(plan, today: DateTime(2026, 12, 25)), PlanState.finished);
    // Left to do, it stays active after its end date.
    expect(
      planState(open.copyWith(started: true), today: DateTime(2027, 2, 1)),
      PlanState.active,
    );
    // A plan with dates and no dated item follows its dates too.
    final bare = Plan(
      id: 'g',
      name: 'G',
      when: days(1, 24),
      items: const [PlanItem(entry: 'x', done: true)],
    );
    expect(planState(bare, today: DateTime(2026, 12, 24)), PlanState.active);
    expect(planState(bare, today: DateTime(2026, 12, 25)), PlanState.finished);
    // Neither: no dates at all.
    expect(bare.copyWith(when: null).dates, isNull);
  });

  test('a plan\'s range is written against its year', () {
    final plan = Plan(
      id: 'h',
      name: 'H',
      year: 2026,
      when: PlanWhen(from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 24)),
    );
    expect(formatPlanDates(plan), 'Dec 1–24');
    expect(formatPlanDates(plan.copyWith(year: 2027)), 'Dec 1–24 2026');
    expect(
      formatPlanDates(
        plan.copyWith(
          when: PlanWhen(
            from: DateTime(2026, 12, 5),
            to: DateTime(2026, 12, 5),
          ),
        ),
      ),
      'Sat Dec 5',
    );
    // Without a year, this year is the one left out.
    final noYear = plan.copyWith(year: null);
    expect(formatPlanDates(noYear, today: DateTime(2026, 6, 1)), 'Dec 1–24');
    expect(
      formatPlanDates(noYear, today: DateTime(2027, 6, 1)),
      'Dec 1–24 2026',
    );
    expect(formatPlanDates(const Plan(id: 'i', name: 'I')), isNull);
  });
}
