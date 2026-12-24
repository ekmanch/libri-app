import '../lookup/announced.dart';
import '../lookup/check_day_store.dart';
import '../lookup/lookup_failure.dart';
import '../lookup/lookup_match.dart';
import '../lookup/lookup_service.dart';
import '../lookup/lookup_source.dart';
import '../lookup/movie_dates.dart';
import '../lookup/series_service.dart';
import '../lookup/text_clean.dart';
import '../models/creator_names.dart';
import '../models/entry.dart';
import '../models/follow_kind.dart';
import '../models/library.dart';
import '../models/media_type.dart';
import '../models/tag_category.dart';
import 'check_control.dart';
import 'creator_check.dart';
import 'creator_lookup.dart';
import 'follows.dart';
import 'series_evidence.dart';

/// The check of followed series across types (DESIGN.md 10c; owner's
/// decision, 2026-11-29, after Blade Runner 2099, a show, never appeared
/// for the two Blade Runner movies in the library): the series check asks
/// for a series' parts through the lookup of its own type, and a TMDB
/// collection holds movies only, so a show, game or book of a followed
/// movie series could never come up. For every followed series this check
/// searches the other types by the series' name and keeps the hits named
/// after it ([namesSeries]) that something else says are of it too
/// ([belongsToSeries]: a name alone is no evidence), that are still ahead
/// or out within the last month, and are not a part of the series, in the
/// library or marked Not interested. They go into [releases] beside the creator check's, with
/// the kind [FollowKind.series] and the series where a creator would be,
/// for Library › Coming soon: Discover tab. A found book is kept only when
/// it has an edition in the languages the owner reads, dated by that
/// edition, as the creator check's are. Nothing is written to
/// `library.json`.
///
/// Offline or rate limited, the lookups are not asked further and the day
/// is not recorded, so the next open takes it up again; what was recorded
/// for the series not asked stays.
class FranchiseCheck {
  FranchiseCheck({
    required this.series,
    required this.releases,
    required this.store,
    MovieDateStore? movieDates,
  }) : movieDates = movieDates ?? MemoryMovieDateStore();

  /// The series' stored lists say what is already a part.
  final SeriesService series;

  /// The creator check's record, which this check shares.
  final FoundReleaseStore releases;
  final CheckDayStore store;

  /// A found movie's dates by kind go here, as the creator check's do.
  final MovieDateStore movieDates;

  LookupService get lookups => series.lookups;

  /// The types a series' name is searched in, its own left out.
  static const searchedTypes = [
    MediaType.movies,
    MediaType.shows,
    MediaType.games,
    MediaType.books,
  ];

  /// How many of a search's hits are read.
  static const searchLimit = 20;

  /// The shortest series name that is searched, in letters and digits.
  static const shortestName = 4;

  bool _running = false;

  /// Whether a series named [name] is searched at all: its name, as a
  /// title is compared, has at least [shortestName] letters and is not one
  /// everyday word, which half the titles of a catalog would hold ("It",
  /// "Up", "Cars", "Home").
  static bool isSearched(String name) {
    final words = titleWords(seriesDisplayName(name));
    if (words.join().length < shortestName) return false;
    return words.length > 1 || !_commonWords.contains(words.single);
  }

  /// Whether the follow of a series is one this check asks about.
  static bool isAsked(Follow follow) =>
      follow.kind == FollowKind.series &&
      follow.followed &&
      isSearched(follow.name);

  /// Whether [title] is named after the series [name]: its words, as a
  /// title is compared ([titleWords]), hold the name's words in a row, so
  /// "Blade Runner 2099" is of "Blade Runner" and "Dune: Prophecy" of
  /// "Dune", while "Duneland" and "Runner Blade" are of neither.
  static bool namesSeries(String title, String name) {
    final words = titleWords(title);
    final wanted = titleWords(seriesDisplayName(name));
    if (wanted.isEmpty) return false;
    for (var i = 0; i + wanted.length <= words.length; i++) {
      var same = true;
      for (var j = 0; j < wanted.length && same; j++) {
        same = words[i + j] == wanted[j];
      }
      if (same) return true;
    }
    return false;
  }

  /// Runs the check when it is due today (always with [force]: Check now)
  /// over the followed series of [follows], or with [include] only those it
  /// says; the rest keep what was recorded for them. [notInterested] are
  /// the keys the owner hid (`AppSettings.notInterested`), [languages] the
  /// ones the owner reads, for the books found, and [platform] the default
  /// platform, for the games. [control] hears of each
  /// series asked and can stop the run, which then records no day.
  Future<CreatorCheckResult> run(
    Library library,
    Follows follows,
    DateTime now, {
    bool force = false,
    bool Function(Follow follow)? include,
    Set<String> notInterested = const {},
    Set<String> languages = const {},
    String? platform,
    CheckControl? control,
  }) async {
    const nothing = (wrote: false, found: 0);
    if (_running) return nothing;
    final today = DateTime(now.year, now.month, now.day);
    if (!force && !checkDueOn(await store.lastRun(), now)) return nothing;
    final ctl = control ?? CheckControl.none;
    _running = true;
    try {
      final recorded = await releases.read();
      final others = [
        for (final r in recorded)
          if (!r.isFranchise) r,
      ];
      final kept = <String, List<FoundRelease>>{};
      for (final r in recorded) {
        if (r.isFranchise) kept.putIfAbsent(r.creatorId, () => []).add(r);
      }
      final owned = {for (final e in library.entries) ?e.source};
      final dates = Map.of(await movieDates.read());
      var datesChanged = false;
      bool isKept(LookupMatch m) =>
          isRecentOrAhead(m.released, today) ||
          isRecentOrAhead(dates[m.source]?.digital, today);
      var complete = true;
      var found = 0;

      final asked = follows.of(FollowKind.series).where(isAsked).toList();
      for (final f in asked) {
        if (include != null && !include(f)) continue;
        if (ctl.cancelled) {
          complete = false;
          break;
        }
        final parts = [for (final id in f.entryIds) ?library.entryById(id)];
        if (parts.isEmpty) continue;
        final name = seriesDisplayName(f.name);
        final listed = await _listedParts(parts);
        var facts = _factsOf(library, parts, name, listed.titles);
        var askedMakers = false;
        // Whether [m] is of the series, by more than its name. Who made the
        // series is asked of its own lookup only when a title needs it.
        Future<bool> isOfSeries(LookupSource source, LookupMatch m) async {
          final title = await _evidence(source, m);
          if (belongsToSeries(title, facts)) return true;
          if (askedMakers) return false;
          facts = facts.withMakers(await _makersOf(parts));
          askedMakers = true;
          return belongsToSeries(title, facts);
        }

        final before = {for (final r in kept[f.id] ?? const []) r.key};
        final seen = <String>{};
        final hits = <LookupMatch>[];
        var answered = true;
        try {
          for (final type in searchedTypes) {
            if (type == parts.first.type) continue;
            for (final source in lookups.sourcesFor(type)) {
              List<LookupMatch> matches;
              try {
                matches = await source.search(
                  name,
                  type: type,
                  limit: searchLimit,
                );
              } on PartialLookupException catch (e) {
                // Books are two lookups: what answered counts, and the day
                // runs again for the one that did not.
                matches = e.matches;
                complete = false;
              }
              for (final m in matches) {
                if (m.type != type || !namesSeries(m.title, name)) continue;
                // Without a date only a game that is to come to the owner's
                // platform is listed ([Announced]).
                final game = type == MediaType.games
                    ? Announced.ofGame(m, platform)
                    : null;
                if (game?.stage == Stage.canceled) continue;
                final undated = game?.isListed(Via.name, game: true) ?? false;
                if (m.released == null
                    ? !undated
                    : !isRecentOrAhead(m.released, today)) {
                  continue;
                }
                if (owned.contains(m.source) ||
                    listed.sources.contains(m.source) ||
                    notInterested.contains(m.source)) {
                  continue;
                }
                if (!seen.add(m.source)) continue;
                LookupMatch? hit = m;
                if (type == MediaType.books && languages.isNotEmpty) {
                  final edition = await source.editionRelease(
                    m.source,
                    languages: languages,
                  );
                  if (edition != null) {
                    if (!edition.inLanguages) continue;
                    hit = m.copyWith(released: edition.released ?? m.released);
                  }
                } else if (game != null) {
                  hit = switch (game.released) {
                    final released? => m.copyWith(released: released),
                    null => undated ? m.copyWith(undated: true) : null,
                  };
                } else if (type == MediaType.movies) {
                  final found = await source.movieDates(m.source);
                  if (found != null && !found.isEmpty) {
                    if (dates[m.source] != found) datesChanged = true;
                    dates[m.source] = found;
                    hit = m.copyWith(released: found.first);
                  }
                }
                if (hit == null || (hit.released != null && !isKept(hit))) {
                  continue;
                }
                if (await isOfSeries(source, hit)) hits.add(hit);
              }
            }
          }
        } on LookupException catch (e) {
          // The series stays as it was recorded. Offline or rate limited,
          // nothing more is asked this run; a server error leaves the day
          // to run again; a bad answer is nothing learned.
          answered = false;
          if (e.failure == LookupFailure.offline ||
              e.failure == LookupFailure.rateLimited) {
            complete = false;
            break;
          }
          if (e.isTransient) complete = false;
        }
        ctl.tick();
        if (!answered) continue;
        kept[f.id] = [
          for (final m in hits)
            FoundRelease(
              kind: FollowKind.series,
              creatorId: f.id,
              creatorName: f.name,
              match: m,
              foundOn: _foundOn(recorded, m.source) ?? now,
            ),
        ];
        found += kept[f.id]!.where((r) => !before.contains(r.key)).length;
      }

      // The series' own first, as the creator check writes the record; a
      // series no longer followed or no longer searched loses its rows, and
      // what has been out for more than a month goes.
      final mine = [
        for (final f in asked)
          for (final r in kept[f.id] ?? const <FoundRelease>[])
            if (r.match.released == null || isKept(r.match)) r,
      ];
      final next = [...mine, ...others];
      final wrote = !_sameList(next, recorded);
      if (wrote) await releases.write(next);
      if (datesChanged) await movieDates.write(dates);
      if (complete) await store.recordRun(today);
      return (wrote: wrote, found: found);
    } finally {
      _running = false;
    }
  }

  /// The lookup ids and the titles of the parts the series of [parts] is
  /// known to have, from the list the series check stored (never asked for
  /// here), so a part is not found a second time as a title named after its
  /// series.
  Future<({Set<String> sources, List<String> titles})> _listedParts(
    List<Entry> parts,
  ) async {
    final source = _sourceOf(parts);
    final stored = source == null ? null : await series.store.read(source);
    final listed = stored?.series.parts ?? const [];
    return (
      sources: {for (final p in listed) ?p.source},
      titles: [for (final p in listed) p.title],
    );
  }

  /// The part the lookup knows best: one linked to it, else the first.
  static Entry _leadOf(List<Entry> parts) =>
      parts.firstWhere((e) => e.source != null, orElse: () => parts.first);

  String? _sourceOf(List<Entry> parts) {
    final lead = _leadOf(parts);
    return lead.source ?? series.resolver.cachedSource(lead);
  }

  /// What the library says of a followed series: its parts' titles, with
  /// those the lookup lists ([listed]), and who they are by, from the
  /// creator field and the tags for people and studios.
  static SeriesFacts _factsOf(
    Library library,
    List<Entry> parts,
    String name,
    List<String> listed,
  ) {
    const made = {
      TagCategory.authors,
      TagCategory.directors,
      TagCategory.studios,
      TagCategory.actors,
    };
    return SeriesFacts(
      name: name,
      type: parts.first.type,
      parts: [for (final e in parts) e.title, ...listed],
      makers: {
        for (final e in parts) ...[
          ...splitCreators(e.creator ?? ''),
          for (final tag in e.tags)
            if (library.categoriesOn(e, tag).any(made.contains))
              tagDisplayName(tag, library),
        ],
      }.toList(),
    );
  }

  /// What the lookup says of [match]; the match alone when it has no such
  /// record.
  static Future<TitleFacts> _evidence(
    LookupSource source,
    LookupMatch match,
  ) async {
    try {
      return await source.evidence(match);
    } on LookupException catch (e) {
      if (_isNoAnswer(e)) rethrow;
      return TitleFacts.of(match);
    }
  }

  /// Who made the series of [parts], by its own lookup's record of one.
  Future<List<String>> _makersOf(List<Entry> parts) async {
    final lead = _leadOf(parts);
    final id = _sourceOf(parts);
    final source = id == null ? null : lookups.sourceOf(id);
    if (id == null || source == null) return const [];
    final match = LookupMatch(type: lead.type, title: lead.title, source: id);
    try {
      return TitleFacts.of(await source.details(match)).people;
    } on LookupException catch (e) {
      if (_isNoAnswer(e)) rethrow;
      return const [];
    }
  }

  /// Whether a failure says nothing for now, so it is asked again.
  static bool _isNoAnswer(LookupException e) =>
      e.failure == LookupFailure.offline ||
      e.failure == LookupFailure.rateLimited ||
      e.isTransient;

  static DateTime? _foundOn(List<FoundRelease> recorded, String source) {
    for (final r in recorded) {
      if (r.isFranchise && r.key == source) return r.foundOn;
    }
    return null;
  }

  static bool _sameList(List<FoundRelease> a, List<FoundRelease> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Everyday words a series can be named with on their own, which a search
/// finds in the titles of things that have nothing to do with it: a series
/// named with just one of them is not searched ([FranchiseCheck.isSearched]).
/// A name of several words, or a word that is not here ("Dune", "Alien",
/// "Halo"), is.
const _commonWords = {
  'after',
  'alone',
  'angel',
  'angels',
  'away',
  'baby',
  'back',
  'beast',
  'before',
  'best',
  'big',
  'black',
  'blood',
  'blue',
  'body',
  'bones',
  'book',
  'born',
  'boys',
  'brother',
  'brothers',
  'cars',
  'child',
  'children',
  'city',
  'cold',
  'crash',
  'dark',
  'day',
  'days',
  'dead',
  'death',
  'doctor',
  'down',
  'dream',
  'dreams',
  'earth',
  'empire',
  'end',
  'evil',
  'eyes',
  'face',
  'fall',
  'family',
  'fear',
  'fire',
  'first',
  'five',
  'four',
  'free',
  'friends',
  'frozen',
  'game',
  'games',
  'ghost',
  'ghosts',
  'girl',
  'girls',
  'gold',
  'gone',
  'good',
  'great',
  'green',
  'hard',
  'heart',
  'heat',
  'hero',
  'heroes',
  'high',
  'home',
  'hope',
  'house',
  'hunter',
  'hunters',
  'inside',
  'island',
  'king',
  'kings',
  'land',
  'last',
  'legend',
  'legends',
  'life',
  'light',
  'little',
  'lost',
  'love',
  'magic',
  'monster',
  'monsters',
  'moon',
  'mother',
  'night',
  'nights',
  'nine',
  'nothing',
  'ocean',
  'once',
  'only',
  'origin',
  'origins',
  'over',
  'paradise',
  'planet',
  'power',
  'queen',
  'rain',
  'rise',
  'river',
  'road',
  'room',
  'saga',
  'school',
  'secret',
  'secrets',
  'seven',
  'shadow',
  'shadows',
  'ship',
  'silence',
  'sister',
  'sisters',
  'snow',
  'soul',
  'souls',
  'speed',
  'star',
  'stars',
  'stone',
  'storm',
  'story',
  'summer',
  'taken',
  'them',
  'they',
  'this',
  'three',
  'time',
  'together',
  'town',
  'twins',
  'under',
  'undead',
  'universe',
  'want',
  'water',
  'white',
  'wild',
  'wind',
  'winter',
  'wish',
  'witch',
  'wolf',
  'wolves',
  'woman',
  'women',
  'world',
  'year',
  'years',
  'young',
  'zero',
};
