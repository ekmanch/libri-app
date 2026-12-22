import 'entry_operations.dart';
import 'library_operation.dart';
import 'match_operations.dart';
import 'plan_operations.dart';
import 'season_operations.dart';
import 'settings_operations.dart';
import 'tag_operations.dart';

/// Operations as JSON, for the offline queue (`pending.json`). The `op`
/// key names the operation; the rest is the operation's own fields. A
/// [SettingsOperation] (a change to `settings.json`) is queued the same
/// way, under a `settings.` name, and a [MatchOperation] (`matches.json`)
/// under a `matches.` one.
Map<String, Object?> encodeOperation(Object operation) {
  final (name, json) = switch (operation) {
    SetStatus() => ('setStatus', operation.toJson()),
    SetRating() => ('setRating', operation.toJson()),
    SetReleased() => ('setReleased', operation.toJson()),
    SetKind() => ('setKind', operation.toJson()),
    SetTmdbShow() => ('setTmdbShow', operation.toJson()),
    SetSeriesCover() => ('setSeriesCover', operation.toJson()),
    SetCover() => ('setCover', operation.toJson()),
    AddEntry() => ('addEntry', operation.toJson()),
    UpdateEntry() => ('updateEntry', operation.toJson()),
    DeleteEntry() => ('deleteEntry', operation.toJson()),
    RateTrack() => ('rateTrack', operation.toJson()),
    ClearTrackRating() => ('clearTrackRating', operation.toJson()),
    SetTracks() => ('setTracks', operation.toJson()),
    ConnectAlbum() => ('connectAlbum', operation.toJson()),
    RetiredSetSource() => ('setSource', operation.toJson()),
    AddPlan() => ('addPlan', operation.toJson()),
    UpdatePlan() => ('updatePlan', operation.toJson()),
    DeletePlan() => ('deletePlan', operation.toJson()),
    SetPlanItem() => ('setPlanItem', operation.toJson()),
    RemovePlanItem() => ('removePlanItem', operation.toJson()),
    RestorePlanItem() => ('restorePlanItem', operation.toJson()),
    SetPlanStarted() => ('setPlanStarted', operation.toJson()),
    AddTag() => ('addTag', operation.toJson()),
    SetTagCategories() => ('setTagCategories', operation.toJson()),
    SetSeasonStatus() => ('setSeasonStatus', operation.toJson()),
    MarkSeasonsDone() => ('markSeasonsDone', operation.toJson()),
    AddSeasons() => ('addSeasons', operation.toJson()),
    SetSeasons() => ('setSeasons', operation.toJson()),
    SaveSeasonSplit() => ('saveSeasonSplit', operation.toJson()),
    RemoveSeason() => ('removeSeason', operation.toJson()),
    KeepSeason() => ('keepSeason', operation.toJson()),
    RefreshShowStatus() => ('refreshShowStatus', operation.toJson()),
    RefreshShowStatuses() => ('refreshShowStatuses', operation.toJson()),
    MoveShowsToSeasons() => ('moveShowsToSeasons', operation.toJson()),
    SetSeasonDates() => ('setSeasonDates', operation.toJson()),
    ResplitSeasons() => ('resplitSeasons', operation.toJson()),
    SetTimelineDefault() => ('settings.setTimelineDefault', operation.toJson()),
    SetSeasonalThemeDefault() => (
      'settings.setSeasonalThemeDefault',
      operation.toJson(),
    ),
    SetDefaultPlatform() => ('settings.setDefaultPlatform', operation.toJson()),
    SetReadingLanguages() => (
      'settings.setReadingLanguages',
      operation.toJson(),
    ),
    SetComposersGroup() => ('settings.setComposersGroup', operation.toJson()),
    SetReleaseDates() => ('settings.setReleaseDates', operation.toJson()),
    SetUpcomingEnabled() => ('settings.setUpcomingEnabled', operation.toJson()),
    SetFollow() => ('settings.setFollow', operation.toJson()),
    SetFollows() => ('settings.setFollows', operation.toJson()),
    SetNotInterested() => ('settings.setNotInterested', operation.toJson()),
    ForgetNotInterested() => (
      'settings.forgetNotInterested',
      operation.toJson(),
    ),
    OpenLibri() => ('settings.openLibri', operation.toJson()),
    AddJustReleased() => ('settings.addJustReleased', operation.toJson()),
    RemoveJustReleased() => ('settings.removeJustReleased', operation.toJson()),
    DeclineMatch() => ('matches.decline', operation.toJson()),
    StopSuggesting() => ('matches.stop', operation.toJson()),
    ForgetDeclined() => ('matches.forgetDeclined', operation.toJson()),
    ForgetMatches() => ('matches.forget', operation.toJson()),
    _ => throw ArgumentError.value(
      operation,
      'operation',
      'has no JSON form: ${operation.runtimeType}',
    ),
  };
  return {'op': name, ...json};
}

/// The inverse of [encodeOperation]: a [LibraryOperation], a
/// [SettingsOperation] or a [MatchOperation]. Throws [FormatException] for an unknown `op`.
Object decodeOperation(Map<String, Object?> json) {
  return switch (json['op']) {
    'setStatus' => SetStatus.fromJson(json),
    'setRating' => SetRating.fromJson(json),
    'setReleased' => SetReleased.fromJson(json),
    'setKind' => SetKind.fromJson(json),
    'setTmdbShow' => SetTmdbShow.fromJson(json),
    'setSeriesCover' => SetSeriesCover.fromJson(json),
    'setCover' => SetCover.fromJson(json),
    'addEntry' => AddEntry.fromJson(json),
    'updateEntry' => UpdateEntry.fromJson(json),
    'deleteEntry' => DeleteEntry.fromJson(json),
    'rateTrack' => RateTrack.fromJson(json),
    'clearTrackRating' => ClearTrackRating.fromJson(json),
    'setTracks' => SetTracks.fromJson(json),
    'connectAlbum' => ConnectAlbum.fromJson(json),
    // The automatic match an earlier version queued (before 2026-12-22): it
    // is read, so the rest of the queue is not lost, and writes nothing.
    'setSource' => RetiredSetSource.fromJson(json),
    'addPlan' => AddPlan.fromJson(json),
    'updatePlan' => UpdatePlan.fromJson(json),
    'deletePlan' => DeletePlan.fromJson(json),
    'setPlanItem' => SetPlanItem.fromJson(json),
    'removePlanItem' => RemovePlanItem.fromJson(json),
    'restorePlanItem' => RestorePlanItem.fromJson(json),
    'setPlanStarted' => SetPlanStarted.fromJson(json),
    'addTag' => AddTag.fromJson(json),
    'setTagCategories' => SetTagCategories.fromJson(json),
    'setSeasonStatus' => SetSeasonStatus.fromJson(json),
    'markSeasonsDone' => MarkSeasonsDone.fromJson(json),
    'addSeasons' => AddSeasons.fromJson(json),
    'setSeasons' => SetSeasons.fromJson(json),
    'saveSeasonSplit' => SaveSeasonSplit.fromJson(json),
    'removeSeason' => RemoveSeason.fromJson(json),
    'keepSeason' => KeepSeason.fromJson(json),
    'refreshShowStatus' => RefreshShowStatus.fromJson(json),
    'refreshShowStatuses' => RefreshShowStatuses.fromJson(json),
    'moveShowsToSeasons' => MoveShowsToSeasons.fromJson(json),
    'setSeasonDates' => SetSeasonDates.fromJson(json),
    'resplitSeasons' => ResplitSeasons.fromJson(json),
    'settings.setTimelineDefault' => SetTimelineDefault.fromJson(json),
    'settings.setSeasonalThemeDefault' => SetSeasonalThemeDefault.fromJson(
      json,
    ),
    'settings.setDefaultPlatform' => SetDefaultPlatform.fromJson(json),
    'settings.setReadingLanguages' => SetReadingLanguages.fromJson(json),
    'settings.setComposersGroup' => SetComposersGroup.fromJson(json),
    'settings.setReleaseDates' => SetReleaseDates.fromJson(json),
    'settings.setUpcomingEnabled' => SetUpcomingEnabled.fromJson(json),
    'settings.setFollow' => SetFollow.fromJson(json),
    'settings.setFollows' => SetFollows.fromJson(json),
    'settings.setNotInterested' => SetNotInterested.fromJson(json),
    'settings.forgetNotInterested' => ForgetNotInterested.fromJson(json),
    'settings.openLibri' => OpenLibri.fromJson(json),
    'settings.addJustReleased' => AddJustReleased.fromJson(json),
    'settings.removeJustReleased' => RemoveJustReleased.fromJson(json),
    'matches.decline' => DeclineMatch.fromJson(json),
    'matches.stop' => StopSuggesting.fromJson(json),
    'matches.forgetDeclined' => ForgetDeclined.fromJson(json),
    'matches.forget' => ForgetMatches.fromJson(json),
    final other => throw FormatException('Unknown operation: $other'),
  };
}
