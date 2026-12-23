/// An album's tracks as its details and the Songs tab list them: the owner's
/// own list as it is, or the fetched one with the stored ratings on it.
/// Which stored track is which listed one is told as the desktop tells it
/// (libri-kde `src/music.rs`, `stored_places`).
library;

import '../discs.dart';
import '../models/entry.dart';
import '../models/track.dart';
import '../operations/entry_operations.dart' show TrackPlace;
import 'text_clean.dart';
import 'track_info.dart';

/// A track as it is listed.
class AlbumTrack {
  const AlbumTrack({
    required this.title,
    required this.place,
    String? storedTitle,
    this.disc,
    this.number,
    this.length,
    this.work,
    this.rating,
    this.id,
  }) : storedTitle = storedTitle ?? title;

  final String title;

  /// Its disc, on an album of two or more.
  final int? disc;

  /// Its number on its disc; null for a rated track whose place on the album
  /// is not known.
  final int? number;
  final String? length;
  final String? work;
  final int? rating;

  /// How a rating given here finds the track (`RateTrack`): its lookup id,
  /// the title it is stored under, and its place.
  final String? id;
  final String storedTitle;
  final TrackPlace place;
}

/// The owner's list of [album], or, where it is not a whole list, the tracks
/// it has rated.
List<AlbumTrack> storedTracks(Entry album) => [
  for (final (i, track) in (album.tracks ?? const <Track>[]).indexed)
    if (album.hasOwnTracks || track.rating != null)
      AlbumTrack(
        title: track.title,
        disc: track.disc,
        number: album.hasOwnTracks ? track.n ?? i + 1 : null,
        length: track.length,
        work: track.work,
        rating: track.rating,
        id: track.id,
        place: TrackPlace(disc: track.disc, n: track.n),
      ),
];

/// The [fetched] list of [album] with the stored ratings on it, and the rated
/// tracks it lacks at the end of their disc. The lengths are known here only
/// for an album of several discs, as the list of one disc shows none.
List<AlbumTrack> fetchedTracks(Entry album, List<TrackInfo> fetched) {
  final stored = album.tracks ?? const <Track>[];
  final several = fetched.any((track) => track.disc != null);
  final places = storedPlaces(stored, fetched);
  // The other rated tracks get their discs with the first that has one.
  final others = several
      ? _missingDiscs(stored, fetched, places)
      : const <(String, int)>[];
  final listed = <AlbumTrack>[];
  var (disc, n) = (null as int?, 0);
  for (final (i, track) in fetched.indexed) {
    n = track.disc == disc ? n + 1 : 1;
    disc = track.disc;
    final known = places[i] == null ? null : stored[places[i]!];
    listed.add(
      AlbumTrack(
        title: track.title,
        storedTitle: known?.title,
        disc: track.disc,
        number: n,
        length: several ? track.length : null,
        rating: known?.rating,
        id: known?.id ?? track.id,
        place: TrackPlace(disc: known?.disc ?? track.disc, others: others),
      ),
    );
  }
  for (final (i, track) in stored.indexed) {
    if (track.rating == null || places.contains(i)) continue;
    listed.add(
      AlbumTrack(
        title: track.title,
        disc: several ? track.disc ?? fetched.last.disc : null,
        rating: track.rating,
        id: track.id,
        place: TrackPlace(disc: track.disc, others: others),
      ),
    );
  }
  return [
    for (final (_, at) in splitDiscs(listed.map((track) => track.disc)))
      for (final i in at) listed[i],
  ];
}

/// For each track of an album's [fetched] list, the place in [stored] of the
/// rated track it is: by lookup id, else by title on the same disc, else by
/// title alone. On several discs a title comes back ("1. Allegro"), so there
/// each stored track is one track of the list and no more.
List<int?> storedPlaces(List<Track> stored, List<TrackInfo> fetched) {
  final keys = [for (final track in stored) trackTitleKey(track.title)];
  final places = List<int?>.filled(fetched.length, null);
  final used = <int>{};
  final passes = <bool Function(int at, TrackInfo track, String title)>[
    (at, track, _) => track.id.isNotEmpty && stored[at].id == track.id,
    (at, track, title) => keys[at] == title && stored[at].disc == track.disc,
    (at, _, title) => keys[at] == title,
  ];
  for (final fits in passes) {
    for (final (i, track) in fetched.indexed) {
      if (places[i] != null) continue;
      final title = trackTitleKey(track.title);
      for (var at = 0; at < stored.length; at++) {
        if (track.disc != null && used.contains(at)) continue;
        if (!fits(at, track, title)) continue;
        places[i] = at;
        used.add(at);
        break;
      }
    }
  }
  return places;
}

/// The discs of the stored tracks that have none written yet.
List<(String, int)> _missingDiscs(
  List<Track> stored,
  List<TrackInfo> fetched,
  List<int?> places,
) => [
  for (final (i, track) in fetched.indexed)
    if (places[i] case final at? when stored[at].disc == null)
      if (track.disc case final disc?) (stored[at].title, disc),
];
