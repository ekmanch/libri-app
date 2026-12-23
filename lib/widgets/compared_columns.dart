import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// A run of text and whether it is marked as different from the other
/// column's.
typedef ComparedText = ({String text, bool differs});

/// What one side of [ComparedColumns] shows.
class ComparedColumn {
  const ComparedColumn({
    required this.heading,
    required this.cover,
    required this.title,
    this.lines = const [],
    this.footnote,
  });

  final String heading;
  final Widget cover;
  final List<ComparedText> title;

  /// The muted lines under the title: who made it, "1999 · 16 tracks".
  final List<List<ComparedText>> lines;

  /// One more line, a step smaller: the cover's size in pixels.
  final String? footnote;
}

/// Two records side by side (Entry › Album match review; Settings › Library
/// data › Broken link), or one alone; what differs in orange. The covers
/// start on one line however the headings wrap.
class ComparedColumns extends StatelessWidget {
  const ComparedColumns(this.columns, {super.key});

  final List<ComparedColumn> columns;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      height: 1.2,
      // Half a screen is narrow: "Your cover · 1400 × 1400" fits so.
      letterSpacing: 0,
      color: colors.muted,
    );
    TextSpan spans(List<ComparedText> runs) => TextSpan(
      children: [
        for (final run in runs)
          TextSpan(
            text: run.text,
            style: run.differs ? TextStyle(color: colors.differs) : null,
          ),
      ],
    );
    Widget row(Widget Function(ComparedColumn column) build) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, column) in columns.indexed) ...[
          if (i > 0) const SizedBox(width: 16),
          Expanded(child: build(column)),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row(
          (column) => Semantics(
            header: true,
            child: Text(
              column.heading.toUpperCase(),
              style: theme.textTheme.labelSmall,
            ),
          ),
        ),
        const SizedBox(height: 11),
        row(
          (column) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              column.cover,
              const SizedBox(height: 12),
              Text.rich(
                spans(column.title),
                style: theme.textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              for (final line in column.lines) ...[
                const SizedBox(height: 2),
                Text.rich(spans(line), style: muted),
              ],
              if (column.footnote case final footnote?) ...[
                const SizedBox(height: 2),
                Text(footnote, style: muted.copyWith(fontSize: 13)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
