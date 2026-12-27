import 'package:freezed_annotation/freezed_annotation.dart';

import 'date_only_converter.dart';
import 'plan_item.dart';

part 'plan.freezed.dart';
part 'plan.g.dart';

/// A named list of entries, for example "Halloween 2026". An entry matches
/// the plan's tags if it has any of them.
@freezed
abstract class Plan with _$Plan {
  const Plan._();

  const factory Plan({
    required String id,
    required String name,
    int? year,
    @Default([]) List<String> tags,
    @Default(false) bool timeline,
    @JsonKey(name: 'seasonal_theme') @Default(false) bool seasonalTheme,

    /// Set by the Started switch in Plans › Edit plan, and by the app when the
    /// plan's first date arrives. Never cleared on its own.
    @Default(false) bool started,

    /// The plan's own start and end dates (Plans › Edit plan, "Dates"):
    /// full dates, [PlanWhen.from] on or before [PlanWhen.to]. Written right
    /// after `started` and only while set, never as `null`.
    @JsonKey(includeIfNull: false) PlanWhen? when,

    /// The day the plan was finished by hand (Finish plan), present only
    /// while it is: Reopen plan takes it away again. Nothing else sets or
    /// clears it.
    @JsonKey(includeIfNull: false) @DateOnlyConverter() DateTime? finished,
    @Default([]) List<PlanItem> items,
  }) = _Plan;

  factory Plan.fromJson(Map<String, Object?> json) => _$PlanFromJson(json);

  /// The plan's first day: its own start date when it has dates, otherwise
  /// the earliest "When" among the items, or null when none has one. The plan
  /// starts by itself on this day.
  DateTime? get firstDate => when?.from ?? _firstItemDate;

  /// The plan's end date: its own when it has dates, otherwise the latest
  /// "When" end among the items, or null when none has one.
  DateTime? get lastDate => when?.to ?? _lastItemDate;

  /// The range the header and the plans list show: the plan's own dates, or
  /// the items' range without them, or null with neither.
  PlanWhen? get dates {
    if (when != null) return when;
    final first = _firstItemDate, last = _lastItemDate;
    if (first == null || last == null) return null;
    return PlanWhen(from: first, to: last);
  }

  DateTime? get _firstItemDate {
    DateTime? first;
    for (final item in items) {
      final from = item.when?.from;
      if (from != null && (first == null || from.isBefore(first))) {
        first = from;
      }
    }
    return first;
  }

  DateTime? get _lastItemDate {
    DateTime? last;
    for (final item in items) {
      final to = item.when?.to;
      if (to != null && (last == null || to.isAfter(last))) last = to;
    }
    return last;
  }

  /// The name with the year, as the UI shows it: "Halloween 2026".
  String get title => year == null ? name : '$name $year';

  PlanItem? itemFor(String entryId) {
    for (final item in items) {
      if (item.entry == entryId) return item;
    }
    return null;
  }
}
