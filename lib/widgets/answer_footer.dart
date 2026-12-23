import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'app_buttons.dart';

/// One of the answers at the bottom of a review screen; a null [onPressed]
/// is a button that cannot be pressed yet.
class AnswerButton {
  const AnswerButton(this.label, this.onPressed, {this.danger = false});

  final String label;
  final VoidCallback? onPressed;

  /// Written in the danger color (Unlink).
  final bool danger;
}

/// The pinned answers of a review screen (Entry › Album match review;
/// Settings › Library data › Suggestions, Broken link), two rows of real
/// buttons: [second] outlined and [main] on the accent, and under them the
/// gray ones. One without a neighbor takes the whole row. [warning] stands
/// above them.
class AnswerFooter extends StatelessWidget {
  const AnswerFooter({
    super.key,
    this.warning,
    required this.second,
    this.main,
    required this.quiet,
  });

  final String? warning;
  final AnswerButton second;
  final AnswerButton? main;
  final List<AnswerButton> quiet;

  static Widget _row(List<Widget> buttons) => Row(
    children: [
      for (final (i, button) in buttons.indexed) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(child: button),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return Container(
      // The second row's buttons are drawn 44 dp tall in a 48 dp target: 2 of
      // the mockup's 10 dp above them and of its 30 below are theirs.
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: colors.divider)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (warning case final warning?) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                warning,
                style: theme.textTheme.bodyMedium!.copyWith(
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          _row([
            AppButton(
              label: second.label,
              kind: AppButtonKind.outline,
              horizontalPadding: 8,
              onPressed: second.onPressed,
            ),
            if (main case final main?)
              AppButton(
                label: main.label,
                horizontalPadding: 8,
                onPressed: main.onPressed,
              ),
          ]),
          const SizedBox(height: 8),
          _row([
            for (final button in quiet)
              AppButton(
                label: button.label,
                kind: button.danger
                    ? AppButtonKind.neutralDestructive
                    : AppButtonKind.raised,
                compact: true,
                horizontalPadding: 8,
                onPressed: button.onPressed,
              ),
          ]),
        ],
      ),
    );
  }
}
