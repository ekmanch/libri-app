import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/track.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/features/entry/tracks_form.dart';

import '../../helpers/sample_library.dart';
import '../../helpers/shared_fixtures.dart';

/// The cases both apps run (`assets/fixtures/tracks.json` in
/// `ekmanch/libri-kde`): what a rating does to an album's stored tracks,
/// and a removed work heading to those under it. The two apps must never
/// differ.
void main() {
  final fixture = sharedFixture('tracks.json');
  Entry albumWith(Object? tracks) => dirt.copyWith(
    tracks: (tracks as List?)
        ?.map((track) => Track.fromJson(track as Map<String, Object?>))
        .toList(),
  );

  for (final c in casesOf(fixture, 'rate')) {
    test('a track rated: ${c['name']}', () {
      final rate = c['rate']! as Map<String, Object?>;
      final title = rate['title']! as String;
      final id = rate['id'] as String?;
      final rating = rate['rating'] as int?;
      final place = TrackPlace(
        disc: rate['disc'] as int?,
        n: rate['n'] as int?,
      );
      final library = UpdateEntry(albumWith(c['before']))
          .apply(sampleLibrary());
      final operation = rating == null
          ? ClearTrackRating(dirt.id, trackId: id, title: title, place: place)
          : RateTrack(
              dirt.id,
              Track(title: title, id: id, rating: rating),
              place: place,
            );
      final after = operation.apply(library).entryById(dirt.id)!;
      expect(after.tracks, albumWith(c['after']).tracks);
    });
  }

  for (final c in casesOf(fixture, 'headings')) {
    test('a removed work heading: ${c['name']}', () {
      final form = TracksForm.of(albumWith(c['before']));
      for (final heading in c['remove']! as List) {
        form.removeWork(
          TracksForm.headingsOf(form.discs.single)
              .firstWhere((work) => work.work == heading),
        );
      }
      expect(form.saved().tracks.map((track) => track.work), c['works']);
    });
  }
}
