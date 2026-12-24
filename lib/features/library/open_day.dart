import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/season.dart';
import '../plans/plan_dates.dart';

/// The day the lists of what is coming were last built for. A screen left
/// open past midnight kept the day before: what came out that day stayed
/// under Coming soon until something else changed. The shell refreshes it
/// when the app comes back to the foreground, and a screen that asks
/// [seasonClock] what is out watches it to be built again.
final openDayProvider = NotifierProvider<OpenDay, DateTime>(OpenDay.new);

class OpenDay extends Notifier<DateTime> {
  @override
  DateTime build() => dateOnly(seasonClock());

  void refresh() => state = dateOnly(seasonClock());
}
