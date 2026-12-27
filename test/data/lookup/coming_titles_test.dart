import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/announced.dart';
import 'package:library_app/data/lookup/igdb_source.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/lookup/season_parts.dart';
import 'package:library_app/data/lookup/series_check.dart';
import 'package:library_app/data/lookup/text_clean.dart';
import 'package:library_app/data/lookup/tmdb_source.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/upcoming/creator_lookup.dart';
import 'package:library_app/data/upcoming/series_evidence.dart';
import 'package:library_app/features/library/home_sections.dart';
import 'package:library_app/features/library/library_filter.dart';
import 'package:library_app/features/library/upcoming.dart';
import 'package:library_app/features/settings/display_preferences.dart';

typedef _Json = Map<String, Object?>;

/// The cases both apps run (`assets/fixtures/coming_titles.json` in
/// `ekmanch/libri-kde`): what counts as coming, what Coming soon and
/// Discover list of a library, and which titles without a date they take
/// from the providers. The two apps must never differ.
void main() {
  final fixture = jsonDecode(
    File('test/fixtures/coming_titles.json').readAsStringSync(),
  ) as _Json;
  final today = DateTime.parse(fixture['today']! as String);
  List<_Json> cases(String key) => (fixture[key]! as List).cast<_Json>();
  Released? date(Object? text) =>
      text == null ? null : Released.parse(text as String);
  List<Season> seasonsOf(_Json json) => [
    for (final s in json['seasons']! as List) Season.fromJson(s as _Json),
  ];

  setUp(() => seasonClock = () => today);
  tearDown(() => seasonClock = DateTime.now);

  test('the copy is the desktop\'s, byte for byte, when its repo is here', () {
    final desktop = File('../libri-kde/assets/fixtures/coming_titles.json');
    if (!desktop.existsSync()) return;
    expect(
      File('test/fixtures/coming_titles.json').readAsBytesSync(),
      desktop.readAsBytesSync(),
    );
  });

  group('the lists', () {
    final entries = [
      for (final json in cases('library'))
        Entry.fromJson({
          ...json,
          'type': (json['id']! as String).split('/').first,
          'added': '2020-01-01',
          if ((json['id']! as String).startsWith('anime/')) 'kind': 'series',
          if (json['series'] case final name?)
            'series': {'name': name, 'number': 1},
        }),
    ];
    final comingParts = [
      for (final json in cases('parts'))
        ComingPart(
          entryId: json['entry']! as String,
          season: json['season']! as int,
          part: json['part']! as int,
          released: date(json['released'])!,
        ),
    ];
    final settings = AppSettings.defaults.copyWith(
      notInterested: (fixture['not_interested']! as List)
          .cast<String>()
          .toSet(),
      hiddenReleased: (fixture['hidden_released']! as List)
          .cast<String>()
          .toSet(),
      unfollowed: {
        for (final MapEntry(:key, :value)
            in (fixture['unfollowed']! as _Json).entries)
          FollowKind.byKey(key)!: (value! as List).cast<String>().toSet(),
      },
    );
    final visible = LibraryFilter.none.apply(entries).toList();
    MediaType typeOf(_Json json) =>
        MediaType.values.byName(json['type']! as String);
    final items = upcomingItems(
      visible,
      comingParts: comingParts,
      parts: [
        for (final json in cases('found'))
          if (json['via'] == 'series')
            UpcomingPart(
              type: typeOf(json),
              seriesName: json['series']! as String,
              entryId: 'games/series-one',
              title: json['title']! as String,
              source: json['source']! as String,
              released: date(json['released']),
            ),
      ],
      releases: [
        for (final json in cases('found'))
          if (json['via'] == 'name')
            FoundRelease(
              kind: FollowKind.series,
              creatorId: 'games/${titleKey(json['series']! as String)}',
              creatorName: json['series']! as String,
              foundOn: today,
              match: LookupMatch(
                type: typeOf(json),
                title: json['title']! as String,
                source: json['source']! as String,
                released: date(json['released']),
              ),
            ),
        for (final json in cases('found'))
          if (json['via'] == 'person')
            FoundRelease(
              kind: FollowKind.directors,
              creatorId: 'someone',
              creatorName: 'Someone',
              foundOn: today,
              match: LookupMatch(
                type: typeOf(json),
                title: json['title']! as String,
                source: json['source']! as String,
                released: date(json['released']),
              ),
            ),
      ],
      prefs: const DisplayPreferences(),
      settings: settings,
      today: today,
    );

    test('Coming soon has everything wanted that is not out, or only just', () {
      expect([
        for (final item in wantedUpcoming(items)) item.id,
      ], fixture['coming_soon']);
    });

    test('Discover has the rest of what is announced', () {
      expect([
        for (final item in items)
          if (!item.wanted) item.part?.source ?? item.id,
      ], fixture['discover']);
    });

    test('what is out already is marked as out, before the rest', () {
      expect([
        for (final item in items)
          if (item.isOut(today) && !item.wanted) item.part?.source ?? item.id,
      ], fixture['out']);
      expect([
        for (final item in items)
          if (item.isOut(today) && item.wanted) item.id,
      ], fixture['coming_soon_out']);
      final groups = upcomingGroups(items, today: today);
      expect(groups.first.name, 'Out now');
      expect(groups.first.items.every((i) => i.isOut(today)), isTrue);
      expect(
        groups.skip(1).any((g) => g.items.any((i) => i.isOut(today))),
        isFalse,
      );
      // The newest release first.
      final days = [
        for (final item in groups.first.items) item.released!.availableFrom,
      ];
      expect(days, [...days]..sort((a, b) => b.compareTo(a)));
      expect(groups.first.items.last.rightLabel(today), 'Out Nov 23');
    });

    test('the home shows the first rows of Coming soon', () {
      final section = homeSections(
        visible,
        today: today,
        comingParts: comingParts,
        settings: settings,
      ).firstWhere((s) => s.kind == HomeSectionKind.comingSoon);
      final wanted = fixture['coming_soon']! as List;
      expect(section.total, wanted.length);
      expect([
        for (final row in section.rows) row.id,
      ], wanted.take(HomeSection.limit));
    });
  });

  group('a title found by a series\' name is of it:', () {
    List<String> list(Object? json) => (json as List? ?? const []).cast();
    for (final c in cases('evidence')) {
      test(c['name']! as String, () {
        final series = c['series']! as _Json;
        final title = c['title']! as _Json;
        final found = belongsToSeries(
          TitleFacts(
            title: title['title']! as String,
            type: MediaType.values.asNameMap()[title['type']],
            description: title['description'] as String? ?? '',
            people: list(title['people']),
            groups: list(title['groups']),
          ),
          SeriesFacts(
            name: series['name']! as String,
            type: MediaType.values.asNameMap()[series['type']],
            parts: list(series['parts']),
            makers: list(series['makers']),
          ),
        );
        expect(found, c['belongs']);
      });
    }
  });

  group('a season is out, ahead or not known:', () {
    for (final c in cases('standing')) {
      test(c['name']! as String, () {
        final seasons = seasonsOf(c);
        expect([
          for (final s in seasons) s.standing(seasons, today).name,
        ], c['standing']);
      });
    }
  });

  group('the status of a show:', () {
    for (final c in cases('show_status')) {
      test(c['name']! as String, () {
        final status = Season(
          season: 1,
          status: Season.showStatus(seasonsOf(c), today),
        ).toJson()['status'];
        expect(status, c['status']);
      });
    }
  });

  group('the seasons TMDB lists:', () {
    for (final c in cases('tmdb_seasons')) {
      test(c['name']! as String, () {
        final seasons = Season.listable(
          TmdbSource.seasonsOf(c['json']! as _Json),
          from: c['from'] as String?,
        );
        expect([
          for (final s in seasons) [s.season, s.released?.toString()],
        ], c['seasons']);
      });
    }
  });

  group('how far along', () {
    for (final c in cases('stages')) {
      test(c['name']! as String, () {
        final json = c['json']! as _Json;
        final game = c['provider'] == 'igdb';
        final found = game
            ? Announced.ofGame(
                IgdbSource.matchOf(json)!,
                c['platform'] as String?,
              )
            : Announced(stage: TmdbSource.stageOf(json));
        expect(found.stage.name, c['stage']);
        expect(found.listed, c['listed']);
        expect(found.released?.toString(), c['released']);
        expect(found.isListed(Via.person, game: game), c['person']);
        expect(found.isListed(Via.name, game: game), c['by_name']);
      });
    }
  });

  group('the parts of a series without a date:', () {
    for (final c in cases('series_parts')) {
      test(c['name']! as String, () {
        final parts = [
          for (final part in (c['parts']! as List).cast<_Json?>())
            part == null
                ? null
                : Announced(
                    stage: Stage.values.byName(part['stage']! as String),
                    listed: part['listed']! as bool,
                  ),
        ];
        expect(
          Announced.undatedParts(c['coming']! as bool, parts),
          c['listed'],
        );
      });
    }
  });
}
