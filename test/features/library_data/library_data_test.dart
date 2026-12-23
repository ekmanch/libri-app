import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/lookup/lookup_providers.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/link_snapshot.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/dev/demo_links.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/features/entry/entry_form_screen.dart';
import 'package:library_app/features/library_data/broken_links_screen.dart';
import 'package:library_app/features/library_data/library_data_screen.dart';
import 'package:library_app/features/library_data/links_nudge.dart';
import 'package:library_app/features/settings/settings_screen.dart';
import 'package:library_app/features/shell/app_shell.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:library_app/widgets/app_buttons.dart';
import 'package:library_app/widgets/count_badge.dart';
import 'package:library_app/widgets/page_header.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fonts.dart';
import '../../helpers/pump_app.dart';

const _evilUrges = 'music/evil-urges-my-morning-jacket';
const _severance = 'shows/severance-2022';
const _strangerThings = 'shows/stranger-things-2016';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => seasonClock = () => DateTime(2026, 12, 22, 12));
  tearDown(() => seasonClock = DateTime.now);

  final demo = DemoLinks.of(const Library(), today: DateTime(2026, 12, 22));
  late FixtureLibraryRepository repository;
  late ProviderContainer container;

  Future<void> open(
    WidgetTester tester,
    Widget home, {
    OnlineMatches? matches,
  }) async {
    repository = FixtureLibraryRepository(
      loadJson: () async => encodeLibrary(demo.library),
      matches: matches ?? demo.matches,
    );
    container = await pumpApp(
      tester,
      home,
      repository: repository,
      lookupOverrides: fakeLookupOverrides(
        source: FakeLookupSource(records: demo.records),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(AppButton, label);
  Finder named(String label) => find.bySemanticsLabel(label);
  List<int> badges(WidgetTester tester) => [
    for (final badge in tester.widgetList<CountBadge>(find.byType(CountBadge)))
      badge.count,
  ];

  group('the row on Settings', () {
    testWidgets('counts what waits, and opens the page', (tester) async {
      await open(tester, const SettingsScreen());
      await tester.scrollUntilVisible(
        find.text('Library data'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(badges(tester), [8]);
      await tap(
        tester,
        find.text('5 suggestions and 2 broken links to review'),
      );
      expect(find.byType(LibraryDataScreen), findsOneWidget);
    });

    testWidgets('says what is there when nothing waits', (tester) async {
      await open(tester, const SettingsScreen(), matches: OnlineMatches.none);
      await tester.scrollUntilVisible(
        find.text('Covers, photos and online links'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(badges(tester), isEmpty);
    });
  });

  testWidgets('Library data lists the counts, marks them seen and keeps the '
      'new relink counted', (tester) async {
    await open(tester, const LibraryDataScreen());
    expect(
      find.text('5 albums without a link have a likely online match.'),
      findsOneWidget,
    );
    expect(find.text('2 links stopped working and need you.'), findsOneWidget);
    expect(find.text('3 changes, 1 new. Each can be undone.'), findsOneWidget);
    expect(find.text('4 albums.'), findsOneWidget);
    expect(badges(tester), [5, 2, 1]);
    expect(repository.currentMatches.unseenIn(demo.library), isEmpty);
    expect(find.textContaining('No check yet.'), findsOneWidget);
    container.read(linkCheckStoreProvider).showFull(demo.full);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Last full check Dec 21 · 577 albums, 268 movies, 115 shows, '
        '105 books, 96 games, 16 anime',
      ),
      findsOneWidget,
    );
  });

  testWidgets('with nothing found the rows say so and open nothing', (
    tester,
  ) async {
    await open(tester, const LibraryDataScreen(), matches: OnlineMatches.none);
    expect(find.text('No link needs you.'), findsOneWidget);
    expect(badges(tester), isEmpty);
    for (final one in tester.widgetList<AppButton>(find.byType(AppButton))) {
      if (one.label == 'Show') expect(one.onPressed, isNull);
    }
  });

  group('Suggestions', () {
    testWidgets('goes through the albums, both ways round', (tester) async {
      await open(tester, const LibraryDataScreen());
      await tap(tester, named('Review suggestions'));
      expect(find.text('1 of 5 · Is this the same album?'), findsOneWidget);
      expect(find.text('Stop suggesting'), findsNothing);
      await tap(tester, find.byTooltip('Previous'));
      expect(find.text('5 of 5 · Is this the same album?'), findsOneWidget);
      await tap(tester, button('Skip'));
      await tap(tester, find.byTooltip('Next'));
      await tap(tester, find.byTooltip('Next'));
      expect(find.text('3 of 5 · Is this the same album?'), findsOneWidget);
      expect(find.text('Irish Pub Songs'), findsNWidgets(2));
      expect(find.text('Online: Dirty Ol\' Town'), findsOneWidget);
      // The lengths a track list made by hand has.
      expect(find.text('3:40'), findsOneWidget);
      // Looking changes nothing.
      expect(repository.current, demo.library);
    });

    testWidgets('an answer moves on, and the last one closes', (tester) async {
      await open(tester, const LibraryDataScreen());
      await tap(tester, named('Review suggestions'));
      await tap(tester, button('Not this one'));
      expect(find.text('1 of 4 · Is this the same album?'), findsOneWidget);
      const atDawn = 'music/at-dawn-my-morning-jacket';
      expect(repository.currentMatches.declinedOf(atDawn), [
        'deezer:album:101',
      ]);
      expect(repository.currentMatches.since[atDawn], DateTime(2026, 12, 22));
      for (var left = 4; left > 0; left--) {
        await tap(tester, button('Connect'));
      }
      expect(find.byType(LibraryDataScreen), findsOneWidget);
      expect(
        find.text('No album without a link has a likely online match.'),
        findsOneWidget,
      );
      expect(
        repository.current!
            .entryById('music/irish-pub-songs-various-artists')!
            .source,
        'deezer:album:103',
      );
    });
  });

  group('Broken links', () {
    Future<void> openBroken(
      WidgetTester tester, {
      OnlineMatches? matches,
    }) async {
      await open(tester, const LibraryDataScreen(), matches: matches);
      await tap(tester, named('Review broken links'));
    }

    Color? colorOf(WidgetTester tester, String text) {
      Color? found;
      for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
        rich.text.visitChildren((span) {
          if (span is TextSpan && span.text == text) found = span.style?.color;
          return true;
        });
      }
      return found;
    }

    testWidgets('an album: what differs is orange, what matches is shown '
        'once', (tester) async {
      await openBroken(tester);
      expect(find.text('1 of 2 · This link stopped working'), findsOneWidget);
      expect(
        find.text(
          'Gone online since Dec 14 (checked 3 times). Your entry is '
          'unchanged.',
        ),
        findsOneWidget,
      );
      const orange = Color(0xFFF08A3C);
      expect(colorOf(tester, '(Deluxe)'), orange);
      expect(colorOf(tester, '15 tracks · 66:02'), orange);
      expect(find.text('… 10 more, all matching'), findsOneWidget);
      expect(
        find.text('12 of 12 tracks match. The replacement has 3 extra tracks.'),
        findsOneWidget,
      );
      final live = tester.widget<Text>(find.text('Evil Urges (Live)'));
      expect(live.style!.color, orange);
      await tap(tester, find.text('Hide details'));
      expect(find.text('Evil Urges (Live)'), findsNothing);
      expect(find.text('Show details'), findsOneWidget);
    });

    testWidgets('a show: seasons open on their episodes', (tester) async {
      await openBroken(tester);
      await tap(tester, find.byTooltip('Next'));
      expect(
        find.text('Both seasons match. The replacement adds a special.'),
        findsOneWidget,
      );
      expect(find.text('Hello, Ms. Cobel'), findsNothing);
      await tap(tester, find.text('Season 2 · 2025'));
      expect(find.text('Hello, Ms. Cobel'), findsOneWidget);
      expect(find.text('Jan 17'), findsOneWidget);
      expect(find.text('… 9 more, all matching'), findsOneWidget);
      expect(find.text('Only on the replacement'), findsOneWidget);
    });

    testWidgets('Use replacement, Keep anyway: the next title takes its '
        'place, the last answer closes', (tester) async {
      await openBroken(tester);
      await tap(tester, button('Use replacement'));
      expect(
        repository.current!.entryById(_evilUrges)!.source,
        'deezer:album:2',
      );
      expect(find.text('1 of 1 · This link stopped working'), findsOneWidget);
      await tap(tester, button('Keep anyway'));
      expect(repository.current!.entryById(_severance)!.source, 'tmdb:tv:1');
      expect(repository.currentMatches.kept, {_severance: 'tmdb:tv:1'});
      expect(find.byType(BrokenLinksScreen), findsNothing);
      expect(find.text('No link needs you.'), findsOneWidget);
    });

    testWidgets('Unlink is in the danger color and clears the link', (
      tester,
    ) async {
      await openBroken(tester);
      expect(
        tester.widget<AppButton>(button('Unlink')).kind,
        AppButtonKind.neutralDestructive,
      );
      await tap(tester, button('Unlink'));
      final album = repository.current!.entryById(_evilUrges)!;
      expect(album.source, isNull);
      expect(album, demo.library.entryById(_evilUrges)!.copyWith(source: null));
    });

    testWidgets('without a replacement there is one column and one main '
        'button', (tester) async {
      final row = demo.matches.broken[_evilUrges]!;
      await openBroken(
        tester,
        matches: OnlineMatches.none.breakLink(
          _evilUrges,
          BrokenLink(
            source: row.source,
            notFound: row.notFound,
            lastSeen: row.lastSeen,
          ),
        ),
      );
      expect(find.text('POSSIBLE REPLACEMENT'), findsNothing);
      expect(button('Use replacement'), findsNothing);
      expect(tester.getSize(button('Find a new match…')).width, 320);
      // One title: nowhere to page to.
      final pager = tester.widget<PagerButtons>(find.byType(PagerButtons));
      expect(pager.onNext, isNull);
    });

    testWidgets('a book compares its facts', (tester) async {
      const last = LinkSnapshot(
        source: 'openlibrary:OL1W',
        title: 'Dune',
        pages: 412,
        publisher: 'Ace',
      );
      const their = LinkSnapshot(
        source: 'openlibrary:OL2W',
        title: 'Dune',
        pages: 688,
        publisher: 'Ace',
      );
      final entry = demo.library.entryById('movies/alien-romulus-2024')!;
      final book = entry.copyWith(
        id: 'books/dune',
        title: 'Dune',
        type: MediaType.books,
        source: last.source,
      );
      repository = FixtureLibraryRepository(
        loadJson: () async => encodeLibrary(Library(entries: [book])),
        matches: OnlineMatches.none.breakLink(
          book.id,
          BrokenLink(
            source: last.source,
            notFound: [DateTime(2026, 12, 14)],
            lastSeen: last,
            replacement: their,
          ),
        ),
      );
      container = await pumpApp(
        tester,
        const LibraryDataScreen(),
        repository: repository,
      );
      await tap(tester, named('Review broken links'));
      expect(find.text('Publisher'), findsOneWidget);
      expect(find.text('Ace'), findsOneWidget);
      expect(find.text('412'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('688')).style!.color,
        const Color(0xFFF08A3C),
      );
    });

    testWidgets('Find a new match… fills in the form of a show', (
      tester,
    ) async {
      await openBroken(tester);
      await tap(tester, find.byTooltip('Next'));
      await tap(tester, button('Find a new match…'));
      await tester.enterText(find.byType(TextField).first, 'Carrie');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tap(tester, find.text('SHOW · 2026'));
      expect(find.byType(EntryFormScreen), findsOneWidget);
      // Nothing changes before Save.
      expect(repository.current!.entryById(_severance)!.source, 'tmdb:tv:1');
      await tap(tester, find.widgetWithText(FilledButton, 'Save'));
      final show = repository.current!.entryById(_severance)!;
      expect(show.source, isNot('tmdb:tv:1'));
      expect(show.title, 'Severance');
      expect(repository.currentMatches.broken, isNot(contains(_severance)));
      expect(find.text('1 of 1 · This link stopped working'), findsOneWidget);
    });

    testWidgets('Find a new match… reviews what is picked for an album', (
      tester,
    ) async {
      await openBroken(tester);
      await tap(tester, button('Find a new match…'));
      await tester.enterText(find.byType(TextField).first, 'Irish pub songs');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tap(tester, find.textContaining('2012').first);
      expect(find.text('Is this the same album?'), findsOneWidget);
      expect(find.text('Stop suggesting'), findsNothing);
      await tap(tester, button('Connect'));
      final album = repository.current!.entryById(_evilUrges)!;
      expect(album.source, isNot('deezer:album:1'));
      expect(repository.currentMatches.broken, isNot(contains(_evilUrges)));
    });
  });

  testWidgets('Relinked automatically: new and seen, and Undo moves a title '
      'to Broken links', (tester) async {
    await open(tester, const LibraryDataScreen());
    await tap(tester, named('Review relinked titles'));
    expect(find.text('NEW'), findsOneWidget);
    expect(find.text('SEEN'), findsOneWidget);
    expect(
      find.text('Show · merged with a duplicate · Dec 18'),
      findsOneWidget,
    );
    expect(
      find.text('Album · re-released, same tracks · Dec 20'),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.text('Stranger Things')).dy,
      lessThan(tester.getTopLeft(find.text('SEEN')).dy),
    );
    await tap(tester, named('Undo Stranger Things'));
    expect(repository.current!.entryById(_strangerThings)!.source, 'tmdb:tv:3');
    expect(repository.currentMatches.broken, contains(_strangerThings));
    expect(find.text('NEW'), findsNothing);
  });

  testWidgets('Review season split opens the form, and saving it settles the '
      'split', (tester) async {
    await open(tester, const LibraryDataScreen());
    await tap(tester, named('Review relinked titles'));
    await tap(tester, find.text('Review season split'));
    expect(find.byType(EntryFormScreen), findsOneWidget);
    expect(repository.currentMatches.relinked[_strangerThings]!.split, isTrue);
    await tap(tester, find.text('Save'));
    expect(repository.currentMatches.relinked[_strangerThings]!.split, isFalse);
    expect(find.text('Review season split'), findsNothing);
  });

  testWidgets('Not suggesting: Suggest again takes an album off', (
    tester,
  ) async {
    await open(tester, const LibraryDataScreen());
    await tap(tester, named('Show albums without suggestions'));
    expect(find.text('Since Dec 21'), findsOneWidget);
    expect(find.text('Pearl Jam'), findsOneWidget);
    await tap(tester, named('Suggest matches for Bootlegs again'));
    expect(find.text('Bootlegs'), findsNothing);
    expect(
      repository.currentMatches.isQuiet('music/bootlegs-pearl-jam'),
      isFalse,
    );
  });

  group('the home', () {
    final toast = find.text('8 online links changed since you last looked');

    testWidgets('mentions what is new; Review opens the page and marks it '
        'seen', (tester) async {
      await open(tester, const AppShell());
      expect(toast, findsOneWidget);
      expect(find.byKey(SettingsButton.unseenDotKey), findsOneWidget);
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.byType(LibraryDataScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(toast, findsNothing);
      expect(find.byKey(SettingsButton.unseenDotKey), findsNothing);
    });

    testWidgets('the cross marks it seen too', (tester) async {
      await open(tester, const AppShell());
      await tester.tap(
        find.descendant(
          of: find.byType(LinksNudgeToast),
          matching: find.byTooltip('Close'),
        ),
      );
      await tester.pumpAndSettle();
      expect(toast, findsNothing);
      expect(repository.currentMatches.unseenIn(demo.library), isEmpty);
    });

    testWidgets('a few new ones only get the dot', (tester) async {
      await open(
        tester,
        const AppShell(),
        matches: OnlineMatches.none.suggest(
          'music/at-dawn-my-morning-jacket',
          'deezer:album:101',
          DateTime(2026, 12, 20),
        ),
      );
      expect(find.byType(LinksNudgeToast), findsOneWidget);
      expect(find.textContaining('since you last looked'), findsNothing);
      expect(find.byKey(SettingsButton.unseenDotKey), findsOneWidget);
    });
  });

  test('the orange is the theme\'s in both themes', () {
    expect(
      buildTheme(brightness: Brightness.light)
          .extension<LibraryColors>()!
          .differs,
      const Color(0xFFC9611A),
    );
  });
}
