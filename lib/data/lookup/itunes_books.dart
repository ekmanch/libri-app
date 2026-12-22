import 'package:http/http.dart' as http;

import '../models/media_type.dart';
import '../models/released.dart';
import '../net/http_transport.dart';
import 'book_match.dart';
import 'http_lookup_source.dart';
import 'lookup_failure.dart';
import 'lookup_match.dart';
import 'rate_limiter.dart';
import 'text_clean.dart';
import '../user_agent.dart';

/// Apple Books through the iTunes Search API (`entity=ebook`, no key), the
/// second half of the book lookup (see `OpenLibrarySource`): it finds the
/// books Open Library does not have yet, with ids "itunes:6756269989", and
/// gives every book a description and a clean cover. Its date is the
/// ebook's release, not the first publication's, and it has no page count.
/// Apple allows about twenty requests a minute per address, so requests
/// keep [minGap] apart and a 403 counts as rate limited. Every method
/// throws [LookupException] on failure.
class ITunesBooks with LookupHttp {
  ITunesBooks(
    this.client, {
    Uri? baseUrl,
    this.timeout = defaultHttpTimeout,
    String? userAgent,
    Duration minGap = const Duration(seconds: 3),
  }) : userAgent = userAgent ?? lookupUserAgent,
       _baseUrl = baseUrl ?? Uri.https('itunes.apple.com'),
       limiter = RateLimiter(minGap);

  @override
  final http.Client client;
  @override
  final Duration timeout;
  @override
  final String userAgent;
  @override
  final RateLimiter limiter;

  /// Apple says 403, not 429, when it refuses for its rate limit.
  @override
  bool isRateLimited(http.Response response) =>
      response.statusCode == 429 || response.statusCode == 403;

  final Uri _baseUrl;

  /// The provider part of the ids it issues.
  static const id = 'itunes';

  /// The artwork sizes asked for: a row's, and the cache's.
  static const rowArtwork = 200;
  static const largeArtwork = 600;

  /// Apple lists one book per edition and language; only the first of the
  /// same title by the same author is kept.
  Future<List<LookupMatch>> search(String query, {int limit = 10}) async {
    final out = <LookupMatch>[];
    final hits = await _results('/search', {
      'term': query,
      'entity': 'ebook',
      'media': 'ebook',
      'limit': '${limit.clamp(1, 200)}',
    });
    for (final hit in hits) {
      if (!out.any((o) => sameBook(o, hit))) out.add(hit);
    }
    return out;
  }

  /// [search] for [title] (by [author] when known), for the cover matcher
  /// and the fill-ins.
  Future<List<LookupMatch>> searchTitle(
    String title, {
    String? author,
    int limit = 10,
  }) => search(
    [title, if (author != null && author.isNotEmpty) author].join(' '),
    limit: limit,
  );

  /// Every ebook for [title] (by [author] when known), editions and
  /// languages each on their own, for Add / edit entry › Pick a cover.
  Future<List<LookupMatch>> editions(
    String title, {
    String? author,
    int limit = 25,
  }) => _results('/search', {
    'term': [title, if (author != null && author.isNotEmpty) author].join(' '),
    'entity': 'ebook',
    'media': 'ebook',
    'limit': '${limit.clamp(1, 200)}',
  });

  /// The book's own record, or null when Apple has no book with that id.
  Future<LookupMatch?> book(String source) async {
    final hits = await _results('/lookup', {
      'id': trackId(source),
      'entity': 'ebook',
    });
    return hits.firstOrNull;
  }

  /// The `results` for the book's id, from the first of [stores] that has
  /// it; none when no store does.
  Future<Object?> rawRecord(String source, List<String> stores) async {
    var results = const <Map<String, Object?>>[];
    for (final store in stores) {
      results = await objects('/lookup', {
        'id': trackId(source),
        'entity': 'ebook',
        'country': store,
      });
      if (results.isNotEmpty) break;
    }
    return <String, Object?>{'resultCount': results.length, 'results': results};
  }

  /// The name the public rating is credited to (DESIGN.md 10f).
  static const name = 'Apple Books';

  /// A result's `averageUserRating`, out of 5; null when nobody rated it.
  static double? _rating(Map<String, Object?> item) {
    final average = item['averageUserRating'];
    final count = item['userRatingCount'];
    if (average is! num || average <= 0) return null;
    if (count is num && count <= 0) return null;
    return average.toDouble();
  }

  /// The readers' rating of the book with [source], out of 5; null when
  /// Apple has no such book or it has no ratings.
  Future<double?> ratingOf(String source) async {
    final items = await objects('/lookup', {
      'id': trackId(source),
      'entity': 'ebook',
    });
    return items.isEmpty ? null : _rating(items.first);
  }

  /// The readers' rating, out of 5, of the first hit for [title] (by
  /// [author] when known) that [same] takes for the book and that has a
  /// rating: Apple lists a book once per edition, and not every edition is
  /// rated. Null when Apple has no such book or none of them is rated.
  Future<double?> ratingFor(
    String title, {
    String? author,
    required bool Function(LookupMatch hit) same,
    int limit = 10,
  }) async {
    final items = await objects('/search', {
      'term': [
        title,
        if (author != null && author.isNotEmpty) author,
      ].join(' '),
      'entity': 'ebook',
      'media': 'ebook',
      'limit': '${limit.clamp(1, 200)}',
    });
    for (final item in items) {
      final match = _match(item);
      if (match == null || !same(match)) continue;
      if (_rating(item) case final rating?) return rating;
    }
    return null;
  }

  /// The track id of "itunes:6756269989".
  static String trackId(String source) {
    final parts = source.split(':');
    if (parts.length != 2 || parts[0] != id || parts[1].isEmpty) {
      throw LookupException(
        LookupFailure.other,
        message: 'not an Apple Books id: $source',
      );
    }
    return parts[1];
  }

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'User-Agent': userAgent,
  };

  Future<List<LookupMatch>> _results(
    String path,
    Map<String, String> query,
  ) async => [for (final item in await objects(path, query)) ?_match(item)];

  /// The `results` of one request to the iTunes Search API, as Apple
  /// answers them; the music catalog (`ITunesMusicSource`) asks through it
  /// too, so the two keep one pace.
  Future<List<Map<String, Object?>>> objects(
    String path,
    Map<String, String> query, {
    bool once = false,
  }) async {
    Future<http.Response> request() => client.get(
      _baseUrl.replace(path: path, queryParameters: query),
      headers: _headers,
    );
    final http.Response response;
    if (once) {
      // The artist photo work never sends a refused request again
      // (DESIGN.md 10e): a 403 or a 429 goes back at once.
      try {
        response = await limiter.run(
          () => sendOrOffline(request, timeout: timeout),
        );
      } on NetworkUnreachable catch (e) {
        throw LookupException(LookupFailure.offline, message: e.message);
      }
      if (response.statusCode == 429) {
        throw const LookupException(LookupFailure.rateLimited, status: 429);
      }
    } else {
      response = await send(request);
    }
    if (response.statusCode == 403) {
      throw LookupException(
        LookupFailure.rateLimited,
        status: 403,
        message: 'Apple refused the request (its rate limit)',
      );
    }
    check(response);
    return objectsAt(decodeObject(response), 'results');
  }

  /// Whether [source] is an Apple Books id, "itunes:6756269989": two
  /// parts. `itunes:album:<id>` and `itunes:track:<id>` are Apple Music's.
  static bool isBook(String source) {
    final parts = source.split(':');
    return parts.length == 2 && parts[0] == id && parts[1].isNotEmpty;
  }

  /// One result as a match. The genres list "Books" among them, which no
  /// book needs as a tag.
  static LookupMatch? _match(Map<String, Object?> item) {
    final trackId = item['trackId'];
    final title = stringAt(item, 'trackName');
    if (trackId is! num || title == null) return null;
    final text = stringAt(item, 'description');
    final artwork = stringAt(item, 'artworkUrl100');
    final date = stringAt(item, 'releaseDate')?.split('T').first;
    final genres = [
      for (final g in item['genres'] as List? ?? const [])
        if (g is String && g != 'Books' && isTagLike(g)) g,
    ];
    final released = date == null ? null : Released.tryParse(date);
    return LookupMatch(
      type: MediaType.books,
      title: title,
      source: '$id:${trackId.toInt()}',
      released: released,
      releasedFromEbook: released != null,
      creator: stringAt(item, 'artistName'),
      description: text == null ? '' : stripHtml(text),
      tags: genres.take(maxBookTags).toList(),
      coverUrl: artwork == null ? null : artworkAt(artwork, rowArtwork),
      largeCoverUrl: artwork == null ? null : artworkAt(artwork, largeArtwork),
    );
  }

  /// [url] ("…/100x100bb.jpg") at [px] pixels square: Apple's image server
  /// renders any size on request. A URL of another shape is left as it is.
  static String artworkAt(String url, int px) =>
      url.replaceFirst(RegExp(r'/\d+x\d+(?=[a-z-]*\.\w+$)'), '/${px}x$px');
}
