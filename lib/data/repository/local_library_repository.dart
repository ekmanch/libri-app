import '../covers/cover_store.dart';

import 'dart:async';
import 'dart:io';

import '../library_codec.dart';
import '../matches_codec.dart';
import '../models/app_settings.dart';
import '../models/library.dart';
import '../models/online_matches.dart';
import '../operations/library_operation.dart';
import '../operations/match_operations.dart';
import '../operations/settings_operations.dart';
import '../settings_codec.dart';
import '../storage/atomic_file.dart';
import '../sync/notice.dart';
import '../sync/pending_queue.dart';
import '../sync/sync_meta.dart';
import 'handover.dart';
import 'library_repository.dart';
import 'local_cache.dart';

/// Keeps the library in a `library.json` on the device, so changes survive
/// a restart. The file is written in the canonical form after every change
/// that alters it. The settings and the answers about online matches live in
/// a `settings.json` and a `matches.json` beside it ([settingsFile],
/// [matchesFile]; in memory when none is given), kept the same way.
///
/// On the first start there is no file yet; it is created from [seed] (the
/// bundled fixture until the GitHub connection exists). A file that cannot
/// be read is never overwritten: it is renamed aside with an `.unreadable`
/// suffix and the library starts again from [seed].
class LocalLibraryRepository
    with HandsOver, SavesFoundSplits, TidiesMatches
    implements LibraryRepository {
  LocalLibraryRepository(
    this.file, {
    required this.seed,
    File? settingsFile,
    File? matchesFile,
    this.covers,
    this.pending,
    this.meta,
    this.after,
    this.onAside,
  }) {
    _settings = LocalCache<AppSettings>(
      settingsFile,
      // With what is queued, which is not lost with the file.
      seed: () async => encodeSettings(
        [...?pending?.settingsOperations].fold(
          AppSettings.defaults,
          (settings, o) => o.settings!.apply(settings),
        ),
      ),
      encode: encodeSettings,
      decode: decodeSettings,
      after: _ready(),
      onSeeded: (aside) =>
          _startedAnew(aside, (meta) => meta.copyWith(settings: null)),
    );
    _matches = LocalCache<OnlineMatches>(
      matchesFile,
      seed: () async => encodeMatches(
        [...?pending?.matchOperations]
            .fold(OnlineMatches.none, (matches, o) => o.match!.apply(matches)),
      ),
      encode: encodeMatches,
      decode: decodeMatches,
      after: _ready(),
      onSeeded: (aside) =>
          _startedAnew(aside, (meta) => meta.copyWith(matches: null)),
    );
  }

  final File file;

  /// The owner's own covers, when the library is kept on the phone: the
  /// `covers/` folder beside [file] is then the whole list (DESIGN.md
  /// section 10d). Only carried here, for `coverStoreProvider`.
  final CoverStore? covers;
  late final LocalCache<AppSettings> _settings;
  late final LocalCache<OnlineMatches> _matches;

  /// With the library kept on the phone: the changes to the two files beside
  /// it, for the next connection to save. Those to the library itself need
  /// no queue, since it is compared with its base then.
  final PendingQueue? pending;

  /// The bases of the files, for the next connection. One goes when its file
  /// starts anew: against it, a file that is empty because it could not be
  /// read would look like a change made here, and be saved over GitHub's.
  final SyncMetaStore? meta;

  /// The files are read when this is done ([Handover.settled]).
  final Future<void>? after;

  /// Hears of a file that could not be read.
  final void Function(Aside aside)? onAside;

  /// The library text for a new install.
  final Future<String> Function() seed;
  final _changes = StreamController<Library>.broadcast();
  Future<Library>? _loading;
  Library? _library;

  /// The text last written (or read), to skip writes that change nothing.
  String? _written;

  /// Writes run one after another, in the order the changes were applied.
  Future<void> _writing = Future.value();

  Future<void> _ready() async {
    await after;
    await pending?.load();
  }

  /// A file starts from its seed: it is no copy of GitHub's any more.
  Future<void> _startedAnew(
    Aside? aside,
    SyncMeta? Function(SyncMeta meta) without,
  ) {
    // One after the other: each writes the whole `sync.json`.
    return _metaChange = _metaChange.then((_) async {
      if (aside != null) onAside?.call(aside);
      final store = meta;
      final base = await store?.load();
      if (store == null || base == null) return;
      final next = without(base);
      await (next == null ? store.delete() : store.save(next));
    });
  }

  Future<void> _metaChange = Future.value();

  @override
  Future<Library> load() async {
    if (_library != null) return _library!;
    _loading ??= _read();
    final loaded = await _loading!;
    // An apply may have run while the file was loading; keep its result.
    return _library ??= loaded;
  }

  Future<Library> _read() async {
    await _ready();
    Aside? aside;
    if (await file.exists()) {
      final text = await file.readAsString();
      try {
        final library = decodeLibrary(text);
        _written = text;
        return library;
      } on Object catch (e) {
        aside = await putAside(file, e);
      }
    }
    await _startedAnew(aside, (_) => null);
    final library = decodeLibrary(await seed());
    await _save(library);
    return library;
  }

  @override
  Stream<Library> watch() async* {
    yield await load();
    yield* _changes.stream;
  }

  /// Applies [operation], shows the result at once and returns when the
  /// file is written. A failed write is rethrown here; the change stays in
  /// memory and is written with the next one.
  @override
  Future<Library> apply(LibraryOperation operation) async {
    Library? before;
    final next = await change(
      ready: load,
      make: () async {
        // Read here: another change may have landed while it loaded, and
        // this one must build on it.
        final current = _library!;
        final next = operation.apply(current);
        if (next == current) return current;
        before = current;
        _library = next;
        _changes.add(next);
        await _save(next);
        return next;
      },
      elsewhere: (repository) => repository.apply(operation),
      unchanged: () => _library ?? const Library(),
    );
    final current = before;
    // Nothing changed, or another repository made the change.
    if (current == null) return next;
    await tidyMatches(current, next);
    noteSplitChange(operation, current);
    return saveFoundSplits(current, next);
  }

  /// Swaps in a whole library, e.g. a fresh copy from GitHub, shows it at
  /// once and returns when the file is written. Nothing happens when it
  /// is the library already held.
  Future<Library> replace(Library library) async {
    await load();
    if (library == _library) return library;
    _library = library;
    _changes.add(library);
    await _save(library);
    return library;
  }

  @override
  Future<AppSettings> loadSettings() => _settings.load();

  @override
  Stream<AppSettings> watchSettings() => _settings.watch();

  @override
  Future<AppSettings> applySettings(SettingsOperation operation) => _applyTo(
    _settings,
    operation,
    operation.apply,
    operation.summary,
    (repository) => repository.applySettings(operation),
    AppSettings.defaults,
  );

  @override
  Future<OnlineMatches> loadMatches() => _matches.load();

  @override
  Stream<OnlineMatches> watchMatches() => _matches.watch();

  @override
  Future<OnlineMatches> applyMatches(MatchOperation operation) => _applyTo(
    _matches,
    operation,
    operation.apply,
    (_) => operation.summary(_library ?? const Library()),
    (repository) => repository.applyMatches(operation),
    OnlineMatches.none,
  );

  Future<T> _applyTo<T extends Object>(
    LocalCache<T> cache,
    Object operation,
    T Function(T value) apply,
    String Function(T before) summary,
    Future<T> Function(LibraryRepository repository) elsewhere,
    T empty,
  ) => change(
    ready: cache.load,
    make: () async {
      final latest = cache.current!;
      if (apply(latest) == latest) return latest;
      await pending?.add(operation, summary(latest));
      return cache.update(apply);
    },
    elsewhere: elsewhere,
    unchanged: () => cache.current ?? empty,
  );

  /// Removes the files (Disconnect). The in-memory library stays until the
  /// repository is disposed.
  Future<void> delete() {
    final deletion = _writing.then((_) async {
      if (await file.exists()) await file.delete();
      _written = null;
    });
    _writing = deletion.catchError((Object _) {});
    return Future.wait([deletion, _settings.delete(), _matches.delete()]);
  }

  Future<void> _save(Library library) {
    final write = _writing.then((_) async {
      // A later change may already be in memory; write the newest.
      final text = encodeLibrary(_library ?? library);
      if (text == _written) return;
      await writeAtomically(file, text);
      _written = text;
    });
    // Keep the chain going after a failure; the caller still sees it.
    _writing = write.catchError((Object _) {});
    return write;
  }

  /// The current in-memory library, if loaded.
  Library? get current => _library;

  /// Waits for every pending write.
  Future<void> flush() async {
    await settled;
    await Future.wait([
      _writing,
      _settings.flush(),
      _matches.flush(),
      ?pending?.flush(),
    ]);
  }

  void dispose() {
    close();
    // The changes under way are still written.
    unawaited(
      settled.then((_) {
        _changes.close();
        _settings.dispose();
        _matches.dispose();
      }),
    );
  }
}
