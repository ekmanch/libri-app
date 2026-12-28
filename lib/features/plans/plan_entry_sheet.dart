import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/app_settings.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/bordered_row.dart';
import '../../widgets/chips.dart';
import '../../widgets/labels.dart';
import '../../widgets/row_ink_well.dart';
import '../../widgets/section_heading.dart';
import '../../widgets/sheet_frame.dart';
import '../entry/entry_form_screen.dart';
import '../entry/entry_header.dart';
import '../settings/display_preferences.dart';
import '../settings/entry_view.dart';
import 'plan_dates.dart';
import 'plan_done.dart';
import 'plan_item_actions.dart';

/// Opens an entry's details inside a plan (Plans › Entry details (timeline on)
/// and Entry details (timeline off)). Keeps the opener's theme, so a seasonal
/// accent carries over.
Future<void> showPlanEntrySheet(
  BuildContext context, {
  required String planId,
  required String entryId,
}) {
  return showAppSheet<void>(
    context,
    inheritTheme: true,
    builder: (context) => PlanEntrySheet(planId: planId, entryId: entryId),
  );
}

/// Entry details in a plan: a Mark as done button instead of the status
/// segments, the rating, "When" when the plan has a timeline, the plan note,
/// About, tags, Edit and Remove, which takes it out of this plan at once with
/// an Undo toast ([removeFromPlanWithUndo]).
class PlanEntrySheet extends ConsumerWidget {
  const PlanEntrySheet({
    super.key,
    required this.planId,
    required this.entryId,
  });

  final String planId;
  final String entryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final libraryAsync = ref.watch(libraryProvider);
    if (!libraryAsync.hasValue) return const SizedBox(height: 120);
    final library = libraryAsync.value!;
    final plan = library.planById(planId);
    final entry = library.entryById(entryId);
    final item = plan?.itemFor(entryId);
    if (plan == null || entry == null || item == null) {
      // Gone. Only a sheet still on top closes itself: one already on its
      // way out must not pop the screen under it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      });
      return const SizedBox(height: 120);
    }
    final repository = ref.read(libraryRepositoryProvider);
    final showCover =
        ref.watch(displayPreferencesProvider).viewForEntry(entry) !=
        EntryView.text;

    Future<void> toggleDone() =>
        togglePlanItemDone(ref, plan: plan, item: item, entry: entry);

    Future<void> remove() async {
      final messenger = ScaffoldMessenger.of(context);
      // Close first: the repository publishes the change before its apply
      // completes, and the sheet would close itself on seeing the item
      // gone, so a pop after the await would pop the screen underneath.
      Navigator.of(context).pop();
      await removeFromPlanWithUndo(
        messenger,
        repository,
        planId: plan.id,
        entry: entry,
      );
    }

    return SheetFrame(
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EntryHeader(
            entry: entry,
            showCover: showCover,
            movieDates: ref.watch(movieDatesProvider).value?[entry.source],
            releaseDates:
                (ref.watch(appSettingsProvider).value ?? AppSettings.defaults)
                    .releaseDates,
          ),
          const SizedBox(height: 14),
          AppButton(
            label: item.done ? 'Done. Tap to undo' : 'Mark as done',
            kind: item.done ? AppButtonKind.outline : AppButtonKind.primary,
            icon: const StrokeIcon(AppIcons.check),
            onPressed: toggleDone,
          ),
          const SizedBox(height: 13),
          BorderedRow(
            onTap: () => pickEntryRating(context, repository, entry: entry),
            semanticsLabel: 'Rating, ${ratingLabel(entry.rating)}',
            leading: const RowLabel('Rating'),
            trailing: RowValue(ratingLabel(entry.rating)),
          ),
          if (plan.timeline)
            BorderedRow(
              onTap: () => pickPlanItemWhen(
                context,
                repository,
                planId: plan.id,
                item: item,
              ),
              topBorder: false,
              semanticsLabel:
                  'When, ${item.when == null ? 'no date' : formatWhen(item.when!, year: planDatesYear(plan.year))}',
              leading: const RowLabel('When'),
              trailing: RowValue(
                item.when == null
                    ? 'No date'
                    : formatWhen(item.when!, year: planDatesYear(plan.year)),
              ),
            ),
          const SizedBox(height: 13),
          Semantics(
            button: true,
            label: 'Plan note',
            child: RowInkWell(
              onTap: () => editPlanNote(
                context,
                repository,
                planId: plan.id,
                item: item,
                entry: entry,
              ),
              // At least 48 dp tall to tap, however short the note.
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHeading('Plan note', padding: EdgeInsets.zero),
                    const SizedBox(height: 6),
                    Text(
                      item.note.isEmpty ? 'Add a note' : item.note,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: item.note.isEmpty ? colors.placeholder : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (entry.description.isNotEmpty) ...[
            const SizedBox(height: 13),
            const SectionHeading('About', padding: EdgeInsets.zero),
            const SizedBox(height: 6),
            Text(
              entry.description,
              style: theme.textTheme.bodyMedium!.copyWith(
                fontSize: 14.5,
                color: colors.soft,
              ),
            ),
          ],
          if (entry.tags.isNotEmpty) ...[
            const SizedBox(height: 13),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final tag in entry.tags) TagChip(tag)],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Edit',
                  kind: AppButtonKind.soft,
                  onPressed: () => openEditEntryForm(context, entry),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  label: 'Remove',
                  kind: AppButtonKind.soft,
                  onPressed: remove,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
