// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'track.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Track _$TrackFromJson(Map<String, dynamic> json) => _Track(
  disc: (json['disc'] as num?)?.toInt(),
  n: (json['n'] as num?)?.toInt(),
  title: json['title'] as String,
  work: json['work'] as String?,
  length: json['length'] as String?,
  id: json['id'] as String?,
  rating: (json['rating'] as num?)?.toInt(),
);

Map<String, dynamic> _$TrackToJson(_Track instance) => <String, dynamic>{
  'disc': ?instance.disc,
  'n': ?instance.n,
  'title': instance.title,
  'work': ?instance.work,
  'length': ?instance.length,
  'id': ?instance.id,
  'rating': ?instance.rating,
};
