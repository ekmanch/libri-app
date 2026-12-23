import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/models/entry.dart';
import '../../data/models/entry_status.dart';
import '../../data/models/library.dart';
import '../../data/models/plan.dart';
import '../../data/models/plan_item.dart';
import '../../data/models/season.dart';
import '../../data/operations/operations.dart';
import '../../data/repository/library_repository.dart';
import '../entry/rating_sheet.dart';
import 'plan_done.dart';
import 'plan_note_sheet.dart';
import 'plan_progress.dart';
import 'undo_toast.dart';
import 'when_sheet.dart';

/// Adds an entry at the end of a plan. One that is already Done, or added
/// [asRepeat], is a repeat (a rewatch or re-read).
Future<void> addToPlan(
  LibraryRepository repository, {
  required Plan plan,
  required Entry entry,
  bool asRepeat = false,
}) => repository.apply(
  SetPlanItem(
    plan.id,
    PlanItem(
      entry: entry.id,
      repeat: asRepeat || entry.status == EntryStatus.done,
    ),
  ),
);

/// Takes an entry out of a plan at once, without asking, and shows "Removed
/// Klaus from Christmas 2026" with Undo, which puts the item back where it
/// stood with its done, repeat, note and when. The entry stays in the library.
/// Takes the messenger and the repository, not a context: the sheet or row it
/// was asked from is gone before the toast is.
Future<void> removeFromPlanWithUndo(
  ScaffoldMessengerState messenger,
  LibraryRepository repository, {
  required String planId,
  required Entry entry,
}) async {
  final plan = (await repository.load()).planById(planId);
  final at = plan?.items.indexWhere((i) => i.entry == entry.id) ?? -1;
  if (plan == null || at < 0) return;
  final item = plan.items[at];
  final after = at == 0 ? null : plan.items[at - 1].entry;
  await repository.apply(RemovePlanItem(planId, entry.id));
  if (!messenger.mounted) return;
  showUndoToast(
    messenger,
    message: 'Removed ${entry.title} from ${planTitle(plan)}',
    onUndo: () => repository.apply(RestorePlanItem(planId, item, after: after)),
  );
}

/// The plans an entry in [plan] can move to: the others that do not have it.
List<Plan> moveTargets(Library library, Plan plan, String entryId) => [
  for (final other in library.plans)
    if (other.id != plan.id && other.itemFor(entryId) == null) other,
];

/// Moves an entry to the end of another plan with its done, repeat, note and
/// when. Nothing happens when that plan is gone or has the entry already. What
/// a tick changed goes along, so unticking it there puts it back.
Future<void> movePlanItem(
  WidgetRef ref, {
  required String fromId,
  required String toId,
  required String entryId,
}) async {
  final repository = ref.read(libraryRepositoryProvider);
  final statuses = ref.read(statusBeforeDoneProvider.notifier);
  final seasons = ref.read(seasonsBeforeDoneProvider.notifier);
  final library = await repository.load();
  final item = library.planById(fromId)?.itemFor(entryId);
  final to = library.planById(toId);
  if (item == null || to == null || to.itemFor(entryId) != null) return;
  // Into the other plan first, so the item is never in neither.
  await repository.apply(SetPlanItem(toId, item));
  await repository.apply(RemovePlanItem(fromId, entryId));
  final from = planItemKey(fromId, entryId), now = planItemKey(toId, entryId);
  if (statuses.take(from) case final status?) statuses.remember(now, status);
  if (seasons.take(from) case final before?) seasons.remember(now, before);
}

/// Opens the plan note editor and saves what it was closed with.
Future<void> editPlanNote(
  BuildContext context,
  LibraryRepository repository, {
  required String planId,
  required PlanItem item,
  required Entry entry,
}) async {
  final note = await showPlanNoteSheet(
    context,
    title: entry.title,
    current: item.note,
  );
  if (note != null && note != item.note) {
    await repository.apply(SetPlanItem(planId, item.copyWith(note: note)));
  }
}

/// Opens Plans › When: a day or a period for the item and saves the pick.
Future<void> pickPlanItemWhen(
  BuildContext context,
  LibraryRepository repository, {
  required String planId,
  required PlanItem item,
}) async {
  final choice = await showWhenSheet(
    context,
    current: item.when,
    today: seasonClock(),
  );
  if (choice != null && choice.when != item.when) {
    await repository.apply(
      SetPlanItem(planId, item.copyWith(when: choice.when)),
    );
  }
}

/// Opens the rating picker for an entry and saves the pick.
Future<void> pickEntryRating(
  BuildContext context,
  LibraryRepository repository, {
  required Entry entry,
}) async {
  final choice = await showRatingSheet(
    context,
    title: entry.title,
    current: entry.rating,
  );
  if (choice != null && choice.rating != entry.rating) {
    await repository.apply(SetRating(entry.id, choice.rating));
  }
}
