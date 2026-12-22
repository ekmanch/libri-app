import 'package:freezed_annotation/freezed_annotation.dart';

part 'track.freezed.dart';
part 'track.g.dart';

/// A track on an album entry; never a song entry. The tracks of an album are
/// one of two things. Its own list, made by hand: every track with its
/// number [n] and an optional [length] ("4:31"), rated or not. Or, on an
/// album with an online match whose list is fetched and never stored, only
/// the rated tracks ([title], [id] when known, [rating]). An album with a
/// match may keep its own list, which then wins (`Entry.hasOwnTracks`). The keys are written in this order, each
/// but the title only when present. [id] is the lookup id.
@freezed
abstract class Track with _$Track {
  const factory Track({
    @JsonKey(includeIfNull: false) int? n,
    required String title,
    @JsonKey(includeIfNull: false) String? length,
    @JsonKey(includeIfNull: false) String? id,
    @JsonKey(includeIfNull: false) int? rating,
  }) = _Track;

  factory Track.fromJson(Map<String, Object?> json) => _$TrackFromJson(json);
}
