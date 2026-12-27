// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'plan_operations.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AddPlan _$AddPlanFromJson(Map<String, dynamic> json) =>
    AddPlan(Plan.fromJson(json['plan'] as Map<String, dynamic>));

Map<String, dynamic> _$AddPlanToJson(AddPlan instance) => <String, dynamic>{
  'plan': instance.plan.toJson(),
};

UpdatePlan _$UpdatePlanFromJson(Map<String, dynamic> json) =>
    UpdatePlan(Plan.fromJson(json['plan'] as Map<String, dynamic>));

Map<String, dynamic> _$UpdatePlanToJson(UpdatePlan instance) =>
    <String, dynamic>{'plan': instance.plan.toJson()};

DeletePlan _$DeletePlanFromJson(Map<String, dynamic> json) =>
    DeletePlan(json['planId'] as String);

Map<String, dynamic> _$DeletePlanToJson(DeletePlan instance) =>
    <String, dynamic>{'planId': instance.planId};

SetPlanItem _$SetPlanItemFromJson(Map<String, dynamic> json) => SetPlanItem(
  json['planId'] as String,
  PlanItem.fromJson(json['item'] as Map<String, dynamic>),
);

Map<String, dynamic> _$SetPlanItemToJson(SetPlanItem instance) =>
    <String, dynamic>{
      'planId': instance.planId,
      'item': instance.item.toJson(),
    };

RemovePlanItem _$RemovePlanItemFromJson(Map<String, dynamic> json) =>
    RemovePlanItem(json['planId'] as String, json['entryId'] as String);

Map<String, dynamic> _$RemovePlanItemToJson(RemovePlanItem instance) =>
    <String, dynamic>{'planId': instance.planId, 'entryId': instance.entryId};

RestorePlanItem _$RestorePlanItemFromJson(Map<String, dynamic> json) =>
    RestorePlanItem(
      json['planId'] as String,
      PlanItem.fromJson(json['item'] as Map<String, dynamic>),
      after: json['after'] as String?,
    );

Map<String, dynamic> _$RestorePlanItemToJson(RestorePlanItem instance) =>
    <String, dynamic>{
      'planId': instance.planId,
      'item': instance.item.toJson(),
      'after': instance.after,
    };

SetPlanStarted _$SetPlanStartedFromJson(Map<String, dynamic> json) =>
    SetPlanStarted(json['planId'] as String, json['started'] as bool);

Map<String, dynamic> _$SetPlanStartedToJson(SetPlanStarted instance) =>
    <String, dynamic>{'planId': instance.planId, 'started': instance.started};

SetPlanFinished _$SetPlanFinishedFromJson(Map<String, dynamic> json) =>
    SetPlanFinished(
      json['planId'] as String,
      _$JsonConverterFromJson<String, DateTime>(
        json['finished'],
        const DateOnlyConverter().fromJson,
      ),
    );

Map<String, dynamic> _$SetPlanFinishedToJson(SetPlanFinished instance) =>
    <String, dynamic>{
      'planId': instance.planId,
      'finished': _$JsonConverterToJson<String, DateTime>(
        instance.finished,
        const DateOnlyConverter().toJson,
      ),
    };

Value? _$JsonConverterFromJson<Json, Value>(
  Object? json,
  Value? Function(Json json) fromJson,
) => json == null ? null : fromJson(json as Json);

Json? _$JsonConverterToJson<Json, Value>(
  Value? value,
  Json? Function(Value value) toJson,
) => value == null ? null : toJson(value);
