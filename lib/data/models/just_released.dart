import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'date_only_converter.dart';

/// One title of `just_released` in `settings.json` (DESIGN.md section 8):
/// something from Coming soon that came out since Libri was last opened
/// and is still waiting on Home's Just released card. [id] is the entry's
/// id, [season] the season's number for a new season, [shown] the day it
/// entered the list on either app; it leaves [shownDays] days later.
///
/// Fields this build does not know ([extra]) are written back as read, and
/// an item that has any is kept but never listed: it names something only
/// a newer build can tell apart.
@immutable
class JustReleasedItem {
  const JustReleasedItem({
    required this.id,
    this.season,
    required this.shown,
    this.extra = const {},
  });

  /// How long a title waits before it leaves on its own.
  static const shownDays = 7;

  final String id;
  final int? season;
  final DateTime shown;
  final Map<String, Object?> extra;

  /// What tells one item from another: `shows/dark-2017#3` for a season,
  /// the entry's id otherwise.
  String get key => extra.isEmpty ? plainKey : '$plainKey+${jsonEncode(extra)}';

  String get plainKey => keyOf(id, season);

  static String keyOf(String id, int? season) =>
      season == null ? id : '$id#$season';

  /// Whether this build knows what the item names.
  bool get isKnown => extra.isEmpty;

  /// Gone on [today]: [shownDays] days after it was first shown.
  bool expiredOn(DateTime today) => !DateTime(
    today.year,
    today.month,
    today.day,
  ).isBefore(DateTime(shown.year, shown.month, shown.day + shownDays));

  Map<String, Object?> toJson() => {
    'id': id,
    'season': ?season,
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
    return JustReleasedItem(
      id: id,
      season: season as int?,
      shown: day,
      extra: {
        for (final e in json.entries)
          if (!const {'id', 'season', 'shown'}.contains(e.key)) e.key: e.value,
      },
    );
  }

  /// By id, then season (an entry before its seasons), then the rest.
  static int compare(JustReleasedItem a, JustReleasedItem b) {
    final byId = a.id.compareTo(b.id);
    if (byId != 0) return byId;
    final bySeason = (a.season ?? 0).compareTo(b.season ?? 0);
    return bySeason != 0 ? bySeason : a.key.compareTo(b.key);
  }

  @override
  bool operator ==(Object other) =>
      other is JustReleasedItem && other.key == key && other.shown == shown;

  @override
  int get hashCode => Object.hash(key, shown);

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
    required this.released,
    this.title = '',
  });

  final String id;
  final int? season;
  final DateTime released;
  final String title;

  String get key => JustReleasedItem.keyOf(id, season);

  Map<String, Object?> toJson() => {
    'id': id,
    'season': ?season,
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
