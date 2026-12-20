import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/widgets/labels.dart';

void main() {
  group('a category as a role', () {
    test('every category has a singular role', () {
      expect(
        {for (final c in TagCategory.values) c.label: c.roleLabel},
        {
          'Genres': 'Genre',
          'Game genres': 'Game genre',
          'Music genres': 'Music genre',
          'Mood': 'Mood',
          'Season': 'Season',
          'Languages': 'Language',
          'Authors': 'Author',
          'Directors': 'Director',
          'Actors': 'Actor',
          'Composers': 'Composer',
          'Studios': 'Studio',
          'Streaming': 'Streaming',
          'Animation style': 'Animation style',
          'Other': 'Other',
        },
      );
      expect(
        tagLabel('spanish', [TagCategory.musicGenre, TagCategory.languages]),
        '#spanish · Music genre, Language',
      );
      expect(tagLabel('spanish'), '#spanish');
    });

    test('the usage line: an article, except for Streaming and Other', () {
      expect(TagCategory.actors.asRole, 'as an actor');
      expect(TagCategory.musicGenre.asRole, 'as a music genre');
      expect(TagCategory.languages.asRole, 'as a language');
      expect(TagCategory.animationStyle.asRole, 'as an animation style');
      expect(TagCategory.mood.asRole, 'as a mood');
      expect(TagCategory.streaming.asRole, 'as streaming');
      expect(TagCategory.other.asRole, 'as other');
    });

    test('the picker row of a people or genre category', () {
      expect(TagCategory.actors.notYetLabel, 'Not an actor tag yet');
      expect(TagCategory.musicGenre.notYetLabel, 'Not a music genre tag yet');
    });
  });

  group('status words per type', () {
    test('In progress reads Reading, Watching or Playing by type', () {
      const inProgress = EntryStatus.inProgress;
      expect(inProgress.labelFor(MediaType.books), 'Reading');
      expect(inProgress.labelFor(MediaType.shows), 'Watching');
      expect(inProgress.labelFor(MediaType.anime), 'Watching');
      expect(inProgress.labelFor(seasonsType), 'Watching');
      expect(inProgress.labelFor(MediaType.games), 'Playing');
    });

    test('mixed types keep In progress', () {
      expect(EntryStatus.inProgress.labelFor(null), 'In progress');
      expect(EntryStatus.inProgress.lowerLabelFor(null), 'in progress');
    });

    test('the other statuses read the same for every type', () {
      for (final type in [null, ...MediaType.values]) {
        expect(EntryStatus.want.labelFor(type), 'Want');
        expect(EntryStatus.done.labelFor(type), 'Done');
        expect(EntryStatus.dnf.labelFor(type), 'DNF');
        expect(EntryStatus.dnf.lowerLabelFor(type), 'DNF');
      }
    });

    test('mid-sentence words are lowercase', () {
      expect(EntryStatus.inProgress.lowerLabelFor(MediaType.books), 'reading');
      expect(EntryStatus.want.lowerLabelFor(MediaType.games), 'want');
    });
  });
}
