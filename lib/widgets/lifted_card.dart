import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// A card that sits on a page, lifted off it the way the desktop lifts its
/// cards (the mockup note "Lifted cards" on Library): the page color (3 %
/// toward white on dark), a 1 px hairline and a shadow, with no gray fill.
/// The active plan on Home and the Just released card are the two.
///
/// Not for things that float (the Just released popover, sheets, dialogs,
/// the bottom bar), nor list rows, nor the accent-tinted active plan on the
/// Plans tab.
///
/// The shadow is painted outside the card's box, up to [shadowReach] away:
/// inside a scrolling list, keep that much room between the card and
/// anything that clips (the screen's edge, the end of the list).
class LiftedCard extends StatelessWidget {
  const LiftedCard({
    super.key,
    required this.child,
    required this.radius,
    this.onTap,
  });

  final Widget child;
  final double radius;
  final VoidCallback? onTap;

  /// How far the deeper (dark) shadow shows past the card: to the sides,
  /// and below, where its offset adds to its blur.
  static const shadowReach = EdgeInsets.fromLTRB(18, 12, 18, 24);

  @override
  Widget build(BuildContext context) {
    final colors = LibraryColors.of(context);
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: colors.liftedCardShadow,
      ),
      child: Material(
        color: colors.liftedCard,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(color: colors.liftedCardEdge),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: child),
      ),
    );
  }
}
