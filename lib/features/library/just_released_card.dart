import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/entry.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/cover_image.dart';
import '../upcoming/just_released_state.dart';

/// The slim card at the top of Home for what came out since Libri was last
/// opened (Library › Home: just released): up to three stacked covers,
/// "4 just released", the first title "and 3 more", and a chevron. A tap
/// drops the popover down from it ([showJustReleasedPopover], Home: just
/// released, opened). Not built while there is nothing to list.
class JustReleasedCard extends ConsumerStatefulWidget {
  const JustReleasedCard({super.key, this.onOpenEntry});

  final void Function(Entry entry)? onOpenEntry;

  @override
  ConsumerState<JustReleasedCard> createState() => _JustReleasedCardState();
}

class _JustReleasedCardState extends ConsumerState<JustReleasedCard> {
  final _link = LayerLink();
  bool _open = false;

  @override
  void initState() {
    super.initState();
    // See them on the notification for several titles: Home, popover down.
    ref.listenManual(justReleasedOpenRequestProvider, (previous, next) {
      if (next > (previous ?? 0)) _whenLaidOut(_show);
    });
    if (ref.read(justReleasedOpenRequestProvider) > _handledRequests) {
      _whenLaidOut(_show);
    }
  }

  /// The requests already answered, so a card built again (another tab and
  /// back) does not open on an old one.
  static int _handledRequests = 0;

  void _whenLaidOut(VoidCallback action) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) action();
      });

  Future<void> _show() async {
    _handledRequests = ref.read(justReleasedOpenRequestProvider);
    if (_open || ref.read(justReleasedRowsProvider).isEmpty) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    setState(() => _open = true);
    final opened = await showJustReleasedPopover(
      context,
      link: _link,
      cardSize: box.size,
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (opened != null) widget.onOpenEntry?.call(opened);
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(justReleasedRowsProvider);
    if (rows.isEmpty) return const SizedBox.shrink();
    return CompositedTransformTarget(
      link: _link,
      child: JustReleasedCardFace(rows: rows, open: _open, onTap: _show),
    );
  }
}

/// How the card looks, on Home and again above the dim while the popover
/// is down.
class JustReleasedCardFace extends StatelessWidget {
  const JustReleasedCardFace({
    super.key,
    required this.rows,
    required this.open,
    required this.onTap,
  });

  final List<JustReleasedRow> rows;
  final bool open;
  final VoidCallback onTap;

  static const coverWidth = 34.0;

  /// "4 just released".
  static String title(int count) => '$count just released';

  /// "Berserk Vol. 43 and 3 more".
  static String subtitle(List<JustReleasedRow> rows) => rows.isEmpty
      ? ''
      : rows.length == 1
      ? rows.first.title
      : '${rows.first.title} and ${rows.length - 1} more';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final surface = theme.colorScheme.surface;
    final radius = BorderRadius.circular(18);
    final stack = rows.take(3).toList();
    return Semantics(
      button: true,
      expanded: open,
      child: Material(
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: colors.popoverBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: SizedBox(
                      width: coverWidth + (stack.length - 1) * 22.0,
                      height: 51,
                      child: Stack(
                        children: [
                          // Each cover over the one before it, as the canvas stacks them.
                          for (var i = 0; i < stack.length; i++)
                            Positioned(
                              left: i * 22.0,
                              top: 0,
                              // A ring in the card's color sets each cover
                              // off from the one under it.
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(6),
                                  boxShadow: [
                                    BoxShadow(color: surface, spreadRadius: 2),
                                  ],
                                ),
                                child: CoverImage(
                                  entry: stack[i].entry,
                                  width: coverWidth,
                                  radius: 6,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title(rows.length),
                          style: theme.textTheme.titleMedium!.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle(rows),
                          style: theme.textTheme.bodySmall!.copyWith(
                            fontSize: 13,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 160),
                    child: StrokeIcon(
                      AppIcons.chevronDown,
                      size: 20,
                      color: colors.muted,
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

/// Drops the popover down from the card at [link] (Library › Home: just
/// released, opened), dimming everything else. Completes with the entry of
/// the title that was tapped, or null when it was closed: by a tap outside
/// or on the card, Back, or a swipe up. Closing dismisses nothing.
Future<Entry?> showJustReleasedPopover(
  BuildContext context, {
  required LayerLink link,
  required Size cardSize,
}) {
  final colors = LibraryColors.of(context);
  return Navigator.of(context, rootNavigator: true).push<Entry>(
    PageRouteBuilder<Entry>(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: colors.popoverScrim,
      transitionDuration: const Duration(milliseconds: 160),
      reverseTransitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (context, _, _) =>
          _JustReleasedPopover(link: link, cardSize: cardSize),
      transitionsBuilder: (context, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

class _JustReleasedPopover extends ConsumerWidget {
  const _JustReleasedPopover({required this.link, required this.cardSize});

  final LayerLink link;
  final Size cardSize;

  /// About five rows show; more scroll inside the popover.
  static const maxHeight = 420.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(justReleasedRowsProvider);
    // The last title dismissed one by one: nothing left to show.
    ref.listen(justReleasedRowsProvider, (_, next) {
      if (next.isEmpty && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    });
    final colors = LibraryColors.of(context);
    final keeper = ref.read(justReleasedKeeperProvider);
    final today = justReleasedClock();
    void close() => Navigator.of(context).pop();
    return Stack(
      children: [
        // The card again, above the dim, where Home has it.
        Positioned(
          left: 0,
          top: 0,
          width: cardSize.width,
          child: CompositedTransformFollower(
            link: link,
            showWhenUnlinked: false,
            child: JustReleasedCardFace(rows: rows, open: true, onTap: close),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          width: cardSize.width,
          child: CompositedTransformFollower(
            link: link,
            showWhenUnlinked: false,
            offset: Offset(0, cardSize.height + 8),
            child: Dismissible(
              key: const ValueKey('just-released-popover'),
              direction: DismissDirection.up,
              onDismissed: (_) => close(),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: 'Just released',
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.popover,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colors.popoverBorder),
                    boxShadow: colors.popoverShadow,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: Builder(
                      builder: (context) => ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: maxHeight),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: ListView(
                                  shrinkWrap: true,
                                  padding: EdgeInsets.zero,
                                  physics: const ClampingScrollPhysics(),
                                  children: [
                                    for (final row in rows)
                                      _PopoverRow(
                                        key: ValueKey('just-${row.key}'),
                                        row: row,
                                        today: today,
                                        onOpen: () =>
                                            Navigator.of(context)
                                                .pop(row.entry),
                                        onDismiss: () => keeper.dismiss([row]),
                                      ),
                                  ],
                                ),
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Tap a title to open it',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall!
                                            .copyWith(fontSize: 13),
                                      ),
                                    ),
                                    _TextAction(
                                      label: 'Dismiss all',
                                      size: 15,
                                      onTap: () {
                                        close();
                                        keeper.dismiss(rows);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One compact row of the popover: cover, title, type dot with the type and
/// the release date ("new season" for a season), and Dismiss on the right.
class _PopoverRow extends StatelessWidget {
  const _PopoverRow({
    super.key,
    required this.row,
    required this.today,
    required this.onOpen,
    required this.onDismiss,
  });

  final JustReleasedRow row;
  final DateTime today;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.popoverDivider)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 68),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: CoverImage(entry: row.entry, width: 32, radius: 6),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            row.title,
                            style: theme.textTheme.titleMedium!.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: colors.forType(row.entry.type),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  row.subtitle(today: today),
                                  style: theme.textTheme.bodySmall!.copyWith(
                                    fontSize: 12.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          _TextAction(
            label: 'Dismiss',
            size: 14,
            semanticLabel: 'Dismiss ${row.title}',
            onTap: onDismiss,
          ),
        ],
      ),
    );
  }
}

/// A plain text button of the popover, 48 dp tall to the touch.
class _TextAction extends StatelessWidget {
  const _TextAction({
    required this.label,
    required this.size,
    required this.onTap,
    this.semanticLabel,
  });

  final String label;
  final double size;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: theme.textTheme.titleMedium!.copyWith(
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
