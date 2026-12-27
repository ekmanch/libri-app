import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/operations/operations.dart';

import '../../helpers/sample_library.dart';

/// The cases both apps run (`assets/fixtures/season_status.json` in
/// `ekmanch/libri-kde`): what a show's status and its seasons' are after
/// each change. The two apps must never differ.
void main() {
  final fixture = jsonDecode(
    File('test/fixtures/season_status.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final today = DateTime.parse(fixture['today']! as String);

  setUp(() => seasonClock = () => today);
  tearDown(() => seasonClock = DateTime.now);

  EntryStatus? statusOf(Object? name) => name == null
      ? null
      : Season.fromJson({'season': 1, 'status': name}).status;
  List<Season> seasonsOf(Object? list) => [
    for (final s in list! as List) Season.fromJson(s as Map<String, Object?>),
  ];
  Entry showOf(Map<String, Object?> json, MediaType type) => Entry(
    id: '${type.name}/case-2025',
    type: type,
    kind: type == MediaType.anime ? EntryKind.series : null,
    title: 'Case',
    status: statusOf(json['status'])!,
    added: today,
    seasons: seasonsOf(json['seasons']),
  );
  LibraryOperation operationOf(Map<String, Object?> step, MediaType type) {
    final id = '${type.name}/case-2025';
    final MapEntry(:key, :value) = step.entries.single;
    switch (key) {
      case 'add':
        return AddEntry(showOf(value! as Map<String, Object?>, type));
      case 'set_status':
        return SetStatus(id, statusOf(value)!);
      case 'set_season_status':
        final given = value! as Map<String, Object?>;
        return SetSeasonStatus(
          id,
          given['season']! as int,
          statusOf(given['status']),
        );
      case 'announce':
        return AddSeasons(id, seasonsOf(value));
      case 'remove_season':
        return RemoveSeason(id, value! as int);
      case 'refresh':
        return RefreshShowStatus(id);
      case 'keep_season':
        return KeepSeason(id, value! as int);
      case 'mark_done_before':
        return MarkSeasonsDone(id, value! as int);
      case 'set_seasons':
        return SetSeasons(id, seasonsOf(value));
      case 'set_dates':
        return SetSeasonDates(id, seasonsOf(value));
      case 'edit':
        return UpdateEntry(showOf(value! as Map<String, Object?>, type));
    }
    throw ArgumentError.value(key, 'step');
  }

  for (final type in [MediaType.shows, MediaType.anime]) {
    for (final c in (fixture['cases']! as List).cast<Map<String, Object?>>()) {
      test('${type.name}: ${c['name']}', () {
        var library = sampleLibrary();
        if (c['before'] case final Map<String, Object?> before) {
          library = library.copyWith(
            entries: [...library.entries, showOf(before, type)],
          );
        }
        for (final step in (c['steps']! as List).cast<Map<String, Object?>>()) {
          final change = step['do']! as Map<String, Object?>;
          library = operationOf(change, type).apply(library);
          final show = library.entryById('${type.name}/case-2025')!;
          expect(show.status, statusOf(step['status']), reason: '$change');
          expect(show.seasons, seasonsOf(step['seasons']), reason: '$change');
          expect(show.settledSeasons, show.seasons, reason: '$change');
        }
      });
    }
  }
}
