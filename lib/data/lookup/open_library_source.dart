import '../models/follow_kind.dart';
import '../models/media_type.dart';
import '../upcoming/creator_lookup.dart';
import '../upcoming/creator_status.dart';
import '../models/released.dart';
import '../models/season.dart';
import '../models/series.dart';
import 'book_match.dart';
import 'google_books.dart';
import 'http_lookup_source.dart';
import 'iso_languages.dart';
import 'itunes_books.dart';
import 'itunes_music.dart';
import 'lookup_failure.dart';
import 'lookup_match.dart';
import 'lookup_source.dart';
import 'movie_dates.dart';
import 'public_rating.dart';
import 'text_clean.dart';
import 'wikidata_series.dart';

/// Books, from Open Library and Apple Books together. Open Library issues
/// the ids, "openlibrary:OL45804W" (the work, never an edition), and gives
/// the year (the first publication's, see [firstPublishYear]), the author,
/// the subjects and the page count (the median of the editions'). Apple
/// ([apple]) is asked in parallel: it finds the books Open Library does not
/// have yet, which keep its id, "itunes:6756269989", and gives every book
/// its description and cover, preferred to Open Library's. A book both
/// have is one row with Open Library's id. Each field falls back to the
/// other source ([withApple], [withOpenLibrary]). Google Books ([google])
/// is read by id only, for the "googlebooks:" ids stored while it was a
/// search source. One source failing never fails a lookup the other
/// answered. A book's series (Library › Book in a long series) comes from
/// Wikidata ([wikidata]) by title and author, else from a volume number in
/// the title ("Berserk, Vol. 43"); the volumes of such a series are then
/// Open Library's works of that name by that author.
class OpenLibrarySource extends HttpLookupSource implements CreatorLookup {
  OpenLibrarySource(
    super.client, {
    this.apple,
    this.google,
    this.wikidata,
    Uri? baseUrl,
    Uri? coversUrl,
    super.timeout,
  }) : _baseUrl = baseUrl ?? Uri.https('openlibrary.org'),
       _coversUrl = coversUrl ?? Uri.https('covers.openlibrary.org'),
       super(minGap: const Duration(milliseconds: 500));

  final ITunesBooks? apple;
  final GoogleBooks? google;
  final WikidataSeries? wikidata;

  /// How many works are read when listing a series' volumes by name.
  static const volumesLimit = 100;

  /// How many of a work's editions are read for their languages and dates.
  static const editionsLimit = 100;
  final Uri _baseUrl;
  final Uri _coversUrl;

  /// `editions.cover_i` is the cover of the edition that best matches the
  /// query, an English one when there is one (`lang=en` below); the work's
  /// own `cover_i` can be any edition's, a Spanish "Rey de las ratas" for
  /// "King Rat".
  static const _fields =
      'key,title,author_name,first_publish_year,publish_year,cover_i,subject,'
      'number_of_pages_median,language,editions,editions.cover_i,'
      'editions.key,editions.format,editions.publish_date';

  @override
  String get id => 'openlibrary';

  @override
  String get name => 'Open Library';

  @override
  Set<MediaType> get types => const {MediaType.books};

  @override
  bool issued(String source) =>
      super.issued(source) || _isApple(source) || _isGoogle(source);

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'User-Agent': userAgent,
  };

  Future<Map<String, Object?>> _get(
    String path, [
    Map<String, String>? q,
  ]) async {
    final response = await send(
      () => client.get(
        _baseUrl.replace(path: path, queryParameters: q),
        headers: _headers,
      ),
    );
    check(response);
    return decodeObject(response);
  }

  /// "-M" for a row (180 px wide), "-L" for the cache (500 px wide).
  String _cover(int coverId, String size) =>
      _coversUrl.replace(path: '/b/id/$coverId$size.jpg').toString();

  LookupMatch? _match(Map<String, Object?> doc) {
    final key = stringAt(doc, 'key');
    final title = stringAt(doc, 'title');
    if (key == null || title == null) return null;
    final workId = key.split('/').last;
    final authors = [
      for (final a in doc['author_name'] as List? ?? const []) '$a',
    ];
    final first = doc['first_publish_year'];
    final year =
        firstPublishYear([
          for (final y in doc['publish_year'] as List? ?? const [])
            if (y is num) y.toInt(),
        ]) ??
        (first is num ? first.toInt() : null);
    // A work's languages are its editions' (translations included), so only
    // a work in one language says which it was written in.
    final languages = {
      for (final l in doc['language'] as List? ?? const []) '$l',
    };
    final editions = doc['editions'] as Map<String, Object?>? ?? const {};
    final editionDoc = objectsAt(editions, 'docs').firstOrNull;
    final editionCover = editionDoc?['cover_i'];
    // The cover is the edition's when it has one; then the edition's own id
    // finds that image again (Add / edit entry › Pick a cover).
    final fromEdition = editionCover is num && editionCover > 0;
    final coverId = fromEdition ? editionCover : doc['cover_i'];
    final editionId = fromEdition
        ? stringAt(editionDoc!, 'key')?.split('/').last
        : null;
    final editionDate = fromEdition
        ? (editionDoc!['publish_date'] as List?)?.firstOrNull
        : null;
    final editionYear = RegExp(r'\d{4}').firstMatch('${editionDate ?? ''}');
    final format = fromEdition
        ? (editionDoc!['format'] as List?)?.firstOrNull
        : null;
    final pages = doc['number_of_pages_median'];
    return LookupMatch(
      type: MediaType.books,
      title: title,
      source: 'openlibrary:$workId',
      released: year == null ? null : Released(year),
      creator: authors.isEmpty ? null : authors.join(', '),
      tags: [
        for (final s
            in (doc['subject'] as List? ?? const [])
                .map((s) => '$s')
                .where(isTagLike)
                .take(maxBookTags))
          s,
      ],
      pages: pages is num && pages > 0 ? pages.toInt() : null,
      language: languages.length == 1 ? languages.single : null,
      languages: languages.toList()..sort(),
      coverUrl: coverId is num && coverId > 0
          ? _cover(coverId.toInt(), '-M')
          : null,
      largeCoverUrl: coverId is num && coverId > 0
          ? _cover(coverId.toInt(), '-L')
          : null,
      coverSource: editionId == null ? null : 'openlibrary:$editionId',
      edition: fromEdition
          ? editionLabel(title, format: format is String ? format : null)
          : null,
      editionYear: editionYear == null
          ? null
          : int.parse(editionYear.group(0)!),
    );
  }

  Future<List<LookupMatch>> _search(
    Map<String, String> query,
    int limit,
  ) async {
    final json = await _get('/search.json', {
      ...query,
      'fields': _fields,
      'lang': 'en',
      'limit': '$limit',
    });
    return [for (final doc in objectsAt(json, 'docs')) ?_match(doc)];
  }

  /// Throws [PartialLookupException] with the hits of the source that
  /// answered when the other did not, so the screen can say some were not
  /// reached rather than that there are no matches.
  @override
  Future<List<LookupMatch>> search(
    String query, {
    required MediaType type,
    int limit = 10,
  }) => searchSteps(query, type: type, limit: limit).last;

  /// An Apple hit shown before Open Library answered is, in the merged
  /// list, the Open Library row of the same book when there is one: Open
  /// Library's year, author and pages with Apple's description and cover,
  /// so picking it needs no second Open Library search.
  @override
  LookupMatch? sameMatch(LookupMatch early, List<LookupMatch> complete) {
    for (final match in complete) {
      if (match.source == early.source) return match;
    }
    for (final match in complete) {
      if (sameBook(match, early)) return match;
    }
    return null;
  }

  /// Apple's hits as soon as Apple answers before Open Library, which can
  /// take ten seconds or more; then both, merged. Picking one of Apple's
  /// hits early still asks Open Library for the year in [details].
  @override
  Stream<List<LookupMatch>> searchSteps(
    String query, {
    required MediaType type,
    int limit = 10,
  }) async* {
    final openLibrary = _search({'q': query}, limit).then(rankByLanguage);
    final appleHits = apple?.search(query, limit: limit);
    if (appleHits != null) {
      final appleFirst = await Future.any([
        _settle(openLibrary).then((_) => false),
        _settle(appleHits).then((_) => true),
      ]);
      if (appleFirst) {
        if (await _settle(appleHits) case final List<LookupMatch> ab
            when ab.isNotEmpty) {
          yield mergeBookHits(const [], ab, limit: limit);
        }
      }
    }
    final (:hits, :failure) = await _both(openLibrary, appleHits, limit);
    if (failure != null) {
      throw PartialLookupException(
        hits,
        failure.failure,
        status: failure.status,
        message: failure.message,
      );
    }
    yield hits;
  }

  /// Whether a work with editions in [languages] (a lookup's codes) has one
  /// in the languages the owner reads ([readingLanguages]); a work whose
  /// languages are not known, or no preference, counts as having one.
  bool inReadingLanguages(Iterable<String> languages) =>
      readingLanguages.isEmpty ||
      languages.isEmpty ||
      languages.any((l) => readingLanguages.contains(isoLanguageCode(l)));

  /// [hits] with the works that have an edition in the languages the owner
  /// reads first, each group in its own order (Add / edit entry › New
  /// entry: pick a match; DESIGN.md 10c).
  List<LookupMatch> rankByLanguage(List<LookupMatch> hits) => [
    for (final hit in hits)
      if (inReadingLanguages(hit.languages)) hit,
    for (final hit in hits)
      if (!inReadingLanguages(hit.languages)) hit,
  ];

  /// No match while one source failed is not a miss: the failure is
  /// thrown, so the cover is asked for again rather than given up on.
  @override
  Future<LookupMatch?> match(
    String title, {
    required MediaType type,
    int? year,
    String? creator,
  }) async {
    final author = creator != null && creator.isNotEmpty ? creator : null;
    final (:hits, :failure) = await _both(
      _search({'title': title, 'author': ?author}, 5),
      apple?.searchTitle(title, author: author, limit: 5),
      10,
    );
    final hit = _pick(hits, title, year: year, author: author);
    if (hit == null && failure != null) throw failure;
    return hit;
  }

  static LookupMatch? _pick(
    List<LookupMatch> hits,
    String title, {
    required int? year,
    required String? author,
  }) {
    final same = hits.where((h) => sameTitle(h.title, title)).toList();
    if (year != null) {
      for (final hit in same) {
        if (hit.released?.year == year) return hit;
      }
    }
    // The same title by the same author is the same book whatever year the
    // library recorded; without an author, only an exact year is sure.
    if (author != null && same.isNotEmpty) return same.first;
    return year == null && same.isNotEmpty ? same.first : null;
  }

  /// Both searches at once, merged by [mergeBookHits], with the failure of
  /// the one that did not answer. Throws when neither answered (Open
  /// Library's failure; without Apple, whenever Open Library fails).
  Future<({List<LookupMatch> hits, LookupException? failure})> _both(
    Future<List<LookupMatch>> openLibrary,
    Future<List<LookupMatch>>? apple,
    int limit,
  ) async {
    final [ol, ab] = await Future.wait([
      _settle(openLibrary),
      apple == null
          ? Future<Object>.value(const <LookupMatch>[])
          : _settle(apple),
    ]);
    switch ((ol, ab)) {
      case (List<LookupMatch> ol, List<LookupMatch> ab):
        return (hits: mergeBookHits(ol, ab, limit: limit), failure: null);
      case (List<LookupMatch> ol, LookupException ab):
        return (hits: mergeBookHits(ol, const [], limit: limit), failure: ab);
      case (LookupException ol, List<LookupMatch> ab) when apple != null:
        return (hits: mergeBookHits(const [], ab, limit: limit), failure: ol);
      case (LookupException ol, _):
        throw ol;
    }
    throw StateError('unreachable');
  }

  /// The hits, or the failure as a [LookupException]; so neither search's
  /// failure goes unhandled while the other is awaited.
  static Future<Object> _settle(Future<List<LookupMatch>> hits) =>
      hits.then<Object>(
        (h) => h,
        onError: (Object e) => e is LookupException
            ? e
            : LookupException(LookupFailure.other, message: '$e'),
      );

  /// One list from both sources' hits: each Open Library hit keeps its place
  /// and takes Apple's record of the same book ([sameBook], [withApple]);
  /// Apple's other hits take turns with Open Library's, so a long Open
  /// Library list cannot push out the book only Apple has. At most [limit].
  static List<LookupMatch> mergeBookHits(
    List<LookupMatch> openLibrary,
    List<LookupMatch> apple, {
    int? limit,
  }) {
    final ol = [...openLibrary];
    final onlyApple = <LookupMatch>[];
    for (final hit in apple) {
      final i = ol.indexWhere((o) => sameBook(o, hit));
      if (i >= 0) {
        ol[i] = withApple(ol[i], hit);
      } else if (!onlyApple.any((o) => sameBook(o, hit))) {
        onlyApple.add(hit);
      }
    }
    final out = <LookupMatch>[];
    for (var i = 0; i < ol.length || i < onlyApple.length; i++) {
      if (i < ol.length) out.add(ol[i]);
      if (i < onlyApple.length) out.add(onlyApple[i]);
    }
    return limit == null ? out : out.take(limit).toList();
  }

  /// [match] with Apple's record of the same book: Apple's description and
  /// cover, when it has them, replace what [match] has; its year, author
  /// and genres fill gaps only.
  static LookupMatch withApple(LookupMatch match, LookupMatch? apple) {
    if (apple == null) return match;
    return match.copyWith(
      released: match.released ?? apple.released,
      releasedFromEbook: match.released == null
          ? apple.releasedFromEbook
          : match.releasedFromEbook,
      creator: match.creator ?? apple.creator,
      description: apple.description.isNotEmpty ? apple.description : null,
      tags: match.tags.isEmpty && apple.tags.isNotEmpty ? apple.tags : null,
      pages: match.pages ?? apple.pages,
      coverUrl: apple.coverUrl,
      largeCoverUrl: apple.coverUrl == null
          ? null
          : apple.largeCoverUrl ?? apple.coverUrl,
      coverSource: apple.coverUrl == null ? null : apple.source,
      edition: apple.coverUrl == null ? null : apple.edition,
    );
  }

  /// [match] (an Apple or Google hit) with Open Library's record of the
  /// same book: Open Library's year, author and page count, when it has
  /// them, replace what [match] has; its description, cover and subjects
  /// fill gaps only.
  static LookupMatch withOpenLibrary(LookupMatch match, LookupMatch? ol) {
    if (ol == null) return match;
    return match.copyWith(
      released: ol.released,
      releasedFromEbook: ol.released == null ? null : false,
      creator: ol.creator,
      pages: ol.pages,
      description: match.description.isEmpty && ol.description.isNotEmpty
          ? ol.description
          : null,
      tags: match.tags.isEmpty && ol.tags.isNotEmpty ? ol.tags : null,
      coverUrl: match.coverUrl == null ? ol.coverUrl : null,
      largeCoverUrl: match.coverUrl == null && match.largeCoverUrl == null
          ? ol.largeCoverUrl
          : null,
      coverSource: match.coverUrl == null && ol.coverUrl != null
          ? ol.coverFrom
          : null,
    );
  }

  /// [match] with the fields it lacks taken from [other]; nothing it has is
  /// replaced.
  static LookupMatch _fillGaps(LookupMatch match, LookupMatch? other) {
    if (other == null) return match;
    return match.copyWith(
      released: match.released == null ? other.released : null,
      releasedFromEbook: match.released == null
          ? other.releasedFromEbook
          : null,
      creator: match.creator == null ? other.creator : null,
      description: match.description.isEmpty ? other.description : null,
      tags: match.tags.isEmpty ? other.tags : null,
      pages: match.pages == null ? other.pages : null,
      coverUrl: match.coverUrl == null ? other.coverUrl : null,
      largeCoverUrl: match.coverUrl == null && match.largeCoverUrl == null
          ? other.largeCoverUrl
          : null,
      coverSource: match.coverUrl == null && other.coverUrl != null
          ? other.coverFrom
          : null,
    );
  }

  /// Apple Books' rating by its readers, out of 5 (the desktop's rule,
  /// `public_rating` in libri-kde's `src/lookup/books.rs`): of the entry's
  /// own Apple book, else of a rated edition Apple finds of the same title
  /// whose authors share a name with the entry's. Open Library's average,
  /// out of 5, only when Apple has none or is not in the build: of the
  /// entry's own work, else of the first work found that way. With no
  /// author on the entry a search takes only the same title from the same
  /// year, and with neither nothing is searched for ([ratingAskIsClear]).
  @override
  Future<PublicRating?> publicRating(RatingAsk ask) async {
    final author = ask.creator != null && ask.creator!.isNotEmpty
        ? ask.creator
        : null;
    final source = ask.source;
    final clear = ratingAskIsClear(ask);
    bool same(LookupMatch hit) =>
        sameTitle(hit.title, ask.title) &&
        (author != null
            ? shareAuthor(hit.creator, author)
            : ask.year != null && hit.released?.year == ask.year);
    if (apple case final books?) {
      final double? score;
      if (source != null && _isApple(source)) {
        score = await books.ratingOf(source);
      } else if (clear) {
        score = await books.ratingFor(ask.title, author: author, same: same);
      } else {
        score = null;
      }
      if (score != null) {
        return PublicRating(score: score, scale: 5, source: ITunesBooks.name);
      }
    }
    final String? work;
    if (source != null && LookupMatch.providerOf(source) == id) {
      work = source;
    } else if (clear) {
      final hits = await _search({'title': ask.title, 'author': ?author}, 5);
      work = hits.where(same).firstOrNull?.source;
    } else {
      work = null;
    }
    if (work == null) return null;
    final Map<String, Object?> json;
    try {
      json = await _get('/works/${_workId(work)}/ratings.json');
    } on LookupException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
    final summary = json['summary'];
    if (summary is! Map<String, Object?>) return null;
    final average = summary['average'];
    final count = summary['count'];
    if (average is! num || average <= 0 || count is! num || count <= 0) {
      return null;
    }
    return PublicRating(score: average.toDouble(), scale: 5, source: name);
  }

  static String _workId(String source) {
    final parts = source.split(':');
    if (parts.length != 2 || parts[0] != 'openlibrary' || parts[1].isEmpty) {
      throw LookupException(
        LookupFailure.other,
        message: 'not an Open Library id: $source',
      );
    }
    return parts[1];
  }

  /// An Apple Books id; Apple Music's `itunes:album:<id>` is not one.
  static bool _isApple(String source) => ITunesBooks.isBook(source);

  static bool _isGoogle(String source) =>
      LookupMatch.providerOf(source) == GoogleBooks.id;

  ITunesBooks get _apple =>
      apple ??
      (throw const LookupException(
        LookupFailure.notConfigured,
        message: 'no Apple Books',
      ));

  GoogleBooks get _google =>
      google ??
      (throw const LookupException(
        LookupFailure.notConfigured,
        message: 'no Google Books',
      ));

  /// The work record: its description (text or `{"value": text}`) and its
  /// first cover id.
  Future<({String? description, int? coverId, String? title})> _work(
    String source,
  ) async {
    final json = await _get('/works/${_workId(source)}.json');
    final raw = json['description'];
    final description = switch (raw) {
      String text => text,
      Map<String, Object?> value => stringAt(value, 'value'),
      _ => null,
    };
    final covers = [
      for (final c in json['covers'] as List? ?? const [])
        if (c is num && c > 0) c.toInt(),
    ];
    return (
      description: description == null ? null : stripHtml(description),
      coverId: covers.isEmpty ? null : covers.first,
      title: stringAt(json, 'title'),
    );
  }

  /// [hit] with its work's description and cover where it lacks them.
  Future<LookupMatch> _withWork(LookupMatch hit) async {
    final work = await _work(hit.source);
    final coverId = work.coverId;
    return hit.copyWith(
      description: hit.description.isEmpty ? work.description : null,
      coverUrl: hit.coverUrl == null && coverId != null
          ? _cover(coverId, '-M')
          : null,
      largeCoverUrl: hit.largeCoverUrl == null && coverId != null
          ? _cover(coverId, '-L')
          : null,
    );
  }

  /// How many of a work's editions the link check looks through.
  static const _linkEditions = 20;

  /// The work with its `editions`, and its author, date and cover from the
  /// search index; a record of another type ("redirect", "delete") as it
  /// is. Apple's and Google's books are read there.
  @override
  Future<Object?> rawRecord(String source) async {
    if (_isApple(source)) {
      return _apple.rawRecord(source, ITunesMusicSource.defaultStores);
    }
    if (_isGoogle(source)) return _google.rawRecord(source);
    final id = _workId(source);
    final json = await _get('/works/$id.json');
    final type = json['type'];
    if (type is! Map || type['key'] != '/type/work') return json;
    try {
      final editions = await _get('/works/$id/editions.json', {
        'limit': '$_linkEditions',
      });
      json['editions'] = editions['entries'];
    } on LookupException catch (e) {
      // The work was there a moment ago: its editions missing do not say
      // the work is.
      if (e.status != 404) rethrow;
    }
    if (await _byKey(source) case final found?) {
      json['creator'] = found.creator;
      json['released'] = found.released?.toString();
      json[rawCover] = found.cacheCoverUrl;
    }
    return json;
  }

  /// The first of [hits] that is the book [title] by [author] (the same
  /// title alone when no author is known).
  static LookupMatch? _theBook(
    List<LookupMatch> hits,
    String title,
    String? author,
  ) {
    final probe = LookupMatch(
      type: MediaType.books,
      title: title,
      source: '',
      creator: author,
    );
    return hits
        .where(
          (h) =>
              author == null ? sameTitle(h.title, title) : sameBook(h, probe),
        )
        .firstOrNull;
  }

  /// Apple's record of the book [title] (by [author], when known); null
  /// when Apple has none, is not set up, or does not answer.
  Future<LookupMatch?> _appleFill(String title, String? author) async {
    final books = apple;
    if (books == null) return null;
    try {
      final hits = await books.searchTitle(title, author: author, limit: 5);
      return _theBook(hits, title, author);
    } on LookupException {
      return null;
    }
  }

  /// Open Library's record of the book [title] (by [author], when known),
  /// with its work's description and cover when [withWork]; null when it
  /// has none or does not answer.
  Future<LookupMatch?> _openLibraryFill(
    String title,
    String? author, {
    bool withWork = false,
  }) async {
    try {
      final hits = await _search({'title': title, 'author': ?author}, 5);
      final hit = _theBook(hits, title, author);
      if (hit == null || !withWork) return hit;
      return await _withWork(hit);
    } on LookupException {
      return null;
    }
  }

  /// The search index's own record of the work [source]: its title, author
  /// and cover in one request; null when the index lacks it.
  Future<LookupMatch?> _byKey(String source) async {
    final hits = await _search({'q': 'key:/works/${_workId(source)}'}, 1);
    return hits.where((h) => h.source == source).firstOrNull;
  }

  /// An Open Library pick takes Apple's description and cover (the work's
  /// where Apple has none); an Apple pick takes Open Library's year, author
  /// and page count; a Google pick reads its volume, then both. Every pick
  /// then gets its series ([_seriesOf]).
  @override
  Future<LookupMatch> details(LookupMatch match) async {
    final full = await _details(match);
    return full.copyWith(series: await _seriesOf(full.title, full.creator));
  }

  Future<LookupMatch> _details(LookupMatch match) async {
    if (_isApple(match.source)) {
      return withOpenLibrary(
        match,
        await _openLibraryFill(
          match.title,
          match.creator,
          withWork: match.description.isEmpty,
        ),
      );
    }
    if (_isGoogle(match.source)) {
      final full = _fillGaps(match, await _google.volume(match.source));
      final withBoth = withApple(
        full,
        await _appleFill(full.title, full.creator),
      );
      return withOpenLibrary(
        withBoth,
        await _openLibraryFill(
          withBoth.title,
          withBoth.creator,
          withWork: withBoth.description.isEmpty,
        ),
      );
    }
    var full = match;
    if (full.description.isEmpty ||
        full.coverUrl == null ||
        full.released == null ||
        full.creator == null) {
      full = withApple(full, await _appleFill(full.title, full.creator));
    }
    if (full.description.isEmpty || full.coverUrl == null) {
      full = await _withWork(full);
    }
    return full;
  }

  /// The series of the book [title] by [author]: Wikidata's, else the one a
  /// volume number in the title names. Wikidata not answering is not a
  /// failure of the pick: the series is then left to the title.
  Future<Series?> _seriesOf(String title, String? author) async {
    if (wikidata case final wikidata?) {
      try {
        final found = await wikidata.seriesOf(title, author);
        if (found != null) {
          return Series(name: found.parts.name, number: found.number);
        }
      } on LookupException {
        // Left to the title.
      }
    }
    final volume = volumeOf(title);
    return volume == null
        ? null
        : Series(name: volume.name, number: volume.number);
  }

  /// The book's date as its own source has it now, for the daily check of
  /// books not out yet: Open Library's first publication year for a work,
  /// Apple's release date for an ebook, Google's for a volume.
  @override
  Future<Released?> releaseDate(
    String source, {
    List<String> platforms = const [],
  }) async {
    final LookupMatch? book;
    if (_isApple(source)) {
      book = await _apple.book(source);
    } else if (_isGoogle(source)) {
      book = await _google.volume(source);
    } else {
      book = await _byKey(source);
    }
    return book?.released;
  }

  /// The work's editions (`/works/{id}/editions.json`) sifted by the
  /// [languages] the owner reads (DESIGN.md 10c): in them when an edition
  /// names one of them, or names no language, or no edition names any;
  /// the date is the earliest of those editions' (Berserk volume 44 gets
  /// its English date, not the Japanese one). Null for an Apple or Google
  /// id, whose records carry no edition languages.
  @override
  Future<EditionRelease?> editionRelease(
    String source, {
    required Set<String> languages,
  }) async {
    if (_isApple(source) || _isGoogle(source) || languages.isEmpty) {
      return null;
    }
    final json = await _get('/works/${_workId(source)}/editions.json', {
      'limit': '$editionsLimit',
    });
    return editionReleaseFrom(objectsAt(json, 'entries'), languages);
  }

  /// [editionRelease] from the editions as Open Library lists them.
  static EditionRelease editionReleaseFrom(
    List<Map<String, Object?>> editions,
    Set<String> languages,
  ) {
    Released? earliest(Released? a, Released? b) {
      if (a == null || b == null) return a ?? b;
      return b.availableFrom.isBefore(a.availableFrom) ? b : a;
    }

    var anyNamed = false;
    var inLanguages = false;
    Released? named, unnamed;
    String? title;
    for (final edition in editions) {
      final codes = [
        for (final l in objectsAt(edition, 'languages'))
          ?stringAt(l, 'key')?.split('/').last,
      ];
      final date = parsePublishDate(stringAt(edition, 'publish_date'));
      if (codes.isEmpty) {
        unnamed = earliest(unnamed, date);
        continue;
      }
      anyNamed = true;
      if (codes.any((c) => languages.contains(isoLanguageCode(c)))) {
        inLanguages = true;
        named = earliest(named, date);
        // The title of the edition that dates the book, else the first.
        final name = stringAt(edition, 'title')?.trim();
        if (name != null &&
            name.isNotEmpty &&
            (title == null || (date != null && identical(named, date)))) {
          title = name;
        }
      }
    }
    if (!anyNamed) return (inLanguages: true, released: unnamed, title: null);
    if (inLanguages) {
      return (inLanguages: true, released: named ?? unnamed, title: title);
    }
    // Only editions in other languages, or some the source gives no
    // language for: those are kept, by the owner's rule.
    return (inLanguages: unnamed != null, released: unnamed, title: null);
  }

  /// A book's series with its parts: Wikidata's for the book's title and
  /// author, else the volumes of the manga the title (or [name], the
  /// series the entry carries) names, read from Open Library by that name
  /// and the author. Null when neither knows a series.
  @override
  Future<SeriesParts?> seriesParts(String source, {String? name}) async {
    final LookupMatch? book;
    if (_isApple(source)) {
      book = await _apple.book(source);
    } else if (_isGoogle(source)) {
      book = await _google.volume(source);
    } else {
      book = await _byKey(source);
    }
    if (book == null) return null;
    SeriesParts? parts;
    if (wikidata case final wikidata?) {
      final found = await wikidata.seriesOf(book.title, book.creator);
      if (found != null) parts = found.parts;
    }
    if (parts == null) {
      final volume = volumeOf(book.title);
      final seriesName = name ?? volume?.name;
      if (seriesName == null) return null;
      parts = await _volumes(seriesName, book.creator);
    }
    if (parts == null) return null;
    return _withUpcomingCovers(parts, author: book.creator);
  }

  /// [parts] with Apple's artwork as the cover of every part still to come
  /// (by the app clock), asked for by title and author: Apple lists a new
  /// title long before Open Library has a cover for it, and Wikidata's
  /// parts carry none. A part out already, or one Apple does not know or
  /// has no art for, keeps what its list gave. For Library › Coming soon:
  /// add an upcoming entry; each daily series check asks again, so art
  /// that appears closer to release is picked up.
  Future<SeriesParts> _withUpcomingCovers(
    SeriesParts parts, {
    String? author,
  }) async {
    final now = seasonClock();
    final today = DateTime(now.year, now.month, now.day);
    final out = <SeriesPart>[];
    for (final part in parts.parts) {
      final released = seriesPartRelease(part);
      if (released == null || released.isReleasedOn(today)) {
        out.add(part);
        continue;
      }
      final apple = await _appleFill(part.title, part.creator ?? author);
      final cover = apple?.cacheCoverUrl;
      out.add(
        cover == null
            ? part
            : (
                number: part.number,
                title: part.title,
                year: part.year,
                released: part.released,
                source: part.source,
                creator: part.creator,
                cover: cover,
                extra: part.extra,
              ),
      );
    }
    return (name: parts.name, parts: out);
  }

  /// The works titled `<name>, Vol. N` (or "Volume N", "#N") by [author] in
  /// Open Library's index, one per number, in number order.
  Future<SeriesParts?> _volumes(String name, String? author) async {
    final hits = await _search({
      'title': name,
      'author': ?author,
    }, volumesLimit);
    final byNumber = <int, SeriesPart>{};
    for (final hit in hits) {
      final volume = volumeOf(hit.title);
      if (volume == null || !sameTitle(volume.name, name)) continue;
      final known = byNumber[volume.number];
      final year = hit.released?.year;
      if (known == null) {
        byNumber[volume.number] = (
          number: volume.number,
          title: hit.title,
          year: year,
          released: hit.released,
          source: hit.source,
          creator: null,
          cover: hit.cacheCoverUrl,
          extra: false,
        );
      } else if (year != null && (known.year == null || year < known.year!)) {
        byNumber[volume.number] = (
          number: volume.number,
          title: known.title,
          year: year,
          released: hit.released,
          source: known.source,
          creator: null,
          cover: known.cover,
          extra: false,
        );
      }
    }
    if (byNumber.isEmpty) return null;
    final numbers = byNumber.keys.toList()..sort();
    return (name: name, parts: [for (final n in numbers) byNumber[n]!]);
  }

  /// An Open Library id: Apple's artwork for the work, found by its title
  /// and author, else Open Library's own cover. An Apple id: its record's
  /// artwork, else Open Library's cover by title. A Google id: its volume's
  /// cover, else the others' by title.
  @override
  Future<String?> coverUrl(String source, {required MediaType type}) async {
    if (_isApple(source)) {
      final book = await _apple.book(source);
      if (book == null) return null;
      if (book.cacheCoverUrl case final url?) return url;
      final ol = await _openLibraryFill(
        book.title,
        book.creator,
        withWork: true,
      );
      return ol?.cacheCoverUrl;
    }
    if (_isGoogle(source)) {
      final volume = await _google.volume(source);
      if (volume == null) return null;
      if (volume.cacheCoverUrl case final url?) return url;
      final fromApple = await _appleFill(volume.title, volume.creator);
      if (fromApple?.cacheCoverUrl case final url?) return url;
      final ol = await _openLibraryFill(
        volume.title,
        volume.creator,
        withWork: true,
      );
      return ol?.cacheCoverUrl;
    }
    final doc = await _byKey(source);
    if (doc != null) {
      final fromApple = await _appleFill(doc.title, doc.creator);
      if (fromApple?.cacheCoverUrl case final url?) return url;
      if (doc.cacheCoverUrl case final url?) return url;
    }
    final work = await _work(source);
    if (work.coverId != null) return _cover(work.coverId!, '-L');
    if (doc == null && work.title != null) {
      return (await _appleFill(work.title!, null))?.cacheCoverUrl;
    }
    return null;
  }

  /// Covers for the book [title] by [creator], unmerged so every edition
  /// with a cover of its own is offered: Open Library's works with their
  /// best edition's cover, taking turns with Apple's ebooks (each edition
  /// on its own); the title compared without what follows it ("Shōgun,
  /// Part One" is "Shōgun"), the author where both know one, and one of
  /// each image. Throws [PartialLookupException] with the covers of the
  /// source that answered when the other did not.
  @override
  Future<List<LookupMatch>> coverChoices(
    String title, {
    required MediaType type,
    String? creator,
  }) async {
    final author = creator != null && creator.isNotEmpty ? creator : null;
    final core = WikidataSeries.coreTitle(title);
    final [ol, ab] = await Future.wait([
      _settle(_search({'title': core, 'author': ?author}, 20)),
      apple == null
          ? Future<Object>.value(const <LookupMatch>[])
          : _settle(apple!.editions(core, author: author, limit: 25)),
    ]);
    if (ol is LookupException && (ab is LookupException || apple == null)) {
      throw ol;
    }
    final lists = [
      if (ol case List<LookupMatch> hits) hits,
      if (ab case List<LookupMatch> hits)
        [
          for (final hit in hits)
            hit.copyWith(edition: editionLabel(hit.title, fallback: 'Ebook')),
        ],
    ];
    final key = titleKey(core);
    final seen = <String>{};
    final out = <LookupMatch>[];
    final longest = lists.fold(0, (n, l) => l.length > n ? l.length : n);
    for (var i = 0; i < longest; i++) {
      for (final list in lists) {
        if (i >= list.length) continue;
        final hit = list[i];
        final url = hit.cacheCoverUrl;
        if (url == null || !seen.add(url)) continue;
        if (titleKey(WikidataSeries.coreTitle(hit.title)) != key) continue;
        if (author != null &&
            hit.creator != null &&
            !shareAuthor(author, hit.creator)) {
          continue;
        }
        out.add(hit);
      }
    }
    final failure = ol is LookupException
        ? ol
        : ab is LookupException
        ? ab
        : null;
    if (failure != null) {
      throw PartialLookupException(
        out,
        failure.failure,
        status: failure.status,
        message: failure.message,
      );
    }
    return out;
  }

  /// A cover picked in [coverChoices]: an Open Library edition's own cover
  /// ("openlibrary:OL7518154M"), a work's own cover, an Apple ebook's
  /// artwork, a Google volume's; never another source's cover of the same
  /// book, which is what [coverUrl] may give.
  @override
  Future<String?> pickedCoverUrl(String id, {required MediaType type}) async {
    if (_isApple(id)) return (await _apple.book(id))?.cacheCoverUrl;
    if (_isGoogle(id)) return (await _google.volume(id))?.cacheCoverUrl;
    final olid = _workId(id);
    if (olid.endsWith('M')) {
      return _coversUrl
          .replace(path: '/b/olid/$olid-L.jpg', query: 'default=false')
          .toString();
    }
    final work = await _work(id);
    return work.coverId == null ? null : _cover(work.coverId!, '-L');
  }

  // Followed authors (Settings › Upcoming releases; DESIGN.md 10c).

  @override
  Set<FollowKind> get creatorKinds => const {FollowKind.authors};

  /// Wikidata, when the source has it, says when an author died.
  @override
  InactiveLookup? get inactiveLookup => wikidata;

  /// The author named exactly [name] among the author search's hits, else
  /// the first (the search ranks by how many works they have), with the
  /// death Open Library records for them: "9 June 1870" is died 1870, a
  /// date with no year it can read is died with no year, and "?" says
  /// nothing. It is the record the new works are then asked of, so a
  /// namesake says nothing here.
  @override
  Future<CreatorMatch?> findCreator(FollowKind kind, String name) async {
    final json = await _get('/search/authors.json', {'q': name, 'limit': '5'});
    final hits = objectsAt(json, 'docs');
    final exact = hits.where(
      (a) => (stringAt(a, 'name') ?? '').toLowerCase() == name.toLowerCase(),
    );
    final hit = exact.firstOrNull ?? hits.firstOrNull ?? const {};
    final key = stringAt(hit, 'key')?.split('/').last;
    if (key == null) return null;
    final death = stringAt(hit, 'death_date');
    return (
      providerId: 'openlibrary:author:$key',
      inactive: death == null || !death.contains(RegExp(r'\d'))
          ? null
          : Inactive(InactiveReason.died, year: parsePublishDate(death)?.year),
    );
  }

  /// The author's newest works (the search sorted newest first), those
  /// first published this year or later, or last year within thirty days.
  /// Open Library dates by year, so a book of this year counts as coming
  /// until the year is out (the release rule of DESIGN.md section 8). Only
  /// new works (DESIGN.md 10c): a work that is a new edition or a
  /// translation of an older one is skipped ([isNewWorkOf]). Each takes
  /// Apple's cover and description when Apple knows the book
  /// ([withApple]): Apple lists a new title long before Open Library has a
  /// cover for it, and the add sheet shows the cover.
  @override
  Future<List<LookupMatch>> creatorReleases(
    String providerId,
    FollowKind kind, {
    required DateTime today,
  }) async {
    final parts = providerId.split(':');
    if (parts.length != 3 ||
        parts[0] != 'openlibrary' ||
        parts[1] != 'author') {
      throw LookupException(
        LookupFailure.other,
        message: 'not an Open Library author id: $providerId',
      );
    }
    final json = await _get('/search.json', {
      'author_key': parts[2],
      'sort': 'new',
      'limit': '20',
      'fields': _fields,
      'lang': 'en',
    });
    final found = [
      for (final doc in objectsAt(json, 'docs'))
        if (_match(doc) case final match?
            when isRecentOrAhead(match.released, today))
          match,
    ];
    return [
      for (final match in found)
        if (await isNewWorkOf(match, today))
          withApple(match, await _appleFill(match.title, match.creator)),
    ];
  }

  /// Whether [match], a work dated this year or later, is itself new and
  /// not a new edition or a translation of an older work that Open Library
  /// holds as a work of its own: no older work of the same title by the
  /// author in Open Library's index, and Wikidata, when it knows the work,
  /// dates its first publication within the last year ([isNewWork]).
  /// Either source not answering is not held against the book.
  Future<bool> isNewWorkOf(LookupMatch match, DateTime today) async {
    final released = match.released;
    if (released == null) return true;
    // "The Green Mile 30 Year Anniversary" is asked as "The Green Mile".
    final core = withoutEditionNote(WikidataSeries.coreTitle(match.title));
    final author = match.creator;
    try {
      final hits = await _search({'title': core, 'author': ?author}, 10);
      for (final hit in hits) {
        if (hit.source == match.source || hit.released == null) continue;
        if (!sameTitle(WikidataSeries.coreTitle(hit.title), core)) continue;
        if (author != null && !shareAuthor(author, hit.creator)) continue;
        if (!isNewWork(hit.released!, today)) return false;
      }
    } on LookupException {
      // Not known either way.
    }
    if (wikidata case final wikidata?) {
      try {
        final first = await wikidata.firstPublished(core, author);
        if (first != null && !isNewWork(first, today)) return false;
      } on LookupException {
        // Left to Open Library's answer.
      }
    }
    return true;
  }
}
