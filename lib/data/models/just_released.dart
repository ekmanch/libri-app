import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'date_only_converter.dart';

/// One title of `just_released` in `settings.json` (DESIGN.md section 8):
/// something from Coming soon that came out since Libri was last opened
/// and is still waiting on Home's Just released card. [id] is the entry's
/// id, [season] the season's number for a new season, [shown] the day it
/// entered the list on either app; it leaves [shownDays] days later. A
/// later part of a season ("Season 3, Part 2") has [part] too, the number
/// in its Not interested key (`anime/frieren#3.2`), and [released], the
/// part's date: `library.json` does not hold it, so the item carries it
/// for the other app.
///
/// Fields this build does not know ([extra]) are written back as read, and
/// an item that has any is kept but never listed: it names something only
/// a newer build can tell apart.
@immutable
class JustReleasedItem {
  const JustReleasedItem({
    required this.id,
    this.season,
    this.part,
    this.released,
    required this.shown,
    this.extra = const {},
  });

  /// The item a [candidate] becomes on [shown]; only a part keeps its date.
  factory JustReleasedItem.of(
    JustReleasedCandidate candidate,
    DateTime shown,
  ) => JustReleasedItem(
    id: candidate.id,
    season: candidate.season,
    part: candidate.part,
    released: candidate.part == null ? null : candidate.released,
    shown: shown,
  );

  /// How long a title waits before it leaves on its own.
  static const shownDays = 7;

  final String id;
  final int? season;
  final int? part;

  /// The part's release day; null for an entry or a season, whose date is
  /// in `library.json`.
  final DateTime? released;
  final DateTime shown;
  final Map<String, Object?> extra;

  /// What tells one item from another: `shows/dark-2017#3` for a season,
  /// `anime/frieren#3.2` for a part, the entry's id otherwise.
  String get key => extra.isEmpty ? plainKey : '$plainKey+${jsonEncode(extra)}';

  String get plainKey => keyOf(id, season, part);

  static String keyOf(String id, int? season, [int? part]) => season == null
      ? id
      : part == null
      ? '$id#$season'
      : '$id#$season.$part';

  /// Whether this build knows what the item names. A part needs its
  /// season and its date.
  bool get isKnown =>
      extra.isEmpty && (part == null || (season != null && released != null));

  /// Gone on [today]: [shownDays] days after it was first shown.
  bool expiredOn(DateTime today) => !DateTime(
    today.year,
    today.month,
    today.day,
  ).isBefore(DateTime(shown.year, shown.month, shown.day + shownDays));

  Map<String, Object?> toJson() => {
    'id': id,
    'season': ?season,
    'part': ?part,
    if (released case final released?)
      'released': DateOnlyConverter.formatDate(released),
    'shown': DateOnlyConverter.formatDate(shown),
    ...extra,
  };

  /// Null for anything that is not an item: no id, or no readable day.
  static JustReleasedItem? tryParse(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final season = json['season'];
    final shown = json['shown'];
    if (id is! String || shown is! String) return null;
    if (season != null && season is! int) return null;
    final DateTime day;
    try {
      day = const DateOnlyConverter().fromJson(shown);
    } on FormatException {
      return null;
    }
    // A part or a date that cannot be read stays as it is, among the
    // unknown fields, and the item is not listed.
    final known = {'id', 'season', 'shown'};
    final part = json['part'];
    if (part is int) known.add('part');
    DateTime? released;
    if (json['released'] case final String text) {
      try {
        released = const DateOnlyConverter().fromJson(text);
        known.add('released');
      } on FormatException {
        released = null;
      }
    }
    return JustReleasedItem(
      id: id,
      season: season as int?,
      part: part is int ? part : null,
      released: released,
      shown: day,
      extra: {
        for (final e in json.entries)
          if (!known.contains(e.key)) e.key: e.value,
      },
    );
  }

  /// By id, then season (an entry before its seasons), then part (a season
  /// before its parts), then the rest.
  static int compare(JustReleasedItem a, JustReleasedItem b) {
    final byId = a.id.compareTo(b.id);
    if (byId != 0) return byId;
    final bySeason = (a.season ?? 0).compareTo(b.season ?? 0);
    if (bySeason != 0) return bySeason;
    final byPart = (a.part ?? 0).compareTo(b.part ?? 0);
    return byPart != 0 ? byPart : a.key.compareTo(b.key);
  }

  @override
  bool operator ==(Object other) =>
      other is JustReleasedItem &&
      other.key == key &&
      other.released == released &&
      other.shown == shown;

  @override
  int get hashCode => Object.hash(key, released, shown);

  @override
  String toString() => 'JustReleasedItem($key, shown ${toJson()['shown']})';
}

/// A title that may belong in `just_released`: its release day is exact and
/// has come. The operations judge it against the settings they land on.
/// [title] is for the commit message only.
@immutable
class JustReleasedCandidate {
  const JustReleasedCandidate({
    required this.id,
    this.season,
    this.part,
    required this.released,
    this.title = '',
  });

  final String id;
  final int? season;
  final int? part;
  final DateTime released;
  final String title;

  String get key => JustReleasedItem.keyOf(id, season, part);

  Map<String, Object?> toJson() => {
    'id': id,
    'season': ?season,
    'part': ?part,
    'released': DateOnlyConverter.formatDate(released),
    if (title.isNotEmpty) 'title': title,
  };

  static JustReleasedCandidate? tryParse(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final released = json['released'];
    if (id is! String || released is! String) return null;
    try {
      return JustReleasedCandidate(
        id: id,
        season: json['season'] as int?,
        part: json['part'] as int?,
        released: const DateOnlyConverter().fromJson(released),
        title: json['title'] as String? ?? '',
      );
    } on Object {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is JustReleasedCandidate &&
      other.key == key &&
      other.released == released;

  @override
  int get hashCode => Object.hash(key, released);

  @override
  String toString() => 'JustReleasedCandidate(${toJson()})';
}
