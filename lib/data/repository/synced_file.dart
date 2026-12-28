import 'dart:convert';

import '../github/git_blob.dart';
import '../sync/pending_queue.dart';
import '../sync/sync_meta.dart';
import 'local_cache.dart';

/// A file synced beside `library.json` (DESIGN.md sections 8 and 10b):
/// `settings.json` or `matches.json`. What [GitHubLibraryRepository] needs
/// to know to compare it with GitHub's copy and to save it, so that every
/// such file is read, written and merged by the same code.
class SyncedFile<T extends Object> {
  SyncedFile({
    required this.name,
    required this.path,
    required this.empty,
    required this.cache,
    required this._baseOf,
    required this._withBase,
    required this._queuedIn,
    required this._applied,
    required this._messageFor,
  });

  /// What the commit messages call its content: "settings".
  final String name;

  /// The file inside the repo.
  final String path;

  /// What it holds while there is no such file.
  final T empty;

  /// The phone's copy.
  final LocalCache<T> cache;

  final FileBase? Function(SyncMeta? meta) _baseOf;
  final SyncMeta Function(SyncMeta meta, FileBase? base) _withBase;
  final List<PendingOperation> Function(PendingQueue queue) _queuedIn;
  final T Function(PendingOperation pending, T value) _applied;
  final String Function(List<PendingOperation> operations) _messageFor;

  /// The phone's copy, once loaded.
  T get current => cache.current!;

  String encode(T value) => cache.encode(value);
  T decode(String text) => cache.decode(text);

  /// The blob sha of [value] in the canonical form.
  String shaOf(T value) => gitBlobSha(utf8.encode(encode(value)));

  String get localSha => shaOf(current);

  /// Its base in the sync meta, or null until it was first fetched.
  FileBase? baseOf(SyncMeta? meta) => _baseOf(meta);

  /// Null for none: the phone's copy is no copy of GitHub's any more.
  SyncMeta withBase(SyncMeta meta, FileBase? base) => _withBase(meta, base);

  /// The queued operations that change this file, in order.
  List<PendingOperation> queuedIn(PendingQueue queue) => _queuedIn(queue);

  /// [value] with one of those operations applied.
  T applied(PendingOperation pending, T value) => _applied(pending, value);

  /// [value] with all of them on top.
  T withQueue(PendingQueue queue, T value) =>
      queuedIn(queue).fold(value, (value, pending) => applied(pending, value));

  /// The message of the commit that carries [operations].
  String messageFor(List<PendingOperation> operations) =>
      _messageFor(operations);
}
