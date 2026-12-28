import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/lookup/album_tracks.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/day.dart';
import '../../data/models/entry.dart';
import '../../data/models/season.dart' show seasonClock;
import '../../data/models/entry_kind.dart';
import '../../data/models/follow_kind.dart';
import '../../data/models/media_type.dart';
import '../../data/models/tag_category.dart';
import '../../data/models/track.dart';
import '../../data/upcoming/follows.dart';
import '../../data/operations/operations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/chips.dart';
import '../../widgets/labels.dart';
import '../../widgets/section_heading.dart';
import '../../widgets/segmented_control.dart';
import '../../widgets/sheet_frame.dart';
import '../plans/plan_progress.dart';
import '../settings/display_preferences.dart';
import '../settings/follow_list_screen.dart';
import '../settings/entry_view.dart';
import '../../widgets/bordered_row.dart';
import 'add_to_plan_sheet.dart';
import 'album_match_card.dart';
import 'album_match_review_screen.dart';
import 'album_track_list.dart';
import 'entry_header.dart';
import 'public_rating_line.dart';
import 'delete_entry_dialog.dart';
import 'entry_form_screen.dart';
import 'rating_sheet.dart';
import 'seasons.dart';
import 'series.dart';
import 'tracks_editor_screen.dart';

/// Opens the entry details sheet (Library › Entry details) for the entry with
/// [entryId].
Future<void> showEntryDetailsSheet(BuildContext context, String entryId) {
  return showAppSheet<void>(
    context,
    builder: (context) => EntryDetailsSheet(entryId: entryId),
  );
}

/// Entry details (Library › Entry details): cover spot, status, rating, note,
/// about, tags, plans, Edit and Delete. A show (or anime series) lists its
/// seasons; with more than one the status they give is a row (Show & seasons ›
/// Show with seasons (Haunted Hotel)), and with one the Status row holds
/// Season 1's pill, which is the show's status (Show & seasons › One season
/// (Carrie)). An entry in a series gets a Series section after Rating
/// (Library › Movie in a series); another part opened from it takes the
/// sheet over, scrolled back to the top. An album also gets its track list
/// with track ratings (Music › Album with track ratings), and one without a
/// `source` its possible online match over Status (Entry › Details: album,
/// possible match) or "Not linked online." Watches the
/// library, so a change made here or in the edit form shows at once. Status
/// and rating apply immediately.
class EntryDetailsSheet extends ConsumerStatefulWidget {
  const EntryDetailsSheet({super.key, required this.entryId});

  final String entryId;

  @override
  ConsumerState<EntryDetailsSheet> createState() => _EntryDetailsSheetState();
}

class _EntryDetailsSheetState extends ConsumerState<EntryDetailsSheet> {
  late String entryId = widget.entryId;
  final _scroll = ScrollController();

  /// The show whose listed seasons' episodes were preloaded (owner's
  /// request, 2026-11-03: a season opened from here shows its names at
  /// once), so it happens once per show shown.
  String? _preloadedFor;

  void _preloadSeasons(Entry entry) {
    if (_preloadedFor == entry.id || !entry.usesSeasons) return;
    final seasons = SeasonsSection.shown(entry);
    if (seasons.isEmpty) return;
    _preloadedFor = entry.id;
    unawaited(
      ref.read(episodeServiceProvider).preload(entry, [
        for (final s in seasons) s.season,
      ]),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The album whose suggestion was answered "Not this one" here: a later
  /// look may find another match, but not before the details are opened
  /// again, so the card that went away is not replaced under the finger.
  String? _declinedFor;

  /// "Find online match…" is looking.
  bool _finding = false;

  void _answered(Entry album, AlbumMatchAnswer? answer) {
    if (answer == AlbumMatchAnswer.declined && mounted) {
      setState(() => _declinedFor = album.id);
    }
  }

  Future<void> _findMatch(Entry album) async {
    setState(() => _finding = true);
    try {
      _answered(album, await findOnlineMatch(context, ref, album));
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  /// Under the header of an album without a `source`: the match Libri
  /// suggests, or the line that says it is not linked. The cover above stays
  /// the album's own.
  Widget _onlineMatch(Entry album) {
    final found = _declinedFor == album.id
        ? null
        : ref.watch(albumSuggestionProvider(album.id)).value;
    if (found == null) {
      // Its link is a 48 dp target: that alone keeps the mockup's distance to
      // the header and to Status.
      return NotLinkedLine(onFind: _finding ? null : () => _findMatch(album));
    }
    final repository = ref.read(libraryRepositoryProvider);
    return Padding(
      padding: const EdgeInsets.only(top: 13, bottom: 14),
      child: AlbumMatchCard(
        album: album,
        match: found,
        onReview: () async => _answered(
          album,
          await openAlbumMatchReview(
            context,
            entryId: album.id,
            candidate: found.candidate,
          ),
        ),
        onDecline: () {
          setState(() => _declinedFor = album.id);
          repository.applyMatches(
            DeclineMatch(
              album.id,
              found.candidate.source,
              date: dayOf(seasonClock()),
            ),
          );
        },
        onStop: () => repository.applyMatches(
          StopSuggesting(album.id, date: dayOf(seasonClock())),
        ),
      ),
    );
  }

  /// Another part of the series: the sheet shows it, from the top.
  void _openPart(String id) {
    if (id == entryId) return;
    setState(() => entryId = id);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final libraryAsync = ref.watch(libraryProvider);
    // The sheet may be the first to watch the library; wait for it.
    if (!libraryAsync.hasValue) return const SizedBox(height: 120);
    final library = libraryAsync.value!;
    final entry = library.entryById(entryId);
    if (entry == null) {
      // Gone, e.g. deleted from somewhere else. Nothing to show. Only a
      // sheet still on top closes itself: one already on its way out must
      // not pop the screen under it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      });
      return const SizedBox(height: 120);
    }
    _preloadSeasons(entry);
    final repository = ref.read(libraryRepositoryProvider);
    final plans = library.plans
        .where((p) => p.itemFor(entry.id) != null)
        .toList();
    final showCover =
        ref.watch(displayPreferencesProvider).viewForEntry(entry) !=
        EntryView.text;
    final isAlbum = entry.kind == EntryKind.album;
    // Asked for when the sheet opens and never waited for: no line until
    // there is a rating, and none at all for music.
    final publicRating = entry.type == MediaType.music
        ? null
        : ref.watch(publicRatingProvider(entry.id)).value;
    final ratingLabelText = Text(
      isAlbum ? 'Album rating' : 'Rating',
      style: theme.textTheme.bodyMedium!.copyWith(
        fontSize: 15,
        color: colors.muted,
      ),
    );

    Future<void> pickRating() async {
      final choice = await showRatingSheet(
        context,
        title: entry.title,
        current: entry.rating,
      );
      if (choice != null && choice.rating != entry.rating) {
        await repository.apply(SetRating(entry.id, choice.rating));
      }
    }

    Future<void> rateTrack(AlbumTrack track) async {
      final choice = await showRatingSheet(
        context,
        title: track.title,
        current: track.rating,
      );
      if (choice == null || choice.rating == track.rating) return;
      final rating = choice.rating;
      await repository.apply(
        rating == null
            ? ClearTrackRating(
                entry.id,
                trackId: track.id,
                title: track.storedTitle,
                place: track.place,
              )
            : RateTrack(
                entry.id,
                Track(title: track.storedTitle, id: track.id, rating: rating),
                place: track.place,
              ),
      );
    }

    Future<void> delete() async {
      await confirmDeleteEntry(
        context,
        ref,
        entry: entry,
        plans: plans,
        // Close first: the repository publishes the change before its
        // apply completes, and the sheet would close itself on seeing the
        // entry gone, so a pop after the await would pop the screen
        // underneath.
        beforeDelete: () => Navigator.of(context).pop(),
      );
    }

    return SheetFrame(
      scrollable: true,
      controller: _scroll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EntryHeader(
            entry: entry,
            showCover: showCover,
            movieDates: ref.watch(movieDatesProvider).value?[entry.source],
            releaseDates:
                (ref.watch(appSettingsProvider).value ?? AppSettings.defaults)
                    .releaseDates,
          ),
          if (entry.isUnlinkedAlbum)
            _onlineMatch(entry)
          else
            const SizedBox(height: 13),
          if (entry.hasSeasonList)
            // The seasons set the status (Show & seasons › Show with seasons
            // (Haunted Hotel)): a row, then Rating.
            ShowStatusRow(status: entry.status)
          else if (entry.seasons?.length == 1)
            // One season: its pill is the show's status (Show & seasons › One
            // season (Carrie)).
            SingleSeasonStatusRow(show: entry)
          else ...[
            const SectionHeading('Status', padding: EdgeInsets.zero),
            const SizedBox(height: 6),
            StatusSegmentedControl(
              selected: entry.status,
              type: entry.type,
              style: SegmentedStyle.accent,
              inset: true,
              onChanged: (status) {
                if (status != null && status != entry.status) {
                  repository.apply(SetStatus(entry.id, status));
                }
              },
            ),
            const SizedBox(height: 13),
          ],
          BorderedRow(
            onTap: pickRating,
            semanticsLabel: publicRating == null
                ? 'Rating, ${ratingLabel(entry.rating)}'
                : 'Rating, ${ratingLabel(entry.rating)}. '
                      '${publicRating.semanticsLabel}',
            // Two lines with the public rating (Entry › Details: movie).
            minHeight: publicRating == null ? 48 : 64,
            leading: publicRating == null
                ? ratingLabelText
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ratingLabelText,
                      const SizedBox(height: 4),
                      PublicRatingLine(publicRating),
                    ],
                  ),
            trailing: Text(
              ratingLabel(entry.rating),
              style: theme.textTheme.titleMedium!.copyWith(fontSize: 15),
            ),
          ),
          if (entry.seasons?.isNotEmpty ?? false) ...[
            const SizedBox(height: 13),
            SeasonsSection(show: entry),
          ],
          if (entry.series != null && entry.canHaveSeries) ...[
            const SizedBox(height: 13),
            SeriesSection(entry: entry, onOpen: _openPart),
          ],
          if (isAlbum) ...[
            const SizedBox(height: 13),
            AlbumTrackList(
              // Another part of a series opens in the same sheet.
              key: ValueKey(entry.id),
              album: entry,
              trackList: ref.watch(trackListProvider(entry.id)),
              onRate: rateTrack,
              onRetry: () => ref.invalidate(trackListProvider(entry.id)),
              onEdit: () => openTracksEditor(context, entry),
            ),
          ],
          if (entry.note.isNotEmpty) ...[
            const SizedBox(height: 13),
            const SectionHeading('Note', padding: EdgeInsets.zero),
            const SizedBox(height: 6),
            Text(entry.note, style: theme.textTheme.bodyMedium),
          ],
          if (entry.description.isNotEmpty) ...[
            const SizedBox(height: 13),
            const SectionHeading('About', padding: EdgeInsets.zero),
            const SizedBox(height: 6),
            Text(
              entry.description,
              style: theme.textTheme.bodyMedium!.copyWith(
                fontSize: 14.5,
                color: colors.soft,
              ),
            ),
          ],
          if (entry.tags.isNotEmpty) ...[
            const SizedBox(height: 13),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // A tag in more than one category says which it has here:
                // "#clint-eastwood · Director, Actor". A creator's tag
                // (Authors, Directors, Studios, Actors) carries whether the
                // creator is followed for new releases, and a tap on that
                // mark toggles it (Settings › Upcoming releases).
                for (final tag in entry.tags)
                  if (_followOf(ref, entry, tag) case final follow?)
                    FollowTagChip(
                      tag: tag,
                      follow: follow,
                      detail: library.isMultiCategory(tag)
                          ? library
                                .categoriesOn(entry, tag)
                                .map((c) => c.roleLabel)
                                .join(', ')
                          : null,
                      onToggle: () => unawaited(
                        ref
                            .read(libraryRepositoryProvider)
                            .applySettings(
                              SetFollow(
                                follow.kind,
                                follow.id,
                                name: follow.name,
                                on: !follow.followed,
                                defaultOn: follow.defaultOn,
                              ),
                            ),
                      ),
                    )
                  else
                    TagChip(
                      tag,
                      mutedDetail: true,
                      detail: library.isMultiCategory(tag)
                          ? library
                                .categoriesOn(entry, tag)
                                .map((c) => c.roleLabel)
                                .join(', ')
                          : null,
                    ),
              ],
            ),
          ],
          const SizedBox(height: 13),
          BorderedRow(
            onTap: () => showAddToPlanSheet(context, entry.id),
            semanticsLabel: 'Add to plan',
            minHeight: 52,
            leading: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  plans.isEmpty ? 'Plans' : 'In plans',
                  style: theme.textTheme.bodySmall!.copyWith(
                    fontSize: 13,
                    fontStyle: FontStyle.normal,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  plans.isEmpty
                      ? 'Not in any plan'
                      : plans.map(planTitle).join(', '),
                  style: theme.textTheme.titleMedium!.copyWith(fontSize: 15),
                ),
              ],
            ),
            trailing: Text(
              'Add to plan',
              style: theme.textTheme.labelMedium!.copyWith(
                color: AccentColors.of(context).link,
              ),
            ),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Edit',
                  kind: AppButtonKind.soft,
                  onPressed: () => openEditEntryForm(context, entry),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  label: 'Delete',
                  kind: AppButtonKind.softDestructive,
                  onPressed: delete,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The follow a creator's tag stands for on [entry]: the first of the tag's
/// categories on the entry that is a creator kind (Authors, Directors,
/// Studios, Actors), when the library follows it. Null for any other tag.
Follow? _followOf(WidgetRef ref, Entry entry, String tag) {
  final library = ref.watch(libraryProvider).value;
  if (library == null) return null;
  final follows = ref.watch(followsProvider);
  for (final category in library.categoriesOn(entry, tag)) {
    final kind = switch (category) {
      TagCategory.authors => FollowKind.authors,
      TagCategory.directors => FollowKind.directors,
      TagCategory.studios => FollowKind.studios,
      TagCategory.actors => FollowKind.actors,
      _ => null,
    };
    if (kind == null) continue;
    final follow = follows.find(kind, tag);
    if (follow != null) return follow;
  }
  return null;
}
