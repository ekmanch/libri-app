import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/lookup/lookup_failure.dart';
import '../../data/lookup/lookup_match.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/lookup/lookup_service.dart';
import '../../data/lookup/lookup_source.dart';
import '../../data/lookup/music_lookup.dart';
import '../../data/models/entry.dart';
import '../../data/models/entry_kind.dart';
import '../../data/models/media_type.dart';
import '../../data/models/platform_names.dart';
import '../../theme/app_theme.dart';
import '../../widgets/lookup_notice.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/chips.dart';
import '../../widgets/labels.dart';
import '../../widgets/page_header.dart';
import '../../widgets/row_ink_well.dart';
import '../../widgets/search_field.dart';
import '../../widgets/section_heading.dart';
import '../../widgets/underline_tabs.dart';
import 'entry_form_screen.dart';
import 'music_lookup_controller.dart';
import 'music_results.dart';
import 'platform_picker_sheet.dart';
import '../../widgets/type_kicker.dart';

/// Starts a new entry (Add / edit entry › New entry: pick a match, then the
/// form), full screen above the floating navigation. Resolves with the saved
/// entry, or null.
Future<Entry?> openNewEntryScreen(
  BuildContext context, {
  MediaType? type,
  String? title,
  List<String> tags = const [],
}) {
  return Navigator.of(context, rootNavigator: true).push<Entry>(
    MaterialPageRoute(
      builder: (_) => NewEntryScreen(
        initialType: type,
        initialTitle: title,
        initialTags: tags,
      ),
    ),
  );
}

/// "Look up again" from the form (Add / edit entry): the same screen as
/// Add / edit entry › New entry: pick a match, started on the entry's type and
/// title (and a game's [platform], its first; a song's [kind], so the music
/// lookup opens on Songs), that hands the picked match back instead of
/// opening a form. Resolves with null when nothing was picked.
Future<LookupMatch?> openMatchPicker(
  BuildContext context, {
  required MediaType type,
  required String title,
  String? platform,
  EntryKind? kind,
}) {
  return Navigator.of(context, rootNavigator: true).push<LookupMatch>(
    MaterialPageRoute(
      builder: (_) => NewEntryScreen(
        initialType: type,
        initialTitle: title,
        initialPlatform: platform,
        initialKind: kind,
        pick: true,
      ),
    ),
  );
}

/// The lookup to pick an album's online match by hand ("Look for another…"
/// on Entry › Album match review, and "Find online match…" without a clear
/// one): the same screen on albums alone, started on [query], with the
/// extended search. Resolves with null when nothing was picked.
Future<LookupMatch?> openAlbumMatchPicker(
  BuildContext context, {
  required String query,
}) {
  return Navigator.of(context, rootNavigator: true).push<LookupMatch>(
    MaterialPageRoute(
      builder: (_) => NewEntryScreen(
        initialType: MediaType.music,
        initialTitle: query,
        initialKind: EntryKind.album,
        pick: true,
        albumsOnly: true,
      ),
    ),
  );
}

/// Add / edit entry › New entry: pick a match. The title typed here is looked
/// up online once typing pauses; a match is fetched in full and opens the form
/// prefilled, "Fill in the details myself" opens it with just the title and
/// type. With [pick] the screen is "Look up again": a match is handed back to
/// the form that asked, and there is no "Fill in" button. While Games is
/// picked, the search can be narrowed to one platform (Game search on a
/// platform), for this visit only; a match found that way picks the
/// platform in the form. While Music is picked, the Albums | Songs switch
/// under the type tabs picks what is listed (Music search: albums, … songs)
/// and is the form's "Album or song"; the results page without a cap, lead
/// with the matching artists, and an artist's row lists only theirs (Music
/// search: an artist's albums; New entry: one artist's songs, filtered), and
/// a song's versions are listed in place, from both of which Back returns to
/// the results first. Nothing here names a provider.
class NewEntryScreen extends ConsumerStatefulWidget {
  const NewEntryScreen({
    super.key,
    this.initialType,
    this.initialTitle,
    this.initialTags = const [],
    this.initialPlatform,
    this.initialKind,
    this.pick = false,
    this.albumsOnly = false,
  });

  final MediaType? initialType;
  final String? initialTitle;

  /// The platform a game search starts on, by name ("Look up again" on a
  /// game passes its first); any platform when the lookup lists none by
  /// that name.
  final String? initialPlatform;
  final List<String> initialTags;

  /// Album or song, for music: a song opens the music lookup on Songs.
  final EntryKind? initialKind;
  final bool pick;

  /// An album's online match is picked: no type tabs and no Albums | Songs.
  final bool albumsOnly;

  /// How long typing pauses before the lookup runs.
  static const debounce = Duration(milliseconds: 400);

  @override
  ConsumerState<NewEntryScreen> createState() => _NewEntryScreenState();
}

class _NewEntryScreenState extends ConsumerState<NewEntryScreen> {
  late final _query = TextEditingController(text: widget.initialTitle ?? '');
  late MediaType? _type = widget.initialType;

  /// The platform a game search is narrowed to, or null for any.
  GamePlatform? _platform;

  /// One key per type tab, All first, so the tab the screen opened on can
  /// be scrolled into view.
  final _tabKeys = [
    for (var i = 0; i <= MediaType.values.length; i++) GlobalKey(),
  ];

  /// The music lookup: its switch, lists, open artist and paging.
  late final MusicLookupController _music;

  bool get _isMusic => _type == MediaType.music;

  void _onMusic() {
    if (mounted) setState(() {});
  }

  Timer? _debounce;

  /// Counts lookups started, so an answer to an older one is dropped.
  int _request = 0;

  /// The last answer, or null before the first one for this query.
  LookupResult? _result;

  /// A lookup is pending or in flight.
  bool _loading = false;

  /// The complete answer of the lookup in flight, for a pick made from an
  /// early step; null when a newer lookup took its place.
  Completer<LookupResult?>? _complete;

  /// The match being fetched in full before the form opens.
  LookupMatch? _opening;

  String get _text => _query.text.trim();

  @override
  void initState() {
    super.initState();
    _music = MusicLookupController(
      ref.read(lookupServiceProvider),
      scope: MusicScope.of(widget.initialKind),
    )..addListener(_onMusic);
    // Games sits past the screen edge; the tab picked on the way in is
    // brought into view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final type = widget.initialType;
      if (type == null) return;
      final chip = _tabKeys[type.index + 1].currentContext;
      if (chip == null || !chip.mounted) return;
      Scrollable.ensureVisible(
        chip,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
    _start();
  }

  /// Finds the platform passed in, then looks the title up.
  Future<void> _start() async {
    final name = widget.initialPlatform;
    if (name != null && _type == MediaType.games) {
      try {
        final platforms = await ref.read(gamePlatformsProvider.future);
        _platform = platformNamed(platforms, name);
      } on Object {
        // Without the list the search runs on any platform.
      }
      if (!mounted) return;
    }
    if (_text.isNotEmpty) _lookUp();
  }

  /// The platform the search runs on: only for games.
  GamePlatform? get _searchPlatform =>
      _type == MediaType.games ? _platform : null;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _music.dispose();
    super.dispose();
  }

  void _onQueryChanged(String _) {
    _debounce?.cancel();
    if (_text.isEmpty) {
      _music.search('');
      setState(() {
        _result = null;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(NewEntryScreen.debounce, _lookUp);
  }

  void _pickType(MediaType? type) {
    if (type == _type) return;
    setState(() => _type = type);
    _debounce?.cancel();
    if (_text.isNotEmpty) _lookUp();
  }

  Future<void> _choosePlatform() async {
    final pick = await showPlatformPicker(context, selected: _platform);
    if (pick == null || !mounted) return;
    _setPlatform(pick.platform);
  }

  void _setPlatform(GamePlatform? platform) {
    if (platform?.id == _platform?.id) return;
    setState(() => _platform = platform);
    _debounce?.cancel();
    if (_text.isNotEmpty) _lookUp();
  }

  Future<void> _lookUp() async {
    final query = _text;
    final type = _type;
    final id = ++_request;
    final complete = Completer<LookupResult?>();
    if (_complete case final older? when !older.isCompleted) {
      older.complete(null);
    }
    if (type == MediaType.music) {
      // Music pages through its own lists; the answer of a search of the
      // other types still on its way is dropped.
      _complete = null;
      setState(() {
        _result = null;
        _loading = false;
      });
      _music.search(query);
      return;
    }
    _complete = complete;
    setState(() => _loading = true);
    // The matches show as each source answers (Apple Books long before
    // Open Library); the bar runs until the last.
    await for (final result
        in ref
            .read(lookupServiceProvider)
            .searchSteps(query, type: type, platform: _searchPlatform)) {
      if (!mounted || id != _request) return;
      setState(() {
        _result = result;
        _loading = !result.complete;
      });
      if (result.complete && !complete.isCompleted) complete.complete(result);
    }
  }

  Future<void> _open({LookupMatch? match}) async {
    var picked = match;
    if (match != null) {
      setState(() => _opening = match);
      // The row picked keeps showing this release, whatever is learned of
      // the song's others meanwhile.
      if (_isMusic) _music.hold(match.source);
      var source = ref.read(lookupServiceProvider).sourceOf(match.source);
      // Picked before every source answered: the search in flight brings
      // the rest of this match (for a book, Open Library's year), so it is
      // waited for rather than asked again.
      if (_result case final result? when !result.complete) {
        final full = await _complete?.future;
        if (!mounted) return;
        if (full != null) {
          final later = source?.sameMatch(match, full.matches);
          if (later != null) {
            picked = later;
            source = ref.read(lookupServiceProvider).sourceOf(later.source);
            setState(() => _opening = later);
          }
        }
      }
      if (source != null) {
        try {
          picked = await source.details(picked!);
        } on LookupException {
          // The search already had the essentials; the form opens with them.
        }
      }
      if (!mounted) return;
      setState(() => _opening = null);
      if (_searchPlatform case final platform?) {
        picked = picked!.copyWith(searchedPlatform: platform.name);
      }
    }
    if (widget.pick) {
      Navigator.pop(context, picked);
      return;
    }
    final saved = await openNewEntryForm(
      context,
      type: _type,
      title: _text,
      // "Fill in the details myself" keeps the switch's choice.
      kind: _isMusic ? _music.scope.kind : null,
      match: picked,
      tags: widget.initialTags,
    );
    if (!mounted) return;
    if (saved != null) {
      Navigator.pop(context, saved);
    } else {
      _music.hold(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final query = _text;
    final result = _result;
    final matches = _isMusic
        ? _music.current.matches
        : result?.matches ?? const <LookupMatch>[];
    final inArtist = _isMusic && _music.artist != null;
    // A finished music search has its own footer (Music search: match not
    // shown), an artist's songs too; an artist's albums keep the plain one.
    final musicSearch =
        _isMusic &&
        (!inArtist || _music.scope == MusicScope.songs) &&
        query.isNotEmpty &&
        _music.query.isNotEmpty;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return PopScope(
      // Back from a song's versions or an artist's list returns to the
      // results first.
      canPop: !_isMusic || !_music.canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _music.back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: widget.albumsOnly
                    ? 'Find online match'
                    : widget.pick
                    ? 'Look up again'
                    : 'New entry',
                onBack: () => Navigator.maybePop(context),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Title',
                      style: theme.textTheme.labelSmall!.copyWith(
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SearchField(
                      controller: _query,
                      hintText: 'Title',
                      autofocus: query.isEmpty,
                      textCapitalization: TextCapitalization.words,
                      onChanged: _onQueryChanged,
                    ),
                  ],
                ),
              ),
              if (!widget.albumsOnly)
                Padding(
                  // The tabs are 48 dp, the mockup's 44 plus the touch area, so
                  // the row starts 4 dp higher than its 8 dp gap.
                  padding: const EdgeInsets.only(top: 4),
                  child: ScrollingTabs<MediaType?>(
                    tabKeys: _tabKeys,
                    tabs: [
                      const ScrollingTabOption(null, 'All'),
                      for (final t in MediaType.values)
                        ScrollingTabOption(
                          t,
                          t.label,
                          dotColor: colors.forType(t),
                          lineColor: colors.forType(t),
                        ),
                    ],
                    selected: _type,
                    onChanged: _pickType,
                  ),
                ),
              if (_type == MediaType.games)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: PlatformChip(
                    platform: _platform,
                    onTap: _choosePlatform,
                    onClear: () => _setPlatform(null),
                  ),
                ),
              if (_isMusic && !widget.albumsOnly)
                ChoiceChips<MusicScope>(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  options: [
                    for (final scope in MusicScope.values)
                      ChoiceChipOption(scope, scope.label),
                  ],
                  selected: _music.scope,
                  onChanged: _music.setScope,
                ),
              // A thin line under the chips while a lookup is pending or in
              // flight, so refining a query never blanks the rows.
              SizedBox(
                height: 2,
                child:
                    (_loading || (_isMusic && _music.current.searching)) &&
                        query.isNotEmpty
                    ? Semantics(
                        label: 'Looking up',
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          backgroundColor: Colors.transparent,
                          color: AccentColors.of(context).progress,
                        ),
                      )
                    : null,
              ),
              Expanded(
                child: query.isEmpty
                    ? const SizedBox.shrink()
                    : _isMusic
                    ? MusicResults(
                        music: _music,
                        openingSource: _opening?.source,
                        onPick: _opening == null
                            ? (match) => _open(
                                // The year asked after the page came goes
                                // along, should the details not answer.
                                match: match.copyWith(
                                  released: _music.releasedOf(match),
                                ),
                              )
                            : null,
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        children: [
                          if (result == null ||
                              (!result.complete && result.matches.isEmpty))
                            LookupNotice('Looking up "$query"…', spinner: true)
                          else if (result.notConfigured)
                            LookupNotice(
                              _type == null
                                  ? 'Lookups are not set up on this build '
                                        '(no API keys).'
                                  : 'Lookups for ${_type!.label.toLowerCase()} '
                                        'are not set up on this build '
                                        '(no API key).',
                            )
                          else if (result.allFailed case final failure?)
                            LookupNotice(
                              failure == LookupFailure.offline
                                  ? 'Could not reach the lookup. Check your '
                                        'connection and try again.'
                                  : 'The lookup did not answer. Try again in a '
                                        'moment.',
                              onRetry: _lookUp,
                            )
                          else if (matches.isEmpty && result.partlyFailed)
                            LookupNotice(
                              'Some lookups could not be reached, so a match '
                              'may be missing. Try again in a moment.',
                              onRetry: _lookUp,
                            )
                          else if (matches.isEmpty)
                            LookupNotice(switch ((_type, _searchPlatform)) {
                              (null, _) => 'No matches for "$query".',
                              (_, final platform?) =>
                                'No games called that on ${platform.name}.',
                              (final type?, null) =>
                                'No matches among ${type.label.toLowerCase()}.',
                            })
                          else ...[
                            const SectionHeading(
                              'Is it one of these?',
                              padding: EdgeInsets.fromLTRB(0, 14, 0, 2),
                            ),
                            for (final match in matches)
                              _MatchRow(
                                match: match,
                                platform: _searchPlatform?.name,
                                opening: _opening == match,
                                onTap: _opening == null
                                    ? () => _open(match: match)
                                    : null,
                              ),
                            if (result.partlyFailed)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(
                                  'Some lookups could not be reached.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall!.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
              ),
              if (musicSearch && keyboardOpen)
                // The footer of a music search hides while the keyboard is
                // open; it is back once the results are scrolled or the
                // keyboard closes.
                const SizedBox.shrink()
              else if (musicSearch && _music.current.loaded)
                _MusicFooter(
                  music: _music,
                  onFill: widget.pick || _opening != null
                      ? null
                      : () => _open(),
                  fillOffered: !widget.pick,
                )
              else if (!widget.pick)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (matches.isNotEmpty) ...[
                        Text(
                          'Not listed?',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 6),
                      ],
                      AppButton(
                        label: 'Fill in the details myself',
                        kind: AppButtonKind.outline,
                        onPressed: _opening == null ? () => _open() : null,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The footer under a finished music search (Add / edit entry › Music
/// search: match not shown; Extended search: more results, … nothing more):
/// "Match not shown?" over Extended search and Fill in myself; once the
/// extended search was asked its button is gone until the query or the
/// scope changes, and over the extended songs only "Not listed?" and Fill in
/// myself are left. Look up again has no Fill in myself.
class _MusicFooter extends StatelessWidget {
  const _MusicFooter({
    required this.music,
    required this.onFill,
    required this.fillOffered,
  });

  final MusicLookupController music;
  final VoidCallback? onFill;
  final bool fillOffered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = music.current;
    final offered = music.offersExtended;
    final searching = list.extended == ExtendedSearch.searching;
    final label = switch (list.extended) {
      ExtendedSearch.none => 'Extended search found nothing more.',
      ExtendedSearch.more => 'Still not listed?',
      ExtendedSearch.failed => switch (list.extendedFailure) {
        LookupFailure.offline =>
          'Extended search could not connect. Check your connection.',
        LookupFailure.notConfigured =>
          'Extended search is not set up on this build.',
        _ => 'Extended search did not answer. Try again in a moment.',
      },
      _ => music.isExtended ? 'Not listed?' : 'Match not shown?',
    };
    final fill = AppButton(
      label: offered || music.isExtended
          ? 'Fill in myself'
          : 'Fill in the details myself',
      kind: AppButtonKind.outline,
      onPressed: onFill,
    );
    final extended = AppButton(
      label: searching ? 'Searching…' : 'Extended search',
      kind: AppButtonKind.outline,
      onPressed: searching ? null : music.extendedSearch,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
          if (offered || fillOffered) const SizedBox(height: 6),
          if (offered && fillOffered)
            Row(
              children: [
                Expanded(child: extended),
                const SizedBox(width: 8),
                Expanded(child: fill),
              ],
            )
          else if (offered)
            extended
          else if (fillOffered)
            fill,
        ],
      ),
    );
  }
}

/// A centered muted line for the states without rows, with a spinner
/// while looking up, or a "Try again" after a failure.
class _MatchRow extends StatelessWidget {
  const _MatchRow({
    required this.match,
    required this.onTap,
    this.platform,
    this.opening = false,
  });

  final LookupMatch match;

  /// The platform the search ran on: named first, the others counted
  /// ("Super Nintendo and 3 more"), as the year is that platform's.
  final String? platform;
  final VoidCallback? onTap;

  /// The full details are being fetched for this row.
  final bool opening;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final kind = match.type == MediaType.music
        ? (match.album == null ? 'Album' : 'Song')
        : match.type.singular;
    final year = match.released?.year;
    final platforms = {...match.platforms.map(normalizePlatform)};
    final others = platforms.length - 1;
    final subtitle = [
      ?match.creator,
      ?match.album,
      if (platform != null && platforms.contains(platform))
        others > 0 ? '$platform and $others more' : platform!
      else if (match.platforms.isNotEmpty)
        match.platforms.join(', '),
    ].where((s) => s.isNotEmpty).join(' · ');
    return RowInkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.divider)),
        ),
        child: Row(
          children: [
            CachedImage(
              url: match.coverUrl,
              width: 44,
              height: match.type == MediaType.music ? 44 : 66,
              borderRadius: BorderRadius.circular(8),
              placeholder: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: theme.colorScheme.outline),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TypeKicker(
                    [kind, if (year != null) '$year'].join(' · ').toUpperCase(),
                    type: match.type,
                    style: theme.textTheme.labelSmall!.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Two lines, so a long title keeps the part that tells
                  // it from the others ("The Last of Us: Left Behind").
                  Text(
                    match.title,
                    style: theme.textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall!.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (opening)
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AccentColors.of(context).progress,
                ),
              )
            else
              StrokeIcon(AppIcons.chevronRight, size: 18, color: colors.muted),
          ],
        ),
      ),
    );
  }
}
