import 'package:material_ui/material_ui.dart';

import '../../data/images/large_cover.dart';
import '../../data/lookup/album_match.dart';
import '../../data/lookup/album_match_service.dart';
import '../../data/models/entry.dart';
import '../../data/models/media_type.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/cover_placeholder.dart';

/// The online match Libri suggests for an album (Entry › Details: album,
/// possible match): its cover, title and line, how many of the album's
/// tracks it has, Review…, Not this one, and the link that ends the
/// suggestions. It only asks; Connect on the Review screen links the album.
class AlbumMatchCard extends StatelessWidget {
  const AlbumMatchCard({
    super.key,
    required this.album,
    required this.match,
    required this.onReview,
    required this.onDecline,
    required this.onStop,
  });

  final Entry album;
  final FoundMatch match;
  final VoidCallback onReview;
  final VoidCallback onDecline;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final link = AccentColors.of(context).link;
    final candidate = match.candidate;
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 13.5,
      height: 1.2,
      color: colors.muted,
    );
    return Container(
      // The buttons and the link are 48 dp targets, taller than they look:
      // what is left of the mockup's 14 and 12 dp around them.
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Possible online match',
            style: muted.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          MergeSemantics(
            child: Row(
              children: [
                CandidateCover(candidate, width: 52, radius: 6),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        candidate.title,
                        style: theme.textTheme.titleMedium!.copyWith(
                          height: 1.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          candidate.artist,
                          yearAndTracks(candidate.year, candidate.trackCount),
                        ].where((part) => part.isNotEmpty).join(' · '),
                        style: muted,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        matchEvidence(album, match.matched),
                        style: muted.copyWith(
                          color: link,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              AppButton(label: 'Review…', compact: true, onPressed: onReview),
              AppButton(
                label: 'Not this one',
                kind: AppButtonKind.outline,
                compact: true,
                onPressed: onDecline,
              ),
            ],
          ),
          TextButton(
            onPressed: onStop,
            style: TextButton.styleFrom(
              foregroundColor: link,
              textStyle: theme.textTheme.labelMedium,
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 48),
              alignment: Alignment.centerLeft,
            ),
            child: const Text('Stop suggesting for this album'),
          ),
        ],
      ),
    );
  }
}

/// A candidate's own cover, square, with a placeholder until it is on the
/// phone.
class CandidateCover extends StatelessWidget {
  const CandidateCover(
    this.candidate, {
    super.key,
    required this.width,
    required this.radius,
    this.large = false,
  });

  final AlbumCandidate candidate;
  final double width;
  final double radius;

  /// Whether the larger version is drawn where the source has one.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final url = candidate.coverUrl;
    return CachedImage(
      url: url,
      largeUrl: large && url != null ? largeCoverUrl(url, square: true) : null,
      width: width,
      height: width,
      borderRadius: BorderRadius.circular(radius),
      placeholder: CoverPlaceholder(
        id: candidate.source,
        type: MediaType.music,
        width: width,
      ),
    );
  }
}

/// "Not linked online. Find online match…" under the header of an album
/// with no `source` and no suggestion (Entry › Details: album, no
/// suggestion); [onFind] null while a look is on its way.
class NotLinkedLine extends StatelessWidget {
  const NotLinkedLine({super.key, required this.onFind});

  final VoidCallback? onFind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Not linked online.',
          style: theme.textTheme.bodyMedium!.copyWith(
            fontSize: 14.5,
            height: 1.2,
            color: colors.muted,
          ),
        ),
        TextButton(
          onPressed: onFind,
          style: TextButton.styleFrom(
            foregroundColor: AccentColors.of(context).link,
            disabledForegroundColor: colors.muted,
            padding: EdgeInsets.zero,
            minimumSize: const Size(48, 48),
            alignment: Alignment.centerLeft,
          ),
          child: Text(onFind == null ? 'Looking…' : 'Find online match…'),
        ),
      ],
    );
  }
}
