import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'app_icons.dart';
import 'row_ink_well.dart';

/// One action of a sheet opened by a long press (Plans › Plan entry actions;
/// Plans › Plan actions; Coming soon: a title that is out): the label, on
/// the right the current [value], and a chevron when it [opens] a list of
/// choices.
class SheetActionRow extends StatelessWidget {
  const SheetActionRow({
    super.key,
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

  /// The mockup draws the rows 46 high; 48 is the smallest touch target.
  static const height = 48.0;

  @override
  Widget build(BuildContext context) {
    final colors = LibraryColors.of(context);
    return Semantics(
      button: true,
      child: RowInkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: height),
          child: Row(
            children: [
              Expanded(
                child: SheetActionLabel(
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

class SheetActionLabel extends StatelessWidget {
  const SheetActionLabel(this.text, {super.key, this.color});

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
