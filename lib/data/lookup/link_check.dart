/// The background check of the online links, for every type (DESIGN.md
/// 10c): does the record behind an entry's `source` still exist, and what
/// stands in for one that does not. The rules and their numbers are the
/// desktop's (`link_check/mod.rs` in `libri-kde`), since both apps write
/// what they find to one `matches.json`: keep them identical.
///
/// - Only a clear "not found" of the source counts against a link
///   (`link_record.dart`): never a timeout, a rate limit or a server error.
///   It is broken after three of them, on checks at least two days apart
///   ([countMiss], [isDead]); one good answer starts over.
/// - A record the source says was merged into another is followed at once.
/// - A dead link is replaced without asking only when exactly one record is
///   near-identical: for an album [nearIdentical], for a movie or a show the
///   same IMDb ID, for an anime the same MyAnimeList id (which is how
///   AniList's merged records are told). Books, songs and games have no such
///   rule: IGDB knows no IMDb IDs. Everything else is a broken link, with a
///   possible replacement when there is one.
/// - A link that was flagged before, or that the owner keeps, is never
///   replaced without asking.
/// - A show keeps its seasons; when the new record splits them in another
///   way ([splitDiffers]) the owner is asked to look.
///
/// Everything here asks and concludes; nothing is written
/// (`link_checker.dart` does that).
library;

import '../models/day.dart';
import '../models/entry.dart';
import '../models/entry_kind.dart';
import '../models/link_snapshot.dart';
import '../models/media_type.dart';
import '../models/online_matches.dart';
import '../models/season.dart';
import 'album_match.dart';
import 'link_compare.dart';
import 'link_record.dart';
import 'lookup_failure.dart';
import 'lookup_match.dart';
import 'lookup_service.dart';
import 'music_lookup.dart';
import 'text_clean.dart';

/// How many clear "not found"s break a link, the least days between two that
/// count, and between the first and the last.
const _misses = 3;
const missesApart = 2;
const _missesSpan = 3;

/// Two lengths this many seconds apart are the same track's.
const _nearLength = 3;

/// The most albums whose tracks one look for a replacement asks for.
const _mostAsked = 8;

/// The share of a dead album's tracks a possible replacement must have.
const _possible = 0.5;

/// How many rows unseen, or how old the oldest, before the home mentions
/// them, and how many days between two mentions.
const _many = 10;
const _old = 60;
const _aMonth = 30;

// The rules.

/// [days] with a clear "not found" on [today] counted; as they are when the
/// last one is too recent to count again. Of more than three the first and
/// the last two are kept.
List<DateTime> countMiss(List<DateTime> days, DateTime today) {
  if (days.isNotEmpty && daysBetween(days.last, today) < missesApart) {
    return days;
  }
  final counted = [...days, today];
  if (counted.length > _misses) counted.removeAt(1);
  return counted;
}

/// Whether the days a link was not found on make it a broken one.
bool isDead(List<DateTime> days) =>
    days.length >= _misses && daysBetween(days.first, days.last) >= _missesSpan;

/// Whether the album [their] is the dead one under another id: the same
/// artist and title, as many tracks, all of them but one at most the same
/// title and length. The year may differ, since a reissue is dated anew.
bool nearIdentical(LinkSnapshot last, LinkSnapshot their) {
  final (a, b) = (last.creator, their.creator);
  final count = last.tracks.length;
  if (a == null ||
      b == null ||
      !sameText(a, b) ||
      !sameText(last.title, their.title) ||
      count == 0 ||
      count != their.tracks.length) {
    return false;
  }
  var same = 0;
  for (final (i, place) in fitTracks(
    last.tracks,
    their.tracks,
  ).places.indexed) {
    if (place == null) continue;
    final own = secondsOf(last.tracks[i].length);
    final theirs = secondsOf(their.tracks[place].length);
    if (own != null && theirs != null && (own - theirs).abs() <= _nearLength) {
      same++;
    }
  }
  // Of one or two tracks none may be another.
  return same + (count > 2 ? 1 : 0) >= count;
}

/// Whether the seasons [theirs] are another split than the entry's [own]:
/// one of the entry's is missing there or starts at another time. Seasons
/// only the new record has are the season check's business.
bool splitDiffers(List<Season> own, List<Season> theirs) {
  int? month(Season season) => switch (season.released) {
    final released? when released.month != null =>
      released.year * 12 + released.month!,
    _ => null,
  };
  for (final season in own) {
    if (season.season <= 0) continue;
    final same = theirs.where((s) => s.season == season.season).firstOrNull;
    if (same == null) return true;
    final (a, b) = (month(season), month(same));
    if (a != null && b != null && (a - b).abs() > 1) return true;
  }
  return false;
}

/// Whether the home mentions the rows not seen yet, each with the day it was
/// written; [last] is when it last did.
bool mentionsLinks(
  List<(String, DateTime)> unseen,
  DateTime? last,
  DateTime today,
) =>
    (last == null || daysBetween(last, today) >= _aMonth) &&
    (unseen.length >= _many ||
        unseen.any((row) => daysBetween(row.$2, today) > _old));

// One check.

/// How a dead link of the entry is to be treated.
enum LinkStanding {
  /// The owner confirmed the link: it may be replaced without asking.
  confirmed,

  /// Libri put it there and the owner has not seen that yet: ask.
  unseen,

  /// Under Broken links already, without a possible replacement.
  broken,

  /// The same, with one.
  brokenWithReplacement,

  /// "Keep anyway".
  kept;

  static LinkStanding of(Entry entry, OnlineMatches matches) {
    if (matches.isKept(entry)) return kept;
    if (matches.brokenOf(entry) case final row?) {
      return row.replacement == null ? broken : brokenWithReplacement;
    }
    final relinked = matches.relinkedOf(entry);
    return relinked != null && !relinked.seen ? unseen : confirmed;
  }
}

/// What a check goes by.
class LinkAsk {
  const LinkAsk({
    required this.entry,
    required this.today,
    this.last,
    this.tracks = const [],
    this.misses = const [],
    this.standing = LinkStanding.confirmed,
  });

  final Entry entry;

  /// What the link showed when this phone last read it.
  final LinkSnapshot? last;

  /// The album's track list as the phone has it, for a link never read.
  final List<SeenTrack> tracks;

  /// The days the link was not found on so far.
  final List<DateTime> misses;
  final LinkStanding standing;
  final DateTime today;
}

/// What a check found.
sealed class LinkOutcome {
  const LinkOutcome();
}

/// The link works; what it shows.
class LinkWorks extends LinkOutcome {
  const LinkWorks(this.snapshot);

  final LinkSnapshot snapshot;
}

/// Not found, and nothing to do about it (yet).
class LinkMissing extends LinkOutcome {
  const LinkMissing(this.misses);

  final List<DateTime> misses;
}

/// The link is dead and the record [to] takes its place.
class LinkReplaced extends LinkOutcome {
  const LinkReplaced({
    required this.last,
    required this.to,
    required this.reason,
    required this.split,
  });

  final LinkSnapshot last;
  final LinkSnapshot to;
  final RelinkReason reason;
  final bool split;
}

/// The link is dead: the owner decides.
class LinkBroken extends LinkOutcome {
  const LinkBroken({
    required this.notFound,
    required this.last,
    this.replacement,
  });

  final List<DateTime> notFound;
  final LinkSnapshot last;
  final LinkSnapshot? replacement;
}

/// Checks the entry's link. A failure ([LookupException]) is no verdict:
/// nothing is concluded, and it is asked again another time.
Future<LinkOutcome> lookAtLink(LookupService lookups, LinkAsk ask) async {
  final entry = ask.entry;
  final source = entry.source ?? '';
  final last = ask.last?.source == source
      ? ask.last!
      : LinkSnapshot.ofEntry(entry, tracks: ask.tracks);
  switch (await checkLink(lookups, source, entry)) {
    case LinkAlive(:final snapshot):
      return LinkWorks(snapshot.readOn(ask.today));
    case LinkMoved(:final to):
      if (ask.standing == LinkStanding.kept ||
          ask.standing == LinkStanding.broken ||
          ask.standing == LinkStanding.brokenWithReplacement) {
        return LinkMissing(ask.misses);
      }
      if (await checkLink(lookups, to, entry) case LinkAlive(:final snapshot)) {
        return LinkReplaced(
          last: last,
          to: snapshot.readOn(ask.today),
          reason: RelinkReason.merged,
          split: await _anotherSplit(lookups, snapshot.source, entry),
        );
      }
    case LinkGone():
      break;
  }
  var misses = ask.misses;
  switch (ask.standing) {
    case LinkStanding.kept || LinkStanding.brokenWithReplacement:
      return const LinkMissing([]);
    case LinkStanding.broken:
      break;
    case LinkStanding.confirmed || LinkStanding.unseen:
      misses = countMiss(misses, ask.today);
      if (!isDead(misses)) return LinkMissing(misses);
  }
  try {
    final found = await _replacement(lookups, entry, last);
    final reason = found?.reason;
    if (found != null &&
        reason != null &&
        ask.standing == LinkStanding.confirmed) {
      return LinkReplaced(
        last: last,
        to: found.record.readOn(ask.today),
        reason: reason,
        split: await _anotherSplit(lookups, found.record.source, entry),
      );
    }
    return LinkBroken(
      notFound: misses,
      last: last,
      replacement: found?.record.readOn(ask.today),
    );
  } on LookupException {
    // Without an answer about a replacement the day still counts; the next
    // check looks again.
    return LinkMissing(misses);
  }
}

/// Whether the record [to] splits the entry's seasons in another way.
Future<bool> _anotherSplit(
  LookupService lookups,
  String to,
  Entry entry,
) async {
  final own = entry.seasons ?? const [];
  if (!entry.usesSeasons || own.isEmpty || entry.seasonsByHand) return false;
  final theirs = await seasonsIn(lookups, to, entry);
  return theirs == null || splitDiffers(own, theirs);
}

/// A record that may stand in for a dead link, and, when it is that record
/// beyond doubt, why it has another id.
typedef _Replacement = ({LinkSnapshot record, RelinkReason? reason});

Future<_Replacement?> _replacement(
  LookupService lookups,
  Entry entry,
  LinkSnapshot last,
) async {
  if (entry.type == MediaType.music) {
    return entry.kind == EntryKind.song
        ? _song(lookups, last)
        : _album(lookups, last);
  }
  final known = switch (entry.type) {
    MediaType.movies ||
    MediaType.shows => last.imdb == null ? null : 'imdb:${last.imdb}',
    MediaType.anime => last.mal == null ? null : 'mal:${last.mal}',
    _ => null,
  };
  final issuer = lookups.sourceOf(last.source);
  if (known != null && issuer != null) {
    final answer = await issuer.rawBy(known);
    final ids = [
      for (final id in externalIds(answer, entry.type))
        if (id != last.source) id,
    ];
    if (ids.length == 1) {
      if (await checkLink(lookups, ids.single, entry) case LinkAlive(
        :final snapshot,
      )) {
        final same =
            sameImdb(last, snapshot) ||
            (last.mal != null && last.mal == snapshot.mal);
        return (record: snapshot, reason: same ? RelinkReason.merged : null);
      }
    }
  }
  for (final asked in lookups.sourcesFor(entry.type)) {
    final found = await asked.match(
      last.title,
      type: entry.type,
      year: last.released?.year,
      creator: last.creator,
    );
    if (found == null || found.source == last.source) continue;
    if (await checkLink(lookups, found.source, entry) case LinkAlive(
      :final snapshot,
    )) {
      return (record: snapshot, reason: null);
    }
  }
  return null;
}

Future<_Replacement?> _album(LookupService lookups, LinkSnapshot last) async {
  final catalog = lookups.standardMusic;
  if (catalog == null) return null;
  final artist = last.creator?.trim() ?? '';
  final titled = await catalog.albumsTitled(
    looseTitle(last.title),
    artist: artist.isEmpty || isVariousArtists(artist) ? null : artist,
  );
  final candidates = <AlbumCandidate>[];
  final seen = {last.source};
  for (final (album: hit, :tracks) in titled) {
    final candidate = AlbumCandidate.of(hit, count: tracks);
    if (sameWords(candidate.title, last.title) &&
        (last.creator == null || sameArtist(artist, candidate.artist)) &&
        seen.add(candidate.source)) {
      candidates.add(candidate);
    }
  }
  final count = last.tracks.length;
  // The nearest count first, the unknown ones last, in the catalog's order.
  int far(AlbumCandidate c) =>
      c.count == null ? 1 << 30 : (count - c.count!).abs();
  final nearest = candidates.indexed.toList()
    ..sort((a, b) {
      final by = far(a.$2).compareTo(far(b.$2));
      return by != 0 ? by : a.$1 - b.$1;
    });
  final read = <LinkSnapshot>[];
  for (final (_, candidate) in nearest.take(_mostAsked)) {
    final asked = lookups.sourceOf(candidate.source);
    if (asked == null) continue;
    if (await askRecord(asked, candidate.source) case LinkAlive(
      :final snapshot,
    )) {
      read.add(snapshot);
    }
  }
  final identical = [
    for (final album in read)
      if (nearIdentical(last, album)) album,
  ];
  if (identical.isNotEmpty) {
    return (
      record: identical.first,
      reason: identical.length == 1 ? RelinkReason.reissued : null,
    );
  }
  if (count == 0) {
    return read.isEmpty ? null : (record: read.first, reason: null);
  }
  // Of equals the last, as the desktop picks.
  ({int matched, int off, LinkSnapshot album})? best;
  for (final album in read) {
    final matched = fitTracks(last.tracks, album.tracks).matched;
    final off = (count - album.tracks.length).abs();
    if (best == null ||
        matched > best.matched ||
        (matched == best.matched && off <= best.off)) {
      best = (matched: matched, off: off, album: album);
    }
  }
  return best == null || best.matched < _possible * count
      ? null
      : (record: best.album, reason: null);
}

/// The song under another id: the same title by the same artist, of the
/// same album first.
Future<_Replacement?> _song(LookupService lookups, LinkSnapshot last) async {
  final catalog = lookups.standardMusic;
  if (catalog == null) return null;
  final artist = last.creator ?? '';
  final page = await catalog.musicPage(
    MusicRequest(
      list: MusicSearch('$artist ${last.title}'.trim()),
      scope: MusicScope.songs,
    ),
  );
  final hits = [
    for (final found in page.matches)
      if (found.source != last.source &&
          sameText(found.title, last.title) &&
          sameArtist(artist, found.creator ?? ''))
        found,
  ];
  bool sameAlbum(LookupMatch found) =>
      found.album != null &&
      last.album != null &&
      sameText(found.album!, last.album!);
  final hit = hits.where(sameAlbum).firstOrNull ?? hits.firstOrNull;
  final asked = hit == null ? null : lookups.sourceOf(hit.source);
  if (hit == null || asked == null) return null;
  return switch (await askRecord(asked, hit.source)) {
    LinkAlive(:final snapshot) => (record: snapshot, reason: null),
    _ => null,
  };
}

/// The album of a suggestion another device found, read by its id; null when
/// the catalog no longer has it. Throws [LookupException].
Future<AlbumCandidate?> suggestedAlbum(
  LookupService lookups,
  String source,
) async {
  final asked = lookups.sourceOf(source);
  if (asked == null) return null;
  return switch (await askRecord(asked, source)) {
    LinkAlive(:final snapshot) => candidateOf(snapshot),
    _ => null,
  };
}
