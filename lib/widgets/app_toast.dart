import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'app_icons.dart';

/// The box of a message over the floating navigation: what happened, one
/// thing to do about it, and with [onClose] a cross.
class AppToast extends StatelessWidget {
  const AppToast({
    super.key,
    required this.message,
    required this.action,
    required this.onAction,
    this.onClose,
  });

  final String message;
  final String action;
  final VoidCallback onAction;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final radius = BorderRadius.circular(14);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: colors.toastShadow,
      ),
      child: Material(
        color: colors.surfaceHigh,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 0, 14),
                child: Text(
                  message,
                  maxLines: MediaQuery.textScalerOf(context).scale(1) > 1
                      ? 4
                      : 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium!.copyWith(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              child: InkWell(
                onTap: onAction,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: EdgeInsets.fromLTRB(
                    12,
                    0,
                    onClose == null ? 16 : 4,
                    0,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      action,
                      style: theme.textTheme.labelLarge!.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                        color: AccentColors.of(context).link,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (onClose != null)
              IconButton(
                onPressed: onClose,
                tooltip: 'Close',
                color: colors.muted,
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                icon: const StrokeIcon(AppIcons.close, size: 18),
              ),
          ],
        ),
      ),
    );
  }
}
