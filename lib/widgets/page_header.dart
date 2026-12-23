import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'app_icons.dart';

/// Title row at the top of a screen: 34 px on top-level screens, 28 px with
/// a back arrow. [actions] sit at the trailing end, typically a settings
/// button. No tinted header bars.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleLines = 2,
    this.onBack,
    this.leading,
    this.actions = const [],
    this.pager,
    this.onTitleLongPress,
    this.smallTitle = false,
  });

  final String title;

  /// One step smaller again, for a long title or one that shares the row
  /// with buttons (Settings › Library data › Relinked automatically, and
  /// the screens with a pager).
  final bool smallTitle;

  /// A muted line under the title ("10 of 25 followed" on Settings ›
  /// Follow: authors).
  final String? subtitle;

  /// Two when it does not fit in one at a large text size on a 360 dp phone;
  /// one for a name that may be long (Add and edit › Edit tracks).
  final int subtitleLines;

  /// When set, a back arrow is shown and the title is one step smaller.
  final VoidCallback? onBack;

  /// Sits between the back arrow and the title, e.g. a type color dot.
  final Widget? leading;
  final List<Widget> actions;

  /// Previous and next beside the title ([PagerButtons]); a long [subtitle]
  /// runs on below them.
  final Widget? pager;

  /// A long press on the title (Music › Artist: the artist's name opens
  /// Pick a photo).
  final VoidCallback? onTitleLongPress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasBack = onBack != null;
    // "Library connection" at a large text size on a narrow phone: shrink
    // a little before cutting off.
    final heading = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        title,
        style: smallTitle
            ? textTheme.headlineSmall!.copyWith(fontSize: 24)
            : hasBack
            ? textTheme.headlineMedium
            : textTheme.headlineLarge,
        maxLines: 1,
      ),
    );
    final row = Row(
      children: [
        if (hasBack)
          Transform.translate(
            // A 48 dp target whose icon lines up with the 20 px margin.
            offset: const Offset(-14, 0),
            child: IconButton(
              onPressed: onBack,
              tooltip: 'Back',
              color: Theme.of(context).colorScheme.onSurface,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const StrokeIcon(AppIcons.back, size: 22),
            ),
          ),
        if (leading != null) ...[leading!, const SizedBox(width: 6)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (pager != null)
                Padding(
                  padding: const EdgeInsets.only(right: PagerButtons.width),
                  child: heading,
                )
              else if (onTitleLongPress == null)
                heading
              else
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPress: onTitleLongPress,
                  child: heading,
                ),
              if (subtitle case final subtitle?) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: textTheme.bodySmall!.copyWith(fontSize: 14),
                  maxLines: subtitleLines,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
        ...actions,
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
      child: switch (pager) {
        null => row,
        final pager => Stack(
          children: [
            row,
            PositionedDirectional(top: 0, end: 0, child: pager),
          ],
        ),
      },
    );
  }
}

/// The 44 px gear button that opens Settings from top-level screens.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, required this.onPressed, this.news});

  final VoidCallback onPressed;

  /// What waits in Settings unseen, for a screen reader; the button then
  /// wears a small accent dot (Library › Home: online links nudge).
  final String? news;

  @override
  Widget build(BuildContext context) {
    final button = IconButton(
      onPressed: onPressed,
      tooltip: 'Settings',
      // The standard Material cog (Library › Home; Plans › Plans overview), not
      // one of the stroke glyphs.
      icon: const Icon(Icons.settings_outlined, size: 22),
    );
    final news = this.news;
    if (news == null) return button;
    return MergeSemantics(
      child: Stack(
        children: [
          button,
          Positioned(
            // On the cog's top right corner.
            right: 9,
            top: 11,
            child: IgnorePointer(
              child: Semantics(
                label: news,
                child: Container(
                  key: unseenDotKey,
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AccentColors.of(context).accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const unseenDotKey = ValueKey('unseen dot');
}

/// The two buttons that go through the rows of a review screen, for the
/// actions of its [PageHeader] (Settings › Library data › Suggestions, Broken
/// link).
class PagerButtons extends StatelessWidget {
  const PagerButtons({
    super.key,
    required this.onPrevious,
    required this.onNext,
  });

  /// Both buttons, each 40 dp wide and 48 tall.
  static const width = 80.0;

  /// Null while there is a single row.
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    Widget button(String label, StrokeIconData icon, VoidCallback? onPressed) =>
        IconButton(
          onPressed: onPressed,
          tooltip: label,
          color: Theme.of(context).colorScheme.onSurface,
          disabledColor: LibraryColors.of(context).muted,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(
            width: width / 2,
            height: 48,
          ),
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: StrokeIcon(icon, size: 20),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button('Previous', AppIcons.back, onPrevious),
        button('Next', AppIcons.chevronRight, onNext),
      ],
    );
  }
}
