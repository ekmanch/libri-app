import 'package:flutter/foundation.dart';

import '../models/day.dart';
import '../models/library.dart';
import '../models/online_matches.dart';

/// One small change to `matches.json`, the counterpart of
/// `LibraryOperation` and `SettingsOperation` for what the owner answered
/// about online matches and what the background check found about the links
/// (DESIGN.md section 8). Queued in `pending.json`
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

/// The day at [key] of a queued operation, null in a queue written before
/// the days were kept.
DateTime? _day(Map<String, Object?> json, [String key = 'date']) =>
    tryDay(json[key]);

/// "Not this one": [source] is never suggested for the album again.
class DeclineMatch extends MatchOperation {
  const DeclineMatch(super.entryId, this.source, {this.date});

  factory DeclineMatch.fromJson(Map<String, Object?> json) => DeclineMatch(
    json['entryId'] as String,
    json['source'] as String,
    date: _day(json),
  );

  final String source;
  final DateTime? date;

  @override
  OnlineMatches apply(OnlineMatches matches) =>
      matches.decline(entryId, source, date: date);

  @override
  String summary(Library library) =>
      'Decline an online match for ${_title(library)}';

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'source': source,
    if (date case final day?) 'date': dayText(day),
  };
}

/// "Stop suggesting for this album".
class StopSuggesting extends MatchOperation {
  const StopSuggesting(super.entryId, {this.date});

  factory StopSuggesting.fromJson(Map<String, Object?> json) =>
      StopSuggesting(json['entryId'] as String, date: _day(json));

  final DateTime? date;

  @override
  OnlineMatches apply(OnlineMatches matches) =>
      matches.stop(entryId, date: date);

  @override
  String summary(Library library) =>
      'Stop suggesting matches for ${_title(library)}';

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    if (date case final day?) 'date': dayText(day),
  };
}

/// "Suggest again" (Library data › Not suggesting): nothing is declined for
/// the album any more.
class ResumeSuggesting extends MatchOperation {
  const ResumeSuggesting(super.entryId);

  factory ResumeSuggesting.fromJson(Map<String, Object?> json) =>
      ResumeSuggesting(json['entryId'] as String);

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.resume(entryId);

  @override
  String summary(Library library) =>
      'Suggest matches for ${_title(library)} again';
}

/// The background check found the likely match [source] for the album.
class SuggestMatch extends MatchOperation {
  const SuggestMatch(super.entryId, this.source, this.date);

  factory SuggestMatch.fromJson(Map<String, Object?> json) => SuggestMatch(
    json['entryId'] as String,
    json['source'] as String,
    _day(json)!,
  );

  final String source;
  final DateTime date;

  @override
  OnlineMatches apply(OnlineMatches matches) =>
      matches.suggest(entryId, source, date);

  @override
  String summary(Library library) =>
      'Suggest an online match for ${_title(library)}';

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'source': source,
    'date': dayText(date),
  };
}

/// A later look found the suggested match no more.
class UnsuggestMatch extends MatchOperation {
  const UnsuggestMatch(super.entryId);

  factory UnsuggestMatch.fromJson(Map<String, Object?> json) =>
      UnsuggestMatch(json['entryId'] as String);

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.unsuggest(entryId);

  @override
  String summary(Library library) =>
      'Drop the suggested match of ${_title(library)}';
}

/// The entry's link stopped working, a replacement was found for it, or the
/// owner undid what Libri had put in its place.
class NoteBrokenLink extends MatchOperation {
  const NoteBrokenLink(super.entryId, this.row);

  factory NoteBrokenLink.fromJson(Map<String, Object?> json) => NoteBrokenLink(
    json['entryId'] as String,
    BrokenLink.fromJson(json['row'])!,
  );

  final BrokenLink row;

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.breakLink(entryId, row);

  @override
  String summary(Library library) =>
      'Note the broken link of ${_title(library)}';

  @override
  Map<String, Object?> toJson() => {...super.toJson(), 'row': row.toJson()};
}

/// "Keep anyway": the dead link [source] stays, and is not brought up again.
class KeepBrokenLink extends MatchOperation {
  const KeepBrokenLink(super.entryId, this.source);

  factory KeepBrokenLink.fromJson(Map<String, Object?> json) =>
      KeepBrokenLink(json['entryId'] as String, json['source'] as String);

  final String source;

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.keep(entryId, source);

  @override
  String summary(Library library) => 'Keep the link of ${_title(library)}';

  @override
  Map<String, Object?> toJson() => {...super.toJson(), 'source': source};
}

/// The link works again, or is gone from the entry.
class MendLink extends MatchOperation {
  const MendLink(super.entryId);

  factory MendLink.fromJson(Map<String, Object?> json) =>
      MendLink(json['entryId'] as String);

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.mend(entryId);

  @override
  String summary(Library library) =>
      'Clear the link note of ${_title(library)}';
}

/// Libri put another link in the dead one's place.
class NoteRelink extends MatchOperation {
  const NoteRelink(super.entryId, this.row);

  factory NoteRelink.fromJson(Map<String, Object?> json) =>
      NoteRelink(json['entryId'] as String, Relinked.fromJson(json['row'])!);

  final Relinked row;

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.relink(entryId, row);

  @override
  String summary(Library library) => 'Note the new link of ${_title(library)}';

  @override
  Map<String, Object?> toJson() => {...super.toJson(), 'row': row.toJson()};
}

/// The seasons were looked at after a relink that split them in another way.
class SettleSplit extends MatchOperation {
  const SettleSplit(super.entryId);

  factory SettleSplit.fromJson(Map<String, Object?> json) =>
      SettleSplit(json['entryId'] as String);

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.splitSeen(entryId);

  @override
  String summary(Library library) =>
      'Settle the season split of ${_title(library)}';
}

/// The owner looked at the online links (Library data was opened, or the
/// home's toast was closed): the rows of these entries are no news any more.
class MarkLinksSeen extends MatchOperation {
  const MarkLinksSeen(this.entryIds) : super('');

  factory MarkLinksSeen.fromJson(Map<String, Object?> json) =>
      MarkLinksSeen((json['entryIds'] as List<Object?>).cast<String>());

  final List<String> entryIds;

  @override
  OnlineMatches apply(OnlineMatches matches) => matches.markSeen(entryIds);

  @override
  String summary(Library library) => 'Mark online links as seen';

  @override
  Map<String, Object?> toJson() => {'entryIds': entryIds};
}

/// The entry has another link now: what was declined for it and found about
/// its old link is no longer needed.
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
/// takes its rows with it, and an entry whose link changed what was said of
/// the old one (and, once it has a link again, the matches it declined).
/// Goes by the two libraries and not by the operation, so every way to
/// delete, connect or unlink is covered.
List<MatchOperation> tidyAfter(
  OnlineMatches matches,
  Library before,
  Library after,
) {
  final operations = <MatchOperation>[];
  for (final id in matches.entryIds) {
    final was = before.entryById(id);
    if (was == null) continue;
    final now = after.entryById(id);
    if (now == null) {
      operations.add(ForgetMatches(id, title: was.title));
      continue;
    }
    if (was.source == now.source) continue;
    final tidy = now.source == null ? MendLink(id) : ForgetDeclined(id);
    if (tidy.apply(matches) != matches) operations.add(tidy);
  }
  return operations;
}
