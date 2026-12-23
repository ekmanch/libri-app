import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/track.dart';
import 'package:library_app/features/entry/track_paste.dart';
import 'package:library_app/features/entry/tracks_form.dart';

void main() {
  Entry album(List<Track>? tracks, {Map<int, String>? discNames}) => Entry(
    id: 'music/album',
    type: MediaType.music,
    kind: EntryKind.album,
    title: 'Album',
    status: EntryStatus.done,
    added: DateTime(2026),
    tracks: tracks,
    discNames: discNames,
  );

  /// Three discs, all open: works A (1, 2) and B (3), then 4 and 5, then 6.
  TracksForm three() {
    final form = TracksForm.of(
      album(
        const [
          Track(disc: 1, n: 1, title: 'One', work: 'A', rating: 9),
          Track(disc: 1, n: 2, title: 'Two', work: 'A'),
          Track(disc: 1, n: 3, title: 'Three', work: 'B'),
          Track(disc: 2, n: 1, title: 'Four'),
          Track(disc: 2, n: 2, title: 'Five'),
          Track(disc: 3, n: 1, title: 'Six'),
        ],
        discNames: const {3: 'Bonus tracks'},
      ),
    );
    for (final disc in form.discs) {
      disc.open = true;
    }
    return form;
  }

  /// The list as it shows: "#1" for a disc, "[A]" for a heading, "1 One".
  List<String> shown(TracksForm form) => [
    for (final row in form.rows())
      switch (row) {
        DiscHeadRow(:final disc, :final of) =>
          '#${disc + 1}${of.name.isEmpty ? '' : ' ${of.name}'}',
        WorkHeadRow(:final of) => '[${of.work ?? ''}]',
        TrackRow(:final number, :final of) => '$number ${of.title}',
      },
  ];

  void move(TracksForm form, String from, {required String under}) {
    final rows = shown(form);
    final at = rows.indexOf(from);
    rows.removeAt(at);
    form.move(at, under.isEmpty ? 0 : rows.indexOf(under) + 1);
  }

  test('the stored tracks are listed by disc and work', () {
    final form = three();
    expect(shown(form), [
      '#1',
      '[A]',
      '1 One',
      '2 Two',
      '[B]',
      '3 Three',
      '#2',
      '1 Four',
      '2 Five',
      '#3 Bonus tracks',
      '1 Six',
    ]);
    // As it was opened, it saves what it was opened on.
    final (:tracks, :names) = form.saved();
    expect(tracks.map((t) => (t.disc, t.n, t.title, t.work)), [
      (1, 1, 'One', 'A'),
      (1, 2, 'Two', 'A'),
      (1, 3, 'Three', 'B'),
      (2, 1, 'Four', null),
      (2, 2, 'Five', null),
      (3, 1, 'Six', null),
    ]);
    expect(names, {3: 'Bonus tracks'});
    expect(tracks.first.rating, 9);
  });

  test('of three discs only the first starts open', () {
    final form = TracksForm.of(
      album(const [
        Track(disc: 1, n: 1, title: 'One'),
        Track(disc: 2, n: 1, title: 'Two'),
        Track(disc: 3, n: 1, title: 'Three'),
      ]),
    );
    expect(shown(form), ['#1', '1 One', '#2', '#3']);
  });

  group('reordering', () {
    test('a track moves within its disc and numbers follow', () {
      final form = three();
      move(form, '2 Two', under: '[A]');
      expect(shown(form).take(4), ['#1', '[A]', '1 Two', '2 One']);
      move(form, '1 Two', under: '2 One');
      expect(shown(form).take(4), ['#1', '[A]', '1 One', '2 Two']);
      // Its rating is with it.
      expect(form.saved().tracks.first.rating, 9);
    });

    test('a track moves to another disc and is under its work there', () {
      final form = three();
      move(form, '1 Four', under: '[B]');
      expect(shown(form).take(9), [
        '#1',
        '[A]',
        '1 One',
        '2 Two',
        '[B]',
        '3 Four',
        '4 Three',
        '#2',
        '1 Five',
      ]);
      final four = form.saved().tracks[2];
      expect((four.disc, four.n, four.work), (1, 3, 'B'));

      move(form, '1 One', under: '1 Five');
      expect(shown(form).sublist(6, 9), ['#2', '1 Five', '2 One']);
      final one = form.saved().tracks[4];
      expect((one.disc, one.n, one.work, one.rating), (2, 2, null, 9));
    });

    test('a track over the first heading is under none', () {
      final form = three();
      move(form, '2 Two', under: '#1');
      expect(shown(form).take(4), ['#1', '1 Two', '[A]', '2 One']);
      expect(form.saved().tracks.first.work, isNull);
      // Over the first disc is on it still.
      move(form, '2 One', under: '');
      expect(shown(form).take(3), ['#1', '1 One', '2 Two']);
    });

    test('a track dropped on a closed disc goes to its end and shows', () {
      final form = three()..discs[1].open = false;
      move(form, '1 One', under: '#2');
      expect(form.discs[1].open, isTrue);
      expect(shown(form).sublist(5, 9), ['#2', '1 Four', '2 Five', '3 One']);
    });

    test('a heading moves with its tracks', () {
      final form = three();
      move(form, '[A]', under: '3 Three');
      expect(shown(form).take(6), [
        '#1',
        '[B]',
        '1 Three',
        '[A]',
        '2 One',
        '3 Two',
      ]);
      move(form, '[A]', under: '2 Five');
      expect(shown(form).take(9), [
        '#1',
        '[B]',
        '1 Three',
        '#2',
        '1 Four',
        '2 Five',
        '[A]',
        '3 One',
        '4 Two',
      ]);
      expect(form.saved().tracks.map((t) => t.work), [
        'B',
        null,
        null,
        'A',
        'A',
        null,
      ]);
    });

    test('a heading never splits another work, nor takes its tracks', () {
      final form = three();
      move(form, '[B]', under: '1 One');
      // Halfway through A is after it, where it was.
      expect(shown(form).sublist(1, 6), [
        '[A]',
        '1 One',
        '2 Two',
        '[B]',
        '3 Three',
      ]);
      move(form, '[B]', under: '[A]');
      expect(shown(form).sublist(1, 6), [
        '[B]',
        '1 Three',
        '[A]',
        '2 One',
        '3 Two',
      ]);
      // At the top of a disc, the tracks there stay under none.
      move(form, '[A]', under: '#2');
      expect(shown(form).sublist(3, 9), [
        '#2',
        '[A]',
        '1 One',
        '2 Two',
        '[]',
        '3 Four',
      ]);
      expect(form.saved().tracks[3].work, isNull);
      // Its own tracks are no place for it.
      final before = shown(form);
      move(form, '[A]', under: '1 One');
      expect(shown(form), before);
    });

    test('a whole disc moves with its tracks and name', () {
      final form = three();
      move(form, '#3 Bonus tracks', under: '');
      expect(shown(form).take(4), ['#1 Bonus tracks', '1 Six', '#2', '[A]']);
      final (:tracks, :names) = form.saved();
      expect(names, {1: 'Bonus tracks'});
      expect((tracks.first.disc, tracks.first.title), (1, 'Six'));
      expect(tracks.last.disc, 3);

      move(form, '#1 Bonus tracks', under: '2 Five');
      expect(shown(form).sublist(form.rows().length - 2), [
        '#3 Bonus tracks',
        '1 Six',
      ]);
      // Closed ones too, each past the next.
      for (final disc in form.discs) {
        disc.open = false;
      }
      move(form, '#1', under: '#2');
      expect(form.discs.first.tracks.first.title, 'Four');
    });
  });

  group('editing', () {
    test('a track goes under the heading picked, to the nearest place', () {
      final form = three();
      final work = TracksForm.headingsOf(form.discs.first);
      form.setWork(work[0].tracks.first, work[1]);
      expect(shown(form).sublist(1, 6), [
        '[A]',
        '1 Two',
        '[B]',
        '2 One',
        '3 Three',
      ]);
      form.setWork(work[1].tracks.last, work[0]);
      expect(shown(form).sublist(1, 6), [
        '[A]',
        '1 Two',
        '2 Three',
        '[B]',
        '3 One',
      ]);
      // Under none: the first of its work before it, the last after it.
      form.setWork(work[0].tracks.first, null);
      form.setWork(work[1].tracks.single, null);
      expect(shown(form).take(6), [
        '#1',
        '1 Two',
        '[A]',
        '2 Three',
        // The heading stays until it is removed, or Save finds it empty.
        '[B]',
        '[]',
      ]);
      expect(form.saved().tracks[2].work, isNull);
    });

    test('a removed heading leaves its tracks, under none', () {
      final form = three();
      final [a, b] = TracksForm.headingsOf(form.discs.first);
      form.removeWork(b);
      expect(form.saved().tracks.take(3).map((t) => t.work), ['A', 'A', null]);
      form.removeWork(a);
      expect(shown(form).take(4), ['#1', '1 One', '2 Two', '3 Three']);
    });

    test('a removed disc comes back where it was; the last one stays', () {
      final form = three();
      final before = shown(form);
      final second = form.discs[1];
      final at = form.removeDisc(second)!;
      expect(shown(form), isNot(before));
      expect(form.saved().names, {2: 'Bonus tracks'});
      form.putBack(second, at);
      expect(shown(form), before);

      final one = TracksForm.of(album(null));
      expect(one.removeDisc(one.discs.single), isNull);
      expect(one.isEmpty, isTrue);
    });

    test('the first added disc makes the tracks there Disc 1', () {
      final form = TracksForm.of(
        album(const [Track(n: 1, title: 'One'), Track(n: 2, title: 'Two')]),
      );
      expect(shown(form), ['1 One', '2 Two']);
      final disc = form.addDisc();
      expect(shown(form), ['#1', '1 One', '2 Two', '#2']);
      // A disc without tracks is not saved, nor is a heading.
      form.addWork(disc, 'Suite');
      expect(form.addWork(disc, '  '), isNull);
      expect(form.saved().tracks.map((t) => (t.disc, t.n)), [
        (null, 1),
        (null, 2),
      ]);
      form.addTrack(disc, title: ' Three ', length: '3:05');
      final last = form.saved().tracks.last;
      expect(
        (last.disc, last.n, last.title, last.work, last.length),
        (2, 1, 'Three', 'Suite', '3:05'),
      );
      expect(form.saved().tracks.first.disc, 1);
    });
  });

  group('a pasted list', () {
    test('fills an album from Discogs', () {
      final text = File('test/fixtures/discogs_28162270.txt')
          .readAsStringSync();
      final form = TracksForm.of(album(null))..addPasted(parseTrackList(text));
      expect(form.discs, hasLength(13));
      expect([for (final disc in form.discs) disc.open].indexOf(false), 1);
      final tracks = form.saved().tracks;
      expect(tracks, hasLength(117));
      final long = tracks.singleWhere((t) => t.disc == 5 && t.n == 5);
      expect(long.length, '18:14');
    });

    test('goes to the discs it names, and else to the last', () {
      final form = TracksForm.of(album(const [Track(n: 1, title: 'One')]))
        ..addPasted(
          parseTrackList('CD2: Live\n1. Two 3:00\nCD1\n1. Three 4:00'),
        );
      expect(shown(form), ['#1', '1 One', '2 Three', '#2 Live', '1 Two']);
      form.addPasted(parseTrackList('Four 1:00\nFive 2:00'));
      expect(shown(form).sublist(4), ['1 Two', '2 Four', '3 Five']);
    });
  });
}
