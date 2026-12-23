import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/discs.dart';
import 'package:library_app/data/models/track.dart';

/// The desktop's cases (libri-kde `src/discs.rs`): the rules must not differ.
void main() {
  List<(int?, int?, String)> places(List<Track> tracks) => [
    for (final track in tracks) (track.disc, track.n, track.title),
  ];

  test('discs are numbered without gaps and each from 1', () {
    final (:tracks, :names) = numberedTracks(
      const [
        Track(disc: 1, title: 'a'),
        Track(disc: 4, title: 'c'),
        Track(disc: 1, title: 'b'),
        Track(disc: 4, title: 'd'),
      ],
      const {1: ' ', 2: 'Lost', 4: ' Bonus tracks ', 9: 'Nowhere'},
    );
    expect(places(tracks), [
      (1, 1, 'a'),
      (1, 2, 'b'),
      (2, 1, 'c'),
      (2, 2, 'd'),
    ]);
    expect(names, {2: 'Bonus tracks'});
  });

  test('one disc is not written, nor its name', () {
    final (:tracks, :names) = numberedTracks(
      const [
        Track(disc: 3, title: 'a'),
        Track(disc: 3, title: 'b', work: '  '),
      ],
      const {3: 'Only'},
    );
    expect(places(tracks), [(null, 1, 'a'), (null, 2, 'b')]);
    expect(tracks.last.work, isNull);
    expect(names, isNull);
    expect(numberedTracks(const []).tracks, isEmpty);
  });

  test("a catalog's discs run from 1, or are none when all are on one", () {
    expect(toldDiscs([2, 2, 5]), [1, 1, 2]);
    expect(toldDiscs([1, 1]), [null, null]);
    expect(toldDiscs([null, null]), [null, null]);
  });

  test("a disc's works are named short", () {
    expect(
      worksLine([
        'Symphony No. 3 In E Flat Major, Op. 55 "Eroica"',
        'Symphony No. 8 In F Major, Op. 93',
      ]),
      'Symphonies No. 3, No. 8',
    );
    expect(worksLine(['Symphony No. 9 in D-Minor, Op. 125']), 'Symphony No. 9');
    expect(worksLine(['Symphony No. 5 In C Minor, Op.67']), 'Symphony No. 5');
    expect(
      worksLine([
        'Concerto For Piano And Orchestra No. 2 In B Flat Major, Op. 19',
        'Concerto For Piano And Orchestra No. 4 In G Major, Op. 58',
      ]),
      'Concertos For Piano And Orchestra No. 2, No. 4',
    );
    expect(
      worksLine(['Music To A "Ritterballett", WoO 1', 'Missa Solemnis']),
      'Music To A "Ritterballett", Missa Solemnis',
    );
    expect(worksLine([null, null]), isNull);
  });

  test('an opus mark is told from a word', () {
    expect(opusAt('March In F Major, WoO 18'), isNotNull);
    expect(opusAt('Symphony, Op.67'), isNotNull);
    expect(opusAt('Symphony No. 40, K. 550'), isNotNull);
    for (final title in ['Opus', 'Special K 5', 'Drop 3', '1. Allegro']) {
      expect(opusAt(title), isNull, reason: title);
    }
    expect(opusAt('Op Zoek'), isNull);
  });

  test('a total needs every length', () {
    expect(totalLength(['26:24', '31:15']), '57:39');
    expect(totalLength(['1:06:17']), '66:17');
    expect(totalLength(['26:24', null]), isNull);
    expect(totalLength([]), isNull);
  });

  test('tracks in a row with one work are a group', () {
    expect(workGroups([null, 'A', 'A', 'B', null, 'A']), [
      (start: 0, end: 1, work: null),
      (start: 1, end: 3, work: 'A'),
      (start: 3, end: 4, work: 'B'),
      (start: 4, end: 5, work: null),
      (start: 5, end: 6, work: 'A'),
    ]);
  });
}
