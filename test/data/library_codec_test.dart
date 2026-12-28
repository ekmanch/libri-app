import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/models/plan_item.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/data/models/track.dart';
import 'package:library_app/data/operations/operations.dart';

import '../helpers/shared_fixtures.dart';

void main() {
  final file = File('assets/fixtures/library.json');

  // The cases both apps run (`library_edges.json`): a file another program
  // wrote is read alike, or refused with the entry named.
  final edges = sharedFixture('library_edges.json');
  for (final c in casesOf(edges, 'reads')) {
    test('reads ${c['name']}', () {
      final saved = encodeLibrary(decodeLibrary(jsonEncode(c['file'])));
      const encoder = JsonEncoder.withIndent('  ');
      expect(saved, '${encoder.convert(c['saved'])}\n');
    });
  }
  for (final c in casesOf(edges, 'refuses')) {
    test('refuses ${c['name']}', () {
      final names = (c['names']! as List).cast<String>();
      expect(
        () => decodeLibrary(jsonEncode(c['file'])),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf([isNotEmpty, for (final name in names) contains(name)]),
          ),
        ),
      );
    });
  }

  test('decoding then encoding the fixture is byte-identical', () {
    final text = file.readAsStringSync();
    expect(encodeLibrary(decodeLibrary(text)), text);
  });

  test('a rating change touches exactly one line', () {
    final library = decodeLibrary(file.readAsStringSync());
    final before = encodeLibrary(library).split('\n');
    final changed = const SetRating('movies/the-mummy-1999', 7).apply(library);
    final after = encodeLibrary(changed).split('\n');

    expect(after.length, before.length);
    final diffs = [
      for (var i = 0; i < before.length; i++)
        if (before[i] != after[i]) (before[i], after[i]),
    ];
    expect(diffs, [('      "rating": 9,', '      "rating": 7,')]);
  });

  test('linking an entry to a lookup touches exactly one line', () {
    final library = decodeLibrary(file.readAsStringSync());
    final before = encodeLibrary(library).split('\n');
    final entries = [
      for (final entry in library.entries)
        if (entry.id == 'movies/the-mummy-1999')
          entry.copyWith(source: 'tmdb:movie:564')
        else
          entry,
    ];
    final after = encodeLibrary(library.copyWith(entries: entries)).split('\n');

    expect(after.length, before.length);
    final diffs = [
      for (var i = 0; i < before.length; i++)
        if (before[i] != after[i]) (before[i], after[i]),
    ];
    // A movie has no type-specific fields, so source is its last line.
    expect(diffs, [
      ('      "source": null', '      "source": "tmdb:movie:564"'),
    ]);
  });

  test('an anime\'s TMDB show is one line, right after its source', () {
    final library = decodeLibrary(file.readAsStringSync());
    final before = encodeLibrary(library).split('\n');
    final entries = [
      for (final entry in library.entries)
        if (entry.id == 'anime/frieren-beyond-journeys-end-2023')
          entry.copyWith(tmdb: 'tmdb:tv:209867')
        else
          entry,
    ];
    final text = encodeLibrary(library.copyWith(entries: entries));
    final after = text.split('\n');
    expect(after.length, before.length + 1);
    final at = after.indexOf('      "tmdb": "tmdb:tv:209867",');
    expect(after[at - 1], '      "source": null,');
    expect(after[at + 1], '      "kind": "series",');
    // Read back as written.
    expect(
      decodeLibrary(text)
          .entryById('anime/frieren-beyond-journeys-end-2023')!
          .tmdb,
      'tmdb:tv:209867',
    );
  });

  test('a show\'s split is one line, right before its seasons', () {
    final library = decodeLibrary(file.readAsStringSync());
    final before = encodeLibrary(library).split('\n');
    final entries = [
      for (final entry in library.entries)
        if (entry.id == 'anime/frieren-beyond-journeys-end-2023')
          entry.copyWith(seasonsFrom: 'tmdb:group:5f3d826d2da8460031c7c7c0')
        else
          entry,
    ];
    final text = encodeLibrary(library.copyWith(entries: entries));
    final after = text.split('\n');
    expect(after.length, before.length + 1);
    final at = after.indexOf(
      '      "seasons_from": "tmdb:group:5f3d826d2da8460031c7c7c0",',
    );
    expect(after[at - 1], '      "kind": "series",');
    expect(after[at + 1], '      "seasons": [');
    expect(
      decodeLibrary(text)
          .entryById('anime/frieren-beyond-journeys-end-2023')!
          .seasonsFrom,
      'tmdb:group:5f3d826d2da8460031c7c7c0',
    );
  });

  test('tag categories out of order in the file are written in order', () {
    // The app once appended a new category at the end of the map, so a
    // saved file could have Studios after Other; the data repo's
    // library.py rejects that. Decoding sorts the groups and encoding
    // writes them in TagCategory order, Studios right after Directors.
    const text = '''
{
  "version": 2,
  "tags": {
    "Genres": [
      "adventure"
    ],
    "Directors": [
      "mike-flanagan"
    ],
    "Other": [
      "favorite"
    ],
    "Studios": [
      "pixar"
    ]
  },
  "entries": [],
  "plans": []
}
''';
    final library = decodeLibrary(text);
    expect(library.tags.keys.toList(), [
      TagCategory.genre,
      TagCategory.directors,
      TagCategory.studios,
      TagCategory.other,
    ]);
    final lines = encodeLibrary(library).split('\n');
    final groups = [
      for (final line in lines)
        if (line.startsWith('    "'))
          line.trim().replaceAll(RegExp(r'[":\[]'), '').trim(),
    ];
    expect(groups, ['Genres', 'Directors', 'Studios', 'Other']);
    expect(
      encodeLibrary(decodeLibrary(encodeLibrary(library))),
      encodeLibrary(library),
    );
  });

  test('a tag with "&" loads, and is written back as it was', () {
    const text = '''
{
  "version": 2,
  "tags": {
    "Music genres": [
      "drum&bass",
      "r&b"
    ]
  },
  "entries": [
    {
      "id": "music/voodoo-2000",
      "type": "music",
      "title": "Voodoo",
      "released": "2000",
      "creator": "D'Angelo",
      "status": "done",
      "rating": null,
      "tags": [
        "r&b"
      ],
      "note": "",
      "description": "",
      "seasonal_only": false,
      "added": "2026-11-22",
      "source": null
    }
  ],
  "plans": []
}
''';
    final library = decodeLibrary(text);
    expect(library.allTags, containsAll(['r&b', 'drum&bass']));
    expect(library.entries.single.tags, ['r&b']);
    expect(encodeLibrary(library), text);
  });

  test('the data repo layout with source after added re-encodes the same', () {
    // The entries in ekmanch/library carry "source": null right after
    // "added"; the app must write that file back byte for byte.
    const text = '''
{
  "version": 2,
  "tags": {
    "Genres": [
      "adventure"
    ]
  },
  "entries": [
    {
      "id": "movies/the-mummy-1999",
      "type": "movies",
      "title": "The Mummy",
      "released": "1999",
      "creator": null,
      "status": "done",
      "rating": null,
      "tags": [
        "adventure"
      ],
      "note": "",
      "description": "",
      "seasonal_only": false,
      "added": "2026-10-01",
      "source": null
    },
    {
      "id": "games/silent-hill-2-2001",
      "type": "games",
      "title": "Silent Hill 2",
      "released": "2001",
      "creator": null,
      "status": "want",
      "rating": null,
      "tags": [],
      "note": "",
      "description": "",
      "seasonal_only": false,
      "added": "2026-10-01",
      "source": null,
      "platform": "PlayStation 2"
    }
  ],
  "plans": []
}
''';
    expect(encodeLibrary(decodeLibrary(text)), text);
  });

  test('clearing a rating keeps the key', () {
    final library = decodeLibrary(file.readAsStringSync());
    final changed = const SetRating(
      'movies/the-mummy-1999',
      null,
    ).apply(library);
    expect(encodeLibrary(changed), contains('"rating": null'));
  });

  test('a plan\'s dates are written right after started, only while set', () {
    final text = file.readAsStringSync();
    final library = decodeLibrary(text);
    final plan = library.planById('christmas-2026')!;
    expect(plan.when, isNull);
    final dated = UpdatePlan(
      plan.copyWith(
        when: PlanWhen(from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 24)),
      ),
    ).apply(library);
    final before = text.split('\n');
    final after = encodeLibrary(dated).split('\n');
    final at = before.indexOf('      "id": "christmas-2026",');
    final started = before.indexOf('      "started": false,', at);
    // Four new lines and nothing else: the key sits between started and
    // items.
    expect(after.sublist(0, started + 1), before.sublist(0, started + 1));
    expect(after.sublist(started + 1, started + 5), [
      '      "when": {',
      '        "from": "2026-12-01",',
      '        "to": "2026-12-24"',
      '      },',
    ]);
    expect(after.sublist(started + 5), before.sublist(started + 1));
    expect(after[started + 5], '      "items": [');
    // It reads back, and re-encodes the same.
    final read = decodeLibrary(encodeLibrary(dated));
    expect(read.planById('christmas-2026')!.when, dated.plans[1].when);
    expect(encodeLibrary(read), encodeLibrary(dated));
    // Cleared, the key is gone (never null) and the file is as it was.
    final cleared = UpdatePlan(
      read.planById('christmas-2026')!.copyWith(when: null),
    ).apply(read);
    expect(encodeLibrary(cleared), text);
    expect(
      encodeLibrary(cleared),
      isNot(contains('"when": null,\n      "items"')),
    );
  });

  group('an album of several discs', () {
    const kindOfBlue = 'music/kind-of-blue-miles-davis';
    final library = decodeLibrary(file.readAsStringSync());

    test(
      'has the keys of the library README, in its order, and reads back',
      () {
        final saved = SetTracks(
          kindOfBlue,
          const [
            Track(disc: 1, title: 'So What', length: '9:22'),
            Track(
              disc: 2,
              title: '1. Allegro',
              work: 'Symphony No. 1',
              length: '10:11',
              id: 'deezer:track:1',
              rating: 8,
            ),
          ],
          discNames: const {2: 'Bonus tracks'},
        ).apply(library);
        final text = encodeLibrary(saved);
        expect(
          text,
          contains('''
      "disc_names": {
        "2": "Bonus tracks"
      },
      "tracks": [
        {
          "disc": 1,
          "n": 1,
          "title": "So What",
          "length": "9:22"
        },
        {
          "disc": 2,
          "n": 1,
          "title": "1. Allegro",
          "work": "Symphony No. 1",
          "length": "10:11",
          "id": "deezer:track:1",
          "rating": 8
        }
      ]
'''),
        );
        expect(decodeLibrary(text), saved);
        expect(encodeLibrary(decodeLibrary(text)), text);
      },
    );

    test('an album of one disc is stored as it always was', () {
      const tracks = [
        Track(title: 'So What', length: '9:22', rating: 10),
        Track(title: 'Freddie Freeloader'),
      ];
      final saved = const SetTracks(kindOfBlue, tracks).apply(library);
      final text = encodeLibrary(saved);
      expect(
        text,
        contains('''
      "tracks": [
        {
          "n": 1,
          "title": "So What",
          "length": "9:22",
          "rating": 10
        },
        {
          "n": 2,
          "title": "Freddie Freeloader"
        }
      ]
'''),
      );
      // Saved again as it is, not a byte differs.
      final again = decodeLibrary(text);
      final own = again.entryById(kindOfBlue)!;
      expect(
        encodeLibrary(
          SetTracks(
            kindOfBlue,
            own.tracks!,
            discNames: own.discNames ?? const {},
          ).apply(again),
        ),
        text,
      );
    });
  });
}
