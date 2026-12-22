import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/link_snapshot.dart';
import 'package:library_app/data/matches_codec.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/data/operations/operations.dart';

import '../helpers/sample_library.dart';

void main() {
  /// As the README of the library repo has it, byte for byte.
  const full =
      '{\n'
      '  "version": 1,\n'
      '  "declined": {\n'
      '    "music/irish-pub-songs-various-artists": [\n'
      '      "deezer:album:123456"\n'
      '    ]\n'
      '  },\n'
      '  "no_suggestions": [\n'
      '    "music/some-album-some-artist"\n'
      '  ]\n'
      '}\n';
  const irish = 'music/irish-pub-songs-various-artists';

  test('the file round-trips byte for byte', () {
    final matches = decodeMatches(full);
    expect(matches.declinedOf(irish), ['deezer:album:123456']);
    expect(matches.isStopped('music/some-album-some-artist'), isTrue);
    expect(encodeMatches(matches), full);
  });

  test('empty lists are left out: a new file is its version alone', () {
    expect(emptyMatchesText, '{\n  "version": 1\n}\n');
    expect(encodeMatches(OnlineMatches.none), emptyMatchesText);
    expect(
      encodeMatches(
        decodeMatches('{"version":1,"no_suggestions":[],"declined":{}}'),
      ),
      emptyMatchesText,
    );
  });

  test('keys this version does not know keep their place after its own', () {
    const text =
        '{\n'
        '  "version": 1,\n'
        '  "no_suggestions": [\n'
        '    "music/a"\n'
        '  ],\n'
        '  "later": "2027",\n'
        '  "more": {}\n'
        '}\n';
    final matches = decodeMatches(text);
    expect(matches.others.keys, ['later', 'more']);
    expect(encodeMatches(matches), text);
    expect(encodeMatches(matches.resume('music/a')), contains('"later"'));
  });

  test('the file the desktop writes comes back byte for byte', () {
    // Written by libri-kde's own code: every list, a snapshot of an album, a
    // show, a movie, a game, a book and a song.
    final text = File('test/fixtures/desktop_matches.json').readAsStringSync();
    final matches = decodeMatches(text);
    expect(encodeMatches(matches), text);
    expect(matches.others, isEmpty);
    expect(matches.suggestions['music/a']!.seen, isTrue);
    expect(matches.broken['music/b']!.replacement!.source, isNotEmpty);
    expect(matches.relinked['anime/c']!.split, isTrue);
    expect(matches.since['music/d'], isNotNull);
    expect(matches.kept, contains('movies/e'));
    expect(matches.declined, contains('music/z'));
  });

  test('each change leaves the rows it does not touch as they were', () {
    final text = File('test/fixtures/desktop_matches.json').readAsStringSync();
    final matches = decodeMatches(text);
    // An answer on one row, line for line the old file without that row.
    final kept = encodeMatches(matches.mend('movies/m')).split('\n');
    final lines = text.split('\n');
    var at = 0;
    for (final line in kept) {
      at = lines.indexOf(line, at);
      expect(at, isNonNegative, reason: line);
      at++;
    }
  });

  test('what cannot be read is reported, never dropped', () {
    for (final (text, message) in [
      ('[]', 'not a JSON object'),
      ('{}', 'no version'),
      ('{"version": 2}', 'version 2 is not supported'),
      ('{"version": 1, "declined": []}', '"declined" is not an object'),
      ('{"version": 1, "declined": {"music/a": "x"}}', 'music/a'),
      ('{"version": 1, "no_suggestions": {}}', '"no_suggestions"'),
      ('{"version": 1, "no_suggestions": [1]}', '"no_suggestions"'),
      ('nonsense', ''),
    ]) {
      expect(
        () => decodeMatches(text),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains(message),
          ),
        ),
        reason: text,
      );
    }
  });

  test('declines and stops keep their order, and once is enough', () {
    var matches = OnlineMatches.none;
    for (final operation in const [
      DeclineMatch(irish, 'deezer:album:2'),
      DeclineMatch(irish, 'deezer:album:1'),
      DeclineMatch(irish, 'deezer:album:2'),
      StopSuggesting('music/b'),
      StopSuggesting('music/a'),
      StopSuggesting('music/b'),
    ]) {
      matches = operation.apply(matches);
    }
    expect(matches.declinedOf(irish), ['deezer:album:2', 'deezer:album:1']);
    expect(matches.noSuggestions, ['music/b', 'music/a']);
  });

  test('the operations survive the queue', () {
    final day = DateTime(2026, 12, 21);
    const last = LinkSnapshot(source: 'deezer:album:1', title: 'Dirt');
    for (final operation in <MatchOperation>[
      const DeclineMatch(irish, 'deezer:album:1'),
      DeclineMatch(irish, 'deezer:album:1', date: day),
      const StopSuggesting(irish),
      StopSuggesting(irish, date: day),
      const ResumeSuggesting(irish),
      SuggestMatch(irish, 'deezer:album:1', day),
      const UnsuggestMatch(irish),
      NoteBrokenLink(
        irish,
        BrokenLink(source: 'deezer:album:1', notFound: [day], lastSeen: last),
      ),
      const KeepBrokenLink(irish, 'deezer:album:1'),
      const MendLink(irish),
      NoteRelink(
        irish,
        Relinked(
          from: 'deezer:album:1',
          to: 'deezer:album:2',
          reason: RelinkReason.reissued,
          date: day,
          split: true,
        ),
      ),
      const SettleSplit(irish),
      const MarkLinksSeen([irish, 'music/b']),
      const ForgetDeclined(irish),
      const ForgetMatches(irish, title: 'Irish Pub Songs'),
    ]) {
      final decoded = decodeOperation(encodeOperation(operation));
      expect(decoded.runtimeType, operation.runtimeType);
      expect((decoded as MatchOperation).toJson(), operation.toJson());
    }
  });

  test('a deleted entry takes its rows with it, a connected album its '
      'declines', () {
    final before = sampleLibrary();
    final matches = OnlineMatches.none
        .decline(dirt.id, 'deezer:album:1')
        .stop(dirt.id)
        .stop('music/other');
    OnlineMatches after(Library library) => tidyAfter(
      matches,
      before,
      library,
    ).fold(matches, (m, operation) => operation.apply(m));

    final deleted = after(DeleteEntry(dirt.id).apply(before));
    expect(deleted.mentions(dirt.id), isFalse);
    expect(deleted.noSuggestions, ['music/other']);

    final connected = after(
      ConnectAlbum(dirt.id, 'deezer:album:2').apply(before),
    );
    expect(connected.declined, isEmpty);
    expect(connected.isStopped(dirt.id), isTrue);

    expect(tidyAfter(matches, before, before), isEmpty);
  });

  test('a link changed or taken away settles what was found about it', () {
    final entry = dirt.copyWith(source: 'deezer:album:1');
    final before = Library(entries: [entry]);
    final row = BrokenLink(
      source: 'deezer:album:1',
      notFound: [DateTime(2026, 12, 14)],
      lastSeen: LinkSnapshot.ofEntry(entry),
    );
    final broken = OnlineMatches.none.breakLink(entry.id, row);
    OnlineMatches after(Entry now) => tidyAfter(
      broken,
      before,
      Library(entries: [now]),
    ).fold(broken, (m, operation) => operation.apply(m));
    expect(after(entry.copyWith(source: 'deezer:album:2')).isEmpty, isTrue);
    expect(after(entry.copyWith(source: null)).isEmpty, isTrue);
    expect(after(entry.copyWith(rating: 9)), broken);
  });

  test('the first day an album came on the quiet list stands', () {
    final (first, later) = (DateTime(2026, 12, 2), DateTime(2026, 12, 21));
    var matches = OnlineMatches.none
        .suggest('music/a', 'deezer:album:1', first)
        .decline('music/a', 'deezer:album:1', date: first)
        .stop('music/a', date: later);
    expect(matches.since['music/a'], first);
    expect(matches.suggestions, isEmpty);
    matches = matches.resume('music/a');
    expect(matches.isEmpty, isTrue);
  });
}
