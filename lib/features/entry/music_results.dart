import 'package:material_ui/material_ui.dart';

import '../../data/lookup/lookup_failure.dart';
import '../../data/lookup/lookup_match.dart';
import '../../data/lookup/music_lookup.dart';
import '../../data/lookup/song_groups.dart';
import '../../data/models/media_type.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/lookup_notice.dart';
import '../../widgets/ring_spinner.dart';
import '../../widgets/row_ink_well.dart';
import '../../widgets/search_field.dart';
import '../../widgets/section_heading.dart';
import 'music_lookup_controller.dart';
import '../../widgets/type_kicker.dart';

/// 9800 as "9,800".
String groupedCount(int n) {
  final digits = '$n';
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return '$out';
}

/// The music lookup's count line. A search: "412 albums", "24 songs, best
/// match first" and, while a song's releases are being checked, "24 songs ·
/// Checking releases…". An artist's list: "Ghost · 38 albums, newest first";
/// "The Weeknd · Loading songs… 180 of 412" until the songs are all in, then
/// "The Weeknd · 412 songs", with "2 match" or "No matches" after it while
/// they are filtered. A song's versions: "The Hills · 3 versions", or "2
/// versions so far".
String musicCountLine(MusicLookupController music, MusicScope scope) {
  final list = music.of(scope);
  final shown = list.matches.length;
  final artist = music.artist;
  if (scope == MusicScope.songs) return _songCountLine(music, list);
  if (artist == null) {
    final total = (list.total ?? shown) < shown ? shown : (list.total ?? shown);
    return '${groupedCount(total)} ${scope.noun(total)}';
  }
  return switch (list.total) {
    final total? =>
      '${artist.name} · ${groupedCount(total)} ${scope.noun(total)}, '
          'newest first',
    null => '${artist.name} · ${scope.noun(2)}, newest first',
  };
}

String _songCountLine(MusicLookupController music, MusicListState list) {
  final noun = MusicScope.songs.noun;
  if (music.versions case final song?) {
    final n = song.found.length;
    return '${song.title} · $n version${n == 1 ? '' : 's'}'
        '${song.settled ? '' : ' so far'}';
  }
  final artist = music.artist;
  if (artist == null) {
    final n = list.songCount;
    final songs = '${groupedCount(n)} ${noun(n)}';
    return list.checking
        ? '$songs · Checking releases…'
        : n == 1
        ? songs
        : '$songs, best match first';
  }
  final n = list.groups.length;
  if (loadingSongs(music)) {
    final total = list.total;
    return [
      '${artist.name} · Loading songs…',
      if (n > 0) groupedCount(total == null ? n : list.matches.length),
      if (n > 0 && total != null) 'of ${groupedCount(total)}',
    ].join(' ');
  }
  final found = music.songs.length;
  return [
    artist.name,
    '${groupedCount(n)} ${noun(n)}${list.next == null ? '' : ' so far'}',
    if (music.filter.trim().isNotEmpty)
      found == 0 ? 'No matches' : '${groupedCount(found)} match',
  ].join(' · ');
}

/// Whether more of an artist's songs are on their way.
bool loadingSongs(MusicLookupController music) {
  final list = music.of(MusicScope.songs);
  return music.artist != null && list.next != null && !list.moreFailed;
}

/// A music row's label: "Album", "EP" or "Single" as the lookup calls the
/// record, "Song" for a song.
String musicRowKind(LookupMatch match) {
  if (match.album != null) return 'Song';
  return switch (match.recordType) {
    'ep' => 'EP',
    'single' => 'Single',
    _ => 'Album',
  };
}

/// The results of the music lookup (Add / edit entry › Music search:
/// albums, … an artist's albums; New entry: song results, versions grouped;
/// … song versions; … one artist's songs, filtered; … extended results): the
/// Albums and the Songs list as two pages, so a swipe sideways flips the switch
/// as a tap on it does.
class MusicResults extends StatefulWidget {
  const MusicResults({
    super.key,
    required this.music,
    required this.onPick,
    this.openingSource,
  });

  final MusicLookupController music;

  /// A row was tapped; null while a pick is being fetched.
  final ValueChanged<LookupMatch>? onPick;

  /// The lookup id of the row being fetched in full, which shows a spinner.
  final String? openingSource;

  /// How near its end the list asks for the next page: about three rows.
  static const moreWithin = 3 * MusicRow.minHeight;

  @override
  State<MusicResults> createState() => _MusicResultsState();
}

class _MusicResultsState extends State<MusicResults> {
  late final _pages = PageController(initialPage: widget.music.scope.index);

  @override
  void initState() {
    super.initState();
    widget.music.addListener(_follow);
  }

  @override
  void didUpdateWidget(MusicResults old) {
    super.didUpdateWidget(old);
    if (old.music != widget.music) {
      old.music.removeListener(_follow);
      widget.music.addListener(_follow);
    }
  }

  @override
  void dispose() {
    widget.music.removeListener(_follow);
    _pages.dispose();
    super.dispose();
  }

  /// The switch was tapped: the pages slide to its list.
  void _follow() {
    if (!_pages.hasClients) return;
    final at = widget.music.scope.index;
    if (_pages.page?.round() == at) return;
    _pages.animateToPage(at, duration: AppMotion.slide, curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    return PageView(
      controller: _pages,
      onPageChanged: (page) => widget.music.setScope(MusicScope.values[page]),
      children: [
        for (final scope in MusicScope.values)
          _MusicListPage(
            music: widget.music,
            scope: scope,
            onPick: widget.onPick,
            openingSource: widget.openingSource,
          ),
      ],
    );
  }
}

class _MusicListPage extends StatefulWidget {
  const _MusicListPage({
    required this.music,
    required this.scope,
    required this.onPick,
    required this.openingSource,
  });

  final MusicLookupController music;
  final MusicScope scope;
  final ValueChanged<LookupMatch>? onPick;
  final String? openingSource;

  @override
  State<_MusicListPage> createState() => _MusicListPageState();
}

class _MusicListPageState extends State<_MusicListPage>
    with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();

  /// How many rows the list held when it was last laid out. A page that
  /// was remembered lands at once, before the list has grown on screen,
  /// and a scroll that same frame still reports the old distance to the
  /// end; it must not ask for yet another page.
  int _rowsLaidOut = -1;

  /// The songs as last listed, and the list they were in ([_keepPlace]).
  List<String> _order = const [];
  Object? _orderOf;
  final _songKeys = <String, GlobalKey>{};

  /// Songs can come in above the ones on screen, as the list is ranked and
  /// sectioned over all its pages: the scroll moves along, so the row under
  /// a finger stays there. [order] is the songs of the list [of] as they are
  /// about to be laid out.
  void _keepPlace(Object of, List<String> order) {
    final (before, same) = (_order, of == _orderOf);
    _order = order;
    _orderOf = of;
    if (!same) {
      _songKeys.clear();
      return;
    }
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    final viewport = context.findRenderObject();
    for (final (was, song) in before.indexed) {
      final row = _songKeys[song]?.currentContext?.findRenderObject();
      if (row is! RenderBox || !row.attached || !row.hasSize) continue;
      if (row.localToGlobal(Offset.zero, ancestor: viewport).dy < 0) continue;
      final now = order.indexOf(song);
      // The first song in view: at the list's top it gives way.
      if (was > 0 && now >= 0 && now != was) {
        _scroll.position.correctBy((now - was) * row.size.height);
      }
      return;
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Asks the next page when the list is about three rows from its end,
  /// also when what is listed does not fill the screen.
  void _moreWhenNearEnd() {
    if (!mounted || !_scroll.hasClients || _listsVersions) return;
    _rowsLaidOut = widget.music.of(widget.scope).matches.length;
    if (_scroll.position.extentAfter < MusicResults.moreWithin) {
      widget.music.more(of: widget.scope);
    }
  }

  /// A song's versions are listed, all there are so far: its end asks for
  /// nothing.
  bool get _listsVersions =>
      widget.scope == MusicScope.songs && widget.music.versions != null;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: widget.music,
      builder: (context, _) => _list(context),
    );
  }

  Widget _list(BuildContext context) {
    final music = widget.music;
    final scope = widget.scope;
    final list = music.of(scope);
    final artist = music.artist;
    final songs = scope == MusicScope.songs;
    WidgetsBinding.instance.addPostFrameCallback((_) => _moreWhenNearEnd());

    VoidCallback? pick(LookupMatch match) => switch (widget.onPick) {
      final pick? => () => pick(match),
      null => null,
    };
    Widget row(LookupMatch match) => MusicRow(
      match: match,
      year: music.releasedOf(match)?.year,
      detail: [
        if (artist == null) ?match.creator,
        if (songs) ?match.album,
      ].where((s) => s.isNotEmpty).join(' · '),
      opening: widget.openingSource == match.source,
      onTap: pick(match),
    );
    final versions = songs ? music.versions : null;

    final head = <Widget>[
      if (songs && music.isExtended || list.catalog == MusicCatalog.extended)
        _ExtendedBanner(onBack: music.backToStandard),
      if (versions != null)
        _BackLink(
          artist == null
              ? 'All results for “${music.query}”'
              : 'Back to all songs',
          onTap: music.closeVersions,
        )
      else if (artist != null)
        _BackLink('All results for “${music.query}”', onTap: music.closeArtist),
      // What the extended search added, above the paged list (at its end
      // it would never be seen); no row says where it came from.
      if (artist == null &&
          list.loaded &&
          list.failure == null &&
          list.extra.isNotEmpty) ...[
        const SectionHeading(
          'More results',
          padding: EdgeInsets.fromLTRB(0, 16, 0, 2),
        ),
        for (final match in list.extra) row(match),
      ],
      if (list.failure case final failure?)
        LookupNotice(switch (failure) {
          LookupFailure.notConfigured =>
            'Lookups for music are not set up on this build (no API key).',
          LookupFailure.offline =>
            'Could not reach the lookup. Check your connection and try '
                'again.',
          _ => 'The lookup did not answer. Try again in a moment.',
        }, onRetry: failure == LookupFailure.notConfigured ? null : music.retry)
      else if (!list.loaded && !list.searching)
        // The list not looked at yet: asked when it is first shown.
        const SizedBox.shrink()
      else if (!list.loaded)
        LookupNotice(
          'Looking up ${artist == null ? '"${music.query}"' : artist.name}…',
          spinner: true,
        )
      else if (songs)
        ..._songHead(context, music, list)
      else ...[
        if (artist == null && music.artists.isNotEmpty) ...[
          const SectionHeading(
            'Artists',
            padding: EdgeInsets.fromLTRB(0, 16, 0, 2),
          ),
          for (final hit in music.artists)
            _ArtistRow(
              artist: hit,
              scope: scope,
              onTap: () => music.openArtist(hit),
            ),
        ],
        if (list.matches.isEmpty)
          _NoneListed(music, scope)
        else
          _CountLine(musicCountLine(music, scope)),
      ],
    ];
    final listed = list.loaded && list.failure == null;
    final rows = <Widget Function()>[
      if (!listed)
        ...const []
      else if (versions != null) ...[
        for (final version in versions.versions)
          () => _VersionRow(
            match: version,
            badge: versions.badgeOf(version),
            opening: widget.openingSource == version.source,
            // The form gets the song's own title, as from its row.
            onTap: pick(version.copyWith(title: songTitle(version.title))),
          ),
        if (!versions.settled)
          () => const _LookingRow('Looking for more releases…'),
      ] else if (songs)
        ..._songRows(music, pick)
      else
        for (final match in list.matches) () => row(match),
    ];
    final tail = !listed || list.matches.isEmpty || versions != null
        ? null
        : list.moreFailed
        ? LookupNotice('Could not load more.', onRetry: music.retry)
        : list.loadingMore && !(songs && artist != null)
        ? const _LoadingMore()
        : null;
    final shown = (list.epoch, versions?.key);
    if (songs) {
      _keepPlace((
        shown,
        music.filter,
      ), versions != null ? const [] : [for (final s in music.songs) s.key]);
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollUpdateNotification &&
            notification.depth == 0 &&
            _rowsLaidOut == list.matches.length &&
            !_listsVersions &&
            notification.metrics.axis == Axis.vertical &&
            notification.metrics.extentAfter < MusicResults.moreWithin) {
          music.more(of: scope);
        }
        return false;
      },
      child: ListView.builder(
        // A new list starts at its top; back from a song's versions the
        // list is where it was left.
        key: PageStorageKey(shown),
        controller: _scroll,
        // The footer under the list hides while the keyboard is open:
        // scrolling the results closes it and brings the footer back.
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        itemCount: head.length + rows.length + (tail == null ? 0 : 1),
        itemBuilder: (context, index) {
          if (index < head.length) return head[index];
          final at = index - head.length;
          if (at >= rows.length) return tail!;
          return rows[at]();
        },
      ),
    );
  }

  /// What stands above the songs: a search's artists and count (the count
  /// first in the extended results), an artist's count and the filter.
  List<Widget> _songHead(
    BuildContext context,
    MusicLookupController music,
    MusicListState list,
  ) {
    final artist = music.artist;
    if (music.versions != null) {
      return [
        // The last row turns while more are looked for ([_LookingRow]).
        _CountLine(musicCountLine(music, widget.scope), underLink: true),
      ];
    }
    final loading = loadingSongs(music);
    final count = list.groups.isEmpty && !loading
        ? _NoneListed(music, widget.scope)
        : _CountLine(
            musicCountLine(music, widget.scope),
            waiting: loading || (artist == null && list.checking),
            underLink: artist != null,
          );
    if (artist != null) {
      return [
        count,
        if (list.groups.isNotEmpty || loading)
          _SongFilter(key: ValueKey(artist.source), music: music),
      ];
    }
    final artists = [
      for (final hit in music.artists)
        _ArtistRow(
          artist: hit,
          scope: widget.scope,
          onTap: () => music.openArtist(hit),
        ),
    ];
    return music.isExtended ? [count, ...artists] : [...artists, count];
  }

  /// The songs: one row each, under its section's label in an artist's list.
  List<Widget Function()> _songRows(
    MusicLookupController music,
    VoidCallback? Function(LookupMatch match) pick,
  ) {
    final artist = music.artist;
    final songs = music.songs;
    return [
      for (final (i, song) in songs.indexed) ...[
        if (artist != null && (i == 0 || songs[i - 1].section != song.section))
          () => SectionHeading(song.section.label),
        () => MusicRow(
          key: _songKeys.putIfAbsent(song.key, GlobalKey.new),
          match: song.row,
          year: song.shown.released?.year,
          detail: [
            if (artist == null) ?song.shown.creator,
            ?song.shown.album,
          ].where((s) => s.isNotEmpty).join(' · '),
          opening: widget.openingSource == song.shown.source,
          onTap: pick(song.row),
          versions: song.settled && song.found.length > 1
              ? song.found.length
              : null,
          onVersions: () => music.openVersions(song),
        ),
      ],
      if (artist != null &&
          music.filter.trim().isNotEmpty &&
          loadingSongs(music))
        () => const _LookingRow('Still loading, more may match…'),
    ];
  }
}

/// The line that counts what is listed ([musicCountLine]), after a spinner
/// while it is [waiting] for more.
class _CountLine extends StatelessWidget {
  const _CountLine(this.text, {this.waiting = false, this.underLink = false});

  final String text;
  final bool waiting;

  /// Right under a [_BackLink], whose touch area is gap enough.
  final bool underLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(0, underLink ? 0 : 12, 0, 6),
      child: Row(
        children: [
          if (waiting) ...[const RingSpinner(), const SizedBox(width: 8)],
          Expanded(
            child: Semantics(
              header: true,
              liveRegion: waiting,
              child: Text(
                text,
                style: theme.textTheme.bodyMedium!.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: LibraryColors.of(context).muted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "No songs called that." in place of the count of an empty list.
class _NoneListed extends StatelessWidget {
  const _NoneListed(this.music, this.scope);

  final MusicLookupController music;
  final MusicScope scope;

  @override
  Widget build(BuildContext context) {
    final artist = music.artist;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        artist == null
            ? 'No ${scope.noun(2)} called that.'
            : 'No ${scope.noun(2)} listed for ${artist.name}.',
        style: Theme.of(context).textTheme.bodyMedium!
            .copyWith(color: LibraryColors.of(context).muted),
      ),
    );
  }
}

/// "Extended results" over the second catalog's songs, with the way back to
/// the standard ones (New entry: extended results).
class _ExtendedBanner extends StatelessWidget {
  const _ExtendedBanner({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelMedium!.copyWith(fontSize: 14.5);
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      padding: const EdgeInsets.only(left: 14, right: 6),
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Extended results', style: style),
              ),
            ),
          ),
          TextButton(
            onPressed: onBack,
            style: TextButton.styleFrom(
              foregroundColor: AccentColors.of(context).link,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: style,
            ),
            child: const Text('Back to standard'),
          ),
        ],
      ),
    );
  }
}

/// The filter over an artist's songs (New entry: one artist's songs,
/// filtered). It keeps its words while a song's versions are looked at.
class _SongFilter extends StatefulWidget {
  const _SongFilter({super.key, required this.music});

  final MusicLookupController music;

  @override
  State<_SongFilter> createState() => _SongFilterState();
}

class _SongFilterState extends State<_SongFilter> {
  late final _words = TextEditingController(text: widget.music.filter);

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.music.artist?.name ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: SearchField(
        controller: _words,
        hintText: 'Filter $name’s songs',
        clearTooltip: 'Clear the filter',
        onChanged: widget.music.setFilter,
      ),
    );
  }
}

/// The last row of a list that is still growing: "Looking for more
/// releases…", "Still loading, more may match…".
class _LookingRow extends StatelessWidget {
  const _LookingRow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = LibraryColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.divider)),
      ),
      child: Row(
        children: [
          const RingSpinner(),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                fontSize: 14,
                fontStyle: FontStyle.italic,
                color: colors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A release in the list of a song's versions: "ALBUM · 2015" with its
/// badge, the album's name and how long the song is on it.
class _VersionRow extends StatelessWidget {
  const _VersionRow({
    required this.match,
    required this.badge,
    required this.onTap,
    required this.opening,
  });

  final LookupMatch match;
  final String? badge;
  final VoidCallback? onTap;
  final bool opening;

  @override
  Widget build(BuildContext context) {
    final length = match.duration;
    return MusicRow(
      match: match,
      kind: 'Album',
      title: match.album,
      year: match.released?.year,
      badge: badge,
      detail: length == null
          ? ''
          : '${length.inMinutes}:'
                '${'${length.inSeconds % 60}'.padLeft(2, '0')}',
      opening: opening,
      onTap: onTap,
    );
  }
}

/// What a release is, after the small line over its name: "Original" on the
/// accent, the others ("Compilation", "Live") on gray.
class ReleaseBadge extends StatelessWidget {
  const ReleaseBadge(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final accents = AccentColors.of(context);
    final colors = LibraryColors.of(context);
    final original = label == SongGroup.originalBadge;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: original ? accents.accent : colors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: Theme.of(context).textTheme.labelSmall!.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          height: 1.4,
          color: original ? accents.onAccent : colors.muted,
        ),
      ),
    );
  }
}

/// "‹ All results for “ghost”" above an artist's list or a song's versions.
class _BackLink extends StatelessWidget {
  const _BackLink(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AccentColors.of(context).link;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        button: true,
        child: RowInkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StrokeIcon(AppIcons.back, size: 16, color: accent),
                const SizedBox(width: 2),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium!.copyWith(
                      fontSize: 14,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A matching artist above a music search's rows: the round photo, the
/// name, "Artist · 38 albums", and "All albums ›" or "All songs ›" by the
/// switch; it opens the artist's list.
class _ArtistRow extends StatelessWidget {
  const _ArtistRow({
    required this.artist,
    required this.scope,
    required this.onTap,
  });

  final ArtistHit artist;
  final MusicScope scope;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final accent = AccentColors.of(context).link;
    final albums = artist.albums;
    return Semantics(
      button: true,
      child: RowInkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.divider)),
          ),
          child: Row(
            children: [
              CachedImage(
                url: artist.pictureUrl,
                width: 52,
                height: 52,
                shape: BoxShape.circle,
                placeholder: Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: theme.colorScheme.outline),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      artist.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      albums == null
                          ? 'Artist'
                          : 'Artist · ${groupedCount(albums)} '
                                '${MusicScope.albums.noun(albums)}',
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'All ${scope.noun(2)}',
                style: theme.textTheme.labelMedium!.copyWith(
                  fontSize: 14,
                  color: accent,
                ),
              ),
              const SizedBox(width: 2),
              StrokeIcon(AppIcons.chevronRightBold, size: 16, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of the music lookup: the square cover, "Album · 2025" (or EP,
/// Single, Song) in the music color with its [badge], the title on one line,
/// then [detail] (the artist in a search, the album for a song) when there is
/// any. A song with more than one release ends in "3 versions ›", a button of
/// its own.
class MusicRow extends StatelessWidget {
  const MusicRow({
    super.key,
    required this.match,
    required this.onTap,
    this.year,
    this.detail = '',
    this.opening = false,
    this.kind,
    this.title,
    this.badge,
    this.versions,
    this.onVersions,
  });

  final LookupMatch match;

  /// In place of the match's own kind and title.
  final String? kind;
  final String? title;

  /// What the release is among a song's versions.
  final String? badge;

  /// How many releases the song is on, when it is known and more than one;
  /// [onVersions] lists them.
  final int? versions;
  final VoidCallback? onVersions;

  /// The album's year; it can come a moment after the row.
  final int? year;
  final String detail;
  final VoidCallback? onTap;

  /// The full details are being fetched for this row.
  final bool opening;

  static const minHeight = 72.0;
  static const coverSize = 56.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return RowInkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: minHeight),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.divider)),
        ),
        child: Row(
          children: [
            CachedImage(
              url: match.coverUrl,
              width: coverSize,
              height: coverSize,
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
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: TypeKicker(
                          [
                            kind ?? musicRowKind(match),
                            if (year != null) '$year',
                          ].join(' · ').toUpperCase(),
                          type: MediaType.music,
                          style: theme.textTheme.labelSmall!.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (badge case final badge?) ...[
                        const SizedBox(width: 8),
                        ReleaseBadge(badge),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title ?? match.title,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      detail,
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
            else if (versions case final versions?)
              _VersionsLink(count: versions, onTap: onVersions)
            else
              StrokeIcon(AppIcons.chevronRight, size: 18, color: colors.muted),
          ],
        ),
      ),
    );
  }
}

/// "3 versions ›" at the end of a song's row.
class _VersionsLink extends StatelessWidget {
  const _VersionsLink({required this.count, required this.onTap});

  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final link = AccentColors.of(context).link;
    return Semantics(
      button: true,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 4),
              Text(
                '$count versions',
                style: Theme.of(context).textTheme.labelMedium!
                    .copyWith(fontSize: 14.5, color: link),
              ),
              const SizedBox(width: 4),
              StrokeIcon(AppIcons.chevronRightBold, size: 14, color: link),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Loading more…" at the list's end while the next page is on its way.
class _LoadingMore extends StatelessWidget {
  const _LoadingMore();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return Semantics(
      liveRegion: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colors.muted,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Loading more…',
              style: theme.textTheme.bodyMedium!.copyWith(
                fontSize: 14,
                color: colors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
