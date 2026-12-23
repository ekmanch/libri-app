import 'package:flutter/foundation.dart';

import '../models/platform_names.dart';
import '../models/released.dart';
import 'lookup_match.dart';
import 'platform_release.dart';

/// How far along a title is, as its provider says.
enum Stage {
  /// Out, or a show on the air.
  released,

  /// Being made: filming or done filming, or for a game announced with its
  /// release still to be decided.
  production,

  /// Planned or rumored, or nothing more than a record of it.
  planned,
  canceled,
}

/// How a title was found: the work of someone followed, or named after a
/// followed series, in another type.
enum Via { person, name }

/// What a provider says of a title that its lists give no date for, and
/// which of those titles Discover lists (DESIGN.md 10c; owner's decision,
/// 2026-12-23): a missing date alone says neither that something is out nor
/// that it is on its way. Listed are what is in production, by someone
/// followed or in a followed series, a followed series' next part even while
/// it is only planned or rumored, and a game without a date for the owner's
/// platform. Anything else planned or rumored stays out, and so does
/// everything canceled. The desktop has the same rules
/// (`src/lookup/announced.rs`); both run `coming_titles.json`.
@immutable
class Announced {
  const Announced({required this.stage, this.released, this.listed = true});

  /// A game found by a search or a company's list, for someone who plays on
  /// [platform]. One dated on another platform is still to come on this one,
  /// unless it was canceled.
  factory Announced.ofGame(LookupMatch game, String? platform) {
    final wanted = platform == null
        ? null
        : normalizePlatform(platform).toLowerCase();
    final onPlatform = game.platforms.any(
      (p) => normalizePlatform(p).toLowerCase() == wanted,
    );
    final there = wanted == null || !onPlatform
        ? null
        : releaseOn(game.platformReleases, [platform!]);
    return Announced(
      stage: switch (game.stage) {
        Stage.canceled => Stage.canceled,
        _ when game.released != null => Stage.production,
        final stage => stage ?? Stage.planned,
      },
      // Dated by the platform when the game is listed for it, with no date
      // while it has none there; else by its first release anywhere.
      released: there != null && there.listed ? there.released : game.released,
      listed: wanted == null || game.platforms.isEmpty || onPlatform,
    );
  }

  final Stage stage;
  final Released? released;

  /// For a game: listed for the owner's platform, or for none yet. Always
  /// true for the other types.
  final bool listed;

  /// Whether Discover lists the title without a date: [game] for a game,
  /// which has a stage of its own on every platform.
  bool isListed(Via via, {required bool game}) =>
      listed && stage == Stage.production && (via == Via.person || game);

  /// Which of a followed series' parts without a date Discover lists, in the
  /// series' order (null for one its provider does not know): those in
  /// production, and when nothing of the series is [coming] otherwise, the
  /// first one planned or rumored, which is then its next part.
  static List<bool> undatedParts(bool coming, List<Announced?> parts) {
    bool isAt(Announced? part, Stage stage) =>
        part != null && part.listed && part.stage == stage;
    var next = !coming && !parts.any((p) => isAt(p, Stage.production));
    return [
      for (final part in parts)
        if (isAt(part, Stage.production))
          true
        else if (next && isAt(part, Stage.planned))
          !(next = false)
        else
          false,
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is Announced &&
      other.stage == stage &&
      other.released == released &&
      other.listed == listed;

  @override
  int get hashCode => Object.hash(stage, released, listed);

  @override
  String toString() => 'Announced(${stage.name}, $released, listed: $listed)';
}
