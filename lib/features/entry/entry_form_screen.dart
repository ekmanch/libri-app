import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/covers/cover_files.dart';
import '../../data/images/anime_cover_default.dart';
import '../../data/images/artwork_providers.dart';
import '../../data/library_providers.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/book_format.dart';
import '../../data/lookup/lookup_match.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/lookup/platform_release.dart';
import '../../data/lookup/season_split_service.dart';
import '../../data/lookup/text_clean.dart' show sameTitle, seriesDisplayName;
import '../../data/models/entry.dart';
import '../../data/models/entry_id.dart';
import '../../data/models/entry_status.dart';
import '../../data/models/library.dart';
import '../../data/models/library_spellings.dart';
import '../../data/models/media_type.dart';
import '../../data/models/entry_kind.dart';
import '../../data/models/platform_names.dart';
import '../../data/models/released.dart';
import '../../data/models/season.dart';
import '../../data/models/season_split.dart';
import '../../data/models/series.dart';
import '../../data/models/tag_category.dart';
import '../../data/operations/operations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chip_grid.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/chips.dart';
import '../../widgets/cover_placeholder.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/labels.dart';
import '../../widgets/page_header.dart';
import '../../widgets/segmented_control.dart';
import '../../widgets/touch_target.dart';
import 'cover_picker_sheet.dart';
import 'new_entry_screen.dart';
import 'released_sheet.dart';
import 'season_screen.dart';
import 'seasons.dart';
import 'split_sheet.dart';
import 'rating_sheet.dart';
import 'replace_dialogs.dart';
import 'similar_tags.dart';
import 'tag_dialogs.dart';
import 'tag_picker_sheet.dart';
import 'creator_tags.dart';

/// Opens the form (Add / edit entry) for a new entry, prefilled from a lookup
/// [match] or just a [type] and [title]. Resolves with the saved entry, or
/// null.
Future<Entry?> openNewEntryForm(
  BuildContext context, {
  MediaType? type,
  String? title,
  EntryKind? kind,
  LookupMatch? match,
  List<String> tags = const [],
}) {
  return Navigator.of(context, rootNavigator: true).push<Entry>(
    MaterialPageRoute(
      builder: (_) => EntryFormScreen.create(
        type: type,
        title: title,
        kind: kind,
        match: match,
        tags: tags,
      ),
    ),
  );
}

/// Opens the form (Add / edit entry) to edit [entry]. Resolves with the saved
/// entry, or null when the user went back.
///
/// With a [match] the form starts as if it had been picked with "Look up
/// again" ("Find a new match…" in Settings › Library data › Broken link);
/// [reviewSplit] opens the season split over it as soon as the splits are
/// known (Relinked automatically › Review season split).
Future<Entry?> openEditEntryForm(
  BuildContext context,
  Entry entry, {
  LookupMatch? match,
  bool reviewSplit = false,
}) {
  return Navigator.of(context, rootNavigator: true).push<Entry>(
    MaterialPageRoute(
      builder: (_) =>
          EntryFormScreen.edit(entry, match: match, reviewSplit: reviewSplit),
    ),
  );
}

/// A tag the lookup matched, with the role it is for (null for a genre).
typedef _Suggestion = ({String tag, TagCategory? category});

/// The add / edit entry form. Saving applies [AddEntry] or [UpdateEntry],
/// preceded by an [AddTag] for every tag created in the tag picker, and pops
/// with the saved entry. Saving an album whose songs are saved, or a song whose
/// album is, asks first (Add / edit entry › Saving an album: songs already
/// saved; Saving a song: album already saved). A show, and an anime marked a
/// series, has seasons instead of a date (Add / edit entry › Edit a show);
/// movies, books, games and anime movies have Series and Number fields.
class EntryFormScreen extends ConsumerStatefulWidget {
  const EntryFormScreen.edit(
    Entry this.entry, {
    super.key,
    this.match,
    this.reviewSplit = false,
  }) : type = null,
       title = null,
       kind = null,
       tags = const [];

  const EntryFormScreen.create({
    super.key,
    this.type,
    this.title,
    this.kind,
    this.match,
    this.tags = const [],
  }) : entry = null,
       reviewSplit = false;

  final Entry? entry;
  final MediaType? type;
  final String? title;

  /// Album or song for a new music entry filled in by hand: what the
  /// lookup's Albums | Songs switch was on. A [match] says it itself.
  final EntryKind? kind;
  final LookupMatch? match;

  /// Whether the season split opens over the form by itself.
  final bool reviewSplit;

  /// Tags a new entry starts with, e.g. a plan's tags from its pool (Plans ›
  /// All Halloween: add, edit, remove).
  final List<String> tags;

  bool get isEditing => entry != null;

  @override
  ConsumerState<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends ConsumerState<EntryFormScreen> {
  late final TextEditingController _title;
  late final TextEditingController _creator;

  /// The creator's tag is suggested once the field is left, not while a
  /// name is half typed.
  final _creatorFocus = FocusNode();
  late final TextEditingController _note;
  late final TextEditingController _otherPlatform;
  late final TextEditingController _album;
  late MediaType _type;

  /// Album or song for music; series or movie for anime, null while not
  /// known (an anime from before kinds, until picked).
  late EntryKind? _kind;
  late Released? _released;

  /// The date is an Apple Books ebook's year, with no Open Library year to
  /// go by (Add / edit entry › Book: year from the ebook edition). Held
  /// here only, never saved; cleared once the owner touches the date.
  bool _releasedFromEbook = false;

  /// Whether [_released] is the lookup's date and not one the owner picked:
  /// only then does a game's date follow its platforms ([_dateByPlatforms]).
  bool _releasedFromLookup = false;

  /// The default platform from Settings, once read ([_readDefaultPlatform]).
  String? _defaultPlatform;
  late EntryStatus _status;
  late int? _rating;
  late List<String> _tags;

  /// Tags to create when the entry is saved, with their categories.
  final Map<String, List<TagCategory>> _newTags = {};

  /// Existing tags whose categories change when the entry is saved (a long
  /// press or "+ Add to Actors" in the picker, or a lookup that found a
  /// tag under another category), with their new categories.
  final Map<String, List<TagCategory>> _recategorized = {};

  /// For each tag in more than one category, the categories it is picked
  /// in on this entry (Add / edit entry › Tag in two categories: entry
  /// form); a tag missing here is picked in all of them.
  late Map<String, List<TagCategory>> _tagCategories;

  /// Tags the lookup suggested that are not in the library, in order.
  /// Matches to existing tags were put straight into [_tags].
  List<String> _suggestedNew = const [];

  /// Existing tags the lookup matched, each with the category it is for
  /// (null for a genre the library has in one category, which goes on as
  /// it is); they start selected and come back as suggestions when
  /// removed. A person the library has only under another people category
  /// is offered with the new role instead of going on at once.
  List<_Suggestion> _suggestedExisting = const [];

  /// The category a new suggestion starts in when it is not the type's
  /// default: Directors for the director, Actors for the cast.
  final Map<String, TagCategory> _suggestedCategories = {};
  bool _suggestionsPrepared = false;

  /// The platform chips: from the lookup, the entry and the library, plus
  /// any typed under "Other…", in that order.
  final List<String> _platformOptions = [];
  final Set<String> _platformsOn = {};
  bool _otherPlatformOpen = false;
  late Set<BookFormat> _formats;

  /// A book's page count, digits only; empty when unknown.
  late final TextEditingController _pages;

  /// The series the entry is in and its number, for the types that can be
  /// (Library › Movie in a series); empty when none.
  late final TextEditingController _seriesName;
  late final TextEditingController _seriesNumber;
  late bool _seasonalOnly;
  late String _description;

  /// A show's seasons: the entry's, else the match's listable ones.
  late List<Season> _seasons;

  /// The lookup id, from the match or the entry. Cleared when the type
  /// changes, since the id would point at the wrong thing.
  String? _source;

  /// An anime's TMDB show (`Entry.tmdb`): the entry's, or a pick's, or
  /// the id typed in the TMDB show field (an anime series only).
  String? _tmdb;
  late final TextEditingController _tmdbId;
  final _tmdbFocus = FocusNode();

  /// The splits the sources offer for a show's seasons (Add / edit entry ›
  /// Split into: pick a split), loaded when the form opens for a show or
  /// an anime series with a lookup id; null until known.
  List<SeasonSplit>? _splits;

  /// The key the splits were loaded for, so a changed TMDB show loads
  /// them again.
  String? _splitsKey;

  /// The split the seasons are in (`Entry.seasonsFrom`): null for seasons
  /// set by hand, or not known yet.
  String? _seasonsFrom;

  /// True while the seasons came from a lookup in this form (a new entry's
  /// match, "Look up again") and no split was picked: the split Libri
  /// picks on its own is applied when the splits arrive.
  bool _splitAuto = false;

  /// The match the form was filled from: the one it opened with, or one
  /// picked with "Look up again". While there is none the form offers to
  /// look the entry up.
  LookupMatch? _match;
  bool _saving = false;

  /// The lookup id of another match whose cover the entry shows (Add / edit
  /// entry › Cover from another match), or null for the match's own.
  /// Cleared with the source when the type changes. Or one of your own
  /// files, "repo:…" (Add / edit entry › Pick a cover: with your own
  /// cover), which stays through a type change: its file moves instead.
  String? _coverFrom;

  /// `cover_keep_mine` beside one of your own covers: kept as it was
  /// unless a pick changes it.
  bool _coverKeepMine = false;

  /// The cover of the album a song is from, once Pick a cover changed it
  /// from here (a song uses its album's cover).
  String? _albumCoverUrl;

  /// The match's own cover, and the cover picked from another match, as
  /// shown in the form; null until known.
  String? _ownCoverUrl;
  String? _pickedCoverUrl;

  /// The entry's stored `cover_from` finds no image
  /// (`ArtworkResolver.coverFromFindsNothing`): the match's own cover is
  /// shown, and Save leaves the `cover_from` out unless another was picked.
  bool _coverFromFindsNothing = false;

  /// The `cover_from` as shown and saved: none while the stored one finds
  /// no image.
  String? get _liveCoverFrom =>
      _coverFromFindsNothing && _coverFrom == widget.entry?.coverFrom
      ? null
      : _coverFrom;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    // An edited entry takes its match below, as "Look up again" does.
    final match = entry == null ? widget.match : null;
    _match = match;
    _type = entry?.type ?? match?.type ?? widget.type ?? MediaType.movies;
    _kind =
        entry?.kind ??
        switch (_type) {
          MediaType.music =>
            match == null && EntryKind.musicKinds.contains(widget.kind)
                ? widget.kind
                : match?.album == null
                ? EntryKind.album
                : EntryKind.song,
          MediaType.anime => match?.kind,
          _ => null,
        };
    _title = TextEditingController(
      text: entry?.title ?? match?.title ?? widget.title ?? '',
    );
    _creator = TextEditingController(
      text: entry?.creator ?? match?.creator ?? '',
    );
    _released = entry?.released ?? match?.released;
    _releasedFromEbook = entry == null && (match?.releasedFromEbook ?? false);
    _releasedFromLookup = entry == null && match?.released != null;
    _note = TextEditingController(text: entry?.note ?? '');
    _otherPlatform = TextEditingController();
    for (final platform in [
      ...?match?.platforms,
      ...splitPlatforms(entry?.platform),
    ]) {
      _addPlatformOption(platform);
    }
    _platformsOn.addAll(splitPlatforms(entry?.platform));
    // A new game starts with the default platform from Settings picked,
    // when the game came out on it, and any game's date goes by it. The
    // settings come with the library (`settings.json`), so they are read
    // as the form opens.
    if (_type == MediaType.games) {
      unawaited(_readDefaultPlatform(pick: entry == null));
    }
    // A game found on one platform starts with that one picked too.
    if (match?.searchedPlatform case final platform?) {
      _platformsOn.add(_addPlatformOption(platform));
    }
    _dateByPlatforms();
    _album = TextEditingController(text: entry?.album ?? match?.album ?? '');
    _status = entry?.status ?? EntryStatus.want;
    _rating = entry?.rating;
    _tags = [...?entry?.tags, ...widget.tags];
    _tagCategories = {...?entry?.tagCategories};
    _formats = {...?entry?.formats};
    _pages = TextEditingController(
      text: '${entry?.pages ?? match?.pages ?? ''}',
    );
    final series = entry?.series ?? match?.series;
    _seriesName = TextEditingController(text: series?.name ?? '');
    _seriesNumber = TextEditingController(text: '${series?.number ?? ''}');
    _seasonalOnly = entry?.seasonalOnly ?? false;
    _description = entry?.description ?? match?.description ?? '';
    _source = entry?.source ?? match?.source;
    _tmdb = entry?.tmdb ?? match?.tmdb;
    _tmdbId = TextEditingController(text: tmdbShowId(_tmdb) ?? '');
    _tmdbFocus.addListener(_onTmdbFocus);
    _coverFrom = entry?.coverFrom;
    _coverKeepMine = entry?.coverKeepMine ?? false;
    _ownCoverUrl = match?.cacheCoverUrl;
    if (entry != null) {
      final resolver = ref.read(artworkResolverProvider);
      resolver.ownCoverUrl(entry).then((url) {
        if (mounted && _match == null) setState(() => _ownCoverUrl = url);
      });
      if (entry.coverFrom != null) {
        resolver.coverUrl(entry).then((url) {
          if (mounted && _coverFrom == entry.coverFrom) {
            setState(() => _pickedCoverUrl = url);
          }
        });
        resolver.coverFromFindsNothing(entry).then((nothing) {
          if (mounted) setState(() => _coverFromFindsNothing = nothing);
        });
      }
    }
    _seasons = entry?.seasons ?? Season.listable(match?.seasons ?? const []);
    _seasonsFrom =
        entry?.seasonsFrom ??
        (entry == null && match != null ? regularSplitOf(match.source) : null);
    _splitAuto = entry == null && match != null;
    _seedSeason();
    _creatorFocus.addListener(() => setState(() {}));
    if (entry != null && widget.match != null) {
      _applyMatch(widget.match!);
    } else {
      unawaited(_loadSplits());
    }
  }

  /// "209867" of "tmdb:tv:209867".
  static String? tmdbShowId(String? tmdb) =>
      tmdb != null && tmdb.startsWith('tmdb:tv:')
      ? tmdb.substring('tmdb:tv:'.length)
      : null;

  /// The split a lookup's own seasons are in: AniList's chain for an
  /// anime from AniList, the season list of a TMDB show.
  static String? regularSplitOf(String source) =>
      SeasonSplit.regularIdOf(source);

  /// The TMDB show field, once left: the typed id is the anime's TMDB
  /// show (empty for none), and the splits are read for it.
  void _onTmdbFocus() {
    if (_tmdbFocus.hasFocus) return;
    final digits = _tmdbId.text.trim();
    final tmdb = digits.isEmpty ? null : 'tmdb:tv:$digits';
    if (tmdb == _tmdb) return;
    setState(() => _tmdb = tmdb);
    unawaited(_loadSplits());
  }

  /// Loads the splits for the seasons' source and TMDB show (Add / edit
  /// entry › Split into: pick a split), once per key. When they arrive:
  /// seasons just taken from a lookup go into the split Libri picks on
  /// its own; an entry's seasons from before splits learn which split
  /// they are in from their shape.
  Future<void> _loadSplits() async {
    if (!_usesSeasons) {
      _splits = null;
      _splitsKey = null;
      return;
    }
    // An entry without a lookup id is matched on the device, by its
    // title and first year, as for its cover.
    final probe = Entry(
      id: widget.entry?.id ?? 'new',
      type: _type,
      title: _title.text.trim(),
      status: EntryStatus.want,
      added: DateTime(2000),
      source: _source,
      tmdb: _tmdb,
      kind: _kind,
      seasons: _seasons.isEmpty ? null : _seasons,
    );
    final service = ref.read(seasonSplitServiceProvider);
    final key = await service.keyOf(probe);
    if (!mounted || key == null || key == _splitsKey) return;
    _splitsKey = key;
    // A new entry's pick just walked the chain: the splits are read fresh,
    // never from a list stored by an earlier look (owner's report,
    // 2026-11-04: Bleach re-split into five by a stale list).
    final splits = await service.load(probe, refresh: _splitAuto);
    if (!mounted || key != _splitsKey) return;
    setState(() {
      _splits = splits;
      if (splits == null) return;
      if (_splitAuto) {
        final auto = SeasonSplit.automatic(splits);
        if (auto != null) _applySplit(auto, splits);
      } else if (_seasonsFrom == null && !_seasons.every((s) => s.isManual)) {
        _seasonsFrom = SeasonSplit.fitting(
          splits,
          _seasons,
          DateTime.now(),
        )?.id;
      }
    });
    if (widget.reviewSplit && !_splitReviewed && (splits?.length ?? 0) > 1) {
      _splitReviewed = true;
      await _pickSplit();
    }
  }

  /// Whether the split has opened by itself.
  bool _splitReviewed = false;

  /// The split the seasons are in now, among [_splits]; null for seasons
  /// set by hand or while the splits are not known.
  SeasonSplit? get _currentSplit {
    final splits = _splits;
    if (splits == null || _seasons.every((s) => s.isManual)) return null;
    if (_seasonsFrom case final from?) {
      for (final split in splits) {
        if (split.has(from)) return split;
      }
    }
    return SeasonSplit.fitting(splits, _seasons, DateTime.now());
  }

  /// Puts the seasons into [target] at once, the statuses carried over by
  /// episode range from the split they are in now (Add / edit entry ›
  /// Split into: pick a split); the same split only records the choice.
  void _applySplit(SeasonSplit target, List<SeasonSplit> splits) {
    final current = _currentSplit;
    if (current == null || !current.sameAs(target)) {
      _status = _effectiveStatus;
      _seasons = target.seasonsFrom(
        _seasons,
        current: current,
        today: DateTime.now(),
      );
    }
    _seasonsFrom = target.id;
  }

  /// Set by hand: the seasons stay as they are, marked manual, so no
  /// lookup changes them; the split is forgotten.
  void _setSeasonsByHand() {
    _seasons = [for (final s in _seasons) s.copyWith(manual: true)];
    _seasonsFrom = null;
  }

  /// "Hunter Exam" in a split by story arc, else "Season 3".
  String _seasonName(Season season) => SeasonSplitService.seasonName(
    _currentSplit?.names ?? const {},
    season.season,
  );

  /// The Split into field's sheet.
  Future<void> _pickSplit() async {
    final splits = _splits;
    if (splits == null) return;
    final episodes = splits.fold(0, (most, s) => math.max(most, s.episodes));
    await showSplitSheet(
      context,
      subtitle: [
        _title.text.trim().isEmpty ? 'Seasons' : _title.text.trim(),
        if (episodes > 0) SeasonScreen.episodesCount(episodes),
      ].join(' · '),
      splits: splits,
      selected: _currentSplit,
      onPick: (split) => setState(() {
        _splitAuto = false;
        if (split == null) {
          _setSeasonsByHand();
        } else {
          _applySplit(split, splits);
        }
      }),
    );
  }

  @override
  void dispose() {
    _tmdbId.dispose();
    _tmdbFocus.dispose();
    _title.dispose();
    _creator.dispose();
    _creatorFocus.dispose();
    _note.dispose();
    _otherPlatform.dispose();
    _album.dispose();
    _pages.dispose();
    _seriesName.dispose();
    _seriesNumber.dispose();
    super.dispose();
  }

  List<EntryStatus> get _statusOptions => EntryStatus.optionsFor(_type);

  /// Wide enough for the longest date, "Sep 30, 2000", so it never clips
  /// (Add / edit entry › Released: wheel picker).
  double _releasedWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: 'Sep 30, 2000',
        style: Theme.of(context).textTheme.bodyLarge!
            .copyWith(fontWeight: FontWeight.w500),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    // The field's padding, the chevron and its gap, the border and air.
    return math.max(150.0, width + 14 + 8 + 18 + 12 + 2 + 8);
  }

  /// Opening the picker, whatever it ends with, settles the ebook hint.
  Future<void> _pickReleased() async {
    await showReleasedSheet(
      context,
      initial: _released,
      onChanged: (released) => setState(() {
        _released = released;
        _releasedFromEbook = false;
        _releasedFromLookup = false;
      }),
    );
    if (mounted) setState(() => _releasedFromEbook = false);
  }

  /// Books only, and only while adding.
  bool get _showsEbookHint =>
      _releasedFromEbook &&
      _released != null &&
      _type == MediaType.books &&
      !widget.isEditing;

  bool get _canSave => !_saving && _title.text.trim().isNotEmpty;

  /// A show, or an anime marked a series: seasons instead of a date.
  bool get _usesSeasons =>
      _type == MediaType.shows ||
      (_type == MediaType.anime && _kind == EntryKind.series);

  /// Whether the Series and Number fields show (Library › Movie in a
  /// series): movies, books, games and anime that are not a series.
  bool get _hasSeries => Entry.typeHasSeries(_type, _kind);

  /// A show always has a season: one without (a new show filled in by
  /// hand) starts with Season 1, holding the date and status it had.
  void _seedSeason() {
    if (!_usesSeasons || _seasons.isNotEmpty) return;
    _seasons = [
      Season(season: 1, released: _released, status: _status, manual: true),
    ];
  }

  /// The seasons and the status they give, as Save writes them
  /// ([Season.settle]): an only season without a status has [_status].
  ({List<Season> seasons, EntryStatus status}) get _settled => _usesSeasons
      ? Season.settle(_seasons, _status, DateTime.now())
      : (seasons: _seasons, status: _status);

  /// The status a show's seasons give; [_status] for anything else.
  EntryStatus get _effectiveStatus => _settled.status;

  /// An anime's kind: a series gets seasons (its first from the date and
  /// status it had); back to a movie, the date and status come from Season
  /// 1 and the seasons are left behind.
  void _pickAnimeKind(EntryKind kind) => setState(() {
    if (kind == _kind) return;
    if (kind == EntryKind.movie && _seasons.isNotEmpty) {
      _released ??= _seasons.first.released;
      _status = _effectiveStatus;
    }
    _kind = kind;
    _seedSeason();
    unawaited(_loadSplits());
  });

  /// A new season after the last, with no date or status yet. Added in the
  /// form, so the daily check never removes it. The season that was the
  /// only one keeps the status the show had.
  void _addSeason() => setState(() {
    final next = _seasons.isEmpty ? 1 : _seasons.last.season + 1;
    _seasons = [..._settled.seasons, Season(season: next, manual: true)];
  });

  /// Changes a season's date, or removes it. The show's status is kept for
  /// the season left alone without one.
  void _replaceSeason(Season season, Season? replacement) => setState(() {
    _status = _effectiveStatus;
    _seasons = [
      for (final s in _seasons)
        if (s.season != season.season) s else ?replacement,
    ];
  });

  void _setSeasonStatus(int number, EntryStatus? status) => setState(() {
    _seasons = [
      for (final s in _seasons)
        s.season == number
            ? s.copyWith(status: status, fresh: status == null ? s.fresh : null)
            : s,
    ];
  });

  /// One season in the form (Add / edit entry › Edit a show): its name and a
  /// button that removes it, then its release date (Add / edit entry ›
  /// Released: wheel picker) and its status pill, which opens the same sheet as
  /// details. A date fixed here is the user's, so the daily check leaves it
  /// alone.
  Widget _seasonField(BuildContext context, Season season) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final released = season.released;
    final releasedText = released == null ? 'Not set' : releasedLabel(released);
    final name = _seasonName(season);
    return Container(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Transform.translate(
                // The cross lines up with the fields' right edge.
                offset: const Offset(12, 0),
                child: IconButton(
                  onPressed: () => _replaceSeason(season, null),
                  tooltip: 'Remove $name',
                  color: colors.muted,
                  icon: const StrokeIcon(AppIcons.close, size: 18),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: FieldButton(
                  onTap: () => showReleasedSheet(
                    context,
                    initial: released,
                    onChanged: (value) => _replaceSeason(
                      season,
                      season.copyWith(released: value, manual: true),
                    ),
                  ),
                  placeholder: released == null,
                  semanticsLabel: '$name released, $releasedText',
                  padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
                  child: Text(
                    releasedText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              // One season: the Status control sets it (Add / edit entry › Edit
              // a show).
              if (_seasons.length > 1) ...[
                const SizedBox(width: 8),
                SeasonStatusPill(
                  season: season,
                  name: name,
                  onTap: () => showSeasonStatusSheet(
                    context,
                    seasons: _seasons,
                    season: season.season,
                    title: name,
                    onPick: (status) => _setSeasonStatus(season.season, status),
                    onCatchUp: () => setState(() {
                      _seasons = [
                        for (final s in _seasons)
                          s.season < season.season
                              ? s.copyWith(
                                  status: EntryStatus.done,
                                  fresh: null,
                                )
                              : s,
                      ];
                    }),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Adds a chip unless one with the same platform is there already.
  /// Returns the chip's name.
  /// Reads the default platform from Settings, which a game's date goes
  /// by, and with [pick] ticks it among a new game's platforms; no tick
  /// when the user already picked one.
  Future<void> _readDefaultPlatform({required bool pick}) async {
    final AppSettings settings;
    try {
      settings = await ref.read(libraryRepositoryProvider).loadSettings();
    } on Object {
      return;
    }
    if (!mounted) return;
    final wanted = settings.defaultPlatform;
    final name = wanted == null ? null : normalizePlatform(wanted);
    final picked = pick && _platformsOn.isEmpty
        ? _platformOptions.where((p) => p.toLowerCase() == name?.toLowerCase())
        : const <String>[];
    setState(() {
      _defaultPlatform = wanted;
      _platformsOn.addAll(picked.toList());
      _dateByPlatforms();
    });
  }

  /// Dates a game from a lookup by the platforms picked: its first release
  /// on them, on the default platform alone when that is picked
  /// (`datedPlatforms`), "Not set" while the lookup lists one of them
  /// without a date, and its first release anywhere when it lists none of
  /// them. A date the owner picked stays.
  void _dateByPlatforms() {
    final match = _match;
    if (!_releasedFromLookup ||
        match == null ||
        _type != MediaType.games ||
        match.platformReleases.isEmpty) {
      return;
    }
    final there = releaseOn(
      match.platformReleases,
      datedPlatforms(
        _platformOptions.where(_platformsOn.contains),
        _defaultPlatform,
      ),
    );
    _released = there.listed ? there.released : match.released;
  }

  String _addPlatformOption(String platform) {
    final name = normalizePlatform(platform);
    for (final p in _platformOptions) {
      if (p.toLowerCase() == name.toLowerCase()) return p;
    }
    _platformOptions.add(name);
    return name;
  }

  void _addOtherPlatform() {
    final name = _otherPlatform.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _platformsOn.add(_addPlatformOption(name));
      _otherPlatform.clear();
      _otherPlatformOpen = false;
      _dateByPlatforms();
    });
  }

  /// Sorts the lookup's suggested tags into matches to the library's tags
  /// (selected at once; a near miss like "sci-fi" counts as "scifi") and
  /// new names offered under the field. At most six in total.
  void _prepareSuggestions(Library library) {
    _suggestionsPrepared = true;
    final match = _match;
    if (match == null) return;
    final existing = library.allTags;
    final matched = <_Suggestion>[];
    final fresh = <String>[];
    // For a tag in several categories a lookup's genre means the genre
    // category of the entry's type: a game's "Sports" is the game genre,
    // an album's "Spanish" the music genre. A tag in one category is
    // ticked as it is, whatever it is.
    final genreCategory = TagCategory.defaultFor(_type);
    genres:
    for (final raw in match.tags) {
      // A genre made of the library's tags ("Indie Pop") is those tags.
      for (final name in libraryTags(raw, existing)) {
        if (name.isEmpty) continue;
        final hit = existing.contains(name)
            ? name
            : findSimilarTag(name, existing);
        if (hit != null) {
          if (!matched.any((s) => s.tag == hit)) {
            matched.add((
              tag: hit,
              category: library.isMultiCategory(hit) ? genreCategory : null,
            ));
          }
        } else if (!fresh.contains(name)) {
          fresh.add(name);
        }
        if (matched.length + fresh.length == 6) break genres;
      }
    }
    // A matched genre goes on at once: as it is for a tag in one category
    // (#horror under Genres on a game, the mood #epic), ticked in the
    // type's genre category for a tag in several that has it (#spanish
    // under Languages and Music genres, for an album). A tag in several
    // without it goes the way of a person below.
    for (final s in matched) {
      if (_goesOnAtOnce(s, library)) _tick(s.tag, s.category, library);
    }
    // The creator's tag, when the library has it in its group, goes on
    // like a matched genre; a new one is offered under the field (see
    // _creatorSuggestions). The top-billed cast of a movie or show, at most
    // three, outside the six: an actor the library has goes on at once, the
    // rest are offered as new tags in the Actors group. People match by
    // exact slug only, and per category: a person the library has only
    // under another people category is offered with the new role
    // ("#clint-eastwood · Actor"), and a tap adds the category. The
    // language the lookup names goes the same way, in Languages, and the
    // platform a movie or show came out on, in Streaming.
    for (final t in [
      ..._creatorTags,
      ..._actorTags,
      ..._languageTags,
      ..._streamingTags(library),
    ]) {
      final categories = library.categoriesOf(t.tag);
      if (categories.isEmpty) {
        if (!fresh.contains(t.tag)) {
          fresh.add(t.tag);
          _suggestedCategories[t.tag] = t.category;
        }
        continue;
      }
      final suggestion = (tag: t.tag, category: t.category);
      if (matched.contains(suggestion)) continue;
      matched.add(suggestion);
      if (_goesOnAtOnce(suggestion, library)) {
        _tick(t.tag, t.category, library);
      }
    }
    _suggestedExisting = matched;
    _suggestedNew = fresh;
  }

  /// Whether a lookup's match to an existing tag is ticked without asking:
  /// always, except a tag that is not in the suggestion's category but in
  /// another of the same sort (a known director who turns up in the cast;
  /// [_joins]). That one waits as a suggestion with the new role, and a tap
  /// adds the category.
  bool _goesOnAtOnce(_Suggestion s, Library library) =>
      !_joins(s.category, library.categoriesOf(s.tag));

  /// Whether a tag in [categories] gets [category] added when it is ticked
  /// as that: it is not in it, and it is in another people category for a
  /// people category, in another genre category for a genre category
  /// ([TagCategory.addToGroups], the pairs the picker has "+ Add to" rows
  /// for). Any other tag goes on as it is.
  bool _joins(TagCategory? category, List<TagCategory> categories) =>
      category != null &&
      !categories.contains(category) &&
      category.addToGroups.any(categories.contains);

  /// The categories of [tag] as they will be once the entry is saved.
  List<TagCategory> _categoriesOf(String tag, Library library) =>
      _newTags[tag] ?? _recategorized[tag] ?? library.categoriesOf(tag);

  /// Whether [tag] is on the entry as [category] (null: at all).
  bool _hasTagAs(String tag, TagCategory? category, Library library) {
    if (!_tags.contains(tag)) return false;
    if (category == null) return true;
    final categories = _categoriesOf(tag, library);
    if (!categories.contains(category)) return false;
    return categories.length < 2 ||
        (_tagCategories[tag]?.contains(category) ?? true);
  }

  /// Puts [tag] on the entry, as [category] when one is given: a tag in
  /// more than one category is ticked in that one; a tag the library has
  /// only under other categories of the same sort (people, genres) gets
  /// this one too, as "+ Add to Actors" in the picker does; any other tag
  /// goes on as it is.
  void _tick(String tag, TagCategory? category, Library library) {
    var categories = _categoriesOf(tag, library);
    if (_joins(category, categories)) {
      // On the entry already: it keeps the categories it had here.
      if (_tags.contains(tag) && !_tagCategories.containsKey(tag)) {
        _tagCategories[tag] = categories;
      }
      categories = [
        for (final c in TagCategory.values)
          if (c == category || categories.contains(c)) c,
      ];
      if (_newTags.containsKey(tag)) {
        _newTags[tag] = categories;
      } else {
        _recategorized[tag] = categories;
      }
    }
    // Not one of the tag's categories: the tag as it is.
    if (!categories.contains(category)) category = null;
    if (!_tags.contains(tag)) _tags.add(tag);
    if (categories.length < 2) {
      _tagCategories.remove(tag);
      return;
    }
    final picked = _tagCategories[tag] ?? (category == null ? categories : []);
    _tagCategories[tag] = [
      for (final c in categories)
        if (c == category || picked.contains(c)) c,
    ];
  }

  /// The categories [tag] is picked in on this entry, for the chips.
  List<TagCategory> _categoriesOn(String tag, Library library) {
    final categories = _categoriesOf(tag, library);
    if (categories.length < 2) return const [];
    final picked = _tagCategories[tag];
    if (picked == null) return categories;
    return [
      for (final c in categories)
        if (picked.contains(c)) c,
    ];
  }

  /// "#clint-eastwood · Actor" for a suggestion whose tag the library has
  /// in more than one category, or under another one; "#tag" otherwise.
  String _suggestionLabel(_Suggestion s, Library library) {
    final (:tag, :category) = s;
    final categories = _categoriesOf(tag, library);
    if (category == null || categories.isEmpty) return '#$tag';
    // The role it would be ticked in, or get; none for a tag that goes on
    // as it is.
    if (categories.contains(category)
        ? categories.length > 1
        : _joins(category, categories)) {
      return tagLabel(tag, [category]);
    }
    return '#$tag';
  }

  /// The tags for the creator field as it reads now: #stephen-king for an
  /// author, #naughty-dog for a studio, #pixar for a Pixar film whoever
  /// directed it (Add / edit entry, DESIGN.md section 7).
  List<CreatorTag> get _creatorTags => creatorTags(
    type: _type,
    creator: _creator.text,
    companies: _match?.companies ?? const [],
  );

  /// The actor tags for the lookup's billed cast (Add / edit entry):
  /// #kate-siegel, at most three, for movies and shows.
  List<CreatorTag> get _actorTags =>
      actorTags(type: _type, cast: _match?.cast ?? const []);

  /// The language tag for the lookup's original language (#japanese), in
  /// Languages; none for English, or Japanese on an anime.
  List<CreatorTag> get _languageTags =>
      languageTags(type: _type, language: _match?.language);

  /// The Streaming tag (#netflix): a show's first network when the library
  /// has its tag, a movie's platform when it made the movie.
  List<CreatorTag> _streamingTags(Library library) => streamingTags(
    type: _type,
    network: _match?.network,
    companies: _match?.companies ?? const [],
    streaming: library.tags[TagCategory.streaming] ?? const [],
  );

  /// The creator tags not on the entry, offered under the field once the
  /// field is left. Ones the lookup already matched come back through
  /// [_suggestions] when removed.
  List<CreatorTag> _creatorSuggestions(Library library) =>
      _creatorFocus.hasFocus
      ? const []
      : [
          for (final t in _creatorTags)
            if (!_hasTagAs(t.tag, t.category, library) &&
                !_suggestedExisting.contains((
                  tag: t.tag,
                  category: t.category,
                )) &&
                !_suggestedNew.contains(t.tag))
              t,
        ];

  Future<void> _addCreatorSuggestion(CreatorTag t, Library library) async {
    if (library.allTags.contains(t.tag) || _newTags.containsKey(t.tag)) {
      setState(() => _tick(t.tag, t.category, library));
      return;
    }
    final categories = await showNewTagDialog(
      context,
      type: _type,
      name: t.tag,
      composers: _composersActive(library),
      initial: t.category,
    );
    if (categories == null || !mounted) return;
    setState(() {
      _newTags[t.tag] = categories;
      _tick(t.tag, null, library);
    });
  }

  /// The suggestions not on the entry right now (not as their role, for a
  /// person).
  List<_Suggestion> _suggestions(Library library) => [
    for (final s in _suggestedExisting)
      if (!_hasTagAs(s.tag, _meant(s, library), library)) s,
    for (final tag in _suggestedNew)
      if (!_tags.contains(tag)) (tag: tag, category: _suggestedCategories[tag]),
  ];

  /// The category a suggestion's tag is ticked in: the suggestion's own
  /// when the tag is in it or gets it ([_joins]), else none, the tag as it
  /// is.
  TagCategory? _meant(_Suggestion s, Library library) {
    final categories = _categoriesOf(s.tag, library);
    return categories.contains(s.category) || _joins(s.category, categories)
        ? s.category
        : null;
  }

  Future<void> _addSuggestion(_Suggestion s, Library library) async {
    if (!_suggestedNew.contains(s.tag)) {
      setState(() => _tick(s.tag, s.category, library));
      return;
    }
    final categories = await showNewTagDialog(
      context,
      type: _type,
      name: s.tag,
      composers: _composersActive(library),
      initial: s.category ?? TagCategory.defaultFor(_type),
    );
    if (categories == null || !mounted) return;
    setState(() {
      _newTags[s.tag] = categories;
      _tick(s.tag, null, library);
    });
  }

  /// "Look up again": the match picker (Add / edit entry › New entry: pick a
  /// match) on this entry's type and title, and for a game on its first
  /// platform (Game search on a platform); a pick sets the source and
  /// replaces the lookup's fields (creator, released, description, pages,
  /// album) with the match's where it has them, since a pick means another
  /// book, or the right one this time. The title, note, status, tags and
  /// formats are the owner's and stay.
  Future<void> _lookUpAgain() async {
    final match = await openMatchPicker(
      context,
      type: _type,
      title: _title.text.trim(),
      platform: _platformOptions.where(_platformsOn.contains).firstOrNull,
      kind: _type == MediaType.music ? _kind : null,
    );
    if (match == null || !mounted) return;
    setState(() => _applyMatch(match));
  }

  void _applyMatch(LookupMatch match) {
    _match = match;
    // A pick of the same anime keeps its TMDB show when TMDB did not answer
    // this time.
    _tmdb = match.tmdb ?? (match.source == _source ? _tmdb : null);
    _source = match.source;
    // A cover picked from another match stays: the owner chose it.
    _ownCoverUrl = match.cacheCoverUrl;
    if (_title.text.trim().isEmpty) _title.text = match.title;
    if (match.creator case final creator?) _creator.text = creator;
    if (match.released case final released?) {
      _released = released;
      _releasedFromEbook = !widget.isEditing && match.releasedFromEbook;
      _releasedFromLookup = true;
    }
    if (match.description.isNotEmpty) _description = match.description;
    if (match.pages case final pages?) _pages.text = '$pages';
    // Seasons that are all the user's own (a show filled in by hand, or
    // one from before seasons) give way to the lookup's, with the status
    // carried over.
    if (_type == MediaType.anime && match.kind != null) {
      _kind = match.kind;
    }
    final fetched = Season.listable(match.seasons);
    if (_usesSeasons &&
        fetched.isNotEmpty &&
        _seasons.every((s) => s.isManual)) {
      _seasons = carryOverStatus(fetched, _effectiveStatus, DateTime.now());
      // The lookup's own split, until the splits arrive and Libri picks.
      _seasonsFrom = regularSplitOf(match.source);
      _splitAuto = true;
    }
    _seedSeason();
    _tmdbId.text = tmdbShowId(_tmdb) ?? '';
    _splitsKey = null;
    unawaited(_loadSplits());
    if (_type == MediaType.music) {
      _kind = match.album == null ? EntryKind.album : EntryKind.song;
      if (match.album case final album?) _album.text = album;
    }
    if (match.series case final series?) {
      _seriesName.text = series.name;
      _seriesNumber.text = '${series.number ?? ''}';
    }
    for (final platform in match.platforms) {
      _addPlatformOption(platform);
    }
    if (match.searchedPlatform case final platform?) {
      _platformsOn.add(_addPlatformOption(platform));
    }
    _dateByPlatforms();
    // The tag suggestions are matched against the library on the next
    // build, as for a new entry.
    _suggestedExisting = const [];
    _suggestedNew = const [];
    _suggestedCategories.clear();
    _suggestionsPrepared = false;
  }

  /// Add / edit entry › Pick a cover, on the entry's type and title: a pick
  /// changes only the cover, and waits for Save. A song whose album is in
  /// the library uses the album's cover, so its picker works on the album
  /// and saves there at once. [askForMatchCover] is "Use the match’s
  /// cover" while one of your own files is the cover.
  Future<void> _pickCover({bool askForMatchCover = false}) async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final creator = _creator.text.trim();
    final library = ref.read(libraryProvider).value;
    final year = _usesSeasons
        ? _seasons.firstOrNull?.released?.year
        : _released?.year;
    final id =
        widget.entry?.id ??
        EntryId.generate(
          type: _type,
          title: title,
          year: year?.toString(),
          artist: creator.isEmpty ? null : creator,
          existingIds: library?.entries.map((e) => e.id) ?? const [],
        );
    if (library != null &&
        _type == MediaType.music &&
        _kind == EntryKind.song) {
      final song = _buildEntry(library.entries.map((e) => e.id));
      final album = coverOwner(library, song);
      if (album.id != song.id) {
        await showCoverPicker(
          context,
          subject: CoverSubject.album(album, song: title),
          onPicked: (pick) => setState(() => _albumCoverUrl = pick.url),
        );
        return;
      }
    }
    await showCoverPicker(
      context,
      subject: CoverSubject(
        id: id,
        type: _type,
        title: title,
        year: year,
        creator: creator.isEmpty ? null : creator,
        source: _source,
        tmdb: _animeTmdb,
        coverFrom: _coverFrom,
        keepMine: _coverKeepMine,
      ),
      ownCoverUrl: _ownCoverUrl,
      askForMatchCover: askForMatchCover,
      onPicked: (pick) => setState(() {
        _coverFrom = pick.coverFrom;
        _coverKeepMine = pick.keepMine;
        _pickedCoverUrl = pick.url;
      }),
    );
  }

  void _pickType(MediaType type) {
    setState(() {
      if (type != _type) {
        _source = null;
        _tmdb = null;
        _tmdbId.text = '';
        // A match's id means nothing in another type; one of your own
        // files stays the cover, and moves with the entry on Save.
        if (!isRepoCover(_coverFrom)) _coverFrom = null;
        _splits = null;
        _splitsKey = null;
        _seasonsFrom = null;
        _splitAuto = false;
      }
      _type = type;
      _kind = switch (type) {
        MediaType.music =>
          EntryKind.musicKinds.contains(_kind) ? _kind : EntryKind.album,
        MediaType.anime => EntryKind.animeKinds.contains(_kind) ? _kind : null,
        _ => null,
      };
      if (!_statusOptions.contains(_status)) _status = EntryStatus.want;
      _seedSeason();
    });
  }

  Future<void> _pickRating() async {
    final choice = await showRatingSheet(
      context,
      title: _title.text.trim().isEmpty ? 'New entry' : _title.text.trim(),
      current: _rating,
    );
    if (choice != null && mounted) setState(() => _rating = choice.rating);
  }

  /// Whether the optional Composers tag category is active: switched on
  /// in Settings › Music, or [library] has composer tags.
  bool _composersActive(Library library) => library.composersActive(
    ref.read(appSettingsProvider).value?.composers ?? false,
  );

  Future<void> _pickTags() async {
    final library = await ref.read(libraryRepositoryProvider).load();
    if (!mounted) return;
    final pick = await showTagPickerSheet(
      context,
      library: library,
      selected: _tags,
      categories: _tagCategories,
      created: _newTags,
      recategorized: _recategorized,
      type: _type,
      composers: _composersActive(library),
    );
    if (pick == null || !mounted) return;
    setState(() {
      _tags = pick.selected;
      _tagCategories = {...pick.categories};
      _newTags
        ..clear()
        ..addAll(pick.created);
      _recategorized
        ..clear()
        ..addAll(pick.recategorized);
    });
  }

  /// The Series and Number fields, side by side, the number 96 dp wide.
  Widget _seriesFields() {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FieldLabel('Series'),
                AppTextField(
                  controller: _seriesName,
                  hintText: 'Optional',
                  textCapitalization: TextCapitalization.words,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 96,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FieldLabel('Number'),
                AppTextField(
                  controller: _seriesNumber,
                  hintText: '#',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 3,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Entry _buildEntry(Iterable<String> existingIds) {
    final title = _title.text.trim();
    final creator = _creator.text.trim();
    final isShow = _usesSeasons;
    // A show has no date of its own: its seasons do (Add / edit entry › Edit a
    // show).
    final released = isShow ? null : _released;
    final isMusic = _type == MediaType.music;
    final platform = _platformOptions.where(_platformsOn.contains).join(', ');
    final album = _album.text.trim();
    final pages = int.tryParse(_pages.text.trim());
    final seriesName = _seriesName.text.trim();
    final base = widget.entry;
    final now = DateTime.now();
    return Entry(
      id:
          base?.id ??
          EntryId.generate(
            type: _type,
            title: title,
            year: (isShow ? _seasons.firstOrNull?.released : released)?.year
                .toString(),
            artist: creator.isEmpty ? null : creator,
            existingIds: existingIds,
          ),
      type: _type,
      title: title,
      released: released,
      creator: creator.isEmpty ? null : creator,
      status: _effectiveStatus,
      rating: _rating,
      tags: _tags,
      tagCategories: _tags.any(_tagCategories.containsKey)
          ? {
              for (final MapEntry(key: tag, value: categories)
                  in _tagCategories.entries)
                if (_tags.contains(tag)) tag: categories,
            }
          : null,
      note: _note.text.trim(),
      description: _description,
      seasonalOnly: _seasonalOnly,
      added: base?.added ?? DateTime(now.year, now.month, now.day),
      source: _source,
      tmdb: _animeTmdb,
      // TMDB's poster follows the link it came from, and AniList's own
      // id goes with a link that is gone; a cover that finds no image is
      // not saved again.
      coverFrom: coverFromAfterTmdbChange(
        _liveCoverFrom,
        source: _source,
        oldTmdb: widget.entry?.tmdb,
        newTmdb: _animeTmdb,
      ),
      coverKeepMine: _coverKeepMine && isRepoCover(_coverFrom) ? true : null,
      platform: _type == MediaType.games && platform.isNotEmpty
          ? platform
          : null,
      formats: _type == MediaType.books && _formats.isNotEmpty
          ? [
              for (final f in BookFormat.values)
                if (_formats.contains(f)) f,
            ]
          : null,
      pages: _type == MediaType.books && pages != null && pages > 0
          ? pages
          : null,
      series: _hasSeries && seriesName.isNotEmpty
          ? Series(
              name: seriesName,
              number: int.tryParse(_seriesNumber.text.trim()),
              // The series cover mark stays while the series does.
              cover: switch (base?.series) {
                final before?
                    when sameTitle(
                      seriesDisplayName(before.name),
                      seriesDisplayName(seriesName),
                    ) =>
                  before.cover,
                _ => null,
              },
            )
          : null,
      kind: isMusic || _type == MediaType.anime ? _kind : null,
      album: isMusic && _kind == EntryKind.song && album.isNotEmpty
          ? album
          : null,
      discNames: isMusic && _kind == EntryKind.album ? base?.discNames : null,
      tracks: isMusic && _kind == EntryKind.album ? base?.tracks : null,
      seasonsFrom:
          isShow && _seasons.isNotEmpty && !_seasons.every((s) => s.isManual)
          ? _seasonsFrom
          : null,
      seasons: isShow && _seasons.isNotEmpty ? _seasons : null,
    );
  }

  /// The TMDB show as typed in its field, when the field has one, else
  /// as picked.
  /// The `tmdb` link as it would be saved: an anime's that is not a movie.
  String? get _animeTmdb =>
      _type == MediaType.anime && _kind != EntryKind.movie ? _typedTmdb : null;

  /// The cover is the entry's own match's although `cover_from` names it:
  /// an anime's TMDB poster (the default), or AniList's picked to stay.
  bool get _coverIsOwnMatch =>
      _type == MediaType.anime &&
      _liveCoverFrom != null &&
      (_coverFrom == _animeTmdb ||
          _coverFrom == widget.entry?.tmdb ||
          _coverFrom == _source);

  String? get _typedTmdb {
    final digits = _tmdbId.text.trim();
    return digits.isEmpty ? null : 'tmdb:tv:$digits';
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    final repository = ref.read(libraryRepositoryProvider);
    final library = await repository.load();
    var entry = withLibrarySpellings(
      _buildEntry(library.entries.map((e) => e.id)),
      library,
      before: widget.entry,
    );
    final replaced = <Entry>[];
    if (entry.type == MediaType.music && mounted) {
      final ReplaceChoice? choice;
      if (entry.kind == EntryKind.song) {
        final album = albumOfSong(
          library,
          entry,
          albumSource: _match?.albumSource,
        );
        choice = album == null
            ? ReplaceChoice.keepBoth
            : await showReplaceAlbumDialog(
                context,
                song: entry,
                album: album,
                adding: !widget.isEditing,
              );
        if (choice == ReplaceChoice.replace) replaced.add(album!);
      } else {
        final songs = songsFromAlbum(library, entry);
        choice = songs.isEmpty
            ? ReplaceChoice.keepBoth
            : await showReplaceSongsDialog(context, album: entry, songs: songs);
        if (choice == ReplaceChoice.replace) {
          entry = absorbSongs(entry, songs);
          replaced.addAll(songs);
        }
      }
      if (choice == null) {
        if (mounted) setState(() => _saving = false);
        return;
      }
    }
    for (final MapEntry(key: name, value: categories) in _newTags.entries) {
      if (_tags.contains(name)) {
        await repository.apply(AddTag(name, categories));
      }
    }
    for (final MapEntry(key: name, value: categories)
        in _recategorized.entries) {
      await repository.apply(SetTagCategories(name, categories));
    }
    final Entry saved;
    if (widget.isEditing) {
      entry = await _withCoversMoved(entry);
      await repository.apply(UpdateEntry(entry));
      saved = entry;
      await _settleSplit(entry);
      // A pick replaces the cover, whether it brought a new source or the
      // one the entry had (the same book, whose cover may come from
      // elsewhere now), as does a source edited by hand.
      if (_match != null ||
          entry.source != widget.entry!.source ||
          entry.coverFrom != widget.entry!.coverFrom) {
        ref.read(artworkResolverProvider).forget(entry.id);
      }
    } else {
      final result = await repository.apply(AddEntry(entry));
      saved = result.entries.last;
    }
    // After the save, so tags shared with the replaced entries survive the
    // pruning that a delete does.
    for (final old in replaced) {
      await repository.apply(DeleteEntry(old.id));
    }
    if (mounted) Navigator.pop(context, saved);
  }

  /// The seasons were looked at after Libri replaced the show's link
  /// (Settings › Library data › Relinked automatically), changed or not: the
  /// checks go by them again, and ask the show at once.
  Future<void> _settleSplit(Entry entry) async {
    final repository = ref.read(libraryRepositoryProvider);
    if (!(await repository.loadMatches()).awaitsSplit(entry)) return;
    await repository.applyMatches(SettleSplit(entry.id));
    if (mounted) ref.read(splitChangedProvider)?.call(entry.id);
  }

  /// A type change takes the entry's own cover files along: each file
  /// named after it moves from its old type's folder to the new one's,
  /// and `cover_from` follows the one it shows (DESIGN.md section 10d).
  Future<Entry> _withCoversMoved(Entry entry) async {
    final before = widget.entry;
    if (before == null || before.type == entry.type) return entry;
    final store = ref.read(coverStoreProvider);
    await store.load();
    final folder = coverFolder(entry.type);
    var coverFrom = entry.coverFrom;
    for (final file in coverCandidates(store.files, before.type, before.id)) {
      if (file.folder == folder) continue;
      final to = coverPathIn(entry.type, file.path);
      await store.move(
        file.path,
        to,
        summary: 'Move a cover of ${entry.title} to $folder',
      );
      if (repoCoverPath(coverFrom) == file.path) coverFrom = repoCoverFrom(to);
    }
    return coverFrom == entry.coverFrom
        ? entry
        : entry.copyWith(coverFrom: coverFrom);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final editing = widget.isEditing;
    final library = ref.watch(libraryProvider).value;
    // Kept alive for [_composersActive], which reads it when a dialog or
    // the tag picker opens.
    ref.watch(appSettingsProvider.select((s) => s.value?.composers));
    if (library != null && !_suggestionsPrepared) {
      // First build with the library: match the suggested tags. The
      // platform chips are only the ones the game came out on (fetched)
      // and the entry's own; anything else goes through "Other…".
      // Plain field writes, no setState.
      _prepareSuggestions(library);
    }
    final suggestions = library == null
        ? const <_Suggestion>[]
        : _suggestions(library);
    final creatorSuggestions = library == null
        ? const <CreatorTag>[]
        : _creatorSuggestions(library);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: editing ? 'Edit entry' : 'New entry',
              onBack: () => Navigator.pop(context),
              actions: [
                AppButton(
                  label: editing ? 'Save' : 'Add',
                  compact: true,
                  onPressed: _canSave ? _save : null,
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  if (_match == null) ...[
                    AppButton(
                      label: 'Look up again',
                      kind: AppButtonKind.outline,
                      onPressed: _lookUpAgain,
                    ),
                    const SizedBox(height: 14),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        // On light the surface is white, so the card needs
                        // its shadow to show.
                        boxShadow: colors.cardShadow,
                      ),
                      child: Row(
                        children: [
                          StrokeIcon(
                            AppIcons.sparkle,
                            size: 18,
                            color: colors.muted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Details fetched online. You can change anything.',
                              style: theme.textTheme.bodySmall!.copyWith(
                                fontStyle: FontStyle.normal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  _FormCover(
                    id: widget.entry?.id ?? '',
                    type: _type,
                    title: _title.text.trim(),
                    url:
                        _albumCoverUrl ??
                        (_liveCoverFrom == null
                            ? _ownCoverUrl
                            : isRepoCover(_liveCoverFrom)
                            ? _liveCoverFrom
                            : _pickedCoverUrl),
                    source: isRepoCover(_liveCoverFrom)
                        ? _FormCoverSource.yours
                        : _liveCoverFrom != null && !_coverIsOwnMatch
                        ? _FormCoverSource.otherMatch
                        : _ownCoverUrl == null &&
                              _albumCoverUrl == null &&
                              _title.text.trim().isNotEmpty
                        ? _FormCoverSource.none
                        : _FormCoverSource.match,
                    canReset: isRepoCover(_liveCoverFrom)
                        ? _ownCoverUrl != null
                        : _liveCoverFrom != null && !_coverIsOwnMatch,
                    onTap: _pickCover,
                    // Leaving one of your own files asks about the file,
                    // which Pick a cover does.
                    // An anime's own cover is written as its `anilist:`
                    // id while it has a `tmdb` link, as its tile in Pick
                    // a cover does.
                    onReset: () => isRepoCover(_coverFrom)
                        ? _pickCover(askForMatchCover: true)
                        : setState(() {
                            _coverFrom = ownCoverFromOf(
                              _type,
                              _source,
                              tmdb: _animeTmdb,
                            );
                            _pickedCoverUrl = _ownCoverUrl;
                          }),
                  ),
                  const SizedBox(height: 14),
                  const FieldLabel('Title'),
                  AppTextField(
                    controller: _title,
                    hintText: 'Title',
                    autofocus: !editing && _title.text.isEmpty,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 14),
                  const FieldLabel('Type'),
                  ChipGrid(
                    columns: 3,
                    gap: 8,
                    children: [
                      for (final type in MediaType.values)
                        PillChip(
                          label: type.label,
                          selected: type == _type,
                          dotColor: colors.forType(type),
                          horizontalPadding: 4,
                          onTap: () => _pickType(type),
                        ),
                    ],
                  ),
                  if (_type == MediaType.music) ...[
                    const SizedBox(height: 14),
                    const FieldLabel('Album or song'),
                    SegmentedControl<EntryKind>(
                      segments: const [
                        SegmentOption(EntryKind.album, 'Album'),
                        SegmentOption(EntryKind.song, 'Song'),
                      ],
                      selected: _kind ?? EntryKind.album,
                      onChanged: (kind) => setState(() => _kind = kind),
                    ),
                  ],
                  if (_type == MediaType.anime) ...[
                    const SizedBox(height: 14),
                    const FieldLabel('Series or movie'),
                    // Nothing picked for an anime from before kinds, until
                    // the owner says which it is.
                    SegmentedControl<EntryKind?>(
                      segments: const [
                        SegmentOption(EntryKind.series, 'Series'),
                        SegmentOption(EntryKind.movie, 'Movie'),
                      ],
                      selected: _kind,
                      onChanged: (kind) => _pickAnimeKind(kind!),
                    ),
                  ],
                  const SizedBox(height: 14),
                  // Side by side while the creator keeps room for a name;
                  // stacked at a large text size on a small phone, so
                  // neither field is cut.
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final dateWidth = _releasedWidth(context);
                      final creatorField = Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FieldLabel(creatorLabel(_type)),
                          AppTextField(
                            controller: _creator,
                            focusNode: _creatorFocus,
                            hintText: 'Optional',
                            textCapitalization: TextCapitalization.words,
                          ),
                        ],
                      );
                      final released = _released;
                      final releasedText = released == null
                          ? 'Not set'
                          : releasedLabel(released);
                      final releasedField = Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const FieldLabel('Released'),
                          FieldButton(
                            onTap: _pickReleased,
                            placeholder: released == null,
                            semanticsLabel: 'Released, $releasedText',
                            padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
                            child: Text(
                              releasedText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (_showsEbookHint) ...[
                            const SizedBox(height: 6),
                            Text(
                              "Year from the ebook edition. Check if it's "
                              'a reprint.',
                              style: Theme.of(context).textTheme.bodySmall!
                                  .copyWith(fontSize: 12.5, height: 1.35),
                            ),
                          ],
                        ],
                      );
                      if (_usesSeasons) return creatorField;
                      // The creator keeps at least 140 dp beside the date
                      // field: side by side on a 360 dp phone, stacked at a
                      // larger text size.
                      if (constraints.maxWidth - dateWidth - 12 <
                          MediaQuery.textScalerOf(context).scale(140)) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            creatorField,
                            const SizedBox(height: 14),
                            releasedField,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: creatorField),
                          const SizedBox(width: 12),
                          SizedBox(width: dateWidth, child: releasedField),
                        ],
                      );
                    },
                  ),
                  // Series and Number (Library › Movie in a series): under
                  // the creator, or under a book's Pages and Formats, as drawn.
                  if (_hasSeries && _type != MediaType.books) _seriesFields(),
                  if (_usesSeasons) ...[
                    const SizedBox(height: 14),
                    const FieldLabel('Seasons'),
                    // Split into, when the sources offer more than one
                    // distinct split (Add / edit entry › Edit an anime: split
                    // into seasons).
                    if ((_splits?.length ?? 0) > 1) ...[
                      const SizedBox(height: 6),
                      SplitField(
                        value: _currentSplit?.label ?? SplitSheet.byHandLabel,
                        onTap: _pickSplit,
                      ),
                      const SizedBox(height: 4),
                    ],
                    for (final season in _seasons)
                      _seasonField(context, season),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: DashedChip(
                        label: 'Add season',
                        height: 44,
                        onTap: _addSeason,
                      ),
                    ),
                    // An anime series' TMDB show, where its episode names
                    // come from (owner's decision, 2026-11-03; no mockup).
                    if (_type == MediaType.anime) ...[
                      const SizedBox(height: 14),
                      const FieldLabel('TMDB show'),
                      AppTextField(
                        controller: _tmdbId,
                        focusNode: _tmdbFocus,
                        hintText: 'Show id, e.g. 209867',
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'The show on TMDB the episode names come from. '
                        'Leave it empty and Libri finds it.',
                        // The style of the Seasonal only line below.
                        style: Theme.of(context).textTheme.bodySmall!
                            .copyWith(fontStyle: FontStyle.normal),
                      ),
                    ],
                  ],
                  if (_type == MediaType.music && _kind == EntryKind.song) ...[
                    const SizedBox(height: 14),
                    const FieldLabel('Album'),
                    AppTextField(
                      controller: _album,
                      hintText: 'Optional',
                      textCapitalization: TextCapitalization.words,
                    ),
                  ],
                  if (_type == MediaType.games) ...[
                    const SizedBox(height: 14),
                    const FieldLabel('Platforms'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final platform in _platformOptions)
                          PillChip(
                            label: platform,
                            selected: _platformsOn.contains(platform),
                            checked: true,
                            onTap: () => setState(() {
                              if (!_platformsOn.remove(platform)) {
                                _platformsOn.add(platform);
                              }
                              _dateByPlatforms();
                            }),
                          ),
                        if (!_otherPlatformOpen)
                          DashedChip(
                            label: 'Other…',
                            height: 44,
                            semanticsLabel: 'Other platform',
                            onTap: () =>
                                setState(() => _otherPlatformOpen = true),
                          ),
                      ],
                    ),
                    if (_otherPlatformOpen) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              controller: _otherPlatform,
                              hintText: 'Type a platform',
                              autofocus: true,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _addOtherPlatform(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          AppButton(
                            label: 'Add',
                            kind: AppButtonKind.outline,
                            compact: true,
                            onPressed: _addOtherPlatform,
                          ),
                        ],
                      ),
                    ],
                  ],
                  if (_type == MediaType.books) ...[
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: _releasedWidth(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const FieldLabel('Pages'),
                            AppTextField(
                              controller: _pages,
                              hintText: 'Optional',
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              maxLength: 5,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const FieldLabel('Formats'),
                    Row(
                      children: [
                        for (final format in BookFormat.values) ...[
                          if (format != BookFormat.values.first)
                            const SizedBox(width: 8),
                          PillChip(
                            label: format.label,
                            selected: _formats.contains(format),
                            style: PillChipStyle.accent,
                            onTap: () => setState(() {
                              if (!_formats.remove(format)) {
                                _formats.add(format);
                              }
                            }),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (_hasSeries && _type == MediaType.books) _seriesFields(),
                  const SizedBox(height: 14),
                  const FieldLabel('Status'),
                  if (_usesSeasons && _seasons.length > 1)
                    // The seasons set it (Add / edit entry › Edit a show).
                    DerivedStatusField(status: _effectiveStatus)
                  else
                    StatusSegmentedControl(
                      selected: _effectiveStatus,
                      type: _type,
                      style: SegmentedStyle.accent,
                      onChanged: (status) {
                        if (status == null) return;
                        setState(() {
                          _status = status;
                          // A show with one season: that season's status.
                          if (_usesSeasons && _seasons.isNotEmpty) {
                            _seasons = [
                              _seasons.single.copyWith(
                                status: status,
                                fresh: null,
                              ),
                            ];
                          }
                        });
                      },
                    ),
                  const SizedBox(height: 14),
                  const FieldLabel('Rating'),
                  FieldButton(
                    placeholder: _rating == null,
                    semanticsLabel: 'Rating, ${ratingLabel(_rating)}',
                    onTap: _pickRating,
                    child: Text(ratingLabel(_rating)),
                  ),
                  const SizedBox(height: 14),
                  const FieldLabel('Tags'),
                  FieldButton(
                    placeholder: _tags.isEmpty,
                    padding: _tags.isEmpty
                        ? const EdgeInsets.fromLTRB(14, 8, 12, 8)
                        : const EdgeInsets.fromLTRB(8, 8, 12, 8),
                    semanticsLabel: _tags.isEmpty
                        ? 'Tags, none chosen'
                        : 'Tags, ${_tags.map((t) => tagLabel(t, library == null ? const [] : _categoriesOn(t, library))).join(', ')}',
                    onTap: _pickTags,
                    child: _tags.isEmpty
                        ? const Text('Choose from your tags')
                        : Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              // A tag in more than one category is one chip
                              // per category it is picked in here
                              // ("#clint-eastwood · Actor").
                              for (final tag in _tags)
                                if (library != null &&
                                    _categoriesOf(tag, library).length > 1)
                                  for (final c in _categoriesOn(tag, library))
                                    TagChip(
                                      tag,
                                      detail: c.roleLabel,
                                      isNew: _newTags.containsKey(tag),
                                    )
                                else
                                  TagChip(
                                    tag,
                                    isNew: _newTags.containsKey(tag),
                                  ),
                            ],
                          ),
                  ),
                  if (suggestions.isNotEmpty ||
                      creatorSuggestions.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Suggested · tap to add',
                      style: theme.textTheme.bodySmall!.copyWith(
                        fontSize: 12.5,
                        fontStyle: FontStyle.normal,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in creatorSuggestions)
                          DashedChip(
                            label: _suggestionLabel((
                              tag: t.tag,
                              category: t.category,
                            ), library!),
                            badge:
                                library.allTags.contains(t.tag) ||
                                    _newTags.containsKey(t.tag)
                                ? null
                                : 'new',
                            semanticsLabel: 'Add #${t.tag}',
                            onTap: () => _addCreatorSuggestion(t, library),
                          ),
                        for (final s in suggestions)
                          DashedChip(
                            label: _suggestionLabel(s, library!),
                            badge: _suggestedNew.contains(s.tag) ? 'new' : null,
                            semanticsLabel:
                                'Add ${_suggestionLabel(s, library)}',
                            onTap: () => _addSuggestion(s, library),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  const FieldLabel('Note'),
                  AppTextField(
                    controller: _note,
                    hintText: 'Optional',
                    maxLines: 3,
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _seasonalOnly,
                    onChanged: (on) => setState(() => _seasonalOnly = on),
                    title: Text(
                      'Seasonal only',
                      style: theme.textTheme.bodyLarge,
                    ),
                    subtitle: Text(
                      'Only wanted in its season; hidden from the main lists.',
                      style: theme.textTheme.bodySmall,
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

extension on BookFormat {
  String get label => switch (this) {
    BookFormat.audiobook => 'Audiobook',
    BookFormat.physical => 'Physical',
  };
}

/// The cover at the top of the form (Add / edit entry › Cover from another
/// match): the cover with a small pencil badge, which opens Pick a cover
/// when tapped, and beside it "From the match · tap to change", after a
/// pick "From another match", with one of your own files "Your cover",
/// and with none "No cover yet · tap to add"; "Use the match’s cover"
/// while any other cover is picked and the match has one.
enum _FormCoverSource { none, match, otherMatch, yours }

class _FormCover extends StatelessWidget {
  const _FormCover({
    required this.id,
    required this.type,
    required this.title,
    required this.url,
    required this.source,
    required this.canReset,
    required this.onTap,
    required this.onReset,
  });

  /// The entry's id, which picks the placeholder's color; empty for an
  /// entry not saved yet.
  final String id;
  final MediaType type;
  final String title;
  final String? url;
  final _FormCoverSource source;
  final bool canReset;
  final VoidCallback onTap;
  final VoidCallback onReset;

  static const width = 64.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final hint = theme.textTheme.bodySmall!.copyWith(
      fontStyle: FontStyle.normal,
      fontSize: 13,
      height: 1.4,
      color: colors.muted,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Semantics(
          container: true,
          button: true,
          label: 'Cover. Tap to change',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: title.isEmpty ? null : onTap,
            child: Padding(
              // Room for the badge, which hangs over the corner.
              padding: const EdgeInsets.only(right: 6, bottom: 6),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  CachedImage(
                    url: url,
                    width: width,
                    height: width / CoverPlaceholder.aspectRatio(type),
                    // No cover yet: an empty tile, not the placeholder
                    // that stands for a cover on its way. A small cover,
                    // so no title on it.
                    placeholder: source == _FormCoverSource.none
                        ? ColoredBox(color: theme.colorScheme.surface)
                        : CoverPlaceholder(id: id, type: type, width: width),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  Positioned(
                    right: -6,
                    bottom: -6,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.surfaceHigh,
                        border: Border.all(
                          width: 2,
                          color: theme.scaffoldBackgroundColor,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: StrokeIcon(
                        AppIcons.pencil,
                        size: 13,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cover',
                  style: theme.textTheme.labelSmall!.copyWith(letterSpacing: 0),
                ),
                const SizedBox(height: 8),
                Text(switch (source) {
                  _FormCoverSource.none => 'No cover yet · tap to add',
                  _FormCoverSource.match => 'From the match · tap to change',
                  _FormCoverSource.otherMatch => 'From another match',
                  _FormCoverSource.yours => 'Your cover',
                }, style: hint),
                if (canReset) ...[
                  const SizedBox(height: 8),
                  TouchTarget(
                    child: Semantics(
                      container: true,
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onReset,
                        child: Text(
                          'Use the match’s cover',
                          style: hint.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AccentColors.of(context).link,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
