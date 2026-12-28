import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/sync/notice.dart';
import 'package:library_app/data/sync/pending_queue.dart';
import 'package:library_app/data/sync/replay.dart';

import '../../helpers/shared_fixtures.dart';

void main() {
  // The cases both apps run.
  final fixture = sharedFixture('replay.json');
  for (final row in casesOf(fixture, 'cases')) {
    test('on GitHub\'s copy: ${row['name']}', () {
      final library = decodeLibrary(jsonEncode(row['library']));
      final queued = [
        for (final (i, json) in casesOf(row, 'queue').indexed)
          PendingOperation(
            i + 1,
            decodeOperation(json),
            json['summary']! as String,
          ),
      ];
      final replay = Replay.onto(library, queued);
      final saved =
          jsonDecode(encodeLibrary(replay.library)) as Map<String, Object?>;
      for (final key in ['entries', 'plans']) {
        final expected = casesOf(row, key);
        final rows = casesOf(saved, key);
        expect(rows, hasLength(expected.length), reason: key);
        for (final (i, values) in expected.indexed) {
          for (final MapEntry(key: field, :value) in values.entries) {
            final is_ = field == 'items'
                ? [for (final item in casesOf(rows[i], 'items')) item['entry']]
                : rows[i][field];
            expect(is_, value, reason: '$key $i $field');
          }
        }
      }
      expect([
        for (final lost in replay.lost) [lost.summary, lost.why.name],
      ], row['told']);
      // The queue as it waits now comes to the same on the same copy.
      expect(Replay.onto(library, replay.queue).library, replay.library);
      // Nor does it add anything to the library it came to.
      if (!queued.any((o) => o.operation is DeleteEntry)) {
        final landed = Replay.onto(replay.library, replay.queue).library;
        expect(landed.entries, hasLength(replay.library.entries.length));
        expect(landed.plans, hasLength(replay.library.plans.length));
      }
    });
  }

  test('a change beside the library follows a title that got a number', () {
    const renames = [
      (after: 3, plan: false, from: 'shows/dark-2017', to: 'shows/dark-2017-2'),
    ];
    Object? keyOf(String key) => encodeOperation(
      renamed(SetHiddenReleased(key, title: 'Dark', hidden: true), renames),
    )['key'];
    expect(keyOf('shows/dark-2017#3'), 'shows/dark-2017-2#3');
    expect(keyOf('shows/dark-2017'), 'shows/dark-2017-2');
    expect(keyOf('shows/dark-2017-us'), 'shows/dark-2017-us');
  });

  test('a notice lists what was lost, eight at most', () {
    final one = Notice.lost(const [LostChange('Add Dune', LostWhy.there)]);
    expect(one.title, 'A change was not saved');
    expect(one.rows.single.$2, contains('other details'));
    final many = Notice.lost([
      for (var i = 0; i < 10; i++) LostChange('Change $i', LostWhy.gone),
    ]);
    expect(many.title, '10 changes were not saved');
    expect(many.rows, hasLength(9));
    expect(many.rows.last, ('And 2 more', ''));
  });
}
