import 'package:material_ui/material_ui.dart';

import '../../data/sync/notice.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_dialog.dart';

/// Tells the owner a [notice]: the changes a sync could not make, or a file
/// on this phone that could not be read (DESIGN.md section 10b).
Future<void> showNotice(BuildContext context, Notice notice) =>
    showAppDialog<void>(
      context,
      builder: (context) => NoticeDialog(notice: notice),
    );

class NoticeDialog extends StatelessWidget {
  const NoticeDialog({super.key, required this.notice});

  final Notice notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return AppDialog(
      title: notice.title,
      body: notice.text,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (name, detail)) in notice.rows.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            Text(name, style: theme.textTheme.titleSmall),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 1),
              Text(
                detail,
                style: theme.textTheme.bodyMedium!.copyWith(
                  fontSize: 14,
                  color: colors.muted,
                ),
              ),
            ],
          ],
        ],
      ),
      actions: [
        AppButton(
          label: 'OK',
          kind: AppButtonKind.neutral,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
