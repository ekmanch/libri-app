import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/track.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/dev/disc_albums.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/features/entry/entry_details_sheet.dart';
import 'package:library_app/widgets/app_buttons.dart';
import 'package:library_app/widgets/app_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fonts.dart';
import '../../helpers/pump_app.dart';

/// Albums of several discs with work headings: Entry › Details: album,
/// multi-disc; Add and edit › Edit tracks; Entry › Album match review, per
/// disc.
void main() {
  setUpAll(loadAppFonts);
  final list = File('test/fixtures/discogs_28162270.txt').readAsStringSync();

  Future<FixtureLibraryRepository> open(
    WidgetTester tester,
    Entry album,
  ) async {
    final repository = FixtureLibraryRepository(
      loadJson: () async => encodeLibrary(Library(entries: [album])),
    );
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showEntryDetailsSheet(context, album.id),
            child: const Text('Open'),
          ),
        ),
      ),
      repository: repository,
      lookupOverrides: fakeLookupOverrides(
        source: FakeLookupSource(
          tracksBySource: {fameMonsterMatch: fameMonsterTracks},
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return repository;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        160,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  Finder disc(int number, [String more = '']) =>
      find.textContaining(RegExp('^Disc $number\\b.*$more'));

  Entry stored(FixtureLibraryRepository repo) => repo.current!.entries.single;

  /// Two short discs, the second named.
  final small = fameMonster().copyWith(
    tracks: const [
      Track(disc: 1, n: 1, title: 'One', work: 'Suite', length: '1:00'),
      Track(disc: 1, n: 2, title: 'Two', work: 'Suite', length: '2:00'),
      Track(disc: 2, n: 1, title: 'Three', length: '3:00', rating: 7),
    ],
    discNames: const {2: 'Bonus tracks'},
  );

  group('the details', () {
    testWidgets('13 discs: the first open, the others say their works', (
      tester,
    ) async {
      final repo = await open(tester, karajanBeethoven(list));
      expect(find.text('13 discs · 117 tracks · 2 rated'), findsOneWidget);
      expect(find.text('Disc 1 · 8 tracks · 57:39'), findsOneWidget);
      expect(
        find.text('Disc 2 · Symphonies No. 3, No. 8 · 75:00'),
        findsOneWidget,
      );
      expect(find.text('Symphony No. 1 In C Major, Op. 21'), findsOneWidget);
      expect(find.text('2. Larghetto'), findsOneWidget);
      expect(find.text('8 / 10'), findsOneWidget);
      // Five discs until all are asked for.
      expect(disc(5), findsOneWidget);
      expect(disc(6), findsNothing);
      await tap(tester, find.text('Show all 13 discs'));
      expect(disc(13), findsOneWidget);

      // A track of a closed disc, with a title the first disc could have.
      await tap(tester, disc(2));
      await tap(tester, find.textContaining('Marcia Funebre'));
      await tester.tap(find.bySemanticsLabel('6 out of 10'));
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      final rated = [
        for (final track in stored(repo).tracks!)
          if (track.rating != null) (track.disc, track.n, track.rating),
      ];
      expect(rated, [(1, 6, 8), (2, 1, 9), (2, 2, 6)]);
      // Closed again, its tracks are gone.
      await tap(tester, disc(2));
      expect(find.textContaining('Marcia Funebre'), findsNothing);
    });

    testWidgets('two discs both start open, a name beside the number', (
      tester,
    ) async {
      await open(tester, small);
      expect(find.text('2 discs · 3 tracks · 1 rated'), findsOneWidget);
      expect(find.text('One'), findsOneWidget);
      expect(find.text('Three'), findsOneWidget);
      expect(
        find.text('Disc 2 · Bonus tracks · 1 track · 3:00'),
        findsOneWidget,
      );
    });

    testWidgets('one disc has no heading row', (tester) async {
      await open(tester, fameMonster());
      expect(disc(1), findsNothing);
      expect(find.text('8 · added by hand'), findsOneWidget);
      expect(find.text('Show all 8 tracks'), findsOneWidget);
      expect(
        tester.getSize(find.widgetWithText(AppButton, 'Edit tracks')).height,
        greaterThanOrEqualTo(44),
      );
    });

    testWidgets('a linked album lists the fetched discs and rates on them', (
      tester,
    ) async {
      final repo = await open(
        tester,
        fameMonster().copyWith(source: fameMonsterMatch, tracks: null),
      );
      expect(find.text('2 discs · 22 tracks'), findsOneWidget);
      expect(find.text('Edit tracks'), findsNothing);
      await tap(tester, find.text('Just Dance'));
      await tester.tap(find.bySemanticsLabel('9 out of 10'));
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      final track = stored(repo).tracks!.single;
      expect((track.disc, track.n, track.title), (2, null, 'Just Dance'));
      expect(find.text('2 discs · 22 tracks · 1 rated'), findsOneWidget);
    });
  });

  group('Edit tracks', () {
    Future<FixtureLibraryRepository> edit(
      WidgetTester tester,
      Entry album,
    ) async {
      final repo = await open(tester, album);
      await tap(tester, find.text('Edit tracks'));
      expect(find.byTooltip('Reorder'), findsOneWidget);
      return repo;
    }

    final fields = find.descendant(
      of: find.byType(BottomSheet).last,
      matching: find.byType(EditableText),
    );

    testWidgets('a track changes its title, length and heading in its sheet', (
      tester,
    ) async {
      final repo = await edit(tester, small);
      await tap(tester, find.text('Two').last);
      expect(find.text('Disc 1 · Track 2'), findsOneWidget);
      await tester.enterText(fields.first, 'Two and a half');
      await tester.enterText(fields.last, '230');
      await tap(tester, find.text('Suite'));
      await tap(tester, find.text('None'));
      await tap(tester, find.text('Done'));
      expect(find.text('No work heading'), findsOneWidget);
      await tap(tester, find.text('Save'));
      final two = stored(repo).tracks![1];
      expect(
        (two.disc, two.n, two.title, two.length, two.work),
        (1, 2, 'Two and a half', '2:30', null),
      );
    });

    testWidgets('a removed heading leaves its tracks', (tester) async {
      final repo = await edit(tester, small);
      await tap(tester, find.text('Suite').last);
      expect(find.text('Disc 1 · Work heading'), findsOneWidget);
      await tap(tester, find.text('Remove heading'));
      await tap(tester, find.text('Save'));
      expect(stored(repo).tracks!.map((t) => t.work).nonNulls, isEmpty);
      expect(stored(repo).tracks, hasLength(3));
    });

    testWidgets('the disc menu renames, and removes with Undo', (tester) async {
      final repo = await edit(tester, small);
      await tap(tester, find.byTooltip('Disc 2 options'));
      expect(find.text('Disc 2 · Bonus tracks'), findsOneWidget);
      expect(find.text('1 track · 3:00'), findsOneWidget);
      await tap(tester, find.text('Rename…'));
      await tester.enterText(find.byType(EditableText), 'Live');
      await tap(tester, find.widgetWithText(FilledButton, 'Save').last);
      expect(find.text('Disc 2 · Live · 1 track · 3:00'), findsOneWidget);

      await tap(tester, find.byTooltip('Disc 2 options'));
      await tap(tester, find.text('Remove disc'));
      expect(find.text('Removed Disc 2 · Live'), findsOneWidget);
      // One disc is left, without a heading row.
      expect(find.byTooltip('Disc 1 options'), findsNothing);
      await tap(tester, find.text('Undo'));
      expect(find.text('Disc 2 · Live · 1 track · 3:00'), findsOneWidget);
      await tap(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(stored(repo).discNames, {2: 'Live'});
      expect(stored(repo).tracks!.last.rating, 7);
    });

    testWidgets('Add disc on one disc makes it Disc 1; a list is pasted', (
      tester,
    ) async {
      final repo = await edit(tester, fameMonster());
      expect(disc(1), findsNothing);
      await tap(tester, find.text('Add disc'));
      expect(find.byTooltip('Disc 1 options'), findsOneWidget);
      await tap(tester, find.text('Paste a list'));
      await tester.enterText(fields, list);
      await tester.pumpAndSettle();
      expect(
        find.text('Found 13 discs, 117 tracks, 19 work headings.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Add 117 tracks'));
      await tap(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(stored(repo).tracks, hasLength(125));
      expect(stored(repo).tracks!.last.disc, 13);
    });

    testWidgets('only the handles of the reorder mode drag', (tester) async {
      final repo = await edit(tester, small);
      Future<void> drag(Offset from, double by) async {
        final gesture = await tester.startGesture(from);
        await tester.pump(const Duration(milliseconds: 700));
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(Offset(0, by / 10));
          await tester.pump(const Duration(milliseconds: 20));
        }
        await gesture.up();
        await tester.pumpAndSettle();
      }

      // A long press on a row is none.
      await drag(tester.getCenter(find.text('One').last), 150);
      expect(
        tester.getTopLeft(find.text('One').last).dy,
        lessThan(tester.getTopLeft(find.text('Two').last).dy),
      );

      await tap(tester, find.byTooltip('Reorder'));
      expect(find.text('Drag the handles to move'), findsOneWidget);
      expect(find.text('Add disc'), findsNothing);
      expect(find.byTooltip('Disc 1 options'), findsNothing);
      // Disc 1, Suite, One, Two, Disc 2, Three.
      final handles = find.byWidgetPredicate(
        (widget) => widget is StrokeIcon && widget.data == AppIcons.drag,
      );
      expect(handles, findsNWidgets(6));
      final one = tester.getCenter(handles.at(2));
      final three = tester.getCenter(handles.at(5));
      await drag(one, three.dy - one.dy + 30);
      // Back leaves the mode, not the screen.
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Edit tracks'), findsWidgets);
      await tap(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(stored(repo).tracks!.map((t) => (t.disc, t.n, t.title, t.work)), [
        (1, 1, 'Two', 'Suite'),
        (2, 1, 'Three', null),
        (2, 2, 'One', null),
      ]);
    });
  });

  testWidgets('the Review screen compares per disc', (tester) async {
    final repo = await open(
      tester,
      fameMonster(ratings: const {'Bad Romance': 10, 'Telephone': 8}),
    );
    expect(find.text('Possible online match'), findsOneWidget);
    await tap(tester, find.text('Review…'));
    expect(find.text('Lady Gaga · 2009'), findsNWidgets(2));
    expect(find.text('1 disc · 8 tracks'), findsOneWidget);
    expect(find.text('2 discs · 22 tracks'), findsOneWidget);
    expect(
      find.text(
        'Disc 1: 8 of 8 tracks match. Disc 2 is only in the online album, '
        'marked in orange.',
      ),
      findsOneWidget,
    );
    expect(find.text('8 tracks · 34:13'), findsOneWidget);
    await tap(tester, find.text('… 6 more, all matching'));
    expect(find.text('Teeth'), findsOneWidget);
    await tap(tester, find.text('… 13 more'));
    expect(find.text('Summerboy'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(
        'Your 8 tracks and 2 ratings stay as you entered them. Disc 2 isn’t '
        'added.',
      ),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(tester, find.text('Connect'));
    // Kept, the list is still the one disc's.
    expect(stored(repo).source, fameMonsterMatch);
    expect(stored(repo).tracks, hasLength(8));
    expect(stored(repo).tracks!.every((t) => t.disc == null), isTrue);
  });
}
