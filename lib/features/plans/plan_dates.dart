import '../../data/models/plan.dart';
import '../../data/models/plan_item.dart';
import '../../data/models/season.dart';
import '../../widgets/labels.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Oct 17".
String formatMonthDay(DateTime d) =>
    '${monthAbbreviations[d.month - 1]} ${d.day}';

/// "Sat Oct 17".
String formatWeekdayDay(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${formatMonthDay(d)}';

/// "Oct 19–31", "Oct 28 – Nov 2", or "Sat Oct 17" for one day. Years are
/// added only when the period is not in [year].
String formatWhen(PlanWhen when, {int? year}) {
  final from = when.from, to = when.to;
  String withYear(DateTime d, String text) =>
      year != null && d.year != year ? '$text ${d.year}' : text;
  if (when.isSingleDay) return withYear(from, formatWeekdayDay(from));
  if (from.month == to.month && from.year == to.year) {
    return withYear(from, '${formatMonthDay(from)}–${to.day}');
  }
  return '${withYear(from, formatMonthDay(from))} – '
      '${withYear(to, formatMonthDay(to))}';
}

/// The year a plan's dates are read against: its own, or this year for a
/// plan without one. Dates in another year are written with theirs.
int planDatesYear(int? planYear, {DateTime? today}) =>
    planYear ?? (today ?? seasonClock()).year;

/// A plan's range as its header and the plans list show it, "Dec 1–24": its
/// own dates, or its items' range without them; null with neither.
String? formatPlanDates(Plan plan, {DateTime? today}) {
  final dates = plan.dates;
  if (dates == null) return null;
  return formatWhen(dates, year: planDatesYear(plan.year, today: today));
}

/// Midnight of [d], so date arithmetic ignores the time of day.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
