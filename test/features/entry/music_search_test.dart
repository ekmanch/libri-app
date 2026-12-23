import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_providers.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/features/entry/music_results.dart';
import 'package:library_app/features/entry/new_entry_screen.dart';
import 'package:library_app/widgets/chips.dart';
import 'package:library_app/widgets/ring_spinner.dart';
import 'package:library_app/widgets/search_field.dart';
import 'package:library_app/widgets/segmented_control.dart';
import 'package:library_app/widgets/underline_tabs.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

/// Opens Add / edit entry › New entry on Music, or with [pick] "Look up
/// again" for an album or a song.
class _Opener extends StatelessWidget {
  const _Opener({this.title, this.pick});
  final String? title;
  final EntryKind? pick;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () async {
            if (pick case final kind?) {
              final match = await openMatchPicker(
                context,
                type: MediaType.music,
                title: title ?? '',
                kind: kind,
              );
              if (match != null && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Picked ${match.source}')),
                );
              }
              return;
            }
            await openNewEntryScreen(
              context,
              type: MediaType.music,
              title: title,
            );
          },
          child: const Text('Open'),
        ),
      ),
    );
  }
}

void main() {
  Future<FakeLookupSource> open(
    WidgetTester tester, {
    String? title = 'ghost',
    EntryKind? pick,
    LookupFailure? failure,
  }) async {
    final container = await pumpApp(
      tester,
      _Opener(title: title, pick: pick),
      lookupOverrides: fakeLookupOverrides(failure: failure),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return container.read(lookupSourcesProvider).single as FakeLookupSource;
  }

  Finder scopeChip(String label) => find.widgetWithText(PillChip, label);

  bool selected(WidgetTester tester, String label) =>
      tester.widget<PillChip>(scopeChip(label)).selected;

  Future<void> pickScope(WidgetTester tester, String label) async {
    await tester.tap(scopeChip(label));
    await tester.pumpAndSettle();
  }

  /// The list of the page in view.
  Finder list() => find
      .descendant(
        of: find.byType(MusicResults),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      )
      .hitTestable();

  /// The music calls the fake got.
  List<String> music(FakeLookupSource fake) => [
    for (final call in fake.calls)
      if (call.startsWith('music:')) call,
  ];

  testWidgets('the type row is underline tabs, with the Albums | Songs '
      'chips under them for music only', (tester) async {
    await open(tester);
    expect(find.byType(ScrollingTabs<MediaType?>), findsOneWidget);
    expect(
      tester
          .widget<ScrollingTab>(find.widgetWithText(ScrollingTab, 'Music'))
          .selected,
      isTrue,
    );
    expect(selected(tester, 'Albums'), isTrue);
    expect(selected(tester, 'Songs'), isFalse);
    // The Library's small status chips: 32 dp.
    expect(
      tester
          .getSize(
            find.descendant(
              of: scopeChip('Albums'),
              matching: find.byType(InkWell),
            ),
          )
          .height,
      32,
    );
    expect(
      tester.getTopLeft(scopeChip('Albums')).dy,
      greaterThan(tester.getBottomLeft(find.byType(ScrollingTab).first).dy - 1),
    );

    // Tabs past the screen edge are not built until scrolled to.
    final anime = find.widgetWithText(ScrollingTab, 'Anime');
    await tester.dragUntilVisible(
      anime,
      find.descendant(
        of: find.byType(ScrollingTabs<MediaType?>),
        matching: find.byType(ListView),
      ),
      const Offset(-80, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(anime);
    await tester.pumpAndSettle();
    expect(scopeChip('Albums'), findsNothing);
    expect(find.byType(MusicResults), findsNothing);
  });

  testWidgets('a search leads with the matching artists and counts the '
      'whole list; the switch lists songs', (tester) async {
    final fake = await open(tester);
    expect(find.text('ARTISTS'), findsOneWidget);
    expect(find.text('Artist · 38 albums'), findsOneWidget);
    expect(find.text('Ghostface Killah'), findsOneWidget);
    expect(find.text('Ghostemane'), findsOneWidget);
    expect(find.text('All albums'), findsNWidgets(3));
    expect(find.text('412 albums'), findsOneWidget);
    expect(find.text('IS IT ONE OF THESE?'), findsNothing);
    expect(find.text('Match not shown?'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Impera'),
      100,
      scrollable: list(),
    );
    expect(find.text('ALBUM · 2025'), findsOneWidget);
    expect(find.text('Skeletá'), findsOneWidget);
    // Square 56 dp covers.
    expect(MusicRow.coverSize, 56);
    expect(music(fake), ['music:albums:ghost:0']);

    await pickScope(tester, 'Songs');
    expect(selected(tester, 'Songs'), isTrue);
    expect(find.text('2,960 songs, best match first'), findsOneWidget);
    expect(find.text('All songs'), findsNWidgets(3));
    await tester.scrollUntilVisible(
      find.text('Justin Bieber · Justice'),
      100,
      scrollable: list(),
    );
    expect(find.text('SONG · 2021'), findsOneWidget);
    expect(music(fake), ['music:albums:ghost:0', 'music:songs:ghost:0']);
  });

  testWidgets('swiping the results sideways flips the switch', (tester) async {
    await open(tester);
    await tester.fling(list(), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(selected(tester, 'Songs'), isTrue);
    expect(find.text('2,960 songs, best match first'), findsOneWidget);
    await tester.fling(list(), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(selected(tester, 'Albums'), isTrue);
    expect(find.text('412 albums'), findsOneWidget);
  });

  testWidgets('the next page of 25 is asked near the end of the list, not '
      'before', (tester) async {
    final fake = await open(tester);
    expect(music(fake), ['music:albums:ghost:0']);
    // Rows 8 on are generated: "Ghost Notes, Vol. 1" is the eighth.
    await tester.scrollUntilVisible(
      find.text('Ghost Notes, Vol. 5'),
      100,
      scrollable: list(),
    );
    expect(music(fake), ['music:albums:ghost:0']);
    await tester.scrollUntilVisible(
      find.text('Ghost Notes, Vol. 18'),
      100,
      scrollable: list(),
    );
    await tester.pumpAndSettle();
    expect(music(fake), ['music:albums:ghost:0', 'music:albums:ghost:25']);
    await tester.scrollUntilVisible(
      find.text('Ghost Notes, Vol. 30'),
      100,
      scrollable: list(),
    );
    expect(find.text('Ghost Notes, Vol. 30'), findsOneWidget);
  });

  testWidgets('"Loading more…" shows while the next page is on its way', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const _Opener(title: 'ghost'),
      lookupOverrides: fakeLookupOverrides(
        latency: const Duration(milliseconds: 300),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('412 albums'), findsOneWidget);
    await tester.drag(list(), const Offset(0, -1800));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.drag(list(), const Offset(0, -600));
    await tester.pump();
    expect(find.text('Loading more…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Loading more…'), findsNothing);
    // The covers of the new rows come with the same latency.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  });

  testWidgets("an artist's row lists only theirs, newest first, and the "
      'switch keeps working inside', (tester) async {
    final fake = await open(tester);
    await tester.tap(find.text('Artist · 38 albums'));
    await tester.pumpAndSettle();
    expect(find.text('All results for “ghost”'), findsOneWidget);
    expect(find.text('Ghost · 38 albums, newest first'), findsOneWidget);
    expect(find.text('ARTISTS'), findsNothing);
    expect(find.text('ALBUM · 2025'), findsOneWidget);
    expect(find.text('EP · 2023'), findsOneWidget);
    expect(find.text('Phantomime'), findsOneWidget);
    // An album inside an artist has no line under its title.
    expect(
      find.descendant(of: find.byType(MusicRow), matching: find.text('Ghost')),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.text('SINGLE · 2019'),
      100,
      scrollable: list(),
    );
    expect(music(fake).last, 'music:albums:fake:artist:ghost:0');

    await pickScope(tester, 'Songs');
    expect(find.text('All results for “ghost”'), findsOneWidget);
    expect(find.text('Ghost · 39 songs'), findsOneWidget);
    expect(find.text('ALBUMS'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Satanized'),
      100,
      scrollable: list(),
    );
    // A song inside an artist names its album only.
    expect(
      find.descendant(
        of: find.widgetWithText(MusicRow, 'Satanized'),
        matching: find.text('Skeletá'),
      ),
      findsOneWidget,
    );
    // All of them load, to be counted and grouped.
    expect(music(fake).skip(music(fake).length - 2), [
      'music:songs:fake:artist:ghost:0',
      'music:songs:fake:artist:ghost:25',
    ]);

    await tester.scrollUntilVisible(
      find.text('All results for “ghost”'),
      -200,
      scrollable: list(),
    );
    await tester.tap(find.text('All results for “ghost”'));
    await tester.pumpAndSettle();
    expect(find.text('2,960 songs, best match first'), findsOneWidget);
    expect(find.text('Artist · 38 albums'), findsOneWidget);
  });

  testWidgets('Back from an artist returns to the results before it '
      'leaves the page', (tester) async {
    await open(tester);
    await tester.tap(find.text('Ghostemane'));
    await tester.pumpAndSettle();
    expect(find.text('Ghostemane · 45 albums, newest first'), findsOneWidget);
    // The system gesture.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('412 albums'), findsOneWidget);
    expect(find.byType(NewEntryScreen), findsOneWidget);

    await tester.tap(find.text('Ghostemane'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('412 albums'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(NewEntryScreen), findsNothing);
  });

  testWidgets('typing other words leaves the artist', (tester) async {
    await open(tester);
    await tester.tap(find.text('Ghostemane'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hounds');
    await tester.pump(NewEntryScreen.debounce);
    await tester.pumpAndSettle();
    expect(find.textContaining('All results for'), findsNothing);
    expect(find.text('1 album'), findsOneWidget);
    expect(find.text('Hounds of Love'), findsOneWidget);
    expect(find.text('Kate Bush'), findsOneWidget);
  });

  testWidgets('"Fill in the details myself" keeps the switch\'s choice', (
    tester,
  ) async {
    await open(tester, title: 'Unlisted');
    expect(find.text('No albums called that.'), findsOneWidget);
    await pickScope(tester, 'Songs');
    expect(find.text('No songs called that.'), findsOneWidget);
    await tester.tap(find.text('Fill in myself'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SegmentedControl<EntryKind>>(
            find.byType(SegmentedControl<EntryKind>),
          )
          .selected,
      EntryKind.song,
    );
    expect(find.widgetWithText(TextField, 'Unlisted'), findsOneWidget);
  });

  testWidgets('a song picked from Songs makes a song', (tester) async {
    final fake = await open(tester);
    await pickScope(tester, 'Songs');
    await tester.scrollUntilVisible(
      find.text('Justin Bieber · Justice'),
      100,
      scrollable: list(),
    );
    await tester.tap(find.text('Justin Bieber · Justice'));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('details:fake:track:justin-bieber-ghost'));
    expect(
      tester
          .widget<SegmentedControl<EntryKind>>(
            find.byType(SegmentedControl<EntryKind>),
          )
          .selected,
      EntryKind.song,
    );
    expect(find.widgetWithText(TextField, 'Justin Bieber'), findsOneWidget);
  });

  testWidgets('"Look up again" on a song opens on Songs and hands the '
      'pick back', (tester) async {
    final fake = await open(tester, pick: EntryKind.song);
    expect(find.text('Look up again'), findsOneWidget);
    expect(selected(tester, 'Songs'), isTrue);
    expect(find.text('2,960 songs, best match first'), findsOneWidget);
    expect(music(fake), ['music:songs:ghost:0']);
    expect(find.text('Fill in the details myself'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Justin Bieber · Justice'),
      100,
      scrollable: list(),
    );
    await tester.tap(find.text('Justin Bieber · Justice'));
    await tester.pumpAndSettle();
    expect(find.text('Picked fake:track:justin-bieber-ghost'), findsOneWidget);
  });

  testWidgets('"Look up again" on an album opens on Albums', (tester) async {
    await open(tester, pick: EntryKind.album);
    expect(selected(tester, 'Albums'), isTrue);
  });

  group('extended search (Add / edit entry › Music search: match not shown; '
      'Extended search: more results, … nothing more)', () {
    List<String> extended(FakeLookupSource fake) => [
      for (final call in fake.calls)
        if (call.startsWith('extended:')) call,
    ];

    testWidgets('a finished search offers it beside Fill in myself; what it '
        'finds is listed on top under More results, with no source named, '
        'and the button is gone', (tester) async {
      final fake = await open(tester, title: 'But We Did');
      expect(find.text('No albums called that.'), findsOneWidget);
      expect(find.text('Match not shown?'), findsOneWidget);
      expect(find.text('Extended search'), findsOneWidget);
      expect(find.text('Fill in myself'), findsOneWidget);
      // Never asked on its own.
      expect(extended(fake), isEmpty);

      await tester.tap(find.text('Extended search'));
      await tester.pumpAndSettle();
      expect(find.text('MORE RESULTS'), findsOneWidget);
      expect(find.text('ALBUM · 2024'), findsOneWidget);
      expect(find.text('Thomas Dybdahl'), findsOneWidget);
      expect(find.textContaining('Apple'), findsNothing);
      expect(find.textContaining('iTunes'), findsNothing);
      expect(find.text('Still not listed?'), findsOneWidget);
      expect(find.text('Extended search'), findsNothing);
      expect(find.text('Fill in the details myself'), findsOneWidget);
      expect(extended(fake), ['extended:albums:but we did']);

      // The other list drops the rows and offers it again, for songs.
      await pickScope(tester, 'Songs');
      expect(find.text('MORE RESULTS'), findsNothing);
      expect(find.text('Match not shown?'), findsOneWidget);
      await tester.tap(find.text('Extended search'));
      await tester.pumpAndSettle();
      expect(find.text('SONG · 2024'), findsOneWidget);
      expect(find.text('Extended results'), findsOneWidget);
      expect(find.text('Thomas Dybdahl · But We Did'), findsOneWidget);
      expect(extended(fake).last, 'extended:songs:but we did');
    });

    testWidgets('a row it found opens the form like any other', (tester) async {
      await open(tester, title: 'But We Did');
      await tester.tap(find.text('Extended search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thomas Dybdahl'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'But We Did'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Thomas Dybdahl'), findsOneWidget);
    });

    testWidgets('rows the first search already shows are not added: it says '
        'it found nothing more', (tester) async {
      final fake = await open(tester);
      await tester.tap(find.text('Extended search'));
      await tester.pumpAndSettle();
      expect(find.text('Extended search found nothing more.'), findsOneWidget);
      expect(find.text('MORE RESULTS'), findsNothing);
      expect(find.text('Extended search'), findsNothing);
      expect(find.text('Fill in the details myself'), findsOneWidget);
      expect(extended(fake), ['extended:albums:ghost']);
    });

    testWidgets('other words offer it again and drop the rows', (tester) async {
      await open(tester, title: 'But We Did');
      await tester.tap(find.text('Extended search'));
      await tester.pumpAndSettle();
      expect(find.text('MORE RESULTS'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'ghost');
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.text('MORE RESULTS'), findsNothing);
      expect(find.text('Thomas Dybdahl'), findsNothing);
      expect(find.text('Extended search'), findsOneWidget);
    });

    testWidgets('it is not offered while browsing an artist', (tester) async {
      final fake = await open(tester);
      await tester.tap(find.text('Artist · 38 albums'));
      await tester.pumpAndSettle();
      expect(find.text('Extended search'), findsNothing);
      expect(find.text('Not listed?'), findsOneWidget);
      expect(find.text('Fill in the details myself'), findsOneWidget);
      expect(extended(fake), isEmpty);
    });

    testWidgets('the footer hides while the keyboard is open', (tester) async {
      await open(tester);
      expect(find.text('Match not shown?'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      expect(find.text('Match not shown?'), findsNothing);
      expect(find.text('Extended search'), findsNothing);
      expect(find.text('Fill in myself'), findsNothing);
      tester.view.resetViewInsets();
      await tester.pump();
      expect(find.text('Extended search'), findsOneWidget);
    });

    testWidgets('"Look up again" offers it too, without Fill in myself', (
      tester,
    ) async {
      await open(tester, title: 'But We Did', pick: EntryKind.album);
      expect(find.text('Fill in myself'), findsNothing);
      await tester.tap(find.text('Extended search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thomas Dybdahl'));
      await tester.pumpAndSettle();
      expect(find.text('Picked itunes:album:1700000001'), findsOneWidget);
    });
  });

  group('songs with versions (New entry: song results, versions grouped, and '
      'the frames after it)', () {
    /// Opens Songs on "the hills weeknd" with [fake]; nothing is settled when
    /// it holds something back, as the spinner goes round.
    Future<FakeLookupSource> openHills(
      WidgetTester tester, {
      String title = 'the hills weeknd',
      bool holdFacts = false,
      bool holdMorePages = false,
    }) async {
      final fake = FakeLookupSource();
      if (holdFacts) fake.holdFacts = Completer<void>();
      if (holdMorePages) fake.holdMorePages = Completer<void>();
      await pumpApp(
        tester,
        _Opener(title: title, pick: EntryKind.song),
        lookupOverrides: fakeLookupOverrides(source: fake),
      );
      await tester.tap(find.text('Open'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return fake;
    }

    Finder rowOf(String detail) => find.widgetWithText(MusicRow, detail);
    final original = rowOf('The Weeknd · Beauty Behind the Madness').first;

    testWidgets('a song is one row on its original album; the row picks it, '
        '"3 versions" lists the rest with badges', (tester) async {
      await openHills(tester);
      await tester.pumpAndSettle();
      expect(find.text('24 songs, best match first'), findsOneWidget);
      expect(find.text('ARTISTS'), findsNothing);
      expect(find.byType(RingSpinner), findsNothing);
      expect(
        find.descendant(of: original, matching: find.text('SONG · 2015')),
        findsOneWidget,
      );
      await tester.tap(find.text('3 versions'));
      await tester.pumpAndSettle();
      expect(find.text('All results for “the hills weeknd”'), findsOneWidget);
      expect(find.text('The Hills · 3 versions'), findsOneWidget);
      final albums = [
        for (final row in tester.widgetList<MusicRow>(find.byType(MusicRow)))
          (row.title, row.year, row.badge, row.detail),
      ];
      expect(albums, [
        ('Beauty Behind the Madness', 2015, 'Original', '4:02'),
        ('The Highlights (Deluxe)', 2024, 'Compilation', '4:02'),
        ('The Highlights', 2021, 'Compilation', '4:02'),
      ]);

      // Back, the arrow's too, returns to the results first.
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('24 songs, best match first'), findsOneWidget);
      await tester.tap(find.text('3 versions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('The Highlights'));
      await tester.pumpAndSettle();
      expect(
        find.text('Picked fake:track:the-hills-weeknd-highlights'),
        findsOneWidget,
      );
    });

    testWidgets('the row itself picks the original', (tester) async {
      await openHills(tester);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: original, matching: find.text('The Hills')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Picked fake:track:the-hills-weeknd-madness'),
        findsOneWidget,
      );
    });

    testWidgets('while releases are checked the rows have a plain chevron and '
        'the count says so', (tester) async {
      final fake = await openHills(tester, holdFacts: true);
      expect(find.text('24 songs · Checking releases…'), findsOneWidget);
      expect(find.byType(RingSpinner), findsOneWidget);
      expect(find.textContaining('versions'), findsNothing);
      expect(rowOf('The Weeknd · The Highlights'), findsOneWidget);
      fake.holdFacts!.complete();
      await tester.pumpAndSettle();
      expect(find.text('24 songs, best match first'), findsOneWidget);
      expect(find.text('3 versions'), findsOneWidget);
      expect(original, findsOneWidget);
    });

    testWidgets('versions still looked for have no badges and end in a row '
        'that says so', (tester) async {
      final fake = await openHills(
        tester,
        title: 'the hills',
        holdMorePages: true,
      );
      await tester.tap(find.text('2 versions'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('The Hills · 2 versions so far'), findsOneWidget);
      expect(find.text('Looking for more releases…'), findsOneWidget);
      expect(find.byType(ReleaseBadge), findsNothing);
      fake.holdMorePages!.complete();
      await tester.pumpAndSettle();
      expect(find.text('The Hills · 3 versions'), findsOneWidget);
      expect(find.text('Looking for more releases…'), findsNothing);
      expect(
        tester.widget<MusicRow>(find.byType(MusicRow).first).badge,
        'Original',
      );
    });

    testWidgets("an artist's songs load whole and are filtered", (
      tester,
    ) async {
      final fake = await openHills(tester, holdMorePages: true);
      await tester.tap(find.text('All songs'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text('The Weeknd · Loading songs… 180 of 412'),
        findsOneWidget,
      );
      expect(find.text('Still loading, more may match…'), findsNothing);
      final field = find.widgetWithText(
        SearchField,
        'Filter The Weeknd’s songs',
      );
      await tester.enterText(
        find.descendant(of: field, matching: find.byType(TextField)),
        'hills',
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MusicRow), findsOneWidget);
      expect(find.text('Still loading, more may match…'), findsOneWidget);
      expect(find.text('3 versions'), findsNothing);

      fake.holdMorePages!.complete();
      await tester.pumpAndSettle();
      expect(find.text('The Weeknd · 412 songs · 2 match'), findsOneWidget);
      expect(find.text('ALBUMS'), findsOneWidget);
      expect(find.text('SINGLES AND EPS'), findsOneWidget);
      expect(find.text('Still loading, more may match…'), findsNothing);

      // A song's versions and back keep the filter.
      await tester.tap(find.text('3 versions'));
      await tester.pumpAndSettle();
      expect(find.text('The Hills · 3 versions'), findsOneWidget);
      await tester.tap(find.text('Back to all songs'));
      await tester.pumpAndSettle();
      expect(find.text('The Weeknd · 412 songs · 2 match'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'hills'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'hills'), 'hillz');
      await tester.pumpAndSettle();
      expect(find.text('The Weeknd · 412 songs · No matches'), findsOneWidget);
      expect(find.byType(MusicRow), findsNothing);
      await tester.tap(find.byTooltip('Clear the filter'));
      await tester.pumpAndSettle();
      expect(find.text('The Weeknd · 412 songs'), findsOneWidget);
    });

    testWidgets('Extended search swaps the list, with a way back', (
      tester,
    ) async {
      await openHills(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Extended search'));
      await tester.pumpAndSettle();
      expect(find.text('Extended results'), findsOneWidget);
      expect(find.text('18 songs, best match first'), findsOneWidget);
      expect(find.text('2 versions'), findsOneWidget);
      expect(find.text('All songs'), findsOneWidget);
      expect(find.text('MORE RESULTS'), findsNothing);
      expect(find.text('Extended search'), findsNothing);
      expect(find.text('Match not shown?'), findsNothing);
      expect(find.textContaining(RegExp('Deezer|Apple')), findsNothing);
      await tester.tap(find.text('Back to standard'));
      await tester.pumpAndSettle();
      expect(find.text('24 songs, best match first'), findsOneWidget);
      expect(find.text('Extended search'), findsOneWidget);
    });

    testWidgets('songs that load above the one in view do not move it', (
      tester,
    ) async {
      final fake = await openHills(tester, holdMorePages: true);
      await tester.tap(find.text('All songs'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.drag(list(), const Offset(0, -3000));
      await tester.pump(const Duration(milliseconds: 300));
      final view = tester.getRect(find.byType(MusicResults));
      final row = find
          .byWidgetPredicate(
            (w) => w is MusicRow && w.match.title.startsWith('Night Drive'),
          )
          .hitTestable()
          .at(2);
      final title = tester.widget<MusicRow>(row).match.title;
      final top = tester.getTopLeft(row).dy;
      expect(top, greaterThan(view.top));
      fake.holdMorePages!.complete();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.widgetWithText(MusicRow, title)).dy,
        moreOrLessEquals(top, epsilon: 1),
      );
    });
  });

  testWidgets('offline says so and offers to try again', (tester) async {
    await open(tester, failure: LookupFailure.offline);
    expect(
      find.text(
        'Could not reach the lookup. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Not listed?'), findsNothing);
    expect(find.text('Fill in the details myself'), findsOneWidget);
  });
}
