import 'package:json_annotation/json_annotation.dart';

import 'media_type.dart';

/// Tag categories, in display order. The JSON keys of the `tags` map are
/// the display names.
enum TagCategory {
  /// Genres for movies, shows, books and anime.
  @JsonValue('Genres')
  genre,
  @JsonValue('Game genres')
  gameGenre,
  @JsonValue('Music genres')
  musicGenre,
  @JsonValue('Mood')
  mood,
  @JsonValue('Season')
  season,

  /// The language the work is in (#japanese, #swedish). The lookup suggests
  /// one from the original language, except English, and except Japanese
  /// for anime.
  @JsonValue('Languages')
  languages,

  /// The three creator groups. A tag's group is the person's or studio's
  /// main role, not the entry's type: #stephen-king is an author even on a
  /// movie, and Directors also holds showrunners and anime directors.
  @JsonValue('Authors')
  authors,
  @JsonValue('Directors')
  directors,

  /// The cast of movies and shows; Add / edit entry suggests the top three
  /// billed.
  @JsonValue('Actors')
  actors,

  /// The composers of music (#beethoven, #saint-saëns, #max-richter). An
  /// optional category (owner's decision, 2026-12-20): it exists for the
  /// user only while it is active, that is while Settings › Music ›
  /// Composers tag group is on (`music.composers` in `settings.json`) or
  /// the library holds a tag under it (`Library.composersActive`). Music
  /// only. Not a creator group, not followable, and no lookup suggests
  /// into it.
  @JsonValue('Composers')
  composers,
  @JsonValue('Studios')
  studios,

  /// Where a movie or show first came out (#netflix, #hbo), whether the
  /// platform made it or bought it. Movies and shows only; the lookup
  /// suggests a show's first network when the library has its tag, and a
  /// movie's platform when it is among the production companies.
  @JsonValue('Streaming')
  streaming,
  @JsonValue('Animation style')
  animationStyle,
  @JsonValue('Other')
  other;

  /// Whether the tag picker (Add / edit entry › Tag picker) lists this category
  /// for an entry of [type] before anything is typed: game genres only for
  /// games, music genres and composers only for music, actors and streaming
  /// only for movies and shows. A search finds every tag.
  bool offeredFor(MediaType type) => switch (this) {
    gameGenre => type == MediaType.games,
    musicGenre => type == MediaType.music,
    actors => type == MediaType.movies || type == MediaType.shows,
    _ => usedFor(type),
  };

  /// Whether an entry of [type] can have tags of this category at all:
  /// Streaming is for movies and shows only and Composers for music only,
  /// so Add / edit entry › New tag: confirm and pick a category and Library
  /// › Filter sheet leave them out for the other types. Every other
  /// category is for every type.
  bool usedFor(MediaType type) => switch (this) {
    streaming => type == MediaType.movies || type == MediaType.shows,
    composers => type == MediaType.music,
    _ => true,
  };

  /// The categories that exist for the user, in order: every category, and
  /// Composers only while it is active ([composers], from
  /// `Library.composersActive`). Where categories are offered with no
  /// tags to show for them (the chips of the two category dialogs) this
  /// is the list to offer; a group of tags needs no check, since an
  /// inactive Composers has no tags.
  static List<TagCategory> shown({required bool composers}) => [
    for (final c in values)
      if (c != TagCategory.composers || composers) c,
  ];

  /// The category a new tag starts on in Add / edit entry › New tag: confirm
  /// and pick a category.
  static TagCategory defaultFor(MediaType type) => switch (type) {
    MediaType.games => gameGenre,
    MediaType.music => musicGenre,
    _ => genre,
  };

  /// The group a tag made from an entry's creator field starts on: the
  /// author of a book, the director (or showrunner) of a movie or show, the
  /// studio of a game or an anime. Music has none: an artist is not a tag.
  static TagCategory? creatorGroupFor(MediaType type) => switch (type) {
    MediaType.books => authors,
    MediaType.movies || MediaType.shows => directors,
    MediaType.games || MediaType.anime => studios,
    MediaType.music => null,
  };

  /// Whether this is one of the creator groups (the groups a creator
  /// field's tag can land in; Actors is filled from the cast instead).
  bool get isCreatorGroup =>
      this == authors || this == directors || this == studios;

  /// Whether the tags are people, named first name first (#kate-siegel).
  bool get isPeopleGroup =>
      this == authors || this == directors || this == actors;

  /// The categories the tag picker offers a search hit of this category to
  /// with a row of their own ("Not an actor tag yet", "+ Add to Actors"):
  /// the other people groups for a person, the other genre groups for a
  /// genre, none for the rest. Any other pair of categories goes through
  /// the tag's categories dialog instead, so that one hit is not followed
  /// by a row per category.
  List<TagCategory> get addToGroups => switch (this) {
    authors || directors || actors => const [authors, directors, actors],
    genre || gameGenre || musicGenre => const [genre, gameGenre, musicGenre],
    _ => const <TagCategory>[],
  }.where((c) => c != this).toList();

  /// Whether a tag of this category is in no other one: Season, whose tags
  /// drive the seasonal lists (owner's decision, 2026-12-20). Every other
  /// category shares its tags freely: #spanish under Languages and under
  /// Music genres, #clint-eastwood under Directors and Actors.
  bool get isExclusive => this == season;

  /// Whether one tag can be in this category and in [other] at once: any
  /// two categories but Season. A category is never "shared" with itself.
  bool canShareWith(TagCategory other) =>
      other != this && !isExclusive && !other.isExclusive;

  /// Whether a tag that is in [categories] can get this category as well:
  /// it has some, not this one, and neither side is Season.
  bool canJoin(Iterable<TagCategory> categories) =>
      categories.isNotEmpty && categories.every(canShareWith);

  /// Whether [categories] is a set one tag can be in: Season alone, or
  /// one or more of the other categories.
  static bool canHold(Iterable<TagCategory> categories) {
    final set = categories.toSet();
    return set.isNotEmpty &&
        (set.length == 1 || !set.any((c) => c.isExclusive));
  }

  /// [picked] after a tap on [category] in a dialog's category chips
  /// (Add / edit entry › New tag: confirm and pick a category; the long
  /// press on a tag): a picked category is unpicked, an unpicked one joins
  /// the picked ones, and Season starts over, since it stands alone:
  /// picking it unpicks the rest, and picking any other unpicks it.
  static Set<TagCategory> tapped(
    Set<TagCategory> picked,
    TagCategory category,
  ) {
    if (picked.contains(category)) return {...picked}..remove(category);
    if (category.isExclusive || picked.any((c) => c.isExclusive)) {
      return {category};
    }
    return {...picked, category};
  }
}
