/// What the Broken links screen says of a dead link and its possible
/// replacement (DESIGN.md 10c): the facts under each title, the details of
/// each type as one list, and the line of evidence, each with what differs
/// marked. Which tracks and episodes are the same is told as the desktop
/// tells it (`link_check/compare.rs` and `album_match.rs` in `libri-kde`).
library;

import '../discs.dart';
import '../models/entry.dart';
import '../models/entry_kind.dart';
import '../models/link_snapshot.dart';
import '../models/media_type.dart';
import 'album_match.dart';
import 'lookup_match.dart';
import 'track_info.dart';

/// A run of text, and whether it is marked as different.
typedef Run = ({String text, bool differs});

// Tracks.

/// [own]'s tracks beside [theirs], disc by disc as an album's match is
/// compared ([fitLists]).
TrackFit fitTracks(List<SeenTrack> own, List<SeenTrack> theirs) {
  List<ListedTrack> listed(List<SeenTrack> tracks) => [
    for (final track in tracks)
      ListedTrack(track.title, length: track.length, disc: track.disc),
  ];
  return fitLists(listed(own), listed(theirs), whole: true);
}

/// The album of a snapshot as the Album match review compares it.
AlbumCandidate candidateOf(LinkSnapshot album) => AlbumCandidate(
  source: album.source,
  title: album.title,
  artist: album.creator ?? '',
  released: album.released,
  count: album.tracks.isEmpty ? null : album.tracks.length,
  coverUrl: album.cover,
  tracks: [
    for (final track in album.tracks)
      TrackInfo(
        id: track.id ?? '',
        title: track.title,
        length: track.length,
        disc: track.disc,
      ),
  ],
);

// Episodes.

/// The episode of [season] that is this one: by its title, or by its number
/// when either has no title.
SeenEpisode? sameEpisode(SeenEpisode episode, SeenSeason season) {
  final numbered = season.episodes
      .where((e) => e.number == episode.number)
      .firstOrNull;
  final title = episode.title;
  if (title == null || (numbered != null && numbered.title == null)) {
    return numbered;
  }
  bool same(SeenEpisode e) => e.title != null && sameText(e.title!, title);
  // A title used twice is the one of the same number first.
  if (numbered != null && same(numbered)) return numbered;
  return season.episodes.where(same).firstOrNull;
}

// The two columns.

/// The words of [text] that [other] does not have between their common start
/// and end, marked.
List<Run> wordRuns(String text, String? other) {
  if (other == null || sameText(text, other)) {
    return [(text: text, differs: false)];
  }
  final (ours, theirs) = (text.split(' '), other.split(' '));
  final most = ours.length < theirs.length ? ours.length : theirs.length;
  var start = 0;
  while (start < most && sameText(ours[start], theirs[start])) {
    start++;
  }
  var end = 0;
  while (end < most - start &&
      sameText(ours[ours.length - 1 - end], theirs[theirs.length - 1 - end])) {
    end++;
  }
  final last = ours.length - end;
  // Nothing of its own: the other one has more.
  if (start == last) return [(text: text, differs: false)];
  return [
    if (start > 0) (text: '${ours.take(start).join(' ')} ', differs: false),
    (
      text: ours.sublist(start, last).join(' ') + (end > 0 ? ' ' : ''),
      differs: true,
    ),
    if (end > 0) (text: ours.sublist(last).join(' '), differs: false),
  ];
}

enum _Fact {
  year,
  album,
  seasons,
  episodes,
  specials,
  discs,
  tracks,
  length,
  runtime,
  pages,
}

Map<_Fact, String> _facts(LinkSnapshot side) {
  String? some(int count, String what) =>
      count > 0 ? countOf(count, what) : null;
  final total = side.totalSeconds;
  return {
    _Fact.year: ?side.released?.year.toString(),
    _Fact.album: ?side.album,
    _Fact.seasons: ?some(side.seasonCount, 'season'),
    _Fact.episodes: ?some(side.episodeCount, 'episode'),
    _Fact.specials: ?some(side.specials, 'special'),
    if (side.discs > 1) _Fact.discs: discsText(side.discs),
    _Fact.tracks: ?some(side.tracks.length, 'track'),
    _Fact.length: ?side.length ?? (total == null ? null : minutesText(total)),
    if (side.runtime case final minutes?) _Fact.runtime: '$minutes min',
    if (side.pages case final pages?) _Fact.pages: countOf(pages, 'page'),
  };
}

/// "2008 · 15 tracks · 66:02", what differs from [other] marked; a show's
/// episodes on a line of their own. A fact the other side does not know is
/// no difference, except specials beside a list without them and discs beside
/// a list on one.
List<List<Run>> factLines(LinkSnapshot side, [LinkSnapshot? other]) {
  final theirs = other == null ? const <_Fact, String>{} : _facts(other);
  final listed = other != null && other.episodeCount > 0;
  // Discs the other side does not say it has: it is on one, unless its list
  // is this one's as a whole (a record kept from before discs).
  final oneDisc =
      other != null &&
      side.discs > 1 &&
      other.tracks.isNotEmpty &&
      fitTracks(side.tracks, other.tracks).byDisc;
  final lines = <List<Run>>[[]];
  for (final MapEntry(key: fact, value: words) in _facts(side).entries) {
    if (fact == _Fact.episodes && lines.last.isNotEmpty) lines.add([]);
    final their = theirs[fact];
    final differs = their == null
        ? (listed && fact == _Fact.specials) || (oneDisc && fact == _Fact.discs)
        : their != words;
    final line = lines.last;
    if (line.isEmpty) {
      line.add((text: words, differs: differs));
      continue;
    }
    // The dot between two marked facts is marked too.
    final last = line.removeLast();
    if (last.differs == differs) {
      line.add((text: '${last.text} · $words', differs: differs));
    } else {
      line
        ..add((text: '${last.text} · ', differs: last.differs))
        ..add((text: words, differs: differs));
    }
  }
  return [
    for (final line in lines)
      if (line.isNotEmpty) line,
  ];
}

// The one list under "Show details".

/// A line of the details.
sealed class DetailLine {
  const DetailLine();
}

/// Where a line is found.
enum OnlyOn {
  oldLink('Only on the old link'),
  replacement('Only on the replacement');

  const OnlyOn(this.label);

  final String label;
}

/// A track or an episode: what the old link shows, and under it what the
/// replacement shows where that is another thing.
class ItemLine extends DetailLine {
  const ItemLine({
    required this.number,
    required this.title,
    this.aside,
    this.theirTitle,
    this.theirAside,
    this.only,
  });

  final int number;
  final String title;

  /// A track's length, or the day an episode aired ([SeenEpisode.aired] is
  /// given to the caller's wording as the text it makes).
  final String? aside;
  final String? theirTitle;
  final String? theirAside;

  /// Set when one side alone has it.
  final OnlyOn? only;

  bool get matches => theirTitle == null && theirAside == null && only == null;
}

/// "… 10 more, all matching".
class MatchingLine extends DetailLine {
  const MatchingLine(this.count);

  final int count;
}

/// A disc of an album compared disc by disc, over its tracks: "Disc 2",
/// "14 tracks · 51:30".
class DiscLine extends DetailLine {
  const DiscLine(this.number, this.aside, {this.theirAside, this.only});

  final int number;
  final String aside;

  /// What the replacement's disc holds, when that is another number of
  /// tracks.
  final String? theirAside;

  /// Set when one side alone has it.
  final OnlyOn? only;
}

/// A season, which opens on its episodes.
class SeasonLine extends DetailLine {
  const SeasonLine({
    required this.number,
    required this.episodes,
    this.year,
    this.count = 0,
    this.theirCount,
    this.only,
  });

  /// 0 for the specials.
  final int number;
  final int? year;

  /// How many episodes it has; 0 while unknown.
  final int count;

  /// How many the replacement's has, when that is another number.
  final int? theirCount;
  final OnlyOn? only;
  final List<DetailLine> episodes;

  String get name => number == 0 ? 'Specials' : 'Season $number';
}

/// "Runtime", "118 min", and the replacement's where it differs.
class FactLine extends DetailLine {
  const FactLine(this.label, this.value, {this.theirs});

  final String label;
  final String value;
  final String? theirs;
}

/// What "Show details" lists for a broken link: what matches once, and
/// everything that differs marked. [day] words the day an episode aired.
/// Without a [their] it is what the old link showed.
List<DetailLine> linkDetails(
  LinkSnapshot last,
  LinkSnapshot? their,
  MediaType type, {
  required String Function(DateTime day) day,
}) {
  switch (type) {
    case MediaType.music when !last.isSong:
      return _trackLines(last.tracks, their?.tracks);
    case MediaType.shows || MediaType.anime
        when last.seasons.isNotEmpty || (their?.seasons.isNotEmpty ?? false):
      return _seasonLines(last.seasons, their?.seasons, day);
    default:
      return _factRows(last, their, type);
  }
}

List<DetailLine> _trackLines(List<SeenTrack> own, List<SeenTrack>? theirs) {
  String aside(List<SeenTrack> tracks, List<int> places) =>
      tracksAndTotal(places.map((at) => tracks[at].length));
  if (theirs == null || theirs.isEmpty || own.isEmpty) {
    final only = own.isEmpty ? theirs ?? own : own;
    final discs = splitDiscs(only.map((track) => track.disc));
    return [
      for (final (disc, places) in discs) ...[
        if (discs.length > 1) DiscLine(disc, aside(only, places)),
        for (final (i, at) in places.indexed)
          ItemLine(
            number: i + 1,
            title: only[at].title,
            aside: only[at].length,
          ),
      ],
    ];
  }
  final fit = fitTracks(own, theirs);
  final mine = splitDiscs(own.map((track) => track.disc));
  final others = splitDiscs(theirs.map((track) => track.disc));
  // The places on the other list that are compared with each of the discs.
  final beside = [for (final _ in mine) <int>[]];
  if (fit.byDisc) {
    for (final (i, pair) in fit.discs.indexed) {
      for (final (disc, places) in others) {
        if (disc == pair.their) beside[i].addAll(places);
      }
    }
  } else {
    // Compared as one list: a track only they have goes with the disc of
    // the one before it.
    var at = 0;
    for (final place in [for (final (_, places) in others) ...places]) {
      final same = fit.places.indexOf(place);
      if (same >= 0) at = mine.indexWhere((disc) => disc.$2.contains(same));
      beside[at].add(place);
    }
  }
  ItemLine theirLine(int place, int number) => ItemLine(
    number: number,
    title: theirs[place].title,
    aside: theirs[place].length,
    only: OnlyOn.replacement,
  );
  final numbers = {
    for (final (_, places) in others)
      for (final (i, place) in places.indexed) place: i + 1,
  };
  return [
    for (final (i, (disc, places)) in mine.indexed) ...[
      if (mine.length > 1 || fit.byDisc)
        DiscLine(
          disc,
          aside(own, places),
          theirAside:
              fit.byDisc &&
                  beside[i].isNotEmpty &&
                  beside[i].length != places.length
              ? aside(theirs, beside[i])
              : null,
          only: fit.byDisc && beside[i].isEmpty ? OnlyOn.oldLink : null,
        ),
      ..._collapsed(
        _merged(
          own: [
            for (final (n, at) in places.indexed)
              _ownLine(
                n + 1,
                own[at],
                fit.places[at] == null ? null : theirs[fit.places[at]!],
              ),
          ],
          places: [
            for (final at in places)
              fit.places[at] == null
                  ? null
                  : beside[i].indexOf(fit.places[at]!),
          ],
          theirs: [
            for (final place in beside[i]) theirLine(place, numbers[place]!),
          ],
        ),
      ),
    ],
    for (final (disc, places) in others)
      if (fit.extra.contains(disc)) ...[
        DiscLine(disc, aside(theirs, places), only: OnlyOn.replacement),
        for (final (n, place) in places.indexed) theirLine(place, n + 1),
      ],
  ];
}

ItemLine _ownLine(int number, SeenTrack track, SeenTrack? their) => ItemLine(
  number: number,
  title: track.title,
  aside: track.length,
  theirTitle: their == null || sameText(track.title, their.title)
      ? null
      : their.title,
  theirAside: their != null && sameLength(track.length, their.length) == false
      ? their.length
      : null,
  only: their == null ? OnlyOn.oldLink : null,
);

/// [own] with those of [theirs] no place names, each after the line its
/// neighbor before it is on.
List<ItemLine> _merged({
  required List<ItemLine> own,
  required List<int?> places,
  required List<ItemLine> theirs,
}) {
  final after = <int, List<ItemLine>>{};
  var at = -1;
  for (final (place, line) in theirs.indexed) {
    final mine = places.indexOf(place);
    if (mine >= 0) {
      at = mine;
    } else {
      after.putIfAbsent(at, () => []).add(line);
    }
  }
  return [
    ...?after[-1],
    for (final (i, line) in own.indexed) ...[line, ...?after[i]],
  ];
}

/// The lines with every long run of matching ones cut short: its first
/// stays, and its last when something follows.
List<DetailLine> _collapsed(List<ItemLine> lines) {
  final out = <DetailLine>[];
  var from = 0;
  while (from < lines.length) {
    var to = from;
    while (to < lines.length && lines[to].matches) {
      to++;
    }
    if (to == from) {
      out.add(lines[from++]);
      continue;
    }
    final tail = to < lines.length ? 1 : 0;
    final hidden = to - from - 1 - tail;
    if (hidden < 2) {
      out.addAll(lines.sublist(from, to));
    } else {
      out
        ..add(lines[from])
        ..add(MatchingLine(hidden))
        ..addAll(lines.sublist(to - tail, to));
    }
    from = to;
  }
  return out;
}

List<DetailLine> _seasonLines(
  List<SeenSeason> own,
  List<SeenSeason>? theirs,
  String Function(DateTime day) day,
) {
  final compared = own.isNotEmpty && (theirs?.isNotEmpty ?? false);
  SeenSeason? of(List<SeenSeason>? seasons, int number) =>
      seasons?.where((s) => s.number == number).firstOrNull;
  // The specials last, as they are listed nowhere else first.
  final numbers =
      {
        for (final season in own) season.number,
        for (final season in theirs ?? const <SeenSeason>[]) season.number,
      }.toList()..sort(
        (a, b) =>
            a == 0 || b == 0 ? (a == 0 ? 1 : 0) - (b == 0 ? 1 : 0) : a - b,
      );
  return [
    for (final number in numbers)
      _seasonLine(of(own, number), of(theirs, number), day, compared: compared),
  ];
}

SeasonLine _seasonLine(
  SeenSeason? own,
  SeenSeason? their,
  String Function(DateTime day) day, {
  required bool compared,
}) {
  final season = (own ?? their)!;
  ItemLine line(SeenEpisode e, {OnlyOn? only}) => ItemLine(
    number: e.number,
    title: e.title ?? 'Episode ${e.number}',
    aside: e.aired == null ? null : day(e.aired!),
    only: only,
  );
  final List<DetailLine> episodes;
  if (own == null ||
      their == null ||
      own.episodes.isEmpty ||
      their.episodes.isEmpty) {
    // One side alone, or one read from the library, which knows no
    // episodes: there is nothing to compare them with.
    final known = season.episodes.isEmpty ? their ?? season : season;
    episodes = [for (final e in known.episodes) line(e)];
  } else {
    final places = [
      for (final e in own.episodes)
        switch (sameEpisode(e, their)) {
          final same? => their.episodes.indexOf(same),
          null => null,
        },
    ];
    episodes = _collapsed(
      _merged(
        own: [
          for (final (i, e) in own.episodes.indexed)
            switch (places[i]) {
              final place? => ItemLine(
                number: e.number,
                title: line(e).title,
                aside: line(e).aside,
                theirAside: switch (their.episodes[place].aired) {
                  final aired?
                      when e.aired != null && day(aired) != day(e.aired!) =>
                    day(aired),
                  _ => null,
                },
              ),
              null => line(e, only: OnlyOn.oldLink),
            },
        ],
        places: places,
        theirs: [
          for (final e in their.episodes) line(e, only: OnlyOn.replacement),
        ],
      ),
    );
  }
  final (count, theirCount) = (
    season.episodes.length,
    their?.episodes.length ?? 0,
  );
  return SeasonLine(
    number: season.number,
    year: season.episodes.map((e) => e.aired?.year).nonNulls.firstOrNull,
    count: count == 0 ? theirCount : count,
    theirCount: count > 0 && theirCount > 0 && theirCount != count
        ? theirCount
        : null,
    only: !compared
        ? null
        : own == null
        ? OnlyOn.replacement
        : their == null
        ? OnlyOn.oldLink
        : null,
    episodes: episodes,
  );
}

List<FactLine> _factRows(
  LinkSnapshot last,
  LinkSnapshot? their,
  MediaType type,
) {
  String? list(List<String> items) => items.isEmpty ? null : items.join(', ');
  List<(String, String?)> of(LinkSnapshot side) {
    final runtime = side.runtime == null ? null : '${side.runtime} min';
    return switch (type) {
      MediaType.movies => [
        ('Runtime', runtime),
        ('Director', side.director),
        ('Cast', list(side.cast)),
        ('IMDb ID', side.imdb),
      ],
      MediaType.shows => [('IMDb ID', side.imdb)],
      MediaType.anime => [
        ('Runtime', runtime),
        ('Studio', side.creator),
        ('MyAnimeList ID', side.mal?.toString()),
      ],
      MediaType.games => [
        ('Developer', side.developer),
        ('Platforms', list(side.platforms)),
      ],
      MediaType.books => [
        ('Pages', side.pages?.toString()),
        ('Publisher', side.publisher),
        ('Edition', side.edition),
        ('ISBN', side.isbn),
      ],
      MediaType.music => [('Album', side.album), ('Length', side.length)],
    };
  }

  final (own, theirs) = (of(last), their == null ? null : of(their));
  return [
    for (final (i, (label, value)) in own.indexed)
      if ((value, theirs?[i].$2) case (final value, final other)
          when value != null || other != null)
        FactLine(
          label,
          (value ?? other)!,
          theirs: value != null && other != null && !sameText(value, other)
              ? other
              : null,
        ),
  ];
}

// The evidence.

/// Whether both records name the same IMDb title.
bool sameImdb(LinkSnapshot last, LinkSnapshot their) =>
    last.imdb != null && last.imdb == their.imdb;

/// "12 of 12 tracks match. The replacement has 3 extra tracks.", "Both
/// seasons match. The replacement adds a special.": what speaks for the
/// replacement.
String linkEvidence(Entry entry, LinkSnapshot last, LinkSnapshot their) {
  final said = <String>[
    if (sameImdb(last, their))
      'Same IMDb ID.'
    else if (last.mal != null && last.mal == their.mal)
      'Same MyAnimeList ID.'
    else if (last.isbn != null && last.isbn == their.isbn)
      'Same ISBN.',
  ];
  if (last.tracks.isNotEmpty && their.tracks.isNotEmpty) {
    final fit = fitTracks(last.tracks, their.tracks);
    final matched = fit.matched;
    if (fit.byDisc) {
      final (said: discs, :extra) = discEvidence(
        last.tracks.map((track) => track.disc),
        fit,
        'the replacement',
      );
      said.addAll(discs);
      if (extra != null) said.add('$extra.');
    } else {
      final all = last.tracks.length;
      said.add(
        all == 1
            ? 'The one track ${matched == 1 ? 'matches' : 'does not match'}.'
            : '$matched of $all tracks match.',
      );
    }
    // On the discs both have: a whole disc more is said as one.
    final more =
        their.tracks.where((t) => !fit.extra.contains(t.disc ?? 1)).length -
        matched;
    if (more > 0) {
      said.add('The replacement has ${countOf(more, 'extra track')}.');
    }
  }
  said.addAll(_seasonEvidence(last, their));
  if (said.isNotEmpty) return said.join(' ');

  bool same(String? a, String? b) => a != null && b != null && sameText(a, b);
  final year = last.released?.year;
  final alike = [
    if (sameText(last.title, their.title)) 'title',
    if (same(last.creator, their.creator))
      switch (entry.type) {
        MediaType.books => 'author',
        MediaType.music => 'artist',
        MediaType.games => 'developer',
        MediaType.anime => 'studio',
        MediaType.movies => 'director',
        MediaType.shows => 'creator',
      },
    if (year != null && year == their.released?.year) 'year',
  ];
  return switch (alike) {
    [] => 'The nearest ${linkNoun(entry)} Libri found.',
    [final one] => 'Same $one.',
    [...final rest, final last] => 'Same ${rest.join(', ')} and $last.',
  };
}

List<String> _seasonEvidence(LinkSnapshot last, LinkSnapshot their) {
  SeenSeason? of(LinkSnapshot side, int number) =>
      side.seasons.where((s) => s.number == number).firstOrNull;
  final own = [
    for (final season in last.seasons)
      if (season.number > 0 && season.episodes.isNotEmpty) season,
  ];
  if (own.isEmpty || their.episodeCount == 0) return const [];
  final matched = own.where((season) {
    final same = of(their, season.number);
    return same != null &&
        same.episodes.length == season.episodes.length &&
        season.episodes.every((e) => sameEpisode(e, same) != null);
  }).length;
  final all = own.length;
  final seasons = their.seasons
      .where((s) => s.number > 0 && of(last, s.number) == null)
      .length;
  final specials = their.specials - last.specials;
  String more(int count, String what) =>
      count == 1 ? 'a $what' : countOf(count, what);
  final adds = [
    if (seasons > 0) more(seasons, 'season'),
    if (specials > 0) more(specials, 'special'),
  ];
  return [
    switch (all) {
      1 => 'The one season ${matched == 1 ? 'matches' : 'does not match'}.',
      2 when matched == 2 => 'Both seasons match.',
      _ when matched == all => 'All $all seasons match.',
      _ => '$matched of $all seasons match.',
    },
    if (adds.isNotEmpty) 'The replacement adds ${adds.join(' and ')}.',
  ];
}

/// What a type calls one of its titles in a sentence: "this album".
String linkNoun(Entry entry) => switch (entry.type) {
  MediaType.movies => 'movie',
  MediaType.shows => 'show',
  MediaType.books => 'book',
  MediaType.games => 'game',
  MediaType.music => entry.kind == EntryKind.song ? 'song' : 'album',
  MediaType.anime => 'anime',
};

/// The name of the source behind a lookup id.
String linkSourceName(String source) =>
    switch (LookupMatch.providerOf(source)) {
      'tmdb' => 'TMDB',
      'igdb' => 'IGDB',
      'anilist' => 'AniList',
      'deezer' => 'Deezer',
      'openlibrary' => 'Open Library',
      'googlebooks' => 'Google Books',
      'itunes' when source.split(':').length > 2 => 'Apple Music',
      'itunes' => 'Apple Books',
      _ => 'The source',
    };
