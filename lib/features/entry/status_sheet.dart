import 'package:material_ui/material_ui.dart';

import '../../data/models/entry.dart';
import '../../data/models/entry_status.dart';
import '../../widgets/labels.dart';
import '../../widgets/radio_mark.dart';
import '../../widgets/sheet_frame.dart';

/// The status choices of an entry, from Status in Plans › Plan entry actions
/// (long-press): only the ones its type has, like the segments of Library ›
/// Entry details. Resolves with the pick, or null when dismissed.
Future<EntryStatus?> showStatusSheet(BuildContext context, Entry entry) {
  return showAppSheet<EntryStatus>(
    context,
    inheritTheme: true,
    builder: (context) => SheetFrame(
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeading('Status', subtitle: entry.title),
          const SizedBox(height: 8),
          for (final status in EntryStatus.optionsForEntry(entry))
            RadioRow(
              label: status.labelFor(entry.type),
              selected: status == entry.status,
              onTap: () => Navigator.pop(context, status),
            ),
        ],
      ),
    ),
  );
}
