import '../lookup/lookup_match.dart';
import '../lookup/text_clean.dart';
import '../models/entry_id.dart';
import '../models/media_type.dart';
import 'franchise_check.dart';

/// What is known of a followed series, for [belongsToSeries].
class SeriesFacts {
  const SeriesFacts({
    required this.name,
    this.type,
    this.parts = const [],
    this.makers = const [],
  });

  /// As shown, without TMDB's "Collection".
  final String name;
  final MediaType? type;

  /// The titles of its parts, in the library and in the stored list.
  final List<String> parts;

  /// Who made them: people and companies.
  final List<String> makers;

  SeriesFacts withMakers(Iterable<String> more) => SeriesFacts(
    name: name,
    type: type,
    parts: parts,
    makers: [...makers, ...more],
  );
}

/// What a lookup says of a title found by name (`LookupSource.evidence`).
class TitleFacts {
  const TitleFacts({
    required this.title,
    this.type,
    this.description = '',
    this.people = const [],
    this.groups = const [],
  });

  /// What a match says itself. A book's own series is left out: a book
  /// series can well have the name of a movie series.
  factory TitleFacts.of(LookupMatch match) => TitleFacts(
    title: match.title,
    type: match.type,
    description: match.description,
    people: [?match.creator, ...match.companies, ...match.cast],
    groups: [if (match.type != MediaType.books) ?match.series?.name],
  );

  final String title;

  /// Its type, which only a guide is asked for: a guide is a book.
  final MediaType? type;
  final String description;

  /// Who it is by: its creator, those credited on it, its companies.
  final List<String> people;

  /// The franchises or the collection the provider has it in.
  final List<String> groups;
}

/// Names that say nothing about who made a title.
const _nobody = {'various', 'various authors', 'various artists', 'unknown'};

/// What a series is called whatever its type.
const _franchise = {'franchise', 'universe'};

/// What a series of several words is called; "the Blade series" may be the
/// book's own.
const _series = {'series', 'saga', 'trilogy'};

/// Words that may stand between a series' name and what it is called.
const _between = {'video', 'movie', 'film', 'tv', 'game'};

/// Words before a name that are not a part of it.
const _functionWords = {
  ...{'a', 'an', 'the', 'of', 'in', 'to', 'from', 'by', 'for', 'with'},
  ...{'and', 'or', 'on', 'at', 'after', 'before', 'new', 'official'},
  ...{'original', 'this'},
};

/// Words that make a book about a game a guide to it.
const _guide = {'guide', 'guides', 'guidebook', 'walkthrough', 'walkthroughs'};

/// Words that say a guide is to a game, when its series is not of games.
const _game = {
  ...{'game', 'games', 'gameplay', 'videogame'},
  ...{'walkthrough', 'walkthroughs'},
};

/// What a series of [type] is made of, in a word.
Set<String> _nouns(MediaType? type) => switch (type) {
  MediaType.movies => const {'movie', 'movies', 'film', 'films'},
  MediaType.shows => const {'show', 'shows'},
  MediaType.anime => const {'anime'},
  MediaType.games => const {'game', 'games', 'videogame', 'videogames'},
  MediaType.books => const {
    'book',
    'books',
    'novel',
    'novels',
    'manga',
    'comics',
  },
  MediaType.music || null => const {},
};

/// Whether [title], found by the name of the followed series [series], is
/// of that series (pure; the desktop's `lookup::evidence`, rule for rule;
/// the cases both run are `evidence` in `coming_titles.json`). The
/// franchise check searches a series' name in the other types, and a name
/// alone proves nothing: Donna Grant's book "Dragon Blade" holds "Blade"
/// and has nothing to do with the vampire hunter (2026-12-24). A title
/// counts when its name holds the series' and one of these says the same:
///
/// - the provider groups it under the series' name (an IGDB franchise, a
///   TMDB collection);
/// - it shares a maker with the series: someone the library's parts of it
///   are by, or the lookup's record of one, is credited on it or named in
///   its title or description;
/// - its title or description names another part of the series ("after the
///   events of Blade Runner 2049"), or speaks of the series as one ("the
///   Resident Evil franchise"), not of some other name that ends in it.
///
/// An unofficial guide to a game is of no series, whatever it names
/// ([_isUnofficialGuide]; owner, 2026-12-24).
bool belongsToSeries(TitleFacts title, SeriesFacts series) {
  if (!FranchiseCheck.namesSeries(title.title, series.name)) return false;
  final name = _nameOf(series.name);
  if (_isUnofficialGuide(title, series, name)) return false;
  return title.groups.any(
        (group) => sameTitle(seriesDisplayName(group), series.name),
      ) ||
      _sharesMaker(title, series, name) ||
      _namesTheSeries(title, series, name);
}

/// Whether [title] is a book that guides through a game and is not by those
/// who made it: shops are full of them, each naming the game it is about
/// ("BioShock Infinite Guide" by Independent Game Guides). An official one
/// says so in its title, or is credited to a maker of the series. A "Guide"
/// in the series' own name makes no guide.
bool _isUnofficialGuide(
  TitleFacts title,
  SeriesFacts series,
  List<String> name,
) {
  if (title.type != MediaType.books) return false;
  final own = _wordsOf(title.title);
  final text = _wordsOf(title.description);
  bool has(List<_Word> words, Set<String> list) =>
      words.any((word) => list.contains(word.text));
  final named = {
    for (final at in _places(own, name))
      for (var i = 0; i < name.length; i++) at + i,
  };
  final guides = own.indexed.any(
    (word) => _guide.contains(word.$2.text) && !named.contains(word.$1),
  );
  final toAGame =
      series.type == MediaType.games || has(own, _game) || has(text, _game);
  if (!guides || !toAGame) return false;
  if (has(own, const {'unofficial'}) || has(text, const {'unofficial'})) {
    return true;
  }
  return !has(own, const {'official'}) &&
      !_sharesMaker(TitleFacts(title: '', people: title.people), series, name);
}

bool _sharesMaker(TitleFacts title, SeriesFacts series, List<String> name) {
  final texts = [
    for (final text in [...title.people, title.title, title.description])
      _wordsOf(text),
  ];
  for (final by in series.makers) {
    if (_nobody.contains(by.trim().toLowerCase())) continue;
    final maker = [for (final word in _wordsOf(by)) word.text];
    // A maker named as the series is says no more than the name.
    if (maker.isEmpty || _holds(maker, name)) continue;
    if (maker.length == 1 && maker.single.length < 4) continue;
    for (final text in texts) {
      // One word is a name only with its capital: "Valve".
      if (_places(
        text,
        maker,
      ).any((at) => maker.length > 1 || text[at].capital)) {
        return true;
      }
    }
  }
  return false;
}

bool _namesTheSeries(TitleFacts title, SeriesFacts series, List<String> name) {
  final parts = [
    for (final part in series.parts.map(_nameOf))
      if (part.length > 1 && part.join(' ') != name.join(' ')) part,
  ];
  bool partIn(List<_Word> text, Set<int> skip) => parts.any(
    (part) => _places(
      text,
      part,
    ).any((at) => _standsAlone(text, at) && !skip.contains(at)),
  );
  if (partIn(_wordsOf(title.title), const {})) return true;
  // The description names the title itself: that is not evidence.
  final text = _wordsOf(title.description);
  final whole = _nameOf(title.title);
  final skip = {
    for (final at in _places(text, whole))
      for (var i = 0; i < whole.length; i++) at + i,
  };
  if (partIn(text, skip)) return true;
  final nouns = _nouns(series.type);
  bool isIn(int at, Set<String> list) =>
      at < text.length && !text[at].breaks && list.contains(text[at].text);
  bool noun(int at) =>
      isIn(at, _franchise) ||
      isIn(at, nouns) ||
      (name.length > 1 && isIn(at, _series));
  return _places(text, name).any((at) {
    if (skip.contains(at) || !_standsAlone(text, at)) return false;
    final next = at + name.length;
    return noun(next) || (isIn(next, _between) && noun(next + 1));
  });
}

/// A word of a text, folded, and how it was written: whether it starts
/// with a [capital] or a digit, and whether something else than a space, a
/// hyphen or an "&" [breaks] the text before it.
typedef _Word = ({String text, bool capital, bool breaks});

/// The words of a title or a name, without a leading "The".
List<String> _nameOf(String title) {
  final words = [for (final word in _wordsOf(title)) word.text];
  return words.length > 1 && words.first == 'the' ? words.sublist(1) : words;
}

final _pieces = RegExp(
  r"(['’][sS](?![\p{L}\p{N}])|['’])|([\p{L}\p{N}])|(\s|-|&)|(.)",
  unicode: true,
  dotAll: true,
);
final _digit = RegExp(r'^\p{N}', unicode: true);

/// The words of [text]; "Capcom's" is "Capcom".
List<_Word> _wordsOf(String text) {
  final words = <_Word>[];
  final raw = StringBuffer();
  var breaks = false;
  void push() {
    if (raw.isEmpty) return;
    final written = raw.toString();
    final first = written[0];
    words.add((
      text: foldToAscii(written),
      capital: first != first.toLowerCase() || _digit.hasMatch(first),
      breaks: breaks,
    ));
    breaks = false;
    raw.clear();
  }

  for (final piece in _pieces.allMatches(text)) {
    if (piece.group(1) != null) continue;
    if (piece.group(2) case final letter?) {
      raw.write(letter);
      continue;
    }
    push();
    breaks = breaks || piece.group(4) != null;
  }
  push();
  return words;
}

/// Where [wanted] stands in [text], word for word.
Iterable<int> _places(List<_Word> text, List<String> wanted) sync* {
  if (wanted.isEmpty) return;
  for (var at = 0; at + wanted.length <= text.length; at++) {
    var same = true;
    for (var i = 0; i < wanted.length && same; i++) {
      same = text[at + i].text == wanted[i];
    }
    if (same) yield at;
  }
}

bool _holds(List<String> words, List<String> wanted) =>
    wanted.isNotEmpty &&
    ' ${words.join(' ')} '.contains(' ${wanted.join(' ')} ');

/// Whether the name at [at] is a name of its own and not the end of a
/// longer one: "the Blade movies", not "the Dragon Blade movies".
bool _standsAlone(List<_Word> text, int at) =>
    at == 0 ||
    text[at].breaks ||
    !text[at - 1].capital ||
    _functionWords.contains(text[at - 1].text);
