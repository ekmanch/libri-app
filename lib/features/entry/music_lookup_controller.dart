import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../data/lookup/lookup_failure.dart';
import '../../data/lookup/lookup_match.dart';
import '../../data/lookup/lookup_service.dart';
import '../../data/lookup/music_lookup.dart';
import '../../data/lookup/song_groups.dart';
import '../../data/lookup/text_clean.dart';
import '../../data/models/released.dart';

/// Where a list's extended search stands (Add / edit entry › Music search:
/// match not shown; Extended search: more results, … nothing more; New
/// entry: extended results). For albums it adds rows; for songs it replaces
/// the list, so only [idle], [searching] and [failed] are a song list's.
enum ExtendedSearch {
  /// Not asked for this query and scope: the button is offered.
  idle,

  /// The second catalog is being asked ("Searching…").
  searching,

  /// It added rows under "More results".
  more,

  /// It found nothing the first search had not shown.
  none,

  /// It could not be asked; the button stays, to try again.
  failed,
}

/// One of the music lookup's lists (albums, songs) as it stands.
class MusicListState {
  MusicListState([this.catalog = MusicCatalog.standard]);

  /// The catalog the list is read from.
  final MusicCatalog catalog;

  /// The matches so far, every page asked: the rows of an album list. A
  /// song list shows them as [groups].
  List<LookupMatch> matches = const [];

  /// The rows of a song list: the songs with their releases, best match
  /// first in a search, by section in an artist's list.
  List<SongGroup> groups = const [];

  /// Some of [groups] still wait for the date and the kind of a release
  /// ("Checking releases…").
  bool checking = false;

  /// How many the whole list holds, when known: the source's total for a
  /// search or an artist's albums.
  int? total;

  /// Where the next page starts, or null at the end.
  int? next;

  /// A first page has been answered for the rows shown (they may be an
  /// older query's while [searching]).
  bool loaded = false;

  /// The first page is on its way.
  bool searching = false;

  /// A later page is on its way ("Loading more…").
  bool loadingMore = false;

  /// The last later page failed; nothing more is asked until a retry.
  bool moreFailed = false;

  /// Why the first page failed, or null.
  LookupFailure? failure;

  /// Changes each time the rows are replaced, so the list can start again
  /// at its top; no two lists share one.
  int epoch = _newEpoch();

  static int _epochs = 0;
  static int _newEpoch() => ++_epochs;

  /// Counts what was asked, so an answer to an older ask is dropped.
  int _generation = 0;

  /// The songs the source's own title-and-artist search found.
  Set<String> _fieldHits = const {};

  /// What the rows shown were asked for: the words they are ranked by, and
  /// whether they are one artist's.
  String _query = '';
  bool _ofArtist = false;

  /// The extended search of this list: asked once per query and scope.
  ExtendedSearch extended = ExtendedSearch.idle;

  /// What the extended search added to an album list: the rows the first
  /// search had not shown, listed above it under "More results".
  List<LookupMatch> extra = const [];

  /// Why the extended search failed, while [extended] says it did.
  LookupFailure? extendedFailure;

  /// Counts the extended searches dropped, so a late answer is too.
  int _extendedRun = 0;

  void _dropExtended() {
    _extendedRun++;
    extended = ExtendedSearch.idle;
    extra = const [];
    extendedFailure = null;
  }

  /// The list is not shown again: what is on its way for it is dropped.
  void _drop() {
    _generation++;
    _dropExtended();
  }

  /// How many songs the list holds: the rows once every page is in, until
  /// then the source's count less the hits that were another's version.
  int get songCount => next == null || total == null
      ? groups.length
      : max(groups.length, total! - (matches.length - groups.length));
}

/// The state of the music lookup (Add / edit entry › Music search: albums,
/// … songs, … an artist's albums, … an artist's songs), with the rules of
/// the desktop app (DESIGN.md 10c): pages of [musicPageSize], a page under
/// half full followed by the next at once, and what the rows came without
/// asked album by album, stopped when another search starts.
///
/// Songs are listed once each with their releases behind them
/// ([SongGroup]): ranked in a search, by section in an artist's list, which
/// loads whole. A song's original and its versions are told only once every
/// release's date and kind is known. Extended search swaps the song list
/// for the second catalog's until [backToStandard].
///
/// The Albums and the Songs list live side by side, so a swipe between
/// them shows each as it was left; the one not looked at is asked only
/// when it is first shown.
class MusicLookupController extends ChangeNotifier {
  MusicLookupController(this._service, {this.scope = MusicScope.albums});

  final LookupService _service;

  /// The list shown: the form's "Album or song".
  MusicScope scope;

  /// The search typed, trimmed.
  String query = '';

  /// The artist whose albums or songs are listed, or null in a search.
  ArtistHit? artist;

  /// The artists matching the search, best known first.
  List<ArtistHit> artists = const [];

  /// What the words typed over an artist's songs leave of them; empty for
  /// all.
  String filter = '';

  /// What the albums of the rows were asked for, by the album's lookup id:
  /// when it came out and what kind of record it is.
  final facts = <String, AlbumFacts>{};

  final _lists = {
    for (final scope in MusicScope.values) scope: MusicListState(),
  };

  /// The albums to ask about, in the order of the rows.
  final _factQueue = <String>[];

  /// The albums being asked about now.
  Set<String> _factsAsked = const {};

  /// The albums asked about for the lists shown, answered or not.
  final _factsTried = <String>{};
  bool _factsRunning = false;
  int _factsRun = 0;

  /// The song whose versions are listed ([SongGroup.key]).
  String? _versionsOf;

  /// The release the owner picked, which its row keeps showing.
  String? _held;

  /// The standard results as they were left, while the extended ones are
  /// shown in their place.
  ({MusicListState songs, ArtistHit? artist, List<ArtistHit> artists})?
  _standard;

  bool _disposed = false;

  MusicListState of(MusicScope scope) => _lists[scope]!;

  MusicListState get current => of(scope);

  /// The list being paged: the open artist's, else the search's.
  MusicList get list => switch (artist) {
    final artist? => MusicArtist.of(artist),
    null => MusicSearch(query),
  };

  /// The extended results are shown in place of the standard ones.
  bool get isExtended => _standard != null;

  MusicCatalog get _catalog =>
      isExtended ? MusicCatalog.extended : MusicCatalog.standard;

  /// The album a row's date is asked by: a song's album, an album itself.
  static String albumKey(LookupMatch match) =>
      match.albumSource ?? match.source;

  /// A row's date: its own, else its album's once asked.
  Released? releasedOf(LookupMatch match) =>
      match.released ?? facts[albumKey(match)]?.released;

  /// Looks [text] up (the typing has paused, or the type was picked). The
  /// rows on screen stay until the answer; a search for other words leaves
  /// an open artist and the extended results. The same search again asks
  /// only after a failure.
  void search(String text) {
    final wanted = text.trim();
    if (wanted.isEmpty) {
      query = '';
      artists = const [];
      _leave(null);
      _standard = null;
      _replaceLists();
      _notify();
      return;
    }
    if (wanted == query) {
      if (!current.loaded && !current.searching) unawaited(_load(scope));
      return;
    }
    if (_standard case final standard?) {
      _standard = null;
      _swapSongs(standard.songs);
    }
    query = wanted;
    _leave(null);
    for (final entry in [..._lists.entries]) {
      if (entry.key == scope) {
        // Kept on screen meanwhile; only what is on its way is dropped,
        // and what the extended search added for the old words.
        entry.value
          .._drop()
          ..checking = false
          ..loadingMore = false
          ..moreFailed = false
          ..next = null;
      } else {
        _replace(entry.key);
      }
    }
    _loadWithRemembered();
  }

  /// Asks the list shown again, after a failure.
  void retry() {
    final list = current;
    if (list.moreFailed) {
      more(retry: true);
    } else if (!list.searching) {
      unawaited(_load(scope));
    }
  }

  /// The switch, or a swipe: the other list, asked when not yet listed. The
  /// extended results are of songs: their Albums side is the standard
  /// search's, but for an artist opened in them.
  void setScope(MusicScope to) {
    if (to == scope) return;
    if (_standard case final standard?
        when to == MusicScope.albums &&
            (artist == null || standard.artist != null)) {
      _restoreStandard();
    }
    scope = to;
    _versionsOf = null;
    // The extended search was for the other list: its rows go, and the
    // button is back.
    for (final list in _lists.values) {
      list._dropExtended();
    }
    if (query.isNotEmpty && !current.loaded && !current.searching) {
      unawaited(_load(scope));
    } else {
      _loadRest();
      _notify();
    }
  }

  /// Whether Extended search is offered for the list shown: after every
  /// finished search, with or without rows, until it has been asked. An
  /// artist's songs offer it too; an artist's albums do not.
  bool get offersExtended =>
      !isExtended &&
      (artist == null || scope == MusicScope.songs) &&
      query.isNotEmpty &&
      current.loaded &&
      !current.searching &&
      current.failure == null &&
      (current.extended == ExtendedSearch.idle ||
          current.extended == ExtendedSearch.searching ||
          current.extended == ExtendedSearch.failed);

  /// Whether [a] and [b] are one record to the eye: the same title by the
  /// same artist, and for a song on the same album. The two catalogs share
  /// no ids.
  static bool sameRecord(LookupMatch a, LookupMatch b) =>
      sameTitle(a.title, b.title) &&
      sameTitle(a.creator ?? '', b.creator ?? '') &&
      sameTitle(a.album ?? '', b.album ?? '');

  /// Asks the second catalog once for the search and the list shown. Under
  /// Albums what the first search did not show is listed above it; the song
  /// list is replaced ([backToStandard] brings it back). Never automatic:
  /// only the Extended search button calls it.
  Future<void> extendedSearch() async {
    final list = current;
    if (!offersExtended || list.extended == ExtendedSearch.searching) return;
    final asked = MusicRequest(
      list: this.list,
      scope: scope,
      catalog: MusicCatalog.extended,
    );
    final run = ++list._extendedRun;
    list
      ..extended = ExtendedSearch.searching
      ..extendedFailure = null;
    _notify();
    var found = const <LookupMatch>[];
    var songs = const MusicPage();
    try {
      if (asked.scope == MusicScope.songs) {
        songs = await _service.musicPage(asked);
      } else {
        found = await _service.extendedMusic(query, asked.scope);
      }
    } on LookupException catch (e) {
      if (_disposed || run != list._extendedRun) return;
      list
        ..extended = ExtendedSearch.failed
        ..extendedFailure = e.failure;
      _notify();
      return;
    }
    if (_disposed || run != list._extendedRun) return;
    if (asked.scope == MusicScope.songs) {
      list.extended = ExtendedSearch.idle;
      _standard = (songs: list, artist: artist, artists: artists);
      _versionsOf = null;
      _stopFacts();
      _swapSongs(MusicListState(MusicCatalog.extended));
      _answer(current, asked, songs);
      return;
    }
    final fresh = <LookupMatch>[];
    for (final hit in found) {
      if (list.matches.any((m) => sameRecord(m, hit)) ||
          fresh.any((m) => sameRecord(m, hit))) {
        continue;
      }
      fresh.add(hit);
    }
    list
      ..extra = fresh
      ..extended = fresh.isEmpty ? ExtendedSearch.none : ExtendedSearch.more;
    _notify();
  }

  /// "Back to standard": the standard results as they were left.
  void backToStandard() {
    if (!isExtended) return;
    _restoreStandard();
    if (!current.loaded && !current.searching) {
      unawaited(_load(scope));
    } else {
      _loadRest();
      _notify();
    }
  }

  void _restoreStandard() {
    final standard = _standard!;
    _standard = null;
    _leave(standard.artist);
    artists = standard.artists;
    _swapSongs(standard.songs);
    if (of(MusicScope.albums).catalog == MusicCatalog.extended) {
      _replace(MusicScope.albums);
    }
    _regroup(standard.songs);
    _askFacts();
  }

  /// Lists only [hit]'s albums, newest first, or songs, by section.
  void openArtist(ArtistHit hit) => _setArtist(hit);

  /// Back from an artist to the search's results.
  void closeArtist() {
    if (artist == null) return;
    if (_standard case final standard?) {
      // The extended results were asked for this artist, or its albums are
      // shown: the results to go back to are the standard ones.
      if (standard.artist != null || scope == MusicScope.albums) {
        backToStandard();
        if (artist == null) return;
      }
    }
    _setArtist(null);
  }

  void _setArtist(ArtistHit? to) {
    _leave(to);
    _replaceLists();
    _loadWithRemembered();
  }

  /// Moves on to the results, or to an artist's list: what belonged to the
  /// list left goes.
  void _leave(ArtistHit? to) {
    if (artist != to) filter = '';
    artist = to;
    _versionsOf = null;
    _stopFacts();
  }

  /// Leaves of an artist's songs those whose title holds [text].
  void setFilter(String text) {
    if (text == filter) return;
    filter = text;
    _notify();
  }

  /// The songs listed: an artist's as the [filter] leaves them.
  List<SongGroup> get songs {
    final groups = of(MusicScope.songs).groups;
    return artist == null || filter.trim().isEmpty
        ? groups
        : [
            for (final group in groups)
              if (songTitleHolds(group, filter)) group,
          ];
  }

  /// The song whose versions are listed, or null. While a page is on its way
  /// that may bring another release, the list of them is not settled.
  SongGroup? get versions {
    if (scope != MusicScope.songs || _versionsOf == null) return null;
    final song = current.groups.where((g) => g.key == _versionsOf).firstOrNull;
    return current.loadingMore ? song?.unsettled : song;
  }

  /// "3 versions ›": lists the releases of [group] in place.
  void openVersions(SongGroup group) {
    _versionsOf = group.key;
    _notify();
  }

  /// Back from a song's versions to the list it is in.
  void closeVersions() {
    if (_versionsOf == null) return;
    _versionsOf = null;
    _notify();
  }

  /// Whether a step back stays in the lookup ([back]).
  bool get canGoBack => versions != null || artist != null;

  /// One step back: from a song's versions to its list, from an artist to
  /// the results.
  void back() => versions != null ? closeVersions() : closeArtist();

  /// The release with the id [source] was picked and is being opened: its
  /// row shows it, whatever turns out to be the original. Null lets go.
  void hold(String? source) {
    if (_held == source) return;
    _held = source;
    _regroup(of(MusicScope.songs));
    _notify();
  }

  void _swapSongs(MusicListState to) => _lists[MusicScope.songs] = to;

  void _replace(MusicScope scope) {
    _lists[scope]!._drop();
    _lists[scope] = MusicListState(_catalog);
  }

  void _replaceLists() => MusicScope.values.forEach(_replace);

  /// Asks the list shown, and fills the other one when its first page is
  /// remembered from earlier, so a swipe back to it shows it at once; a
  /// list never asked waits until it is first shown.
  void _loadWithRemembered() {
    for (final other in MusicScope.values) {
      if (other == scope) continue;
      final request = MusicRequest(list: list, scope: other, catalog: _catalog);
      if (_service.cachedMusicPage(request) case final page?) {
        of(other)._generation++;
        _answer(of(other), request, page);
      }
    }
    unawaited(_load(scope));
  }

  /// The next page of [of] (the list shown when null), when there is one
  /// and none is on its way. After a failed page only a [retry] asks.
  void more({MusicScope? of, bool retry = false}) {
    final scope = of ?? this.scope;
    final list = this.of(scope);
    if (list.next == null ||
        !list.loaded ||
        list.searching ||
        list.loadingMore ||
        (list.moreFailed && !retry)) {
      return;
    }
    unawaited(_load(scope, cursor: list.next!));
  }

  /// An artist's songs load to the last while they are shown: only then can
  /// they be counted, filtered and their originals told.
  void _loadRest() {
    if (artist != null && scope == MusicScope.songs) more();
  }

  Future<void> _load(MusicScope scope, {int cursor = 0}) async {
    final list = of(scope);
    final first = cursor == 0;
    final generation = first ? ++list._generation : list._generation;
    final request = MusicRequest(
      list: this.list,
      scope: scope,
      cursor: cursor,
      catalog: list.catalog,
    );
    var page = _service.cachedMusicPage(request);
    if (page == null) {
      if (first) {
        list.searching = true;
        list.failure = null;
      } else {
        list.loadingMore = true;
      }
      list.moreFailed = false;
      _notify();
      try {
        page = await _service.musicPage(request);
      } on LookupException catch (e) {
        if (_disposed || generation != list._generation) return;
        if (first) {
          list
            ..searching = false
            ..loaded = false
            ..matches = const []
            ..groups = const []
            ..total = null
            ..next = null
            ..failure = e.failure
            ..epoch = MusicListState._newEpoch();
          if (artist == null) artists = const [];
        } else {
          list
            ..loadingMore = false
            ..moreFailed = true;
        }
        _notify();
        return;
      }
      if (_disposed || generation != list._generation) return;
    }
    _answer(list, request, page);
  }

  /// A page: the first replaces the rows and the artists, a later one adds
  /// to them. Then what the rows came without is asked, and the next page
  /// when this one was short or an artist's songs are not all in.
  void _answer(MusicListState list, MusicRequest request, MusicPage page) {
    final first = request.cursor == 0;
    final rows = first
        ? page.matches
        : [
            ...list.matches,
            // A song search's first page holds more than its share.
            if (request.scope == MusicScope.songs)
              ...page.matches.where(
                (found) => list.matches.every((m) => m.source != found.source),
              )
            else
              ...page.matches,
          ];
    final shown = identical(list, of(request.scope));
    if (first) {
      list
        ..loaded = true
        ..searching = false
        ..failure = null
        ..epoch = MusicListState._newEpoch()
        .._ofArtist = request.list is MusicArtist
        .._query = query;
      if (artist == null && shown) artists = _withPhotos(page.artists);
    }
    if (list.extra.isNotEmpty) {
      // A later page may list what the extended search added.
      list.extra = [
        for (final hit in list.extra)
          if (!rows.any((m) => sameRecord(m, hit))) hit,
      ];
    }
    list
      ..matches = rows
      .._fieldHits = first
          ? page.fieldHits
          : {...list._fieldHits, ...page.fieldHits}
      ..loadingMore = false
      ..moreFailed = false
      ..next = page.next
      ..total = page.total ?? (page.next == null ? rows.length : null);
    if (request.scope == MusicScope.songs) _regroup(list);
    if (shown) _askFacts();
    _notify();
    if (request.scope != scope || !shown) return;
    if (artist != null && scope == MusicScope.songs) {
      _loadRest();
    } else if (page.matches.length < musicPageSize ~/ 2) {
      // Deezer drops what is not available from a page, so a short one may
      // not fill the list enough to scroll: the next comes at once.
      more();
    }
  }

  /// [found] with the photos of the standard results' artists of the same
  /// name: the second catalog has none.
  List<ArtistHit> _withPhotos(List<ArtistHit> found) => [
    for (final hit in found)
      switch (_standard?.artists
          .where((a) => sameTitle(a.name, hit.name))
          .firstOrNull) {
        final known? when hit.pictureUrl == null => ArtistHit(
          source: hit.source,
          name: hit.name,
          pictureUrl: known.pictureUrl,
          albums: hit.albums,
        ),
        _ => hit,
      },
  ];

  /// Whether a song's date and its release's kind are known, or its album
  /// was asked and does not say.
  bool _known(LookupMatch match) =>
      (match.released != null && match.recordType != null) ||
      facts.containsKey(albumKey(match));

  /// [match] with what its album says.
  LookupMatch _withFacts(LookupMatch match) => switch (facts[albumKey(match)]) {
    final known? => match.copyWith(
      released: match.released ?? known.released,
      recordType: match.recordType ?? known.recordType,
    ),
    null => match,
  };

  /// Makes a song list's rows of its matches and what is known of them.
  void _regroup(MusicListState list) {
    final groups = groupSongs(
      list.matches.map(_withFacts),
      known: _known,
      // An artist's songs are told apart only once all are in.
      complete: !list._ofArtist || (list.next == null && !list.searching),
      held: _held,
    );
    list.groups = list._ofArtist
        ? songsBySection(groups)
        : rankSongs(groups, list._query, fieldHits: list._fieldHits);
    _markChecking(list);
  }

  void _markChecking(MusicListState list) {
    final waiting = {..._factQueue, ..._factsAsked};
    list.checking = list.groups.any(
      (group) =>
          !group.settled &&
          group.hits.any((hit) => waiting.contains(albumKey(hit))),
    );
  }

  /// Queues the albums of the rows that came without a date (a song also
  /// without its release's kind), in the order of the rows, the list shown
  /// first; each is asked once a search.
  void _askFacts() {
    final songs = of(MusicScope.songs);
    final wanted = {
      MusicScope.albums: [
        for (final match in of(MusicScope.albums).matches)
          if (match.released == null) match,
      ],
      MusicScope.songs: [
        for (final group in songs.groups)
          for (final hit in group.hits)
            if (!_known(hit)) hit,
      ],
    };
    final keys = {
      ...wanted[scope]!.map(albumKey),
      for (final matches in wanted.values) ...matches.map(albumKey),
    };
    _factQueue
      ..clear()
      ..addAll(
        keys.where((k) => !facts.containsKey(k) && !_factsTried.contains(k)),
      );
    unawaited(_runFacts());
    _markChecking(songs);
  }

  /// One request at a time, so a page asked meanwhile never waits behind a
  /// queue of albums.
  Future<void> _runFacts() async {
    if (_factsRunning) return;
    _factsRunning = true;
    while (_factQueue.isNotEmpty && !_disposed) {
      final run = _factsRun;
      final provider = LookupMatch.providerOf(_factQueue.first);
      final batch = _factQueue
          .where((key) => LookupMatch.providerOf(key) == provider)
          .take(_service.albumFactsAtOnce(_factQueue.first))
          .toList();
      _factQueue.removeWhere(batch.contains);
      _factsAsked = batch.toSet();
      _factsTried.addAll(batch);
      try {
        facts.addAll(await _service.albumFacts(batch));
      } on LookupException catch (e) {
        // Offline or refused for now: the rest would fare no better. The
        // next page or search asks again.
        if (e.failure != LookupFailure.other && run == _factsRun) {
          _factsTried.removeAll(batch);
          _factQueue.clear();
        }
      } on Object {
        // A row without a year is still a row.
      }
      _factsAsked = const {};
      if (_disposed) break;
      _regroup(of(MusicScope.songs));
      _notify();
    }
    _factsRunning = false;
  }

  /// Another list is shown: the albums still to ask are dropped (what was
  /// learned is kept).
  void _stopFacts() {
    _factsRun++;
    _factQueue.clear();
    _factsTried.retainAll(_factsAsked);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _factQueue.clear();
    super.dispose();
  }
}
