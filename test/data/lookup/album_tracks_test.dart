import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/album_tracks.dart';
import 'package:library_app/data/lookup/track_info.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/track.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/dev/disc_albums.dart';

void main() {
  /// Two discs that both start with an Allegro.
  const fetched = [
    TrackInfo(id: 'x:track:1', title: '1. Allegro', length: '3:00', disc: 1),
    TrackInfo(id: 'x:track:2', title: '2. Largo', length: '4:00', disc: 1),
    TrackInfo(id: 'x:track:3', title: '1. Allegro', length: '5:00', disc: 2),
    TrackInfo(id: 'x:track:4', title: '2. Presto', length: '6:00', disc: 2),
  ];

  Entry album(List<Track>? tracks) =>
      fameMonster().copyWith(source: 'x:album:1', tracks: tracks);

  test('a fetched list numbers each disc and finds the ratings on it', () {
    final listed = fetchedTracks(
      album(const [
        Track(disc: 2, title: '1. Allegro', rating: 9),
        Track(disc: 1, title: 'Hidden', rating: 5),
      ]),
      fetched,
    );
    expect(listed.map((t) => (t.disc, t.number, t.title, t.rating)), [
      (1, 1, '1. Allegro', null),
      (1, 2, '2. Largo', null),
      // The list lacks it: at the end of its disc, without a number.
      (1, null, 'Hidden', 5),
      (2, 1, '1. Allegro', 9),
      (2, 2, '2. Presto', null),
    ]);
    expect(listed.first.length, '3:00');
  });

  test('a rating given to a listed track has its disc', () {
    var entry = album(null);
    Entry rate(int at, int rating) {
      final track = fetchedTracks(entry, fetched)[at];
      return RateTrack(
        entry.id,
        Track(title: track.title, id: track.id, rating: rating),
        place: track.place,
      ).apply(Library(entries: [entry])).entries.single;
    }

    entry = rate(2, 8);
    entry = rate(0, 7);
    expect(entry.tracks!.map((t) => (t.disc, t.title, t.id, t.rating)), [
      (2, '1. Allegro', 'x:track:3', 8),
      (1, '1. Allegro', 'x:track:1', 7),
    ]);
    // Ratings from before the discs were known get theirs with it.
    entry = album(const [Track(title: '2. Presto', rating: 6)]);
    entry = rate(0, 7);
    expect(entry.tracks!.map((t) => (t.disc, t.title)), [
      (2, '2. Presto'),
      (1, '1. Allegro'),
    ]);
  });

  test('on one disc nothing has a disc or a length', () {
    final listed = fetchedTracks(
      album(const [Track(title: 'Largo', rating: 6)]),
      const [
        TrackInfo(id: 'x:track:1', title: 'Allegro', length: '3:00'),
        TrackInfo(id: 'x:track:2', title: 'Largo', length: '4:00'),
      ],
    );
    expect(listed.map((t) => (t.disc, t.number, t.length, t.rating)), [
      (null, 1, null, null),
      (null, 2, null, 6),
    ]);
  });
}
