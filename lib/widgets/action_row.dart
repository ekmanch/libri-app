import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'app_buttons.dart';
import 'count_badge.dart';

/// A row with a title, what it stands for under it and one outlined button at
/// its end (Settings › Library data and the lists behind it), a hairline
/// under it. The title may carry a [badge]; [leading] is a cover.
class ActionRow extends StatelessWidget {
  const ActionRow({
    super.key,
    required this.title,
    this.lines = const [],
    this.badge = 0,
    this.leading,
    this.extra,
    this.action,
    this.actionLabel,
    this.onAction,
    this.strong = false,
  });

  final String title;

  /// The muted lines under the title.
  final List<String> lines;

  /// Shown after the title while there is anything to count.
  final int badge;
  final Widget? leading;

  /// Another button, under the lines.
  final Widget? extra;

  /// The button's label; no button without one.
  final String? action;

  /// The button's name for a screen reader, when the label alone does not
  /// say what it is for ("Undo Sky City").
  final String? actionLabel;
  final VoidCallback? onAction;

  /// A title of the library rather than a setting: one step heavier.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: EdgeInsets.symmetric(vertical: leading == null ? 12 : 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.divider)),
      ),
      child: Row(
        children: [
          if (leading case final leading?) ...[
            leading,
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The badge goes under a title that fills the row at a
                      // large text size.
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleMedium!.copyWith(
                              fontWeight: strong
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              height: 1.2,
                            ),
                          ),
                          if (badge > 0) CountBadge(badge),
                        ],
                      ),
                      for (final line in lines) ...[
                        SizedBox(height: leading == null ? 4 : 2),
                        Text(
                          line,
                          style: theme.textTheme.bodyMedium!.copyWith(
                            fontSize: strong ? 13.5 : 13,
                            height: 1.3,
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                ?extra,
              ],
            ),
          ),
          if (action case final action?) ...[
            const SizedBox(width: 12),
            Semantics(
              // Its own node, or the button would take over the row's.
              container: true,
              label: actionLabel,
              button: actionLabel != null,
              excludeSemantics: actionLabel != null,
              onTap: actionLabel == null ? null : onAction,
              child: AppButton(
                label: action,
                kind: AppButtonKind.outline,
                compact: true,
                horizontalPadding: 16,
                onPressed: onAction,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
