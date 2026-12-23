import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/discs.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/radio_mark.dart';
import '../../widgets/row_ink_well.dart';
import '../../widgets/section_heading.dart';
import '../../widgets/sheet_frame.dart';
import 'track_paste.dart';
import 'tracks_form.dart';

/// A length as it is typed on the number pad, the colons put in: 431 is
/// "4:31", 10203 is "1:02:03". At most five digits.
String trackLengthFromDigits(String typed) {
  final all = typed.replaceAll(RegExp(r'\D'), '');
  final d = all.length > 5 ? all.substring(0, 5) : all;
  if (d.length <= 2) return d;
  final seconds = d.substring(d.length - 2);
  if (d.length <= 4) return '${d.substring(0, d.length - 2)}:$seconds';
  return '${d.substring(0, d.length - 4)}:'
      '${d.substring(d.length - 4, d.length - 2)}:$seconds';
}

class _LengthFormatter extends TextInputFormatter {
  const _LengthFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = trackLengthFromDigits(newValue.text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// What a track's sheet or a heading's was closed with; null when it was only
/// pulled down.
sealed class RowAnswer {
  const RowAnswer();
}

final class RowRemoved extends RowAnswer {
  const RowRemoved();
}

final class RowEdited extends RowAnswer {
  const RowEdited(this.title, {this.length = '', this.heading});

  final String title;
  final String length;

  /// The heading the track is under, null for none.
  final EditedWork? heading;
}

/// Add and edit › Edit tracks, track sheet: a track's title, its length and
/// the work heading it is under, of [headings]. For a new track ([adding])
/// the buttons are Cancel and Add track.
Future<RowAnswer?> showTrackSheet(
  BuildContext context, {
  required String sheetTitle,
  String title = '',
  String length = '',
  EditedWork? heading,
  List<EditedWork> headings = const [],
  bool adding = false,
}) => showAppSheet<RowAnswer>(
  context,
  builder: (_) => _RowSheet(
    sheetTitle: sheetTitle,
    title: title,
    length: length,
    heading: heading,
    headings: headings,
    adding: adding,
    work: false,
  ),
);

/// The same of a work heading, which has only its title. "Remove heading"
/// leaves its tracks where they are, under none.
Future<RowAnswer?> showWorkSheet(
  BuildContext context, {
  required String sheetTitle,
  String title = '',
  bool adding = false,
}) => showAppSheet<RowAnswer>(
  context,
  builder: (_) => _RowSheet(
    sheetTitle: sheetTitle,
    title: title,
    adding: adding,
    work: true,
  ),
);

class _RowSheet extends StatefulWidget {
  const _RowSheet({
    required this.sheetTitle,
    required this.title,
    required this.adding,
    required this.work,
    this.length = '',
    this.heading,
    this.headings = const [],
  });

  final String sheetTitle;
  final String title;
  final bool adding;
  final bool work;
  final String length;
  final EditedWork? heading;
  final List<EditedWork> headings;

  @override
  State<_RowSheet> createState() => _RowSheetState();
}

class _RowSheetState extends State<_RowSheet> {
  late final _title = TextEditingController(text: widget.title);
  late final _length = TextEditingController(text: widget.length);
  late EditedWork? _heading = widget.heading;

  @override
  void dispose() {
    _title.dispose();
    _length.dispose();
    super.dispose();
  }

  void _done() {
    if (_title.text.trim().isEmpty) return;
    Navigator.pop(
      context,
      RowEdited(
        _title.text.trim(),
        length: _length.text.trim(),
        heading: _heading,
      ),
    );
  }

  Future<void> _pickHeading() async {
    final picked = await showAppSheet<({EditedWork? heading})>(
      context,
      builder: (context) => SheetFrame(
        title: 'Under work heading',
        scrollable: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final heading in [null, ...widget.headings])
              RadioRow(
                label: heading?.work ?? 'None',
                selected: heading == _heading,
                onTap: () => Navigator.pop(context, (heading: heading)),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _heading = picked.heading);
  }

  static const _label = EdgeInsets.only(bottom: 6);

  /// The length beside the work heading, or over it at a large text size,
  /// where half a row would cut the heading's name short.
  Widget _lengthAndHeading(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final length = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading('Length', padding: _label),
        AppTextField(
          controller: _length,
          semanticsLabel: 'Length',
          hintText: '0:00',
          keyboardType: TextInputType.number,
          inputFormatters: const [_LengthFormatter()],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _done(),
        ),
      ],
    );
    const heading = SectionHeading('Under work heading', padding: _label);
    final picker = FieldButton(
      onTap: _pickHeading,
      child: Text(
        _heading?.work ?? 'None',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final hasHeadings = widget.headings.isNotEmpty;
    if (hasHeadings && scaler.scale(1) > 1.15) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [length, const SizedBox(height: 14), heading, picker],
      );
    }
    // Both fields are as tall as the taller one.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Room for "1:02:03" at any text size.
          SizedBox(width: scaler.scale(110).clamp(110, 140), child: length),
          if (hasHeadings) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  Expanded(child: picker),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final what = widget.work ? 'heading' : 'track';
    return SheetFrame(
      header: _SheetTitle(widget.sheetTitle),
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeading('Title', padding: _label),
          AppTextField(
            controller: _title,
            autofocus: widget.adding,
            semanticsLabel: 'Title',
            hintText: widget.work ? 'Symphony No. 1 in C Major, Op. 21' : null,
            textInputAction: widget.work
                ? TextInputAction.done
                : TextInputAction.next,
            onChanged: (_) => setState(() {}),
            onSubmitted: widget.work ? (_) => _done() : null,
          ),
          if (!widget.work) ...[
            const SizedBox(height: 14),
            _lengthAndHeading(context),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: widget.adding
                    ? AppButton(
                        label: 'Cancel',
                        kind: AppButtonKind.raised,
                        onPressed: () => Navigator.pop(context),
                      )
                    : AppButton(
                        label: 'Remove $what',
                        kind: AppButtonKind.neutralDestructive,
                        horizontalPadding: 12,
                        onPressed: () =>
                            Navigator.pop(context, const RowRemoved()),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 5,
                child: AppButton(
                  label: widget.adding ? 'Add $what' : 'Done',
                  // A track without a title is not saved.
                  onPressed: _title.text.trim().isEmpty ? null : _done,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleLarge!
          .copyWith(fontSize: 20, letterSpacing: -0.5),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

enum DiscAction { rename, reorder, remove }

/// Add and edit › Edit tracks, disc menu: what the button at the end of a
/// disc's heading row offers.
Future<DiscAction?> showDiscMenu(
  BuildContext context, {
  required int number,
  required EditedDisc disc,
}) => showAppSheet<DiscAction>(
  context,
  builder: (context) {
    final danger = LibraryColors.of(context).dangerText;
    Widget item(
      DiscAction action,
      StrokeIconData icon,
      String label, [
      Color? color,
    ]) => Semantics(
      button: true,
      child: RowInkWell(
        onTap: () => Navigator.pop(context, action),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(
            children: [
              StrokeIcon(
                icon,
                size: 20,
                color: color ?? Theme.of(context).colorScheme.onSurface,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return SheetFrame(
      header: SheetHeading(
        discTitle(number, disc.name),
        subtitle: tracksAndTotal(disc.tracks.map((track) => track.length)),
      ),
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          item(DiscAction.rename, AppIcons.note, 'Rename…'),
          item(DiscAction.reorder, AppIcons.drag, 'Reorder discs and tracks'),
          Divider(height: 1, color: LibraryColors.of(context).divider),
          item(DiscAction.remove, AppIcons.trash, 'Remove disc', danger),
        ],
      ),
    );
  },
);

/// Asks for the name of a disc; an empty one is none. Null when canceled.
Future<String?> showDiscNameDialog(
  BuildContext context, {
  required int number,
  required String name,
}) => showAppDialog<String>(
  context,
  builder: (_) => _DiscNameDialog(number: number, name: name),
);

class _DiscNameDialog extends StatefulWidget {
  const _DiscNameDialog({required this.number, required this.name});

  final int number;
  final String name;

  @override
  State<_DiscNameDialog> createState() => _DiscNameDialogState();
}

class _DiscNameDialogState extends State<_DiscNameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, _name.text.trim());

  @override
  Widget build(BuildContext context) => AppDialog(
    title: 'Name disc ${widget.number}',
    content: AppTextField(
      controller: _name,
      autofocus: true,
      hintText: 'For example Bonus tracks',
      semanticsLabel: 'Name of the disc',
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _save(),
    ),
    note: 'Leave it empty for no name.',
    actions: [
      AppButton(
        label: 'Cancel',
        kind: AppButtonKind.outline,
        onPressed: () => Navigator.pop(context),
      ),
      AppButton(label: 'Save', onPressed: _save),
    ],
  );
}

/// Add and edit › Edit tracks, paste a list: a list copied from a site such
/// as Discogs, and what [parseTrackList] finds in it as it stands.
Future<PastedList?> showPasteSheet(BuildContext context) =>
    showAppSheet<PastedList>(context, builder: (_) => const _PasteSheet());

class _PasteSheet extends StatefulWidget {
  const _PasteSheet();

  @override
  State<_PasteSheet> createState() => _PasteSheetState();
}

class _PasteSheetState extends State<_PasteSheet> {
  final _text = TextEditingController();
  var _list = parseTrackList('');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = _list.trackCount;
    return SheetFrame(
      title: 'Paste a list',
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _text,
            maxLines: 8,
            fontSize: 12.5,
            semanticsLabel: 'Track list',
            hintText: '1. Hometown Glory 4:31\n2. I’ll Be Waiting 4:07',
            textCapitalization: TextCapitalization.none,
            onChanged: (text) => setState(() => _list = parseTrackList(text)),
          ),
          const SizedBox(height: 10),
          Text(
            'Disc numbers (2-5, CD2), work headings and lengths are picked '
            'up; credit lines like “Piano – …” are left out.',
            style: theme.textTheme.bodySmall!.copyWith(height: 1.35),
          ),
          if (_list.found case final found?) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                found,
                style: theme.textTheme.bodyMedium!.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          AppButton(
            label: count == 0 ? 'Add tracks' : 'Add ${tracksText(count)}',
            onPressed: count == 0 ? null : () => Navigator.pop(context, _list),
          ),
        ],
      ),
    );
  }
}
