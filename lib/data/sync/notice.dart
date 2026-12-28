import 'package:flutter/foundation.dart';

import 'replay.dart';

/// A file on this phone that could not be read, and where it went.
@immutable
class Aside {
  const Aside({required this.name, required this.reason, required this.keptAs});

  /// "settings.json".
  final String name;
  final String reason;

  /// The name it has now: "settings.json.2026-12-28T10-15-00.unreadable".
  final String keptAs;
}

/// What the owner must hear of once, in a dialog over everything: the
/// changes a sync could not make on GitHub's copy, and a file on this phone
/// that could not be read. Nothing is dropped without a word (DESIGN.md
/// section 10b; the desktop's `screens/notice.rs`, word for word).
@immutable
class Notice {
  const Notice({required this.title, required this.text, required this.rows});

  final String title;
  final String text;

  /// What it is about, each with a line under it, which may be empty.
  final List<(String, String)> rows;

  /// How many rows are listed; the rest are counted.
  static const _most = 8;

  /// The queued changes that GitHub's copy left no place for.
  factory Notice.lost(List<LostChange> lost) => Notice(
    title: lost.length == 1
        ? 'A change was not saved'
        : '${lost.length} changes were not saved',
    text: 'The library changed on GitHub before Libri could save your changes.',
    rows: [
      for (final change in lost.take(_most))
        (
          change.summary,
          switch (change.why) {
            LostWhy.there =>
              'It was on GitHub already, with other details. Those were kept.',
            LostWhy.gone => 'What it changes is no longer in the library.',
          },
        ),
      if (lost.length > _most) ('And ${lost.length - _most} more', ''),
    ],
  );

  /// A file here that was put aside; [keptLocally] when there is no GitHub
  /// to read it from again.
  factory Notice.aside(Aside aside, {required bool keptLocally}) {
    final next = !keptLocally
        ? "Libri reads GitHub's copy instead."
        : aside.name == 'library.json'
        ? 'Libri starts with an empty library. Connect to GitHub again to '
              'get its copy.'
        : 'Libri starts it anew.';
    return Notice(
      title: "${aside.name} here can't be read",
      text: 'It was kept as ${aside.keptAs}. $next',
      rows: [(aside.reason, '')],
    );
  }
}
