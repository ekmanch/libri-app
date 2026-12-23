import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/lookup/movie_dates.dart';
import 'package:library_app/data/lookup/tmdb_source.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/season_span.dart';
import 'package:library_app/data/models/season_split.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/models/series.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/upcoming/creator_status.dart';
import 'package:library_app/data/user_agent.dart';

void main() {
  late List<http.Request> sent;

  TmdbSource source(
    Future<http.Response> Function(http.Request) handler, {
    String token = 'eyJ.tmdb',
  }) {
    sent = [];
    return TmdbSource(
      MockClient((request) {
        sent.add(request);
        return handler(request);
      }),
      token: token,
      timeout: const Duration(milliseconds: 200),
    );
  }

  http.Response json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  final mummySearch = {
    'results': [
      {
        'id': 564,
        'title': 'The Mummy',
        'release_date': '1999-04-16',
        'overview': 'An American serving in the French Foreign Legion…',
        'poster_path': '/mummy.jpg',
        'genre_ids': [12, 14],
      },
      {
        'id': 282035,
        'title': 'The Mummy',
        'release_date': '2017-06-06',
        'overview': 'Though safely entombed…',
        'poster_path': null,
      },
      {'id': 9, 'title': 'Untitled', 'release_date': ''},
    ],
  };

  test('searches movies with the token and parses the rows', () async {
    final tmdb = source((_) async => json(200, mummySearch));
    final hits = await tmdb.search('The Mummy', type: MediaType.movies);
    final request = sent.single;
    expect(request.url.host, 'api.themoviedb.org');
    expect(request.url.path, '/3/search/movie');
    expect(request.url.queryParameters, {
      'query': 'The Mummy',
      'include_adult': 'false',
    });
    expect(request.headers['Authorization'], 'Bearer eyJ.tmdb');
    expect(request.headers['User-Agent'], lookupUserAgent);

    expect(hits.length, 3);
    expect(hits[0].source, 'tmdb:movie:564');
    expect(hits[0].released, const Released(1999, 4, 16));
    expect(hits[0].coverUrl, 'https://image.tmdb.org/t/p/w185/mummy.jpg');
    expect(hits[0].creator, isNull);
    expect(hits[0].tags, isEmpty);
    expect(hits[1].coverUrl, isNull);
    expect(hits[2].released, isNull);
    expect(hits[2].description, '');
  });

  test('the original language comes with a hit and with the details', () async {
    final tmdb = source(
      (request) async => request.url.path.startsWith('/3/search')
          ? json(200, {
              'results': [
                {
                  'id': 129,
                  'title': 'Spirited Away',
                  'original_language': 'ja',
                },
                {'id': 2, 'title': 'Nameless'},
              ],
            })
          : json(200, {
              'id': 129,
              'title': 'Spirited Away',
              'original_language': 'ja',
              'genres': [],
              'credits': {'cast': [], 'crew': []},
            }),
    );
    final hits = await tmdb.search('spirited', type: MediaType.movies);
    expect(hits[0].language, 'ja');
    expect(hits[1].language, isNull);
    expect((await tmdb.details(hits[0])).language, 'ja');
  });

  test(
    "a show's first network comes with the details; a movie has none",
    () async {
      final tmdb = source(
        (request) async => request.url.path.startsWith('/3/tv')
            ? json(200, {
                'id': 66732,
                'name': 'Stranger Things',
                'networks': [
                  {'id': 213, 'name': 'Netflix'},
                  {'id': 1, 'name': 'Other'},
                ],
                'genres': [],
                'seasons': [],
                'credits': {'cast': [], 'crew': []},
              })
            : json(200, {
                'id': 1,
                'title': 'A Movie',
                'networks': [
                  {'id': 213, 'name': 'Netflix'},
                ],
                'genres': [],
                'credits': {'cast': [], 'crew': []},
              }),
      );
      final show = await tmdb.details(
        const LookupMatch(
          source: 'tmdb:tv:66732',
          type: MediaType.shows,
          title: 'Stranger Things',
        ),
      );
      expect(show.network, 'Netflix');
      final movie = await tmdb.details(
        const LookupMatch(
          source: 'tmdb:movie:1',
          type: MediaType.movies,
          title: 'A Movie',
        ),
      );
      expect(movie.network, isNull);
    },
  );

  test('searches shows by name and first air date', () async {
    final tmdb = source(
      (_) async => json(200, {
        'results': [
          {
            'id': 100088,
            'name': 'The Last of Us',
            'first_air_date': '2023-01-15',
          },
        ],
      }),
    );
    final hits = await tmdb.search(
      'last of us',
      type: MediaType.shows,
      limit: 1,
    );
    expect(sent.single.url.path, '/3/search/tv');
    expect(hits.single.source, 'tmdb:tv:100088');
    expect(hits.single.title, 'The Last of Us');
    expect(hits.single.released, const Released(2023, 1, 15));
  });

  test('details add the director, the genres and the full date', () async {
    final tmdb = source(
      (_) async => json(200, {
        'id': 564,
        'title': 'The Mummy',
        'release_date': '1999-04-16',
        'overview': 'Full overview.',
        'poster_path': '/mummy.jpg',
        'genres': [
          {'id': 12, 'name': 'Adventure'},
          {'id': 14, 'name': 'Fantasy'},
        ],
        'credits': {
          'cast': [
            {'order': 0, 'name': 'Brendan Fraser'},
            {'order': 1, 'name': 'Rachel Weisz'},
            {'order': 2, 'name': 'John Hannah'},
            {'order': 3, 'name': 'Arnold Vosloo'},
          ],
          'crew': [
            {'job': 'Producer', 'name': 'Someone'},
            {'job': 'Director', 'name': 'Stephen Sommers'},
          ],
        },
      }),
    );
    const plain = LookupMatch(
      type: MediaType.movies,
      title: 'The Mummy',
      source: 'tmdb:movie:564',
    );
    final full = await tmdb.details(plain);
    expect(sent.single.url.path, '/3/movie/564');
    expect(sent.single.url.queryParameters, {'append_to_response': 'credits'});
    expect(full.creator, 'Stephen Sommers');
    // The top three billed, in order (Add / edit entry suggests them as actor
    // tags).
    expect(full.cast, ['Brendan Fraser', 'Rachel Weisz', 'John Hannah']);
    expect(full.tags, ['Adventure', 'Fantasy']);
    expect(full.description, 'Full overview.');
    expect(full.source, plain.source);
  });

  test('show details use the creators', () async {
    final tmdb = source(
      (_) async => json(200, {
        'id': 100088,
        'name': 'The Last of Us',
        'first_air_date': '2023-01-15',
        'created_by': [
          {'name': 'Craig Mazin'},
          {'name': 'Neil Druckmann'},
        ],
        'genres': [
          {'name': 'Drama'},
        ],
        'credits': {
          'cast': [
            {'name': 'Pedro Pascal'},
            {'name': 'Bella Ramsey'},
          ],
        },
      }),
    );
    final full = await tmdb.details(
      const LookupMatch(
        type: MediaType.shows,
        title: 'The Last of Us',
        source: 'tmdb:tv:100088',
      ),
    );
    expect(sent.single.url.path, '/3/tv/100088');
    // Shows ask for the credits too, for the cast.
    expect(sent.single.url.queryParameters, {'append_to_response': 'credits'});
    expect(full.creator, 'Craig Mazin, Neil Druckmann');
    expect(full.cast, ['Pedro Pascal', 'Bella Ramsey']);
    expect(full.released, const Released(2023, 1, 15));
  });

  final lastOfUsSeasons = {
    'id': 100088,
    'name': 'The Last of Us',
    'seasons': [
      {'season_number': 0, 'air_date': '2023-01-09', 'name': 'Specials'},
      {'season_number': 1, 'air_date': '2023-01-15'},
      {'season_number': 2, 'air_date': '2025-04-13'},
      {'season_number': 3, 'air_date': null},
      {'season_number': 4, 'air_date': ''},
    ],
  };

  test('show details carry the seasons, specials left out', () async {
    final tmdb = source((_) async => json(200, lastOfUsSeasons));
    final full = await tmdb.details(
      const LookupMatch(
        type: MediaType.shows,
        title: 'The Last of Us',
        source: 'tmdb:tv:100088',
      ),
    );
    expect(full.seasons, const [
      Season(season: 1, released: Released(2023, 1, 15)),
      Season(season: 2, released: Released(2025, 4, 13)),
      Season(season: 3),
      Season(season: 4),
    ]);
  });

  test('seasons asks the show alone; a movie has none', () async {
    final tmdb = source((_) async => json(200, lastOfUsSeasons));
    final seasons = await tmdb.seasons('tmdb:tv:100088');
    expect(sent.single.url.path, '/3/tv/100088');
    expect(sent.single.url.queryParameters, isEmpty);
    expect([for (final s in seasons!.seasons) s.season], [1, 2, 3, 4]);
    expect(seasons.canceled, isFalse);
    expect(await tmdb.seasons('tmdb:movie:564'), isNull);
  });

  group('splits (section 10c)', () {
    Map<String, Object?> episode(int order, String aired, String name) => {
      'order': order,
      'air_date': aired,
      'name': name,
      'runtime': 24,
    };

    /// One plain season of 38; a story-arc group of two, a "Seasons" group
    /// (type 7) that splits it in two with a specials group, its groups
    /// out of order, an absolute order of one (left out), and a Netflix
    /// group (type 4) with named seasons.
    Future<http.Response> handler(
      http.Request request,
    ) async => switch (request.url.path) {
      '/3/tv/7' => json(200, {
        'status': 'Returning Series',
        'seasons': [
          {'season_number': 0, 'air_date': '2023-10-01', 'episode_count': 4},
          {'season_number': 1, 'air_date': '2023-09-29', 'episode_count': 38},
        ],
      }),
      '/3/tv/7/episode_groups' => json(200, {
        'results': [
          {'id': 'arcs', 'name': 'Story Arcs', 'type': 5, 'group_count': 2},
          {'id': 'abs', 'name': 'Absolute', 'type': 2, 'group_count': 1},
          {'id': 'tv', 'name': 'Seasons', 'type': 7, 'group_count': 3},
          {'id': 'nf', 'name': 'Streaming', 'type': 4, 'group_count': 2},
        ],
      }),
      '/3/tv/episode_group/nf' => json(200, {
        'type': 4,
        'name': 'Streaming',
        'network': {'name': 'Netflix'},
        'groups': [
          {
            'name': 'Journey (1-2)',
            'order': 0,
            'episodes': [
              episode(0, '2023-09-29', 'One'),
              episode(1, '2023-10-06', 'Two'),
            ],
          },
          {
            'name': 'Season 2',
            'order': 1,
            'episodes': [episode(0, '2024-01-05', 'Three')],
          },
        ],
      }),
      '/3/tv/episode_group/tv' => json(200, {
        'type': 7,
        'groups': [
          {
            'name': 'Season 2',
            'order': 2,
            'episodes': [
              episode(1, '2026-01-23', 'Episode 2'),
              episode(0, '2026-01-16', 'The Journey North'),
            ],
          },
          {
            'name': 'Specials',
            'order': 0,
            'episodes': [episode(0, '2023-10-01', 'Recap')],
          },
          {
            'name': 'Season 1',
            'order': 1,
            'episodes': [episode(0, '2023-09-29', 'The Journey\'s End')],
          },
        ],
      }),
      '/3/tv/episode_group/arcs' => json(200, {
        'type': 5,
        'groups': [
          {
            'name': 'Journey Arc',
            'order': 0,
            'episodes': [
              episode(0, '2023-09-29', 'One'),
              episode(1, '2023-10-06', 'Two'),
            ],
          },
          {
            'name': 'Exam Arc',
            'order': 1,
            'episodes': [episode(0, '2024-01-05', 'Three')],
          },
        ],
      }),
      '/3/tv/episode_group/abs' => json(200, {
        'type': 2,
        'groups': [
          {
            'name': 'All',
            'order': 0,
            'episodes': [episode(0, '2023-09-29', 'One')],
          },
        ],
      }),
      _ => json(404, {'status_message': 'not found'}),
    };

    test('the season list, then the groups by type, arcs named, a '
        'service named; absolute orders left out', () async {
      final tmdb = source(handler);
      final splits = await tmdb.seasonSplits('tmdb:tv:7');
      expect(splits!.map((s) => s.id), [
        SeasonSplit.tmdbSeasonsId,
        'tmdb:group:tv',
        'tmdb:group:nf',
        'tmdb:group:arcs',
      ]);
      expect(splits[0].long, isFalse);
      // The Netflix group: its service, its names cleaned, a bare one
      // dropped.
      expect(splits[2].service, 'Netflix');
      expect(splits[2].arcs, isFalse);
      expect(splits[2].seasons.map((s) => s.name), ['Journey', null]);
      expect(splits[2].label, '2 seasons · Netflix');
      expect(splits[3].service, isNull);
      expect(splits[0].seasons, const [
        SeasonSpan(season: 1, episodes: 38, released: Released(2023, 9, 29)),
      ]);
      // Numbered from 1 in the group's order, specials left out, dated by
      // the first episode, unnamed.
      expect(splits[1].arcs, isFalse);
      expect(splits[1].seasons, const [
        SeasonSpan(season: 1, episodes: 1, released: Released(2023, 9, 29)),
        SeasonSpan(season: 2, episodes: 2, released: Released(2026, 1, 16)),
      ]);
      expect(splits[3].arcs, isTrue);
      expect(splits[3].seasons.map((s) => s.name), ['Journey', 'Exam']);
      // Each group read once a session.
      await tmdb.seasonSplits('tmdb:tv:7');
      expect(
        sent.where((r) => r.url.path.contains('episode_group/')),
        hasLength(3),
      );
      // An anime's TMDB show stands in for an AniList source.
      expect(
        await tmdb.seasonSplits('anilist:1', tmdb: 'tmdb:tv:7'),
        hasLength(4),
      );
      expect(await tmdb.seasonSplits('anilist:1'), isNull);
    });

    test('the seasons are the plain list, for an anime too', () async {
      final tmdb = source(handler);
      final found = await tmdb.seasons('tmdb:tv:7', anime: true);
      expect(found!.seasons, const [
        Season(season: 1, released: Released(2023, 9, 29)),
      ]);
      expect(found.kind, EntryKind.series);
      expect((await tmdb.seasons('tmdb:tv:7'))!.kind, isNull);
    });

    test('a split\'s seasons and episodes', () async {
      final tmdb = source(handler);
      final group = await tmdb.splitSeasons('tmdb:tv:7', 'tmdb:group:tv');
      expect(group!.seasons, const [
        Season(season: 1, released: Released(2023, 9, 29)),
        Season(season: 2, released: Released(2026, 1, 16)),
      ]);
      final own = await tmdb.splitSeasons(
        'tmdb:tv:7',
        SeasonSplit.tmdbSeasonsId,
      );
      expect(own!.seasons, hasLength(1));
      expect(await tmdb.splitSeasons('tmdb:tv:7', 'tmdb:group:gone'), isNull);
      expect(
        await tmdb.splitSeasons('tmdb:tv:7', SeasonSplit.anilistId),
        isNull,
      );

      final episodes = await tmdb.seasonEpisodes(
        'tmdb:tv:7',
        2,
        from: 'tmdb:group:tv',
      );
      expect(episodes, const [
        (
          number: 1,
          title: 'The Journey North',
          aired: Released(2026, 1, 16),
          runtime: 24,
        ),
        (number: 2, title: null, aired: Released(2026, 1, 23), runtime: 24),
      ]);
      expect(
        await tmdb.seasonEpisodes('tmdb:tv:7', 3, from: 'tmdb:group:tv'),
        isEmpty,
      );
      expect(tmdb.isOwnSplit(SeasonSplit.tmdbSeasonsId), isTrue);
      expect(tmdb.isOwnSplit('tmdb:group:tv'), isFalse);
    });

    test('a show without groups has its list alone', () async {
      final tmdb = source(
        (request) async => request.url.path == '/3/tv/7/episode_groups'
            ? json(404, {'status_message': 'not found'})
            : handler(request),
      );
      final splits = await tmdb.seasonSplits('tmdb:tv:7');
      expect(splits, hasLength(1));
      expect(sent.any((r) => r.url.path.contains('episode_group/')), isFalse);
    });

    test('episodes from a day: none aired then is no answer', () async {
      final tmdb = source(
        (request) async => request.url.path == '/3/tv/7/season/1'
            ? json(200, {
                'episodes': [
                  {'episode_number': 1, 'air_date': '2023-09-29'},
                  {'episode_number': 2, 'air_date': '2023-10-06'},
                  {'episode_number': 3, 'air_date': '2023-10-13'},
                ],
              })
            : handler(request),
      );
      // A day off, for time zones, is the same day.
      final found = await tmdb.episodesFrom(
        'tmdb:tv:7',
        const Released(2023, 10, 5),
        5,
      );
      expect(found!.map((e) => e.number), [2, 3]);
      expect(
        await tmdb.episodesFrom('tmdb:tv:7', const Released(2024, 1, 1), 2),
        isNull,
      );
    });

    test('season spans carry the episode counts, specials left out', () async {
      final tmdb = source(handler);
      expect(await tmdb.seasonSpans('tmdb:tv:7'), const [
        SeasonSpan(season: 1, episodes: 38, released: Released(2023, 9, 29)),
      ]);
    });
  });

  test('a show TMDB marks Canceled says so', () async {
    final tmdb = source(
      (_) async => json(200, {...lastOfUsSeasons, 'status': 'Canceled'}),
    );
    expect((await tmdb.seasons('tmdb:tv:100088'))!.canceled, isTrue);
  });

  test(
    'season episodes: titles, dates, runtimes; placeholders are none',
    () async {
      final tmdb = source(
        (_) async => json(200, {
          'season_number': 2,
          'episodes': [
            {
              'episode_number': 2,
              'name': 'Episode 2',
              'air_date': '2026-10-29',
              'runtime': null,
            },
            {
              'episode_number': 1,
              'name': 'The Big Return',
              'air_date': '2026-10-22',
              'runtime': 22,
            },
            {'episode_number': 3, 'name': '', 'air_date': null, 'runtime': 0},
            {'name': 'No number'},
          ],
        }),
      );
      final episodes = await tmdb.seasonEpisodes('tmdb:tv:2190', 2);
      expect(sent.single.url.path, '/3/tv/2190/season/2');
      expect(episodes, const [
        (
          number: 1,
          title: 'The Big Return',
          aired: Released(2026, 10, 22),
          runtime: 22,
        ),
        (number: 2, title: null, aired: Released(2026, 10, 29), runtime: null),
        (number: 3, title: null, aired: null, runtime: null),
      ]);
    },
  );

  test(
    'a season TMDB does not know has no episodes; a movie has none',
    () async {
      final tmdb = source(
        (_) async => json(404, {'status_message': 'not found'}),
      );
      expect(await tmdb.seasonEpisodes('tmdb:tv:2190', 40), isEmpty);
      expect(await tmdb.seasonEpisodes('tmdb:movie:564', 1), isNull);
      final offline = source((_) async => throw const SocketException('down'));
      await expectLater(
        offline.seasonEpisodes('tmdb:tv:2190', 1),
        throwsA(
          isA<LookupException>().having(
            (e) => e.failure,
            'failure',
            LookupFailure.offline,
          ),
        ),
      );
    },
  );

  test('every season but the specials is listable; in an episode group one '
      'without a date needs a dated one after it', () {
    const undated = [
      Season(season: 1),
      Season(season: 2, released: Released(2025)),
      Season(season: 3),
    ];
    expect(Season.listable(undated), undated);
    expect(
      Season.listable(undated, from: 'tmdb:group:5f'),
      undated.take(2).toList(),
    );
    expect(
      Season.listable(const [
        Season(season: 2, released: Released(2025)),
        Season(season: 1, released: Released(2024), status: EntryStatus.done),
        Season(season: 3, released: Released(2027)),
        Season(season: 4),
        Season(season: 0, released: Released(2023)),
      ]),
      const [
        Season(season: 1, released: Released(2024)),
        Season(season: 2, released: Released(2025)),
        Season(season: 3, released: Released(2027)),
        Season(season: 4),
      ],
    );
  });

  test('match wants the same title and prefers the year', () async {
    final tmdb = source((_) async => json(200, mummySearch));
    final byYear = await tmdb.match(
      'The Mummy',
      type: MediaType.movies,
      year: 1999,
    );
    expect(
      sent.single.url.queryParameters.containsKey('primary_release_year'),
      isFalse,
    );
    expect(byYear!.source, 'tmdb:movie:564');
    final remake = await tmdb.match(
      'mummy',
      type: MediaType.movies,
      year: 2018,
    );
    expect(remake!.source, 'tmdb:movie:282035');
    expect(
      await tmdb.match('The Mummy', type: MediaType.movies, year: 1950),
      isNull,
    );
    expect(await tmdb.match('Something Else', type: MediaType.movies), isNull);
    expect(
      (await tmdb.match('The Mummy', type: MediaType.movies))!.source,
      'tmdb:movie:564',
    );
  });

  test('maps 429, other statuses and no connection', () async {
    Future<LookupFailure> failureOf(
      Future<http.Response> Function(http.Request) handler,
    ) async {
      try {
        await source(handler).search('x', type: MediaType.movies);
      } on LookupException catch (e) {
        return e.failure;
      }
      fail('did not throw');
    }

    expect(
      await failureOf((_) async => json(429, {})),
      LookupFailure.rateLimited,
    );
    expect(
      await failureOf(
        (_) async => json(401, {'status_message': 'Invalid API key'}),
      ),
      LookupFailure.other,
    );
    expect(
      await failureOf((_) => throw const SocketException('down')),
      LookupFailure.offline,
    );
    expect(
      await failureOf((_) async => http.Response('<html>', 200)),
      LookupFailure.other,
    );
  });

  test('without a token nothing is asked and the failure says so', () async {
    final tmdb = source((_) async => json(200, mummySearch), token: '');
    expect(tmdb.isConfigured, isFalse);
    await expectLater(
      tmdb.search('x', type: MediaType.movies),
      throwsA(
        isA<LookupException>().having(
          (e) => e.failure,
          'failure',
          LookupFailure.notConfigured,
        ),
      ),
    );
    expect(sent, isEmpty);
  });

  group('collections', () {
    final fellowship = {
      'id': 120,
      'title': 'The Lord of the Rings: The Fellowship of the Ring',
      'release_date': '2001-12-18',
      'belongs_to_collection': {
        'id': 119,
        'name': 'The Lord of the Rings Collection',
      },
      'credits': {'crew': [], 'cast': []},
      'genres': [],
    };
    final collection = {
      'id': 119,
      'name': 'The Lord of the Rings Collection',
      'parts': [
        {
          'id': 122,
          'title': 'The Lord of the Rings: The Return of the King',
          'release_date': '2003-12-17',
          'poster_path': '/rotk.jpg',
        },
        {
          'id': 120,
          'title': 'The Lord of the Rings: The Fellowship of the Ring',
          'release_date': '2001-12-18',
        },
        {
          'id': 121,
          'title': 'The Lord of the Rings: The Two Towers',
          'release_date': '2002-12-18',
        },
        {
          'id': 999,
          'title': 'The Lord of the Rings: Untitled',
          'release_date': '',
        },
      ],
    };
    Future<http.Response> handler(http.Request request) async {
      if (request.url.path == '/3/collection/119') return json(200, collection);
      return json(200, fellowship);
    }

    test(
      'details names the collection as the series, numbered by date',
      () async {
        final tmdb = source(handler);
        final full = await tmdb.details(
          const LookupMatch(
            type: MediaType.movies,
            title: 'The Lord of the Rings: The Fellowship of the Ring',
            source: 'tmdb:movie:120',
          ),
        );
        expect(
          full.series,
          const Series(name: 'The Lord of the Rings', number: 1),
        );
        expect(sent.map((r) => r.url.path), [
          '/3/movie/120',
          '/3/collection/119',
        ]);
      },
    );

    test('seriesParts lists the parts in date order, undated last', () async {
      final tmdb = source(handler);
      final parts = await tmdb.seriesParts('tmdb:movie:120');
      expect(parts!.name, 'The Lord of the Rings');
      expect(parts.parts.map((p) => (p.number, p.title, p.year, p.source)), [
        (
          1,
          'The Lord of the Rings: The Fellowship of the Ring',
          2001,
          'tmdb:movie:120',
        ),
        (2, 'The Lord of the Rings: The Two Towers', 2002, 'tmdb:movie:121'),
        (
          3,
          'The Lord of the Rings: The Return of the King',
          2003,
          'tmdb:movie:122',
        ),
        (4, 'The Lord of the Rings: Untitled', null, 'tmdb:movie:999'),
      ]);
      // A part's poster at the cache size, for the add sheet; none for a
      // part without one.
      expect(parts.parts.map((p) => p.cover), [
        null,
        null,
        'https://image.tmdb.org/t/p/w342/rotk.jpg',
        null,
      ]);
    });

    test('a movie in no collection, or a show, has none', () async {
      final tmdb = source(
        (_) async => json(200, {...fellowship, 'belongs_to_collection': null}),
      );
      expect(await tmdb.seriesParts('tmdb:movie:120'), isNull);
      expect(
        (await tmdb.details(
          const LookupMatch(
            type: MediaType.movies,
            title: 'x',
            source: 'tmdb:movie:120',
          ),
        )).series,
        isNull,
      );
      expect(await tmdb.seriesParts('tmdb:tv:100088'), isNull);
    });
  });

  group('movieDates (Settings › Movies › Release dates)', () {
    test('the earliest theatrical and digital dates anywhere; a limited '
        'release stands in for the cinemas', () async {
      Map<String, Object?> country(String code, List<(int, String)> dates) => {
        'iso_3166_1': code,
        'release_dates': [
          for (final (type, date) in dates)
            {'type': type, 'release_date': '${date}T00:00:00.000Z'},
        ],
      };
      final tmdb = source(
        (_) async => json(200, {
          'id': 120,
          'results': [
            country('US', [
              (1, '2026-12-01'),
              (3, '2026-12-18'),
              (4, '2027-02-10'),
            ]),
            country('GB', [(3, '2026-12-17'), (4, '2027-02-03')]),
            country('SE', [(2, '2026-11-20'), (5, '2027-04-01')]),
          ],
        }),
      );
      expect(
        await tmdb.movieDates('tmdb:movie:120'),
        const MovieDates(
          cinema: Released(2026, 12, 17),
          digital: Released(2027, 2, 3),
        ),
      );
      expect(sent.single.url.path, '/3/movie/120/release_dates');
      expect(await tmdb.movieDates('tmdb:tv:100088'), isNull);
      expect(sent, hasLength(1));

      expect(
        TmdbSource.movieDatesFrom({
          'results': [
            country('SE', [(2, '2026-11-20')]),
          ],
        }),
        const MovieDates(cinema: Released(2026, 11, 20)),
      );
      expect(TmdbSource.movieDatesFrom({'results': []}), const MovieDates());
    });
  });

  group('releaseDate', () {
    test('a movie\'s date as TMDB has it now; a show has none', () async {
      final tmdb = source(
        (_) async => json(200, {'id': 120, 'release_date': '2027-12-17'}),
      );
      expect(
        await tmdb.releaseDate('tmdb:movie:120'),
        const Released(2027, 12, 17),
      );
      expect(sent.single.url.path, '/3/movie/120');
      expect(await tmdb.releaseDate('tmdb:tv:100088'), isNull);
      expect(sent, hasLength(1));
    });

    test('an empty date is nothing learned', () async {
      final tmdb = source(
        (_) async => json(200, {'id': 120, 'release_date': ''}),
      );
      expect(await tmdb.releaseDate('tmdb:movie:120'), isNull);
    });

    test('collection parts carry their full date', () async {
      final tmdb = source((request) async {
        if (request.url.path == '/3/collection/119') {
          return json(200, {
            'id': 119,
            'name': 'The Lord of the Rings Collection',
            'parts': [
              {'id': 120, 'title': 'Fellowship', 'release_date': '2001-12-18'},
              {'id': 1, 'title': 'Gollum', 'release_date': '2027-12-17'},
              {'id': 2, 'title': 'Untitled', 'release_date': ''},
            ],
          });
        }
        return json(200, {
          'id': 120,
          'belongs_to_collection': {
            'id': 119,
            'name': 'The Lord of the Rings Collection',
          },
        });
      });
      final parts = await tmdb.seriesParts('tmdb:movie:120');
      expect(parts!.parts.map((p) => p.released), [
        const Released(2001, 12, 18),
        const Released(2027, 12, 17),
        null,
      ]);
    });
  });

  group('followed creators', () {
    test(
      'a person: the most popular hit, with deathday; then their credits ahead',
      () async {
        final tmdb = source((request) async {
          switch (request.url.path) {
            case '/3/search/person':
              return json(200, {
                'results': [
                  {'id': 190, 'name': 'Clint Eastwood'},
                  {'id': 191, 'name': 'Clint Eastwood Jr.'},
                ],
              });
            case '/3/person/190':
              return json(200, {
                'id': 190,
                'name': 'Clint Eastwood',
                'deathday': null,
              });
            case '/3/person/190/combined_credits':
              return json(200, {
                'cast': [
                  {
                    'id': 1,
                    'media_type': 'movie',
                    'title': 'Old Role',
                    'release_date': '1992-08-07',
                  },
                  {
                    'id': 2,
                    'media_type': 'movie',
                    'title': 'Coming Role',
                    'release_date': '2027-02-12',
                    'poster_path': '/c.jpg',
                  },
                ],
                'crew': [
                  {
                    'id': 2,
                    'media_type': 'movie',
                    'title': 'Coming Role',
                    'release_date': '2027-02-12',
                    'job': 'Producer',
                  },
                  {
                    'id': 2,
                    'media_type': 'movie',
                    'title': 'Coming Role',
                    'release_date': '2027-02-12',
                    'job': 'Director',
                  },
                  {
                    'id': 6,
                    'media_type': 'tv',
                    'name': 'Produced Show',
                    'first_air_date': '2026-11-25',
                    'job': 'Executive Producer',
                  },
                  {
                    'id': 7,
                    'media_type': 'movie',
                    'title': 'Executive Only',
                    'release_date': '2027-03-01',
                    'job': 'Executive Producer',
                  },
                  {
                    'id': 8,
                    'media_type': 'movie',
                    'title': 'Written',
                    'release_date': '2027-04-01',
                    'job': 'Screenplay',
                  },
                  {
                    'id': 9,
                    'media_type': 'tv',
                    'name': 'Edited Show',
                    'first_air_date': '2027-05-01',
                    'job': 'Editor',
                  },
                  {
                    'id': 3,
                    'media_type': 'tv',
                    'name': 'A Show',
                    'first_air_date': '2026-12-01',
                    'job': 'Creator',
                  },
                  {
                    'id': 4,
                    'media_type': 'movie',
                    'title': 'Produced Only',
                    'release_date': '2027-01-01',
                    'job': 'Producer',
                  },
                  {
                    'id': 5,
                    'media_type': 'movie',
                    'title': 'Just Out',
                    'release_date': '2026-10-10',
                    'job': 'Director',
                  },
                ],
              });
          }
          return json(404, {'status_message': 'not found'});
        });
        final found = await tmdb.findCreator(
          FollowKind.directors,
          'Clint Eastwood',
        );
        expect(found, (providerId: 'tmdb:person:190', inactive: null));
        expect(sent.map((r) => r.url.path), [
          '/3/search/person',
          '/3/person/190',
        ]);

        final today = DateTime(2026, 10, 30);
        final directed = await tmdb.creatorReleases(
          'tmdb:person:190',
          FollowKind.directors,
          today: today,
        );
        // Directing and creating, and besides those (owner's decision,
        // 2026-11-29) executive producing, producing or writing a show and
        // writing or producing a movie, each with its role; an executive
        // producer of a movie and an editor are not followed for it. A
        // title he both produced and directed is one credit, the director's.
        expect(
          [for (final m in directed) '${m.title}: ${m.creditRole}'],
          [
            'Just Out: null',
            'Produced Show: Executive producer',
            'A Show: null',
            'Produced Only: Producer',
            'Coming Role: null',
            'Written: Screenplay',
          ],
        );
        expect(directed[4].source, 'tmdb:movie:2');
        expect(directed[2].source, 'tmdb:tv:3');
        expect(directed[2].type, MediaType.shows);
        final acted = await tmdb.creatorReleases(
          'tmdb:person:190',
          FollowKind.actors,
          today: today,
        );
        expect(acted.map((m) => m.title), ['Coming Role']);
        expect(acted.single.creditRole, isNull);
        expect(acted.single.coverUrl, endsWith('/w185/c.jpg'));
      },
    );

    test('a dead person says so', () async {
      final tmdb = source((request) async {
        if (request.url.path == '/3/search/person') {
          return json(200, {
            'results': [
              {'id': 3, 'name': 'Sean Connery'},
            ],
          });
        }
        return json(200, {'id': 3, 'deathday': '2020-10-31'});
      });
      final found = await tmdb.findCreator(FollowKind.actors, 'Sean Connery');
      expect(found!.inactive, const Inactive(InactiveReason.died, year: 2020));
      final none = source((_) async => json(200, {'results': []}));
      expect(await none.findCreator(FollowKind.actors, 'Nobody'), isNull);
    });

    test('a company: the exact name, then its movies by discover', () async {
      final tmdb = source((request) async {
        if (request.url.path == '/3/search/company') {
          return json(200, {
            'results': [
              {'id': 1, 'name': 'Pixar Animation Studios'},
              {'id': 3, 'name': 'Pixar'},
            ],
          });
        }
        expect(request.url.path, '/3/discover/movie');
        expect(request.url.queryParameters['with_companies'], '3');
        expect(
          request.url.queryParameters['primary_release_date.gte'],
          '2026-09-30',
        );
        return json(200, {
          'results': [
            {'id': 9, 'title': 'Toy Story 5', 'release_date': '2026-06-19'},
          ],
        });
      });
      expect(await tmdb.findCreator(FollowKind.studios, 'Pixar'), (
        providerId: 'tmdb:company:3',
        inactive: null,
      ));
      final movies = await tmdb.creatorReleases(
        'tmdb:company:3',
        FollowKind.studios,
        today: DateTime(2026, 10, 30),
      );
      expect(movies.single.source, 'tmdb:movie:9');
    });
  });
}
