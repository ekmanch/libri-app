// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'entry.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Entry {

 String get id; MediaType get type; String get title;@ReleasedConverter() Released? get released; String? get creator; EntryStatus get status; int? get rating; List<String> get tags;/// Which of a tag's categories apply here, for a tag that is in more
/// than one category of the tag list: "#clint-eastwood" as a director,
/// an actor, or both. Keyed by tag, each a non-empty list in category
/// order; only such tags have an entry, so the key is left out when the
/// entry has none. A tag in one category never has an entry here. A tag
/// in several that has none (a file edited by hand) counts in all of
/// them.
@JsonKey(name: 'tag_categories', includeIfNull: false) Map<String, List<TagCategory>>? get tagCategories; String get note; String get description;@JsonKey(name: 'seasonal_only') bool get seasonalOnly;@DateOnlyConverter() DateTime get added;/// The lookup id, "tmdb:movie:603", "deezer:album:302127",
/// "openlibrary:OL45804W", or null until a match is picked in
/// Add / edit entry › New entry: pick a match or "Look up again". Always
/// written, like `rating`. Covers for entries without one are matched on
/// the device and never stored here; an album without one is never
/// matched by itself, only suggested a match that the owner connects
/// (section 10c). Changing the type clears it; editing the title never
/// does.
 String? get source;/// For an anime that is not a movie: the TMDB show its episode titles
/// come from, "tmdb:tv:209867" (section 10c), so every device reads
/// the same show. Found when the anime is picked or looked up again,
/// or by the daily check; left out while there is none. Changing the
/// type clears it.
@JsonKey(includeIfNull: false) String? get tmdb;/// The lookup id of another match whose cover the entry shows (Add /
/// edit entry › Pick a cover), "itunes:123456" or an Open Library
/// edition, "openlibrary:OL7518154M"; or one of the owner's own files
/// in the library repo, "repo:movies/the-mummy-1999.a3f9c2e.jpg" (the
/// path under `covers/`). Left out while the cover is the match's own.
/// The only cover data in the file: the image itself is found from it
/// on the device. Changing the type clears a match's id; one of the
/// owner's files moves to the new type's folder instead.
@JsonKey(name: 'cover_from', includeIfNull: false) String? get coverFrom;/// Beside one of the owner's own covers (a `cover_from` that starts
/// with "repo:", `lib/data/covers/cover_files.dart`): the owner keeps
/// their cover, and neither app points out an online one for the title
/// again (Add / edit entry › Pick a cover: an online cover is new).
/// Only ever true: left out otherwise, and dropped with the cover.
@JsonKey(name: 'cover_keep_mine', includeIfNull: false) bool? get coverKeepMine;@JsonKey(includeIfNull: false) String? get platform;@JsonKey(includeIfNull: false) List<BookFormat>? get formats;/// The page count, from the lookup or typed in Add / edit entry.
@JsonKey(includeIfNull: false) int? get pages;/// The series the entry is part of (movies, books, games and anime
/// movies), from the lookup or typed in Add / edit entry.
@JsonKey(includeIfNull: false) Series? get series;@JsonKey(includeIfNull: false) EntryKind? get kind;@JsonKey(includeIfNull: false) String? get album;/// The names the owner gave discs of the album, by number: "Bonus
/// tracks" on disc 2. Only for discs that exist, and left out while none
/// has a name.
@JsonKey(name: 'disc_names', includeIfNull: false) Map<int, String>? get discNames;@JsonKey(includeIfNull: false) List<Track>? get tracks;/// Shows and anime series: which of the sources' splits the seasons
/// are in (Add / edit entry › Split into: pick a split), so every
/// device updates them within the same split: "anilist" (AniList's
/// sequel chain), "tmdb:seasons" (the TMDB show's season list) or
/// `tmdb:group:<id>` (one of its episode groups). Written when the
/// seasons come from a lookup; left out on seasons set by hand and on
/// an entry from before splits, whose split is told by its shape.
@JsonKey(name: 'seasons_from', includeIfNull: false) String? get seasonsFrom;@JsonKey(includeIfNull: false) List<Season>? get seasons;
/// Create a copy of Entry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryCopyWith<Entry> get copyWith => _$EntryCopyWithImpl<Entry>(this as Entry, _$identity);

  /// Serializes this Entry to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Entry;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Entry&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.released, _this.released) || other.released == _this.released)&&(identical(other.creator, _this.creator) || other.creator == _this.creator)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.rating, _this.rating) || other.rating == _this.rating)&&const DeepCollectionEquality().equals(other.tags, _this.tags)&&const DeepCollectionEquality().equals(other.tagCategories, _this.tagCategories)&&(identical(other.note, _this.note) || other.note == _this.note)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.seasonalOnly, _this.seasonalOnly) || other.seasonalOnly == _this.seasonalOnly)&&(identical(other.added, _this.added) || other.added == _this.added)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.tmdb, _this.tmdb) || other.tmdb == _this.tmdb)&&(identical(other.coverFrom, _this.coverFrom) || other.coverFrom == _this.coverFrom)&&(identical(other.coverKeepMine, _this.coverKeepMine) || other.coverKeepMine == _this.coverKeepMine)&&(identical(other.platform, _this.platform) || other.platform == _this.platform)&&const DeepCollectionEquality().equals(other.formats, _this.formats)&&(identical(other.pages, _this.pages) || other.pages == _this.pages)&&(identical(other.series, _this.series) || other.series == _this.series)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.album, _this.album) || other.album == _this.album)&&const DeepCollectionEquality().equals(other.discNames, _this.discNames)&&const DeepCollectionEquality().equals(other.tracks, _this.tracks)&&(identical(other.seasonsFrom, _this.seasonsFrom) || other.seasonsFrom == _this.seasonsFrom)&&const DeepCollectionEquality().equals(other.seasons, _this.seasons));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Entry;
  return Object.hashAll([runtimeType,_this.id,_this.type,_this.title,_this.released,_this.creator,_this.status,_this.rating,const DeepCollectionEquality().hash(_this.tags),const DeepCollectionEquality().hash(_this.tagCategories),_this.note,_this.description,_this.seasonalOnly,_this.added,_this.source,_this.tmdb,_this.coverFrom,_this.coverKeepMine,_this.platform,const DeepCollectionEquality().hash(_this.formats),_this.pages,_this.series,_this.kind,_this.album,const DeepCollectionEquality().hash(_this.discNames),const DeepCollectionEquality().hash(_this.tracks),_this.seasonsFrom,const DeepCollectionEquality().hash(_this.seasons)]);
}

@override
String toString() {
  final _this = this as Entry;
  return 'Entry(id: ${_this.id}, type: ${_this.type}, title: ${_this.title}, released: ${_this.released}, creator: ${_this.creator}, status: ${_this.status}, rating: ${_this.rating}, tags: ${_this.tags}, tagCategories: ${_this.tagCategories}, note: ${_this.note}, description: ${_this.description}, seasonalOnly: ${_this.seasonalOnly}, added: ${_this.added}, source: ${_this.source}, tmdb: ${_this.tmdb}, coverFrom: ${_this.coverFrom}, coverKeepMine: ${_this.coverKeepMine}, platform: ${_this.platform}, formats: ${_this.formats}, pages: ${_this.pages}, series: ${_this.series}, kind: ${_this.kind}, album: ${_this.album}, discNames: ${_this.discNames}, tracks: ${_this.tracks}, seasonsFrom: ${_this.seasonsFrom}, seasons: ${_this.seasons})';
}


}

/// @nodoc
abstract mixin class $EntryCopyWith<$Res>  {
  factory $EntryCopyWith(Entry value, $Res Function(Entry) _then) = _$EntryCopyWithImpl;
@useResult
$Res call({
 String id, MediaType type, String title,@ReleasedConverter() Released? released, String? creator, EntryStatus status, int? rating, List<String> tags,@JsonKey(name: 'tag_categories', includeIfNull: false) Map<String, List<TagCategory>>? tagCategories, String note, String description,@JsonKey(name: 'seasonal_only') bool seasonalOnly,@DateOnlyConverter() DateTime added, String? source,@JsonKey(includeIfNull: false) String? tmdb,@JsonKey(name: 'cover_from', includeIfNull: false) String? coverFrom,@JsonKey(name: 'cover_keep_mine', includeIfNull: false) bool? coverKeepMine,@JsonKey(includeIfNull: false) String? platform,@JsonKey(includeIfNull: false) List<BookFormat>? formats,@JsonKey(includeIfNull: false) int? pages,@JsonKey(includeIfNull: false) Series? series,@JsonKey(includeIfNull: false) EntryKind? kind,@JsonKey(includeIfNull: false) String? album,@JsonKey(name: 'disc_names', includeIfNull: false) Map<int, String>? discNames,@JsonKey(includeIfNull: false) List<Track>? tracks,@JsonKey(name: 'seasons_from', includeIfNull: false) String? seasonsFrom,@JsonKey(includeIfNull: false) List<Season>? seasons
});


$SeriesCopyWith<$Res>? get series;

}
/// @nodoc
class _$EntryCopyWithImpl<$Res>
    implements $EntryCopyWith<$Res> {
  _$EntryCopyWithImpl(this._self, this._then);

  final Entry _self;
  final $Res Function(Entry) _then;

/// Create a copy of Entry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? type = null,Object? title = null,Object? released = freezed,Object? creator = freezed,Object? status = null,Object? rating = freezed,Object? tags = null,Object? tagCategories = freezed,Object? note = null,Object? description = null,Object? seasonalOnly = null,Object? added = null,Object? source = freezed,Object? tmdb = freezed,Object? coverFrom = freezed,Object? coverKeepMine = freezed,Object? platform = freezed,Object? formats = freezed,Object? pages = freezed,Object? series = freezed,Object? kind = freezed,Object? album = freezed,Object? discNames = freezed,Object? tracks = freezed,Object? seasonsFrom = freezed,Object? seasons = freezed,}) {
  return _then(Entry(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as MediaType,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,released: freezed == released ? _self.released : released // ignore: cast_nullable_to_non_nullable
as Released?,creator: freezed == creator ? _self.creator : creator // ignore: cast_nullable_to_non_nullable
as String?,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as EntryStatus,rating: freezed == rating ? _self.rating : rating // ignore: cast_nullable_to_non_nullable
as int?,tags: null == tags ? _self.tags : tags // ignore: cast_nullable_to_non_nullable
as List<String>,tagCategories: freezed == tagCategories ? _self.tagCategories : tagCategories // ignore: cast_nullable_to_non_nullable
as Map<String, List<TagCategory>>?,note: null == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,seasonalOnly: null == seasonalOnly ? _self.seasonalOnly : seasonalOnly // ignore: cast_nullable_to_non_nullable
as bool,added: null == added ? _self.added : added // ignore: cast_nullable_to_non_nullable
as DateTime,source: freezed == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String?,tmdb: freezed == tmdb ? _self.tmdb : tmdb // ignore: cast_nullable_to_non_nullable
as String?,coverFrom: freezed == coverFrom ? _self.coverFrom : coverFrom // ignore: cast_nullable_to_non_nullable
as String?,coverKeepMine: freezed == coverKeepMine ? _self.coverKeepMine : coverKeepMine // ignore: cast_nullable_to_non_nullable
as bool?,platform: freezed == platform ? _self.platform : platform // ignore: cast_nullable_to_non_nullable
as String?,formats: freezed == formats ? _self.formats : formats // ignore: cast_nullable_to_non_nullable
as List<BookFormat>?,pages: freezed == pages ? _self.pages : pages // ignore: cast_nullable_to_non_nullable
as int?,series: freezed == series ? _self.series : series // ignore: cast_nullable_to_non_nullable
as Series?,kind: freezed == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as EntryKind?,album: freezed == album ? _self.album : album // ignore: cast_nullable_to_non_nullable
as String?,discNames: freezed == discNames ? _self.discNames : discNames // ignore: cast_nullable_to_non_nullable
as Map<int, String>?,tracks: freezed == tracks ? _self.tracks : tracks // ignore: cast_nullable_to_non_nullable
as List<Track>?,seasonsFrom: freezed == seasonsFrom ? _self.seasonsFrom : seasonsFrom // ignore: cast_nullable_to_non_nullable
as String?,seasons: freezed == seasons ? _self.seasons : seasons // ignore: cast_nullable_to_non_nullable
as List<Season>?,
  ));
}
/// Create a copy of Entry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SeriesCopyWith<$Res>? get series {
    if (_self.series == null) {
    return null;
  }

  return $SeriesCopyWith<$Res>(_self.series!, (value) {
    return _then(_self.copyWith(series: value));
  });
}
}


/// Adds pattern-matching-related methods to [Entry].
extension EntryPatterns on Entry {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Entry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Entry() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Entry value)  $default,){
final _that = this;
switch (_that) {
case _Entry():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Entry value)?  $default,){
final _that = this;
switch (_that) {
case _Entry() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  MediaType type,  String title, @ReleasedConverter()  Released? released,  String? creator,  EntryStatus status,  int? rating,  List<String> tags, @JsonKey(name: 'tag_categories', includeIfNull: false)  Map<String, List<TagCategory>>? tagCategories,  String note,  String description, @JsonKey(name: 'seasonal_only')  bool seasonalOnly, @DateOnlyConverter()  DateTime added,  String? source, @JsonKey(includeIfNull: false)  String? tmdb, @JsonKey(name: 'cover_from', includeIfNull: false)  String? coverFrom, @JsonKey(name: 'cover_keep_mine', includeIfNull: false)  bool? coverKeepMine, @JsonKey(includeIfNull: false)  String? platform, @JsonKey(includeIfNull: false)  List<BookFormat>? formats, @JsonKey(includeIfNull: false)  int? pages, @JsonKey(includeIfNull: false)  Series? series, @JsonKey(includeIfNull: false)  EntryKind? kind, @JsonKey(includeIfNull: false)  String? album, @JsonKey(name: 'disc_names', includeIfNull: false)  Map<int, String>? discNames, @JsonKey(includeIfNull: false)  List<Track>? tracks, @JsonKey(name: 'seasons_from', includeIfNull: false)  String? seasonsFrom, @JsonKey(includeIfNull: false)  List<Season>? seasons)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Entry() when $default != null:
return $default(_that.id,_that.type,_that.title,_that.released,_that.creator,_that.status,_that.rating,_that.tags,_that.tagCategories,_that.note,_that.description,_that.seasonalOnly,_that.added,_that.source,_that.tmdb,_that.coverFrom,_that.coverKeepMine,_that.platform,_that.formats,_that.pages,_that.series,_that.kind,_that.album,_that.discNames,_that.tracks,_that.seasonsFrom,_that.seasons);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  MediaType type,  String title, @ReleasedConverter()  Released? released,  String? creator,  EntryStatus status,  int? rating,  List<String> tags, @JsonKey(name: 'tag_categories', includeIfNull: false)  Map<String, List<TagCategory>>? tagCategories,  String note,  String description, @JsonKey(name: 'seasonal_only')  bool seasonalOnly, @DateOnlyConverter()  DateTime added,  String? source, @JsonKey(includeIfNull: false)  String? tmdb, @JsonKey(name: 'cover_from', includeIfNull: false)  String? coverFrom, @JsonKey(name: 'cover_keep_mine', includeIfNull: false)  bool? coverKeepMine, @JsonKey(includeIfNull: false)  String? platform, @JsonKey(includeIfNull: false)  List<BookFormat>? formats, @JsonKey(includeIfNull: false)  int? pages, @JsonKey(includeIfNull: false)  Series? series, @JsonKey(includeIfNull: false)  EntryKind? kind, @JsonKey(includeIfNull: false)  String? album, @JsonKey(name: 'disc_names', includeIfNull: false)  Map<int, String>? discNames, @JsonKey(includeIfNull: false)  List<Track>? tracks, @JsonKey(name: 'seasons_from', includeIfNull: false)  String? seasonsFrom, @JsonKey(includeIfNull: false)  List<Season>? seasons)  $default,) {final _that = this;
switch (_that) {
case _Entry():
return $default(_that.id,_that.type,_that.title,_that.released,_that.creator,_that.status,_that.rating,_that.tags,_that.tagCategories,_that.note,_that.description,_that.seasonalOnly,_that.added,_that.source,_that.tmdb,_that.coverFrom,_that.coverKeepMine,_that.platform,_that.formats,_that.pages,_that.series,_that.kind,_that.album,_that.discNames,_that.tracks,_that.seasonsFrom,_that.seasons);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  MediaType type,  String title, @ReleasedConverter()  Released? released,  String? creator,  EntryStatus status,  int? rating,  List<String> tags, @JsonKey(name: 'tag_categories', includeIfNull: false)  Map<String, List<TagCategory>>? tagCategories,  String note,  String description, @JsonKey(name: 'seasonal_only')  bool seasonalOnly, @DateOnlyConverter()  DateTime added,  String? source, @JsonKey(includeIfNull: false)  String? tmdb, @JsonKey(name: 'cover_from', includeIfNull: false)  String? coverFrom, @JsonKey(name: 'cover_keep_mine', includeIfNull: false)  bool? coverKeepMine, @JsonKey(includeIfNull: false)  String? platform, @JsonKey(includeIfNull: false)  List<BookFormat>? formats, @JsonKey(includeIfNull: false)  int? pages, @JsonKey(includeIfNull: false)  Series? series, @JsonKey(includeIfNull: false)  EntryKind? kind, @JsonKey(includeIfNull: false)  String? album, @JsonKey(name: 'disc_names', includeIfNull: false)  Map<int, String>? discNames, @JsonKey(includeIfNull: false)  List<Track>? tracks, @JsonKey(name: 'seasons_from', includeIfNull: false)  String? seasonsFrom, @JsonKey(includeIfNull: false)  List<Season>? seasons)?  $default,) {final _that = this;
switch (_that) {
case _Entry() when $default != null:
return $default(_that.id,_that.type,_that.title,_that.released,_that.creator,_that.status,_that.rating,_that.tags,_that.tagCategories,_that.note,_that.description,_that.seasonalOnly,_that.added,_that.source,_that.tmdb,_that.coverFrom,_that.coverKeepMine,_that.platform,_that.formats,_that.pages,_that.series,_that.kind,_that.album,_that.discNames,_that.tracks,_that.seasonsFrom,_that.seasons);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Entry extends Entry {
  const _Entry({required this.id, required this.type, required this.title, @ReleasedConverter() this.released, this.creator, required this.status, this.rating,  List<String> tags = const [], @JsonKey(name: 'tag_categories', includeIfNull: false)  Map<String, List<TagCategory>>? tagCategories, this.note = '', this.description = '', @JsonKey(name: 'seasonal_only') this.seasonalOnly = false, @DateOnlyConverter() required this.added, this.source, @JsonKey(includeIfNull: false) this.tmdb, @JsonKey(name: 'cover_from', includeIfNull: false) this.coverFrom, @JsonKey(name: 'cover_keep_mine', includeIfNull: false) this.coverKeepMine, @JsonKey(includeIfNull: false) this.platform, @JsonKey(includeIfNull: false)  List<BookFormat>? formats, @JsonKey(includeIfNull: false) this.pages, @JsonKey(includeIfNull: false) this.series, @JsonKey(includeIfNull: false) this.kind, @JsonKey(includeIfNull: false) this.album, @JsonKey(name: 'disc_names', includeIfNull: false)  Map<int, String>? discNames, @JsonKey(includeIfNull: false)  List<Track>? tracks, @JsonKey(name: 'seasons_from', includeIfNull: false) this.seasonsFrom, @JsonKey(includeIfNull: false)  List<Season>? seasons}): _tags = tags,_tagCategories = tagCategories,_formats = formats,_discNames = discNames,_tracks = tracks,_seasons = seasons,super._();
  factory _Entry.fromJson(Map<String, dynamic> json) => _$EntryFromJson(json);

@override final  String id;
@override final  MediaType type;
@override final  String title;
@override@ReleasedConverter() final  Released? released;
@override final  String? creator;
@override final  EntryStatus status;
@override final  int? rating;
 final  List<String> _tags;
@override@JsonKey() List<String> get tags {
  if (_tags is EqualUnmodifiableListView) return _tags;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_tags);
}

/// Which of a tag's categories apply here, for a tag that is in more
/// than one category of the tag list: "#clint-eastwood" as a director,
/// an actor, or both. Keyed by tag, each a non-empty list in category
/// order; only such tags have an entry, so the key is left out when the
/// entry has none. A tag in one category never has an entry here. A tag
/// in several that has none (a file edited by hand) counts in all of
/// them.
 final  Map<String, List<TagCategory>>? _tagCategories;
/// Which of a tag's categories apply here, for a tag that is in more
/// than one category of the tag list: "#clint-eastwood" as a director,
/// an actor, or both. Keyed by tag, each a non-empty list in category
/// order; only such tags have an entry, so the key is left out when the
/// entry has none. A tag in one category never has an entry here. A tag
/// in several that has none (a file edited by hand) counts in all of
/// them.
@override@JsonKey(name: 'tag_categories', includeIfNull: false) Map<String, List<TagCategory>>? get tagCategories {
  final value = _tagCategories;
  if (value == null) return null;
  if (_tagCategories is EqualUnmodifiableMapView) return _tagCategories;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

@override@JsonKey() final  String note;
@override@JsonKey() final  String description;
@override@JsonKey(name: 'seasonal_only') final  bool seasonalOnly;
@override@DateOnlyConverter() final  DateTime added;
/// The lookup id, "tmdb:movie:603", "deezer:album:302127",
/// "openlibrary:OL45804W", or null until a match is picked in
/// Add / edit entry › New entry: pick a match or "Look up again". Always
/// written, like `rating`. Covers for entries without one are matched on
/// the device and never stored here; an album without one is never
/// matched by itself, only suggested a match that the owner connects
/// (section 10c). Changing the type clears it; editing the title never
/// does.
@override final  String? source;
/// For an anime that is not a movie: the TMDB show its episode titles
/// come from, "tmdb:tv:209867" (section 10c), so every device reads
/// the same show. Found when the anime is picked or looked up again,
/// or by the daily check; left out while there is none. Changing the
/// type clears it.
@override@JsonKey(includeIfNull: false) final  String? tmdb;
/// The lookup id of another match whose cover the entry shows (Add /
/// edit entry › Pick a cover), "itunes:123456" or an Open Library
/// edition, "openlibrary:OL7518154M"; or one of the owner's own files
/// in the library repo, "repo:movies/the-mummy-1999.a3f9c2e.jpg" (the
/// path under `covers/`). Left out while the cover is the match's own.
/// The only cover data in the file: the image itself is found from it
/// on the device. Changing the type clears a match's id; one of the
/// owner's files moves to the new type's folder instead.
@override@JsonKey(name: 'cover_from', includeIfNull: false) final  String? coverFrom;
/// Beside one of the owner's own covers (a `cover_from` that starts
/// with "repo:", `lib/data/covers/cover_files.dart`): the owner keeps
/// their cover, and neither app points out an online one for the title
/// again (Add / edit entry › Pick a cover: an online cover is new).
/// Only ever true: left out otherwise, and dropped with the cover.
@override@JsonKey(name: 'cover_keep_mine', includeIfNull: false) final  bool? coverKeepMine;
@override@JsonKey(includeIfNull: false) final  String? platform;
 final  List<BookFormat>? _formats;
@override@JsonKey(includeIfNull: false) List<BookFormat>? get formats {
  final value = _formats;
  if (value == null) return null;
  if (_formats is EqualUnmodifiableListView) return _formats;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

/// The page count, from the lookup or typed in Add / edit entry.
@override@JsonKey(includeIfNull: false) final  int? pages;
/// The series the entry is part of (movies, books, games and anime
/// movies), from the lookup or typed in Add / edit entry.
@override@JsonKey(includeIfNull: false) final  Series? series;
@override@JsonKey(includeIfNull: false) final  EntryKind? kind;
@override@JsonKey(includeIfNull: false) final  String? album;
/// The names the owner gave discs of the album, by number: "Bonus
/// tracks" on disc 2. Only for discs that exist, and left out while none
/// has a name.
 final  Map<int, String>? _discNames;
/// The names the owner gave discs of the album, by number: "Bonus
/// tracks" on disc 2. Only for discs that exist, and left out while none
/// has a name.
@override@JsonKey(name: 'disc_names', includeIfNull: false) Map<int, String>? get discNames {
  final value = _discNames;
  if (value == null) return null;
  if (_discNames is EqualUnmodifiableMapView) return _discNames;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

 final  List<Track>? _tracks;
@override@JsonKey(includeIfNull: false) List<Track>? get tracks {
  final value = _tracks;
  if (value == null) return null;
  if (_tracks is EqualUnmodifiableListView) return _tracks;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

/// Shows and anime series: which of the sources' splits the seasons
/// are in (Add / edit entry › Split into: pick a split), so every
/// device updates them within the same split: "anilist" (AniList's
/// sequel chain), "tmdb:seasons" (the TMDB show's season list) or
/// `tmdb:group:<id>` (one of its episode groups). Written when the
/// seasons come from a lookup; left out on seasons set by hand and on
/// an entry from before splits, whose split is told by its shape.
@override@JsonKey(name: 'seasons_from', includeIfNull: false) final  String? seasonsFrom;
 final  List<Season>? _seasons;
@override@JsonKey(includeIfNull: false) List<Season>? get seasons {
  final value = _seasons;
  if (value == null) return null;
  if (_seasons is EqualUnmodifiableListView) return _seasons;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}


/// Create a copy of Entry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EntryCopyWith<_Entry> get copyWith => __$EntryCopyWithImpl<_Entry>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EntryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Entry&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&(identical(other.title, title) || other.title == title)&&(identical(other.released, released) || other.released == released)&&(identical(other.creator, creator) || other.creator == creator)&&(identical(other.status, status) || other.status == status)&&(identical(other.rating, rating) || other.rating == rating)&&const DeepCollectionEquality().equals(other.tags, _tags)&&const DeepCollectionEquality().equals(other.tagCategories, _tagCategories)&&(identical(other.note, note) || other.note == note)&&(identical(other.description, description) || other.description == description)&&(identical(other.seasonalOnly, seasonalOnly) || other.seasonalOnly == seasonalOnly)&&(identical(other.added, added) || other.added == added)&&(identical(other.source, source) || other.source == source)&&(identical(other.tmdb, tmdb) || other.tmdb == tmdb)&&(identical(other.coverFrom, coverFrom) || other.coverFrom == coverFrom)&&(identical(other.coverKeepMine, coverKeepMine) || other.coverKeepMine == coverKeepMine)&&(identical(other.platform, platform) || other.platform == platform)&&const DeepCollectionEquality().equals(other.formats, _formats)&&(identical(other.pages, pages) || other.pages == pages)&&(identical(other.series, series) || other.series == series)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.album, album) || other.album == album)&&const DeepCollectionEquality().equals(other.discNames, _discNames)&&const DeepCollectionEquality().equals(other.tracks, _tracks)&&(identical(other.seasonsFrom, seasonsFrom) || other.seasonsFrom == seasonsFrom)&&const DeepCollectionEquality().equals(other.seasons, _seasons));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,id,type,title,released,creator,status,rating,const DeepCollectionEquality().hash(_tags),const DeepCollectionEquality().hash(_tagCategories),note,description,seasonalOnly,added,source,tmdb,coverFrom,coverKeepMine,platform,const DeepCollectionEquality().hash(_formats),pages,series,kind,album,const DeepCollectionEquality().hash(_discNames),const DeepCollectionEquality().hash(_tracks),seasonsFrom,const DeepCollectionEquality().hash(_seasons)]);
}

@override
String toString() {
    return 'Entry(id: $id, type: $type, title: $title, released: $released, creator: $creator, status: $status, rating: $rating, tags: $tags, tagCategories: $tagCategories, note: $note, description: $description, seasonalOnly: $seasonalOnly, added: $added, source: $source, tmdb: $tmdb, coverFrom: $coverFrom, coverKeepMine: $coverKeepMine, platform: $platform, formats: $formats, pages: $pages, series: $series, kind: $kind, album: $album, discNames: $discNames, tracks: $tracks, seasonsFrom: $seasonsFrom, seasons: $seasons)';
}


}

/// @nodoc
abstract mixin class _$EntryCopyWith<$Res> implements $EntryCopyWith<$Res> {
  factory _$EntryCopyWith(_Entry value, $Res Function(_Entry) _then) = __$EntryCopyWithImpl;
@override @useResult
$Res call({
 String id, MediaType type, String title,@ReleasedConverter() Released? released, String? creator, EntryStatus status, int? rating, List<String> tags,@JsonKey(name: 'tag_categories', includeIfNull: false) Map<String, List<TagCategory>>? tagCategories, String note, String description,@JsonKey(name: 'seasonal_only') bool seasonalOnly,@DateOnlyConverter() DateTime added, String? source,@JsonKey(includeIfNull: false) String? tmdb,@JsonKey(name: 'cover_from', includeIfNull: false) String? coverFrom,@JsonKey(name: 'cover_keep_mine', includeIfNull: false) bool? coverKeepMine,@JsonKey(includeIfNull: false) String? platform,@JsonKey(includeIfNull: false) List<BookFormat>? formats,@JsonKey(includeIfNull: false) int? pages,@JsonKey(includeIfNull: false) Series? series,@JsonKey(includeIfNull: false) EntryKind? kind,@JsonKey(includeIfNull: false) String? album,@JsonKey(name: 'disc_names', includeIfNull: false) Map<int, String>? discNames,@JsonKey(includeIfNull: false) List<Track>? tracks,@JsonKey(name: 'seasons_from', includeIfNull: false) String? seasonsFrom,@JsonKey(includeIfNull: false) List<Season>? seasons
});


@override $SeriesCopyWith<$Res>? get series;

}
/// @nodoc
class __$EntryCopyWithImpl<$Res>
    implements _$EntryCopyWith<$Res> {
  __$EntryCopyWithImpl(this._self, this._then);

  final _Entry _self;
  final $Res Function(_Entry) _then;

/// Create a copy of Entry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? type = null,Object? title = null,Object? released = freezed,Object? creator = freezed,Object? status = null,Object? rating = freezed,Object? tags = null,Object? tagCategories = freezed,Object? note = null,Object? description = null,Object? seasonalOnly = null,Object? added = null,Object? source = freezed,Object? tmdb = freezed,Object? coverFrom = freezed,Object? coverKeepMine = freezed,Object? platform = freezed,Object? formats = freezed,Object? pages = freezed,Object? series = freezed,Object? kind = freezed,Object? album = freezed,Object? discNames = freezed,Object? tracks = freezed,Object? seasonsFrom = freezed,Object? seasons = freezed,}) {
  return _then(_Entry(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as MediaType,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,released: freezed == released ? _self.released : released // ignore: cast_nullable_to_non_nullable
as Released?,creator: freezed == creator ? _self.creator : creator // ignore: cast_nullable_to_non_nullable
as String?,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as EntryStatus,rating: freezed == rating ? _self.rating : rating // ignore: cast_nullable_to_non_nullable
as int?,tags: null == tags ? _self._tags : tags // ignore: cast_nullable_to_non_nullable
as List<String>,tagCategories: freezed == tagCategories ? _self._tagCategories : tagCategories // ignore: cast_nullable_to_non_nullable
as Map<String, List<TagCategory>>?,note: null == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,seasonalOnly: null == seasonalOnly ? _self.seasonalOnly : seasonalOnly // ignore: cast_nullable_to_non_nullable
as bool,added: null == added ? _self.added : added // ignore: cast_nullable_to_non_nullable
as DateTime,source: freezed == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String?,tmdb: freezed == tmdb ? _self.tmdb : tmdb // ignore: cast_nullable_to_non_nullable
as String?,coverFrom: freezed == coverFrom ? _self.coverFrom : coverFrom // ignore: cast_nullable_to_non_nullable
as String?,coverKeepMine: freezed == coverKeepMine ? _self.coverKeepMine : coverKeepMine // ignore: cast_nullable_to_non_nullable
as bool?,platform: freezed == platform ? _self.platform : platform // ignore: cast_nullable_to_non_nullable
as String?,formats: freezed == formats ? _self._formats : formats // ignore: cast_nullable_to_non_nullable
as List<BookFormat>?,pages: freezed == pages ? _self.pages : pages // ignore: cast_nullable_to_non_nullable
as int?,series: freezed == series ? _self.series : series // ignore: cast_nullable_to_non_nullable
as Series?,kind: freezed == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as EntryKind?,album: freezed == album ? _self.album : album // ignore: cast_nullable_to_non_nullable
as String?,discNames: freezed == discNames ? _self._discNames : discNames // ignore: cast_nullable_to_non_nullable
as Map<int, String>?,tracks: freezed == tracks ? _self._tracks : tracks // ignore: cast_nullable_to_non_nullable
as List<Track>?,seasonsFrom: freezed == seasonsFrom ? _self.seasonsFrom : seasonsFrom // ignore: cast_nullable_to_non_nullable
as String?,seasons: freezed == seasons ? _self._seasons : seasons // ignore: cast_nullable_to_non_nullable
as List<Season>?,
  ));
}

/// Create a copy of Entry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SeriesCopyWith<$Res>? get series {
    if (_self.series == null) {
    return null;
  }

  return $SeriesCopyWith<$Res>(_self.series!, (value) {
    return _then(_self.copyWith(series: value));
  });
}
}

// dart format on
