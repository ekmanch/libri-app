import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/features/entry/creator_tags.dart';
import 'package:library_app/features/entry/similar_tags.dart';
import 'package:library_app/features/entry/tag_suggestions.dart';
import 'package:library_app/widgets/labels.dart';

import '../../helpers/shared_fixtures.dart';

/// The cases both apps run (`assets/fixtures/tag_suggestions.json` in
/// `ekmanch/libri-kde`): which tags a lookup ticks, offers and creates.
void main() {
  final fixture = sharedFixture('tag_suggestions.json');
  final categories = {for (final c in TagCategory.values) c.label: c};
  final library = Library(
    tags: {
      for (final MapEntry(:key, :value)
          in (fixture['library']! as Map<String, Object?>).entries)
        categories[key]!: (value! as List).cast<String>(),
    },
    entries: const [],
  );

  String named(String tag, Iterable<TagCategory> roles) =>
      [tag, ...roles.map((c) => c.label)].join(' · ');

  for (final c in casesOf(fixture, 'words')) {
    final (name, existing) = (c['name']! as String, c['existing']! as List);
    test('$name beside ${existing.join(', ')}', () {
      expect(sameWordTag(name, existing.cast<String>()), c['tag']);
    });
  }

  for (final c in casesOf(fixture, 'suggestions')) {
    test(c['name']! as String, () {
      final lookup = c['lookup']! as Map<String, Object?>;
      List<String> list(String key) =>
          (lookup[key] as List? ?? const []).cast<String>();
      final type = MediaType.values.byName(lookup['type']! as String);
      final found = suggestTags(
        type: type,
        library: library,
        genres: list('genres'),
        named: [
          ...creatorTags(
            type: type,
            creator: lookup['creator'] as String?,
            companies: list('companies'),
          ),
          ...actorTags(type: type, cast: list('cast')),
          ...languageTags(type: type, language: lookup['language'] as String?),
          ...streamingTags(
            type: type,
            network: lookup['network'] as String?,
            companies: list('companies'),
            streaming: library.tags[TagCategory.streaming]!,
          ),
        ],
      );
      expect([
        for (final (:tag, :category) in found.ticked)
          named(tag, [if (library.isMultiCategory(tag)) ?category]),
      ], c['ticked']);
      expect([
        for (final (:tag, :category) in found.offered) named(tag, [category!]),
      ], c['offered']);
      expect([
        for (final MapEntry(:key, :value) in found.fresh.entries)
          named(key, value),
      ], c['new']);
    });
  }
}
