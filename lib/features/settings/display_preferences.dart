import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/entry.dart';
import '../../data/preferences/preferences_store.dart';
import '../../data/models/media_type.dart';
import '../../data/models/entry_kind.dart';
import '../../theme/app_theme.dart';
import '../library/coming_soon_tab.dart';
import '../library/library_sort.dart';
import '../music/artist_index.dart';
import '../music/music_tab.dart';
import 'entry_view.dart';

/// Display choices that live on the device, never in `library.json`. They
/// are saved through a [PreferencesStore] whenever one changes.
@immutable
class DisplayPreferences {
  const DisplayPreferences({
    this.themeMode = ThemeMode.dark,
    this.accent = AccentPick.defaultPick,
    this.viewByType = const {},
    this.musicViewByTab = const {},
    this.comingSoonView = EntryView.text,
    this.homeView = EntryView.listWithPhotos,
    this.comingSoonTab = ComingSoonTab.library,
    this.sortByType = const {},
    this.filteredSort = LibrarySort.newestAdded,
    this.artistSort = LibrarySort.yearOldest,
    this.musicArtistsSort = ArtistsSort.nameAz,
    this.musicSortByTab = const {},
    this.hiddenSeriesParts = const {},
    this.shownSeriesParts = const {},
    this.hiddenUpcoming = const {},
    this.upcomingWifiOnly = false,
    this.justReleasedOnHome = true,
    this.notifyReleases = true,
    this.notificationsAsked = false,
    this.legacy = const LegacySettings(),
  });

  final ThemeMode themeMode;
  final AccentPick accent;

  /// View per type; missing means [EntryView.text]. Music is remembered
  /// per tab instead, in [musicViewByTab].
  final Map<MediaType, EntryView> viewByType;

  /// View per music tab (Library › Music: artists, text view); missing means
  /// [EntryView.text].
  final Map<MusicTab, EntryView> musicViewByTab;

  /// The view of Library › Coming soon (Coming soon: list with covers),
  /// remembered for that page on its own; Text or List with covers, never
  /// the grid. Its three tabs use it; the home has its own, [homeView].
  final EntryView comingSoonView;

  /// The view of Library › Home (Home: view menu), remembered for the home
  /// on its own: List with covers (the default) or Text, never the grid. Its
  /// three sections follow it.
  final EntryView homeView;

  /// The views the home offers, in the order of its menu.
  static const homeViews = [EntryView.listWithPhotos, EntryView.text];

  /// The tab of Library › Coming soon last picked (Coming soon: Library tab,
  /// the default), which the page opens on.
  final ComingSoonTab comingSoonTab;

  /// Sort per type's "See all" screen; missing means newest added.
  final Map<MediaType, LibrarySort> sortByType;

  /// Sort of the filtered results on the library home.
  final LibrarySort filteredSort;

  /// Order of the albums and songs on an artist's screen (Music › Artist, text
  /// view).
  final LibrarySort artistSort;

  /// Order of the music list's Artists tab (Library › Music: sort menu,
  /// artists).
  final ArtistsSort musicArtistsSort;

  /// Sort of the music list's Albums and Songs tabs, each remembered on its
  /// own (Library › Music: sort menu, albums and songs); missing means
  /// title, A to Z.
  final Map<MusicTab, LibrarySort> musicSortByTab;

  /// The parts not in the library that the owner chose not to see, per
  /// series (Library › Series page: choose what to show): the series'
  /// [seriesKey] to the parts' lookup ids. A series with none is left out.
  final Map<String, Set<String>> hiddenSeriesParts;

  /// The parts the automatic rules count as extras that the owner chose to
  /// see after all (Library › Book series after the automatic rules), in
  /// the same form.
  final Map<String, Set<String>> shownSeriesParts;

  /// The rows of Library › Coming soon: Discover tab that the
  /// owner marked Not interested, by [UpcomingItem.id]: an entry's id, or
  /// `"<entry id>#<season>"` for a show's season. Parts of a series are
  /// hidden through [hiddenSeriesParts] instead.
  final Set<String> hiddenUpcoming;

  /// Only on Wi-Fi (Settings › Upcoming releases): the scheduled checks
  /// skip a day on mobile data. About this phone, so kept here.
  final bool upcomingWifiOnly;

  /// Show on Home (Settings › Upcoming releases › When something comes
  /// out): the Just released card on Home. Per device, on by default.
  final bool justReleasedOnHome;

  /// Notify me, in the same group: a notification on the day something
  /// wanted comes out. Per device, on by default.
  final bool notifyReleases;

  /// Whether Android's notification permission has been asked for: it is
  /// asked once, the first time a notification could come.
  final bool notificationsAsked;

  /// Values read from a `preferences.json` written before `settings.json`
  /// existed, to be carried over into the synced settings once
  /// (`carryOverLegacySettings`); never written back.
  final LegacySettings legacy;

  Set<String> hiddenPartsOf(String seriesKey) =>
      hiddenSeriesParts[seriesKey] ?? const {};

  Set<String> shownPartsOf(String seriesKey) =>
      shownSeriesParts[seriesKey] ?? const {};

  EntryView viewFor(MediaType type) => viewByType[type] ?? EntryView.text;

  EntryView viewForMusic(MusicTab tab) => musicViewByTab[tab] ?? EntryView.text;

  /// The view that decides whether an entry's details show images: its
  /// type's view, or for music the Albums or Songs tab's.
  EntryView viewForEntry(Entry entry) => switch (entry.type) {
    MediaType.music => viewForMusic(
      entry.kind == EntryKind.song ? MusicTab.songs : MusicTab.albums,
    ),
    _ => viewFor(entry.type),
  };

  LibrarySort sortFor(MediaType type) =>
      sortByType[type] ?? LibrarySort.newestAdded;

  /// The sort of the Albums or the Songs tab.
  LibrarySort sortForMusic(MusicTab tab) =>
      musicSortByTab[tab] ?? LibrarySort.titleAz;

  DisplayPreferences copyWith({
    ThemeMode? themeMode,
    AccentPick? accent,
    Map<MediaType, EntryView>? viewByType,
    Map<MusicTab, EntryView>? musicViewByTab,
    EntryView? comingSoonView,
    EntryView? homeView,
    ComingSoonTab? comingSoonTab,
    Map<MediaType, LibrarySort>? sortByType,
    LibrarySort? filteredSort,
    LibrarySort? artistSort,
    ArtistsSort? musicArtistsSort,
    Map<MusicTab, LibrarySort>? musicSortByTab,
    Map<String, Set<String>>? hiddenSeriesParts,
    Map<String, Set<String>>? shownSeriesParts,
    Set<String>? hiddenUpcoming,
    bool? upcomingWifiOnly,
    bool? justReleasedOnHome,
    bool? notifyReleases,
    bool? notificationsAsked,
    LegacySettings? legacy,
  }) => DisplayPreferences(
    themeMode: themeMode ?? this.themeMode,
    accent: accent ?? this.accent,
    viewByType: viewByType ?? this.viewByType,
    musicViewByTab: musicViewByTab ?? this.musicViewByTab,
    comingSoonView: comingSoonView ?? this.comingSoonView,
    homeView: homeView ?? this.homeView,
    comingSoonTab: comingSoonTab ?? this.comingSoonTab,
    sortByType: sortByType ?? this.sortByType,
    filteredSort: filteredSort ?? this.filteredSort,
    artistSort: artistSort ?? this.artistSort,
    musicArtistsSort: musicArtistsSort ?? this.musicArtistsSort,
    musicSortByTab: musicSortByTab ?? this.musicSortByTab,
    hiddenSeriesParts: hiddenSeriesParts ?? this.hiddenSeriesParts,
    shownSeriesParts: shownSeriesParts ?? this.shownSeriesParts,
    hiddenUpcoming: hiddenUpcoming ?? this.hiddenUpcoming,
    upcomingWifiOnly: upcomingWifiOnly ?? this.upcomingWifiOnly,
    justReleasedOnHome: justReleasedOnHome ?? this.justReleasedOnHome,
    notifyReleases: notifyReleases ?? this.notifyReleases,
    notificationsAsked: notificationsAsked ?? this.notificationsAsked,
    legacy: legacy ?? this.legacy,
  );

  /// The stored form. Enums are written by name and the accent by its id,
  /// so reordering an enum never changes a saved choice.
  Map<String, Object?> toJson() => {
    'version': 1,
    'theme': themeMode.name,
    'accent': accent.id,
    'view': {for (final e in viewByType.entries) e.key.name: e.value.name},
    'music_view': {
      for (final e in musicViewByTab.entries) e.key.name: e.value.name,
    },
    'coming_soon_view': comingSoonView.name,
    'home_view': homeView.name,
    'coming_soon_tab': comingSoonTab.name,
    'sort': {for (final e in sortByType.entries) e.key.name: e.value.name},
    'filtered_sort': filteredSort.name,
    'artist_sort': artistSort.name,
    'music_artists_sort': musicArtistsSort.name,
    'music_sort': {
      for (final e in musicSortByTab.entries) e.key.name: e.value.name,
    },
    'hidden_series_parts': _partsJson(hiddenSeriesParts),
    'shown_series_parts': _partsJson(shownSeriesParts),
    'hidden_upcoming': [...hiddenUpcoming]..sort(),
    'upcoming_wifi_only': upcomingWifiOnly,
    'just_released_on_home': justReleasedOnHome,
    'notify_releases': notifyReleases,
    'notifications_asked': notificationsAsked,
    // The legacy values are read from an older file and never written: once
    // carried over they are gone.
  };

  static Map<String, List<String>> _partsJson(Map<String, Set<String>> parts) =>
      {
        for (final e in parts.entries) e.key: [...e.value]..sort(),
      };

  static Map<String, Set<String>> _partsFromJson(Object? raw) => {
    if (raw is Map)
      for (final MapEntry(:key, :value) in raw.entries)
        if (key is String && value is List && value.isNotEmpty)
          key: {...value.whereType<String>()},
  };

  /// Reads [toJson]'s form. Anything missing or unknown, such as a value
  /// from a newer build, falls back to its default.
  factory DisplayPreferences.fromJson(Map<String, Object?> json) {
    const defaults = DisplayPreferences();
    T? byName<T extends Enum>(List<T> values, Object? name) {
      for (final value in values) {
        if (value.name == name) return value;
      }
      return null;
    }

    Map<K, V> mapOf<K extends Enum, V extends Enum>(
      Object? raw,
      List<K> keys,
      List<V> values,
    ) => {
      if (raw is Map)
        for (final MapEntry(:key, :value) in raw.entries)
          ?byName(keys, key): ?byName(values, value),
    };

    return DisplayPreferences(
      themeMode: byName(ThemeMode.values, json['theme']) ?? defaults.themeMode,
      // An id of the older picker becomes its closest color here, and is
      // written back in the new form on the next save.
      accent: AccentPick.fromId(json['accent']),
      viewByType: mapOf(json['view'], MediaType.values, EntryView.values),
      musicViewByTab: mapOf(
        json['music_view'],
        MusicTab.values,
        EntryView.values,
      ),
      comingSoonView:
          byName(EntryView.values, json['coming_soon_view']) ??
          defaults.comingSoonView,
      // The home has no grid: one stored by hand is no value.
      homeView: byName(homeViews, json['home_view']) ?? defaults.homeView,
      comingSoonTab:
          byName(ComingSoonTab.values, json['coming_soon_tab']) ??
          defaults.comingSoonTab,
      // Artist, A to Z is the music tabs' alone.
      sortByType: mapOf(json['sort'], MediaType.values, LibrarySort.general),
      filteredSort:
          byName(LibrarySort.general, json['filtered_sort']) ??
          defaults.filteredSort,
      artistSort:
          byName(LibrarySort.general, json['artist_sort']) ??
          defaults.artistSort,
      musicArtistsSort:
          byName(ArtistsSort.values, json['music_artists_sort']) ??
          defaults.musicArtistsSort,
      musicSortByTab: mapOf(json['music_sort'], const [
        MusicTab.albums,
        MusicTab.songs,
      ], LibrarySort.values),
      hiddenSeriesParts: _partsFromJson(json['hidden_series_parts']),
      shownSeriesParts: _partsFromJson(json['shown_series_parts']),
      hiddenUpcoming: switch (json['hidden_upcoming']) {
        final List<Object?> keys => {
          for (final k in keys)
            if (k is String) k,
        },
        _ => const {},
      },
      upcomingWifiOnly: json['upcoming_wifi_only'] == true,
      justReleasedOnHome: json['just_released_on_home'] != false,
      notifyReleases: json['notify_releases'] != false,
      notificationsAsked: json['notifications_asked'] == true,
      legacy: LegacySettings.fromJson(json),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DisplayPreferences &&
      other.themeMode == themeMode &&
      other.accent == accent &&
      mapEquals(other.viewByType, viewByType) &&
      mapEquals(other.musicViewByTab, musicViewByTab) &&
      other.comingSoonView == comingSoonView &&
      other.homeView == homeView &&
      other.comingSoonTab == comingSoonTab &&
      mapEquals(other.sortByType, sortByType) &&
      other.filteredSort == filteredSort &&
      other.artistSort == artistSort &&
      other.musicArtistsSort == musicArtistsSort &&
      mapEquals(other.musicSortByTab, musicSortByTab) &&
      _sameParts(other.hiddenSeriesParts, hiddenSeriesParts) &&
      _sameParts(other.shownSeriesParts, shownSeriesParts) &&
      setEquals(other.hiddenUpcoming, hiddenUpcoming) &&
      other.upcomingWifiOnly == upcomingWifiOnly &&
      other.justReleasedOnHome == justReleasedOnHome &&
      other.notifyReleases == notifyReleases &&
      other.notificationsAsked == notificationsAsked &&
      other.legacy == legacy;

  static bool _sameParts(
    Map<String, Set<String>> a,
    Map<String, Set<String>> b,
  ) =>
      a.length == b.length &&
      a.entries.every((e) => setEquals(b[e.key], e.value));

  @override
  int get hashCode => Object.hash(
    themeMode,
    accent,
    Object.hashAllUnordered(viewByType.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(
      musicViewByTab.entries.map((e) => (e.key, e.value)),
    ),
    comingSoonView,
    homeView,
    comingSoonTab,
    Object.hashAllUnordered(sortByType.entries.map((e) => (e.key, e.value))),
    filteredSort,
    artistSort,
    musicArtistsSort,
    Object.hashAllUnordered(
      musicSortByTab.entries.map((e) => (e.key, e.value)),
    ),
    _partsHash(hiddenSeriesParts),
    _partsHash(shownSeriesParts),
    Object.hashAllUnordered(hiddenUpcoming),
    upcomingWifiOnly,
    justReleasedOnHome,
    notifyReleases,
    notificationsAsked,
    legacy,
  );

  static int _partsHash(Map<String, Set<String>> parts) =>
      Object.hashAllUnordered(
        parts.entries.map(
          (e) => Object.hash(e.key, Object.hashAllUnordered(e.value)),
        ),
      );
}

/// Where the preferences are saved. Outside the running app nothing is
/// kept; `main` overrides this with the file store.
final preferencesStoreProvider = Provider<PreferencesStore>(
  (ref) => MemoryPreferencesStore(),
);

/// The preferences as read at startup, before the first frame, so the app
/// opens in the saved theme without a flash. Overridden in `main`.
final initialDisplayPreferencesProvider = Provider<DisplayPreferences>(
  (ref) => const DisplayPreferences(),
);

class DisplayPreferencesNotifier extends Notifier<DisplayPreferences> {
  @override
  DisplayPreferences build() {
    listenSelf((previous, next) {
      if (previous != null && previous != next) {
        // A failed save only loses a display choice; the app goes on.
        ref
            .read(preferencesStoreProvider)
            .save(next.toJson())
            .catchError((Object _) {});
      }
    });
    return ref.watch(initialDisplayPreferencesProvider);
  }

  void setThemeMode(ThemeMode mode) => state = state.copyWith(themeMode: mode);

  /// Swaps in a whole set of preferences, e.g. in tests.
  void replace(DisplayPreferences prefs) => state = prefs;

  void setAccent(AccentPick accent) => state = state.copyWith(accent: accent);

  void setView(MediaType type, EntryView view) =>
      state = state.copyWith(viewByType: {...state.viewByType, type: view});

  void setMusicView(MusicTab tab, EntryView view) => state = state.copyWith(
    musicViewByTab: {...state.musicViewByTab, tab: view},
  );

  void setComingSoonView(EntryView view) =>
      state = state.copyWith(comingSoonView: view);

  void setHomeView(EntryView view) => state = state.copyWith(homeView: view);

  void setComingSoonTab(ComingSoonTab tab) {
    if (tab != state.comingSoonTab) state = state.copyWith(comingSoonTab: tab);
  }

  void setArtistSort(LibrarySort sort) =>
      state = state.copyWith(artistSort: sort);

  void setMusicArtistsSort(ArtistsSort sort) =>
      state = state.copyWith(musicArtistsSort: sort);

  void setMusicSort(MusicTab tab, LibrarySort sort) => state = state.copyWith(
    musicSortByTab: {...state.musicSortByTab, tab: sort},
  );

  void setSort(MediaType type, LibrarySort sort) =>
      state = state.copyWith(sortByType: {...state.sortByType, type: sort});

  void setFilteredSort(LibrarySort sort) =>
      state = state.copyWith(filteredSort: sort);

  /// Hides one part of a series, as Not interested on its Coming soon row
  /// does, or shows it again.
  void setPartHidden(String seriesKey, String part, {required bool hidden}) =>
      setSeriesParts(
        seriesKey,
        hidden: hidden
            ? {...state.hiddenPartsOf(seriesKey), part}
            : ({...state.hiddenPartsOf(seriesKey)}..remove(part)),
        shown: state.shownPartsOf(seriesKey),
      );

  /// The parts of the series [seriesKey] to hide, and the extras to show;
  /// an empty set removes the series from that map.
  void setSeriesParts(
    String seriesKey, {
    required Set<String> hidden,
    required Set<String> shown,
  }) {
    Map<String, Set<String>> put(
      Map<String, Set<String>> all,
      Set<String> parts,
    ) => {
      for (final e in all.entries)
        if (e.key != seriesKey) e.key: e.value,
      if (parts.isNotEmpty) seriesKey: {...parts},
    };
    state = state.copyWith(
      hiddenSeriesParts: put(state.hiddenSeriesParts, hidden),
      shownSeriesParts: put(state.shownSeriesParts, shown),
    );
  }

  /// Not interested on a row of Library › Coming soon: Discover tab
  /// (an entry or a season; a part goes through [setSeriesParts]). Since
  /// `settings.json` the keys live there (`SetNotInterested`); this stays
  /// for the carry-over of an older file.
  void hideUpcoming(String key) =>
      state = state.copyWith(hiddenUpcoming: {...state.hiddenUpcoming, key});

  void setUpcomingWifiOnly(bool on) =>
      state = state.copyWith(upcomingWifiOnly: on);

  void setJustReleasedOnHome(bool on) =>
      state = state.copyWith(justReleasedOnHome: on);

  void setNotifyReleases(bool on) => state = state.copyWith(notifyReleases: on);

  void markNotificationsAsked() =>
      state = state.copyWith(notificationsAsked: true);

  /// The legacy values were carried over into `settings.json`: forget them,
  /// which saves the file without them.
  void clearLegacy() => state = state.copyWith(
    legacy: const LegacySettings(),
    hiddenUpcoming: const {},
  );
}

/// The settings a `preferences.json` from before `settings.json` may hold
/// (the plan defaults, the default platform; Not interested rows are in
/// `hiddenUpcoming`), each null when the file has no such key. Carried over
/// once into the synced settings, then cleared.
@immutable
class LegacySettings {
  const LegacySettings({
    this.timelineDefault,
    this.seasonalThemeDefault,
    this.defaultPlatform = _absent,
  });

  final bool? timelineDefault;
  final bool? seasonalThemeDefault;

  /// The platform, null for None, or [_absent] when the file has no key.
  final Object? defaultPlatform;

  static const _absent = Object();

  bool get hasDefaultPlatform => defaultPlatform != _absent;

  String? get platform =>
      hasDefaultPlatform ? defaultPlatform as String? : null;

  bool get isEmpty =>
      timelineDefault == null &&
      seasonalThemeDefault == null &&
      !hasDefaultPlatform;

  factory LegacySettings.fromJson(Map<String, Object?> json) {
    final platform = json['default_platform'];
    return LegacySettings(
      timelineDefault: json['timeline_default'] is bool
          ? json['timeline_default'] as bool
          : null,
      seasonalThemeDefault: json['seasonal_theme_default'] is bool
          ? json['seasonal_theme_default'] as bool
          : null,
      defaultPlatform: !json.containsKey('default_platform')
          ? _absent
          : platform is String
          ? platform
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LegacySettings &&
      other.timelineDefault == timelineDefault &&
      other.seasonalThemeDefault == seasonalThemeDefault &&
      other.defaultPlatform == defaultPlatform;

  @override
  int get hashCode =>
      Object.hash(timelineDefault, seasonalThemeDefault, defaultPlatform);
}

final displayPreferencesProvider =
    NotifierProvider<DisplayPreferencesNotifier, DisplayPreferences>(
      DisplayPreferencesNotifier.new,
    );
