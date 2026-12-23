import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/discs.dart';
import '../../data/library_providers.dart';
import '../../data/models/entry.dart';
import '../../data/models/track.dart';
import '../../data/operations/operations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/page_header.dart';
import '../../widgets/row_ink_well.dart';
import '../plans/undo_toast.dart';
import 'disc_heading.dart';
import 'tracks_editor_sheets.dart';
import 'tracks_form.dart';

/// Opens Add and edit › Edit tracks on [album].
Future<void> openTracksEditor(BuildContext context, Entry album) {
  return Navigator.of(context)
      .push<void>(MaterialPageRoute(builder: (_) => TracksEditorScreen(album)));
}

/// Add and edit › Edit tracks: an album's own track list, made by hand. An
/// album without an online match has one, and one that was connected to its
/// match may keep it. The list is for reading: a tap on a track or a work
/// heading opens its sheet, each open disc ends with "Track" and "Work
/// heading" to add one, and under the last are "Add disc" and "Paste a list".
/// One disc alone has no heading row; its first "Add disc" makes it Disc 1.
///
/// The button in the header turns the same list into one to reorder (Add and
/// edit › Edit tracks, reorder): every disc, heading and track gets a handle,
/// and nothing can be dragged outside of it. Save stores the tracks, none when
/// there are none; Back with changes asks before dropping them. The rules are
/// [TracksForm]'s.
class TracksEditorScreen extends ConsumerStatefulWidget {
  const TracksEditorScreen(this.album, {super.key});

  final Entry album;

  @override
  ConsumerState<TracksEditorScreen> createState() => _TracksEditorScreenState();
}

class _TracksEditorScreenState extends ConsumerState<TracksEditorScreen> {
  late final _form = TracksForm.of(widget.album);
  late final _before = _form.saved();
  bool _reordering = false;

  /// The Undo toast of a removed disc, which goes with the screen.
  ScaffoldMessengerState? _toast;

  @override
  void initState() {
    super.initState();
    _before;
  }

  @override
  void dispose() {
    _toast?.removeCurrentSnackBar();
    super.dispose();
  }

  bool get _dirty {
    final now = _form.saved();
    return !listEquals(now.tracks, _before.tracks) ||
        !mapEquals(now.names, _before.names);
  }

  Future<void> _save() async {
    final (:tracks, :names) = _form.saved();
    final navigator = Navigator.of(context);
    if (!listEquals(tracks, widget.album.tracks ?? const <Track>[]) ||
        !mapEquals(names, widget.album.discNames)) {
      await ref
          .read(libraryRepositoryProvider)
          .apply(
            SetTracks(widget.album.id, tracks, discNames: names ?? const {}),
          );
    }
    if (mounted) navigator.pop();
  }

  Future<void> _back() async {
    if (_reordering) return setState(() => _reordering = false);
    final navigator = Navigator.of(context);
    if (!_dirty) return navigator.pop();
    final discard = await showAppDialog<bool>(
      context,
      builder: (context) => AppDialog(
        title: 'Discard your changes?',
        body: 'The track list goes back to how it was.',
        actions: [
          AppButton(
            label: 'Keep editing',
            kind: AppButtonKind.outline,
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton(
            label: 'Discard',
            kind: AppButtonKind.destructive,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (discard == true && mounted) navigator.pop();
  }

  /// "Disc 1 · Track 2"; the track alone on an album of one disc.
  String _named(int disc, String what) =>
      _form.several ? 'Disc ${disc + 1} · $what' : what;

  Future<void> _editTrack(TrackRow row) async {
    final track = row.of;
    final answer = await showTrackSheet(
      context,
      sheetTitle: _named(row.disc, 'Track ${row.number}'),
      title: track.title,
      length: track.length,
      heading: row.work.work == null ? null : row.work,
      headings: TracksForm.headingsOf(_form.discs[row.disc]),
    );
    if (!mounted) return;
    setState(() {
      switch (answer) {
        case RowRemoved():
          _form.removeTrack(track);
        case RowEdited(:final title, :final length, :final heading):
          track
            ..title = title
            ..length = length;
          _form.setWork(track, heading);
        case null:
      }
    });
  }

  Future<void> _addTrack(int at) async {
    final disc = _form.discs[at];
    final last = disc.works.lastOrNull;
    final answer = await showTrackSheet(
      context,
      sheetTitle: _named(at, 'Track ${disc.tracks.length + 1}'),
      heading: last?.work == null ? null : last,
      headings: TracksForm.headingsOf(disc),
      adding: true,
    );
    if (!mounted || answer is! RowEdited) return;
    setState(() {
      final track = _form.addTrack(
        disc,
        title: answer.title,
        length: answer.length,
      );
      _form.setWork(track, answer.heading);
    });
  }

  Future<void> _editWork(WorkHeadRow row) async {
    final answer = await showWorkSheet(
      context,
      sheetTitle: _named(row.disc, 'Work heading'),
      title: row.of.work ?? '',
    );
    if (!mounted) return;
    setState(() {
      switch (answer) {
        case RowRemoved():
          _form.removeWork(row.of);
        case RowEdited(:final title):
          _form.renameWork(row.of, title);
        case null:
      }
    });
  }

  Future<void> _addWork(int at) async {
    final answer = await showWorkSheet(
      context,
      sheetTitle: _named(at, 'Work heading'),
      adding: true,
    );
    if (!mounted || answer is! RowEdited) return;
    setState(() => _form.addWork(_form.discs[at], answer.title));
  }

  Future<void> _discMenu(int at) async {
    final disc = _form.discs[at];
    final action = await showDiscMenu(context, number: at + 1, disc: disc);
    if (!mounted) return;
    switch (action) {
      case DiscAction.rename:
        final name = await showDiscNameDialog(
          context,
          number: at + 1,
          name: disc.name,
        );
        if (name != null && mounted) setState(() => disc.name = name);
      case DiscAction.reorder:
        setState(() => _reordering = true);
      case DiscAction.remove:
        int? from;
        setState(() => from = _form.removeDisc(disc));
        final messenger = _toast = ScaffoldMessenger.of(context);
        showUndoToast(
          messenger,
          message: 'Removed ${discTitle(at + 1, disc.name)}',
          onUndo: () {
            if (mounted) setState(() => _form.putBack(disc, from ?? at));
          },
        );
      case null:
    }
  }

  Future<void> _paste() async {
    final list = await showPasteSheet(context);
    if (list != null && mounted) setState(() => _form.addPasted(list));
  }

  @override
  Widget build(BuildContext context) {
    final rows = _form.rows();
    return PopScope(
      canPop: !_reordering && !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_reordering)
                PageHeader(
                  title: 'Reorder',
                  subtitle: 'Drag the handles to move',
                  smallTitle: true,
                  onBack: _back,
                  actions: [
                    AppButton(
                      label: 'Done',
                      compact: true,
                      onPressed: () => setState(() => _reordering = false),
                    ),
                  ],
                )
              else
                PageHeader(
                  title: 'Edit tracks',
                  subtitle: widget.album.title,
                  subtitleLines: 1,
                  smallTitle: true,
                  onBack: _back,
                  actions: [
                    if (rows.isNotEmpty) ...[
                      IconButton(
                        tooltip: 'Reorder',
                        onPressed: () => setState(() => _reordering = true),
                        color: Theme.of(context).colorScheme.onSurface,
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        icon: const StrokeIcon(AppIcons.drag, size: 22),
                      ),
                      const SizedBox(width: 8),
                    ],
                    AppButton(label: 'Save', compact: true, onPressed: _save),
                  ],
                ),
              Expanded(child: _reordering ? _reorderList(rows) : _list(rows)),
            ],
          ),
        ),
      ),
    );
  }

  static const _padding = EdgeInsets.fromLTRB(20, 4, 20, 32);

  Widget _list(List<EditorRow> rows) {
    final items = <Widget Function()>[];
    for (final (i, row) in rows.indexed) {
      items.add(
        () => switch (row) {
          DiscHeadRow(:final disc, :final of) => _DiscRow(
            row,
            onToggle: () => setState(() => of.open = !of.open),
            trailing: IconButton(
              tooltip: 'Disc ${disc + 1} options',
              onPressed: () => _discMenu(disc),
              color: Theme.of(context).colorScheme.onSurface,
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              icon: const StrokeIcon(AppIcons.more, size: 20),
            ),
          ),
          WorkHeadRow() => _WorkRow(row, onTap: () => _editWork(row)),
          TrackRow() => _TrackRow(row, onTap: () => _editTrack(row)),
        },
      );
      final next = i + 1 < rows.length ? rows[i + 1] : null;
      final open = _form.discs[row.disc].open || !_form.several;
      if (open && next?.disc != row.disc) {
        items.add(() => _addButtons(row.disc));
      }
    }
    if (rows.isEmpty) {
      items
        ..add(
          () => Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No tracks yet. Add them one by one, or paste a whole list.',
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                fontSize: 14.5,
                height: 1.45,
                color: LibraryColors.of(context).muted,
              ),
            ),
          ),
        )
        ..add(() => _addButtons(0));
    }
    items.add(
      () => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Add disc',
                kind: AppButtonKind.outline,
                compact: true,
                onPressed: () => setState(_form.addDisc),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                label: 'Paste a list',
                kind: AppButtonKind.outline,
                compact: true,
                onPressed: _paste,
              ),
            ),
          ],
        ),
      ),
    );
    return ListView.builder(
      padding: _padding,
      itemCount: items.length,
      itemBuilder: (context, index) => items[index](),
    );
  }

  /// "Track" and "Work heading" under a disc's rows.
  Widget _addButtons(int disc) {
    final on = _form.several ? ' to disc ${disc + 1}' : '';
    Widget button(String label, String said, VoidCallback onPressed) =>
        Expanded(
          child: Semantics(
            button: true,
            label: said,
            onTap: onPressed,
            excludeSemantics: true,
            child: AppButton(
              label: label,
              kind: AppButtonKind.raised,
              compact: true,
              horizontalPadding: 12,
              icon: const StrokeIcon(AppIcons.plus, size: 16),
              onPressed: onPressed,
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          button('Track', 'Add a track$on', () => _addTrack(disc)),
          const SizedBox(width: 8),
          button('Work heading', 'Add a work heading$on', () => _addWork(disc)),
        ],
      ),
    );
  }

  Widget _reorderList(List<EditorRow> rows) {
    return ReorderableListView.builder(
      padding: _padding,
      // Only the handles drag, and on touch, without a long press.
      buildDefaultDragHandles: false,
      itemCount: rows.length,
      onReorderItem: (from, to) => setState(() => _form.move(from, to)),
      proxyDecorator: (child, _, animation) =>
          _Lifted(animation: animation, child: child),
      itemBuilder: (context, index) {
        final row = rows[index];
        Widget handle(String what) => ReorderableDragStartListener(
          index: index,
          child: Semantics(
            label: 'Move $what',
            child: Container(
              width: 48,
              height: 48,
              alignment: AlignmentDirectional.centerEnd,
              padding: const EdgeInsetsDirectional.only(end: 8),
              // The whole of it takes the finger.
              color: Colors.transparent,
              child: StrokeIcon(
                AppIcons.drag,
                size: 20,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        );
        return KeyedSubtree(
          key: ValueKey(row.key),
          child: switch (row) {
            DiscHeadRow(:final disc, :final of) => _DiscRow(
              row,
              line: index == 0 || rows[index - 1] is! TrackRow,
              onToggle: () => setState(() => of.open = !of.open),
              trailing: handle('disc ${disc + 1}'),
            ),
            WorkHeadRow(:final of) => _WorkRow(
              row,
              handle: handle(of.work ?? 'tracks without a work heading'),
            ),
            TrackRow(:final of) => _TrackRow(row, handle: handle(of.title)),
          },
        );
      },
    );
  }
}

/// The row in hand: lifted off the list, on a fill of its own.
class _Lifted extends StatelessWidget {
  const _Lifted({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = LibraryColors.of(context);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Material(
        type: MaterialType.transparency,
        child: Container(
          // The handle stays under the finger.
          padding: EdgeInsetsDirectional.only(start: 10 * animation.value),
          decoration: BoxDecoration(
            color: Color.lerp(null, colors.surfaceHigh, animation.value),
            borderRadius: BorderRadius.circular(12),
            boxShadow: colors.toastShadow,
          ),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// A disc's heading row, under a hairline.
class _DiscRow extends StatelessWidget {
  const _DiscRow(
    this.row, {
    required this.onToggle,
    required this.trailing,
    this.line = true,
  });

  final DiscHeadRow row;

  /// False under a track, which has a hairline of its own.
  final bool line;
  final VoidCallback onToggle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final disc = row.of;
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        border: Border(
          top: line
              ? BorderSide(color: LibraryColors.of(context).divider)
              : BorderSide.none,
        ),
      ),
      child: DiscHeading(
        number: row.disc + 1,
        about: [
          disc.name.trim(),
          if (!disc.open) disc.worksText,
          disc.tracksCount,
          disc.total,
        ],
        open: disc.open,
        onTap: onToggle,
        trailing: trailing,
      ),
    );
  }
}

/// A work heading: its title, and the chevron of its sheet or, while
/// reordering, its handle.
class _WorkRow extends StatelessWidget {
  const _WorkRow(this.row, {this.onTap, this.handle});

  final WorkHeadRow row;
  final VoidCallback? onTap;
  final Widget? handle;

  @override
  Widget build(BuildContext context) {
    final colors = LibraryColors.of(context);
    final work = row.of.work;
    return _Row(
      minHeight: 44,
      onTap: onTap,
      handle: handle,
      child: Text(
        // Tracks after a work's that are no part of it.
        work ?? 'No work heading',
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
          fontSize: 14,
          height: 1.2,
          fontWeight: work == null ? FontWeight.w500 : FontWeight.w700,
          color: work == null ? colors.muted : colors.soft,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// A track: its number on the disc, its whole title on up to two lines, and
/// its length.
class _TrackRow extends StatelessWidget {
  const _TrackRow(this.row, {this.onTap, this.handle});

  final TrackRow row;
  final VoidCallback? onTap;
  final Widget? handle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      height: 1.2,
      color: colors.muted,
    );
    final length = row.of.length.trim();
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.divider)),
      ),
      child: _Row(
        minHeight: 48,
        number: Text(
          '${row.number}',
          textAlign: TextAlign.right,
          style: muted,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
        ),
        onTap: onTap,
        handle: handle,
        child: Row(
          children: [
            Expanded(
              child: Text(
                row.of.title,
                style: theme.textTheme.bodyMedium!.copyWith(
                  fontSize: 15.5,
                  height: 1.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (length.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(length, style: muted.copyWith(fontSize: 13.5)),
            ],
          ],
        ),
      ),
    );
  }
}

/// What a heading's row and a track's have in common: the number's column,
/// and the end, a chevron on a row that is tapped and a handle on one that is
/// dragged.
class _Row extends StatelessWidget {
  const _Row({
    required this.minHeight,
    required this.child,
    this.number,
    this.onTap,
    this.handle,
  });

  final double minHeight;
  final Widget? number;
  final Widget child;
  final VoidCallback? onTap;
  final Widget? handle;

  @override
  Widget build(BuildContext context) {
    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Row(
        children: [
          SizedBox(width: 20, child: number),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: child,
            ),
          ),
          if (handle case final handle?)
            handle
          else ...[
            const SizedBox(width: 10),
            StrokeIcon(
              AppIcons.chevronRight,
              size: 16,
              color: LibraryColors.of(context).muted,
            ),
          ],
        ],
      ),
    );
    final onTap = this.onTap;
    if (onTap == null) return MergeSemantics(child: content);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: RowInkWell(onTap: onTap, child: content),
      ),
    );
  }
}
