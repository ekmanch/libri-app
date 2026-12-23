import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/preferences/preferences_store.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/features/library/coming_soon_tab.dart';
import 'package:library_app/features/library/library_sort.dart';
import 'package:library_app/features/music/artist_index.dart';
import 'package:library_app/features/music/music_tab.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/settings/entry_view.dart';
import 'package:library_app/main.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('theme and accent changes apply to the whole app at once', (
    tester,
  ) async {
    final text = File(FixtureLibraryRepository.assetPath).readAsStringSync();
    final container = ProviderContainer(
      overrides: [
        // The home shows covers (Library › Home), so the lookups are faked.
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: () async => text),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LibraryApp(),
      ),
    );
    await tester.pumpAndSettle();

    ThemeData theme() => Theme.of(tester.element(find.text('Library').first));
    expect(theme().brightness, Brightness.dark);
    expect(theme().colorScheme.primary, const Color(0xFFA6E3A1));

    const violet = AccentPick(AccentHue.mauve, AccentStrength.vivid);
    container.read(displayPreferencesProvider.notifier).setAccent(violet);
    await tester.pumpAndSettle();
    expect(theme().colorScheme.primary, const Color(0xFFAE8DF9));
    expect(theme().colorScheme.primaryContainer, const Color(0xFFAE8DF9));

    container
        .read(displayPreferencesProvider.notifier)
        .setThemeMode(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(theme().brightness, Brightness.light);
    // Light uses the pick's light value, for main buttons too, with white
    // on a Vivid one.
    expect(theme().colorScheme.primary, const Color(0xFF9970F7));
    expect(theme().colorScheme.primaryContainer, const Color(0xFF9970F7));
    expect(theme().colorScheme.onPrimaryContainer, const Color(0xFFFFFFFF));

    // Any other preference leaves the themes as they are: the app is not
    // built again, and nothing that reads the theme is.
    final before = theme();
    container
        .read(displayPreferencesProvider.notifier)
        .setComingSoonTab(ComingSoonTab.all);
    container
        .read(displayPreferencesProvider.notifier)
        .setView(MediaType.movies, EntryView.grid);
    await tester.pumpAndSettle();
    expect(identical(theme(), before), isTrue);
  });

  test('preferences default to dark and Pastel Green', () {
    const prefs = DisplayPreferences();
    expect(prefs.themeMode, ThemeMode.dark);
    const green = AccentPick(AccentHue.green, AccentStrength.pastel);
    expect(prefs.accent, green);
    expect(prefs.copyWith(themeMode: ThemeMode.light).accent, green);
  });
  final changed = DisplayPreferences(
    themeMode: ThemeMode.light,
    accent: const AccentPick(AccentHue.peach, AccentStrength.vivid),
    viewByType: const {MediaType.movies: EntryView.grid},
    musicViewByTab: const {MusicTab.songs: EntryView.listWithPhotos},
    comingSoonView: EntryView.listWithPhotos,
    homeView: EntryView.text,
    comingSoonTab: ComingSoonTab.discover,
    sortByType: const {MediaType.books: LibrarySort.titleAz},
    filteredSort: LibrarySort.yearNewest,
    artistSort: LibrarySort.titleAz,
    musicArtistsSort: ArtistsSort.mostAlbums,
    musicSortByTab: const {MusicTab.albums: LibrarySort.artistAz},
    upcomingWifiOnly: true,
    hiddenSeriesParts: const {
      'books:dune': {'wikidata:Q7', 'wikidata:Q8'},
    },
    shownSeriesParts: const {
      'books:the lord of the rings': {'wikidata:Q334335'},
    },
    hiddenUpcoming: const {'shows/stranger-things-2016#5', 'games/silksong'},
  );

  test('preferences survive the stored form', () {
    expect(DisplayPreferences.fromJson(changed.toJson()), changed);
    expect(
      DisplayPreferences.fromJson(const DisplayPreferences().toJson()),
      const DisplayPreferences(),
    );
    expect(DisplayPreferences.fromJson(const {}), const DisplayPreferences());
  });

  test('the accent is stored as one id; an older one moves to its closest '
      'color and is written back in the new form', () {
    expect(changed.toJson()['accent'], 'vivid-peach');
    expect(
      const DisplayPreferences(accent: AccentPick.mono).toJson()['accent'],
      'mono',
    );
    final old = DisplayPreferences.fromJson(const {'accent': 'pastel/Sky'});
    expect(old.accent, const AccentPick(AccentHue.teal, AccentStrength.pastel));
    expect(old.toJson()['accent'], 'pastel-teal');
    expect(
      DisplayPreferences.fromJson(const {'accent': 'vivid/Hot pink'}).accent,
      const AccentPick(AccentHue.rose, AccentStrength.pastel),
    );
    // No accent stored, or one nobody knows: Pastel Green.
    expect(
      DisplayPreferences.fromJson(const {}).accent,
      AccentPick.defaultPick,
    );
    expect(
      DisplayPreferences.fromJson(const {'accent': 'vivid/Plaid'}).accent,
      AccentPick.defaultPick,
    );
  });

  test('the music tabs keep their own sorts; Artist, A to Z is theirs', () {
    const prefs = DisplayPreferences();
    expect(prefs.musicArtistsSort, ArtistsSort.nameAz);
    expect(prefs.sortForMusic(MusicTab.albums), LibrarySort.titleAz);
    expect(prefs.sortForMusic(MusicTab.songs), LibrarySort.titleAz);
    final read = DisplayPreferences.fromJson(const {
      'sort': {'movies': 'artistAz'},
      'filtered_sort': 'artistAz',
      'artist_sort': 'artistAz',
      'music_sort': {'songs': 'artistAz', 'artists': 'titleAz'},
    });
    expect(read.sortFor(MediaType.movies), LibrarySort.newestAdded);
    expect(read.filteredSort, prefs.filteredSort);
    expect(read.artistSort, prefs.artistSort);
    expect(read.musicSortByTab, {MusicTab.songs: LibrarySort.artistAz});
    expect(read.sortForMusic(MusicTab.albums), LibrarySort.titleAz);
  });

  test('unknown or broken values fall back to the defaults', () {
    final prefs = DisplayPreferences.fromJson(const {
      'theme': 'sepia',
      'accent': 'vivid/Plaid',
      'view': {'movies': 'carousel', 'podcasts': 'grid', 'books': 'grid'},
      'coming_soon_view': 'carousel',
      // The home has no grid.
      'home_view': 'grid',
      'coming_soon_tab': 'everything',
      'sort': 'titleAz',
      'timeline_default': 'yes',
      'default_platform': 5,
      'hidden_series_parts': {'books:dune': 'wikidata:Q7', 'movies:x': []},
      'hidden_upcoming': 'shows/x#2',
    });
    expect(prefs.themeMode, ThemeMode.dark);
    expect(prefs.hiddenUpcoming, isEmpty);
    expect(prefs.accent, AccentPick.defaultPick);
    expect(prefs.viewByType, {MediaType.books: EntryView.grid});
    expect(prefs.comingSoonView, EntryView.text);
    expect(prefs.homeView, EntryView.listWithPhotos);
    expect(prefs.comingSoonTab, ComingSoonTab.library);
    expect(prefs.sortByType, isEmpty);
    expect(prefs.hiddenSeriesParts, isEmpty);
    expect(prefs.upcomingWifiOnly, isFalse);
    // Broken legacy values are no values.
    expect(prefs.legacy.timelineDefault, isNull);
    expect(prefs.legacy.hasDefaultPlatform, isTrue, reason: 'the key is there');
    expect(prefs.legacy.platform, isNull);
  });

  test('a file from before settings.json keeps its plan and game settings '
      'as legacy values, which are never written back', () {
    final prefs = DisplayPreferences.fromJson(const {
      'timeline_default': true,
      'seasonal_theme_default': false,
      'default_platform': 'Steam Deck',
      'hidden_upcoming': ['games/silksong'],
    });
    expect(prefs.legacy.isEmpty, isFalse);
    expect(prefs.legacy.timelineDefault, isTrue);
    expect(prefs.legacy.seasonalThemeDefault, isFalse);
    expect(prefs.legacy.platform, 'Steam Deck');
    expect(prefs.hiddenUpcoming, {'games/silksong'});
    final json = prefs.toJson();
    expect(json.containsKey('timeline_default'), isFalse);
    expect(json.containsKey('default_platform'), isFalse);
    expect(DisplayPreferences.fromJson(json).legacy.isEmpty, isTrue);
    // A file with none of the keys has nothing to carry over.
    expect(const DisplayPreferences().legacy.isEmpty, isTrue);
    expect(DisplayPreferences.fromJson(const {}).legacy.isEmpty, isTrue);
  });

  test('choosing parts replaces the series\' sets; none removes them', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(displayPreferencesProvider.notifier);
    notifier.setSeriesParts('books:dune', hidden: {'wikidata:Q7'}, shown: {});
    notifier.setSeriesParts('books:berserk', hidden: {'a'}, shown: {'b'});
    notifier.setSeriesParts('books:dune', hidden: {'wikidata:Q8'}, shown: {});
    expect(container.read(displayPreferencesProvider).hiddenSeriesParts, {
      'books:dune': {'wikidata:Q8'},
      'books:berserk': {'a'},
    });
    expect(container.read(displayPreferencesProvider).shownSeriesParts, {
      'books:berserk': {'b'},
    });
    notifier.setSeriesParts('books:dune', hidden: {}, shown: {});
    expect(
      container.read(displayPreferencesProvider).hiddenPartsOf('books:dune'),
      isEmpty,
    );
    expect(container.read(displayPreferencesProvider).hiddenSeriesParts.keys, [
      'books:berserk',
    ]);
  });

  test('every change is saved to the store; the start values are not', () {
    final store = MemoryPreferencesStore();
    final container = ProviderContainer(
      overrides: [
        preferencesStoreProvider.overrideWithValue(store),
        initialDisplayPreferencesProvider.overrideWithValue(changed),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(displayPreferencesProvider.notifier);
    expect(container.read(displayPreferencesProvider), changed);
    expect(store.saved, isEmpty);

    notifier.setView(MediaType.games, EntryView.listWithPhotos);
    expect(
      DisplayPreferences.fromJson(store.saved).viewFor(MediaType.games),
      EntryView.listWithPhotos,
    );
    notifier.setThemeMode(ThemeMode.dark);
    expect(store.saved['theme'], 'dark');
  });
}
