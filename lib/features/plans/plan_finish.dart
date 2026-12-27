import 'package:material_ui/material_ui.dart';

import '../../data/models/plan.dart';
import '../../data/models/season.dart';
import '../../data/operations/operations.dart';
import '../../data/repository/library_repository.dart';
import 'plan_dates.dart';
import 'plan_progress.dart';
import 'undo_toast.dart';

/// "Finish plan", or "Reopen plan" on a finished one, wherever a plan has
/// its actions.
String finishLabel(Plan plan) =>
    plan.finished == null ? 'Finish plan' : 'Reopen plan';

/// Finishes [plan] today, at any time and whatever is left of it, with an
/// Undo toast; or reopens a finished one. At once, without asking (owner's
/// decision, 2026-12-27). Its Started switch stays as it is, so a reopened
/// plan is what it was before.
Future<void> toggleFinished(
  ScaffoldMessengerState messenger,
  LibraryRepository repository,
  Plan plan,
) async {
  if (plan.finished != null) {
    // The toast of a plan just finished would undo nothing any more.
    messenger.hideCurrentSnackBar();
    await repository.apply(SetPlanFinished(plan.id, null));
    return;
  }
  await repository.apply(SetPlanFinished(plan.id, dateOnly(seasonClock())));
  showUndoToast(
    messenger,
    message: '${planTitle(plan)} finished',
    onUndo: () => repository.apply(SetPlanFinished(plan.id, null)),
  );
}
