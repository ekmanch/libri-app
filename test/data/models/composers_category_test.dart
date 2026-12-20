import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/data/operations/operation_json.dart';
import 'package:library_app/data/operations/settings_operations.dart';
import 'package:library_app/data/settings_codec.dart';
import 'package:library_app/data/upcoming/follows.dart';
import 'package:library_app/features/library/library_filter.dart';
import 'package:library_app/features/library/tag_sort.dart';
import 'package:library_app/widgets/labels.dart';

import '../../helpers/pump_app.dart';

/// The optional Composers tag category (owner's decision, 2026-12-20;
/// DESIGN.md sections 7 and 8).
void main() {
  const composers = TagCategory.composers;

  group('the category', () {
    test('sits after Actors and before Studios, the fourteenth', () {
      expect(TagCategory.values, hasLength(14));
      expect(
        [for (final c in TagCategory.values) c.label],
        [
          'Genres',
          'Game genres',
          'Music genres',
          'Mood',
          'Season',
          'Languages',
          'Authors',
          'Directors',
          'Actors',
          'Composers',
          'Studios',
          'Streaming',
          'Animation style',
          'Other',
        ],
      );
    });

    test('is for music only', () {
      for (final type in MediaType.values) {
        final music = type == MediaType.music;
        expect(composers.offeredFor(type), music, reason: type.name);
        expect(composers.usedFor(type), music, reason: type.name);
      }
    });

    test('shares like any category but Season', () {
      expect(composers.isExclusive, isFalse);
      expect(composers.canShareWith(TagCategory.other), isTrue);
      expect(composers.canShareWith(TagCategory.directors), isTrue);
      expect(composers.canShareWith(TagCategory.season), isFalse);
      expect(TagCategory.canHold({composers, TagCategory.musicGenre}), isTrue);
    });

    test('is no creator group, is not followed, and gets no "Add to" row', () {
      expect(composers.isCreatorGroup, isFalse);
      expect(TagCategory.creatorGroupFor(MediaType.music), isNull);
      expect(composers.addToGroups, isEmpty);
      for (final c in TagCategory.values) {
        expect(c.addToGroups, isNot(contains(composers)), reason: c.name);
      }
      for (final kind in FollowKind.values) {
        expect(kind.category, isNot(composers), reason: kind.name);
      }
    });

    test('its words', () {
      expect(composers.label, 'Composers');
      expect(composers.roleLabel, 'Composer');
      expect(tagLabel('max-richter', [composers]), '#max-richter · Composer');
      expect(composers.asRole, 'as a composer');
      expect(composers.notYetLabel, 'Not a composer tag yet');
      expect(tagGroupCountLabel(composers, 19, 0), '19 composers');
      expect(tagGroupCountLabel(composers, 1, 1), '1 composer · 1 selected');
      expect(tagGroupNoun(composers, 2), 'composers');
    });
  });

  group('active or not', () {
    const empty = Library();
    const withTags = Library(
      tags: {
        composers: ['beethoven'],
      },
    );
    const emptyList = Library(tags: {composers: <String>[]});

    test('active with the setting on, or with a composer tag', () {
      expect(empty.composersActive(false), isFalse);
      expect(empty.composersActive(true), isTrue);
      expect(withTags.composersActive(false), isTrue);
      expect(withTags.composersActive(true), isTrue);
      // A list with no tags is no data.
      expect(emptyList.composersActive(false), isFalse);
      expect(withTags.composerCount, 1);
      expect(empty.composerCount, 0);
    });

    test('an inactive category is not among the categories shown', () {
      expect(
        TagCategory.shown(composers: false),
        TagCategory.values.where((c) => c != composers),
      );
      expect(TagCategory.shown(composers: true), TagCategory.values);
    });
  });

  group('follows', () {
    test('a composer tag is never a follow', () {
      final library = Library(
        tags: const {
          composers: ['max-richter'],
          TagCategory.musicGenre: ['classical'],
        },
        entries: [
          Entry(
            id: 'music/sleep-max-richter',
            type: MediaType.music,
            status: EntryStatus.done,
            title: 'Sleep',
            creator: 'Max Richter',
            kind: EntryKind.album,
            tags: const ['max-richter', 'classical'],
            added: DateTime(2026, 1, 1),
          ),
        ],
      );
      final follows = deriveFollows(library, AppSettings.defaults);
      for (final kind in FollowKind.values) {
        if (kind == FollowKind.artists) continue;
        expect(follows.of(kind), isEmpty, reason: kind.name);
      }
      // The artist is followed as an artist, by the creator field.
      expect(follows.of(FollowKind.artists).single.name, 'Max Richter');
    });
  });

  group('the filter sheet', () {
    final library = Library(
      tags: const {
        TagCategory.genre: ['drama'],
        composers: ['beethoven'],
      },
      entries: [
        Entry(
          id: 'music/symphony-9',
          type: MediaType.music,
          status: EntryStatus.done,
          title: 'Beethoven: Symphony No. 9',
          kind: EntryKind.album,
          tags: const ['beethoven'],
          added: DateTime(2026, 1, 1),
        ),
        Entry(
          id: 'movies/immortal-beloved-1994',
          type: MediaType.movies,
          status: EntryStatus.done,
          title: 'Immortal Beloved',
          tags: const ['drama', 'beethoven'],
          added: DateTime(2026, 1, 1),
        ),
      ],
    );
    List<TagCategory> groups(LibraryFilter filter) => [
      for (final (category, _) in filter.tagGroupsIn(library)) category,
    ];

    test('shows the group with no type and with Music, as Streaming with '
        'Movies', () {
      expect(groups(LibraryFilter.none), contains(composers));
      expect(
        groups(const LibraryFilter(types: {MediaType.music})),
        contains(composers),
      );
      // Even when a movie carries the tag.
      expect(
        groups(const LibraryFilter(types: {MediaType.movies})),
        isNot(contains(composers)),
      );
    });

    test('has no group when the library has no composer tags', () {
      expect(
        const LibraryFilter().tagGroupsIn(loadFixture()).map((g) => g.$1),
        isNot(contains(composers)),
      );
    });
  });

  group('library.json', () {
    const text = '''
{
  "version": 2,
  "tags": {
    "Music genres": [
      "classical"
    ],
    "Actors": [
      "clint-eastwood"
    ],
    "Composers": [
      "beethoven",
      "saint-saëns",
      "max-richter"
    ],
    "Studios": [
      "pixar"
    ],
    "Other": [
      "max-richter"
    ]
  },
  "entries": [
    {
      "id": "music/sleep-max-richter",
      "type": "music",
      "title": "Sleep",
      "released": "2015",
      "creator": "Max Richter",
      "status": "done",
      "rating": null,
      "tags": [
        "max-richter",
        "classical"
      ],
      "tag_categories": {
        "max-richter": [
          "Composers"
        ]
      },
      "note": "",
      "description": "",
      "seasonal_only": false,
      "added": "2026-12-20",
      "source": null,
      "kind": "album"
    }
  ],
  "plans": []
}
''';

    test('a Composers list and a pick naming it load and save '
        'byte-identically', () {
      final library = decodeLibrary(text);
      expect(library.tags[composers], [
        'beethoven',
        'saint-saëns',
        'max-richter',
      ]);
      expect(library.tags.keys.toList(), [
        TagCategory.musicGenre,
        TagCategory.actors,
        composers,
        TagCategory.studios,
        TagCategory.other,
      ]);
      expect(library.entries.single.tagCategories, {
        'max-richter': [composers],
      });
      expect(library.categoriesOf('max-richter'), [
        composers,
        TagCategory.other,
      ]);
      expect(encodeLibrary(library), text);
    });

    test('a Composers list written last moves between Actors and '
        'Studios', () {
      final library = decodeLibrary(
        '{"version": 2, "tags": {"Studios": ["pixar"], "Other": ["x"], '
        '"Composers": ["mozart"], "Actors": ["a"]}, "entries": [], '
        '"plans": []}',
      );
      final saved = encodeLibrary(library);
      expect(saved.indexOf('"Actors"'), lessThan(saved.indexOf('"Composers"')));
      expect(
        saved.indexOf('"Composers"'),
        lessThan(saved.indexOf('"Studios"')),
      );
    });

    test('a library without the category is written without it', () {
      final fixture = encodeLibrary(loadFixture());
      expect(fixture, isNot(contains('Composers')));
      expect(encodeLibrary(decodeLibrary(fixture)), fixture);
    });
  });

  group('settings.json', () {
    test('off by default, and not written while off', () {
      expect(AppSettings.defaults.composers, isFalse);
      expect(encodeSettings(AppSettings.defaults), '{\n  "version": 1\n}\n');
      expect(decodeSettings('{"version": 1}').composers, isFalse);
    });

    test('on is "music": {"composers": true}, right after books', () {
      const text = '''
{
  "version": 1,
  "books": {
    "languages": [
      "en",
      "sv"
    ]
  },
  "music": {
    "composers": true
  },
  "movies": {
    "release_dates": "cinema"
  }
}
''';
      final settings = decodeSettings(text);
      expect(settings.composers, isTrue);
      expect(encodeSettings(settings), text);
      // Built from the defaults, the same text.
      expect(
        encodeSettings(
          const SetComposersGroup(true)
              .apply(decodeSettings(text).copyWith(composers: false)),
        ),
        text,
      );
    });

    test('put back to off, the key and the empty section leave the file', () {
      final on = const SetComposersGroup(true).apply(AppSettings.defaults);
      expect(
        encodeSettings(on),
        '{\n  "version": 1,\n  "music": {\n    "composers": true\n  }\n}\n',
      );
      final off = const SetComposersGroup(false).apply(on);
      expect(off, AppSettings.defaults);
      expect(encodeSettings(off), '{\n  "version": 1\n}\n');
      // An explicit false is the default: read as off, not written back.
      final explicit = decodeSettings(
        '{"version": 1, "music": {"composers": false}}',
      );
      expect(explicit.composers, isFalse);
      expect(encodeSettings(explicit), '{\n  "version": 1\n}\n');
      // Not a boolean: the default.
      expect(
        decodeSettings('{"version": 1, "music": {"composers": "yes"}}')
            .composers,
        isFalse,
      );
    });

    test('a key this build does not know inside music is kept', () {
      const text = '''
{
  "version": 1,
  "music": {
    "composers": true,
    "conductors": true
  }
}
''';
      final settings = decodeSettings(text);
      expect(encodeSettings(settings), text);
      expect(
        encodeSettings(const SetComposersGroup(false).apply(settings)),
        '{\n  "version": 1,\n  "music": {\n    "conductors": true\n  }\n}\n',
      );
    });

    test('the operation: its summary and its queue form', () {
      const on = SetComposersGroup(true), off = SetComposersGroup(false);
      expect(
        on.summary(AppSettings.defaults),
        'Turn on the Composers tag group',
      );
      expect(
        off.summary(AppSettings.defaults),
        'Turn off the Composers tag group',
      );
      expect(encodeOperation(on), {
        'op': 'settings.setComposersGroup',
        'on': true,
      });
      expect(
        (decodeOperation(encodeOperation(off)) as SetComposersGroup).on,
        isFalse,
      );
      expect(on.apply(AppSettings.defaults) == AppSettings.defaults, isFalse);
    });
  });
}
