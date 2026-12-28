import 'dart:convert';
import 'dart:io';

/// The files both apps run their tests on, each with its path here and in
/// the desktop app's repo (`ekmanch/libri-kde`), byte for byte the same in
/// both (`test/shared_fixtures_test.dart`).
const sharedFixtures = <String, String>{
  'test/fixtures/artist_photos.json': 'assets/fixtures/artist_photos.json',
  'test/fixtures/coming_titles.json': 'assets/fixtures/coming_titles.json',
  'test/fixtures/discogs_28162270.txt': 'assets/fixtures/discogs_28162270.txt',
  'assets/fixtures/library.json': 'assets/fixtures/library.json',
  'test/fixtures/library_edges.json': 'assets/fixtures/library_edges.json',
  'test/fixtures/plans.json': 'assets/fixtures/plans.json',
  'test/fixtures/replay.json': 'assets/fixtures/replay.json',
  'test/fixtures/season_status.json': 'assets/fixtures/season_status.json',
  'test/fixtures/tag_suggestions.json': 'assets/fixtures/tag_suggestions.json',
  'test/fixtures/tracks.json': 'assets/fixtures/tracks.json',
};

/// Where the desktop app's repo is when it is on this computer.
final desktopRepo = Directory('../libri-kde');

/// The cases of a shared file.
Map<String, Object?> sharedFixture(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync())
        as Map<String, Object?>;

/// The cases listed under [key].
List<Map<String, Object?>> casesOf(Map<String, Object?> fixture, String key) =>
    (fixture[key]! as List).cast<Map<String, Object?>>();
