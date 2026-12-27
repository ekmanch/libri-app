import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/models/entry.dart';
import '../../data/models/entry_status.dart';
import '../../data/operations/entry_operations.dart';
import '../../data/operations/settings_operations.dart';
import '../../widgets/labels.dart';
import '../../widgets/sheet_action_row.dart';
import '../../widgets/sheet_frame.dart';
import '../entry/entry_details_sheet.dart';
import '../entry/status_sheet.dart';
import '../plans/undo_toast.dart';
import 'upcoming.dart';

enum _ReleasedAction { open, status, done, hide }

/// The actions on a wanted title that is out, from a long press on its row
/// in Coming soon or on the home (Library › Coming soon: Library tab
/// (long-press)), and what was picked there. Hide from Coming soon takes it
/// off both at once with an Undo toast; it stays in the library as Want.
Future<void> showReleasedActions(
  BuildContext context,
  WidgetRef ref,
  UpcomingItem item, {
  required DateTime today,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final repository = ref.read(libraryRepositoryProvider);
  final entry = item.entry!;
  final action = await showAppSheet<_ReleasedAction>(
    context,
    builder: (_) => _ReleasedActionsSheet(item, entry: entry, today: today),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _ReleasedAction.open:
      await showEntryDetailsSheet(context, entry.id);
    case _ReleasedAction.status:
      final status = await showStatusSheet(context, entry);
      if (status != null && status != entry.status) {
        await repository.apply(SetStatus(entry.id, status));
      }
    case _ReleasedAction.done:
      await repository.apply(SetStatus(entry.id, EntryStatus.done));
    case _ReleasedAction.hide:
      final title = item.fullTitle;
      unawaited(
        repository.applySettings(SetHiddenReleased(item.id, title: title)),
      );
      showUndoToast(
        messenger,
        message: '$title hidden from Coming soon',
        onUndo: () => repository.applySettings(
          SetHiddenReleased(item.id, title: title, hidden: false),
        ),
      );
  }
}

class _ReleasedActionsSheet extends StatelessWidget {
  const _ReleasedActionsSheet(
    this.item, {
    required this.entry,
    required this.today,
  });

  final UpcomingItem item;
  final Entry entry;
  final DateTime today;

  static const note =
      'It stays in your library as Want. Out titles leave by themselves '
      'after 30 days or when you set another status.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final want = EntryStatus.want.labelFor(item.type);
    SheetActionRow row(
      _ReleasedAction action,
      String label, {
      String? value,
      bool opens = false,
    }) => SheetActionRow(
      label: label,
      value: value,
      opens: opens,
      onTap: () => Navigator.pop(context, action),
    );
    return SheetFrame(
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeading(
            item.fullTitle,
            subtitle: [
              item.type.singular,
              item.rightLabel(today),
              want,
            ].join(' · '),
          ),
          const SizedBox(height: 8),
          const Divider(),
          row(_ReleasedAction.open, 'Open details'),
          // With several seasons the seasons set the status, in the details.
          if (!entry.hasSeasonList) ...[
            row(_ReleasedAction.status, 'Status', value: want, opens: true),
            row(_ReleasedAction.done, 'Mark as done'),
          ],
          const Divider(),
          row(_ReleasedAction.hide, 'Hide from Coming soon'),
          Text(
            note,
            style: theme.textTheme.bodySmall!.copyWith(
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
