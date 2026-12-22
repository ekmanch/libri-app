import 'package:flutter/foundation.dart';

import '../models/released.dart';
import 'lookup_match.dart';
import 'text_clean.dart';

/// Songs as New entry › Music lists them (DESIGN.md 10c, "Song search"): one
/// row per song and artist with its releases behind it, the rows ranked by
/// the words typed, an artist's songs in sections. All of it reads the
/// matches a music catalog gave and asks nothing, so it is the same for the
/// standard and the extended results.

/// Words that make a note another recording, not a remaster of the same one:
/// "Dreams (Live; 2004 Remaster)" stays a song of its own.
const _otherTake = {
  'live',
  'remix',
  'remixed',
  'mix',
  'demo',
  'acoustic',
  'instrumental',
  'session',
  'sessions',
  'outtake',
  'outtakes',
  'alternate',
  'edit',
  'karaoke',
  'cover',
  'unplugged',
};

bool _isRemasterNote(String note) {
  final words = titleWords(note);
  return words.any((w) => w.startsWith('remaster')) &&
      !words.any(_otherTake.contains);
}

/// A song's title without its remaster note: "Dreams (2004 Remaster)",
/// "Dreams - Remastered" and "Dreams [Remastered 2011]" are "Dreams". Any
/// other note stays: "Dreams (Live)" is another song.
String songTitle(String title) {
  var rest = title.trim();
  while (true) {
    final int at;
    if (rest.endsWith(')') || rest.endsWith(']')) {
      at = rest.lastIndexOf(rest.endsWith(')') ? '(' : '[');
    } else {
      at = rest.lastIndexOf(' - ');
    }
    if (at <= 0 || !_isRemasterNote(rest.substring(at))) return rest;
    final shorter = rest.substring(0, at).trimRight();
    if (shorter.isEmpty) return rest;
    rest = shorter;
  }
}

final _guestNote = RegExp(
  r'\s*[\(\[]\s*(feat|ft|featuring)\b[^\)\]]*[\)\]]',
  caseSensitive: false,
);
final _guests = RegExp(
  r'\s+[\(\[]?(feat|ft|featuring)\b.*$',
  caseSensitive: false,
);

/// The artist a song is filed under: "Ben Howard" of "Ben Howard feat.
/// Someone".
String mainArtist(String creator) {
  final main = creator.replaceFirst(_guests, '').trim();
  return main.isEmpty ? creator.trim() : main;
}

const _accents = {
  'a': 'àáâãäåāăą',
  'c': 'çćč',
  'd': 'ďđ',
  'e': 'èéêëēėęě',
  'g': 'ğģ',
  'i': 'ìíîïīį',
  'l': 'łľ',
  'n': 'ñńňņ',
  'o': 'òóôõöøōő',
  'r': 'řŕ',
  's': 'śšşș',
  't': 'ťţț',
  'u': 'ùúûüūůűų',
  'y': 'ýÿ',
  'z': 'źżž',
};
final _plainLetter = {
  for (final MapEntry(:key, :value) in _accents.entries)
    for (final letter in value.split('')) letter: key,
};

/// [text] in lower case without accents, so "skeleta" finds "Skeletá".
String _folded(String text) =>
    text.toLowerCase().split('').map((c) => _plainLetter[c] ?? c).join();

/// The words a search is scored by: "The Hills" and "hills" are one.
List<String> _words(String? text) => titleWords(_folded(text ?? ''));

/// The words of a song's title that tell it from another: no remaster note
/// and no guests ("Starboy (feat. Daft Punk)" on the album is "Starboy" on
/// the single).
List<String> _songWords(LookupMatch match) {
  final title = songTitle(match.title);
  final alone = title.replaceAll(_guestNote, '').trim();
  return _words(alone.isEmpty ? title : alone);
}

/// What the releases of one song share: the title without its notes on
/// remasters and guests, and the main artist, case, punctuation, accents and
/// a leading "The" aside.
String songKey(LookupMatch match) =>
    '${_songWords(match).join()}|'
    '${_words(mainArtist(match.creator ?? '')).join()}';

/// The sections of an artist's songs, in their order.
enum SongSection {
  albums('Albums'),
  singles('Singles and EPs'),
  others('Compilations and Live');

  const SongSection(this.label);

  final String label;
}

/// What kind of release a song is on, as far as its record and the names
/// tell. [badge] tags a version that is not the original (a plain album has
/// none); [_rank] is how far from the original it is likely to be: a studio
/// album before a single or an EP, before the rest.
enum ReleaseKind {
  album(null, 0, SongSection.albums),
  single('Single', 1, SongSection.singles),
  compilation('Compilation', 2, SongSection.others),
  deluxe('Deluxe', 2, SongSection.albums),
  live('Live', 2, SongSection.others);

  const ReleaseKind(this.badge, this._rank, this.section);

  final String? badge;
  final int _rank;
  final SongSection section;
}

final _liveAlbum = RegExp(
  r'[\(\[][^\)\]]*\blive\b[^\)\]]*[\)\]]|\s[-–:]\s+live\b|^live$|'
  r'\blive\s+(at|in|from|on|sessions?|album|\d)|(?<!\blong)\s+live$|'
  r'\bunplugged\b|\bin concert\b',
  caseSensitive: false,
);
final _liveNote = RegExp(r'([\(\[]|\s-\s).*\blive\b', caseSensitive: false);
final _compilationAlbum = RegExp(
  r'\bbest of\b|\bvery best\b|\bhits\b|\bessentials?\b|\bcollection\b|'
  r'\banthology\b|\bhighlights\b|\bsingles\b|\bretrospective\b|'
  r'\bdefinitive\b',
  caseSensitive: false,
);
final _deluxeAlbum = RegExp(
  r'\bdeluxe\b|\bexpanded\b|\banniversary\b|\bbonus\b|'
  r"\b(special|legacy|collector['’]?s['’]?) edition\b",
  caseSensitive: false,
);

/// The kind of release a record is: live by its name or by the [song]'s own
/// note, a compilation by the [recordType] or the name ("Greatest Hits",
/// "The Highlights"), a deluxe edition by the name, else what the record
/// type says. No catalog tells all of these, so the names do.
ReleaseKind releaseKindOf(String? album, String? recordType, {String? song}) {
  final name = (album ?? '').trim();
  if (_liveAlbum.hasMatch(name) || (song != null && _liveNote.hasMatch(song))) {
    return ReleaseKind.live;
  }
  if (recordType == 'compile' || _compilationAlbum.hasMatch(name)) {
    return ReleaseKind.compilation;
  }
  if (_deluxeAlbum.hasMatch(name)) return ReleaseKind.deluxe;
  return recordType == 'single' || recordType == 'ep'
      ? ReleaseKind.single
      : ReleaseKind.album;
}

/// The kind of release a song match is on.
ReleaseKind releaseKind(LookupMatch match) =>
    releaseKindOf(match.album, match.recordType, song: match.title);

/// Earlier first, a year alone before any day in it, no date last.
int compareReleased(Released? a, Released? b) {
  if (a == null || b == null) {
    return a == null ? (b == null ? 0 : 1) : -1;
  }
  if (a.year != b.year) return a.year.compareTo(b.year);
  final byMonth = (a.month ?? 0).compareTo(b.month ?? 0);
  return byMonth != 0 ? byMonth : (a.day ?? 0).compareTo(b.day ?? 0);
}

/// Which of two releases is more likely the original: by the kind, then the
/// earliest date.
int _byOriginality(LookupMatch a, LookupMatch b) {
  final byKind = releaseKind(a)._rank.compareTo(releaseKind(b)._rank);
  return byKind != 0 ? byKind : compareReleased(a.released, b.released);
}

/// [items] sorted by [compare], equals in the order they came.
List<T> _sorted<T>(Iterable<T> items, int Function(T a, T b) compare) {
  final indexed = [...items.indexed]
    ..sort((a, b) {
      final by = compare(a.$2, b.$2);
      return by != 0 ? by : a.$1.compareTo(b.$1);
    });
  return [for (final (_, item) in indexed) item];
}

/// One song by one artist and the releases it is on. Which of them is the
/// original can only be told once the date and the kind of every one is
/// known and no more are on their way ([settled]); until then nothing calls
/// one the original, and the releases keep the order they came in.
@immutable
class SongGroup {
  SongGroup._({
    required this.key,
    required this.hits,
    required this.found,
    required this.shown,
    required this.settled,
  });

  final String key;

  /// Every match of the song, a release listed twice included.
  final List<LookupMatch> hits;

  /// The releases in the order found, each once.
  final List<LookupMatch> found;

  /// The release the song's row shows: the one picked, else the original
  /// once it can be told, else the one found first.
  final LookupMatch shown;

  /// Every release is in with its date and kind: the original, the count and
  /// the badges may be shown.
  final bool settled;

  /// The original as far as the releases found say. Only for ordering and
  /// filing the song, until [settled].
  late final LookupMatch _best = found.reduce(
    (a, b) => _byOriginality(b, a) < 0 ? b : a,
  );

  /// The original, or null while it cannot be told.
  LookupMatch? get original => settled ? _best : null;

  SongSection get section => releaseKind(_best).section;

  /// The same releases while more may be on their way: nothing is told of
  /// them.
  SongGroup get unsettled => settled
      ? SongGroup._(
          key: key,
          hits: hits,
          found: found,
          shown: shown,
          settled: false,
        )
      : this;

  /// The song's name, without a remaster note.
  String get title => songTitle(shown.title);

  /// The song's row: the release shown under the song's own title.
  LookupMatch get row => shown.copyWith(title: title);

  /// The releases as their list shows them: once [settled] the original
  /// first and the rest newest first, until then in the order found.
  late final List<LookupMatch> versions = _versions();

  List<LookupMatch> _versions() {
    final original = this.original;
    if (original == null) return found;
    return [
      original,
      ..._sorted(
        found.where((m) => !identical(m, original)),
        (a, b) => a.released == null || b.released == null
            ? compareReleased(a.released, b.released)
            : compareReleased(b.released, a.released),
      ),
    ];
  }

  /// The badge of one of [versions]: "Original", what kind of release
  /// another is, or null for a plain album and while nothing can be told.
  String? badgeOf(LookupMatch version) => !settled
      ? null
      : identical(version, original)
      ? originalBadge
      : releaseKind(version).badge;

  static const originalBadge = 'Original';
}

/// Whether two releases are one to the eye: the same album, or one of the
/// same name in the same year (a catalog lists a record once per market, and
/// once clean and once explicit).
bool _sameRelease(LookupMatch a, LookupMatch b) =>
    a.source == b.source ||
    (a.albumSource != null && a.albumSource == b.albumSource) ||
    (listEquals(_words(a.album), _words(b.album)) &&
        a.released?.year == b.released?.year);

/// The songs of [hits], each with its releases, in the order the songs first
/// come. A song is settled when [complete] (no more hits are on their way)
/// and [known] says the date and the kind of every one of its hits are in.
/// The release with the id [held] (the owner's pick) stays the one its row
/// shows.
List<SongGroup> groupSongs(
  Iterable<LookupMatch> hits, {
  required bool Function(LookupMatch match) known,
  bool complete = true,
  String? held,
}) {
  final byKey = <String, List<LookupMatch>>{};
  for (final hit in hits) {
    (byKey[songKey(hit)] ??= []).add(hit);
  }
  return [
    for (final MapEntry(:key, value: all) in byKey.entries)
      _group(key, all, settled: complete && all.every(known), held: held),
  ];
}

SongGroup _group(
  String key,
  List<LookupMatch> hits, {
  required bool settled,
  String? held,
}) {
  final found = <LookupMatch>[];
  LookupMatch? pick;
  for (final hit in hits) {
    if (hit.source == held) pick = hit;
    final at = found.indexWhere((m) => _sameRelease(m, hit));
    if (at < 0) {
      found.add(hit);
    } else if (identical(hit, pick)) {
      found[at] = hit;
    }
  }
  final group = SongGroup._(
    key: key,
    hits: hits,
    found: found,
    shown: pick ?? found.first,
    settled: settled,
  );
  return !settled || pick != null
      ? group
      : SongGroup._(
          key: key,
          hits: hits,
          found: found,
          shown: group._best,
          settled: true,
        );
}

/// [words] without any "the", which people type or leave out: "weeknd the
/// hills". The words as they are when nothing else is left.
List<String> _withoutThe(List<String> words) {
  final left = [
    for (final word in words)
      if (word != 'the') word,
  ];
  return left.isEmpty ? words : left;
}

/// Whether [title] starts with [typed], word by word; the last word typed
/// may be the start of one, as it is still being typed.
bool _startsWith(List<String> title, List<String> typed) {
  if (typed.isEmpty || title.length < typed.length) return false;
  final last = typed.length - 1;
  return listEquals(title.sublist(0, last), typed.sublist(0, last)) &&
      title[last].startsWith(typed[last]);
}

/// How well a song matches the words typed: its title is the words (100);
/// its title is the words that are not the artist's, "the hills weeknd" for
/// The Hills by The Weeknd (95); the title starts with the words (80), or
/// with those that are not the artist's (70); every word is in the title,
/// the artist or the album (60); some are (up to 39); none (0).
int songScore(String query, LookupMatch match) {
  final typed = _withoutThe(_words(query));
  if (typed.isEmpty) return 0;
  final title = _withoutThe(_songWords(match));
  if (listEquals(title, typed)) return 100;
  bool within(int at, List<String> words) =>
      words.contains(typed[at]) ||
      (at == typed.length - 1 && words.any((w) => w.startsWith(typed[at])));
  final artist = _withoutThe(_words(match.creator));
  final rest = [
    for (var i = 0; i < typed.length; i++)
      if (!within(i, artist)) typed[i],
  ];
  final named = rest.isNotEmpty && rest.length < typed.length;
  if (named && listEquals(title, rest)) return 95;
  if (_startsWith(title, typed)) return 80;
  if (named && _startsWith(title, rest)) return 70;
  final all = [
    ...title,
    ..._words(match.title),
    ...artist,
    ..._words(match.album),
  ];
  final found = [
    for (var i = 0; i < typed.length; i++)
      if (within(i, all)) i,
  ].length;
  return found == typed.length ? 60 : 39 * found ~/ typed.length;
}

/// What a song the catalog's own title-and-artist search found gets on top:
/// less than the step between two scores.
const _fieldBonus = 4;

/// [groups] ranked for [query], by the best score among a song's releases;
/// equals in the order they came, the catalog's own. [fieldHits] are the ids
/// the title-and-artist search found. The dates play no part, so a row stays
/// where it is while the releases are checked.
List<SongGroup> rankSongs(
  List<SongGroup> groups,
  String query, {
  Set<String> fieldHits = const {},
}) {
  final scores = {
    for (final group in groups)
      group: switch (group.hits
          .map((m) => songScore(query, m))
          .reduce((a, b) => a > b ? a : b)) {
        0 => 0,
        final score when group.hits.any((m) => fieldHits.contains(m.source)) =>
          score + _fieldBonus,
        final score => score,
      },
  };
  return _sorted(groups, (a, b) => scores[b]!.compareTo(scores[a]!));
}

/// An artist's songs in their sections, oldest first in each.
List<SongGroup> songsBySection(List<SongGroup> groups) {
  final best = {for (final group in groups) group: group._best};
  return _sorted(groups, (a, b) {
    final bySection = releaseKind(best[a]!).section.index
        .compareTo(releaseKind(best[b]!).section.index);
    return bySection != 0
        ? bySection
        : compareReleased(best[a]!.released, best[b]!.released);
  });
}

final _notWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

String _filterText(String text) =>
    _folded(text)
        .replaceAll(RegExp("['’]"), '')
        .replaceAll(_notWord, ' ')
        .trim();

/// Whether the song's title holds every word of the [filter] typed, in any
/// order and also as a part of a word.
bool songTitleHolds(SongGroup group, String filter) {
  final title = _filterText(group.title);
  return _filterText(filter).split(' ').every(title.contains);
}

/// Words that are no title and no artist on their own.
const _smallWords = {'the', 'a', 'an', 'of', 'in', 'and', 'to', 'by'};

/// The plausible ways the words typed are a title and an artist: the artist
/// the last word or two, then the first word or two ("the hills weeknd" is
/// "the hills" by "weeknd", then "weeknd" by "the hills"). None for one
/// word; a side of small words alone is no split. Four at most.
List<({String title, String artist})> titleArtistSplits(String query) {
  final typed = [
    for (final word
        in query.replaceAll('"', ' ').toLowerCase().split(RegExp(r'\s+')))
      if (word.isNotEmpty) word,
  ];
  final n = typed.length;
  final splits = <({String title, String artist})>{};
  void add(List<String> title, List<String> artist) {
    if (title.every(_smallWords.contains) ||
        artist.every(_smallWords.contains)) {
      return;
    }
    splits.add((title: title.join(' '), artist: artist.join(' ')));
  }

  for (final k in const [1, 2]) {
    if (n > k) add(typed.sublist(0, n - k), typed.sublist(n - k));
  }
  for (final k in const [1, 2]) {
    if (n > k) add(typed.sublist(k), typed.sublist(0, k));
  }
  return splits.toList();
}
