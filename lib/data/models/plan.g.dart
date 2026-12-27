// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'plan.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Plan _$PlanFromJson(Map<String, dynamic> json) => _Plan(
  id: json['id'] as String,
  name: json['name'] as String,
  year: (json['year'] as num?)?.toInt(),
  tags:
      (json['tags'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  timeline: json['timeline'] as bool? ?? false,
  seasonalTheme: json['seasonal_theme'] as bool? ?? false,
  started: json['started'] as bool? ?? false,
  when: json['when'] == null
      ? null
      : PlanWhen.fromJson(json['when'] as Map<String, dynamic>),
  finished: _$JsonConverterFromJson<String, DateTime>(
    json['finished'],
    const DateOnlyConverter().fromJson,
  ),
  items:
      (json['items'] as List<dynamic>?)
          ?.map((e) => PlanItem.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$PlanToJson(_Plan instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'year': instance.year,
  'tags': instance.tags,
  'timeline': instance.timeline,
  'seasonal_theme': instance.seasonalTheme,
  'started': instance.started,
  'when': ?instance.when?.toJson(),
  'finished': ?_$JsonConverterToJson<String, DateTime>(
    instance.finished,
    const DateOnlyConverter().toJson,
  ),
  'items': instance.items.map((e) => e.toJson()).toList(),
};

Value? _$JsonConverterFromJson<Json, Value>(
  Object? json,
  Value? Function(Json json) fromJson,
) => json == null ? null : fromJson(json as Json);

Json? _$JsonConverterToJson<Json, Value>(
  Value? value,
  Json? Function(Value value) toJson,
) => value == null ? null : toJson(value);
