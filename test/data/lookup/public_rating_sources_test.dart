import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:library_app/data/lookup/anilist_source.dart';
import 'package:library_app/data/lookup/igdb_source.dart';
import 'package:library_app/data/lookup/igdb_token_store.dart';
import 'package:library_app/data/lookup/itunes_books.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/open_library_source.dart';
import 'package:library_app/data/lookup/public_rating.dart';
import 'package:library_app/data/lookup/steam_reviews.dart';
import 'package:library_app/data/lookup/tmdb_source.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/storage/json_file.dart';

typedef _Handler = Future<http.Response> Function(http.Request);

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

RatingAsk _ask(
  MediaType type,
  String title, {
  String? source,
  String? tmdb,
  int? year,
  String? creator,
  EntryKind? kind,
}) => (
  type: type,
  kind: kind,
  source: source,
  tmdb: tmdb,
  title: title,
  year: year,
  creator: creator,
);

void main() {
  late List<http.Request> sent;
  http.Client client(_Handler handler) => MockClient((request) {
    sent.add(request);
    return handler(request);
  });
  List<String> paths() => [for (final r in sent) r.url.path];

  setUp(() => sent = []);

  group('TMDB', () {
    TmdbSource tmdb(_Handler handler) =>
        TmdbSource(client(handler), token: 't');

    test('vote_average by the lookup id, out of 10', () async {
      final source = tmdb(
        (_) async => _json(200, {'vote_average': 7.044, 'vote_count': 9120}),
      );
      final rating = await source.publicRating(
        _ask(MediaType.movies, 'The Mummy', source: 'tmdb:movie:564'),
      );
      expect(
        rating,
        const PublicRating(score: 7.044, scale: 10, source: 'TMDB'),
      );
      expect(rating!.scoreLabel, '7.0');
      expect(paths(), ['/3/movie/564']);
    });

    test('zero votes, or a title TMDB no longer has, is no rating', () async {
      final unrated = tmdb(
        (_) async => _json(200, {'vote_average': 0.0, 'vote_count': 0}),
      );
      expect(
        await unrated.publicRating(
          _ask(MediaType.shows, 'New', source: 'tmdb:tv:1'),
        ),
        isNull,
      );
      final gone = tmdb((_) async => _json(404, {'status_message': 'gone'}));
      expect(
        await gone.publicRating(
          _ask(MediaType.movies, 'Gone', source: 'tmdb:movie:2'),
        ),
        isNull,
      );
    });

    test(
      'without an id: the clear match by title and year, else nothing',
      () async {
        Future<http.Response> handler(http.Request r) async =>
            r.url.path.contains('search')
            ? _json(200, {
                'results': [
                  {
                    'id': 564,
                    'title': 'The Mummy',
                    'release_date': '1999-04-16',
                  },
                  {
                    'id': 282035,
                    'title': 'The Mummy',
                    'release_date': '2017-06-06',
                  },
                ],
              })
            : _json(200, {'vote_average': 7.0, 'vote_count': 10});
        expect(
          (await tmdb(handler).publicRating(
            _ask(MediaType.movies, 'The Mummy', year: 1999),
          ))?.score,
          7.0,
        );
        expect(paths().last, '/3/movie/564');
        sent.clear();
        expect(
          await tmdb(handler).publicRating(_ask(MediaType.movies, 'The Mummy')),
          isNull,
        );
        // Two of the title and no year to tell them apart: not searched.
        expect(sent, isEmpty);
      },
    );
  });

  group('anime', () {
    AniListSource anilist(_Handler handler, {String token = 't'}) {
      final http = client(handler);
      return AniListSource(http, tmdb: TmdbSource(http, token: token));
    }

    test('TMDB first, by the entry\'s TMDB show', () async {
      final source = anilist(
        (_) async => _json(200, {'vote_average': 8.7, 'vote_count': 400}),
      );
      final rating = await source.publicRating(
        _ask(
          MediaType.anime,
          'Frieren',
          source: 'anilist:154587',
          tmdb: 'tmdb:tv:209867',
          kind: EntryKind.series,
        ),
      );
      expect(rating?.sourceLabel, 'TMDB');
      expect(sent.single.url.path, '/3/tv/209867');
    });

    test(
      'AniList\'s averageScore out of 10 only when TMDB has no rating',
      () async {
        final source = anilist(
          (r) async => r.url.host == 'graphql.anilist.co'
              ? _json(200, {
                  'data': {
                    'Media': {'averageScore': 86},
                  },
                })
              : _json(200, {'vote_average': 0, 'vote_count': 0}),
        );
        final rating = await source.publicRating(
          _ask(
            MediaType.anime,
            'Frieren',
            source: 'anilist:154587',
            tmdb: 'tmdb:tv:209867',
            kind: EntryKind.series,
          ),
        );
        expect(
          rating,
          const PublicRating(score: 8.6, scale: 10, source: 'AniList'),
        );
      },
    );

    test('TMDB not answering is no reason to fall back', () async {
      final source = anilist(
        (r) async => r.url.host == 'graphql.anilist.co'
            ? _json(200, {
                'data': {
                  'Media': {'averageScore': 86},
                },
              })
            : _json(500, {'status_message': 'down'}),
      );
      await expectLater(
        source.publicRating(
          _ask(
            MediaType.anime,
            'Frieren',
            source: 'anilist:154587',
            tmdb: 'tmdb:tv:209867',
          ),
        ),
        throwsA(isA<LookupException>()),
      );
      expect(sent.every((r) => r.url.host != 'graphql.anilist.co'), isTrue);
    });
  });

  group('games', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('igdb'));
    tearDown(() => dir.delete(recursive: true));

    IgdbSource igdb(Object game, {Object? steam}) {
      final http = client((r) async {
        if (r.url.host == 'id.twitch.tv') {
          return _json(200, {'access_token': 'tok', 'expires_in': 3600});
        }
        if (r.url.host == 'api.steampowered.com') {
          return _json(200, {'response': steam ?? const {}});
        }
        return _json(200, [game]);
      });
      return IgdbSource(
        http,
        clientId: 'cid',
        clientSecret: 'secret',
        tokens: IgdbTokenStore(JsonFile(File('${dir.path}/token.json'))),
        steam: SteamReviews(http, minGap: Duration.zero),
      );
    }

    final ask = _ask(MediaType.games, 'Hades', source: 'igdb:113112');

    test('IGDB\'s total_rating as a whole number out of 100', () async {
      final rating = await igdb({
        'id': 113112,
        'total_rating': 88.61,
        'rating': 90.2,
        'websites': [
          {'url': 'https://store.steampowered.com/app/1145360'},
        ],
      }).publicRating(ask);
      expect(rating, const PublicRating(score: 89, scale: 100, source: 'IGDB'));
      expect(rating!.scoreLabel, '89');
      expect(sent.any((r) => r.url.host == 'api.steampowered.com'), isFalse);
    });

    test(
      'Steam\'s share of positive reviews only when IGDB has none',
      () async {
        final rating = await igdb(
          {
            'id': 113112,
            'external_games': [
              {'url': 'https://store.steampowered.com/app/1145360/Hades'},
            ],
          },
          steam: {
            'query_summary': {
              'total_positive': 921,
              'total_negative': 79,
              'total_reviews': 1000,
            },
          },
        ).publicRating(ask);
        expect(rating?.scoreLabel, '92');
        expect(rating?.scaleLabel, '/ 100');
        expect(rating?.sourceLabel, 'Steam, 92% positive');
        final asked = sent.last.url;
        expect(asked.path, '/IUserReviewsService/GetAppReviews/v1/');
        expect(jsonDecode(asked.queryParameters['input_json']!), {
          'appid': 1145360,
          'languages': ['all'],
          'purchase_type': 1,
          'num_per_page': 1,
        });
      },
    );

    test('no score and no Steam page, or no reviews, is no rating', () async {
      expect(await igdb({'id': 113112}).publicRating(ask), isNull);
      expect(
        await igdb(
          {
            'id': 113112,
            'websites': [
              {'url': 'https://store.steampowered.com/app/7'},
            ],
          },
          steam: {
            'query_summary': {'total_positive': 0, 'total_reviews': 0},
          },
        ).publicRating(ask),
        isNull,
      );
    });
  });

  group('books', () {
    OpenLibrarySource books(_Handler handler, {bool withApple = true}) {
      final http = client(handler);
      return OpenLibrarySource(
        http,
        apple: withApple ? ITunesBooks(http, minGap: Duration.zero) : null,
      );
    }

    Map<String, Object?> ebook(String title, String author, [double? rating]) =>
        {
          'trackId': title.hashCode.abs(),
          'trackName': title,
          'artistName': author,
          'averageUserRating': ?rating,
          if (rating != null) 'userRatingCount': 120,
        };

    final dracula = _ask(
      MediaType.books,
      'Dracula',
      source: 'openlibrary:OL85892W',
      creator: 'Bram Stoker',
    );

    test('Apple Books by title and author, out of 5', () async {
      final source = books(
        (r) async => _json(200, {
          'results': [
            ebook('Dracula', 'Someone Else', 2.0),
            ebook('Dracula', 'Bram Stoker'),
            ebook('Dracula', 'Bram Stoker', 4.3),
          ],
        }),
      );
      final rating = await source.publicRating(dracula);
      expect(
        rating,
        const PublicRating(score: 4.3, scale: 5, source: 'Apple Books'),
      );
      expect(sent.single.url.host, 'itunes.apple.com');
    });

    test('an Apple Books id is read directly', () async {
      final source = books(
        (r) async => _json(200, {
          'results': [ebook('Dracula', 'Bram Stoker', 4.5)],
        }),
      );
      final rating = await source.publicRating(
        _ask(MediaType.books, 'Dracula', source: 'itunes:42'),
      );
      expect(rating?.score, 4.5);
      expect(sent.single.url.path, '/lookup');
      expect(sent.single.url.queryParameters['id'], '42');
    });

    test('Open Library\'s average only when Apple Books has none', () async {
      final source = books(
        (r) async => r.url.host == 'itunes.apple.com'
            ? _json(200, {
                'results': [ebook('Dracula', 'Bram Stoker')],
              })
            : _json(200, {
                'summary': {'average': 3.94, 'count': 123},
              }),
      );
      final rating = await source.publicRating(dracula);
      expect(
        rating,
        const PublicRating(score: 3.94, scale: 5, source: 'Open Library'),
      );
      expect(rating!.sourceLabel, 'Open Library');
      expect(sent.last.url.path, '/works/OL85892W/ratings.json');
    });

    test('neither has a rating: nothing', () async {
      final source = books(
        (r) async => r.url.host == 'itunes.apple.com'
            ? _json(200, {'results': <Object>[]})
            : _json(200, {
                'summary': {'average': null, 'count': 0},
              }),
      );
      expect(await source.publicRating(dracula), isNull);
    });

    test(
      'a co-written book is the entry\'s when the authors share a name',
      () async {
        final source = books(
          (r) async => _json(200, {
            'results': [ebook('Berserk, Vol. 42', 'Kentaro Miura', 4.8)],
          }),
        );
        final rating = await source.publicRating(
          _ask(
            MediaType.books,
            'Berserk, Vol. 42',
            source: 'openlibrary:OL1W',
            creator: 'Kentaro Miura, Kouji Mori',
          ),
        );
        expect(rating?.score, 4.8);
      },
    );

    test(
      'without a lookup id Open Library\'s work is found the same way',
      () async {
        final source = books(
          (r) async => switch ((r.url.host, r.url.path)) {
            ('itunes.apple.com', _) => _json(200, {'results': <Object>[]}),
            (_, '/search.json') => _json(200, {
              'docs': [
                {
                  'key': '/works/OL1W',
                  'title': 'Dracula',
                  'author_name': ['Someone Else'],
                },
                {
                  'key': '/works/OL85892W',
                  'title': 'Dracula',
                  'author_name': ['Bram Stoker'],
                },
              ],
            }),
            _ => _json(200, {
              'summary': {'average': 4.0, 'count': 9},
            }),
          },
        );
        final rating = await source.publicRating(
          _ask(MediaType.books, 'Dracula', creator: 'Bram Stoker'),
        );
        expect(rating?.sourceLabel, 'Open Library');
        expect(sent.last.url.path, '/works/OL85892W/ratings.json');
      },
    );

    test('with no author only the same title from the same year', () async {
      Map<String, Object?> dated(String author, String date, double rating) => {
        ...ebook('Ghost Story', author, rating),
        'releaseDate': '${date}T08:00:00Z',
      };
      final source = books(
        (r) async => r.url.host == 'itunes.apple.com'
            ? _json(200, {
                'results': [
                  dated('Jim Butcher', '2011-07-26', 4.7),
                  dated('Peter Straub', '1979-01-01', 4.1),
                ],
              })
            : _json(200, {'docs': <Object>[]}),
      );
      expect(
        (await source.publicRating(
          _ask(MediaType.books, 'Ghost Story', year: 1979),
        ))?.score,
        4.1,
      );
      expect(
        await source.publicRating(
          _ask(MediaType.books, 'Ghost Story', year: 1990),
        ),
        isNull,
      );
    });

    test('with no author and no year nothing is searched for', () async {
      final source = books((r) async => _json(200, {'results': <Object>[]}));
      expect(
        await source.publicRating(_ask(MediaType.books, 'Ghost Story')),
        isNull,
      );
      expect(sent, isEmpty);
    });
  });
}
