import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../covers/artist_photo_fetcher.dart';
import '../covers/cover_files.dart';
import '../covers/cover_store.dart';
import '../github/git_blob.dart';
import '../github/github_api.dart';
import '../library_codec.dart';
import '../matches_codec.dart';
import '../models/app_settings.dart';
import '../models/library.dart';
import '../models/online_matches.dart';
import '../operations/library_operation.dart';
import '../operations/match_operations.dart';
import '../operations/settings_operations.dart';
import '../settings_codec.dart';
import '../sync/notice.dart';
import '../sync/pending_queue.dart';
import '../sync/replay.dart';
import '../sync/sync_meta.dart';
import '../sync/sync_status.dart';
import 'handover.dart';
import 'library_repository.dart';
import 'library_sync.dart';
import 'local_cache.dart';
import 'local_library_repository.dart';
import 'synced_file.dart';

/// The library on GitHub, with a copy on the device (DESIGN.md section 9
/// and 10b), and the files beside it: the settings (`settings.json`) and
/// what the owner answered about online matches (`matches.json`, section 8).
///
/// Reads: the cache shows at once; a conditional raw request asks GitHub
/// whether the file changed, on load and whenever the UI asks. Writes: an
/// operation goes into `pending.json`, then into the cache; after a short
/// pause every pending operation is sent as one commit whose message is
/// the operation's summary ("Mark The Mummy as done"). Offline, the queue
/// waits for the next trigger.
///
/// Every sync is a three-way comparison against the base in `sync.json`,
/// the blob of the file as it was when both sides last matched: the
/// phone's copy against the base's canonical form, GitHub's blob against
/// the base's blob. Neither changed: nothing to do. Only the phone:
/// push. Only GitHub: pull. Both, or a save refused for a stale sha: a
/// conflict, and nothing moves until the user picks a side.
///
/// Each file beside it ([SyncedFile]) goes through the same comparison
/// against its own base, in the same round, and is saved from its own
/// operations in the queue as a commit of its own (the Contents API commits
/// one file at a time). A file missing on GitHub is no error: the settings
/// are the defaults, and nothing is declined, until the first change is
/// saved, which creates it.
class GitHubLibraryRepository
    with HandsOver, SavesFoundSplits, TidiesMatches
    implements LibraryRepository, LibrarySync {
  GitHubLibraryRepository({
    required Directory directory,
    required this._api,
    required this.repository,
    required this.path,
    required this.branch,
    this.covers,
    this.debounce = const Duration(milliseconds: 2500),
    this.after,
    this.onNotice,
    DateTime Function()? now,
    void Function(String message)? log,
  }) : _now = now ?? DateTime.now,
       _log = log ?? debugPrint,
       settingsPath = settingsPathFor(path),
       matchesPath = _beside(path, 'matches.json'),
       _pending = PendingQueue(_file(directory, 'pending.json')),
       _metaStore = SyncMetaStore(_file(directory, 'sync.json')) {
    covers?.onQueued = _coversQueued;
    _cache = LocalLibraryRepository(
      _file(directory, 'library.json'),
      seed: _download,
      onAside: _tellAside,
    );
    _settings = SyncedFile<AppSettings>(
      name: 'settings',
      path: settingsPath,
      empty: AppSettings.defaults,
      cache: LocalCache<AppSettings>(
        _file(directory, 'settings.json'),
        seed: () => _downloadFile(_settings),
        encode: encodeSettings,
        decode: decodeSettings,
        onSeeded: _seeded,
      ),
      baseOf: (meta) => meta?.settings,
      withBase: (meta, base) => meta.copyWith(settings: base),
      queuedIn: (queue) => queue.settingsOperations,
      applied: (pending, settings) => pending.settings!.apply(settings),
      messageFor: (operations) => settingsMessage([
        for (final o in operations)
          (operation: o.settings!, summary: o.summary),
      ]),
    );
    _matches = SyncedFile<OnlineMatches>(
      name: 'online matches',
      path: matchesPath,
      empty: OnlineMatches.none,
      cache: LocalCache<OnlineMatches>(
        _file(directory, 'matches.json'),
        seed: () => _downloadFile(_matches),
        encode: encodeMatches,
        decode: decodeMatches,
        onSeeded: _seeded,
      ),
      baseOf: (meta) => meta?.matches,
      withBase: (meta, base) => meta.copyWith(matches: base),
      queuedIn: (queue) => queue.matchOperations,
      applied: (pending, matches) => pending.match!.apply(matches),
      messageFor: _message,
    );
  }

  static File _file(Directory directory, String name) =>
      File('${directory.path}${Platform.pathSeparator}$name');

  /// `settings.json` in the folder of the library file: "settings.json" for
  /// "library.json", "data/settings.json" for "data/library.json".
  static String settingsPathFor(String libraryPath) =>
      _beside(libraryPath, 'settings.json');

  /// The file called [name] in the folder of the library file.
  static String _beside(String libraryPath, String name) =>
      '${libraryPath.substring(0, libraryPath.lastIndexOf('/') + 1)}$name';

  /// "owner/repo".
  final String repository;

  /// The file inside the repo, e.g. `library.json`.
  final String path;

  /// The settings file inside the repo, beside [path].
  final String settingsPath;

  /// The file with the answers about online matches, beside [path].
  final String matchesPath;
  final String branch;

  /// The file the sync meta must be about, or it is no base (see
  /// [SyncMeta.target]).
  String get _target => '$repository:$path@$branch';

  /// The owner's own covers (`covers/` beside the library file, DESIGN.md
  /// section 10d), or null without them (most tests). Their queued
  /// changes go out in the same round as the library: the files first,
  /// each a commit of its own, then the library, then the removals.
  final CoverStore? covers;

  /// How long edits are gathered before they go out as one commit.
  final Duration debounce;

  /// The files are read when this is done ([Handover.settled]).
  final Future<void>? after;

  /// Hears what the owner must be told: the queued changes that could not be
  /// made on GitHub's copy, and a file here that could not be read.
  final void Function(Notice notice)? onNotice;

  final GitHubApi _api;
  final DateTime Function() _now;
  final void Function(String) _log;
  late final LocalLibraryRepository _cache;
  late final SyncedFile<AppSettings> _settings;
  late final SyncedFile<OnlineMatches> _matches;

  /// The files beside the library, in the order they are synced.
  List<SyncedFile<Object>> get _files => [_settings, _matches];
  final PendingQueue _pending;
  final SyncMetaStore _metaStore;
  SyncMeta? _meta;
  bool _metaLoaded = false;

  SyncStatus _status = SyncStatus.idle;
  final _statusChanges = StreamController<SyncStatus>.broadcast();
  Timer? _debounce;

  /// Syncs run one after another.
  Future<void> _syncing = Future.value();
  bool _checkedOnLoad = false;

  /// The files beside the library that GitHub holds in a form this app cannot
  /// read, by path, with the reason. They are left as they are and the
  /// changes to them stay queued; everything else syncs on.
  final Map<String, String> _unreadable = {};

  /// The covers are listed at the first sync and after one that pulled.
  bool _listCovers = true;

  // LibraryRepository

  @override
  Future<Library> load() async {
    final library = await _ensureLoaded();
    if (!_checkedOnLoad) {
      _checkedOnLoad = true;
      // In the background: the cache is already showing.
      _enqueue(() => _sync(push: true));
    }
    return library;
  }

  @override
  Stream<Library> watch() {
    // Through load(), so the queue and the meta are read and the check
    // runs; the cache's stream carries the library and any load error.
    unawaited(load().then((_) {}, onError: (Object _) {}));
    return _cache.watch();
  }

  @override
  Future<Library> apply(LibraryOperation operation) async {
    Library? before;
    final result = await change(
      ready: _ensureLoaded,
      make: () async {
        final latest = _cache.current!;
        if (operation.apply(latest) == latest) return latest;
        before = latest;
        // The queue first: a crash between the two never leaves a change in
        // the cache that GitHub will not get.
        await _pending.add(operation, operation.summary(latest));
        _setStatus(_status.copyWith(pendingCount: _pending.length));
        return _cache.apply(operation);
      },
      elsewhere: (repository) => repository.apply(operation),
      unchanged: () => _cache.current ?? const Library(),
    );
    final latest = before;
    // Nothing changed, or another repository made the change.
    if (latest == null) return result;
    await tidyMatches(latest, result);
    _restartDebounce();
    noteSplitChange(operation, latest);
    return saveFoundSplits(latest, result);
  }

  @override
  Future<AppSettings> loadSettings() => _loadFile(_settings);

  @override
  Stream<AppSettings> watchSettings() => _watchFile(_settings);

  @override
  Future<AppSettings> applySettings(SettingsOperation operation) => _applyTo(
    _settings,
    operation,
    operation.apply,
    operation.summary,
    (repository) => repository.applySettings(operation),
  );

  @override
  Future<OnlineMatches> loadMatches() => _loadFile(_matches);

  @override
  Stream<OnlineMatches> watchMatches() => _watchFile(_matches);

  @override
  Future<OnlineMatches> applyMatches(MatchOperation operation) => _applyTo(
    _matches,
    operation,
    operation.apply,
    (_) => operation.summary(_cache.current ?? const Library()),
    (repository) => repository.applyMatches(operation),
  );

  Future<T> _loadFile<T extends Object>(SyncedFile<T> file) async {
    await _ensureLoaded();
    return file.cache.load();
  }

  Stream<T> _watchFile<T extends Object>(SyncedFile<T> file) async* {
    // The library first: on a new install the file's own load would ask
    // GitHub before there is a meta to keep its base in.
    try {
      await _loadFile(file);
    } on Object {
      // The library could not be loaded, which its own stream reports.
    }
    yield* file.cache.watch();
  }

  Future<T> _applyTo<T extends Object>(
    SyncedFile<T> file,
    Object operation,
    T Function(T value) apply,
    String Function(T before) summary,
    Future<T> Function(LibraryRepository repository) elsewhere,
  ) => change(
    ready: () async {
      await _ensureLoaded();
      await file.cache.load();
    },
    make: () => _queueTo(file, operation, apply, summary),
    elsewhere: elsewhere,
    unchanged: () => file.cache.current ?? file.empty,
  );

  Future<T> _queueTo<T extends Object>(
    SyncedFile<T> file,
    Object operation,
    T Function(T value) apply,
    String Function(T before) summary,
  ) async {
    final latest = file.current;
    if (apply(latest) == latest) return latest;
    // A base from before its text was kept learns it now, while the phone's
    // copy still is the base, so this change can be told from an edit made
    // without the queue.
    final base = file.baseOf(_meta);
    if (base != null &&
        base.text == null &&
        file.shaOf(latest) == base.canonicalSha) {
      await _saveBase(file, base.copyWith(text: file.encode(latest)));
    }
    await _pending.add(operation, summary(latest));
    _setStatus(_status.copyWith(pendingCount: _pending.length));
    final result = await file.cache.update(apply);
    _restartDebounce();
    return result;
  }

  // LibrarySync

  @override
  SyncStatus get status => _status;

  @override
  Stream<SyncStatus> get statusChanges => _statusChanges.stream;

  @override
  Future<void> checkForChanges() => _enqueue(() => _sync(push: true));

  @override
  Future<void> syncNow() {
    _debounce?.cancel();
    return _enqueue(() => _sync(push: true));
  }

  @override
  Future<void> resolveConflict({required bool keepMine}) {
    _debounce?.cancel();
    return _enqueue(() => _resolve(keepMine: keepMine));
  }

  @override
  Future<void> discard({bool keepLibrary = false}) async {
    close(deleted: !keepLibrary);
    _debounce?.cancel();
    await _syncing;
    // A change under way is written first; one that comes later goes to the
    // repository that takes the files over ([Handover]).
    await settled;
    if (keepLibrary) {
      // The files and their bases stay, for the comparison on a reconnect.
      await _cache.flush();
      for (final file in _files) {
        await file.cache.flush();
      }
    } else {
      await _cache.delete();
      for (final file in _files) {
        await file.cache.delete();
      }
      await _metaStore.delete();
    }
    await (keepLibrary ? _pending.keepBeside() : _pending.delete());
    covers?.onQueued = null;
    // The covers not on GitHub yet wait for the reconnect with it.
    await (keepLibrary ? covers?.keep() : covers?.clear());
  }

  /// Waits for the writes and the syncs in progress. Does not start any.
  Future<void> flush() async {
    await _syncing;
    await _cache.flush();
    for (final file in _files) {
      await file.cache.flush();
    }
    await _pending.flush();
    await covers?.flush();
  }

  void dispose() {
    close();
    _debounce?.cancel();
    covers?.onQueued = null;
    _statusChanges.close();
    // The changes under way are still written.
    unawaited(
      settled.then((_) {
        _cache.dispose();
        for (final file in _files) {
          file.cache.dispose();
        }
      }),
    );
  }

  // Loading

  Future<Library> _ensureLoaded() async {
    await after;
    await _pending.load();
    if (!_metaLoaded) {
      // The seed download may have set it meanwhile.
      _meta ??= await _loadMeta();
      _metaLoaded = true;
    }
    final Library library;
    try {
      library = await _cache.load();
      if (_status.pendingCount != _pending.length) {
        _setStatus(_status.copyWith(pendingCount: _pending.length));
      }
    } on GitHubException catch (e) {
      // The first download failed; the load fails with it.
      await _report(e);
      rethrow;
    }
    // The files beside it after the library, whose base must exist first.
    // Their seed never throws: offline they start empty with no base, and
    // the next check fetches GitHub's copy.
    for (final file in _files) {
      await file.cache.load();
    }
    return library;
  }

  /// The stored base, unless it is about another file.
  Future<SyncMeta?> _loadMeta() async {
    final meta = await _metaStore.load();
    if (meta == null) return null;
    if (meta.target != null && meta.target != _target) {
      _log('The sync meta is for ${meta.target}, not $_target: no base.');
      return null;
    }
    return meta;
  }

  /// The cache's seed on a new install: the file from GitHub.
  Future<String> _download() async {
    final raw = await _api.getFileRaw(path, branch: branch);
    if (raw == null) throw StateError('unconditional request answered 304');
    final remote = decodeLibrary(raw.text);
    final now = _now();
    // The file here was lost, not what is queued.
    final (library, saving) = _withQueue(remote);
    await saving;
    await _saveMeta(
      SyncMeta(
        etag: raw.etag,
        remoteSha: raw.blobSha,
        canonicalSha: _shaOf(remote),
        lastSynced: _pending.isEmpty ? now : null,
        lastChecked: now,
        settings: _meta?.settings,
        matches: _meta?.matches,
      ),
    );
    return library == remote ? raw.text : encodeLibrary(library);
  }

  /// GitHub's copy with the queued changes to the library on top, and the
  /// queue as it waits then ([Replay]); the owner is told what was lost.
  ///
  /// The queue is changed at once and its file later: the caller has to put
  /// the library in place before anything else runs, or a change made
  /// meanwhile would be missing from it.
  (Library, Future<void>) _withQueue(Library remote) {
    final was = _pending.libraryOperations;
    if (was.isEmpty) return (remote, Future.value());
    final replay = Replay.onto(remote, was);
    final saving = _pending.replayed(was, replay);
    if (replay.lost.isNotEmpty) {
      _log('Not saved, for GitHub changed: ${replay.lost.join(', ')}');
      onNotice?.call(Notice.lost(replay.lost));
    }
    return (replay.library, saving);
  }

  void _tellAside(Aside aside) =>
      onNotice?.call(Notice.aside(aside, keptLocally: false));

  Future<void> _seeded(Aside? aside) async {
    if (aside != null) _tellAside(aside);
  }

  /// The seed of the cache of a file beside the library: GitHub's copy, or
  /// an empty one when the file is not there, with what is queued on top. A
  /// failed download (offline), or a file this version cannot read, also
  /// gives an empty one, but leaves no base, not even one from before: against
  /// that the empty file would look like a change made here and be saved over
  /// GitHub's. The next check fetches the file and says what is wrong with
  /// it.
  Future<String> _downloadFile<T extends Object>(SyncedFile<T> file) async {
    try {
      final remote = await _fetch(file);
      await _saveBase(file, remote.base);
      final value = file.decode(remote.text!);
      return file.encode(file.withQueue(_pending, value));
    } on GitHubException catch (e) {
      _log('Could not fetch ${file.path}, starting without it: $e');
    } on FormatException catch (e) {
      _log('Could not read ${file.path}, starting without it: $e');
    }
    await _saveBase(file, null);
    return file.encode(file.withQueue(_pending, file.empty));
  }

  /// The [file] on GitHub as text with its base; an empty one with a base
  /// that says "not on GitHub" when it is missing; null text when [etag]
  /// still matches.
  Future<_RemoteCopy> _fetch<T extends Object>(
    SyncedFile<T> file, {
    String? etag,
  }) async {
    try {
      final raw = await _api.getFileRaw(file.path, branch: branch, etag: etag);
      if (raw == null) {
        return (
          text: null,
          base: file.baseOf(_meta)!.copyWith(etag: etag),
          unchanged: true,
        );
      }
      final remote = file.decode(raw.text);
      return (
        text: raw.text,
        base: FileBase(
          etag: raw.etag,
          remoteSha: raw.blobSha,
          canonicalSha: file.shaOf(remote),
          text: file.encode(remote),
        ),
        unchanged: false,
      );
    } on GitHubException catch (e) {
      if (e.failure != GitHubFailure.notFound) rethrow;
      return (
        text: file.encode(file.empty),
        base: FileBase(
          remoteSha: null,
          canonicalSha: file.shaOf(file.empty),
          text: file.encode(file.empty),
        ),
        unchanged: false,
      );
    }
  }

  // Syncing

  Future<void> _enqueue(Future<void> Function() task) {
    final run = _syncing.then((_) => closed ? null : task());
    _syncing = run.catchError((Object _) {});
    return run;
  }

  /// A cover file was added, removed or moved: it counts as a pending
  /// change and goes out with the next round.
  void _coversQueued() {
    if (closed) return;
    _setStatus(_status);
    if ((covers?.pendingCount ?? 0) > 0) _restartDebounce();
  }

  void _restartDebounce() {
    _debounce?.cancel();
    if (closed) return;
    _debounce = Timer(debounce, () {
      _enqueue(() => _sync(push: true));
    });
  }

  /// One round: settle a save whose answer was lost, compare both sides
  /// to the base, then pull, push, or stop at a conflict. Failures end up
  /// in the status.
  Future<void> _sync({required bool push}) async {
    try {
      await _ensureLoaded();
      _setStatus(_status.copyWith(phase: SyncPhase.checking));
      await _resolveInFlight();
      var conflict = await _check();
      if (!conflict && push) conflict = await _push();
      if (_listCovers && covers != null) {
        _listCovers = false;
        await covers!.refresh();
      }
      _settle(conflict: conflict);
    } on GitHubException catch (e) {
      _log('Sync failed: $e');
      await _report(e);
    } on FormatException catch (e) {
      _reportUnreadable(e);
    } on Object catch (e, stack) {
      // A bug. Shown as a failure rather than lost in the chain.
      _log('Sync failed unexpectedly: $e\n$stack');
      _setStatus(_status.copyWith(phase: SyncPhase.failed));
    }
  }

  /// The library GitHub holds cannot be read: nothing here changes and
  /// nothing is sent until it is fixed there.
  void _reportUnreadable(FormatException e) {
    _log('The library on GitHub cannot be read: ${e.message}');
    _setStatus(
      _status.copyWith(phase: SyncPhase.failed, unreadable: e.message),
    );
  }

  /// The status at the end of a round: a conflict, else a file beside the
  /// library that could not be read, else nothing wrong.
  void _settle({bool conflict = false}) {
    final broken = _unreadable.entries.firstOrNull;
    if (conflict) {
      _setStatus(_status.copyWith(phase: SyncPhase.conflict));
    } else if (broken != null) {
      _setStatus(
        _status.copyWith(
          phase: SyncPhase.failed,
          unreadable: broken.value,
          unreadableFile: broken.key.split('/').last,
        ),
      );
    } else {
      _setStatus(_status.copyWith(phase: SyncPhase.idle));
    }
  }

  /// Runs [task] on a file beside the library, unless GitHub's copy of it
  /// cannot be read: then null, and the file is left alone from here on
  /// until it can.
  Future<T?> _readable<T>(
    SyncedFile<Object> file,
    Future<T> Function() task,
  ) async {
    try {
      final result = await task();
      _unreadable.remove(file.path);
      return result;
    } on FormatException catch (e) {
      _log('${file.path} on GitHub is left as it is: ${e.message}');
      _unreadable[file.path] = e.message;
      return null;
    }
  }

  /// A save was started and its answer never came. Find out whether it
  /// landed before anything is sent again, so no change is saved twice.
  Future<void> _resolveInFlight() async {
    final inFlight = _pending.inFlight;
    if (inFlight == null) return;
    final path = inFlight.path ?? this.path;
    // Null for the library itself.
    final beside = _files.where((f) => f.path == path).firstOrNull;
    final now = _now();
    final RawFile? raw;
    try {
      raw = await _api.getFileRaw(path, branch: branch);
    } on GitHubException catch (e) {
      if (beside == null || e.failure != GitHubFailure.notFound) rethrow;
      // The file is not there: the save did not land.
      await _pending.clearInFlight();
      return;
    }
    if (raw == null) return;
    if (raw.blobSha == inFlight.blobSha) {
      _log('The save "${inFlight.message}" landed; dropping its operations.');
      if (beside != null) {
        await _saveBase(
          beside,
          FileBase(
            etag: raw.etag,
            remoteSha: raw.blobSha,
            canonicalSha: raw.blobSha,
          ),
        );
      } else {
        await _saveMeta(
          SyncMeta(
            etag: raw.etag,
            remoteSha: raw.blobSha,
            canonicalSha: raw.blobSha,
            lastSynced: now,
            lastChecked: now,
            settings: _meta?.settings,
            matches: _meta?.matches,
          ),
        );
      }
      await _pending.remove(inFlight.ids);
      return;
    }
    final baseSha = beside != null
        ? beside.baseOf(_meta)?.remoteSha
        : _meta?.remoteSha;
    if (raw.blobSha == baseSha) {
      // The file is as it was before the save: it did not land.
      await _pending.clearInFlight();
      if (beside != null) {
        await _saveBase(beside, beside.baseOf(_meta)!.copyWith(etag: raw.etag));
      } else {
        await _saveMeta(_meta!.copyWith(etag: raw.etag, lastChecked: now));
      }
      return;
    }
    // Something else was saved since. The commit list tells whether ours
    // is among it.
    final commits = await _api.commits(path, branch: branch, limit: 5);
    final since = inFlight.startedAt.subtract(const Duration(minutes: 5));
    final landed = commits.any(
      (c) => c.message == inFlight.message && c.date.isAfter(since),
    );
    if (landed) {
      _log('The save "${inFlight.message}" landed under later changes.');
      await _pending.remove(inFlight.ids);
      // The base moves to the save: the later changes are GitHub's alone,
      // and the check that follows pulls them.
      if (beside != null) {
        await _saveBase(
          beside,
          FileBase(remoteSha: inFlight.blobSha, canonicalSha: inFlight.blobSha),
        );
      } else {
        await _saveMeta(
          SyncMeta(
            remoteSha: inFlight.blobSha,
            canonicalSha: inFlight.blobSha,
            lastSynced: _meta?.lastSynced,
            lastChecked: now,
            settings: _meta?.settings,
            matches: _meta?.matches,
          ),
        );
      }
    } else {
      await _pending.clearInFlight();
    }
    // The check that follows sees a changed file and compares.
  }

  /// The blob sha of the phone's copy in the canonical form.
  String get _localSha => _shaOf(_cache.current!);

  /// Asks GitHub whether the files changed and compares both sides to the
  /// base. Pulls when only GitHub changed. Returns true for a conflict:
  /// both changed, and nothing is touched.
  Future<bool> _check() async {
    var conflict = await _checkLibrary();
    for (final file in _files) {
      final changed = await _readable(file, () => _checkFile(file));
      conflict = (changed ?? false) || conflict;
    }
    return conflict;
  }

  Future<bool> _checkLibrary() async {
    final meta = _meta;
    final now = _now();
    if (meta == null) {
      // No base (a lost sync.json, or one for another file): GitHub's
      // copy, with whatever is queued applied on top.
      await _takeRemote(null, now);
      return false;
    }
    final raw = await _api.getFileRaw(path, branch: branch, etag: meta.etag);
    final remoteChanged = raw != null && raw.blobSha != meta.remoteSha;
    final localChanged = _localSha != meta.canonicalSha;
    if (!remoteChanged) {
      await _saveMeta(
        meta.copyWith(
          etag: raw?.etag ?? meta.etag,
          lastChecked: now,
          lastSynced: localChanged ? null : now,
        ),
      );
      return false;
    }
    if (!localChanged) {
      await _takeRemote(raw, now);
      return false;
    }
    _log(
      'The file changed on GitHub and on this phone since they last '
      'matched; waiting for a choice.',
    );
    await _saveMeta(meta.copyWith(lastChecked: now));
    await _noteRemoteChange(path);
    return true;
  }

  /// The same comparison for a file beside the library. One missing on
  /// GitHub counts as "not there" on that side, so creating it on the phone
  /// is a push and someone else creating it is a pull.
  Future<bool> _checkFile<T extends Object>(SyncedFile<T> file) async {
    final base = file.baseOf(_meta);
    if (base == null) {
      // No base yet (a sync.json from before the file, or a start offline):
      // GitHub's copy, with whatever is queued applied on top.
      await _takeRemoteFile(file, null);
      return false;
    }
    final remote = await _fetch(file, etag: base.etag);
    final remoteChanged =
        !remote.unchanged && remote.base.remoteSha != base.remoteSha;
    final localChanged = file.localSha != base.canonicalSha;
    if (!remoteChanged) {
      if (remote.base.etag != base.etag ||
          (base.text == null && !localChanged)) {
        await _saveBase(
          file,
          base.copyWith(
            etag: remote.base.etag,
            text: localChanged ? null : file.encode(file.current),
          ),
        );
      }
      return false;
    }
    if (!localChanged) {
      await _takeRemoteFile(file, remote);
      return false;
    }
    if (_onlyQueued(file, base)) {
      // Both changed, and every change here is a queued operation: GitHub's
      // copy with the queue on top, and no question asked (section 10b).
      _log(
        'The ${file.name} changed on GitHub; re-applying the queued changes.',
      );
      await _takeRemoteFile(file, remote);
      return false;
    }
    _log(
      'The ${file.name} changed on GitHub and on this phone since they last '
      'matched; waiting for a choice.',
    );
    await _noteRemoteChange(file.path);
    return true;
  }

  /// Whether the phone's copy of [file] differs from [base] by the queued
  /// operations alone: the base with the queue applied is the phone's
  /// copy. False with nothing queued, or for a base whose text was never
  /// kept (then the question is asked, as before).
  bool _onlyQueued<T extends Object>(SyncedFile<T> file, FileBase base) {
    final text = base.text;
    final operations = file.queuedIn(_pending);
    if (text == null || operations.isEmpty) return false;
    try {
      final value = file.withQueue(_pending, file.decode(text));
      return file.shaOf(value) == file.localSha;
    } on FormatException {
      return false;
    }
  }

  /// When GitHub's copy of [file] last changed, for Library › Conflict: keep
  /// which copy? Not worth failing over.
  Future<void> _noteRemoteChange(String file) async {
    try {
      final commits = await _api.commits(file, branch: branch, limit: 1);
      if (commits.isNotEmpty) {
        _setStatus(_status.copyWith(remoteChangedAt: commits.first.date));
      }
    } on GitHubException catch (e) {
      _log('Could not read the last commit: $e');
    }
  }

  /// Takes GitHub's copy ([raw], or a fresh download) as the cache and
  /// the new base. With [reapply] the queued operations go on top of it
  /// ([_withQueue]); without it the queue is dropped whole ("Keep
  /// GitHub's").
  Future<void> _takeRemote(
    RawFile? raw,
    DateTime now, {
    bool reapply = true,
  }) async {
    raw ??= await _api.getFileRaw(path, branch: branch);
    if (raw == null) throw StateError('unconditional request answered 304');
    final remote = decodeLibrary(raw.text);
    if (reapply) {
      final (library, saving) = _withQueue(remote);
      await _cache.replace(library);
      await saving;
    } else {
      final dropped = _pending.libraryOperations.map((o) => o.id);
      if (dropped.isNotEmpty) await _pending.remove(dropped);
      await _cache.replace(remote);
    }
    // Whoever changed the library may have changed the covers with it.
    _listCovers = true;
    await _saveMeta(
      SyncMeta(
        etag: raw.etag,
        remoteSha: raw.blobSha,
        canonicalSha: _shaOf(remote),
        lastSynced: _pending.isEmpty ? now : _meta?.lastSynced,
        lastChecked: now,
        settings: _meta?.settings,
        matches: _meta?.matches,
      ),
    );
  }

  /// [_takeRemote] for a file beside the library: GitHub's copy ([remote],
  /// or a fresh fetch; an empty one when the file is not there) as the cache
  /// and the new base, its queued operations on top unless [reapply] is off.
  Future<void> _takeRemoteFile<T extends Object>(
    SyncedFile<T> file,
    _RemoteCopy? remote, {
    bool reapply = true,
  }) async {
    remote ??= await _fetch(file);
    final text = remote.text;
    if (text == null) throw StateError('unconditional request answered 304');
    var value = file.decode(text);
    final dropped = <int>[];
    for (final pending in file.queuedIn(_pending)) {
      if (!reapply) {
        dropped.add(pending.id);
        continue;
      }
      value = file.applied(pending, value);
    }
    if (dropped.isNotEmpty) await _pending.remove(dropped);
    await file.cache.replace(value);
    await _saveBase(file, remote.base);
  }

  /// Sends the phone's copies as commits, one per file that differs from
  /// its base. Returns true when GitHub refused a sha: the file changed
  /// since the check, which is a conflict unless the check now says
  /// otherwise.
  ///
  /// Cover files go first, each in a commit of its own, so the library
  /// never names a cover that is not on GitHub; the files to remove go
  /// after the library, which by then no longer names them.
  Future<bool> _push() async {
    final covers = this.covers;
    // What waited for this connection counts from the first round.
    await covers?.load();
    if (covers != null && covers.pendingCount > 0) {
      _setStatus(_status.copyWith(phase: SyncPhase.saving));
      await covers.pushFiles(artists: _artistSlugs, shown: _shownCovers);
    }
    if (await _pushLibrary()) return true;
    if (covers != null && covers.pendingCount > 0) {
      _setStatus(_status.copyWith(phase: SyncPhase.saving));
      await covers.pushRemovals(_cache.current!);
      _setStatus(_status);
    }
    for (final file in _files) {
      if (_unreadable.containsKey(file.path)) continue;
      if (await _readable(file, () => _pushFile(file)) ?? false) return true;
    }
    return false;
  }

  /// The slugs of the artists in the phone's copy, which is the library as
  /// a push leaves it: an artist no entry names any more leaves the record
  /// of artists without a photo. Null with no copy, which drops nobody.
  Set<String>? get _artistSlugs => switch (_cache.current) {
    final library? => artistSlugsOf(library),
    null => null,
  };

  /// The files under `covers/` the titles of the phone's copy show.
  Set<String>? get _shownCovers => switch (_cache.current) {
    final library? => {
      for (final entry in library.entries) ?repoCoverPath(entry.coverFrom),
    },
    null => null,
  };

  /// The library: the queued operations with their summaries, or, with
  /// nothing queued (edits made while the library was kept on the phone),
  /// a plain message.
  Future<bool> _pushLibrary() async {
    final meta = _meta!;
    final operations = _pending.libraryOperations;
    final ids = operations.map((o) => o.id).toList();
    final bytes = utf8.encode(encodeLibrary(_cache.current!));
    final sha = gitBlobSha(bytes);
    if (sha == meta.canonicalSha) {
      // Nothing to send: the changes cancel out, or are there already.
      if (ids.isNotEmpty) await _pending.remove(ids);
      return false;
    }
    final message = operations.isEmpty
        ? 'Save the changes made on this phone'
        : _message(operations);
    await _pending.markInFlight(
      InFlight(ids: ids, blobSha: sha, message: message, startedAt: _now()),
    );
    _setStatus(_status.copyWith(phase: SyncPhase.saving));
    try {
      final result = await _api.putFile(
        path,
        branch: branch,
        bytes: bytes,
        message: message,
        sha: meta.remoteSha,
      );
      await _saved(result);
      await _pending.remove(ids);
      return false;
    } on GitHubException catch (e) {
      if (e.failure != GitHubFailure.conflict) rethrow;
      // A rejected save never landed. The file changed under it: both
      // sides changed, unless the check finds the phone's copy on GitHub.
      await _pending.clearInFlight();
      _log('The file changed under the save.');
      _setStatus(_status.copyWith(phase: SyncPhase.checking));
      return _check();
    }
  }

  /// A file beside the library: its queued operations as one commit
  /// ("Unfollow 3 authors"); created when it is not on GitHub yet.
  Future<bool> _pushFile<T extends Object>(SyncedFile<T> file) async {
    final base = file.baseOf(_meta);
    if (base == null) return false;
    final operations = file.queuedIn(_pending);
    final ids = operations.map((o) => o.id).toList();
    final bytes = utf8.encode(file.encode(file.current));
    final sha = gitBlobSha(bytes);
    if (sha == base.canonicalSha) {
      if (ids.isNotEmpty) await _pending.remove(ids);
      return false;
    }
    final message = operations.isEmpty
        ? 'Save the ${file.name} changed on this phone'
        : file.messageFor(operations);
    await _pending.markInFlight(
      InFlight(
        ids: ids,
        blobSha: sha,
        message: message,
        startedAt: _now(),
        path: file.path,
      ),
    );
    _setStatus(_status.copyWith(phase: SyncPhase.saving));
    try {
      final result = await _api.putFile(
        file.path,
        branch: branch,
        bytes: bytes,
        message: message,
        sha: base.remoteSha,
      );
      await _saveBase(
        file,
        FileBase(
          etag: '"${result.blobSha}"',
          remoteSha: result.blobSha,
          canonicalSha: result.blobSha,
          text: utf8.decode(bytes),
        ),
      );
      await _pending.remove(ids);
      return false;
    } on GitHubException catch (e) {
      if (e.failure != GitHubFailure.conflict) rethrow;
      await _pending.clearInFlight();
      _log('${file.path} changed under the save.');
      _setStatus(_status.copyWith(phase: SyncPhase.checking));
      return _checkFile(file);
    }
  }

  /// The user picked a side (Library › Conflict: keep which copy?). Keep mine:
  /// the phone's copies replace GitHub's, whatever is there now. Keep GitHub's:
  /// its copies replace the phone's and the queue is dropped. All the files go
  /// the same way: one choice, however many of them changed.
  Future<void> _resolve({required bool keepMine}) async {
    try {
      await _ensureLoaded();
      final now = _now();
      if (!keepMine) {
        _setStatus(_status.copyWith(phase: SyncPhase.checking));
        await _takeRemote(null, now, reapply: false);
        for (final file in _files) {
          await _readable(
            file,
            () => _takeRemoteFile(file, null, reapply: false),
          );
        }
        await covers?.dropPending();
        _settle();
        return;
      }
      _setStatus(_status.copyWith(phase: SyncPhase.saving));
      await covers?.pushFiles(artists: _artistSlugs, shown: _shownCovers);
      await _keepMineLibrary(now);
      await covers?.pushRemovals(_cache.current!);
      for (final file in _files) {
        await _readable(file, () => _keepMine(file, now));
      }
      _settle();
    } on GitHubException catch (e) {
      _log('Resolving the conflict failed: $e');
      await _report(e);
    } on FormatException catch (e) {
      _reportUnreadable(e);
    }
  }

  Future<void> _keepMineLibrary(DateTime now) async {
    final current = await _api.getFileRaw(path, branch: branch);
    if (current == null) {
      throw StateError('unconditional request answered 304');
    }
    final operations = _pending.libraryOperations;
    final ids = operations.map((o) => o.id).toList();
    final bytes = utf8.encode(encodeLibrary(_cache.current!));
    if (gitBlobSha(bytes) == current.blobSha) {
      // The phone's copy is GitHub's already (only a file beside it differed).
      await _saved(
        PutResult(blobSha: current.blobSha, commitSha: _meta?.commitSha ?? ''),
      );
      if (ids.isNotEmpty) await _pending.remove(ids);
      return;
    }
    final message = [
      "Keep this phone's copy of the library",
      if (operations.isNotEmpty) '',
      for (final o in operations) '- ${o.summary}',
    ].join('\n');
    await _pending.markInFlight(
      InFlight(
        ids: ids,
        blobSha: gitBlobSha(bytes),
        message: message,
        startedAt: now,
      ),
    );
    final result = await _api.putFile(
      path,
      branch: branch,
      bytes: bytes,
      message: message,
      sha: current.blobSha,
    );
    await _saved(result);
    await _pending.remove(ids);
  }

  Future<void> _keepMine<T extends Object>(
    SyncedFile<T> file,
    DateTime now,
  ) async {
    final remote = await _fetch(file);
    final operations = file.queuedIn(_pending);
    final ids = operations.map((o) => o.id).toList();
    final bytes = utf8.encode(file.encode(file.current));
    final sha = gitBlobSha(bytes);
    if (sha == remote.base.remoteSha ||
        (remote.base.remoteSha == null && sha == remote.base.canonicalSha)) {
      // The phone's copy is GitHub's already (or both are empty).
      await _saveBase(file, remote.base);
      if (ids.isNotEmpty) await _pending.remove(ids);
      return;
    }
    final message = [
      "Keep this phone's copy of the ${file.name}",
      if (operations.isNotEmpty) '',
      for (final o in operations) '- ${o.summary}',
    ].join('\n');
    await _pending.markInFlight(
      InFlight(
        ids: ids,
        blobSha: sha,
        message: message,
        startedAt: now,
        path: file.path,
      ),
    );
    final result = await _api.putFile(
      file.path,
      branch: branch,
      bytes: bytes,
      message: message,
      sha: remote.base.remoteSha,
    );
    await _saveBase(
      file,
      FileBase(
        etag: '"${result.blobSha}"',
        remoteSha: result.blobSha,
        canonicalSha: result.blobSha,
        text: utf8.decode(bytes),
      ),
    );
    await _pending.remove(ids);
  }

  /// The base after a successful save: the file is what the phone wrote.
  Future<void> _saved(PutResult result) async {
    final now = _now();
    await _saveMeta(
      SyncMeta(
        // The raw ETag is the quoted blob sha (checked live), so the
        // next check can be conditional without a download first.
        etag: '"${result.blobSha}"',
        remoteSha: result.blobSha,
        canonicalSha: result.blobSha,
        commitSha: result.commitSha,
        lastSynced: now,
        lastChecked: now,
        settings: _meta?.settings,
        matches: _meta?.matches,
      ),
    );
  }

  /// One operation: its summary. Several: the first and how many more,
  /// with every summary listed in the body.
  static String _message(List<PendingOperation> operations) {
    final first = operations.first.summary;
    if (operations.length == 1) return first;
    final others = operations.length - 1;
    final subject = '$first and $others other change${others == 1 ? '' : 's'}';
    final body = operations.map((o) => '- ${o.summary}').join('\n');
    return '$subject\n\n$body';
  }

  Future<void> _saveMeta(SyncMeta meta) async {
    meta = meta.copyWith(target: _target);
    _meta = meta;
    _setStatus(
      _status.copyWith(
        lastSynced: meta.lastSynced,
        lastChecked: meta.lastChecked,
        pendingCount: _pending.length,
      ),
    );
    await _metaStore.save(meta);
  }

  /// The base of a file beside the library into the meta; nothing is
  /// recorded before the library has a base, since the file is fetched
  /// after it.
  Future<void> _saveBase<T extends Object>(
    SyncedFile<T> file,
    FileBase? base,
  ) async {
    final meta = _meta;
    if (meta == null) return;
    await _saveMeta(file.withBase(meta, base));
  }

  static String _shaOf(Library library) =>
      gitBlobSha(utf8.encode(encodeLibrary(library)));

  /// The status for a failed call. A 404 gets two more calls to tell
  /// what is gone: the repo (or a token that no longer sees it), the
  /// branch, or the file. That is not a failed save: Retry cannot help,
  /// only the connection can be fixed (Settings › Library connection).
  Future<void> _report(GitHubException e) async {
    if (e.failure != GitHubFailure.notFound) {
      _setStatus(_status.copyWith(phase: _phaseFor(e.failure)));
      return;
    }
    MissingPart missing;
    try {
      await _api.getRepo();
      try {
        await _api.commits(path, branch: branch, limit: 1);
        missing = MissingPart.file;
      } on GitHubException catch (e) {
        if (e.failure != GitHubFailure.notFound) rethrow;
        missing = MissingPart.branch;
      }
    } on GitHubException catch (e) {
      if (e.failure != GitHubFailure.notFound) {
        // Offline or refused while asking: that state, then.
        _setStatus(_status.copyWith(phase: _phaseFor(e.failure)));
        return;
      }
      missing = MissingPart.repository;
    }
    _log('Not found on GitHub: the ${missing.name}.');
    _setStatus(_status.copyWith(phase: SyncPhase.notFound, missing: missing));
  }

  static SyncPhase _phaseFor(GitHubFailure failure) => switch (failure) {
    GitHubFailure.unauthorized ||
    GitHubFailure.forbidden => SyncPhase.tokenProblem,
    GitHubFailure.offline => SyncPhase.offline,
    _ => SyncPhase.failed,
  };

  void _setStatus(SyncStatus status) {
    final next = status.copyWith(
      pendingCount: _pending.length + (covers?.pendingCount ?? 0),
    );
    if (next == _status) return;
    _status = next;
    if (!_statusChanges.isClosed) _statusChanges.add(next);
  }
}

/// A file beside the library as GitHub has it: its text (null when the ETag
/// still matched) and the base it makes.
typedef _RemoteCopy = ({String? text, FileBase base, bool unchanged});
