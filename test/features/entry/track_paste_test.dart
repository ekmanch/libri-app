import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/features/entry/track_paste.dart';

/// The desktop's cases (libri-kde `src/track_paste.rs`): the rules must not
/// differ.
void main() {
  /// The titles and lengths of a list without discs or works.
  List<(String, String)> parsed(String text) {
    final list = parseTrackList(text);
    expect(list.discs.length, lessThan(2));
    expect(list.workCount, 0);
    return [
      for (final disc in list.discs)
        for (final track in disc.tracks) (track.title, track.length),
    ];
  }

  /// Each disc as its number, name and titles.
  List<(int?, String?, List<String>)> discs(String text) => [
    for (final disc in parseTrackList(text).discs)
      (disc.number, disc.name, [for (final track in disc.tracks) track.title]),
  ];

  /// The works with their tracks' titles, those without one under "".
  List<(String, List<String>)> works(String text) {
    final works = <(String, List<String>)>[];
    for (final disc in parseTrackList(text).discs) {
      for (final track in disc.tracks) {
        final work = track.work ?? '';
        if (works.isEmpty || works.last.$1 != work) works.add((work, []));
        works.last.$2.add(track.title);
      }
    }
    return works;
  }

  void expectSame(Object actual, Object expected, {String? reason}) =>
      expect('$actual', '$expected', reason: reason);

  // Discogs' list of release 28162270 (Karajan's Beethoven box), as its owner
  // copied it; the desktop's fixture, byte for byte.
  test('the Discogs list of a box is read with its discs and works', () {
    final list = parseTrackList(
      File('test/fixtures/discogs_28162270.txt').readAsStringSync(),
    );
    expect(list.found, 'Found 13 discs, 117 tracks, 19 work headings.');
    expect(
      [for (final disc in list.discs) disc.number],
      [for (var n = 1; n <= 13; n++) n],
    );
    expect(
      [for (final disc in list.discs) disc.tracks.length],
      [8, 8, 8, 9, 5, 7, 5, 25, 6, 6, 6, 3, 21],
    );

    PastedTrack track(int disc, int n) => list.discs[disc - 1].tracks[n - 1];
    expect(track(1, 1), (
      title: '1. Adagio Molto - Allegro Con Brio',
      length: '10:11',
      work: 'Symphony No. 1 In C Major, Op. 21',
    ));
    // Its length comes after its credits.
    expect(track(5, 5).title, startsWith('4.b Presto - »O Freunde'));
    expect(track(5, 5).length, '18:14');

    // No credit is a track or a work, no tab or position is left, and every
    // track has its length.
    for (final track in list.discs.expand((disc) => disc.tracks)) {
      for (final text in [track.title, ?track.work]) {
        expect(text, isNot(contains(' – ')));
        expect(text, isNot(contains('\t')));
      }
      expect(track.length, isNotEmpty, reason: track.title);
    }
    // Overtures under no work, and works that end before the disc does: by
    // their length, or before a piece with an opus number.
    expect(list.discs[5].tracks.every((track) => track.work == null), isTrue);
    expect(track(8, 10).work, contains('Egmont'));
    expect(track(8, 11).title, startsWith("Wellington's Victory"));
    expect(track(8, 11).work, isNull);
    expect(track(8, 23).work, contains('Ritterballett'));
    expect(track(8, 24).work, isNull);
    expect(track(8, 25).work, isNull);
  });

  test('a disc comes from the position or from a line of its own', () {
    List<(int?, String?, List<String>)> two(String? first, String? second) => [
      (1, first, ['One', 'Two']),
      (2, second, ['Three']),
    ];
    for (final list in const [
      '1-1\tOne\t3:00\n1-2\tTwo\n2-1\tThree',
      '1-1 One\n1-2 Two\n2-1 Three 4:00',
      'CD1-1 One\nCD1-2 Two\nCD2-1 Three',
      '1.01 One\n1.02 Two\n2.01 Three',
      'CD 1\n1. One\n2. Two\n\nCD 2\n1. Three',
      'Disc 1\nOne\nTwo\nDisc 2\nThree',
    ]) {
      expectSame(discs(list), two(null, null), reason: list);
    }
    expectSame(
      discs(
        'Disc 1: The hits\n1. One\n2. Two\nDisc 2 - Bonus tracks\n1. Three',
      ),
      two('The hits', 'Bonus tracks'),
    );
    // One line that only looks so, and words that only start so.
    expect(parsed('7.30 Blues'), [('7.30 Blues', '')]);
    expect(parsed('Disco 2000 4:33'), [('Disco 2000', '4:33')]);
    // The sides of a record are no discs.
    expect(parsed('A1\tOne\t3:00\nB1\tTwo\t4:00'), [
      ('One', '3:00'),
      ('Two', '4:00'),
    ]);
  });

  test('a plain list has work headings over numbered movements', () {
    // By the movements, whose numbers stay since they start again.
    expectSame(
      works(
        'Symphony No. 1\n1. Adagio 9:00\n2. Andante 6:00\n'
        'Piano – Someone Else\n'
        'Symphony No. 2 12:00\n1. Largo 5:00\n2. Presto 7:01',
      ),
      [
        ('Symphony No. 1', ['1. Adagio', '2. Andante']),
        ('Symphony No. 2', ['1. Largo', '2. Presto']),
      ],
    );
    // By the sum, without any numbers.
    expectSame(
      works(
        'Suite 9:00\nPrelude 2:00\nSarabande 3:00\nGigue 4:00\nEncore 5:00',
      ),
      [
        ('Suite', ['Prelude', 'Sarabande', 'Gigue']),
        ('', ['Encore']),
      ],
    );
    // Two songs that add up to a third are chance.
    expectSame(works('Long Song 8:00\nOne 4:00\nTwo 4:00'), [
      ('', ['Long Song', 'One', 'Two']),
    ]);
  });

  test("a length after a work's credits is the work's", () {
    expectSame(
      works(
        'Concerto No. 1\nPiano – A B\n5:00\n1-1\tAllegro\t2:00\n'
        '1-2\tRondo\t3:00\n1-3\tEncore\t4:00',
      ),
      [
        ('Concerto No. 1', ['Allegro', 'Rondo']),
        ('', ['Encore']),
      ],
    );
    // A heading over a heading has no tracks, and is not kept.
    expectSame(
      works(
        'The concertos\nConcerto No. 1\n1-1\t1. Allegro\t2:00\n'
        '1-2\t2. Rondo\t3:00',
      ),
      [
        ('Concerto No. 1', ['1. Allegro', '2. Rondo']),
      ],
    );
  });

  test('a list of artists and titles is not credits', () {
    expect(parsed('Massive Attack – Angel\nPortishead – Roads'), [
      ('Massive Attack – Angel', ''),
      ('Portishead – Roads', ''),
    ]);
    expect(parsed('1. Roads 5:02\nVocals – Beth Gibbons\n2. Glory Box 5:06'), [
      ('Roads', '5:02'),
      ('Glory Box', '5:06'),
    ]);
    expect(parseTrackList('').found, isNull);
    expect(parseTrackList('Roads').found, 'Found 1 track.');
  });

  test('a pasted list loses its numbers and keeps its lengths', () {
    expect(
      parsed(
        "1. Hometown Glory 4:31\n01 - I'll Be Waiting (4:07)\n"
        "3) Don't You Remember\n\n",
      ),
      [
        ('Hometown Glory', '4:31'),
        ("I'll Be Waiting", '4:07'),
        ("Don't You Remember", ''),
      ],
    );
    expect(
      parsed('4 – Turning Tables – 4:51\n5\tSet Fire to the Rain [1:04:20]'),
      [('Turning Tables', '4:51'), ('Set Fire to the Rain', '1:04:20')],
    );
  });

  test('a title that starts with a number keeps it', () {
    expect(parsed('99 Problems'), [('99 Problems', '')]);
    expect(parsed('99 Problems\nEncore 4:11'), [
      ('99 Problems', ''),
      ('Encore', '4:11'),
    ]);
    // Every line numbered with a bare number: the numbers go.
    expect(parsed('1 Angel 6:18\n2 Risingson\n3 1979'), [
      ('Angel', '6:18'),
      ('Risingson', ''),
      ('1979', ''),
    ]);
    // A year, a number alone and a time in a title are not lengths or
    // numbers.
    expect(parsed('1979'), [('1979', '')]);
    expect(parsed('2. 7'), [('7', '')]);
    expect(parsed('Live at 9:30 Club'), [('Live at 9:30 Club', '')]);
    expect(parsed('Track(4:31'), [('Track(4:31', '')]);
  });
}
