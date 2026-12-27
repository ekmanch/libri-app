import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/models/plan.dart';
import '../../data/operations/operations.dart';
import '../../widgets/sheet_action_row.dart';
import '../../widgets/sheet_frame.dart';
import 'plan_builders.dart';
import 'plan_dialogs.dart';
import 'plan_finish.dart';
import 'plan_form_screen.dart';
import 'plan_progress.dart';

/// What the sheet over a plan in the Plans list was closed with.
enum _PlanAction { open, edit, finish, copy, delete }

/// The actions on a plan in the Plans list (Plans › Plan actions
/// (long-press)), and what was picked there: Open ([onOpen]), Edit plan…,
/// Finish plan or Reopen plan at once, Copy to a new year…, Delete plan…
/// after its question.
Future<void> showPlanActions(
  BuildContext context,
  WidgetRef ref,
  Plan plan, {
  required VoidCallback onOpen,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final repository = ref.read(libraryRepositoryProvider);
  final action = await showAppSheet<_PlanAction>(
    context,
    builder: (context) {
      SheetActionRow row(
        _PlanAction action,
        String label, {
        bool danger = false,
      }) => SheetActionRow(
        label: label,
        danger: danger,
        onTap: () => Navigator.pop(context, action),
      );
      return SheetFrame(
        scrollable: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeading(
              planTitle(plan),
              subtitle: '${planStateLabel(plan)} · ${progressLabel(plan)}',
            ),
            const SizedBox(height: 8),
            const Divider(),
            row(_PlanAction.open, 'Open'),
            row(_PlanAction.edit, 'Edit plan…'),
            row(_PlanAction.finish, finishLabel(plan)),
            row(_PlanAction.copy, 'Copy to a new year…'),
            const Divider(),
            row(_PlanAction.delete, 'Delete plan…', danger: true),
          ],
        ),
      );
    },
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _PlanAction.open:
      onOpen();
    case _PlanAction.edit:
      await openEditPlanForm(context, plan);
    case _PlanAction.finish:
      await toggleFinished(messenger, repository, plan);
    case _PlanAction.copy:
      await openNewPlanForm(context, copyFrom: plan);
    case _PlanAction.delete:
      if (await confirmDeletePlan(context, plan)) {
        await repository.apply(DeletePlan(plan.id));
      }
  }
}
