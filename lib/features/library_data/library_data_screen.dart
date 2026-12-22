import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_providers.dart';
import '../../data/lookup/album_match.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/library.dart';
import '../../data/models/online_matches.dart';
import '../../data/models/season.dart';
import '../../theme/app_theme.dart';
import '../../widgets/action_row.dart';
import '../../widgets/page_header.dart';
import '../../widgets/section_heading.dart';
import '../settings/artists_without_photo_screen.dart';
import '../settings/your_covers_screen.dart';
import '../sync/sync_state.dart';
import 'broken_links_screen.dart';
import 'not_suggesting_screen.dart';
import 'online_links.dart';
import 'relinked_screen.dart';
import 'suggestions_screen.dart';

/// Opens Settings › Library data above everything, like Settings.
Future<void> openLibraryDataScreen(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push<void>(MaterialPageRoute(builder: (_) => const LibraryDataScreen()));

/// The titles whose relink was news when Library data was opened: opening it
/// marks everything seen, for every device, but Relinked automatically keeps
/// listing them under New until the page closes.
final freshRelinksProvider =
    NotifierProvider.autoDispose<FreshRelinks, Set<String>>(FreshRelinks.new);

class FreshRelinks extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    ref.listen(onlineLinksProvider, (_, links) => _look(links));
    // Not while the providers build: marking them seen changes one.
    scheduleMicrotask(() {
      if (ref.mounted) _look(ref.read(onlineLinksProvider));
    });
    return const {};
  }

  void _look(OnlineLinks links) {
    if (links.unseen.isEmpty) return;
    state = {
      ...state,
      for (final (entry, row) in links.relinked)
        if (!row.seen) entry.id,
    };
    unawaited(ref.read(linkCheckerProvider).markSeen());
  }
}

/// Settings › Library data: what Libri found out about the online links, and
/// the cover files that are the owner's own.
class LibraryDataScreen extends ConsumerWidget {
  const LibraryDataScreen({super.key});

  static const intro =
      'Covers, artist photos and online links. Shared with your computer '
      'through the library repo.';
  static const localIntro =
      'Covers, artist photos and online links. Kept on this phone.';

  static const _sectionPadding = EdgeInsets.fromLTRB(0, 20, 0, 2);

  static String suggestionsLine(int count) => switch (count) {
    0 => 'No album without a link has a likely online match.',
    1 => '1 album without a link has a likely online match.',
    _ => '$count albums without a link have a likely online match.',
  };

  static String brokenLine(int count) => switch (count) {
    0 => 'No link needs you.',
    1 => '1 link stopped working and needs you.',
    _ => '$count links stopped working and need you.',
  };

  static String relinkedLine(int count, int fresh) {
    if (count == 0) return 'No link was replaced.';
    final news = fresh > 0 ? ', $fresh new' : '';
    return '${countOf(count, 'change')}$news. '
        '${count == 1 ? 'It' : 'Each'} can be undone.';
  }

  static String quietLine(int count) =>
      count == 0 ? 'No albums.' : '${countOf(count, 'album')}.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 13,
      height: 1.4,
      color: LibraryColors.of(context).muted,
    );
    final links = ref.watch(onlineLinksProvider);
    final fresh = ref.watch(freshRelinksProvider);
    final freshCount = links.relinked
        .where((row) => fresh.contains(row.$1.id))
        .length;
    final library = ref.watch(libraryProvider).value;
    final local = ref.watch(
      libraryConnectionProvider.select((c) => c.keptLocally),
    );
    final covers = ref.watch(coverFilesProvider);
    // The photos and the record change the Artist photos row.
    ref.watch(artistPhotoFilesProvider);
    final artistPhotos = library == null
        ? null
        : artistPhotosSummary(
            library,
            ref.watch(coverStoreProvider),
            local: local,
          );
    void open(Widget screen) =>
        Navigator.of(context)
            .push<void>(MaterialPageRoute(builder: (_) => screen));
    VoidCallback? unlessEmpty(int count, Widget screen) =>
        count == 0 ? null : () => open(screen);

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Library data',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  Text(
                    local ? localIntro : intro,
                    style: muted.copyWith(fontSize: 14),
                  ),
                  const SectionHeading(
                    'Online links',
                    padding: EdgeInsets.fromLTRB(0, 16, 0, 2),
                  ),
                  ActionRow(
                    title: 'Suggestions',
                    badge: links.suggestions.length,
                    lines: [suggestionsLine(links.suggestions.length)],
                    action: 'Review',
                    actionLabel: 'Review suggestions',
                    onAction: unlessEmpty(
                      links.suggestions.length,
                      const SuggestionsScreen(),
                    ),
                  ),
                  ActionRow(
                    title: 'Broken links',
                    badge: links.broken.length,
                    lines: [brokenLine(links.broken.length)],
                    action: 'Review',
                    actionLabel: 'Review broken links',
                    onAction: unlessEmpty(
                      links.broken.length,
                      const BrokenLinksScreen(),
                    ),
                  ),
                  ActionRow(
                    title: 'Relinked automatically',
                    badge: freshCount,
                    lines: [relinkedLine(links.relinked.length, freshCount)],
                    action: 'Review',
                    actionLabel: 'Review relinked titles',
                    onAction: unlessEmpty(
                      links.relinked.length,
                      const RelinkedScreen(),
                    ),
                  ),
                  ActionRow(
                    title: 'Not suggesting',
                    lines: [quietLine(links.quiet.length)],
                    action: 'Show',
                    actionLabel: 'Show albums without suggestions',
                    onAction: unlessEmpty(
                      links.quiet.length,
                      const NotSuggestingScreen(),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      linkCheckLine(
                        ref.watch(linkChecksProvider),
                        library ?? const Library(),
                        ref.watch(onlineMatchesProvider).value ??
                            OnlineMatches.none,
                        ref.watch(lookupServiceProvider),
                        today: seasonClock(),
                      ),
                      style: muted,
                    ),
                  ),
                  // Whenever the library has cover files of its own, or
                  // artists whose photos are kept with them.
                  if (library != null &&
                      (covers.isNotEmpty || artistPhotos != null)) ...[
                    const SectionHeading(
                      'Your covers',
                      padding: _sectionPadding,
                    ),
                    if (covers.isNotEmpty)
                      ActionRow(
                        title: 'Uploaded covers',
                        lines: [uploadedCoversSummary(covers, library)],
                        action: 'Review',
                        actionLabel: 'Review uploaded covers',
                        onAction: () => openYourCoversScreen(context),
                      ),
                    // No Pause, Resume or Check again: the first full run
                    // is the desktop's. Review lists the artists without
                    // a photo.
                    if (artistPhotos != null)
                      ActionRow(
                        title: 'Artist photos',
                        lines: [artistPhotos.text],
                        action: artistPhotos.review ? 'Review' : null,
                        actionLabel: 'Review artist photos',
                        onAction: () => openArtistsWithoutPhotoScreen(context),
                      ),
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
