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
import '../../data/images/artwork_providers.dart';
import '../../data/models/day.dart';
import '../../data/models/entry.dart';
import '../../data/models/season.dart';
import '../../data/models/track.dart';
import '../../data/operations/operations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/answer_footer.dart';
import '../../widgets/compared_columns.dart';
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
  String? replaces,
}) => Navigator.of(context, rootNavigator: true).push<AlbumMatchAnswer>(
  MaterialPageRoute(
    builder: (_) => AlbumMatchReviewScreen(
      entryId: entryId,
      candidate: candidate,
      replaces: replaces,
    ),
  ),
);

/// "Find a new match…" on an album whose link is dead (Settings › Library
/// data › Broken link): the lookup, and the Review screen on what is picked
/// there. Connect then replaces the dead link.
Future<AlbumMatchAnswer?> findReplacementAlbum(
  BuildContext context,
  Entry album,
) async {
  final candidate = await _pickAlbum(context, album);
  if (candidate == null || !context.mounted) return null;
  return openAlbumMatchReview(
    context,
    entryId: album.id,
    candidate: candidate,
    replaces: album.source,
  );
}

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
    this.replaces,
    this.header,
    this.onSkip,
  });

  final String entryId;
  final AlbumCandidate candidate;

  /// The dead link Connect replaces; null for an album without a link.
  final String? replaces;

  /// The header in place of the screen's own, and what Skip does in place
  /// of Stop suggesting: one of the rows of Settings › Library data ›
  /// Suggestions, which moves on by itself after an answer.
  final Widget? header;
  final VoidCallback? onSkip;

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
    if (widget.onSkip == null) Navigator.of(context).pop(answer);
    unawaited(apply());
  }

  void _connect(Entry album, {required bool keepCover, List<Track>? tracks}) {
    final repository = ref.read(libraryRepositoryProvider);
    final lists = ref.read(trackListServiceProvider);
    final candidate = _candidate;
    final artwork = ref.read(artworkResolverProvider);
    _answer(AlbumMatchAnswer.connected, () async {
      if (widget.replaces != null) artwork.forget(album.id);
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
          replaces: widget.replaces,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final entry = ref.watch(libraryProvider).value?.entryById(widget.entryId);
    final there = widget.replaces == null
        ? entry?.isUnlinkedAlbum ?? false
        : entry?.source == widget.replaces;
    if (entry == null || !there) {
      // Deleted or connected from somewhere else meanwhile.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Library data's own list closes, or goes on, by itself.
        if (_answered || widget.onSkip != null || !context.mounted) return;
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
                  widget.header ??
                      PageHeader(
                        title: 'Is this the same album?',
                        onBack: () => Navigator.maybePop(context),
                      ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: ComparedColumns([_yours(entry), _theirs(entry)]),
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
            AnswerFooter(
              warning: lostRatingsLine(moved?.lost ?? const []),
              second: AnswerButton('Not this one', () {
                if (widget.replaces != null) {
                  // The album has a link, dead as it is: nothing is suggested
                  // for it, so there is nothing to decline.
                  Navigator.of(context).pop();
                  return;
                }
                final repository = ref.read(libraryRepositoryProvider);
                final source = _candidate.source;
                _answer(
                  AlbumMatchAnswer.declined,
                  () => repository.applyMatches(
                    DeclineMatch(entry.id, source, date: dayOf(seasonClock())),
                  ),
                );
              }),
              main: AnswerButton(
                'Connect',
                // The ratings move to the match's tracks, so those must be
                // here.
                replacesTracks && !known
                    ? null
                    : () => _connect(
                        entry,
                        keepCover: !hasOwnCover || keepCover,
                        tracks: moved?.tracks,
                      ),
              ),
              quiet: [
                AnswerButton('Look for another…', () => _lookForAnother(entry)),
                if (widget.onSkip case final onSkip?)
                  AnswerButton('Skip', onSkip)
                else if (!stopped && widget.replaces == null)
                  AnswerButton('Stop suggesting', () {
                    final repository = ref.read(libraryRepositoryProvider);
                    _answer(
                      AlbumMatchAnswer.stopped,
                      () => repository.applyMatches(
                        StopSuggesting(entry.id, date: dayOf(seasonClock())),
                      ),
                    );
                  }),
              ],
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

  ComparedColumn _yours(Entry entry) {
    final url = ref.watch(entryCoverUrlProvider(entry.id)).value;
    final rated = _ratedOf(entry);
    // Rated tracks alone say nothing of how many the album has.
    final facts = yearAndTracks(
      entry.year,
      entry.hasOwnTracks ? entry.tracks!.length : null,
    );
    return _column(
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

  ComparedColumn _theirs(Entry entry) {
    final url = _candidate.coverUrl;
    return _column(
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

  static ComparedColumn _column({
    required String heading,
    required Widget cover,
    required String title,
    required String artist,
    required String facts,
    required String coverLine,
  }) => ComparedColumn(
    heading: heading,
    cover: cover,
    title: [(text: title, differs: false)],
    lines: [
      for (final line in [artist, facts])
        if (line.isNotEmpty) [(text: line, differs: false)],
    ],
    footnote: coverLine,
  );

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
    final rows =
        <({int? number, String title, String? online, String? length})>[];
    if (own.isEmpty) {
      for (final (i, track) in _candidate.tracks.indexed) {
        rows.add((
          number: i + 1,
          title: track.title,
          online: null,
          length: null,
        ));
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
          length: track.length,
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
                  // Known for a track list made by hand.
                  if (row.length case final length?) ...[
                    const SizedBox(width: 12),
                    Text(length, style: muted.copyWith(fontSize: 14)),
                  ],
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
