import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/discs.dart';
import '../../data/lookup/album_tracks.dart';
import '../../data/lookup/track_list_service.dart';
import '../../data/models/entry.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/labels.dart';
import '../../widgets/row_ink_well.dart';
import '../../widgets/section_heading.dart';
import 'disc_heading.dart';

/// The Tracks section of an album (Music › Album with track ratings). With a
/// track list every track is listed, numbered, with its rating or "Rate"; the
/// first six are shown until "Show all" is tapped. While it loads, or when
/// the source has none, only the rated tracks are listed and a line says
/// why; when it could not be loaded (Music › Album: track list couldn't
/// load) the line says so over them, with Retry. An album
/// with a list made by hand (`Entry.tracks`, Add and edit › Edit tracks) shows
/// that one, linked or not, with its lengths and "Edit tracks"; one that is
/// not linked is never looked up and lists the tracks it has, or says so with
/// "Add tracks manually".
///
/// An album of several discs (Entry › Details: album, multi-disc) has a
/// heading row per disc, which opens and closes its tracks: two both start
/// open, of more only the first, and what is open is not kept. The tracks of
/// a work are under its heading, on any album. One disc has no heading row.
class AlbumTrackList extends StatefulWidget {
  const AlbumTrackList({
    super.key,
    required this.album,
    required this.trackList,
    required this.onRate,
    required this.onRetry,
    required this.onEdit,
  });

  final Entry album;
  final AsyncValue<TrackList?> trackList;
  final Future<void> Function(AlbumTrack track) onRate;
  final VoidCallback onRetry;
  final VoidCallback onEdit;

  /// How many tracks of one disc, or how many discs, show before "Show all".
  static const collapsedCount = 6;
  static const collapsedDiscs = 5;

  @override
  State<AlbumTrackList> createState() => _AlbumTrackListState();
}

class _AlbumTrackListState extends State<AlbumTrackList> {
  bool _expanded = false;

  /// The discs that were opened or closed.
  final _open = <int, bool>{};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final album = widget.album;
    final stored = storedTracks(album);
    final value = widget.trackList;
    final failed = value.hasError && !value.isLoading;
    final own = !failed && (value.value?.own ?? false);
    // Rated tracks alone are no list: their places on the album are unknown.
    final list = album.hasOwnTracks;
    final full = own || failed ? null : value.value?.tracks;
    final numbered = own ? list : full != null;
    final fetched = full == null ? null : fetchedTracks(album, full);
    final several =
        numbered && (fetched ?? stored).any((track) => track.disc != null);
    final List<AlbumTrack> all;
    if (own) {
      all = stored;
    } else if (fetched == null) {
      all = [
        for (final track in stored)
          if (track.rating != null) track,
      ];
    } else {
      // A rated track the list lacks shows at the end of its disc.
      all = [
        for (final track in fetched)
          if (several || track.number != null) track,
      ];
    }
    final rated = (album.tracks ?? const [])
        .where((track) => track.rating != null)
        .length;
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 13.5,
      color: colors.muted,
    );
    final String why;
    if (value.isLoading) {
      why = 'Loading the track list…';
    } else if (failed) {
      why = 'Couldn’t load the track list.';
    } else {
      why = 'No track list was found for this album.';
    }

    final names = own ? album.discNames : null;
    final discs = several
        ? splitDiscs(all.map((track) => track.disc))
        : const <(int, List<int>)>[];
    final collapsed =
        !_expanded &&
        (several
            ? discs.length > AlbumTrackList.collapsedDiscs
            : numbered && all.length > AlbumTrackList.collapsedCount);
    final String? heading;
    if (own && all.isEmpty) {
      heading = null;
    } else if (several) {
      heading = [
        discsText(discs.length),
        tracksText(all.length),
        if (rated > 0) '$rated rated',
      ].join(' · ');
    } else if (own && list && rated == 0) {
      heading = '${all.length} · added by hand';
    } else {
      heading = numbered ? '$rated of ${all.length} rated' : '$rated rated';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading('Tracks', padding: EdgeInsets.zero, trailing: heading),
        const SizedBox(height: 4),
        if (failed) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Text(why, style: muted),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: widget.onRetry,
              style: TextButton.styleFrom(
                foregroundColor: AccentColors.of(context).link,
                textStyle: theme.textTheme.labelMedium,
                padding: EdgeInsets.zero,
                minimumSize: const Size(48, 48),
                alignment: Alignment.centerLeft,
              ),
              child: const Text('Retry'),
            ),
          ),
        ],
        if (several)
          for (final (disc, places)
              in collapsed ? discs.take(AlbumTrackList.collapsedDiscs) : discs)
            ..._disc(
              disc,
              [for (final at in places) all[at]],
              name: names?[disc],
              open: _open[disc] ?? discStartsOpen(disc, discs.length),
            )
        else
          ..._tracks(
            all,
            collapsed ? AlbumTrackList.collapsedCount : all.length,
            numbered: numbered,
          ),
        if (own && all.isEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'This album has no online match, so its tracks aren’t looked up.',
            style: muted,
          ),
          const SizedBox(height: 12),
          AppButton(
            label: 'Add tracks manually',
            kind: AppButtonKind.outline,
            onPressed: widget.onEdit,
          ),
        ] else if (!numbered && !failed && !own) ...[
          const SizedBox(height: 8),
          Text(rated > 0 ? why : 'No tracks rated yet. $why', style: muted),
        ],
        if (collapsed)
          Semantics(
            button: true,
            child: RowInkWell(
              onTap: () => setState(() => _expanded = true),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  several
                      ? 'Show all ${discsText(discs.length)}'
                      : 'Show all ${tracksText(all.length)}',
                  style: theme.textTheme.labelMedium!.copyWith(
                    color: AccentColors.of(context).link,
                  ),
                ),
              ),
            ),
          ),
        if (own && all.isNotEmpty) ...[
          SizedBox(height: collapsed ? 0 : 12),
          AppButton(
            label: 'Edit tracks',
            kind: AppButtonKind.raised,
            compact: true,
            onPressed: widget.onEdit,
          ),
        ],
      ],
    );
  }

  /// A disc's heading row and, when it is open, its tracks. Closed, it says
  /// which works are on it.
  Iterable<Widget> _disc(
    int disc,
    List<AlbumTrack> tracks, {
    required String? name,
    required bool open,
  }) sync* {
    final line = BorderSide(color: LibraryColors.of(context).divider);
    yield DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: disc == 1 ? line : BorderSide.none,
          bottom: open ? BorderSide.none : line,
        ),
      ),
      child: DiscHeading(
        number: disc,
        about: [
          name,
          (open ? null : worksLine(tracks.map((track) => track.work))) ??
              tracksText(tracks.length),
          totalLength(tracks.map((track) => track.length)),
        ],
        open: open,
        onTap: () => setState(() => _open[disc] = !open),
      ),
    );
    if (open) {
      yield* _tracks(tracks, tracks.length, numbered: true, onDisc: true);
    }
  }

  /// The first [count] of [tracks], each work under its heading.
  List<Widget> _tracks(
    List<AlbumTrack> tracks,
    int count, {
    required bool numbered,
    bool onDisc = false,
  }) => [
    for (final group in workGroups(tracks.map((track) => track.work)))
      if (group.start < count) ...[
        if (group.work case final work?)
          _WorkHeading(
            work,
            totalLength(
              tracks
                  .sublist(group.start, group.end)
                  .map((track) => track.length),
            ),
            onDisc: onDisc,
          ),
        for (final track in tracks.sublist(
          group.start,
          group.end < count ? group.end : count,
        ))
          _TrackRow(
            track,
            numbered: numbered,
            onDisc: onDisc,
            onTap: () => widget.onRate(track),
          ),
      ],
  ];
}

/// A work's name over its tracks, with its length at the end. It has no
/// number and is not rated.
class _WorkHeading extends StatelessWidget {
  const _WorkHeading(this.work, this.length, {required this.onDisc});

  final String work;
  final String? length;
  final bool onDisc;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodyMedium!.copyWith(
      fontSize: 13.5,
      height: 1.2,
      color: LibraryColors.of(context).muted,
    );
    return MergeSemantics(
      child: Semantics(
        header: true,
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            start: onDisc ? DiscHeading.indent : 0,
            top: 14,
            bottom: 4,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  work,
                  style: muted.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (length case final length?) ...[
                const SizedBox(width: 12),
                Text(length, style: muted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A track with its number, length, and rating or "Rate"; a tap rates it.
class _TrackRow extends StatelessWidget {
  const _TrackRow(
    this.track, {
    required this.numbered,
    required this.onDisc,
    required this.onTap,
  });

  final AlbumTrack track;
  final bool numbered;
  final bool onDisc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 13.5,
      color: colors.muted,
    );
    final rating = track.rating;
    return Semantics(
      button: true,
      label:
          '${track.title}, '
          '${rating == null ? 'not rated' : ratingLabel(rating)}',
      excludeSemantics: true,
      child: RowInkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          // The hairline runs the whole width.
          padding: EdgeInsetsDirectional.only(
            start: onDisc ? DiscHeading.indent : 0,
          ),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.divider)),
          ),
          child: Row(
            children: [
              if (numbered && (track.number != null || onDisc))
                SizedBox(
                  width: onDisc ? 32 : 26,
                  child: Text('${track.number ?? ''}', style: muted),
                ),
              Expanded(
                child: Text(
                  track.title,
                  style: theme.textTheme.bodyMedium!.copyWith(
                    fontSize: onDisc ? 15.5 : 15,
                    height: 1.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (track.length case final length?) ...[
                const SizedBox(width: 12),
                Text(length, style: muted),
              ],
              SizedBox(width: onDisc ? 10 : 12),
              Text(
                rating == null ? 'Rate' : ratingLabel(rating),
                style: theme.textTheme.labelMedium!.copyWith(
                  // An unrated track is quiet, so the list does not read
                  // as a column of calls to action (Music › Album with
                  // track ratings).
                  color: rating == null
                      ? colors.placeholder
                      : theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
