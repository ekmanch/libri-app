import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/lookup/public_rating.dart';
import '../../theme/app_theme.dart';

/// The public rating under the "Rating" label (Entry › Details: movie,
/// show, book, game, anime): an outlined star, the score and its scale,
/// "☆ 7.0 / 10", with no source name. A long press shows the source in a
/// small tooltip beside the score (Entry › Details: movie (rating source,
/// long-press)), which floats over the sheet and moves nothing; it goes
/// [tipLinger] after the finger lifts. A tap is left to the row around it.
class PublicRatingLine extends StatefulWidget {
  const PublicRatingLine(this.rating, {super.key});

  final PublicRating rating;

  /// How long the tooltip stays after the press ends.
  static const tipLinger = Duration(milliseconds: 1500);

  /// The gap between the line and its tooltip.
  static const tipGap = 14.0;

  @override
  State<PublicRatingLine> createState() => _PublicRatingLineState();
}

class _PublicRatingLineState extends State<PublicRatingLine> {
  final _link = LayerLink();
  final _tip = OverlayPortalController();
  Timer? _hide;

  void _show() {
    _hide?.cancel();
    _tip.show();
  }

  void _hideSoon() {
    _hide?.cancel();
    _hide = Timer(PublicRatingLine.tipLinger, () {
      if (mounted) _tip.hide();
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final rating = widget.rating;
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      color: colors.muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final tip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.popover,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.popoverBorder),
        boxShadow: colors.tipShadow,
      ),
      child: Text(
        rating.sourceLabel,
        style: theme.textTheme.labelMedium!.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: theme.colorScheme.onSurface,
          decoration: TextDecoration.none,
        ),
      ),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: OverlayPortal(
        controller: _tip,
        overlayChildBuilder: (_) => Positioned(
          left: 0,
          top: 0,
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            targetAnchor: Alignment.centerRight,
            followerAnchor: Alignment.centerLeft,
            offset: const Offset(PublicRatingLine.tipGap, 0),
            child: IgnorePointer(child: tip),
          ),
        ),
        child: CompositedTransformTarget(
          link: _link,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPressStart: (_) => _show(),
            onLongPressEnd: (_) => _hideSoon(),
            onLongPressCancel: _hideSoon,
            // The row's label says the rating and its source.
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.star_outline_rounded,
                    size: MediaQuery.textScalerOf(context).scale(16),
                    color: colors.muted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    rating.scoreLabel,
                    style: muted.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(rating.scaleLabel, style: muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
