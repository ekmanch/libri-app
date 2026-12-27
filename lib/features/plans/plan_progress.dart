import '../../data/models/library.dart';
import '../../data/models/plan.dart';
import '../../data/models/season.dart';
import '../../data/operations/plan_operations.dart';
import 'plan_dates.dart';

/// Where a plan stands, as grouped on Plans › Plans overview (the Plans › Edit
/// plan note).
enum PlanState { active, notStarted, finished }

/// Finished: only by hand, while the plan has its finished day
/// ([Plan.finished]), whatever is ticked and whatever its dates (owner's
/// decision, 2026-12-27; the desktop's `plan_state`). Active: Started is on,
/// or the plan's first date has come; it stays Active after its end date and
/// with everything done until the owner finishes it. Otherwise not started.
/// [today] defaults to the app clock ([seasonClock]), so tests can fix the
/// day.
PlanState planState(Plan plan, {DateTime? today}) {
  if (plan.finished != null) return PlanState.finished;
  if (plan.started || planIsDue(plan, today: today)) return PlanState.active;
  return PlanState.notStarted;
}

/// The state as the plan shows it: "Active", "Not started", or "Finished
/// Nov 1", with the year when it is not the plan's.
String planStateLabel(Plan plan, {DateTime? today}) {
  if (plan.finished case final day?) {
    final date = formatMonthDay(day);
    return day.year == planDatesYear(plan.year, today: today)
        ? 'Finished $date'
        : 'Finished $date ${day.year}';
  }
  return switch (planState(plan, today: today)) {
    PlanState.active => 'Active',
    PlanState.notStarted => 'Not started',
    PlanState.finished => 'Finished',
  };
}

/// Whether everything in the plan is done, so a card offers to finish it.
bool isAllDone(Plan plan) =>
    plan.items.isNotEmpty && plan.items.every((i) => i.done);

/// Whether the plan's first date is today or past.
bool planIsDue(Plan plan, {DateTime? today}) {
  final first = plan.firstDate;
  if (first == null) return false;
  return !dateOnly(first).isAfter(dateOnly(today ?? seasonClock()));
}

/// The Started switches to turn on because a plan's first date has come,
/// so the switch always shows the real state. A finished plan is left alone.
List<SetPlanStarted> dueStarts(Library library, {DateTime? today}) => [
  for (final plan in library.plans)
    if (!plan.started && plan.finished == null && planIsDue(plan, today: today))
      SetPlanStarted(plan.id, true),
];

int doneCount(Plan plan) => plan.items.where((i) => i.done).length;

/// "Halloween 2026", or just the name when there is no year.
String planTitle(Plan plan) => plan.title;

/// The plan shown on the library home card: the first active one.
Plan? activePlan(Library library, {DateTime? today}) {
  for (final plan in library.plans) {
    if (planState(plan, today: today) == PlanState.active) return plan;
  }
  return null;
}
