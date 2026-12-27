import '../../data/models/library.dart';
import '../../data/models/media_type.dart';
import '../../data/models/tag_category.dart';
import 'creator_tags.dart';
import 'similar_tags.dart';

/// A tag the library has that a lookup named, with the role it is for (null
/// for a tag that goes on as it is).
typedef TagSuggestion = ({String tag, TagCategory? category});

/// How many of a lookup's genres are ticked or offered, at most.
const maxGenreSuggestions = 6;

/// What a lookup's names come to against the library's tags (DESIGN.md
/// section 7), the same on the desktop (`Form::suggest`); the cases both
/// apps run are in `test/fixtures/tag_suggestions.json`.
class TagSuggestions {
  const TagSuggestions({
    this.ticked = const [],
    this.offered = const [],
    this.fresh = const {},
  });

  /// The tags that go on the entry at once.
  final List<TagSuggestion> ticked;

  /// The tags the library has only under another category of the same sort
  /// (a known director in the cast): offered with the new role, and a tap
  /// adds the category.
  final List<TagSuggestion> offered;

  /// The names no tag has, offered as new tags, with the categories each
  /// starts in: none for a genre, both for a new director who also stars.
  final Map<String, List<TagCategory>> fresh;
}

/// Sorts what a lookup named into tags to tick, to offer and to create.
///
/// A genre is the tag that is the same word ([libraryTags]). People match by
/// exact slug only, each in the role the lookup gave them: the creators
/// first, then the cast, so a director who also stars has both roles. The
/// language and the streaming platform go the same way as people.
TagSuggestions suggestTags({
  required MediaType type,
  required Library library,
  Iterable<String> genres = const [],
  Iterable<CreatorTag> named = const [],
}) {
  final existing = library.allTags;
  final ticked = <TagSuggestion>[];
  final offered = <TagSuggestion>[];
  final fresh = <String, List<TagCategory>>{};

  void add(String tag, TagCategory? category) {
    final categories = library.categoriesOf(tag);
    if (categories.isEmpty) {
      final starts = fresh[tag];
      if (starts == null) {
        fresh[tag] = [?category];
      } else if (starts.isNotEmpty &&
          category != null &&
          !starts.contains(category)) {
        starts.add(category);
      }
      return;
    }
    final suggestion = (tag: tag, category: category);
    final list = joinsCategories(category, categories) ? offered : ticked;
    if (!list.contains(suggestion)) list.add(suggestion);
  }

  // For a tag in several categories a lookup's genre means the genre
  // category of the entry's type: a game's "Sports" is the game genre, an
  // album's "Spanish" the music genre. A tag in one category is ticked as
  // it is, whatever it is.
  final genreCategory = TagCategory.defaultFor(type);
  final seen = <String>{};
  genres:
  for (final raw in genres) {
    // A genre made of the library's tags ("Indie Pop") is those tags.
    for (final tag in libraryTags(raw, existing)) {
      if (tag.isEmpty || !seen.add(tag)) continue;
      add(tag, library.isMultiCategory(tag) ? genreCategory : null);
      if (seen.length == maxGenreSuggestions) break genres;
    }
  }
  for (final t in named) {
    add(t.tag, t.category);
  }
  return TagSuggestions(ticked: ticked, offered: offered, fresh: fresh);
}

/// Whether a tag in [categories] gets [category] added when it is ticked as
/// that: it is not in it, and it is in another people category for a people
/// category, in another genre category for a genre category
/// ([TagCategory.addToGroups], the pairs the picker has "+ Add to" rows
/// for). Any other tag goes on as it is.
bool joinsCategories(TagCategory? category, List<TagCategory> categories) =>
    category != null &&
    !categories.contains(category) &&
    category.addToGroups.any(categories.contains);
