import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/lookup/lookup_providers.dart';
import '../../data/models/entry.dart';
import '../../data/models/online_matches.dart';
import '../../data/models/season.dart';
import '../../theme/app_theme.dart';
import '../../widgets/action_row.dart';
import '../../widgets/cover_image.dart';
import '../../widgets/page_header.dart';
import '../../widgets/section_heading.dart';
import '../entry/entry_form_screen.dart';
import 'library_data_screen.dart';
import 'online_links.dart';
import 'suggestions_screen.dart';

/// Settings › Library data › Relinked automatically: the links Libri put
/// others in the place of without asking, the new ones first, each with
/// Undo.
class RelinkedScreen extends ConsumerWidget {
  const RelinkedScreen({super.key});

  static const intro =
      'Libri followed these links by itself. Undo puts the old link back and '
      'moves the title to Broken links.';

  static String what(Relinked row) => switch (row.reason) {
    RelinkReason.merged => 'merged with a duplicate',
    RelinkReason.reissued => 're-released, same tracks',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(onlineLinksProvider).relinked;
    if (rows.isEmpty) return const ClosedReview();
    final fresh = ref.watch(freshRelinksProvider);
    final today = seasonClock();
    Widget row((Entry, Relinked) row) {
      final (entry, relinked) = row;
      return ActionRow(
        key: ValueKey(entry.id),
        strong: true,
        leading: CoverImage(entry: entry, width: 44, radius: 6),
        title: entry.title,
        lines: [
          [
            linkTypeLabel(entry),
            what(relinked),
            linkDay(relinked.date, today: today),
          ].join(' · '),
        ],
        extra: relinked.split
            ? TextButton(
                onPressed: () =>
                    openEditEntryForm(context, entry, reviewSplit: true),
                style: TextButton.styleFrom(
                  foregroundColor: AccentColors.of(context).link,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                  alignment: AlignmentDirectional.centerStart,
                ),
                child: const Text('Review season split'),
              )
            : null,
        action: 'Undo',
        actionLabel: 'Undo ${entry.title}',
        onAction: () =>
            unawaited(ref.read(linkCheckerProvider).undoRelink(entry.id)),
      );
    }

    final news = [
      for (final (entry, relinked) in rows)
        if (fresh.contains(entry.id)) (entry, relinked),
    ];
    final seen = [
      for (final (entry, relinked) in rows)
        if (!fresh.contains(entry.id)) (entry, relinked),
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Relinked automatically',
              smallTitle: true,
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  const ScreenIntro(intro),
                  if (news.isNotEmpty) ...[
                    const SectionHeading('New'),
                    ...news.map(row),
                  ],
                  if (seen.isNotEmpty) ...[
                    const SectionHeading('Seen'),
                    ...seen.map(row),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The muted lines under a screen's title that say what it lists.
class ScreenIntro extends StatelessWidget {
  const ScreenIntro(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      height: 1.4,
      color: LibraryColors.of(context).muted,
    ),
  );
}
