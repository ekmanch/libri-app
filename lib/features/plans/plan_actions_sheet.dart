import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/models/entry.dart';
import '../../data/models/plan.dart';
import '../../data/operations/operations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/entry_row.dart';
import '../../widgets/labels.dart';
import '../../widgets/row_ink_well.dart';
import '../../widgets/sheet_frame.dart';
import 'plan_item_actions.dart';
import 'plan_progress.dart';

/// What [showPlanEntryActions] was closed with. Rewatch is not here: its
/// switch applies in the sheet, which stays open.
enum PlanEntryAction {
  toggleDone,
  note,
  dates,
  move,
  remove,
  add,
  addAsRepeat,
  openDetails,
  edit,
  status,
  rate,
  addToOtherPlan,
  removeTags,
  delete,
}

/// The actions on a title in a plan (Plans › Plan entry actions (long-press)
/// and Plan entry actions (all tab, long-press)): the plan's own first, or
/// adding it for a title that is not in the plan, then the title's. [allTab]
/// adds "Remove #christmas", which takes the title off that tab. The caller
/// runs the picked action.
Future<PlanEntryAction?> showPlanEntryActions(
  BuildContext context, {
  required String planId,
  required String entryId,
  required bool allTab,
}) {
  return showAppSheet<PlanEntryAction>(
    context,
    inheritTheme: true,
    builder: (context) =>
        PlanEntryActionsSheet(planId: planId, entryId: entryId, allTab: allTab),
  );
}

class PlanEntryActionsSheet extends ConsumerWidget {
  const PlanEntryActionsSheet({
    super.key,
    required this.planId,
    required this.entryId,
    required this.allTab,
  });

  final String planId;
  final String entryId;
  final bool allTab;

  /// "Movie · 2026 · Christmas 2026", or "· not in this plan".
  static String subtitle(Entry entry, Plan plan) => [
    entryKindLabel(entry),
    ?(showYears(entry) ?? entry.year?.toString()),
    plan.itemFor(entry.id) == null ? 'not in this plan' : planTitle(plan),
  ].join(' · ');

  /// "Remove #christmas" for the plan's tag on the entry, "Remove tags" when
  /// it has several of the plan's.
  static String removeTagsLabel(Entry entry, Plan plan) {
    final tags = entry.tags.where(plan.tags.contains).toList();
    return tags.length == 1 ? 'Remove #${tags.single}' : 'Remove tags';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider).value;
    final plan = library?.planById(planId);
    final entry = library?.entryById(entryId);
    if (library == null || plan == null || entry == null) {
      // Gone, by a sync. Only a sheet still on top closes itself: one already
      // on its way out must not pop the screen under it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      });
      return const SizedBox(height: 120);
    }
    final item = plan.itemFor(entryId);
    final repeat = repeatLabel(entry.type);

    _ActionRow action(
      PlanEntryAction action,
      String label, {
      String? value,
      bool opens = false,
      bool danger = false,
    }) => _ActionRow(
      label: label,
      value: value,
      opens: opens,
      danger: danger,
      onTap: () => Navigator.pop(context, action),
    );

    return SheetFrame(
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeading(entry.title, subtitle: subtitle(entry, plan)),
          const SizedBox(height: 8),
          const Divider(),
          if (item != null) ...[
            action(
              PlanEntryAction.toggleDone,
              item.done ? 'Mark as not done' : 'Mark as done',
            ),
            _SwitchActionRow(
              label: repeat,
              value: item.repeat,
              onChanged: (on) => ref
                  .read(libraryRepositoryProvider)
                  .apply(SetPlanItem(planId, item.copyWith(repeat: on))),
            ),
            action(PlanEntryAction.note, 'Plan note…'),
            action(PlanEntryAction.dates, 'Dates…'),
            if (moveTargets(library, plan, entryId).isNotEmpty)
              action(PlanEntryAction.move, 'Move to plan', opens: true),
            action(
              PlanEntryAction.remove,
              'Remove from this plan',
              danger: true,
            ),
          ] else ...[
            action(PlanEntryAction.add, 'Add to ${planTitle(plan)}'),
            action(
              PlanEntryAction.addAsRepeat,
              'Add as ${repeat.toLowerCase()}',
            ),
          ],
          const Divider(),
          action(PlanEntryAction.openDetails, 'Open details'),
          action(PlanEntryAction.edit, 'Edit…'),
          // With several seasons the seasons set the status.
          if (!entry.hasSeasonList)
            action(
              PlanEntryAction.status,
              'Status',
              value: entry.status.labelFor(entry.type),
              opens: true,
            ),
          action(
            PlanEntryAction.rate,
            'Rate…',
            value: ratingLabel(entry.rating),
          ),
          action(
            PlanEntryAction.addToOtherPlan,
            'Also add to plan',
            opens: true,
          ),
          if (allTab)
            action(PlanEntryAction.removeTags, removeTagsLabel(entry, plan)),
          const Divider(),
          action(PlanEntryAction.delete, 'Delete everywhere…', danger: true),
        ],
      ),
    );
  }
}

/// One action: the label, on the right the current [value], and a chevron
/// when it [opens] a list of choices.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.label,
    required this.onTap,
    this.value,
    this.opens = false,
    this.danger = false,
  });

  final String label;
  final String? value;
  final bool opens;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = LibraryColors.of(context);
    return Semantics(
      button: true,
      child: RowInkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _rowHeight),
          child: Row(
            children: [
              Expanded(
                child: _ActionLabel(
                  label,
                  color: danger ? colors.dangerText : null,
                ),
              ),
              if (value case final value?) ...[
                const SizedBox(width: 12),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    fontSize: 14.5,
                    height: 1.2,
                    color: colors.muted,
                  ),
                ),
              ],
              if (opens) ...[
                const SizedBox(width: 4),
                StrokeIcon(
                  AppIcons.chevronRight,
                  size: 16,
                  color: colors.muted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A switch among the actions: a tap anywhere on the row turns it, and the
/// sheet stays open.
class _SwitchActionRow extends StatelessWidget {
  const _SwitchActionRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: RowInkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _rowHeight),
          child: Row(
            children: [
              Expanded(child: _ActionLabel(label)),
              IgnorePointer(
                child: Switch(
                  value: value,
                  onChanged: onChanged,
                  padding: EdgeInsets.zero,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The mockup draws the rows 46 high; 48 is the smallest touch target.
const _rowHeight = 48.0;

class _ActionLabel extends StatelessWidget {
  const _ActionLabel(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: color,
      ),
    );
  }
}

/// The plans a title can move to ([moveTargets]), from Move to plan. Resolves
/// with the picked plan's id, or null when dismissed.
Future<String?> showMoveToPlanSheet(
  BuildContext context, {
  required Entry entry,
  required List<Plan> plans,
}) {
  return showAppSheet<String>(
    context,
    inheritTheme: true,
    builder: (context) => SheetFrame(
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeading('Move to plan', subtitle: entry.title),
          const SizedBox(height: 8),
          const Divider(),
          for (final plan in plans)
            _ActionRow(
              label: planTitle(plan),
              onTap: () => Navigator.pop(context, plan.id),
            ),
        ],
      ),
    ),
  );
}
