// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'entry_operations.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SetStatus _$SetStatusFromJson(Map<String, dynamic> json) => SetStatus(
  json['entryId'] as String,
  $enumDecode(_$EntryStatusEnumMap, json['status']),
);

Map<String, dynamic> _$SetStatusToJson(SetStatus instance) => <String, dynamic>{
  'entryId': instance.entryId,
  'status': _$EntryStatusEnumMap[instance.status]!,
};

const _$EntryStatusEnumMap = {
  EntryStatus.want: 'want',
  EntryStatus.inProgress: 'in_progress',
  EntryStatus.done: 'done',
  EntryStatus.dnf: 'dnf',
};

SetSeriesCover _$SetSeriesCoverFromJson(Map<String, dynamic> json) =>
    SetSeriesCover(json['entryId'] as String);

Map<String, dynamic> _$SetSeriesCoverToJson(SetSeriesCover instance) =>
    <String, dynamic>{'entryId': instance.entryId};

SetCover _$SetCoverFromJson(Map<String, dynamic> json) => SetCover(
  json['entryId'] as String,
  coverFrom: json['coverFrom'] as String?,
  keepMine: json['keepMine'] as bool? ?? false,
  ifNone: json['ifNone'] as bool? ?? false,
);

Map<String, dynamic> _$SetCoverToJson(SetCover instance) => <String, dynamic>{
  'entryId': instance.entryId,
  'coverFrom': instance.coverFrom,
  'keepMine': instance.keepMine,
  'ifNone': instance.ifNone,
};

SetTmdbShow _$SetTmdbShowFromJson(Map<String, dynamic> json) =>
    SetTmdbShow(json['entryId'] as String, json['tmdb'] as String);

Map<String, dynamic> _$SetTmdbShowToJson(SetTmdbShow instance) =>
    <String, dynamic>{'entryId': instance.entryId, 'tmdb': instance.tmdb};

SetKind _$SetKindFromJson(Map<String, dynamic> json) => SetKind(
  json['entryId'] as String,
  $enumDecode(_$EntryKindEnumMap, json['kind']),
);

Map<String, dynamic> _$SetKindToJson(SetKind instance) => <String, dynamic>{
  'entryId': instance.entryId,
  'kind': _$EntryKindEnumMap[instance.kind]!,
};

const _$EntryKindEnumMap = {
  EntryKind.album: 'album',
  EntryKind.song: 'song',
  EntryKind.series: 'series',
  EntryKind.movie: 'movie',
};

SetReleased _$SetReleasedFromJson(Map<String, dynamic> json) => SetReleased(
  json['entryId'] as String,
  const ReleasedConverter().fromJson(json['released'] as String),
);

Map<String, dynamic> _$SetReleasedToJson(SetReleased instance) =>
    <String, dynamic>{
      'entryId': instance.entryId,
      'released': const ReleasedConverter().toJson(instance.released),
    };

SetRating _$SetRatingFromJson(Map<String, dynamic> json) =>
    SetRating(json['entryId'] as String, (json['rating'] as num?)?.toInt());

Map<String, dynamic> _$SetRatingToJson(SetRating instance) => <String, dynamic>{
  'entryId': instance.entryId,
  'rating': instance.rating,
};

AddEntry _$AddEntryFromJson(Map<String, dynamic> json) =>
    AddEntry(Entry.fromJson(json['entry'] as Map<String, dynamic>));

Map<String, dynamic> _$AddEntryToJson(AddEntry instance) => <String, dynamic>{
  'entry': instance.entry.toJson(),
};

UpdateEntry _$UpdateEntryFromJson(Map<String, dynamic> json) =>
    UpdateEntry(Entry.fromJson(json['entry'] as Map<String, dynamic>));

Map<String, dynamic> _$UpdateEntryToJson(UpdateEntry instance) =>
    <String, dynamic>{'entry': instance.entry.toJson()};

DeleteEntry _$DeleteEntryFromJson(Map<String, dynamic> json) =>
    DeleteEntry(json['entryId'] as String);

Map<String, dynamic> _$DeleteEntryToJson(DeleteEntry instance) =>
    <String, dynamic>{'entryId': instance.entryId};

SetTracks _$SetTracksFromJson(Map<String, dynamic> json) => SetTracks(
  json['entryId'] as String,
  (json['tracks'] as List<dynamic>)
      .map((e) => Track.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$SetTracksToJson(SetTracks instance) => <String, dynamic>{
  'entryId': instance.entryId,
  'tracks': instance.tracks.map((e) => e.toJson()).toList(),
};

ConnectAlbum _$ConnectAlbumFromJson(Map<String, dynamic> json) => ConnectAlbum(
  json['entryId'] as String,
  json['source'] as String,
  keepCover: json['keepCover'] as bool? ?? true,
  tracks: (json['tracks'] as List<dynamic>?)
      ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
      .toList(),
  replaces: json['replaces'] as String?,
);

Map<String, dynamic> _$ConnectAlbumToJson(ConnectAlbum instance) =>
    <String, dynamic>{
      'entryId': instance.entryId,
      'source': instance.source,
      'keepCover': instance.keepCover,
      'tracks': instance.tracks?.map((e) => e.toJson()).toList(),
      'replaces': ?instance.replaces,
    };

RelinkEntry _$RelinkEntryFromJson(Map<String, dynamic> json) => RelinkEntry(
  json['entryId'] as String,
  from: json['from'] as String,
  to: json['to'] as String?,
  tracks: (json['tracks'] as List<dynamic>?)
      ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$RelinkEntryToJson(RelinkEntry instance) =>
    <String, dynamic>{
      'entryId': instance.entryId,
      'from': instance.from,
      'to': instance.to,
      'tracks': instance.tracks?.map((e) => e.toJson()).toList(),
    };

RateTrack _$RateTrackFromJson(Map<String, dynamic> json) => RateTrack(
  json['entryId'] as String,
  Track.fromJson(json['track'] as Map<String, dynamic>),
);

Map<String, dynamic> _$RateTrackToJson(RateTrack instance) => <String, dynamic>{
  'entryId': instance.entryId,
  'track': instance.track.toJson(),
};

ClearTrackRating _$ClearTrackRatingFromJson(Map<String, dynamic> json) =>
    ClearTrackRating(
      json['entryId'] as String,
      trackId: json['trackId'] as String?,
      title: json['title'] as String?,
    );

Map<String, dynamic> _$ClearTrackRatingToJson(ClearTrackRating instance) =>
    <String, dynamic>{
      'entryId': instance.entryId,
      'trackId': instance.trackId,
      'title': instance.title,
    };
