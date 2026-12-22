import 'package:flutter/foundation.dart';

import '../models/library.dart';
import '../models/online_matches.dart';

/// One small change to `matches.json`, the counterpart of
/// `LibraryOperation` and `SettingsOperation` for what the owner answered
/// about online matches (DESIGN.md section 8). Queued in `pending.json`
/// with them and sent as its own commit whose message is the summary;
/// re-applied to a fresh copy after a conflict like any operation. Making
/// one twice is making it once.
@immutable
abstract class MatchOperation {
  const MatchOperation(this.entryId);

  final String entryId;

  OnlineMatches apply(OnlineMatches matches);

  /// A short account of the change in the imperative, the commit message
  /// when saving to GitHub. [library] names the album.
  String summary(Library library);

  /// The operation's own fields, for the queue (`operation_json.dart` adds
  /// the `op` key).
  Map<String, Object?> toJson() => {'entryId': entryId};

  String _title(Library library) =>
      library.entryById(entryId)?.title ?? entryId;
}

/// "Not this one": [source] is never suggested for the album again.
class DeclineMatch extends MatchOperation {
  const DeclineMatch(super.entryId, this.source);

  factory DeclineMatch.fromJson(Map<String, Object?> json) =>
      DeclineMatch(json['entryId'] as String, json['source'] as String);

  final String source;

  @override
  OnlineMatches apply(OnlineMatches matches) =>
      matches.decline(entryId, source);

  @override
  String summary(Library library) =>
      'Decline an online match for ${_title(library)}';

  @override
  Map<String, Object?> toJson() => {...super.toJson(), 'source': source};
}

/// "Stop suggesting for this album".
class StopSuggesting extends MatchOperation {
  const StopSuggesting(super.entryId);

  factory StopSuggesting.fromJson(Map<String, Object?> json) =>
      StopSuggesting(json['entryId'] as String);

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.stop(entryId);

  @override
  String summary(Library library) =>
      'Stop suggesting matches for ${_title(library)}';
}

/// The album was connected: what was declined for it is no longer needed.
class ForgetDeclined extends MatchOperation {
  const ForgetDeclined(super.entryId);

  factory ForgetDeclined.fromJson(Map<String, Object?> json) =>
      ForgetDeclined(json['entryId'] as String);

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.connected(entryId);

  @override
  String summary(Library library) =>
      'Forget the declined matches of ${_title(library)}';
}

/// The entry was deleted: nothing about it is kept.
class ForgetMatches extends MatchOperation {
  const ForgetMatches(super.entryId, {this.title});

  factory ForgetMatches.fromJson(Map<String, Object?> json) =>
      ForgetMatches(json['entryId'] as String, title: json['title'] as String?);

  /// The entry's title, which the library no longer knows.
  final String? title;

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.without(entryId);

  @override
  String summary(Library library) =>
      'Forget the online matches of ${title ?? _title(library)}';

  @override
  Map<String, Object?> toJson() => {...super.toJson(), 'title': ?title};
}

/// What a change to the library means for `matches.json`: a deleted entry
/// takes its rows with it, and an album that got its `source` the ones it
/// declined. Goes by the two libraries and not by the operation, so every
/// way to delete or connect is covered.
List<MatchOperation> tidyAfter(
  OnlineMatches matches,
  Library before,
  Library after,
) {
  if (matches.isEmpty) return const [];
  final ids = {
    ...matches.declined.keys,
    ...matches.noSuggestions,
    for (final rows in matches.others.values)
      if (rows is Map<String, Object?>) ...rows.keys,
  };
  final operations = <MatchOperation>[];
  for (final id in ids) {
    final was = before.entryById(id);
    if (was == null) continue;
    final now = after.entryById(id);
    if (now == null) {
      operations.add(ForgetMatches(id, title: was.title));
    } else if (was.source == null &&
        now.source != null &&
        matches.connected(id) != matches) {
      operations.add(ForgetDeclined(id));
    }
  }
  return operations;
}
