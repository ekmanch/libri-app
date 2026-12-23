import 'package:flutter/foundation.dart';

import '../discs.dart';

/// One track of an album's track list, with its lookup id
/// ("deezer:track:3135556"), and its [artist] when the catalog says, which
/// helps to tell whether two albums are the same (`album_match.dart`), its
/// [length] ("4:31") and, on an album of two or more, its [disc].
@immutable
class TrackInfo {
  const TrackInfo({
    required this.id,
    required this.title,
    this.artist,
    this.length,
    this.disc,
  });

  final String id;
  final String title;
  final String? artist;
  final String? length;
  final int? disc;

  static TrackInfo? fromJson(Object? json) => switch (json) {
    {'id': final String id, 'title': final String title} => TrackInfo(
      id: id,
      title: title,
      artist: switch (json['artist']) {
        final String artist => artist,
        _ => null,
      },
      length: switch (json['length']) {
        final String length => length,
        _ => null,
      },
      disc: switch (json['disc']) {
        final int disc => disc,
        _ => null,
      },
    ),
    _ => null,
  };

  Map<String, Object?> toJson() => {
    'disc': ?disc,
    'id': id,
    'title': title,
    'artist': ?artist,
    'length': ?length,
  };

  @override
  bool operator ==(Object other) =>
      other is TrackInfo &&
      other.id == id &&
      other.title == title &&
      other.artist == artist &&
      other.length == length &&
      other.disc == disc;

  @override
  int get hashCode => Object.hash(id, title, artist, length, disc);

  @override
  String toString() => 'TrackInfo($id, ${disc == null ? '' : '$disc: '}$title)';
}

/// [tracks] with the discs a catalog gave them made the app's
/// ([toldDiscs]), in disc order.
List<TrackInfo> tidyDiscs(List<TrackInfo> tracks) {
  final discs = toldDiscs([for (final track in tracks) track.disc]);
  final tidy = [
    for (final (i, track) in tracks.indexed)
      TrackInfo(
        id: track.id,
        title: track.title,
        artist: track.artist,
        length: track.length,
        disc: discs[i],
      ),
  ];
  return [
    for (final (_, places) in splitDiscs(discs))
      for (final at in places) tidy[at],
  ];
}
