import 'package:material_ui/material_ui.dart';

import '../data/models/entry_status.dart';
import '../data/models/media_type.dart';
import '../data/upcoming/follows.dart';
import '../theme/app_theme.dart';
import 'app_icons.dart';
import 'labels.dart';
import 'touch_target.dart';
import 'type_kicker.dart';

/// How a selected [PillChip] is shown.
enum PillChipStyle {
  /// Muted and outlined when unselected, filled with the theme's
  /// selection when selected (neutral gray on dark, the accent on light):
  /// the status chips on the library home.
  neutral,

  /// Accent fill: choices in the filter sheet and the tag picker.
  accent,
}

/// A 44 px selectable pill with an optional color dot.
class PillChip extends StatelessWidget {
  const PillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.style = PillChipStyle.neutral,
    this.dotColor,
    this.horizontalPadding = 14,
    this.checked = false,
    this.height = 44,
    this.badge,
    this.onLongPress,
    this.fontSize,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// The label's size; null: the theme's label size. The small chips of
  /// [ChoiceChips] are 13.
  final double? fontSize;

  /// A long press, where the chip has one: a tag in the picker opens its
  /// categories (Add / edit entry › Tag picker).
  final VoidCallback? onLongPress;
  final PillChipStyle style;
  final Color? dotColor;

  /// Shows a check before the label while selected (the tag picker,
  /// Add / edit entry › Tag picker, and the platform chips in
  /// Add / edit entry).
  final bool checked;

  /// 44 px by default; the tag picker's chips are 40.
  final double height;

  /// A small word after the label, e.g. "new" on a tag not saved yet.
  final String? badge;

  /// Smaller in tight grids, like the six "Released" chips in the filter
  /// sheet. With a bounded width the chip fills it and centers its label.
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accents = AccentColors.of(context);
    final selection = accents.selection;
    final accent = style == PillChipStyle.accent;
    final background = selected
        ? (accent ? scheme.primaryContainer : selection)
        : Colors.transparent;
    final foreground = selected
        ? (accent ? scheme.onPrimaryContainer : accents.onSelection)
        : (accent ? scheme.onSurface : scheme.onSurfaceVariant);
    final border = selected
        ? (accent ? scheme.primaryContainer : Colors.transparent)
        : scheme.outline;
    final labelStyle = theme.textTheme.labelMedium!.copyWith(
      color: foreground,
      fontSize: fontSize,
    );
    return TouchTarget(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: background,
          shape: StadiumBorder(side: BorderSide(color: border)),
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            customBorder: const StadiumBorder(),
            child: Container(
              height: height,
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (checked && selected) ...[
                    StrokeIcon(AppIcons.check, size: 14, color: foreground),
                    const SizedBox(width: 6),
                  ],
                  if (dotColor case final dot?) ...[
                    TypeDot(dot),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text.rich(
                      tagLabelSpan(context, label),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: labelStyle,
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 6),
                    ChipBadge(badge!),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ChoiceChipOption<T> {
  const ChoiceChipOption(this.value, this.label);
  final T value;
  final String label;
}

/// A row of small chips, one selected, that scrolls sideways when they do
/// not fit (a large text size): the status chips under the type tabs on
/// Library › Home, and the music view's Artists, Albums, Songs. Each chip
/// is 32 dp tall with a 48 dp touch area, which the row's 48 dp height
/// holds; the selected one is filled, the others outlined.
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
  });

  final List<ChoiceChipOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Inside the scrolling, so the chips scroll to the screen's edge.
  final EdgeInsetsGeometry padding;

  static const height = 48.0;
  static const chipHeight = 32.0;
  static const gap = 6.0;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            for (final (i, option) in options.indexed) ...[
              if (i > 0) const SizedBox(width: gap),
              PillChip(
                label: option.label,
                selected: option.value == selected,
                height: chipHeight,
                horizontalPadding: 11,
                fontSize: 13,
                onTap: () => onChanged(option.value),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The status chips of a type on Library › Home: All, then the statuses
/// [type] has, worded for it ("Reading" for books). A null selection is
/// All.
class StatusChips extends StatelessWidget {
  const StatusChips({
    super.key,
    required this.type,
    required this.selected,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
  });

  final MediaType type;
  final EntryStatus? selected;
  final ValueChanged<EntryStatus?> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ChoiceChips<EntryStatus?>(
      options: [
        const ChoiceChipOption(null, 'All'),
        for (final status in EntryStatus.optionsFor(type))
          ChoiceChipOption(status, status.labelFor(type)),
      ],
      selected: selected,
      onChanged: onChanged,
      padding: padding,
    );
  }
}

/// The tiny "new" word on a tag chip whose tag is not in the library yet.
class ChipBadge extends StatelessWidget {
  const ChipBadge(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = LibraryColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: colors.selectedFill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: colors.muted,
        ),
      ),
    );
  }
}

/// A small read-only tag, shown as "#name". [isNew] adds the "new" badge.
class TagChip extends StatelessWidget {
  const TagChip(
    this.name, {
    super.key,
    this.isNew = false,
    this.detail,
    this.mutedDetail = false,
  });

  final String name;
  final bool isNew;

  /// The role after the name for a tag in more than one category:
  /// "#clint-eastwood · Actor" ("Director, Actor" in details).
  final String? detail;

  /// Whether the role is in the muted color, as in details (Library ›
  /// Entry details: tag in two categories); the form's Tags box keeps it
  /// in the text color.
  final bool mutedDetail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: LibraryColors.of(context).surfaceHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // A long name (#the-brothers-grimm) is cut rather than pushed
          // past the chip's edge.
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  tagLabelSpan(context, '#$name'),
                  if (detail != null)
                    TextSpan(
                      text: ' · $detail',
                      style: mutedDetail
                          ? TextStyle(color: LibraryColors.of(context).muted)
                          : null,
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall!.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (isNew) ...[const SizedBox(width: 6), const ChipBadge('new')],
        ],
      ),
    );
  }
}

/// A chip with a dashed outline and a plus: something that is not there yet,
/// like a suggested tag or "Other…" among the platforms (Add / edit entry).
class DashedChip extends StatelessWidget {
  const DashedChip({
    super.key,
    required this.label,
    required this.onTap,
    this.badge,
    this.height = 40,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback onTap;
  final String? badge;
  final double height;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TouchTarget(
      child: Semantics(
        button: true,
        label: semanticsLabel,
        excludeSemantics: semanticsLabel != null,
        child: Material(
          color: Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            onTap: onTap,
            customBorder: const StadiumBorder(),
            child: CustomPaint(
              painter: DashedStadiumPainter(theme.colorScheme.outline),
              child: Container(
                height: height,
                padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StrokeIcon(
                      AppIcons.plus,
                      size: 14,
                      color: theme.colorScheme.onSurface,
                    ),
                    const SizedBox(width: 6),
                    // A long suggestion ("#post-apocalyptic" with its "new"
                    // badge) is cut off rather than overflowing a 360 dp row.
                    Flexible(
                      child: Text.rich(
                        tagLabelSpan(context, label),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 6),
                      ChipBadge(badge!),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A 1 px dashed stadium outline, for something not set yet: a suggested
/// chip, a season without a status. With a [radius] the corners are that
/// round instead: the Upload tile of Add / edit entry › Pick a cover.
class DashedStadiumPainter extends CustomPainter {
  const DashedStadiumPainter(this.color, {this.radius});

  final Color color;
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rect = Offset.zero & size;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          rect.deflate(0.5),
          Radius.circular(radius ?? size.height / 2),
        ),
      );
    const dash = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + dash), paint);
        distance += dash * 2;
      }
    }
  }

  @override
  bool shouldRepaint(DashedStadiumPainter old) =>
      old.color != color || old.radius != radius;
}

/// A 44 px chip for an active filter, with a cross that removes it. With
/// no [onRemove] it is just the chip, without the cross: the last language
/// of Settings › Books › Languages you read, which cannot be removed. The
/// [accent] style fills it with the accent (the languages read); the
/// default is the theme's selection, as on a chosen status chip: neutral
/// gray on dark, the accent on light.
class RemovableChip extends StatelessWidget {
  const RemovableChip({
    super.key,
    required this.label,
    this.onRemove,
    this.style = PillChipStyle.neutral,
  });

  final String label;
  final VoidCallback? onRemove;
  final PillChipStyle style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final removable = onRemove != null;
    final accent = style == PillChipStyle.accent;
    final accents = AccentColors.of(context);
    final foreground = accent ? scheme.onPrimaryContainer : accents.onSelection;
    return Semantics(
      button: removable,
      label: removable ? 'Remove $label' : label,
      excludeSemantics: true,
      child: Material(
        color: accent ? scheme.primaryContainer : accents.selection,
        shape: const StadiumBorder(),
        child: InkWell(
          onTap: onRemove,
          customBorder: const StadiumBorder(),
          child: Container(
            height: 44,
            padding: EdgeInsets.only(left: 14, right: removable ? 10 : 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text.rich(
                    tagLabelSpan(context, label),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium!.copyWith(
                      color: foreground,
                    ),
                  ),
                ),
                if (removable) ...[
                  const SizedBox(width: 6),
                  StrokeIcon(AppIcons.closeBold, size: 14, color: foreground),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A creator's tag in Library › Entry details with its follow state after
/// the name: "#stephen-king · Following" in the accent (dark gray on
/// light), "· Follow" muted
/// when not followed, "· Died 1973" for a creator no longer active (still
/// tappable, to follow anyway). A tap on the chip toggles the follow
/// (Settings › Upcoming releases; DESIGN.md 10c).
class FollowTagChip extends StatelessWidget {
  const FollowTagChip({
    super.key,
    required this.tag,
    required this.follow,
    required this.onToggle,
    this.detail,
  });

  final String tag;
  final Follow follow;
  final VoidCallback onToggle;

  /// The role, for a tag in more than one category ("Director, Actor").
  final String? detail;

  /// The mark's words.
  String get mark =>
      follow.followed ? 'Following' : follow.inactive?.label ?? 'Follow';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final accent = AccentColors.of(context).link;
    final label = detail == null ? '#$tag' : '#$tag · $detail';
    return Semantics(
      button: true,
      toggled: follow.followed,
      label:
          '$label, ${follow.followed ? 'following' : 'not following'} '
          '${follow.name}',
      excludeSemantics: true,
      child: TouchTarget(
        child: Material(
          color: colors.surfaceHigh,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          tagLabelSpan(context, '#$tag'),
                          if (detail != null)
                            TextSpan(
                              text: ' · $detail',
                              style: TextStyle(color: colors.muted),
                            ),
                          TextSpan(
                            text: ' · $mark',
                            style: TextStyle(
                              color: follow.followed ? accent : colors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium!.copyWith(
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
