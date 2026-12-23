import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'day.dart';
import 'entry.dart';
import 'media_type.dart';
import 'released.dart';

/// What an online link showed: the record as its source had it when it was
/// last read, in the shape the Broken links screen compares and
/// `matches.json` keeps (`broken.last_seen`, `broken.replacement`; DESIGN.md
/// section 8). Every field but the source and the title is left out while it
/// is unknown, and the keys keep the desktop's order.
@immutable
class LinkSnapshot {
  const LinkSnapshot({
    required this.source,
    required this.title,
    this.creator,
    this.released,
    this.cover,
    this.seenOn,
    this.album,
    this.length,
    this.tracks = const [],
    this.seasons = const [],
    this.runtime,
    this.director,
    this.cast = const [],
    this.imdb,
    this.mal,
    this.developer,
    this.platforms = const [],
    this.pages,
    this.publisher,
    this.edition,
    this.isbn,
  });

  /// What the library itself knows of the entry's link, for a link that was
  /// dead before this phone ever read it. [tracks] is the album's list as
  /// the phone has it, when it has one.
  factory LinkSnapshot.ofEntry(
    Entry entry, {
    List<SeenTrack> tracks = const [],
  }) {
    final creator = entry.creator?.trim() ?? '';
    return LinkSnapshot(
      source: entry.source ?? '',
      title: entry.title,
      creator: creator.isEmpty ? null : entry.creator,
      released: entry.firstSeason?.released ?? entry.released,
      album: entry.album,
      tracks: entry.type != MediaType.music
          ? const []
          : tracks.isNotEmpty
          ? tracks
          : [
              for (final track in entry.tracks ?? const [])
                if (track.n != null)
                  SeenTrack(
                    title: track.title,
                    length: track.length,
                    disc: track.disc,
                  ),
            ],
      seasons: [
        for (final season in entry.seasons ?? const [])
          SeenSeason(season.season),
      ],
      pages: entry.pages,
      platforms: [?entry.platform],
    );
  }

  /// The lookup id it is the record of.
  final String source;
  final String title;
  final String? creator;
  final Released? released;

  /// The cover's address, as the image cache keeps it.
  final String? cover;

  /// The day the record was read.
  final DateTime? seenOn;

  // Music: a song's album and length ("4:31"), an album's tracks.
  final String? album;
  final String? length;
  final List<SeenTrack> tracks;

  /// Shows and anime series, the specials as season 0.
  final List<SeenSeason> seasons;

  // Movies (the runtime in minutes), and the ids other catalogs know a title
  // by.
  final int? runtime;
  final String? director;
  final List<String> cast;
  final String? imdb;
  final int? mal;

  // Games.
  final String? developer;
  final List<String> platforms;

  // Books.
  final int? pages;
  final String? publisher;
  final String? edition;
  final String? isbn;

  /// Whether it is of a song rather than an album.
  bool get isSong => source.contains(':track:');

  /// How many seasons it has, the specials aside.
  int get seasonCount => seasons.where((s) => s.number > 0).length;

  /// How many episodes those seasons have.
  int get episodeCount => seasons
      .where((s) => s.number > 0)
      .fold(0, (sum, s) => sum + s.episodes.length);

  int get specials => seasons
      .where((s) => s.number == 0)
      .fold(0, (sum, s) => sum + s.episodes.length);

  /// How many discs its tracks are on.
  int get discs =>
      tracks.isEmpty ? 1 : {for (final track in tracks) track.disc ?? 1}.length;

  /// How long the tracks are together, when every length is known.
  int? get totalSeconds {
    if (tracks.isEmpty) return null;
    var sum = 0;
    for (final track in tracks) {
      final seconds = secondsOf(track.length);
      if (seconds == null) return null;
      sum += seconds;
    }
    return sum;
  }

  /// The record as it was read on [day].
  LinkSnapshot readOn(DateTime day) => _having({'seen_on': dayText(day)});

  LinkSnapshot withSeasons(List<SeenSeason> seasons) => _having({
    'seasons': [for (final season in seasons) season.toJson()],
  });

  LinkSnapshot _having(Map<String, Object?> fields) =>
      LinkSnapshot.fromJson({...toJson(), ...fields})!;

  /// The keys are in the desktop's order; one without a value is left out.
  Map<String, Object?> toJson() => {
    'source': source,
    'title': title,
    'creator': ?creator,
    'released': ?released?.toString(),
    'cover': ?cover,
    if (seenOn case final day?) 'seen_on': dayText(day),
    'album': ?album,
    'length': ?length,
    if (tracks.isNotEmpty) 'tracks': [for (final t in tracks) t.toJson()],
    if (seasons.isNotEmpty) 'seasons': [for (final s in seasons) s.toJson()],
    'runtime': ?runtime,
    'director': ?director,
    if (cast.isNotEmpty) 'cast': cast,
    'imdb': ?imdb,
    'mal': ?mal,
    'developer': ?developer,
    if (platforms.isNotEmpty) 'platforms': platforms,
    'pages': ?pages,
    'publisher': ?publisher,
    'edition': ?edition,
    'isbn': ?isbn,
  };

  /// Reads what [toJson] wrote; null without a source and a title. A field
  /// of another shape counts as unknown.
  static LinkSnapshot? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final source = _text(json, 'source');
    final title = _text(json, 'title');
    if (source == null || title == null) return null;
    return LinkSnapshot(
      source: source,
      title: title,
      creator: _text(json, 'creator'),
      released: switch (_text(json, 'released')) {
        final released? => Released.tryParse(released),
        null => null,
      },
      cover: _text(json, 'cover'),
      seenOn: tryDay(json['seen_on']),
      album: _text(json, 'album'),
      length: _text(json, 'length'),
      tracks: [for (final t in _items(json, 'tracks')) ?SeenTrack.fromJson(t)],
      seasons: [
        for (final s in _items(json, 'seasons')) ?SeenSeason.fromJson(s),
      ],
      runtime: _number(json, 'runtime'),
      director: _text(json, 'director'),
      cast: _items(json, 'cast').whereType<String>().toList(),
      imdb: _text(json, 'imdb'),
      mal: _number(json, 'mal'),
      developer: _text(json, 'developer'),
      platforms: _items(json, 'platforms').whereType<String>().toList(),
      pages: _number(json, 'pages'),
      publisher: _text(json, 'publisher'),
      edition: _text(json, 'edition'),
      isbn: _text(json, 'isbn'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LinkSnapshot &&
      (identical(this, other) || jsonEncode(other) == jsonEncode(this));

  @override
  int get hashCode => jsonEncode(this).hashCode;

  @override
  String toString() => 'LinkSnapshot(${jsonEncode(this)})';
}

/// A track of a [LinkSnapshot].
@immutable
class SeenTrack {
  const SeenTrack({required this.title, this.length, this.id, this.disc});

  /// Its disc, on an album of two or more.
  final int? disc;
  final String title;
  final String? length;

  /// The track's lookup id, which a rating moved to it is stored under.
  final String? id;

  Map<String, Object?> toJson() => {
    'disc': ?disc,
    'title': title,
    'length': ?length,
    'id': ?id,
  };

  static SeenTrack? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final title = _text(json, 'title');
    return title == null
        ? null
        : SeenTrack(
            title: title,
            length: _text(json, 'length'),
            id: _text(json, 'id'),
            disc: _number(json, 'disc'),
          );
  }
}

/// A season of a [LinkSnapshot]; [number] is 0 for the specials.
@immutable
class SeenSeason {
  const SeenSeason(this.number, [this.episodes = const []]);

  final int number;

  /// Empty when only the season itself is known.
  final List<SeenEpisode> episodes;

  Map<String, Object?> toJson() => {
    'season': number,
    if (episodes.isNotEmpty) 'episodes': [for (final e in episodes) e.toJson()],
  };

  static SeenSeason? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final number = _number(json, 'season');
    return number == null
        ? null
        : SeenSeason(number, [
            for (final e in _items(json, 'episodes')) ?SeenEpisode.fromJson(e),
          ]);
  }
}

/// An episode of a [SeenSeason].
@immutable
class SeenEpisode {
  const SeenEpisode(this.number, {this.title, this.aired});

  final int number;

  /// Null while the source has none of its own ("Episode 3").
  final String? title;
  final DateTime? aired;

  Map<String, Object?> toJson() => {
    'n': number,
    'title': ?title,
    if (aired case final day?) 'aired': dayText(day),
  };

  static SeenEpisode? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final number = _number(json, 'n');
    return number == null
        ? null
        : SeenEpisode(
            number,
            title: _text(json, 'title'),
            aired: tryDay(json['aired']),
          );
  }
}

String? _text(Map<String, Object?> json, String key) => switch (json[key]) {
  final String text when text.isNotEmpty => text,
  _ => null,
};

int? _number(Map<String, Object?> json, String key) => switch (json[key]) {
  final int number when number >= 0 => number,
  _ => null,
};

List<Object?> _items(Map<String, Object?> json, String key) =>
    switch (json[key]) {
      final List<Object?> items => items,
      _ => const [],
    };

/// 251 for "4:11", 3671 for "1:01:11"; null for anything else.
int? secondsOf(String? length) {
  if (length == null) return null;
  var seconds = 0;
  for (final part in length.trim().split(':')) {
    final number = RegExp(r'^\d+$').hasMatch(part) ? int.parse(part) : null;
    if (number == null) return null;
    seconds = seconds * 60 + number;
  }
  return seconds;
}

/// A length in minutes and seconds, over an hour too: "54:20", "66:02".
String minutesText(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
