import 'package:flutter/services.dart' show rootBundle;

import '../data/library_codec.dart';
import '../data/models/entry_id.dart';
import '../data/models/library.dart';
import '../data/repository/fixture_library_repository.dart';

/// The fixture's albums have no `source`, and the fixture is the desktop's
/// file too, byte for byte, so they stay that way. An album without one has
/// no cover and no track list until the owner connects it (DESIGN.md 10c),
/// so the tests, the walks and the demos that show albums as a real library
/// has them link each to the fake's id for its title ("fake:dirt").
Library withLinkedAlbums(Library library) => library.copyWith(
  entries: [
    for (final entry in library.entries)
      entry.isUnlinkedAlbum
          ? entry.copyWith(source: 'fake:${slugify(entry.title)}')
          : entry,
  ],
);

/// The bundled fixture with its albums linked, for a
/// [FixtureLibraryRepository]'s `loadJson`.
Future<String> linkedFixtureJson() async => encodeLibrary(
  withLinkedAlbums(
    decodeLibrary(
      await rootBundle.loadString(FixtureLibraryRepository.assetPath),
    ),
  ),
);
