import 'package:flutter/foundation.dart';

import '../models/entry.dart';
import '../models/entry_kind.dart';
import '../models/media_type.dart';
import 'lookup_match.dart';
import 'text_clean.dart';

/// What the public thinks of a title (Entry › Details: the line under
/// "Rating"; DESIGN.md 10f): one score from one source, on that source's
/// own scale. Kept on the device, never in `library.json`.
@immutable
class PublicRating {
  const PublicRating({
    required this.score,
    required this.scale,
    required this.source,
    this.detail,
  });

  /// The score on [scale]: 7.0 of 10, 89 of 100, 4.3 of 5.
  final double score;

  /// What the score is out of: 10 (TMDB, AniList), 100 (IGDB, Steam) or 5
  /// (Apple Books, Open Library).
  final int scale;

  /// The name of the source that supplied the score: "TMDB", "Steam".
  final String source;

  /// What the number means where the scale alone does not say: "92%
  /// positive" for Steam. Null for a plain average.
  final String? detail;

  /// "7.0", "4.3"; a score out of 100 is a whole number, "89". Halves round
  /// up, 8.35 to "8.4", which [num.toStringAsFixed] alone does not do.
  String get scoreLabel => scale == 100
      ? '${score.round()}'
      : ((score * 10).round() / 10).toStringAsFixed(1);

  /// "/ 10".
  String get scaleLabel => '/ $scale';

  /// The tooltip: "TMDB", or "Steam, 92% positive".
  String get sourceLabel => detail == null ? source : '$source, $detail';

  /// For a screen reader, which gets no tooltip.
  String get semanticsLabel =>
      'Public rating $scoreLabel out of $scale, $sourceLabel';

  static PublicRating? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final score = json['score'];
    final scale = json['scale'];
    final source = json['source'];
    final detail = json['detail'];
    if (score is! num || scale is! int || source is! String) return null;
    return PublicRating(
      score: score.toDouble(),
      scale: scale,
      source: source,
      detail: detail is String ? detail : null,
    );
  }

  Map<String, Object?> toJson() => {
    'score': score,
    'scale': scale,
    'source': source,
    'detail': ?detail,
  };

  @override
  bool operator ==(Object other) =>
      other is PublicRating &&
      other.score == score &&
      other.scale == scale &&
      other.source == source &&
      other.detail == detail;

  @override
  int get hashCode => Object.hash(score, scale, source, detail);

  @override
  String toString() => 'PublicRating($scoreLabel $scaleLabel, $sourceLabel)';
}

/// What a source is asked a public rating for (`LookupSource.publicRating`):
/// the entry's lookup id when it has one ([source]; for an anime also its
/// TMDB show, [tmdb]), and its title, year and creator, which find it when
/// it has none.
typedef RatingAsk = ({
  MediaType type,
  EntryKind? kind,
  String? source,
  String? tmdb,
  String title,
  int? year,
  String? creator,
});

RatingAsk ratingAskOf(Entry entry) => (
  type: entry.type,
  kind: entry.kind,
  source: entry.source,
  tmdb: entry.tmdb,
  title: entry.title,
  year: entry.released?.year,
  creator: entry.creator,
);

/// Whether a search by title can be trusted to find the very title [ask]
/// names (the desktop's rule, `Ask::is_clear`): only with its year known;
/// for a book its author will do. Without that the same title is a guess,
/// and no public rating is shown.
bool ratingAskIsClear(RatingAsk ask) =>
    ask.year != null ||
    (ask.type == MediaType.books && (ask.creator?.isNotEmpty ?? false));

/// The one of [hits] that is clearly the title [title] of [year], for a
/// rating looked up without a lookup id: showing nothing beats showing
/// another title's score. The only hit of that title from that year, else
/// the only one within a year of it. Null when it is not clear.
LookupMatch? clearMatch(
  List<LookupMatch> hits,
  String title, {
  required int year,
}) {
  final same = [
    for (final hit in hits)
      if (sameTitle(hit.title, title)) hit,
  ];
  for (final slack in const [0, 1]) {
    final near = [
      for (final hit in same)
        if (hit.released?.year case final y? when (y - year).abs() <= slack)
          hit,
    ];
    if (near.length == 1) return near.single;
    if (near.length > 1) return null;
  }
  return null;
}
