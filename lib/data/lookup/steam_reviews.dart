import 'dart:convert';

import 'package:http/http.dart' as http;

import '../net/http_transport.dart';
import '../user_agent.dart';
import 'http_lookup_source.dart';
import 'lookup_failure.dart';
import 'rate_limiter.dart';

/// Steam's user reviews of a game, for the public rating of a game IGDB
/// has no score for (DESIGN.md 10f): the share of positive reviews, from
/// the Steam Web API's `IUserReviewsService/GetAppReviews`, which needs no
/// key (the store's `appreviews` page it replaces is retired). Throws
/// [LookupException] on failure.
class SteamReviews with LookupHttp {
  SteamReviews(
    this.client, {
    Uri? baseUrl,
    this.timeout = defaultHttpTimeout,
    String? userAgent,
    Duration minGap = const Duration(seconds: 1),
  }) : userAgent = userAgent ?? lookupUserAgent,
       _baseUrl = baseUrl ?? Uri.https('api.steampowered.com'),
       limiter = RateLimiter(minGap);

  @override
  final http.Client client;
  @override
  final Duration timeout;
  @override
  final String userAgent;
  @override
  final RateLimiter limiter;
  final Uri _baseUrl;

  static const name = 'Steam';

  static final _storePage = RegExp(r'store\.steampowered\.com/app/(\d+)');

  /// The app id in a link to the game's store page
  /// ("https://store.steampowered.com/app/620/Portal_2"), or null.
  static int? appIdIn(String url) {
    final id = _storePage.firstMatch(url)?.group(1);
    return id == null ? null : int.tryParse(id);
  }

  /// The share of the reviews of the app [appId] that are positive, in
  /// whole percent, over every language and every way of buying; null when
  /// it has no reviews or Steam does not know the app.
  Future<int?> positiveShare(int appId) async {
    final response = await send(
      () => client.get(
        _baseUrl.replace(
          path: '/IUserReviewsService/GetAppReviews/v1/',
          queryParameters: {
            'input_json': jsonEncode({
              'appid': appId,
              'languages': ['all'],
              // 1 is every purchase type; the default counts Steam's own.
              'purchase_type': 1,
              'num_per_page': 1,
            }),
          },
        ),
        headers: {'Accept': 'application/json', 'User-Agent': userAgent},
      ),
    );
    check(response);
    final summary = switch (decodeObject(response)['response']) {
      {'query_summary': final Map<String, Object?> summary} => summary,
      _ => const <String, Object?>{},
    };
    final positive = summary['total_positive'];
    final total = summary['total_reviews'];
    if (positive is! num || total is! num || total <= 0) return null;
    return (positive * 100 / total).round();
  }
}
