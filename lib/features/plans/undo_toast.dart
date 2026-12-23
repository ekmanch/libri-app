import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../widgets/app_toast.dart';
import '../shell/app_shell.dart';

/// A message over the floating navigation with Undo at its end (Plans › Plan
/// (Christmas, all tab, removed)). It leaves on its own after six seconds, and
/// like every message at the bottom it can be swiped away sideways. A new one
/// takes the place of the one shown, so only the last change can be undone.
void showUndoToast(
  ScaffoldMessengerState messenger, {
  required String message,
  required FutureOr<void> Function() onUndo,
}) {
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        // 16 dp over the navigation (its pill is 62 high with the border,
        // 20 from the bottom), 16 dp from the sides.
        margin: const EdgeInsets.fromLTRB(
          16,
          0,
          16,
          AppShell.contentBottomPadding - 2,
        ),
        padding: EdgeInsets.zero,
        elevation: 0,
        backgroundColor: Colors.transparent,
        // The toast draws its own shadow, outside the bar's bounds.
        clipBehavior: Clip.none,
        content: AppToast(
          message: message,
          action: 'Undo',
          onAction: () {
            messenger.hideCurrentSnackBar();
            onUndo();
          },
        ),
      ),
    );
}
