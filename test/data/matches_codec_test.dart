import 'package:flutter_test/flutter_test.dart';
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
    const newer =
        '{\n'
        '  "version": 1,\n'
        '  "no_suggestions": [\n'
        '    "music/a"\n'
        '  ],\n'
        '  "since": "2026-12-22",\n'
        '  "kept": {\n'
        '    "music/b": "x"\n'
        '  }\n'
        '}\n';
    expect(encodeMatches(decodeMatches(newer)), newer);
  });

  test('the rows of the desktop\'s link check go when an answer here settles '
      'them, and stay otherwise', () {
    final matches = decodeMatches(
      '{"version": 1, "no_suggestions": ["music/b"], '
      '"since": {"music/a": "2026-12-22", "music/b": "2026-12-22"}, '
      '"suggestions": {"music/a": {"source": "deezer:album:1"}, '
      '"music/c": {"source": "deezer:album:2"}}, '
      '"kept": {"music/b": "deezer:album:3"}}',
    );
    final declined = matches.decline('music/a', 'deezer:album:1');
    expect(declined.others['suggestions'], {
      'music/c': {'source': 'deezer:album:2'},
    });
    expect(declined.others['since'], matches.others['since']);
    expect(matches.connected('music/a').others['since'], {
      'music/b': '2026-12-22',
    });
    final stopped = matches.connected('music/b');
    expect(stopped.others['since'], matches.others['since']);
    expect(stopped.others.containsKey('kept'), isFalse);
    expect(stopped.isStopped('music/b'), isTrue);
    expect(matches.connected('music/d'), matches);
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
    for (final operation in const <MatchOperation>[
      DeclineMatch(irish, 'deezer:album:1'),
      StopSuggesting(irish),
      ForgetDeclined(irish),
      ForgetMatches(irish, title: 'Irish Pub Songs'),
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
}
