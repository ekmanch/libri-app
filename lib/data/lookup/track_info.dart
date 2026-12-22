import 'package:flutter/foundation.dart';

/// One track of an album's track list, with its lookup id
/// ("deezer:track:3135556"), and its [artist] when the catalog says, which
/// helps to tell whether two albums are the same (`album_match.dart`); a
/// list kept from before 2026-12-22 has none.
@immutable
class TrackInfo {
  const TrackInfo({required this.id, required this.title, this.artist});

  final String id;
  final String title;
  final String? artist;

  static TrackInfo? fromJson(Object? json) => switch (json) {
    {'id': final String id, 'title': final String title} => TrackInfo(
      id: id,
      title: title,
      artist: switch (json['artist']) {
        final String artist => artist,
        _ => null,
      },
    ),
    _ => null,
  };

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'artist': ?artist,
  };

  @override
  bool operator ==(Object other) =>
      other is TrackInfo &&
      other.id == id &&
      other.title == title &&
      other.artist == artist;

  @override
  int get hashCode => Object.hash(id, title, artist);

  @override
  String toString() => 'TrackInfo($id, $title)';
}
