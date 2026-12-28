import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/plan.dart';
import 'package:library_app/data/operations/plan_operations.dart';
import 'package:library_app/features/plans/plan_builders.dart';
import 'package:library_app/features/plans/plan_dates.dart';
import 'package:library_app/features/plans/plan_progress.dart';
import 'package:library_app/features/plans/plan_timeline.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/shared_fixtures.dart';

/// The cases both apps run (`assets/fixtures/plans.json` in
/// `ekmanch/libri-kde`): where a plan stands, when it starts by itself,
/// finishing and reopening it, what a copy takes over and how its dates
/// read. The two apps must never differ.
void main() {
  final fixture = sharedFixture('plans.json');
  Plan planOf(Object? json) => Plan.fromJson(json! as Map<String, Object?>);
  DateTime dayOf(Object? text) => DateTime.parse(text! as String);
  DateTime? maybeDay(Object? text) => text == null ? null : dayOf(text);
  Library holding(Plan plan) => loadFixture().copyWith(plans: [plan]);
  const states = {
    'active': PlanState.active,
    'not_started': PlanState.notStarted,
    'finished': PlanState.finished,
  };

  for (final c in casesOf(fixture, 'states')) {
    test('where a plan stands: ${c['name']}', () {
      final plan = planOf(c['plan']);
      for (final on in casesOf(c, 'on')) {
        final today = dayOf(on['today']);
        expect(
          planState(plan, today: today),
          states[on['state']],
          reason: '$on',
        );
        expect(planStateLabel(plan, today: today), on['label'], reason: '$on');
        final starts = dueStarts(holding(plan), today: today);
        expect(starts.isNotEmpty, on['starts'], reason: '$on');
      }
    });
  }

  for (final c in casesOf(fixture, 'steps')) {
    test('a plan step by step: ${c['name']}', () {
      var library = holding(planOf(c['plan']));
      var today = DateTime(2026, 10, 19);
      for (final step in casesOf(c, 'steps')) {
        final change = step['do']! as Map<String, Object?>;
        final MapEntry(:key, :value) = change.entries.single;
        switch (key) {
          case 'open':
            today = dayOf(value);
            for (final start in dueStarts(library, today: today)) {
              library = start.apply(library);
            }
          case 'start':
            library = SetPlanStarted('p', value! as bool).apply(library);
          case 'finish':
            library = SetPlanFinished('p', maybeDay(value)).apply(library);
          default:
            fail('no step $key');
        }
        final plan = library.planById('p')!;
        expect(plan.started, step['started'], reason: '$step');
        expect(plan.finished, maybeDay(step['finished']), reason: '$step');
        expect(
          planState(plan, today: today),
          states[step['state']],
          reason: '$step',
        );
      }
    });
  }

  for (final c in casesOf(fixture, 'copies')) {
    test('a copy of a plan: ${c['name']}', () {
      final copy = copyPlan(
        planOf(c['plan']),
        id: 'copy',
        name: 'Copy',
        year: c['year'] as int?,
      );
      expect(copy, planOf(c['copy']));
    });
  }

  for (final c in casesOf(fixture, 'dates')) {
    test("a plan's dates: ${c['name']}", () {
      final dates = formatPlanDates(
        planOf(c['plan']),
        today: dayOf(c['today']),
      );
      expect(dates, c['text']);
    });
  }

  // The clock changes only where the computer's time zone has summer time.
  for (final c in casesOf(fixture, 'timeline')) {
    test("a plan's timeline: ${c['name']}", () {
      final plan = planOf(c['plan']);
      for (final on in casesOf(c, 'on')) {
        final groups = timelineGroups(plan, today: dayOf(on['today']));
        expect(
          [
            for (final group in groups)
              [
                group.title,
                [for (final item in group.items) item.entry],
              ],
          ],
          on['groups'],
          reason: '$on',
        );
      }
    });
  }
}
