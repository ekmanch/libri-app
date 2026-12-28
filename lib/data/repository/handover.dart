import 'dart:async';

import 'library_repository.dart';

/// Where a change goes when the repository it was made on is replaced while
/// it still runs: a disconnect that keeps the library on the phone, a
/// reconnect, a new token (DESIGN.md section 10b). The repository that comes
/// after takes it, so it is saved as any other change is.
class Handover {
  LibraryRepository? _current;
  Completer<LibraryRepository>? _next;

  /// The changes the repository in use still writes. The one that comes
  /// after reads its files when these are done.
  Future<void> get settled => switch (_current) {
    final HandsOver current => current.settled,
    _ => Future.value(),
  };

  /// [repository] is the one in use from now on.
  void take(LibraryRepository repository) {
    _current = repository;
    _next?.complete(repository);
    _next = null;
  }

  /// The repository that came, or comes, after [old].
  Future<LibraryRepository> after(LibraryRepository old) {
    final current = _current;
    if (current != null && !identical(current, old)) {
      return Future.value(current);
    }
    return (_next ??= Completer()).future;
  }
}

/// A repository on files that others take over ([Handover]).
mixin HandsOver implements LibraryRepository {
  /// Set by the provider that builds the repository. Without one a change
  /// that comes too late changes nothing.
  Handover? handover;

  bool _closed = false;
  bool _deleted = false;
  final Set<Future<void>> _running = {};

  /// Whether another repository has the files now, or none.
  bool get closed => _closed;

  /// No change is made here any more. With [deleted] the library went with
  /// the files, and what still comes goes with it.
  void close({bool deleted = false}) {
    _closed = true;
    _deleted = _deleted || deleted;
  }

  /// Completes when the changes under way are written.
  Future<void> get settled => Future.wait([..._running]);

  /// Makes a change with [make] once [ready], or [elsewhere] when this
  /// repository was closed before it began. [make] looks at the value and
  /// changes it; [unchanged] is what a change to a deleted library gives.
  Future<T> change<T>({
    required Future<void> Function() ready,
    required Future<T> Function() make,
    required Future<T> Function(LibraryRepository next) elsewhere,
    required T Function() unchanged,
  }) async {
    if (!_closed) {
      try {
        await ready();
      } on Object {
        if (!_closed) rethrow;
      }
    }
    if (!_closed) {
      final making = make();
      final done = making.then<void>((_) {}, onError: (Object _) {});
      _running.add(done);
      unawaited(done.whenComplete(() => _running.remove(done)));
      return making;
    }
    final handover = this.handover;
    if (_deleted || handover == null) return unchanged();
    return elsewhere(await handover.after(this));
  }
}
