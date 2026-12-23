import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/models/season.dart';
import '../../data/operations/operations.dart';
import '../../widgets/action_row.dart';
import '../../widgets/cover_image.dart';
import '../../widgets/page_header.dart';
import 'online_links.dart';
import 'relinked_screen.dart';
import 'suggestions_screen.dart';

/// Settings › Library data › Not suggesting: the albums the background check
/// leaves alone, because the owner said "Not this one" or "Stop suggesting".
class NotSuggestingScreen extends ConsumerWidget {
  const NotSuggestingScreen({super.key});

  static const intro =
      'Libri won’t suggest online matches for these albums. You can still '
      'find one yourself from the album.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(onlineLinksProvider).quiet;
    if (rows.isEmpty) return const ClosedReview();
    final today = seasonClock();
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Not suggesting',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  const ScreenIntro(intro),
                  const SizedBox(height: 6),
                  for (final (album, since) in rows)
                    ActionRow(
                      key: ValueKey(album.id),
                      strong: true,
                      leading: CoverImage(entry: album, width: 44, radius: 6),
                      title: album.title,
                      lines: [
                        if (album.creator case final artist?
                            when artist.isNotEmpty)
                          artist,
                        if (since != null)
                          'Since ${linkDay(since, today: today)}',
                      ],
                      action: 'Suggest again',
                      actionLabel: 'Suggest matches for ${album.title} again',
                      onAction: () => unawaited(
                        ref
                            .read(libraryRepositoryProvider)
                            .applyMatches(ResumeSuggesting(album.id)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
