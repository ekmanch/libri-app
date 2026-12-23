import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/lookup/album_match_service.dart';
import '../../data/lookup/http_lookup_source.dart';
import '../../data/lookup/lookup_failure.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/entry.dart';
import '../../widgets/lookup_notice.dart';
import '../../widgets/page_header.dart';
import '../entry/album_match_review_screen.dart';
import 'online_links.dart';
import 'pager.dart';

/// Settings › Library data › Suggestions: the Album match review for every
/// album with a likely match, one after the other. Skip leaves one for
/// later; the screen closes after the last answer.
class SuggestionsScreen extends ConsumerStatefulWidget {
  const SuggestionsScreen({super.key});

  @override
  ConsumerState<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends ConsumerState<SuggestionsScreen> {
  final _pager = RowPager();

  /// The match of each album looked at so far, by the source it was
  /// suggested under.
  final _found = <String, Future<FoundMatch?>>{};

  Future<FoundMatch?> _read(Entry album, String source) =>
      _found['${album.id} $source'] ??= urgentLookups(
        () => ref.read(linkCheckerProvider).suggested(album),
      );

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(onlineLinksProvider).suggestions;
    final ids = [for (final (album, _) in rows) album.id];
    final at = _pager.placeIn(ids);
    if (at == null) return const ClosedReview();
    final (album, row) = rows[at];
    void go(int step) => setState(() => _pager.move(ids, step));
    final single = rows.length == 1;
    final header = PageHeader(
      title: 'Suggestions',
      subtitle: '${at + 1} of ${rows.length} · Is this the same album?',
      smallTitle: true,
      onBack: () => Navigator.maybePop(context),
      pager: PagerButtons(
        onPrevious: single ? null : () => go(-1),
        onNext: single ? null : () => go(1),
      ),
    );
    void skip() => single ? Navigator.pop(context) : go(1);
    return FutureBuilder(
      key: ValueKey('${album.id} ${row.source}'),
      future: _read(album, row.source),
      builder: (context, read) {
        final found = read.data;
        if (found != null) {
          return AlbumMatchReviewScreen(
            entryId: album.id,
            candidate: found.candidate,
            header: header,
            onSkip: skip,
          );
        }
        final waiting = read.connectionState != ConnectionState.done;
        return Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: LookupNotice(
                    waiting
                        ? 'Loading the match…'
                        : read.error is LookupException
                        ? 'Couldn’t load the match for ${album.title}.'
                        : 'The match for ${album.title} is no longer online.',
                    spinner: waiting,
                    onRetry: read.error is LookupException
                        ? () => setState(
                            () => _found.remove('${album.id} ${row.source}'),
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// What stands on a review screen after its last answer, for the moment it
/// takes to close.
class ClosedReview extends StatefulWidget {
  const ClosedReview({super.key});

  @override
  State<ClosedReview> createState() => _ClosedReviewState();
}

class _ClosedReviewState extends State<ClosedReview> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}
