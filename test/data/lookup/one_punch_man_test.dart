import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:library_app/data/lookup/anilist_source.dart';
import 'package:library_app/data/lookup/arm_ids.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/lookup/season_check.dart';
import 'package:library_app/data/lookup/season_parts.dart';
import 'package:library_app/data/lookup/tmdb_source.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/models/season_split.dart';
import 'package:library_app/data/operations/season_operations.dart';
import 'package:library_app/features/library/upcoming.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/widgets/labels.dart';

/// One Punch Man as the sources had it on 2026-12-06
/// (`test/fixtures/one_punch_man.json`: AniList's chain query for 21087,
/// 153800 and 204747, ARM's rows for the four season entries, and the
/// TMDB show 63926 with its season list and its two story-arc groups, cut
/// down to the fields read). AniList lists "One Punch Man 3 Part 2" for
/// 2027-01-09, not yet released, and ARM has no TVDB season for it yet.
///
/// The owner's entry was in TMDB's "Sagas" group, got AniList's season 5
/// written onto it, and after "Split into" moved it to AniList's three
/// seasons, Coming soon lost the January date (2026-12-05 and 12-06; the
/// desktop's commits b20e41e and 68900da). What must hold on the phone:
/// AniList's split has three seasons, the season check adds none and
/// records part 3.2, Coming soon lists it with season 3 not set, and in
/// "Sagas" the show never gets a season 4 or 5.
void main() {
  final recorded = jsonDecode(
    File('test/fixtures/one_punch_man.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final anilist = recorded['anilist'] as Map<String, Object?>;
  final arm = recorded['arm'] as Map<String, Object?>;
  final tmdb = recorded['tmdb'] as Map<String, Object?>;

  final now = DateTime(2026, 12, 6, 9);
  final today = DateTime(2026, 12, 6);
  const sagas = 'tmdb:group:6346ae5b9bcd0f007d321cac';
  const id = 'anime/one-punch-man-2015';

  late List<http.Request> sent;
  late AniListSource source;
  late MemoryComingPartsStore parts;
  late SeasonCheck check;

  http.Response json(int status, Object? body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  // One source for the file: AniList is asked two seconds apart.
  setUpAll(() {
    sent = [];
    final client = MockClient((request) async {
      sent.add(request);
      switch (request.url.host) {
        case 'arm.haglund.dev':
          final row = arm[request.url.queryParameters['id']];
          return row == null ? json(404, null) : json(200, row);
        case 'api.themoviedb.org':
          final answer = tmdb[request.url.path];
          return answer == null
              ? json(404, {'status_message': 'not recorded'})
              : json(200, answer);
      }
      final body = jsonDecode(request.body) as Map<String, Object?>;
      final asked = (body['variables'] as Map<String, Object?>)['id'];
      final answer = anilist['$asked'];
      // Only the chain was recorded: anything else is a test gone astray.
      if (answer == null || (body['query'] as String).contains('airing')) {
        return json(404, {
          'errors': [
            {'message': 'not recorded', 'status': 404},
          ],
        });
      }
      return json(200, answer);
    });
    source = AniListSource(
      client,
      tmdb: TmdbSource(client, token: 'tok'),
      arm: ArmIds(client),
      today: () => today,
    );
  });

  setUp(() {
    parts = MemoryComingPartsStore();
    check = SeasonCheck(
      lookups: LookupService([source]),
      store: MemorySeasonCheckStore(),
      parts: parts,
    );
  });

  Entry onePunchMan(List<Season> seasons, String from) => Entry(
    id: id,
    type: MediaType.anime,
    title: 'One Punch Man',
    status: Season.showStatus(seasons, today),
    added: DateTime(2026, 1, 1),
    source: 'anilist:21087',
    tmdb: 'tmdb:tv:63926',
    kind: EntryKind.series,
    seasonsFrom: from,
    seasons: seasons,
  );

  // After "Split into": seasons 1 and 2 keep Done, season 3 came in with
  // no status (the group had no episodes of it).
  final inAniList = onePunchMan(const [
    Season(
      season: 1,
      released: Released(2015, 10, 5),
      status: EntryStatus.done,
    ),
    Season(
      season: 2,
      released: Released(2019, 4, 10),
      status: EntryStatus.done,
    ),
    Season(season: 3, released: Released(2025, 10, 12)),
  ], SeasonSplit.anilistId);

  // Before: the two arcs of "Sagas" that have episodes.
  final inSagas = onePunchMan(const [
    Season(
      season: 1,
      released: Released(2015, 10, 5),
      status: EntryStatus.done,
    ),
    Season(
      season: 2,
      released: Released(2015, 11, 2),
      status: EntryStatus.done,
    ),
  ], sagas);

  test('AniList\'s split has three seasons: Part 2 folds into season 3 by '
      'its title, ARM not mapping it yet', () async {
    final seasons = await source.seasons('anilist:21087', anime: true);
    expect(seasons!.seasons, const [
      Season(season: 1, released: Released(2015, 10, 5)),
      Season(season: 2, released: Released(2019, 4, 10)),
      Season(season: 3, released: Released(2025, 10, 12)),
    ]);
    expect(seasons.kind, EntryKind.series);
    // The walk: the first entry and the third, each with its neighbors;
    // the OVA listed as a prequel starts later and is not followed. ARM
    // was asked about the four season entries and has no row for the last.
    expect(sent.where((r) => r.url.host == 'graphql.anilist.co'), hasLength(2));
    expect(
      sent
          .where((r) => r.url.host == 'arm.haglund.dev')
          .map((r) => r.url.queryParameters['id']),
      ['21087', '97668', '153800', '204747'],
    );
    expect(await source.seasonParts('anilist:21087'), [
      (season: 3, part: 2, released: const Released(2027, 1, 9)),
    ]);

    final found = (await source.seasonSplits(
      'anilist:21087',
      tmdb: 'tmdb:tv:63926',
    ))!;
    // Its entries one by one: the part is the fourth there, and only
    // there. With no episode count yet it tells no split apart, so the
    // sheet lists the two as one.
    expect(found.firstWhere((s) => s.has(SeasonSplit.anilistPartsId)).count, 4);
    final splits = SeasonSplit.distinct(found);
    final own = splits.firstWhere((s) => s.has(SeasonSplit.anilistId));
    expect(own.count, 3);
    expect(own.shape, [12, 12, 12]);
    expect(SeasonSplit.automatic(splits), own);
    // "Sagas": two arcs with episodes, 24 of TMDB's 37.
    final group = splits.firstWhere((s) => s.has(sagas));
    expect(group.count, 2);
    expect(group.coverage(splits), 'Covers 24 of 37 episodes');
  });

  test('in AniList\'s split the season check adds no season and records '
      'part 3.2; Coming soon lists it with season 3 not set', () async {
    final library = Library(entries: [inAniList]);
    final result = await check.run(library, now);
    expect(result.complete, isTrue);
    expect(result.operations, isEmpty);
    expect(await parts.read(), const [
      ComingPart(
        entryId: id,
        season: 3,
        part: 2,
        released: Released(2027, 1, 9),
      ),
    ]);

    final items = upcomingItems(
      library.entries,
      parts: const [],
      comingParts: await parts.read(),
      prefs: const DisplayPreferences(),
      today: today,
    );
    final row = items.single;
    expect(
      '${row.detail} · ${comingSoonLabel(row.released!, today: today)}',
      'Season 3, Part 2 · Jan 9, 2027',
    );
    expect(row.season!.status, isNull);
    expect(row.wanted, isTrue, reason: 'on the Library tab and the home');
    expect(wantedUpcoming(items), [row]);
  });

  test('in TMDB\'s "Sagas" group the show never gets a season 4 or 5: the '
      'date is "New episodes"', () async {
    var library = Library(entries: [inSagas]);
    final result = await check.run(library, now);
    expect(result.complete, isTrue);
    expect(result.operations.whereType<AddSeasons>(), isEmpty);
    for (final operation in result.operations) {
      library = operation.apply(library);
    }
    expect(library.entryById(id)!.seasons!.map((s) => s.season), [1, 2]);
    expect(await parts.read(), [
      ComingPart.newEpisodes(entryId: id, released: const Released(2027, 1, 9)),
    ]);
    final row = upcomingItems(
      library.entries,
      parts: const [],
      comingParts: await parts.read(),
      prefs: const DisplayPreferences(),
      today: today,
    ).single;
    expect(row.detail, UpcomingItem.newEpisodesLabel);
    expect(row.season, isNull);
  });
}
