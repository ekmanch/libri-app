import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/covers/cover_files.dart';
import '../../data/images/cover_size.dart';
import '../../data/library_providers.dart';
import '../../data/discs.dart';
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

  /// How many tracks show before "N more" is tapped: of an album on one disc,
  /// of a disc of several, and of a disc only one side has.
  static const collapsedCount = 4;
  static const collapsedOnDisc = 2;
  static const collapsedOnly = 1;

  @override
  ConsumerState<AlbumMatchReviewScreen> createState() =>
      _AlbumMatchReviewScreenState();
}

class _AlbumMatchReviewScreenState
    extends ConsumerState<AlbumMatchReviewScreen> {
  late AlbumCandidate _candidate = widget.candidate;
  bool _loading = false;
  bool _failed = false;

  /// The parts of the track list that show all their tracks, by their place.
  final _expanded = <int>{};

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
      _expanded.clear();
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

  /// "Your 16 tracks and 1 rating stay as you entered them.", and "Disc 2
  /// isn’t added." for the discs only the match has.
  String _tracksStay(Entry entry) {
    final count = entry.tracks?.length ?? 0;
    final rated = _ratedOf(entry);
    final String stay;
    if (rated > 0) {
      stay =
          'Your ${countOf(count, 'track')} and '
          '${countOf(rated, 'rating')} stay as you entered them.';
    } else {
      stay = count == 1
          ? 'Your 1 track stays as you entered it.'
          : 'Your $count tracks stay as you entered them.';
    }
    final extra = _loading || _failed || _candidate.tracks.isEmpty
        ? const <int>[]
        : fitAlbum(entry, _candidate).extra;
    if (extra.isEmpty) return stay;
    return '$stay ${discsNamed(extra)} '
        '${extra.length == 1 ? 'isn’t' : 'aren’t'} added.';
  }

  static int _ratedOf(Entry entry) =>
      (entry.tracks ?? const []).where((t) => t.rating != null).length;

  /// How many discs the album has, when its whole list is known.
  static int? _discsOf(Entry entry) => entry.hasOwnTracks
      ? discCount(entry.tracks!.map((track) => track.disc))
      : null;

  /// Whether either side is on several discs: both then say how many.
  bool _onDiscs(Entry entry) =>
      _candidate.discs > 1 || (_discsOf(entry) ?? 1) > 1;

  /// The lines under a title: the artist and "1999 · 16 tracks", or, with
  /// discs, "Lady Gaga · 2009" and "2 discs · 22 tracks".
  static List<({String text, bool differs})> _factLines({
    required String artist,
    required int? year,
    required int? tracks,
    required int? discs,
    String? rated,
    bool differs = false,
  }) => [
    for (final (parts, orange) in [
      if (discs == null) ...[
        ([artist], false),
        ([yearAndTracks(year, tracks), rated], false),
      ] else ...[
        ([artist, if (year != null) '$year'], false),
        ([discsText(discs), if (tracks != null) tracksText(tracks)], differs),
      ],
    ])
      if (parts.nonNulls.where((part) => part.isNotEmpty).join(' · ')
          case final line when line.isNotEmpty)
        (text: line, differs: orange),
  ];

  ComparedColumn _yours(Entry entry) {
    final url = ref.watch(entryCoverUrlProvider(entry.id)).value;
    final rated = _ratedOf(entry);
    return _column(
      heading: 'Your album',
      cover: CoverImage(entry: entry, width: 96, large: true),
      title: entry.title,
      lines: _factLines(
        artist: entry.creator ?? '',
        year: entry.year,
        // Rated tracks alone say nothing of how many the album has.
        tracks: entry.hasOwnTracks ? entry.tracks!.length : null,
        discs: _onDiscs(entry) ? _discsOf(entry) : null,
        rated: rated > 0 ? '$rated rated' : null,
      ),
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
      lines: _factLines(
        artist: _candidate.artist,
        year: _candidate.year,
        tracks: _candidate.trackCount,
        discs: _onDiscs(entry) ? _candidate.discs : null,
        differs: entry.hasOwnTracks && _discsOf(entry) != _candidate.discs,
      ),
      coverLine: url == null
          ? 'No cover'
          : _sized('Cover', ref.watch(coverSizeProvider(url)).value),
    );
  }

  static ComparedColumn _column({
    required String heading,
    required Widget cover,
    required String title,
    required List<({String text, bool differs})> lines,
    required String coverLine,
  }) => ComparedColumn(
    heading: heading,
    cover: cover,
    title: [(text: title, differs: false)],
    lines: [
      for (final line in lines) [line],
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
    final fit = own.isEmpty ? null : fitAlbum(entry, _candidate);
    final parts = _parts(own, fit, entry.hasOwnTracks ? entry.discNames : null);
    final differs = parts.any(
      (part) => part.only == null && part.rows.any((row) => row.online != null),
    );
    final said = <String>[];
    if (fit == null) {
      said.add('Your album has no tracks to compare.');
    } else if (!fit.byDisc) {
      said.add('${matchEvidence(entry, fit.matched)}.');
      if (differs) said.add('Differences are marked in orange.');
    } else {
      final (said: lines, :extra) = discEvidence(
        own.map((track) => track.disc),
        fit,
        'the online album',
      );
      said.addAll(lines);
      final missing = parts.any((part) => part.only != null && !part.online);
      if (extra != null) {
        said.add(
          differs || missing
              ? '$extra. Differences are marked in orange.'
              : '$extra, marked in orange.',
        );
      } else if (differs || missing) {
        said.add('Differences are marked in orange.');
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        const SizedBox(height: 1),
        Text(said.join(' '), style: muted),
        for (final (at, part) in parts.indexed) ..._part(at, part, muted),
      ],
    );
  }

  /// The list in the parts it is shown in: one, or one per disc of the album
  /// and then each disc only the match has.
  List<_Part> _parts(List<Track> own, TrackFit? fit, DiscNames? names) {
    final online = _candidate.tracks;
    List<_Row> theirs(List<int> places) => [
      for (final (i, at) in places.indexed)
        (
          number: i + 1,
          title: online[at].title,
          online: null,
          length: online[at].length,
        ),
    ];
    final onlineDiscs = splitDiscs(online.map((track) => track.disc));
    if (fit == null) {
      if (onlineDiscs.length > 1) {
        return [
          for (final (disc, places) in onlineDiscs)
            _Part(discTitle(disc), theirs(places)),
        ];
      }
      return [
        _Part(null, [
          for (final (i, track) in online.indexed)
            (number: i + 1, title: track.title, online: null, length: null),
        ]),
      ];
    }
    _Row mine(int at) {
      final track = own[at];
      final their = switch (fit.places[at]) {
        final place? => online[place].title,
        null => null,
      };
      return (
        number: track.n,
        title: track.title,
        online: their == null
            ? 'Not on the online album'
            : sameText(track.title, their)
            ? null
            : 'Online: $their',
        length: track.length,
      );
    }

    final discs = splitDiscs(own.map((track) => track.disc));
    if (!fit.byDisc && discs.length < 2) {
      return [
        _Part(null, [for (var at = 0; at < own.length; at++) mine(at)]),
      ];
    }
    final missing = {
      for (final pair in fit.discs)
        if (pair.their == null) pair.own,
    };
    return [
      for (final (disc, places) in discs)
        _Part(discTitle(disc, names?[disc]), [
          for (final at in places) mine(at),
        ], only: missing.contains(disc) ? 'Only in your album' : null),
      for (final (disc, places) in onlineDiscs)
        if (fit.extra.contains(disc))
          _Part(
            discTitle(disc),
            theirs(places),
            only: 'Only in the online album',
            online: true,
          ),
    ];
  }

  /// A part's heading, its first tracks and the row that shows the others.
  Iterable<Widget> _part(int at, _Part part, TextStyle muted) sync* {
    final title = part.title;
    if (title != null) yield _DiscHead(title, part);
    final count = title == null
        ? AlbumMatchReviewScreen.collapsedCount
        : part.only == null
        ? AlbumMatchReviewScreen.collapsedOnDisc
        : AlbumMatchReviewScreen.collapsedOnly;
    final more = part.rows.length - count;
    // On a disc one more is shown rather than counted.
    final folds = more > (title == null ? 0 : 1);
    final open = _expanded.contains(at);
    for (final row in folds && !open ? part.rows.take(count) : part.rows) {
      yield _ReviewRow(row, differs: part.only != null, onDisc: title != null);
    }
    if (!folds) return;
    final String label;
    if (open) {
      label = 'Show fewer';
    } else if (title == null) {
      label = '$more more';
    } else {
      final matching =
          part.only == null &&
          part.rows.skip(count).every((row) => row.online == null);
      label = matching ? '… $more more, all matching' : '… $more more';
    }
    yield Semantics(
      button: true,
      child: RowInkWell(
        onTap: () => setState(() {
          if (!_expanded.remove(at)) _expanded.add(at);
        }),
        child: Container(
          constraints: BoxConstraints(minHeight: title == null ? 48 : 40),
          padding: EdgeInsets.only(
            left: MediaQuery.textScalerOf(context)
                .scale(title == null ? 26 : 34),
          ),
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            style: muted.copyWith(
              fontSize: 14,
              color: part.only == null
                  ? null
                  : LibraryColors.of(context).differs,
            ),
          ),
        ),
      ),
    );
  }
}

/// A track of the Review screen's list; [online] is what the match has for it
/// where that differs.
typedef _Row = ({int? number, String title, String? online, String? length});

/// A part of the list: the whole of it without a [title], or a disc.
class _Part {
  const _Part(this.title, this.rows, {this.only, this.online = false});

  final String? title;
  final List<_Row> rows;

  /// Which side alone has the disc, and whether that is the match.
  final String? only;
  final bool online;
}

/// "Disc 1" with "8 tracks · 34:13" at its end; a disc only one side has is
/// orange and says which.
class _DiscHead extends StatelessWidget {
  const _DiscHead(this.title, this.part);

  final String title;
  final _Part part;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final only = part.only;
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 13.5,
      height: 1.2,
      color: only == null ? colors.muted : colors.differs,
    );
    return MergeSemantics(
      child: Semantics(
        header: true,
        child: Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.divider)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium!.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: only == null ? null : colors.differs,
                      ),
                    ),
                    if (only != null) ...[
                      const SizedBox(height: 2),
                      Text(only, style: muted.copyWith(fontSize: 13)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                tracksAndTotal(part.rows.map((row) => row.length)),
                style: muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A track with the match's version under it where that differs; all orange
/// ([differs]) on a disc only one side has.
class _ReviewRow extends StatelessWidget {
  const _ReviewRow(this.row, {required this.differs, required this.onDisc});

  final _Row row;
  final bool differs;
  final bool onDisc;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final orange = differs ? colors.differs : null;
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      height: 1.3,
      color: orange ?? colors.muted,
    );
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          // On a disc only the discs are set apart.
          border: onDisc
              ? null
              : Border(bottom: BorderSide(color: colors.divider)),
        ),
        child: Row(
          children: [
            if (row.number case final number?)
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(onDisc ? 34 : 26),
                child: Text('$number', style: muted),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.title,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      fontSize: onDisc ? 15.5 : 16,
                      height: 1.2,
                      color: orange,
                    ),
                  ),
                  // The disc's heading says it for all of them.
                  if (row.online case final online? when !differs) ...[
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
            // Known for a track list made by hand, and for the match's own.
            if (row.length case final length?) ...[
              const SizedBox(width: 12),
              Text(length, style: muted),
            ],
          ],
        ),
      ),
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
