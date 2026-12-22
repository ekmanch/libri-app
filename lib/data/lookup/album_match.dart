/// The rule for an album's possible online match (DESIGN.md 10c): Libri
/// suggests one and the owner decides. Everything here is pure; the look is
/// in `album_match_service.dart`. The numbers and the comparisons are the
/// desktop's (`album_match.rs` in `libri-kde`), so both apps suggest the
/// same album: keep them identical.
///
/// A candidate must have the album's title (case, punctuation, accents and
/// edition notes aside), its artist ("Various Artists" being any
/// compilation's) and a year at most one off when both are known, and not
/// be declined ([passesFor]). Those are scored on the track list
/// ([pairTracks]), so a typo still counts, and one is suggested only when it
/// is a clear winner ([suggestMatch]).
library;

import 'dart:math';

import '../models/entry.dart';
import '../models/entry_id.dart' show foldToAscii;
import '../models/released.dart';
import '../models/track.dart';
import 'lookup_match.dart';
import 'text_clean.dart';
import 'track_info.dart';

/// The share of the album's tracks a candidate must have, in percent.
const matchShare = 70.0;

/// How far ahead of the next candidate the best must be, in points.
const matchLead = 15.0;

/// How similar two titles are when they count as one track's
/// (Jaro-Winkler), how much less will do when the artists agree, and how
/// much of the letters must be the same: Jaro-Winkler alone is generous to
/// titles that start alike ("Black Velvet Band", "Black Velvet Boots").
const _similar = 0.9;
const _sameArtistBonus = 0.03;
const _sameLetters = 0.8;

/// An album of an online catalog, as far as it is known.
class AlbumCandidate {
  const AlbumCandidate({
    required this.source,
    required this.title,
    this.artist = '',
    this.released,
    this.count,
    this.coverUrl,
    this.tracks = const [],
  });

  /// A search's hit, before its date and its tracks are known.
  AlbumCandidate.of(LookupMatch found, {this.count})
    : source = found.source,
      title = found.title,
      artist = found.creator ?? '',
      released = found.released,
      coverUrl = found.cacheCoverUrl,
      tracks = const [];

  /// Its lookup id, which Connect stores as the album's `source`.
  final String source;
  final String title;
  final String artist;
  final Released? released;

  /// How many tracks the catalog says it has.
  final int? count;

  /// Its cover as the image cache keeps it.
  final String? coverUrl;
  final List<TrackInfo> tracks;

  int? get year => released?.year;

  /// How many tracks it has, when known.
  int? get trackCount => tracks.isEmpty ? count : tracks.length;

  AlbumCandidate copyWith({Released? released, List<TrackInfo>? tracks}) =>
      AlbumCandidate(
        source: source,
        title: title,
        artist: artist,
        released: released ?? this.released,
        count: count,
        coverUrl: coverUrl,
        tracks: tracks ?? this.tracks,
      );

  Map<String, Object?> toJson() => {
    'source': source,
    'title': title,
    'artist': artist,
    'released': ?released?.toString(),
    'count': ?count,
    'cover': ?coverUrl,
    'tracks': [for (final track in tracks) track.toJson()],
  };

  static AlbumCandidate? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final source = json['source'];
    final title = json['title'];
    if (source is! String || title is! String) return null;
    final released = json['released'];
    return AlbumCandidate(
      source: source,
      title: title,
      artist: json['artist'] as String? ?? '',
      released: released is String ? Released.tryParse(released) : null,
      count: (json['count'] as num?)?.toInt(),
      coverUrl: json['cover'] as String?,
      tracks: [
        for (final item in json['tracks'] as List<Object?>? ?? const [])
          ?TrackInfo.fromJson(item),
      ],
    );
  }
}

/// "1999 · 16 tracks": what is known of the two.
String yearAndTracks(int? year, int? tracks) => [
  if (year != null) '$year',
  if (tracks != null && tracks > 0) countOf(tracks, 'track'),
].join(' · ');

/// "1 track", "16 tracks".
String countOf(int count, String what) =>
    '$count $what${count == 1 ? '' : 's'}';

/// "14 of 16 tracks match", as the card and the Review screen say it. An
/// album without tracks was matched by its title and artist alone.
String matchEvidence(Entry album, int matched) {
  final own = album.tracks?.length ?? 0;
  if (own == 0) return 'Title and artist match';
  final rated = album.hasOwnTracks ? '' : 'rated ';
  return own == 1
      ? '$matched of 1 ${rated}track matches'
      : '$matched of $own ${rated}tracks match';
}

// The rule.

/// A title's words as they are compared: lowercase without accents,
/// apostrophes and punctuation, edition notes left out.
List<String> _words(String title) {
  List<String> of(String title) =>
      titleWords(foldToAscii(title.replaceAll('&', ' and ')));
  final words = of(looseTitle(title));
  // A title that is nothing but a note ("(Live)") keeps it.
  return words.isEmpty ? of(title) : words;
}

/// Whether two titles are the same words, edition notes aside.
bool sameWords(String a, String b) {
  final key = _words(a).join();
  return key.isNotEmpty && key == _words(b).join();
}

/// Whether the name stands for a compilation's many artists.
bool isVariousArtists(String artist) => const {
  'various artists',
  'various',
  'va',
}.contains(_words(artist).join(' '));

/// Whether two artists are the same, or both stand for many.
bool sameArtist(String a, String b) =>
    (isVariousArtists(a) && isVariousArtists(b)) || sameWords(a, b);

/// Whether the candidate may be the album at all, its tracks aside: title,
/// artist, year and not declined.
bool passesFor(
  Entry album,
  AlbumCandidate candidate, {
  Iterable<String> declined = const [],
}) {
  final artist = album.creator?.trim() ?? '';
  final (own, theirs) = (album.year, candidate.year);
  return !declined.contains(candidate.source) &&
      sameWords(album.title, candidate.title) &&
      (artist.isEmpty || sameArtist(artist, candidate.artist)) &&
      (own == null || theirs == null || (own - theirs).abs() <= 1);
}

/// The candidate to suggest for the album: the clear winner of those that
/// pass, or null. With tracks to compare, the best must have
/// [matchShare] percent of them and be [matchLead] points ahead of the
/// next; without any, only a candidate that is alone is suggested.
AlbumCandidate? suggestMatch(
  Entry album,
  List<AlbumCandidate> candidates, {
  Iterable<String> declined = const [],
}) {
  final passing = [
    for (final candidate in candidates)
      if (passesFor(album, candidate, declined: declined)) candidate,
  ];
  if (album.tracks?.isEmpty ?? true) {
    // Nothing to compare: a title alone, without an artist, is no reason
    // to ask.
    final named = album.creator?.trim().isNotEmpty ?? false;
    return named && passing.length == 1 ? passing.single : null;
  }
  ({double share, double score, AlbumCandidate candidate})? best;
  var next = 0.0;
  for (final candidate in passing) {
    final (:share, :score) = _scoreOf(album, candidate);
    if (best == null || score > best.score) {
      next = best?.score ?? next;
      best = (share: share, score: score, candidate: candidate);
    } else {
      next = max(next, score);
    }
  }
  if (best == null) return null;
  // One candidate is as clear as it gets.
  final clear = passing.length == 1 || best.score - next >= matchLead;
  return best.share >= matchShare && clear ? best.candidate : null;
}

/// How much of the album's list the candidate has, and its score, both in
/// percent: the share counts the album's own tracks, the score the longer
/// of the two lists, so an edition with bonus tracks scores under the right
/// one. A list of rated tracks alone says nothing of the album's length, so
/// there the two are the same.
({double share, double score}) _scoreOf(Entry album, AlbumCandidate candidate) {
  final own = album.tracks?.length ?? 0;
  final matched = matchedTracks(album, candidate);
  final longer = album.hasOwnTracks ? max(own, candidate.trackCount ?? 0) : own;
  return (
    share: 100 * matched / max(own, 1),
    score: 100 * matched / max(longer, 1),
  );
}

/// How many of the album's tracks the candidate has.
int matchedTracks(Entry album, AlbumCandidate candidate) =>
    pairWith(album, candidate).nonNulls.length;

/// For each of the album's tracks, its place in the candidate's list.
List<int?> pairWith(Entry album, AlbumCandidate candidate) {
  // The album's tracks carry no artist of their own: they are the album's,
  // except on a compilation.
  final creator = album.creator?.trim() ?? '';
  final artist = creator.isEmpty || isVariousArtists(creator) ? null : creator;
  return pairTracks(
    [
      for (final track in album.tracks ?? const <Track>[])
        (title: track.title, artist: artist),
    ],
    [
      for (final track in candidate.tracks)
        (title: track.title, artist: track.artist),
    ],
  );
}

/// A track as it is compared.
typedef ListedTrack = ({String title, String? artist});

/// For each track of [own] the place of the same track in [theirs], each
/// used once: the most similar titles first, and of equals the nearest
/// place in the list.
List<int?> pairTracks(List<ListedTrack> own, List<ListedTrack> theirs) {
  List<_Read> read(List<ListedTrack> tracks) => [
    for (final track in tracks)
      (
        words: _words(track.title),
        artist: track.artist == null ? null : _words(track.artist!).join(),
      ),
  ];
  final (left, right) = (read(own), read(theirs));
  final pairs = <({double similar, int own, int their})>[];
  for (final (i, a) in left.indexed) {
    for (final (j, b) in right.indexed) {
      final agree = a.artist != null && a.artist == b.artist;
      final similar =
          _similarity(a.words, b.words) + (agree ? _sameArtistBonus : 0);
      if (similar >= _similar) pairs.add((similar: similar, own: i, their: j));
    }
  }
  pairs.sort((a, b) {
    final bySimilar = b.similar.compareTo(a.similar);
    if (bySimilar != 0) return bySimilar;
    final byPlace = (a.own - a.their).abs().compareTo((b.own - b.their).abs());
    if (byPlace != 0) return byPlace;
    return a.own != b.own ? a.own - b.own : a.their - b.their;
  });
  final found = List<int?>.filled(own.length, null);
  final used = <int>{};
  for (final pair in pairs) {
    if (found[pair.own] == null && used.add(pair.their)) {
      found[pair.own] = pair.their;
    }
  }
  return found;
}

typedef _Read = ({List<String> words, String? artist});

final _digit = RegExp('[0-9]');

/// How similar two titles are, 0 to 1. Different numbers make different
/// tracks however alike the rest is ("Part 1", "Part 2").
double _similarity(List<String> aWords, List<String> bWords) {
  if (aWords.isEmpty || bWords.isEmpty) return 0;
  if (aWords.join() == bWords.join()) return 1;
  String numbers(List<String> words) => words.where(_digit.hasMatch).join(' ');
  if (numbers(aWords) != numbers(bWords)) return 0;
  final a = aWords.join(' ').runes.toList();
  final b = bWords.join(' ').runes.toList();
  final longest = max(a.length, b.length);
  // The lengths alone rule most pairs out.
  if (min(a.length, b.length) < _sameLetters * longest) return 0;
  final similar = _jaroWinkler(a, b);
  if (similar < _similar - _sameArtistBonus) return 0;
  return 1 - _edits(a, b) / longest < _sameLetters ? 0 : similar;
}

/// The Jaro-Winkler similarity: letters in common near their place, those
/// out of order counting half, and a lead for up to four equal letters at
/// the start.
double _jaroWinkler(List<int> a, List<int> b) {
  final reach = max(max(a.length, b.length) ~/ 2 - 1, 0);
  final used = List.filled(b.length, false);
  final common = <int>[];
  for (final (i, letter) in a.indexed) {
    final end = min(i + reach + 1, b.length);
    for (var j = max(i - reach, 0); j < end; j++) {
      if (used[j] || b[j] != letter) continue;
      used[j] = true;
      common.add(letter);
      break;
    }
  }
  if (common.isEmpty) return 0;
  final theirs = [
    for (final (j, letter) in b.indexed)
      if (used[j]) letter,
  ];
  var moved = 0;
  for (final (i, letter) in common.indexed) {
    if (theirs[i] != letter) moved++;
  }
  final m = common.length;
  final jaro = (m / a.length + m / b.length + (m - moved / 2) / m) / 3;
  var lead = 0;
  while (lead < 4 && lead < a.length && lead < b.length && a[lead] == b[lead]) {
    lead++;
  }
  return jaro + lead * 0.1 * (1 - jaro);
}

/// The edit distance: letters added, left out or changed.
int _edits(List<int> a, List<int> b) {
  final row = List.generate(b.length + 1, (j) => j);
  for (final (i, x) in a.indexed) {
    var corner = row[0];
    row[0] = i + 1;
    for (final (j, y) in b.indexed) {
      final change = corner + (x == y ? 0 : 1);
      corner = row[j + 1];
      row[j + 1] = min(change, min(row[j], corner) + 1);
    }
  }
  return row[b.length];
}

// What the Review screen shows.

/// Whether two titles read the same: case and the kind of apostrophe or
/// dash aside.
bool sameText(String a, String b) {
  String plain(String text) => text
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[’‘`]'), "'")
      .replaceAll(RegExp('[–—]'), '-');
  return plain(a) == plain(b);
}

/// The album's tracks once the match's list takes the place of its own:
/// [tracks] are the rated ones as a linked album stores them, each under the
/// match's title and id; [lost] the titles of rated tracks the match does
/// not have.
typedef MovedRatings = ({List<Track> tracks, List<String> lost});

/// Moves the album's ratings to the match's tracks. A rating without a
/// counterpart is lost with a list made by hand; on an album that stores
/// rated tracks alone it stays as it is, since nothing replaces it.
MovedRatings moveRatings(Entry album, AlbumCandidate candidate) {
  final tracks = <Track>[];
  final lost = <String>[];
  final pairs = pairWith(album, candidate);
  for (final (i, track) in (album.tracks ?? const <Track>[]).indexed) {
    if (track.rating == null) continue;
    if (pairs[i] case final place?) {
      final their = candidate.tracks[place];
      tracks.add(Track(title: their.title, id: their.id, rating: track.rating));
    } else if (album.hasOwnTracks) {
      lost.add(track.title);
    } else {
      tracks.add(track);
    }
  }
  return (tracks: tracks, lost: lost);
}

/// "1 rating can't be moved: Molly Malone"; null when every rating moves.
String? lostRatingsLine(List<String> lost) => lost.isEmpty
    ? null
    : '${countOf(lost.length, 'rating')} can’t be moved: ${lost.join(', ')}';
