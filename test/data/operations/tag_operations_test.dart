import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/features/entry/tag_dialogs.dart';

import '../../helpers/sample_library.dart';

void main() {
  /// Clint Eastwood under Directors and Actors: a director on the first
  /// movie, an actor on both, and a third entry with no pick (as a file
  /// edited by hand might have), which counts in both.
  Library eastwood() => sampleLibrary().copyWith(
    tags: {
      TagCategory.genre: ['drama'],
      TagCategory.directors: ['clint-eastwood'],
      TagCategory.actors: ['clint-eastwood', 'hilary-swank'],
    },
    entries: [
      mummy.copyWith(
        id: 'movies/million-dollar-baby-2004',
        tags: ['drama', 'clint-eastwood', 'hilary-swank'],
        tagCategories: {
          'clint-eastwood': [TagCategory.directors, TagCategory.actors],
        },
      ),
      mummy.copyWith(
        id: 'movies/the-good-the-bad-and-the-ugly-1966',
        tags: ['clint-eastwood'],
        tagCategories: {
          'clint-eastwood': [TagCategory.actors],
        },
      ),
      mummy.copyWith(id: 'movies/unforgiven-1992', tags: ['clint-eastwood']),
    ],
    plans: [],
  );

  group('AddTag', () {
    test('adds a tag under several categories', () {
      final added = const AddTag('sergio-leone', [
        TagCategory.actors,
        TagCategory.directors,
      ]).apply(eastwood());
      expect(added.categoriesOf('sergio-leone'), [
        TagCategory.directors,
        TagCategory.actors,
      ]);
      expect(added.tags[TagCategory.directors], [
        'clint-eastwood',
        'sergio-leone',
      ]);
      expect(
        const AddTag('sergio-leone', [TagCategory.actors]).summary(added),
        'Add the tag #sergio-leone',
      );
    });

    test('adds a tag under categories of different sorts', () {
      final added = const AddTag('spanish', [
        TagCategory.languages,
        TagCategory.musicGenre,
      ]).apply(eastwood());
      expect(added.categoriesOf('spanish'), [
        TagCategory.musicGenre,
        TagCategory.languages,
      ]);
      // In category order in the map too.
      expect(added.tags.keys.toList(), [
        TagCategory.genre,
        TagCategory.musicGenre,
        TagCategory.languages,
        TagCategory.directors,
        TagCategory.actors,
      ]);
    });

    test('Season stands alone: with another category nothing is added', () {
      final library = eastwood();
      expect(
        const AddTag('easter', [
          TagCategory.season,
          TagCategory.mood,
        ]).apply(library),
        library,
      );
      expect(
        const AddTag('easter', [
          TagCategory.season,
        ]).apply(library).categoriesOf('easter'),
        [TagCategory.season],
      );
    });

    test('reads the one category a queue from before held', () {
      final old = AddTag.fromJson({'name': 'rpg', 'category': 'Game genres'});
      expect(old.categories, [TagCategory.gameGenre]);
      expect(AddTag.fromJson(old.toJson()).categories, old.categories);
      expect(old.toJson().containsKey('category'), isFalse);
    });

    test('an existing tag, or no category, changes nothing', () {
      final library = eastwood();
      expect(
        const AddTag('clint-eastwood', [TagCategory.authors]).apply(library),
        library,
      );
      expect(const AddTag('new', []).apply(library), library);
    });
  });

  group('SetTagCategories', () {
    test('adding a category lists the tag there and pins every entry', () {
      final library = eastwood().copyWith(
        tags: {
          TagCategory.genre: ['drama'],
          TagCategory.directors: ['clint-eastwood'],
          TagCategory.actors: ['hilary-swank'],
        },
        entries: [
          for (final e in eastwood().entries) e.copyWith(tagCategories: null),
        ],
      );
      final result = const SetTagCategories('clint-eastwood', [
        TagCategory.directors,
        TagCategory.actors,
      ]).apply(library);
      expect(result.tags[TagCategory.actors], [
        'hilary-swank',
        'clint-eastwood',
      ]);
      // Every entry keeps the one category it had, now written down.
      for (final entry in result.entries) {
        expect(entry.tagCategories, {
          'clint-eastwood': [TagCategory.directors],
        }, reason: entry.id);
      }
    });

    test('taking a category away drops the tag where it was the only one', () {
      final result = const SetTagCategories('clint-eastwood', [
        TagCategory.directors,
      ]).apply(eastwood());
      expect(result.tags[TagCategory.actors], ['hilary-swank']);
      expect(result.categoriesOf('clint-eastwood'), [TagCategory.directors]);
      final [baby, western, unforgiven] = result.entries;
      // Back to one category: no pick is written.
      expect(baby.tags, ['drama', 'clint-eastwood', 'hilary-swank']);
      expect(baby.tagCategories, isNull);
      // Only an actor there: the tag goes.
      expect(western.tags, isEmpty);
      expect(western.tagCategories, isNull);
      // No pick meant both, so it stays as the director.
      expect(unforgiven.tags, ['clint-eastwood']);
      expect(unforgiven.tagCategories, isNull);
    });

    test('a tag that loses every entry is pruned', () {
      final library = eastwood().copyWith(entries: [eastwood().entries[1]]);
      final result = const SetTagCategories('clint-eastwood', [
        TagCategory.directors,
      ]).apply(library);
      expect(result.allTags.contains('clint-eastwood'), isFalse);
      expect(result.tags.containsKey(TagCategory.directors), isFalse);
    });

    test('keeps the categories an entry had among the new ones', () {
      final result = const SetTagCategories('clint-eastwood', [
        TagCategory.authors,
        TagCategory.actors,
      ]).apply(eastwood());
      expect(result.categoriesOf('clint-eastwood'), [
        TagCategory.authors,
        TagCategory.actors,
      ]);
      final [baby, western, unforgiven] = result.entries;
      expect(baby.tagCategories!['clint-eastwood'], [TagCategory.actors]);
      expect(western.tagCategories!['clint-eastwood'], [TagCategory.actors]);
      expect(unforgiven.tagCategories!['clint-eastwood'], [TagCategory.actors]);
    });

    test(
      'an unknown tag, no category or the same categories change nothing',
      () {
        final library = eastwood();
        expect(
          const SetTagCategories('nope', [TagCategory.actors]).apply(library),
          library,
        );
        expect(
          const SetTagCategories('clint-eastwood', []).apply(library),
          library,
        );
        expect(
          const SetTagCategories('clint-eastwood', [
            TagCategory.actors,
            TagCategory.directors,
          ]).apply(library),
          library,
        );
        expect(
          const SetTagCategories('clint-eastwood', [
            TagCategory.actors,
          ]).summary(library),
          'Put the tag #clint-eastwood under Actors',
        );
      },
    );
  });

  group('SetTagCategories: categories of different sorts', () {
    /// #spanish under Languages only, on a film and on a song.
    Library spanish() => sampleLibrary().copyWith(
      tags: {
        TagCategory.genre: ['adventure', 'grunge'],
        TagCategory.mood: ['lighthearted'],
        TagCategory.season: ['halloween'],
        TagCategory.languages: ['spanish'],
      },
      entries: [
        mummy.copyWith(tags: [...mummy.tags, 'spanish']),
        dirt.copyWith(tags: [...dirt.tags, 'spanish']),
      ],
      plans: [halloweenPlan],
    );

    test('#spanish joins Music genres and is ticked per entry', () {
      final both = const SetTagCategories('spanish', [
        TagCategory.languages,
        TagCategory.musicGenre,
      ]).apply(spanish());
      expect(both.categoriesOf('spanish'), [
        TagCategory.musicGenre,
        TagCategory.languages,
      ]);
      expect(both.tags.keys.toList(), [
        TagCategory.genre,
        TagCategory.musicGenre,
        TagCategory.mood,
        TagCategory.season,
        TagCategory.languages,
      ]);
      // Both entries keep the meaning they had: the language.
      for (final entry in both.entries) {
        expect(entry.tagCategories, {
          'spanish': [TagCategory.languages],
        }, reason: entry.id);
      }
      // The song is a salsa song, not a song in Spanish: ticked on its own.
      final ticked = UpdateEntry(
        both
            .entryById(dirt.id)!
            .copyWith(
              tagCategories: {
                'spanish': [TagCategory.musicGenre],
              },
            ),
      ).apply(both);
      expect(ticked.entryById(dirt.id)!.tagCategories, {
        'spanish': [TagCategory.musicGenre],
      });
      expect(ticked.entryById(mummy.id)!.tagCategories, {
        'spanish': [TagCategory.languages],
      });
      expect(ticked.countTagAs('spanish', TagCategory.languages), 1);
      expect(ticked.countTagAs('spanish', TagCategory.musicGenre), 1);
      expect(
        tagUsageLabel('spanish', ticked),
        'Used on 2 entries: as a music genre on 1, as a language on 1.',
      );
      // Taking Languages away again: the film loses the tag, the song
      // keeps it, and no pick is left.
      final genreOnly = const SetTagCategories('spanish', [
        TagCategory.musicGenre,
      ]).apply(ticked);
      expect(genreOnly.entryById(mummy.id)!.tags, mummy.tags);
      expect(genreOnly.entryById(dirt.id)!.tags, [...dirt.tags, 'spanish']);
      expect(genreOnly.entryById(dirt.id)!.tagCategories, isNull);
    });

    test('Season stands alone: it cannot be added to a tag, nor a tag '
        'to it', () {
      final library = spanish();
      expect(
        const SetTagCategories('spanish', [
          TagCategory.languages,
          TagCategory.season,
        ]).apply(library),
        library,
      );
      expect(
        const SetTagCategories('halloween', [
          TagCategory.season,
          TagCategory.mood,
        ]).apply(library),
        library,
      );
      // Season instead of the rest is a move, and so is the way back.
      final moved = const SetTagCategories('spanish', [
        TagCategory.season,
      ]).apply(library);
      expect(moved.categoriesOf('spanish'), [TagCategory.season]);
      expect(moved.entryById(mummy.id)!.tags, contains('spanish'));
    });

    test('the usage line names every sort of role', () {
      final library = const SetTagCategories('spanish', [
        TagCategory.languages,
        TagCategory.other,
      ]).apply(spanish());
      final ticked = UpdateEntry(
        library
            .entryById(dirt.id)!
            .copyWith(
              tagCategories: {
                'spanish': [TagCategory.languages, TagCategory.other],
              },
            ),
      ).apply(library);
      expect(
        tagUsageLabel('spanish', ticked),
        'Used on 2 entries: as a language on 2, as other on 1.',
      );
    });
  });

  group('SetTagCategories: a move from one category to one other', () {
    test('keeps the tag on every entry and relists it', () {
      final library = sampleLibrary();
      // #halloween is on The Mummy and on a plan, under Season.
      final result = const SetTagCategories('halloween', [
        TagCategory.languages,
      ]).apply(library);
      expect(result.tags[TagCategory.season], ['christmas']);
      expect(result.tags[TagCategory.languages], ['halloween']);
      expect(result.entryById(mummy.id)!.tags, mummy.tags);
      expect(result.entryById(mummy.id)!.tagCategories, isNull);
      expect(result.plans.first.tags, ['halloween']);
    });

    test('drops a stale pick for the tag', () {
      final library = sampleLibrary().copyWith(
        entries: [
          mummy.copyWith(
            tagCategories: {
              'halloween': [TagCategory.season],
            },
          ),
          dirt,
        ],
      );
      final result = const SetTagCategories('halloween', [
        TagCategory.other,
      ]).apply(library);
      expect(result.entryById(mummy.id)!.tags, contains('halloween'));
      expect(result.entryById(mummy.id)!.tagCategories, isNull);
    });
  });

  group('saving an entry tidies its picks', () {
    test('a pick for a tag in one category is dropped; none means all', () {
      final library = eastwood();
      final saved = UpdateEntry(
        library.entries.first.copyWith(
          tagCategories: {
            'drama': [TagCategory.genre],
            'clint-eastwood': [TagCategory.actors],
          },
        ),
      ).apply(library);
      expect(saved.entries.first.tagCategories, {
        'clint-eastwood': [TagCategory.actors],
      });
      final added = AddEntry(
        mummy.copyWith(id: 'movies/new', tags: ['clint-eastwood']),
      ).apply(library);
      expect(added.entries.last.tagCategories, {
        'clint-eastwood': [TagCategory.directors, TagCategory.actors],
      });
      final plain = UpdateEntry(
        library.entries.first.copyWith(
          tags: ['drama'],
          tagCategories: {
            'clint-eastwood': [TagCategory.actors],
          },
        ),
      ).apply(library);
      expect(plain.entries.first.tagCategories, isNull);
    });
  });

  test('tagUsageLabel counts the roles, largest first', () {
    expect(
      tagUsageLabel('clint-eastwood', eastwood()),
      'Used on 3 entries: as an actor on 3, as a director on 2.',
    );
    expect(tagUsageLabel('drama', eastwood()), 'Used on 1 entry.');
    expect(tagUsageLabel('hilary-swank', eastwood()), 'Used on 1 entry.');
  });
}
