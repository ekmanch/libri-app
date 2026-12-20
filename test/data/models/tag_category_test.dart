import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/tag_category.dart';

import '../../helpers/pump_app.dart';

void main() {
  test('Actors sits after Directors; Composers, then Studios follow', () {
    final order = TagCategory.values;
    expect(
      order.indexOf(TagCategory.actors),
      order.indexOf(TagCategory.directors) + 1,
    );
    expect(
      order.indexOf(TagCategory.composers),
      order.indexOf(TagCategory.actors) + 1,
    );
    expect(
      order.indexOf(TagCategory.studios),
      order.indexOf(TagCategory.composers) + 1,
    );
  });

  test('Actors is written as "Actors", in category order', () {
    final fixture = loadFixture();
    final text = encodeLibrary(
      fixture.copyWith(
        tags: {
          ...fixture.tags,
          TagCategory.actors: ['kate-siegel'],
        },
      ),
    );
    expect(text, contains('"Actors": [\n'));
    expect(text.indexOf('"Actors"'), greaterThan(text.indexOf('"Season"')));
    expect(text.indexOf('"Actors"'), lessThan(text.indexOf('"Studios"')));
    expect(decodeLibrary(text).tags[TagCategory.actors], ['kate-siegel']);
  });

  test('the picker offers Actors to movies and shows only', () {
    for (final type in MediaType.values) {
      expect(
        TagCategory.actors.offeredFor(type),
        type == MediaType.movies || type == MediaType.shows,
        reason: type.name,
      );
    }
    expect(TagCategory.actors.isPeopleGroup, isTrue);
    expect(TagCategory.actors.isCreatorGroup, isFalse);
    expect(TagCategory.studios.isPeopleGroup, isFalse);
  });

  test('Languages sits after Season, written as "Languages"', () {
    final order = TagCategory.values;
    expect(
      order.indexOf(TagCategory.languages),
      order.indexOf(TagCategory.season) + 1,
    );
    expect(
      order.indexOf(TagCategory.authors),
      order.indexOf(TagCategory.languages) + 1,
    );
    final fixture = loadFixture();
    final text = encodeLibrary(fixture);
    expect(text, contains('"Languages": [\n'));
    expect(text.indexOf('"Languages"'), greaterThan(text.indexOf('"Season"')));
    expect(text.indexOf('"Languages"'), lessThan(text.indexOf('"Directors"')));
    expect(decodeLibrary(text).tags[TagCategory.languages], [
      'japanese',
      'french',
    ]);
    for (final type in MediaType.values) {
      expect(TagCategory.languages.offeredFor(type), isTrue);
    }
  });

  test('every category shares its tags with every other, except Season', () {
    for (final a in TagCategory.values) {
      expect(a.isExclusive, a == TagCategory.season, reason: a.name);
      for (final b in TagCategory.values) {
        expect(
          a.canShareWith(b),
          a != b && a != TagCategory.season && b != TagCategory.season,
          reason: '${a.name} with ${b.name}',
        );
      }
    }
    expect(
      TagCategory.musicGenre.canJoin([TagCategory.languages]),
      isTrue,
      reason: '#spanish, a language, as a music genre too',
    );
    expect(TagCategory.musicGenre.canJoin([TagCategory.musicGenre]), isFalse);
    expect(TagCategory.musicGenre.canJoin([TagCategory.season]), isFalse);
    expect(TagCategory.season.canJoin([TagCategory.other]), isFalse);
    expect(TagCategory.musicGenre.canJoin(const []), isFalse);
  });

  test('the picker offers a row of its own among people and among genres '
      'only', () {
    expect(TagCategory.actors.addToGroups, [
      TagCategory.authors,
      TagCategory.directors,
    ]);
    expect(TagCategory.genre.addToGroups, [
      TagCategory.gameGenre,
      TagCategory.musicGenre,
    ]);
    for (final c in [
      TagCategory.mood,
      TagCategory.season,
      TagCategory.languages,
      TagCategory.studios,
      TagCategory.streaming,
      TagCategory.animationStyle,
      TagCategory.other,
    ]) {
      expect(c.addToGroups, isEmpty, reason: c.name);
    }
  });

  test('a tag holds Season alone, or any of the other categories', () {
    expect(TagCategory.canHold(const []), isFalse);
    expect(TagCategory.canHold([TagCategory.season]), isTrue);
    expect(TagCategory.canHold([TagCategory.other]), isTrue);
    expect(
      TagCategory.canHold([
        for (final c in TagCategory.values)
          if (c != TagCategory.season) c,
      ]),
      isTrue,
    );
    expect(
      TagCategory.canHold([TagCategory.season, TagCategory.mood]),
      isFalse,
    );
    expect(TagCategory.canHold(TagCategory.values), isFalse);
  });

  test('a tap on a category chip: Season starts over, the rest add up', () {
    const languages = TagCategory.languages;
    const music = TagCategory.musicGenre;
    const season = TagCategory.season;
    expect(TagCategory.tapped({languages}, music), {languages, music});
    expect(TagCategory.tapped({languages, music}, music), {languages});
    expect(TagCategory.tapped({languages}, languages), isEmpty);
    // Picking Season unpicks everything else.
    expect(TagCategory.tapped({languages, music}, season), {season});
    // Picking any other category unpicks Season.
    expect(TagCategory.tapped({season}, music), {music});
    expect(TagCategory.tapped({season}, season), isEmpty);
  });

  test('Streaming sits after Studios, written as "Streaming"', () {
    final order = TagCategory.values;
    expect(
      order.indexOf(TagCategory.streaming),
      order.indexOf(TagCategory.studios) + 1,
    );
    final text = encodeLibrary(loadFixture());
    expect(text, contains('"Streaming": [\n'));
    expect(text.indexOf('"Streaming"'), greaterThan(text.indexOf('"Studios"')));
    expect(
      text.indexOf('"Streaming"'),
      lessThan(text.indexOf('"Animation style"')),
    );
    expect(decodeLibrary(text).tags[TagCategory.streaming], [
      'netflix',
      'apple-tv',
    ]);
  });

  test('Streaming is for movies and shows only', () {
    for (final type in MediaType.values) {
      final video = type == MediaType.movies || type == MediaType.shows;
      expect(TagCategory.streaming.offeredFor(type), video, reason: type.name);
      expect(TagCategory.streaming.usedFor(type), video, reason: type.name);
      // Every other category is for every type.
      expect(TagCategory.actors.usedFor(type), isTrue, reason: type.name);
    }
  });
}
