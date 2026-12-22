import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'day.dart';
import 'entry.dart';
import 'library.dart';
import 'link_snapshot.dart';

/// A likely match for an album without a link (`suggestions`).
@immutable
class Suggestion {
  const Suggestion({
    required this.source,
    required this.found,
    this.seen = false,
  });

  /// The match's lookup id.
  final String source;
  final DateTime found;
  final bool seen;

  Suggestion get asSeen => Suggestion(source: source, found: found, seen: true);

  Map<String, Object?> toJson() => {
    'source': source,
    'found': dayText(found),
    if (seen) 'seen': true,
  };

  static Suggestion? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final source = _id(json['source']);
    final found = tryDay(json['found']);
    if (source == null || found == null) return null;
    return Suggestion(source: source, found: found, seen: json['seen'] == true);
  }
}

/// A link that stopped working (`broken`).
@immutable
class BrokenLink {
  const BrokenLink({
    required this.source,
    required this.notFound,
    required this.lastSeen,
    this.replacement,
    this.seen = false,
  });

  /// The dead lookup id.
  final String source;

  /// The days the source said it has no such record: the first, and the
  /// last two.
  final List<DateTime> notFound;
  final LinkSnapshot lastSeen;
  final LinkSnapshot? replacement;
  final bool seen;

  BrokenLink get asSeen => _with(replacement, seen: true);

  /// With a possible replacement found later: news again.
  BrokenLink withReplacement(LinkSnapshot found) => _with(found, seen: false);

  BrokenLink _with(LinkSnapshot? replacement, {required bool seen}) =>
      BrokenLink(
        source: source,
        notFound: notFound,
        lastSeen: lastSeen,
        replacement: replacement,
        seen: seen,
      );

  Map<String, Object?> toJson() => {
    'source': source,
    'not_found': [for (final day in notFound) dayText(day)],
    'last_seen': lastSeen.toJson(),
    'replacement': ?replacement?.toJson(),
    if (seen) 'seen': true,
  };

  static BrokenLink? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final source = _id(json['source']);
    final lastSeen = LinkSnapshot.fromJson(json['last_seen']);
    if (source == null || lastSeen == null || !json.containsKey('not_found')) {
      return null;
    }
    final days = json['not_found'];
    return BrokenLink(
      source: source,
      notFound: [
        if (days is List<Object?>)
          for (final day in days) ?tryDay(day),
      ],
      lastSeen: lastSeen,
      replacement: LinkSnapshot.fromJson(json['replacement']),
      seen: json['seen'] == true,
    );
  }
}

/// Why Libri put another link in a dead one's place.
enum RelinkReason {
  /// The source has one record where it had two.
  merged,

  /// The same album under another id.
  reissued,
}

/// A dead link Libri replaced by itself (`relinked`).
@immutable
class Relinked {
  const Relinked({
    required this.from,
    required this.to,
    required this.reason,
    required this.date,
    this.split = false,
    this.seen = false,
  });

  final String from;
  final String to;
  final RelinkReason reason;
  final DateTime date;

  /// The new record splits the seasons in another way: the entry's were
  /// kept, for the owner to look at.
  final bool split;
  final bool seen;

  Relinked copyWith({bool? split, bool? seen}) => Relinked(
    from: from,
    to: to,
    reason: reason,
    date: date,
    split: split ?? this.split,
    seen: seen ?? this.seen,
  );

  Map<String, Object?> toJson() => {
    'from': from,
    'to': to,
    'reason': reason.name,
    'date': dayText(date),
    if (split) 'split': true,
    if (seen) 'seen': true,
  };

  static Relinked? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final from = _id(json['from']);
    final to = _id(json['to']);
    final reason = RelinkReason.values
        .where((r) => r.name == json['reason'])
        .firstOrNull;
    final date = tryDay(json['date']);
    if (from == null || to == null || reason == null || date == null) {
      return null;
    }
    return Relinked(
      from: from,
      to: to,
      reason: reason,
      date: date,
      split: json['split'] == true,
      seen: json['seen'] == true,
    );
  }
}

String? _id(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// What the owner answered about online matches, and what the background
/// check found about the online links: `matches.json` beside `library.json`
/// (DESIGN.md section 8), shared with the desktop. A record, not a setting,
/// so it is a file of its own and never part of `settings.json`.
///
/// Every list is keyed by entry id, its rows in the order they came. A row
/// whose link is no longer the entry's says nothing any more: the queries
/// that take the library pass it over, and it goes with the next change to
/// the entry.
@immutable
class OnlineMatches {
  const OnlineMatches({
    this.declined = const {},
    this.noSuggestions = const [],
    this.since = const {},
    this.suggestions = const {},
    this.broken = const {},
    this.relinked = const {},
    this.kept = const {},
    this.others = const {},
  });

  /// Nothing answered and nothing found yet: a new file, or none.
  static const none = OnlineMatches();

  static const version = 1;

  /// Per entry id, the lookup ids declined with "Not this one"
  /// ("deezer:album:123456"), both in the order they came. Never an empty
  /// list.
  final Map<String, List<String>> declined;

  /// The ids of the albums no match is suggested for any more ("Stop
  /// suggesting for this album"), in the order they were added.
  final List<String> noSuggestions;

  /// The day an album came on either of the two; the first day stands.
  final Map<String, DateTime> since;

  final Map<String, Suggestion> suggestions;
  final Map<String, BrokenLink> broken;
  final Map<String, Relinked> relinked;

  /// The dead lookup id the owner keeps anyway, per entry id.
  final Map<String, String> kept;

  /// The top-level keys this build does not know, as read and in that order,
  /// written back untouched.
  final Map<String, Object?> others;

  bool get isEmpty => toJson().length == 1;

  // What it says of an entry.

  List<String> declinedOf(String entryId) => declined[entryId] ?? const [];

  bool isStopped(String entryId) => noSuggestions.contains(entryId);

  /// Whether the background check leaves the album alone: the owner said
  /// "Not this one" to a match, or to stop.
  bool isQuiet(String entryId) =>
      isStopped(entryId) || declinedOf(entryId).isNotEmpty;

  /// The entry's row, when its link is the dead one.
  BrokenLink? brokenOf(Entry entry) => switch (broken[entry.id]) {
    final row? when row.source == entry.source => row,
    _ => null,
  };

  /// The entry's row, when its link is the one Libri put there.
  Relinked? relinkedOf(Entry entry) => switch (relinked[entry.id]) {
    final row? when row.to == entry.source => row,
    _ => null,
  };

  /// Whether the owner keeps the entry's dead link.
  bool isKept(Entry entry) =>
      entry.source != null && kept[entry.id] == entry.source;

  /// Whether the entry's seasons wait for the owner to look at their split
  /// after a relink: nothing changes them meanwhile.
  bool awaitsSplit(Entry entry) => relinkedOf(entry)?.split ?? false;

  // What there is to review.

  /// The albums with a likely match to look at, oldest first.
  List<(Entry, Suggestion)> suggestionsIn(Library library) => [
    for (final MapEntry(key: id, value: row) in suggestions.entries)
      if (library.entryById(id) case final album?
          when album.isUnlinkedAlbum && !isQuiet(id))
        (album, row),
  ];

  /// The links that stopped working, oldest first.
  List<(Entry, BrokenLink)> brokenIn(Library library) => [
    for (final id in broken.keys)
      if (library.entryById(id) case final entry?)
        if (brokenOf(entry) case final row?) (entry, row),
  ];

  /// The links Libri replaced by itself, newest first.
  List<(Entry, Relinked)> relinkedIn(Library library) => _latestFirst([
    for (final id in relinked.keys)
      if (library.entryById(id) case final entry?)
        if (relinkedOf(entry) case final row?) (entry, row),
  ], (row) => row.date);

  /// The albums Libri suggests nothing for, with the day they came on the
  /// list, the latest first and those without a day last.
  List<(Entry, DateTime?)> quietIn(Library library) => _latestFirst([
    for (final id in [
      ...noSuggestions,
      for (final id in declined.keys)
        if (!isStopped(id)) id,
    ])
      if (library.entryById(id) case final album? when album.isUnlinkedAlbum)
        (album, since[id]),
  ], (day) => day);

  /// The entries with a row the owner has not seen, and the day each was
  /// written.
  List<(String, DateTime)> unseenIn(Library library) => [
    for (final (entry, row) in suggestionsIn(library))
      if (!row.seen) (entry.id, row.found),
    for (final (entry, row) in brokenIn(library))
      if (!row.seen)
        if (row.notFound.lastOrNull case final day?) (entry.id, day),
    for (final (entry, row) in relinkedIn(library))
      if (!row.seen) (entry.id, row.date),
  ];

  /// [rows] by the day [dayOf] gives, the latest first; rows of one day keep
  /// their order.
  static List<(Entry, T)> _latestFirst<T>(
    List<(Entry, T)> rows,
    DateTime? Function(T row) dayOf,
  ) {
    final placed = rows.indexed.toList()
      ..sort((a, b) {
        final (x, y) = (dayOf(a.$2.$2), dayOf(b.$2.$2));
        final byDay = x == null || y == null
            ? (x == null ? 1 : 0) - (y == null ? 1 : 0)
            : y.compareTo(x);
        return byDay != 0 ? byDay : a.$1 - b.$1;
      });
    return [for (final (_, row) in placed) row];
  }

  // The changes. Making one twice is making it once.

  /// With the match [source] declined for the entry on [date] (null in a
  /// queue from before the days were kept).
  OnlineMatches decline(String entryId, String source, {DateTime? date}) {
    final known = declinedOf(entryId);
    return _with(
      declined: known.contains(source)
          ? null
          : {
              ...declined,
              entryId: [...known, source],
            },
      since: _quietSince(entryId, date),
      suggestions: _less(suggestions, entryId),
    );
  }

  /// "Stop suggesting for this album".
  OnlineMatches stop(String entryId, {DateTime? date}) => _with(
    noSuggestions: isStopped(entryId) ? null : [...noSuggestions, entryId],
    since: _quietSince(entryId, date),
    suggestions: _less(suggestions, entryId),
  );

  /// The first day the album came on a list stands.
  Map<String, DateTime>? _quietSince(String entryId, DateTime? date) =>
      date == null || since.containsKey(entryId)
      ? null
      : {...since, entryId: date};

  /// "Suggest again": nothing is declined for the album any more.
  OnlineMatches resume(String entryId) => _with(
    declined: _less(declined, entryId),
    noSuggestions: _lessId(entryId),
    since: _less(since, entryId),
  );

  /// A look found the likely match [source] for the album.
  OnlineMatches suggest(String entryId, String source, DateTime date) =>
      suggestions[entryId]?.source == source
      ? this
      : _with(
          suggestions: {
            ...suggestions,
            entryId: Suggestion(source: source, found: date),
          },
        );

  /// A later look found it no more.
  OnlineMatches unsuggest(String entryId) =>
      _with(suggestions: _less(suggestions, entryId));

  /// The entry's link stopped working, a replacement was found for it, or
  /// the owner undid what Libri had put in its place.
  OnlineMatches breakLink(String entryId, BrokenLink row) => _with(
    broken: {...broken, entryId: row},
    relinked: _less(relinked, entryId),
    kept: _less(kept, entryId),
  );

  /// "Keep anyway": the dead link [source] stays, and is not brought up
  /// again.
  OnlineMatches keep(String entryId, String source) =>
      _with(broken: _less(broken, entryId), kept: {...kept, entryId: source});

  /// The link works again, or is gone from the entry.
  OnlineMatches mend(String entryId) => _with(
    broken: _less(broken, entryId),
    relinked: _less(relinked, entryId),
    kept: _less(kept, entryId),
  );

  /// Libri put another link in the dead one's place.
  OnlineMatches relink(String entryId, Relinked row) => _with(
    broken: _less(broken, entryId),
    relinked: {...relinked, entryId: row},
    kept: _less(kept, entryId),
  );

  /// The seasons were looked at after a relink that split them in another
  /// way.
  OnlineMatches splitSeen(String entryId) => switch (relinked[entryId]) {
    final row? when row.split => _with(
      relinked: {...relinked, entryId: row.copyWith(split: false)},
    ),
    _ => this,
  };

  /// The owner looked at the rows of these entries.
  OnlineMatches markSeen(Iterable<String> entryIds) {
    final ids = entryIds.toSet();
    Map<String, T> seen<T>(Map<String, T> rows, T Function(T row) asSeen) => {
      for (final MapEntry(key: id, value: row) in rows.entries)
        id: ids.contains(id) ? asSeen(row) : row,
    };
    return _with(
      suggestions: seen(suggestions, (row) => row.asSeen),
      broken: seen(broken, (row) => row.asSeen),
      relinked: seen(relinked, (row) => row.copyWith(seen: true)),
    );
  }

  /// Without what the entry's new link settles: what was declined for it,
  /// and what was found about the old link. "Stop suggesting" stands, should
  /// the link ever go again.
  OnlineMatches connected(String entryId) => _with(
    declined: _less(declined, entryId),
    since: isStopped(entryId) ? null : _less(since, entryId),
    suggestions: _less(suggestions, entryId),
    broken: _less(broken, entryId),
    relinked: _less(relinked, entryId),
    kept: _less(kept, entryId),
  );

  /// Without anything about the entry, for one that was deleted.
  OnlineMatches without(String entryId) =>
      connected(entryId)
          ._with(noSuggestions: _lessId(entryId), since: _less(since, entryId));

  /// The ids of every entry the file has a row for.
  Set<String> get entryIds => {
    ...declined.keys,
    ...noSuggestions,
    ...since.keys,
    ...suggestions.keys,
    ...broken.keys,
    ...relinked.keys,
    ...kept.keys,
  };

  /// Whether the file has a row for the entry.
  bool mentions(String entryId) => entryIds.contains(entryId);

  static Map<String, T> _less<T>(Map<String, T> rows, String entryId) =>
      rows.containsKey(entryId) ? ({...rows}..remove(entryId)) : rows;

  List<String> _lessId(String entryId) => [
    for (final id in noSuggestions)
      if (id != entryId) id,
  ];

  OnlineMatches _with({
    Map<String, List<String>>? declined,
    List<String>? noSuggestions,
    Map<String, DateTime>? since,
    Map<String, Suggestion>? suggestions,
    Map<String, BrokenLink>? broken,
    Map<String, Relinked>? relinked,
    Map<String, String>? kept,
  }) => OnlineMatches(
    declined: declined ?? this.declined,
    noSuggestions: noSuggestions ?? this.noSuggestions,
    since: since ?? this.since,
    suggestions: suggestions ?? this.suggestions,
    broken: broken ?? this.broken,
    relinked: relinked ?? this.relinked,
    kept: kept ?? this.kept,
    others: others,
  );

  /// A list is left out while empty, so a new file is `{"version": 1}`.
  Map<String, Object?> toJson() => {
    'version': version,
    if (declined.isNotEmpty) 'declined': declined,
    if (noSuggestions.isNotEmpty) 'no_suggestions': noSuggestions,
    if (since.isNotEmpty) 'since': _rows(since, dayText),
    if (suggestions.isNotEmpty)
      'suggestions': _rows(suggestions, (row) => row.toJson()),
    if (broken.isNotEmpty) 'broken': _rows(broken, (row) => row.toJson()),
    if (relinked.isNotEmpty) 'relinked': _rows(relinked, (row) => row.toJson()),
    if (kept.isNotEmpty) 'kept': kept,
    ...others,
  };

  static Map<String, Object?> _rows<T>(
    Map<String, T> rows,
    Object? Function(T row) toJson,
  ) => {
    for (final MapEntry(key: id, value: row) in rows.entries) id: toJson(row),
  };

  /// The same file, byte for byte: the order counts.
  @override
  bool operator ==(Object other) =>
      other is OnlineMatches &&
      (identical(this, other) || jsonEncode(other) == jsonEncode(this));

  @override
  int get hashCode => jsonEncode(this).hashCode;
}
