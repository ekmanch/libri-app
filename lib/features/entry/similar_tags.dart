/// Tag names as typed are cleaned up and checked against the existing tags
/// before a new one is created (DESIGN.md section 7).
library;

import '../../data/models/entry_id.dart';

/// A tag is lowercase letters, digits and hyphens; a dot only between two
/// digits ("2.5d"); and "&" only between two letters or digits ("r&b",
/// "drum&bass"), so never at an end, doubled, or beside a hyphen or a
/// dot. A letter is one of any script, accented ones included
/// ("saint-saëns"): Unicode's Alphabetic property, as `char::is_alphabetic`
/// on the desktop; a digit is 0 to 9. The data repo's `library.py`
/// checks the same rule.
///
/// Drops a leading "#", lowercases, drops apostrophes, turns every run of
/// other characters into one hyphen and trims the ends. Accents are kept
/// as typed; tags are compared without them ([foldToAscii]) wherever they
/// are searched, sorted or checked for a look-alike. What the "&" rule forbids is cleaned up rather than refused: the
/// spaces and hyphens around an "&" go ("R & B" is "r&b", "rock -&- roll"
/// is "rock&roll"), "&&" is one "&", and an "&" at an end is dropped.
String normalizeTag(String raw) {
  var name = raw.trim();
  if (name.startsWith('#')) name = name.substring(1);
  return name
      .toLowerCase()
      .replaceAll(_apostrophes, '')
      .replaceAll(_outsideTag, '-')
      .replaceAll(_aroundAmpersand, '&')
      .replaceAll(_tagEnds, '');
}

/// A run of characters a tag cannot hold: anything but a letter, a digit,
/// an "&" or a dot, and a dot not between two digits.
final _outsideTag = RegExp(
  r'(?:[^\p{Alphabetic}0-9.&]|(?<![0-9])\.|\.(?![0-9]))+',
  unicode: true,
);

final _apostrophes = RegExp("['’`]");

/// An "&" with the hyphens and further "&"s around it.
final _aroundAmpersand = RegExp('-*&[-&]*');

final _tagEnds = RegExp(r'^[-&]+|[-&]+$');

/// Whether [tag] holds [q], a query in lower case: as typed, or with the
/// spaces around an "&" dropped, so "r & b" finds "r&b". Accents count
/// for nothing on either side: "saens" finds "saint-saëns", and "saëns"
/// finds "saint-saens". The one way a tag's name is searched, wherever
/// tags are listed.
bool tagContains(String tag, String q) {
  tag = foldToAscii(tag);
  q = foldToAscii(q);
  if (tag.contains(q)) return true;
  if (!q.contains('&')) return false;
  final joined = q
      .replaceAll(RegExp(r'\s*&\s*'), '&')
      .replaceAll(RegExp(r'^&+|&+$'), '');
  return joined.isNotEmpty && tag.contains(joined);
}

/// The library's spelling of a genre a lookup names another way:
/// "science-fiction" is "scifi". Applied to a lookup's suggestions before
/// they are matched against the existing tags, so a synonym is never
/// offered as a new tag beside the one that is there.
const tagAliases = <String, String>{
  'science-fiction': 'scifi',
  'sci-fi': 'scifi',
  'sf': 'scifi',
  'science-fiction-fiction': 'scifi',
  'fantasy-fiction': 'fantasy',
  'horror-fiction': 'horror',
  'horror-tales': 'horror',
  'horror-stories': 'horror',
  'comedies': 'comedy',
  'comedy-films': 'comedy',
  'thrillers': 'thriller',
  'thriller-fiction': 'thriller',
  'mystery-fiction': 'mystery',
  'detective-and-mystery-stories': 'mystery',
  'romance-fiction': 'romance',
  'love-stories': 'romance',
  'role-playing-rpg': 'rpg',
  'role-playing': 'rpg',
  'platform': 'platformer',
  'hack-and-slash-beat-em-up': 'hack-and-slash',
  'turn-based-strategy-tbs': 'strategy',
  'real-time-strategy-rts': 'strategy',
  'slice-of-life': 'slice-of-life',
  // Deezer's "Rap/Hip Hop", and the spellings other catalogs use.
  'rap-hip-hop': 'hiphop',
  'hip-hop-rap': 'hiphop',
  'hip-hop': 'hiphop',
  // Deezer's genres in Swedish, as it named them by the caller's country
  // before the lookup asked for English, and "Film Scores".
  'alternativmusik': 'alternative',
  'filmmusik': 'movie-music',
  'film-scores': 'movie-music',
  'electro': 'electronic',
};

/// [normalizeTag] with any brackets dropped ("Role-playing (RPG)") and
/// accents folded, then the library's spelling when [tagAliases] has one.
/// A lookup's name never suggests an accented tag: only what is typed
/// keeps its accents.
String canonicalTag(String raw) {
  final name = normalizeTag(
    foldToAscii(raw.replaceAll(RegExp(r'[()\[\]]'), ' ')),
  );
  // The aliases are spelled with hyphens: "Rap & Hip Hop" is "rap-hip-hop".
  return tagAliases[name] ?? tagAliases[name.replaceAll('&', '-')] ?? name;
}

/// A lookup's genre as the tags to offer for it: the existing tag that is
/// [canonicalTag] or the same word in another form ([sameWordTag]), or,
/// when [existing] has none but has every tag the name is made of, those
/// instead: "Indie Pop" is #indie and #pop, "Indie Rock/Rock pop" is
/// #indie, #rock and #pop. A name with a word the library has no tag for
/// stays whole.
List<String> libraryTags(String raw, Set<String> existing) {
  final name = canonicalTag(raw);
  if (existing.contains(name)) return [name];
  if (sameWordTag(name, existing) case final same?) return [same];
  // The words, split at hyphens and "&"s: "sci-fi&fantasy" is #scifi and
  // #fantasy. A run of them keeps what joins it, so #r&b is found whole.
  final words = RegExp('[^-&]+').allMatches(name).toList();
  final tags = <String>[];
  var start = 0;
  while (start < words.length) {
    // The longest run of words that is a tag, so "hack-and-slash" is found
    // before "hack".
    String? tag;
    var end = words.length;
    for (; end > start; end--) {
      final run = name.substring(words[start].start, words[end - 1].end);
      final candidate =
          tagAliases[run] ?? tagAliases[run.replaceAll('&', '-')] ?? run;
      if (existing.contains(candidate)) {
        tag = candidate;
        break;
      }
    }
    if (tag == null) return [name];
    if (!tags.contains(tag)) tags.add(tag);
    start = end;
  }
  return tags;
}

/// The existing tag that is the same word as [name] in another form, or
/// null: the only near miss a lookup's genre is ticked for (owner's
/// decision, 2026-12-27; the cases shared with the desktop app are in
/// `test/fixtures/tag_suggestions.json`). Another form is
///
/// * other joining: hyphens, dots, an "&" beside "and", "n" or nothing
///   ("hip-hop" and "hiphop", "rnb" and "r&b");
/// * British beside American spelling, word by word ([_spelled]);
/// * the plural of the other ("superheroes" and "superhero").
///
/// Never a word that only looks alike: "indie-rock" is not "indie-folk" and
/// "rap" is not "trap". Of several the closest kind wins, then the first by
/// name. [findSimilarTag] is looser, since it only asks.
String? sameWordTag(String name, Iterable<String> existing) {
  final forms = _wordForms(name);
  String? best;
  var bestIsPlural = true;
  for (final other in existing) {
    final others = _wordForms(other);
    final same = forms.any(others.contains);
    if (!same &&
        !forms.any(
          (a) => others.any((b) => _isPluralForm(a, b) || _isPluralForm(b, a)),
        )) {
      continue;
    }
    if (best == null ||
        (same && bestIsPlural) ||
        (same != bestIsPlural && other.compareTo(best) < 0)) {
      best = other;
      bestIsPlural = !same;
    }
  }
  return best;
}

/// The ways a tag reads in one piece, each word in one spelling: its "&"
/// (or "and" or "n" between two words) left out, spelled "and" and spelled
/// "n".
Set<String> _wordForms(String tag) {
  final joined = foldToAscii(tag)
      .replaceAll('.', '')
      .replaceAllMapped(RegExp('([^-&]+)|[-&]'), (m) {
        final word = m[1];
        return word == null ? m[0]! : _spelled(word);
      })
      .replaceAll(RegExp('-(?:and|n)-'), '&')
      .replaceAll('-', '');
  return {
    for (final and in const ['', 'and', 'n']) joined.replaceAll('&', and),
  };
}

/// [word] in the American spelling where the British differs by rule or is
/// listed. Words it does not know come back as they are, and a word folded
/// without need ("noise") is folded on both sides.
String _spelled(String word) {
  final whole = _spellings[word];
  if (whole != null) return whole;
  if (word.length >= 6) word = word.replaceAll('ae', 'e');
  for (final MapEntry(key: british, value: american) in _spellingEnds.entries) {
    if (word.length >= british.length + 3 && word.endsWith(british)) {
      return word.substring(0, word.length - british.length) + american;
    }
  }
  return word;
}

const _spellings = <String, String>{
  'grey': 'gray',
  'cosy': 'cozy',
  'defence': 'defense',
  'offence': 'offense',
  'programme': 'program',
  'programmes': 'programs',
};

/// In this order, the first that fits: the longer end before the shorter.
const _spellingEnds = <String, String>{
  'isations': 'izations',
  'isation': 'ization',
  'ourites': 'orites',
  'ourite': 'orite',
  'ouring': 'oring',
  'oured': 'ored',
  'ours': 'ors',
  'our': 'or',
  'ising': 'izing',
  'ised': 'ized',
  'iser': 'izer',
  'ises': 'izes',
  'ise': 'ize',
  'tres': 'ters',
  'tre': 'ter',
  'ogues': 'ogs',
  'ogue': 'og',
  'lling': 'ling',
  'lled': 'led',
  'llers': 'lers',
  'ller': 'ler',
};

/// Whether [plural] is [singular] in the plural: "s", "es", "ies" for "y",
/// "ves" for "f" or "fe", "men" for "man".
bool _isPluralForm(String plural, String singular) {
  if (_isPluralOf(plural, singular)) return true;
  for (final (one, many) in const [
    ('f', 'ves'),
    ('fe', 'ves'),
    ('man', 'men'),
  ]) {
    if (singular.length > one.length + 1 &&
        singular.endsWith(one) &&
        plural == singular.substring(0, singular.length - one.length) + many) {
      return true;
    }
  }
  return false;
}

/// The existing tag most like [candidate], or null when none is close.
///
/// Two names are similar when they are the same once hyphens and dots are
/// ignored and an "&" read as "and" or as nothing ("r&b" beside "r-and-b"
/// or "r-b", see [_readings]), when one is the plural of the other, or
/// when they are one edit apart (two for a candidate of six letters or
/// more): a letter changed, added or dropped, or two neighboring letters
/// swapped. Accents are folded first, so "saint-saens" and "saint-saëns"
/// are the closest kind of similar. An exact match is not similar, it is
/// the same tag.
String? findSimilarTag(String candidate, Iterable<String> existing) {
  final name = normalizeTag(candidate);
  if (name.isEmpty) return null;
  String? best;
  var bestRank = 1 << 30;
  for (final other in existing) {
    if (other == name) continue;
    final rank = _similarityRank(foldToAscii(name), foldToAscii(other));
    if (rank != null && rank < bestRank) {
      best = other;
      bestRank = rank;
    }
  }
  return best;
}

/// Lower is closer; null means not similar.
int? _similarityRank(String a, String b) {
  final readings = _readings(b);
  if (_readings(a).any(readings.contains)) return 0;
  if (_isPluralOf(a, b) || _isPluralOf(b, a)) return 1;
  final limit = a.length >= 6 ? 2 : 1;
  final distance = _editDistance(a, b);
  return distance <= limit ? 1 + distance : null;
}

/// The ways [tag] reads with its hyphens and dots ignored: its "&" left
/// out and spelled "and", as on the desktop (`similarity_rank` in
/// libri-kde's `text.rs`). So "r&b" reads "rb" and "randb", and meets
/// "r-b" and "r-and-b"; "rnb" is one edit from it. A tag without an "&"
/// reads one way.
Set<String> _readings(String tag) {
  final plain = tag.replaceAll(_joiners, '');
  return {plain.replaceAll('&', ''), plain.replaceAll('&', 'and')};
}

final _joiners = RegExp('[-.]');

bool _isPluralOf(String plural, String singular) {
  if (plural == '${singular}s' || plural == '${singular}es') return true;
  return singular.endsWith('y') &&
      plural == '${singular.substring(0, singular.length - 1)}ies';
}

/// Optimal string alignment distance: substitutions, insertions, deletions
/// and adjacent transpositions each cost one.
int _editDistance(String a, String b) {
  final rows = a.length + 1;
  final cols = b.length + 1;
  final d = List.generate(rows, (i) => List<int>.filled(cols, 0));
  for (var i = 0; i < rows; i++) {
    d[i][0] = i;
  }
  for (var j = 0; j < cols; j++) {
    d[0][j] = j;
  }
  for (var i = 1; i < rows; i++) {
    for (var j = 1; j < cols; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      var best = d[i - 1][j] + 1;
      if (d[i][j - 1] + 1 < best) best = d[i][j - 1] + 1;
      if (d[i - 1][j - 1] + cost < best) best = d[i - 1][j - 1] + cost;
      if (i > 1 &&
          j > 1 &&
          a[i - 1] == b[j - 2] &&
          a[i - 2] == b[j - 1] &&
          d[i - 2][j - 2] + 1 < best) {
        best = d[i - 2][j - 2] + 1;
      }
      d[i][j] = best;
    }
  }
  return d[a.length][b.length];
}
