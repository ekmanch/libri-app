import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

/// Says when the background check of the online links looks at its next
/// title (DESIGN.md 10c): first some minutes after the start, then one title
/// at a time, and only while the app is in front and nobody has touched it
/// for a while. There is no Android background service: closed, nothing is
/// checked.
class LinkCheckRunner {
  LinkCheckRunner({
    required this.check,
    required this.isFree,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Checks one title.
  final Future<void> Function() check;

  /// Whether nothing else is going on: no screen, sheet or dialog over the
  /// home, and no other check running.
  final FutureOr<bool> Function() isFree;
  final DateTime Function() _now;

  static const delay = Duration(seconds: 150);
  static const every = Duration(seconds: 40);
  static const idle = Duration(seconds: 20);

  Timer? _timer;
  DateTime? _touched;
  bool _inFront = true;
  bool _busy = false;

  void start() {
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _next(delay);
  }

  void dispose() {
    if (_timer == null) return;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _timer?.cancel();
    _timer = null;
  }

  // The app coming to the front counts as a touch: somebody opened it.
  set inFront(bool inFront) {
    _inFront = inFront;
    if (inFront) _touched = _now();
  }

  void _onPointer(PointerEvent event) => _touched = _now();

  void _next(Duration after) => _timer = Timer(after, () async {
    _next(every);
    await tick();
  });

  /// Checks a title, unless this is no time for it.
  @visibleForTesting
  Future<void> tick() async {
    final touched = _touched;
    if (_busy ||
        !_inFront ||
        (touched != null && _now().difference(touched) < idle)) {
      return;
    }
    _busy = true;
    try {
      if (await isFree()) await check();
    } on Object catch (e) {
      debugPrint('link check: $e');
    } finally {
      _busy = false;
    }
  }
}
