import 'dart:convert';

import 'package:flutter/foundation.dart';

/// What the owner answered about online matches: `matches.json` beside
/// `library.json` (DESIGN.md section 8), shared with the desktop. A record,
/// not a setting, so it is a file of its own and never part of
/// `settings.json`.
@immutable
class OnlineMatches {
  const OnlineMatches({
    this.declined = const {},
    this.noSuggestions = const [],
    this.others = const {},
  });

  /// Nothing answered yet: a new file, or none.
  static const none = OnlineMatches();

  static const version = 1;

  /// Per entry id, the lookup ids declined with "Not this one"
  /// ("deezer:album:123456"), both in the order they came. Never an empty
  /// list.
  final Map<String, List<String>> declined;

  /// The ids of the albums no match is suggested for any more ("Stop
  /// suggesting for this album"), in the order they were added.
  final List<String> noSuggestions;

  /// The top-level keys this build does not use, as read and in that order:
  /// what the desktop's own link check writes. They are written back
  /// untouched, but for the rows an answer here settles, and those of an
  /// entry that is gone ([without]).
  final Map<String, Object?> others;

  bool get isEmpty =>
      declined.isEmpty && noSuggestions.isEmpty && others.isEmpty;

  List<String> declinedOf(String entryId) => declined[entryId] ?? const [];

  bool isStopped(String entryId) => noSuggestions.contains(entryId);

  /// With the match [source] declined for the entry; once is enough.
  OnlineMatches decline(String entryId, String source) {
    final known = declinedOf(entryId);
    if (known.contains(source)) return this;
    return _with(
      declined: {
        ...declined,
        entryId: [...known, source],
      },
      others: _othersWithout(entryId, const {_suggestions}),
    );
  }

  OnlineMatches stop(String entryId) => isStopped(entryId)
      ? this
      : _with(
          noSuggestions: [...noSuggestions, entryId],
          others: _othersWithout(entryId, const {_suggestions}),
        );

  /// Without what the entry's new link settles, once it is connected: what
  /// was declined for it, and what the desktop's link check had found.
  /// "Stop suggesting" stands, should the link ever go again.
  OnlineMatches connected(String entryId) => _with(
    declined: {...declined}..remove(entryId),
    others: _othersWithout(entryId, {
      _suggestions,
      'broken',
      'relinked',
      'kept',
      // The day it came on a list, one of which it may still be on.
      if (!isStopped(entryId)) 'since',
    }),
  );

  /// The desktop's list of likely matches still to be answered.
  static const _suggestions = 'suggestions';

  /// Without anything about the entry, for one that was deleted: its rows
  /// here and in the [others], whose lists are keyed by entry id too. A
  /// list it empties goes with it, as an empty list is never written.
  OnlineMatches without(String entryId) {
    if (!mentions(entryId)) return this;
    return OnlineMatches(
      declined: {...declined}..remove(entryId),
      noSuggestions: [
        for (final id in noSuggestions)
          if (id != entryId) id,
      ],
      others: _othersWithout(entryId),
    );
  }

  /// The [others] without the entry's rows, in the lists named by [keys] or
  /// in all of them.
  Map<String, Object?> _othersWithout(String entryId, [Set<String>? keys]) => {
    for (final MapEntry(:key, :value) in others.entries)
      if ((keys?.contains(key) ?? true) &&
          value is Map<String, Object?> &&
          value.containsKey(entryId)) ...{
        if (value.length > 1) key: {...value}..remove(entryId),
      } else
        key: value,
  };

  /// Whether the file has a row for the entry.
  bool mentions(String entryId) =>
      declined.containsKey(entryId) ||
      isStopped(entryId) ||
      others.values.any(
        (rows) => rows is Map<String, Object?> && rows.containsKey(entryId),
      );

  OnlineMatches _with({
    Map<String, List<String>>? declined,
    List<String>? noSuggestions,
    Map<String, Object?>? others,
  }) => OnlineMatches(
    declined: declined ?? this.declined,
    noSuggestions: noSuggestions ?? this.noSuggestions,
    others: others ?? this.others,
  );

  /// Both lists are left out while empty, so a new file is
  /// `{"version": 1}`.
  Map<String, Object?> toJson() => {
    'version': version,
    if (declined.isNotEmpty) 'declined': declined,
    if (noSuggestions.isNotEmpty) 'no_suggestions': noSuggestions,
    ...others,
  };

  /// The same file, byte for byte: the order counts.
  @override
  bool operator ==(Object other) =>
      other is OnlineMatches &&
      (identical(this, other) ||
          jsonEncode(other.toJson()) == jsonEncode(toJson()));

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}
