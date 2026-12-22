import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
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
        content: _UndoToast(
          message: message,
          onUndo: () {
            messenger.hideCurrentSnackBar();
            onUndo();
          },
        ),
      ),
    );
}

class _UndoToast extends StatelessWidget {
  const _UndoToast({required this.message, required this.onUndo});

  final String message;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final radius = BorderRadius.circular(14);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: colors.toastShadow,
      ),
      child: Material(
        color: colors.surfaceHigh,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 0, 14),
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium!.copyWith(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              child: InkWell(
                onTap: onUndo,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      'Undo',
                      style: theme.textTheme.labelLarge!.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                        color: AccentColors.of(context).link,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
