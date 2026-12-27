import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/images/artwork_providers.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/lookup/movie_dates.dart';
import 'package:library_app/data/lookup/series_check.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/release_dates.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/models/series.dart';
import 'package:library_app/dev/fake_images.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/upcoming/creator_lookup.dart';
import 'package:library_app/features/entry/entry_form_screen.dart';
import 'package:library_app/features/entry/entry_details_sheet.dart';
import 'package:library_app/features/entry/new_entry_screen.dart';
import 'package:library_app/features/entry/public_rating_line.dart';
import 'package:library_app/features/entry/series.dart';
import 'package:library_app/features/library/coming_soon_screen.dart';
import 'package:library_app/features/library/coming_soon_tab.dart';
import 'package:library_app/features/library/home_sections.dart';
import 'package:library_app/features/library/open_day.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/settings/entry_view.dart';
import 'package:library_app/widgets/cached_image.dart';
import 'package:library_app/widgets/cover_image.dart';
import 'package:library_app/widgets/cover_placeholder.dart';
import 'package:library_app/widgets/underline_tabs.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump.dart';
import '../../helpers/pump_app.dart';

void main() {
  final today = DateTime(2026, 10, 28);
  setUp(() => seasonClock = () => today);
  tearDown(() => seasonClock = DateTime.now);

  Entry entry(
    String id,
    MediaType type, {
    required String title,
    Released? released,
    String? creator,
    EntryStatus status = EntryStatus.want,
    List<Season>? seasons,
    Series? series,
    String description = '',
  }) => Entry(
    id: id,
    type: type,
    title: title,
    released: released,
    creator: creator,
    status: status,
    added: DateTime(2026, 1, 1),
    seasons: seasons,
    series: series,
    description: description,
  );

  const gollumCover =
      'fake://cover/poster/fake:the-lord-of-the-rings-the-hunt-for-gollum';
  const gollum = UpcomingPart(
    type: MediaType.movies,
    seriesName: 'The Lord of the Rings',
    entryId: 'movies/fellowship',
    title: 'The Lord of the Rings: The Hunt for Gollum',
    released: Released(2027, 12, 17),
    number: 4,
    source: 'fake:the-lord-of-the-rings-the-hunt-for-gollum',
    cover: gollumCover,
  );

  Library library() => Library(
    entries: [
      entry(
        'movies/werwulf',
        MediaType.movies,
        title: 'Werwulf',
        released: const Released(2026, 12, 25),
        creator: 'Robert Eggers',
      ),
      entry(
        'books/winds',
        MediaType.books,
        title: 'The Winds of Winter',
        creator: 'George R. R. Martin',
      ),
      entry(
        'shows/stranger-things',
        MediaType.shows,
        title: 'Stranger Things',
        creator: 'The Duffer Brothers',
        status: EntryStatus.done,
        description: 'A missing boy, a girl with powers, a town upside down.',
        seasons: const [
          Season(season: 1, released: Released(2016), status: EntryStatus.done),
          Season(season: 2, released: Released(2017), status: EntryStatus.done),
          Season(season: 5, released: Released(2026, 11, 26)),
        ],
      ),
      entry(
        'movies/fellowship',
        MediaType.movies,
        title: 'The Fellowship of the Ring',
        released: const Released(2001),
        status: EntryStatus.done,
        series: const Series(name: 'The Lord of the Rings', number: 1),
      ),
      entry(
        'movies/towers',
        MediaType.movies,
        title: 'The Two Towers',
        released: const Released(2002),
        status: EntryStatus.done,
        series: const Series(name: 'The Lord of the Rings', number: 2),
      ),
    ],
  );

  /// The page opens on the tab last picked: [tab] is that preference.
  DisplayPreferences on(ComingSoonTab tab) =>
      DisplayPreferences(comingSoonTab: tab);

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    ComingSoonTab tab = ComingSoonTab.library,
    DisplayPreferences? prefs,
  }) => pumpApp(
    tester,
    const ComingSoonScreen(),
    library: library(),
    prefs: prefs ?? on(tab),
    lookupOverrides: fakeLookupOverrides(
      upcomingParts: MemoryUpcomingPartsStore(const [gollum]),
    ),
  );

  UnderlineTabs<ComingSoonTab> tabBar(WidgetTester tester) =>
      tester.widget(find.byType(UnderlineTabs<ComingSoonTab>));

  /// The tabs as they read, "Library 2 · Discover 2 · All 4".
  String tabs(WidgetTester tester) =>
      [for (final tab in tabBar(tester).tabs) '${tab.label} ${tab.count}']
          .join(' · ');

  ComingSoonTab selected(WidgetTester tester) => tabBar(tester).selected;

  Finder row(String title) =>
      find.ancestor(of: find.text(title), matching: find.byType(HomeRow));

  Finder cover(String? url) =>
      find.byWidgetPredicate((w) => w is CachedImage && w.url == url);

  testWidgets('Library lists what the owner wants, by month', (tester) async {
    await pump(tester);
    expect(find.text('Coming soon'), findsOneWidget);
    expect(tabs(tester), 'Library 2 · Discover 2 · All 4');
    expect(selected(tester), ComingSoonTab.library);
    expect(isSelected(tester, find.text('Library')), isTrue);
    expect(isSelected(tester, find.text('Discover')), isFalse);
    // No line under the title, and no paragraph under the tabs.
    expect(find.textContaining('in your library'), findsNothing);
    expect(find.text('DECEMBER'), findsOneWidget);
    expect(find.text('Werwulf'), findsOneWidget);
    expect(find.text('Movie · Robert Eggers'), findsOneWidget);
    expect(find.text('Dec 25'), findsOneWidget);
    expect(find.text('DATE NOT SET'), findsOneWidget);
    expect(find.text('The Winds of Winter'), findsOneWidget);
    expect(find.text('Date not set'), findsOneWidget);
    // Not wanted: under Discover and All.
    expect(find.text('Stranger Things'), findsNothing);
    expect(find.text('The Hunt for Gollum'), findsNothing);
    expect(find.text('Want'), findsNothing);
    expect(find.text('Add'), findsNothing);

    // A wanted row opens the entry's details.
    await tester.tap(row('Werwulf'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryDetailsSheet), findsOneWidget);
  });

  testWidgets('Discover lists what is not wanted, each with Add', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    expect(selected(tester), ComingSoonTab.discover);
    expect(find.text('NOVEMBER'), findsOneWidget);
    expect(find.text('Stranger Things'), findsOneWidget);
    expect(find.text('Show · Season 5'), findsOneWidget);
    expect(find.text('Nov 26'), findsOneWidget);
    expect(find.text('DECEMBER 2027'), findsOneWidget);
    expect(find.text('The Hunt for Gollum'), findsOneWidget);
    expect(find.text('Movie · The Lord of the Rings'), findsOneWidget);
    expect(find.text('Dec 17, 2027'), findsOneWidget);
    // Nothing the owner wants.
    expect(find.text('Werwulf'), findsNothing);
    expect(find.text('The Winds of Winter'), findsNothing);
    expect(find.text('DATE NOT SET'), findsNothing);
    expect(find.text('Want'), findsNothing);
    expect(find.text('Add'), findsNWidgets(2));
    // No explanatory paragraph.
    expect(find.textContaining('Tap one to add it'), findsNothing);

    // An Add row opens the add sheet.
    await tester.tap(row('The Hunt for Gollum'));
    await tester.pumpAndSettle();
    expect(find.byType(UpcomingAddSheet), findsOneWidget);
  });

  testWidgets('a title that is out says so, first, in the success color, and '
      'leaves after a month', (tester) async {
    var day = DateTime(2026, 11, 26);
    seasonClock = () => day;
    final container = await pump(tester, tab: ComingSoonTab.discover);
    expect(find.text('OUT NOW'), findsOneWidget);
    expect(find.text('NOVEMBER'), findsNothing);
    final label = tester.widget<Text>(find.text('Out Nov 26'));
    final colors = LibraryColors.of(tester.element(find.text('Out Nov 26')));
    expect(label.style!.color, colors.success);
    expect(tabs(tester), 'Library 2 · Discover 2 · All 4');

    // The sheet says it too.
    await tester.tap(row('Stranger Things'));
    await tester.pumpAndSettle();
    expect(find.text('OUT NOW · SHOW'), findsOneWidget);
    expect(find.text('Out Nov 26'), findsNWidgets(2));
    // With the show's public rating, as in its details.
    expect(find.byType(PublicRatingLine), findsOneWidget);
    Navigator.of(tester.element(find.byType(UpcomingAddSheet))).pop();
    await tester.pumpAndSettle();

    // Left open for a month: what is out by then goes when the day is
    // refreshed, as on each return to the foreground.
    day = DateTime(2026, 12, 27);
    container.read(openDayProvider.notifier).refresh();
    await tester.pumpAndSettle();
    expect(find.text('Stranger Things'), findsNothing);
    // Werwulf, wanted, came out two days before: thirty days of its own.
    expect(tabs(tester), 'Library 2 · Discover 1 · All 3');
  });

  testWidgets('All lists both, each with Want or Add', (tester) async {
    await pump(tester);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(selected(tester), ComingSoonTab.all);
    expect(find.text('NOVEMBER'), findsOneWidget);
    expect(find.text('DECEMBER'), findsOneWidget);
    expect(find.text('DECEMBER 2027'), findsOneWidget);
    expect(find.text('Want'), findsNWidgets(2));
    expect(find.text('Add'), findsNWidgets(2));
    // The order on screen: the rows by date, undated last.
    final titles = tester
        .widgetList<HomeRow>(find.byType(HomeRow))
        .map((r) => r.row.title)
        .toList();
    expect(titles, [
      'Stranger Things',
      'Werwulf',
      'The Hunt for Gollum',
      'The Winds of Winter',
    ]);
  });

  testWidgets('the tab picked is remembered', (tester) async {
    final container = await pump(tester);
    ComingSoonTab stored() =>
        container.read(displayPreferencesProvider).comingSoonTab;
    expect(stored(), ComingSoonTab.library);
    // Library to All passes Discover on the way: it is never picked.
    final seen = <ComingSoonTab>[];
    container.listen(
      displayPreferencesProvider.select((p) => p.comingSoonTab),
      (_, tab) => seen.add(tab),
    );
    await tester.tap(find.text('All'));
    // Shown as selected at once; written when the pages come to rest.
    await tester.pump();
    expect(selected(tester), ComingSoonTab.all);
    expect(seen, isEmpty);
    await tester.pumpAndSettle();
    expect(seen, [ComingSoonTab.all]);
    expect(find.text('Want'), findsNWidgets(2));

    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    expect(stored(), ComingSoonTab.discover);
  });

  testWidgets('opens on the tab last picked', (tester) async {
    await pump(tester, tab: ComingSoonTab.discover);
    expect(selected(tester), ComingSoonTab.discover);
    expect(isSelected(tester, find.text('Discover')), isTrue);
    expect(find.text('Stranger Things'), findsOneWidget);
    expect(find.text('Werwulf'), findsNothing);
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Werwulf'), findsOneWidget);
    expect(find.text('Stranger Things'), findsNothing);
  });

  testWidgets('a swipe builds nothing again and saves nothing on the way', (
    tester,
  ) async {
    final container = await pump(tester);
    final saved = <ComingSoonTab>[];
    container.listen(
      displayPreferencesProvider.select((p) => p.comingSoonTab),
      (_, tab) => saved.add(tab),
    );
    double line() => tester.getRect(find.byKey(UnderlineTabs.lineKey)).left;
    final tabsLeft = tester.getRect(find.byType(PageView)).left + 20;
    final third = (360 - 40) / 3;
    expect(line(), moreOrLessEquals(tabsLeft));
    final werwulf = tester.widget<HomeRow>(row('Werwulf'));
    final screen = tester.element(find.byType(ComingSoonScreen));
    var builds = 0;
    void count(Element element) {
      if (element.dirty) builds++;
    }

    // The finger past halfway, still down: the line has moved with it and
    // Discover reads as selected, but the screen was not built again and
    // the preference is untouched.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      count(screen);
      await tester.pump();
    }
    expect(line(), greaterThan(tabsLeft + third / 2));
    expect(line(), lessThan(tabsLeft + third));
    expect(selected(tester), ComingSoonTab.discover);
    expect(builds, 0);
    expect(saved, isEmpty);

    // Let go: the page comes to rest on Discover, the line under it, and
    // only now is the tab remembered.
    await gesture.up();
    await tester.pumpAndSettle();
    expect(line(), moreOrLessEquals(tabsLeft + third));
    expect(saved, [ComingSoonTab.discover]);
    expect(find.text('Stranger Things'), findsOneWidget);

    // Back on Library: the page as it was left, not a new one.
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(selected(tester), ComingSoonTab.library);
    expect(identical(tester.widget<HomeRow>(row('Werwulf')), werwulf), isTrue);
  });

  testWidgets('a swipe moves between the tabs', (tester) async {
    final container = await pump(tester);
    expect(selected(tester), ComingSoonTab.library);
    expect(find.text('Stranger Things'), findsNothing);

    // Left: Discover, with the Add rows, then All.
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(selected(tester), ComingSoonTab.discover);
    expect(find.text('Stranger Things'), findsOneWidget);
    expect(find.text('Werwulf'), findsNothing);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(selected(tester), ComingSoonTab.all);
    expect(find.text('Werwulf'), findsOneWidget);
    // Remembered like a tap.
    expect(
      container.read(displayPreferencesProvider).comingSoonTab,
      ComingSoonTab.all,
    );

    // Nothing past the ends; right goes back to Library.
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(selected(tester), ComingSoonTab.all);
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(selected(tester), ComingSoonTab.library);
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(selected(tester), ComingSoonTab.library);
  });

  testWidgets(
    'an Add row opens the add sheet; Add to library sets a season Want',
    (tester) async {
      final container = await pump(tester, tab: ComingSoonTab.all);
      await tester.tap(row('Stranger Things'));
      await tester.pumpAndSettle();
      expect(find.byType(UpcomingAddSheet), findsOneWidget);
      expect(find.text('SHOW · NOV 26'), findsOneWidget);
      expect(find.text('Stranger Things, Season 5'), findsOneWidget);
      // The creator's line, and under the title on the placeholder cover.
      expect(find.text('The Duffer Brothers'), findsNWidgets(2));
      expect(
        find.text('A missing boy, a girl with powers, a town upside down.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Why it’s here: Stranger Things is in your library; '
          'seasons 1 and 2 are Done.',
        ),
        findsOneWidget,
      );
      expect(find.text(UpcomingAddSheet.note), findsOneWidget);

      await tester.tap(find.text('Add to library'));
      await tester.pumpAndSettle();
      expect(find.byType(UpcomingAddSheet), findsNothing);
      final show = container
          .read(libraryProvider)
          .value!
          .entryById('shows/stranger-things')!;
      expect(
        show.seasons!.singleWhere((s) => s.season == 5).status,
        EntryStatus.want,
      );
      // The season moved from Discover to Library.
      expect(tabs(tester), 'Library 3 · Discover 1 · All 4');
      expect(find.text('Want'), findsNWidgets(3));
      expect(find.text('Add'), findsOneWidget);
    },
  );

  testWidgets('Add to library on a part starts a new entry for it', (
    tester,
  ) async {
    await pump(tester, tab: ComingSoonTab.discover);
    await tester.tap(row('The Hunt for Gollum'));
    await tester.pumpAndSettle();
    expect(find.text('MOVIE · DEC 17, 2027'), findsOneWidget);
    expect(
      find.text('The Lord of the Rings: The Hunt for Gollum'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Why it’s here: Part 4 of The Lord of the Rings; '
        'parts 1 and 2 are in your library.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Add to library'));
    await tester.pumpAndSettle();
    // The part has a lookup id, so the form opens prefilled from it, as
    // Want; nothing is looked up again by hand.
    expect(find.byType(NewEntryScreen), findsNothing);
    expect(find.byType(EntryFormScreen), findsOneWidget);
    expect(
      find.widgetWithText(
        TextField,
        'The Lord of the Rings: The Hunt for Gollum',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'the sheet shows the cover the check recorded, fetched when it opens, '
    'and the form starts with it',
    (tester) async {
      final container = await pump(tester, tab: ComingSoonTab.discover);
      final fetcher = container.read(imageFetcherProvider) as FakeImageFetcher;
      // The list is text rows: nothing is fetched for it.
      expect(fetcher.fetched, isEmpty);
      await tester.tap(row('The Hunt for Gollum'));
      await tester.pumpAndSettle();
      expect(cover(gollumCover), findsOneWidget);
      // The fake fetcher writes the file off the frame clock.
      for (var i = 0; i < 40 && find.byType(Image).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(fetcher.fetched, [gollumCover]);
      expect(find.byType(Image), findsOneWidget);

      await tester.tap(find.text('Add to library'));
      await tester.pumpAndSettle();
      expect(find.byType(EntryFormScreen), findsOneWidget);
      // The same image, already on the device: not fetched again.
      expect(cover(gollumCover), findsOneWidget);
      expect(fetcher.fetched, [gollumCover]);
    },
  );

  testWidgets('a part without a lookup id is looked up by its title', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ComingSoonScreen(),
      library: library(),
      prefs: on(ComingSoonTab.discover),
      lookupOverrides: fakeLookupOverrides(
        upcomingParts: MemoryUpcomingPartsStore(const [
          UpcomingPart(
            type: MediaType.movies,
            seriesName: 'The Lord of the Rings',
            entryId: 'movies/fellowship',
            title: 'The Lord of the Rings: The War of the Rohirrim',
            released: Released(2027, 6),
            number: 3,
          ),
        ]),
      ),
    );
    await tester.tap(row('The War of the Rohirrim'));
    await tester.pumpAndSettle();
    // No cover recorded yet: the placeholder, and nothing fetched.
    expect(cover(null), findsOneWidget);
    expect(find.byType(CoverPlaceholder), findsOneWidget);
    await tester.tap(find.text('Add to library'));
    await tester.pumpAndSettle();
    expect(find.byType(NewEntryScreen), findsOneWidget);
  });

  testWidgets('a followed creator\'s release is an Add row; the form opens '
      'prefilled; Not interested hides it through the settings', (
    tester,
  ) async {
    final found = FoundRelease(
      kind: FollowKind.artists,
      creatorId: 'alice in chains',
      creatorName: 'Alice in Chains',
      match: const LookupMatch(
        type: MediaType.music,
        title: 'Rainier Fog II',
        source: 'fake:aic-next',
        released: Released(2026, 11, 20),
        creator: 'Alice in Chains',
        description: 'The eighth album.',
      ),
      foundOn: DateTime(2026, 10, 28),
    );
    final container = await pumpApp(
      tester,
      const ComingSoonScreen(),
      library: library(),
      prefs: on(ComingSoonTab.discover),
      lookupOverrides: fakeLookupOverrides(
        upcomingParts: MemoryUpcomingPartsStore(const [gollum]),
        foundReleases: MemoryFoundReleaseStore([found]),
      ),
    );
    expect(tabs(tester), 'Library 2 · Discover 3 · All 5');
    expect(find.text('Rainier Fog II'), findsOneWidget);
    expect(find.text('Music · Alice in Chains'), findsOneWidget);
    expect(find.text('Nov 20'), findsOneWidget);
    await tester.tap(row('Rainier Fog II'));
    await tester.pumpAndSettle();
    expect(find.text('MUSIC · NOV 20'), findsOneWidget);
    expect(
      find.text(
        'Why it’s here: A new album by Alice in Chains, whom you follow.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Add to library'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryFormScreen), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Rainier Fog II'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    await tester.tap(row('Rainier Fog II'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not interested'));
    await tester.pumpAndSettle();
    expect(row('Rainier Fog II'), findsNothing);
    Future<Set<String>> hidden() async =>
        (await container.read(libraryRepositoryProvider).loadSettings())
            .notInterested;
    expect(await hidden(), {'fake:aic-next'});
    expect(find.text("Rainier Fog II won't show again"), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(row('Rainier Fog II'), findsOneWidget);
    expect(await hidden(), isEmpty);
  });

  testWidgets('Unfollow takes away what was found for them, and Undo brings '
      'it back', (tester) async {
    final container = await pump(tester, tab: ComingSoonTab.discover);
    await tester.tap(row('The Hunt for Gollum'));
    await tester.pumpAndSettle();
    // Not out: no rating.
    expect(find.byType(PublicRatingLine), findsNothing);
    final unfollow = find.text('Unfollow The Lord of the Rings');
    expect(unfollow, findsOneWidget);
    // Above Not interested, apart from it.
    expect(
      tester.getBottomLeft(unfollow).dy,
      lessThan(tester.getTopLeft(find.text('Not interested')).dy - 20),
    );
    await tester.tap(unfollow);
    await tester.pumpAndSettle();
    expect(row('The Hunt for Gollum'), findsNothing);
    expect(find.text('Unfollowed The Lord of the Rings'), findsOneWidget);
    Future<AppSettings> settings() =>
        container.read(libraryRepositoryProvider).loadSettings();
    expect((await settings()).unfollowedOf(FollowKind.series), {
      'movies/lordoftherings',
    });
    expect((await settings()).notInterested, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(row('The Hunt for Gollum'), findsOneWidget);
    expect((await settings()).unfollowedOf(FollowKind.series), isEmpty);
  });

  testWidgets('a wanted title that is out stays for thirty days, with Hide '
      'from Coming soon on a long press', (tester) async {
    var day = DateTime(2026, 12, 25);
    seasonClock = () => day;
    final container = await pump(tester);
    expect(find.text('OUT NOW'), findsOneWidget);
    expect(find.text('Out Dec 25'), findsOneWidget);
    expect(tabs(tester), startsWith('Library 2 · '));

    // Only an out title has the sheet.
    HomeRow rowOf(String title) => tester
        .widgetList<HomeRow>(find.byType(HomeRow))
        .firstWhere((r) => r.row.title == title);
    expect(rowOf('The Winds of Winter').onLongPress, isNull);
    expect(rowOf('Werwulf').onLongPress, isNotNull);
    await tester.longPress(row('Werwulf'));
    await tester.pumpAndSettle();
    expect(find.text('Movie · Out Dec 25 · Want'), findsOneWidget);
    expect(find.text('Open details'), findsOneWidget);
    expect(find.text('Mark as done'), findsOneWidget);
    await tester.tap(find.text('Hide from Coming soon'));
    await tester.pumpAndSettle();
    expect(row('Werwulf'), findsNothing);
    expect(find.text('Werwulf hidden from Coming soon'), findsOneWidget);
    final repository = container.read(libraryRepositoryProvider);
    expect((await repository.loadSettings()).hiddenReleased, {
      'movies/werwulf',
    });
    // It stays in the library as Want.
    final entry = (await repository.load()).entryById('movies/werwulf')!;
    expect(entry.status, EntryStatus.want);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(row('Werwulf'), findsOneWidget);
    expect((await repository.loadSettings()).hiddenReleased, isEmpty);

    // Listed through the 29th day after, gone on the 30th.
    day = DateTime(2027, 1, 23);
    container.read(openDayProvider.notifier).refresh();
    await tester.pumpAndSettle();
    expect(row('Werwulf'), findsOneWidget);
    day = DateTime(2027, 1, 24);
    container.read(openDayProvider.notifier).refresh();
    await tester.pumpAndSettle();
    expect(row('Werwulf'), findsNothing);
  });

  testWidgets('Mark as done takes an out title off the list', (tester) async {
    seasonClock = () => DateTime(2026, 12, 27);
    final container = await pump(tester);
    await tester.longPress(row('Werwulf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as done'));
    await tester.pumpAndSettle();
    expect(row('Werwulf'), findsNothing);
    final library = await container.read(libraryRepositoryProvider).load();
    expect(library.entryById('movies/werwulf')!.status, EntryStatus.done);
  });

  testWidgets('an actor is off by default: only a ticked one is unfollowed', (
    tester,
  ) async {
    final found = FoundRelease(
      kind: FollowKind.actors,
      creatorId: 'elijah wood',
      creatorName: 'Elijah Wood',
      match: const LookupMatch(
        type: MediaType.movies,
        title: 'The Long Night',
        source: 'fake:long-night',
        released: Released(2026, 10, 20),
      ),
      foundOn: DateTime(2026, 10, 28),
    );
    for (final ticked in [true, false]) {
      await pumpApp(
        tester,
        ComingSoonScreen(key: ValueKey(ticked)),
        library: library(),
        prefs: on(ComingSoonTab.discover),
        settings: AppSettings(
          followed: {
            if (ticked) FollowKind.actors: {'elijah wood'},
          },
        ),
        lookupOverrides: fakeLookupOverrides(
          foundReleases: MemoryFoundReleaseStore([found]),
        ),
      );
      expect(row('The Long Night'), ticked ? findsOneWidget : findsNothing);
    }
  });

  group('a movie with both dates known', () {
    final found = FoundRelease(
      kind: FollowKind.directors,
      creatorId: 'clint-eastwood',
      creatorName: 'Clint Eastwood',
      match: const LookupMatch(
        type: MediaType.movies,
        title: 'The Last Round',
        source: 'fake:last-round',
        released: Released(2026, 12, 18),
        creator: 'Clint Eastwood',
      ),
      foundOn: DateTime(2026, 10, 28),
    );
    const dates = MovieDates(
      cinema: Released(2026, 12, 18),
      digital: Released(2027, 2),
    );
    Future<void> open(WidgetTester tester, ReleaseDates setting) async {
      await pumpApp(
        tester,
        const ComingSoonScreen(),
        library: library(),
        prefs: on(ComingSoonTab.discover),
        settings: AppSettings(releaseDates: setting),
        lookupOverrides: fakeLookupOverrides(
          foundReleases: MemoryFoundReleaseStore([found]),
          movieDates: MemoryMovieDateStore({'fake:last-round': dates}),
        ),
      );
    }

    testWidgets('shows both in the add sheet under Both', (tester) async {
      await open(tester, ReleaseDates.both);
      expect(find.text('Dec 18'), findsOneWidget);
      await tester.tap(row('The Last Round'));
      await tester.pumpAndSettle();
      expect(find.text('MOVIE · DEC 18'), findsOneWidget);
      expect(find.text('In cinemas Dec 18 · Digital Feb 2027'), findsOneWidget);
    });

    testWidgets('is listed by the digital date under Digital', (tester) async {
      await open(tester, ReleaseDates.digital);
      expect(find.text('Feb 2027'), findsOneWidget);
      expect(find.text('FEBRUARY 2027'), findsOneWidget);
      await tester.tap(row('The Last Round'));
      await tester.pumpAndSettle();
      expect(find.text('MOVIE · FEB 2027'), findsOneWidget);
      expect(find.textContaining('In cinemas'), findsNothing);
    });
  });

  testWidgets('Not interested hides the row: a part through its series', (
    tester,
  ) async {
    final container = await pump(tester, tab: ComingSoonTab.discover);
    await tester.tap(row('The Hunt for Gollum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not interested'));
    await tester.pumpAndSettle();
    expect(find.text('The Hunt for Gollum'), findsNothing);
    expect(tabs(tester), 'Library 2 · Discover 1 · All 3');
    expect(
      container
          .read(displayPreferencesProvider)
          .hiddenPartsOf(seriesKey(MediaType.movies, 'The Lord of the Rings')),
      {'fake:the-lord-of-the-rings-the-hunt-for-gollum'},
    );

    await tester.tap(row('Stranger Things'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not interested'));
    await tester.pumpAndSettle();
    expect(find.text('Stranger Things'), findsNothing);
    expect(tabs(tester), 'Library 2 · Discover 0 · All 2');
    expect(find.text(ComingSoonScreen.emptyDiscover), findsOneWidget);
    expect(
      (await container.read(libraryRepositoryProvider).loadSettings())
          .notInterested,
      {
        'fake:the-lord-of-the-rings-the-hunt-for-gollum',
        'shows/stranger-things#5',
      },
    );
  });

  testWidgets(
    'the view menu offers Text and List with covers, remembered for the page',
    (tester) async {
      final container = await pump(tester, tab: ComingSoonTab.all);
      final fetcher = container.read(imageFetcherProvider) as FakeImageFetcher;
      expect(find.byType(CoverPlaceholder), findsNothing);
      await tester.tap(find.byTooltip('Change view'));
      await tester.pumpAndSettle();
      expect(find.text('Text'), findsOneWidget);
      expect(find.text('List with covers'), findsOneWidget);
      expect(find.text('Grid with covers'), findsNothing);

      await tester.tap(find.text('List with covers'));
      await tester.pumpAndSettle();
      expect(
        container.read(displayPreferencesProvider).comingSoonView,
        EntryView.listWithPhotos,
      );
      // A wanted row has the entry's cover, an Add row the one the check
      // recorded, both fetched now that they are on screen; a title without
      // art yet shows the placeholder with no text on it, in the color
      // picked from its id and not the type's.
      expect(find.byType(CoverImage), findsNWidgets(3));
      expect(cover(gollumCover), findsOneWidget);
      expect(find.byType(CoverPlaceholder), findsWidgets);
      for (final tile in tester.widgetList<CoverPlaceholder>(
        find.byType(CoverPlaceholder),
      )) {
        expect(tile.text, CoverPlaceholderText.none);
      }
      expect(
        find.descendant(
          of: find.byType(CoverPlaceholder),
          matching: find.byType(Text),
        ),
        findsNothing,
      );
      for (var i = 0; i < 40 && !fetcher.fetched.contains(gollumCover); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(fetcher.fetched, contains(gollumCover));

      // The other tabs use the same view.
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      expect(find.byType(CoverImage), findsNWidgets(2));
      expect(find.text('The Winds of Winter'), findsOneWidget);

      // Back to text: no covers, nothing more fetched.
      final fetched = fetcher.fetched.length;
      await tester.tap(find.byTooltip('Change view'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Text'));
      await tester.pumpAndSettle();
      expect(find.byType(CoverImage), findsNothing);
      expect(find.byType(CoverPlaceholder), findsNothing);
      expect(fetcher.fetched.length, fetched);
      expect(
        container.read(displayPreferencesProvider).comingSoonView,
        EntryView.text,
      );
    },
  );

  testWidgets('opens in the remembered view', (tester) async {
    await pump(
      tester,
      prefs: const DisplayPreferences(comingSoonView: EntryView.listWithPhotos),
    );
    expect(find.byType(CoverImage), findsNWidgets(2));
    final tile = tester.widget<CoverPlaceholder>(
      find.byType(CoverPlaceholder).first,
    );
    expect(tile.width, 44);
  });

  testWidgets('says when nothing is coming', (tester) async {
    await pumpApp(
      tester,
      const ComingSoonScreen(),
      library: Library(
        entries: [
          entry(
            'movies/old',
            MediaType.movies,
            title: 'Old',
            released: const Released(1999),
            status: EntryStatus.done,
          ),
        ],
      ),
    );
    expect(tabs(tester), 'Library 0 · Discover 0 · All 0');
    expect(find.text(ComingSoonScreen.emptyLibrary), findsOneWidget);
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    expect(find.text(ComingSoonScreen.emptyDiscover), findsOneWidget);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text(ComingSoonScreen.emptyAll), findsOneWidget);
  });
}
