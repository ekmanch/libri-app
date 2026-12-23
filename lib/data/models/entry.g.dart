// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'entry.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Entry _$EntryFromJson(Map<String, dynamic> json) => _Entry(
  id: json['id'] as String,
  type: $enumDecode(_$MediaTypeEnumMap, json['type']),
  title: json['title'] as String,
  released: _$JsonConverterFromJson<String, Released>(
    json['released'],
    const ReleasedConverter().fromJson,
  ),
  creator: json['creator'] as String?,
  status: $enumDecode(_$EntryStatusEnumMap, json['status']),
  rating: (json['rating'] as num?)?.toInt(),
  tags:
      (json['tags'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  tagCategories: (json['tag_categories'] as Map<String, dynamic>?)?.map(
    (k, e) => MapEntry(
      k,
      (e as List<dynamic>)
          .map((e) => $enumDecode(_$TagCategoryEnumMap, e))
          .toList(),
    ),
  ),
  note: json['note'] as String? ?? '',
  description: json['description'] as String? ?? '',
  seasonalOnly: json['seasonal_only'] as bool? ?? false,
  added: const DateOnlyConverter().fromJson(json['added'] as String),
  source: json['source'] as String?,
  tmdb: json['tmdb'] as String?,
  coverFrom: json['cover_from'] as String?,
  coverKeepMine: json['cover_keep_mine'] as bool?,
  platform: json['platform'] as String?,
  formats: (json['formats'] as List<dynamic>?)
      ?.map((e) => $enumDecode(_$BookFormatEnumMap, e))
      .toList(),
  pages: (json['pages'] as num?)?.toInt(),
  series: json['series'] == null
      ? null
      : Series.fromJson(json['series'] as Map<String, dynamic>),
  kind: $enumDecodeNullable(_$EntryKindEnumMap, json['kind']),
  album: json['album'] as String?,
  discNames: (json['disc_names'] as Map<String, dynamic>?)?.map(
    (k, e) => MapEntry(int.parse(k), e as String),
  ),
  tracks: (json['tracks'] as List<dynamic>?)
      ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
      .toList(),
  seasonsFrom: json['seasons_from'] as String?,
  seasons: (json['seasons'] as List<dynamic>?)
      ?.map((e) => Season.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$EntryToJson(_Entry instance) => <String, dynamic>{
  'id': instance.id,
  'type': _$MediaTypeEnumMap[instance.type]!,
  'title': instance.title,
  'released': _$JsonConverterToJson<String, Released>(
    instance.released,
    const ReleasedConverter().toJson,
  ),
  'creator': instance.creator,
  'status': _$EntryStatusEnumMap[instance.status]!,
  'rating': instance.rating,
  'tags': instance.tags,
  'tag_categories': ?instance.tagCategories?.map(
    (k, e) => MapEntry(k, e.map((e) => _$TagCategoryEnumMap[e]!).toList()),
  ),
  'note': instance.note,
  'description': instance.description,
  'seasonal_only': instance.seasonalOnly,
  'added': const DateOnlyConverter().toJson(instance.added),
  'source': instance.source,
  'tmdb': ?instance.tmdb,
  'cover_from': ?instance.coverFrom,
  'cover_keep_mine': ?instance.coverKeepMine,
  'platform': ?instance.platform,
  'formats': ?instance.formats?.map((e) => _$BookFormatEnumMap[e]!).toList(),
  'pages': ?instance.pages,
  'series': ?instance.series?.toJson(),
  'kind': ?_$EntryKindEnumMap[instance.kind],
  'album': ?instance.album,
  'disc_names': ?instance.discNames?.map((k, e) => MapEntry(k.toString(), e)),
  'tracks': ?instance.tracks?.map((e) => e.toJson()).toList(),
  'seasons_from': ?instance.seasonsFrom,
  'seasons': ?instance.seasons?.map((e) => e.toJson()).toList(),
};

const _$MediaTypeEnumMap = {
  MediaType.movies: 'movies',
  MediaType.shows: 'shows',
  MediaType.books: 'books',
  MediaType.games: 'games',
  MediaType.music: 'music',
  MediaType.anime: 'anime',
};

Value? _$JsonConverterFromJson<Json, Value>(
  Object? json,
  Value? Function(Json json) fromJson,
) => json == null ? null : fromJson(json as Json);

const _$EntryStatusEnumMap = {
  EntryStatus.want: 'want',
  EntryStatus.inProgress: 'in_progress',
  EntryStatus.done: 'done',
  EntryStatus.dnf: 'dnf',
};

const _$TagCategoryEnumMap = {
  TagCategory.genre: 'Genres',
  TagCategory.gameGenre: 'Game genres',
  TagCategory.musicGenre: 'Music genres',
  TagCategory.mood: 'Mood',
  TagCategory.season: 'Season',
  TagCategory.languages: 'Languages',
  TagCategory.authors: 'Authors',
  TagCategory.directors: 'Directors',
  TagCategory.actors: 'Actors',
  TagCategory.composers: 'Composers',
  TagCategory.studios: 'Studios',
  TagCategory.streaming: 'Streaming',
  TagCategory.animationStyle: 'Animation style',
  TagCategory.other: 'Other',
};

const _$BookFormatEnumMap = {
  BookFormat.audiobook: 'audiobook',
  BookFormat.physical: 'physical',
};

const _$EntryKindEnumMap = {
  EntryKind.album: 'album',
  EntryKind.song: 'song',
  EntryKind.series: 'series',
  EntryKind.movie: 'movie',
};

Json? _$JsonConverterToJson<Json, Value>(
  Value? value,
  Json? Function(Value value) toJson,
) => value == null ? null : toJson(value);
