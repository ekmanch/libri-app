import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/row_ink_well.dart';

/// The heading row of a disc in an album's track list (Entry › Details: album,
/// multi-disc; Add and edit › Edit tracks): the chevron that says whether its
/// tracks show, "Disc 2" and, muted, what is on it: its name, its works or
/// how many tracks, and its length. A tap opens or closes it.
class DiscHeading extends StatelessWidget {
  const DiscHeading({
    super.key,
    required this.number,
    required this.about,
    required this.open,
    required this.onTap,
    this.trailing,
  });

  final int number;

  /// "Bonus tracks", "2 tracks", "7:58"; what is null or empty is left out.
  final List<String?> about;
  final bool open;
  final VoidCallback onTap;

  /// After the row, a button of its own: the disc's menu, or the handle it is
  /// dragged by.
  final Widget? trailing;

  /// Where what is on a disc starts: past the chevron.
  static const indent = 26.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final said = [
      for (final part in about)
        if (part != null && part.isNotEmpty) part,
    ];
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            expanded: open,
            child: RowInkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    StrokeIcon(
                      open ? AppIcons.chevronDown : AppIcons.chevronRight,
                      size: 18,
                      color: colors.muted,
                    ),
                    const SizedBox(width: indent - 18),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: 'Disc $number',
                          children: [
                            TextSpan(
                              text: [for (final part in said) ' · $part']
                                  .join(),
                              style: theme.textTheme.bodyMedium!.copyWith(
                                fontSize: 14,
                                letterSpacing: 0,
                                color: colors.muted,
                              ),
                            ),
                          ],
                        ),
                        style: theme.textTheme.titleMedium!.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}
