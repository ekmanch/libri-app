import 'date_only_converter.dart';
import 'released.dart';

/// Calendar days, as `matches.json` and the link check count them.

/// "2026-12-22" for a day.
String dayText(DateTime day) => DateOnlyConverter.formatDate(day);

/// The day "2026-12-22" names, or null for anything else.
DateTime? tryDay(Object? value) {
  final date = value is String ? Released.tryParse(value) : null;
  return date?.day == null ? null : date!.availableFrom;
}

/// The day of [time], without its clock.
DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// How many calendar days lie between [from] and [to]; negative when [to] is
/// the earlier one. Counted without the clock changes of summer time.
int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
