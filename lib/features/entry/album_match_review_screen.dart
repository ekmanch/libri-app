import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/covers/cover_files.dart';
import '../../data/images/cover_size.dart';
import '../../data/library_providers.dart';
import '../../data/lookup/album_match.dart';
import '../../data/lookup/http_lookup_source.dart';
import '../../data/lookup/lookup_failure.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/entry.dart';
import '../../data/models/track.dart';
import '../../data/operations/operations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/check_box_mark.dart';
import '../../widgets/cover_image.dart';
import '../../widgets/lookup_notice.dart';
import '../../widgets/page_header.dart';
import '../../widgets/row_ink_well.dart';
import '../../widgets/section_heading.dart';
import 'album_match_card.dart';
import 'new_entry_screen.dart';

/// What the owner answered on the Review screen; none when they went back.
enum AlbumMatchAnswer { connected, declined, stopped }

/// Opens Entry › Album match review for the album entry [entryId] and the
/// possible match [candidate], full screen.
Future<AlbumMatchAnswer?> openAlbumMatchReview(
  BuildContext context, {
  required String entryId,
  required AlbumCandidate candidate,
}) => Navigator.of(context, rootNavigator: true).push<AlbumMatchAnswer>(
  MaterialPageRoute(
    builder: (_) =>
        AlbumMatchReviewScreen(entryId: entryId, candidate: candidate),
  ),
);

/// "Find online match…" on [album]: the match already found, else a look
/// now, also for an album whose suggestions are stopped, and the Review
/// screen on it. Without a clear winner, or when the look failed, the lookup
/// opens and what is picked there is reviewed. Null when nothing was picked
/// or answered.
Future<AlbumMatchAnswer?> findOnlineMatch(
  BuildContext context,
  WidgetRef ref,
  Entry album,
) async {
  final service = ref.read(albumMatchServiceProvider);
  final matches = await ref.read(libraryRepositoryProvider).loadMatches();
  var candidate = service.found(album, matches)?.candidate;
  if (candidate == null) {
    try {
      candidate = await urgentLookups(() => service.look(album, matches));
    } on LookupException {
      // The lookup that opens says what is wrong, when it still is.
    }
  }
  if (!context.mounted) return null;
  candidate ??= await _pickAlbum(context, album);
  if (candidate == null || !context.mounted) return null;
  return openAlbumMatchReview(context, entryId: album.id, candidate: candidate);
}

/// The lookup, filled in with the album's title and artist; a compilation's
/// "Various Artists" is no name to search for.
Future<AlbumCandidate?> _pickAlbum(BuildContext context, Entry album) async {
  final artist = album.creator?.trim() ?? '';
  final picked = await openAlbumMatchPicker(
    context,
    query: [
      if (artist.isNotEmpty && !isVariousArtists(artist)) artist,
      album.title,
    ].join(' '),
  );
  return picked == null ? null : AlbumCandidate.of(picked);
}

/// "Is this the same album?" (Entry › Album match review): the album and its
/// possible online match side by side, the tracks with what differs in
/// orange, what to keep, and the answers. Connect is the only thing in Libri
/// that links an album already in the library ([ConnectAlbum]); the back
/// arrow only closes the screen.
class AlbumMatchReviewScreen extends ConsumerStatefulWidget {
  const AlbumMatchReviewScreen({
    super.key,
    required this.entryId,
    required this.candidate,
  });

  final String entryId;
  final AlbumCandidate candidate;

  /// How many tracks show before "N more" is tapped.
  static const collapsedCount = 4;

  @override
  ConsumerState<AlbumMatchReviewScreen> createState() =>
      _AlbumMatchReviewScreenState();
}

class _AlbumMatchReviewScreenState
    extends ConsumerState<AlbumMatchReviewScreen> {
  late AlbumCandidate _candidate = widget.candidate;
  bool _loading = false;
  bool _failed = false;
  bool _expanded = false;

  /// The boxes as they were set; null until one is tapped, so the cover's
  /// follows the album's cover. They stay through "Look for another…".
  bool? _keepCover;
  bool _keepTracks = true;

  /// An answer was given and the screen is on its way out.
  bool _answered = false;

  @override
  void initState() {
    super.initState();
    if (_candidate.tracks.isEmpty) unawaited(_fill());
  }

  /// Asks for the date and the tracks of a match picked in the lookup.
  Future<void> _fill() async {
    final asked = _candidate;
    setState(() {
      _loading = true;
      _failed = false;
    });
    AlbumCandidate? filled;
    try {
      filled = await urgentLookups(
        () => ref.read(albumMatchServiceProvider).fill(asked),
      );
    } on LookupException {
      filled = null;
    }
    if (!mounted || _candidate.source != asked.source) return;
    setState(() {
      _loading = false;
      _failed = filled == null;
      if (filled != null) _candidate = filled;
    });
  }

  Future<void> _lookForAnother(Entry album) async {
    final picked = await _pickAlbum(context, album);
    if (picked == null || !mounted) return;
    setState(() {
      _candidate = picked;
      _expanded = false;
    });
    await _fill();
  }

  /// Closes the screen first: the repository publishes a change before its
  /// apply completes, and the album is no longer one to review then.
  void _answer(AlbumMatchAnswer answer, Future<Object?> Function() apply) {
    if (_answered) return;
    _answered = true;
    Navigator.of(context).pop(answer);
    unawaited(apply());
  }

  void _connect(Entry album, {required bool keepCover, List<Track>? tracks}) {
    final repository = ref.read(libraryRepositoryProvider);
    final lists = ref.read(trackListServiceProvider);
    final candidate = _candidate;
    _answer(AlbumMatchAnswer.connected, () async {
      // The list is known already: the details need not fetch it again.
      if (candidate.tracks.isNotEmpty) {
        await lists.store.write(candidate.source, candidate.tracks);
      }
      return repository.apply(
        ConnectAlbum(
          album.id,
          candidate.source,
          keepCover: keepCover,
          tracks: tracks,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final entry = ref.watch(libraryProvider).value?.entryById(widget.entryId);
    if (entry == null || !entry.isUnlinkedAlbum) {
      // Deleted or connected from somewhere else meanwhile.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_answered || !context.mounted) return;
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          Navigator.of(context).pop();
        }
      });
      return const Scaffold();
    }
    final hasOwnCover = entry.coverFrom != null;
    final keepCover =
        hasOwnCover && (_keepCover ?? isRepoCover(entry.coverFrom));
    final hasOwnTracks = entry.hasOwnTracks;
    final replacesTracks =
        (entry.tracks?.isNotEmpty ?? false) && !(hasOwnTracks && _keepTracks);
    final known = !_loading && !_failed;
    final moved = replacesTracks && known
        ? moveRatings(entry, _candidate)
        : null;
    final stopped =
        ref.watch(onlineMatchesProvider).value?.isStopped(entry.id) ?? false;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                // The mockup's room between the last box and the footer.
                padding: const EdgeInsets.only(bottom: 30),
                children: [
                  PageHeader(
                    title: 'Is this the same album?',
                    onBack: () => Navigator.maybePop(context),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _yours(entry)),
                        const SizedBox(width: 16),
                        Expanded(child: _theirs(entry)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _tracks(entry),
                  ),
                  if (hasOwnCover || hasOwnTracks)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Column(
                        children: [
                          if (hasOwnCover)
                            _KeepOption(
                              label: 'Keep my cover',
                              help:
                                  '${_coverWords(_ownCoverSize(entry))} stays. '
                                  'The link is saved either way.',
                              checked: keepCover,
                              onChanged: (on) =>
                                  setState(() => _keepCover = on),
                            ),
                          if (hasOwnTracks)
                            _KeepOption(
                              label: 'Keep my track list and ratings',
                              help: _tracksStay(entry),
                              checked: _keepTracks,
                              onChanged: (on) =>
                                  setState(() => _keepTracks = on),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            _Footer(
              warning: lostRatingsLine(moved?.lost ?? const []),
              onDecline: () {
                final repository = ref.read(libraryRepositoryProvider);
                final source = _candidate.source;
                _answer(
                  AlbumMatchAnswer.declined,
                  () => repository.applyMatches(DeclineMatch(entry.id, source)),
                );
              },
              // The ratings move to the match's tracks, so those must be here.
              onConnect: replacesTracks && !known
                  ? null
                  : () => _connect(
                      entry,
                      keepCover: !hasOwnCover || keepCover,
                      tracks: moved?.tracks,
                    ),
              onLookForAnother: () => _lookForAnother(entry),
              onStop: stopped
                  ? null
                  : () {
                      final repository = ref.read(libraryRepositoryProvider);
                      _answer(
                        AlbumMatchAnswer.stopped,
                        () => repository.applyMatches(StopSuggesting(entry.id)),
                      );
                    },
            ),
          ],
        ),
      ),
    );
  }

  CoverSize? _ownCoverSize(Entry entry) {
    final url = ref.watch(entryCoverUrlProvider(entry.id)).value;
    return url == null ? null : ref.watch(coverSizeProvider(url)).value;
  }

  static String _coverWords(CoverSize? size) =>
      size == null ? 'Your cover' : 'Your ${size.width} × ${size.height} cover';

  /// "Your 16 tracks and 1 rating stay as you entered them."
  static String _tracksStay(Entry entry) {
    final count = entry.tracks?.length ?? 0;
    final rated = _ratedOf(entry);
    if (rated > 0) {
      return 'Your ${countOf(count, 'track')} and '
          '${countOf(rated, 'rating')} stay as you entered them.';
    }
    return count == 1
        ? 'Your 1 track stays as you entered it.'
        : 'Your $count tracks stay as you entered them.';
  }

  static int _ratedOf(Entry entry) =>
      (entry.tracks ?? const []).where((t) => t.rating != null).length;

  Widget _yours(Entry entry) {
    final url = ref.watch(entryCoverUrlProvider(entry.id)).value;
    final rated = _ratedOf(entry);
    // Rated tracks alone say nothing of how many the album has.
    final facts = yearAndTracks(
      entry.year,
      entry.hasOwnTracks ? entry.tracks!.length : null,
    );
    return _AlbumColumn(
      heading: 'Your album',
      cover: CoverImage(entry: entry, width: 96, large: true),
      title: entry.title,
      artist: entry.creator ?? '',
      facts: [
        if (facts.isNotEmpty) facts,
        if (rated > 0) '$rated rated',
      ].join(' · '),
      coverLine: url == null
          ? 'No cover'
          : _sized('Your cover', _ownCoverSize(entry)),
    );
  }

  Widget _theirs(Entry entry) {
    final url = _candidate.coverUrl;
    return _AlbumColumn(
      heading: 'Online match',
      cover: CandidateCover(_candidate, width: 96, radius: 8, large: true),
      title: _candidate.title,
      artist: _candidate.artist,
      facts: yearAndTracks(_candidate.year, _candidate.trackCount),
      coverLine: url == null
          ? 'No cover'
          : _sized('Cover', ref.watch(coverSizeProvider(url)).value),
    );
  }

  /// "Cover · 600 × 600", the numbers on one line (no-break spaces).
  static String _sized(String label, CoverSize? size) =>
      size == null ? label : '$label · ${size.width} × ${size.height}';

  /// The album's tracks, each with the match's version under it where that
  /// differs; the match's own list when the album has none.
  Widget _tracks(Entry entry) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 13.5,
      height: 1.3,
      color: colors.muted,
    );
    const heading = SectionHeading('Tracks', padding: EdgeInsets.only(top: 12));
    if (_loading || _failed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          LookupNotice(
            _loading
                ? 'Loading the track list…'
                : 'Couldn’t load the track list.',
            spinner: _loading,
            onRetry: _failed ? _fill : null,
          ),
        ],
      );
    }
    final own = entry.tracks ?? const <Track>[];
    final rows = <({int? number, String title, String? online})>[];
    if (own.isEmpty) {
      for (final (i, track) in _candidate.tracks.indexed) {
        rows.add((number: i + 1, title: track.title, online: null));
      }
    } else {
      final pairs = pairWith(entry, _candidate);
      for (final (i, track) in own.indexed) {
        final theirs = switch (pairs[i]) {
          final place? => _candidate.tracks[place].title,
          null => null,
        };
        rows.add((
          number: track.n,
          title: track.title,
          online: theirs == null
              ? 'Not on the online album'
              : sameText(track.title, theirs)
              ? null
              : 'Online: $theirs',
        ));
      }
    }
    final differs = rows.any((row) => row.online != null);
    final summary = own.isEmpty
        ? 'Your album has no tracks to compare.'
        : '${matchEvidence(entry, matchedTracks(entry, _candidate))}.'
              '${differs ? ' Differences are marked in orange.' : ''}';
    final more = rows.length - AlbumMatchReviewScreen.collapsedCount;
    final shown = _expanded || more <= 0
        ? rows
        : rows.sublist(0, AlbumMatchReviewScreen.collapsedCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        const SizedBox(height: 1),
        Text(summary, style: muted),
        for (final row in shown)
          MergeSemantics(
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: colors.divider)),
              ),
              child: Row(
                children: [
                  if (row.number case final number?)
                    SizedBox(
                      width: MediaQuery.textScalerOf(context).scale(26),
                      child: Text(
                        '$number',
                        style: muted.copyWith(fontSize: 14),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.title,
                          style: theme.textTheme.bodyMedium!.copyWith(
                            fontSize: 16,
                            height: 1.2,
                          ),
                        ),
                        if (row.online case final online?) ...[
                          const SizedBox(height: 2),
                          Text(
                            online,
                            style: theme.textTheme.bodyMedium!.copyWith(
                              fontSize: 14,
                              height: 1.2,
                              fontWeight: FontWeight.w500,
                              color: colors.differs,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (more > 0)
          Semantics(
            button: true,
            child: RowInkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: EdgeInsets.only(
                  left: MediaQuery.textScalerOf(context).scale(26),
                ),
                alignment: Alignment.centerLeft,
                child: Text(
                  _expanded ? 'Show fewer' : '$more more',
                  style: muted.copyWith(fontSize: 14),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One of the two albums compared: the label, the cover, the title, the
/// artist, "1999 · 16 tracks" and the cover's size in pixels.
class _AlbumColumn extends StatelessWidget {
  const _AlbumColumn({
    required this.heading,
    required this.cover,
    required this.title,
    required this.artist,
    required this.facts,
    required this.coverLine,
  });

  final String heading;
  final Widget cover;
  final String title;
  final String artist;
  final String facts;
  final String coverLine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      height: 1.2,
      // Half a screen is narrow: "Your cover · 1400 × 1400" fits so.
      letterSpacing: 0,
      color: LibraryColors.of(context).muted,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(heading, padding: EdgeInsets.zero),
        const SizedBox(height: 11),
        cover,
        const SizedBox(height: 12),
        Text(
          title,
          style: theme.textTheme.titleMedium!.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        if (artist.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(artist, style: muted),
        ],
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(facts, style: muted),
        ],
        const SizedBox(height: 2),
        Text(coverLine, style: muted.copyWith(fontSize: 13)),
      ],
    );
  }
}

/// A box to tick, with its label and what it means under it.
class _KeepOption extends StatelessWidget {
  const _KeepOption({
    required this.label,
    required this.help,
    required this.checked,
    required this.onChanged,
  });

  final String label;
  final String help;
  final bool checked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Semantics(
        checked: checked,
        child: RowInkWell(
          onTap: () => onChanged(!checked),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  CheckBoxMark(checked: checked, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: theme.textTheme.titleMedium!.copyWith(
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          help,
                          style: theme.textTheme.bodyMedium!.copyWith(
                            fontSize: 13,
                            height: 1.25,
                            color: LibraryColors.of(context).muted,
                          ),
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
    );
  }
}

/// The pinned answers, four buttons in two rows: Not this one and Connect,
/// and under them the way to another match and the end of the suggestions
/// (the way alone, across the row, when they are stopped already). [warning] says which
/// ratings Connect would lose.
class _Footer extends StatelessWidget {
  const _Footer({
    required this.warning,
    required this.onDecline,
    required this.onConnect,
    required this.onLookForAnother,
    required this.onStop,
  });

  final String? warning;
  final VoidCallback onDecline;
  final VoidCallback? onConnect;
  final VoidCallback onLookForAnother;

  /// Null when the suggestions are stopped already.
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return Container(
      // The second row's buttons are drawn 44 dp tall in a 48 dp target: 2 of
      // the mockup's 10 dp above them and of its 30 below are theirs.
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: colors.divider)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (warning case final warning?) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                warning,
                style: theme.textTheme.bodyMedium!.copyWith(
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Not this one',
                  kind: AppButtonKind.outline,
                  onPressed: onDecline,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(label: 'Connect', onPressed: onConnect),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Look for another…',
                  kind: AppButtonKind.raised,
                  compact: true,
                  horizontalPadding: 8,
                  onPressed: onLookForAnother,
                ),
              ),
              if (onStop != null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Stop suggesting',
                    kind: AppButtonKind.raised,
                    compact: true,
                    horizontalPadding: 8,
                    onPressed: onStop,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
