import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'date_only_converter.dart';
import 'follow_kind.dart';
import 'just_released.dart';
import 'release_dates.dart';

/// `settings.json`, version 1 (DESIGN.md section 8): the settings that are
/// about the library rather than one phone, kept next to `library.json` in
/// the library repo and synced like it. Every key but `version` is
/// optional and an absent key means its default, so a new file is
/// `{"version": 1}` and a setting put back to its default leaves the file.
///
/// Theme, accent, views, sorts, Only on Wi-Fi and everything fetched stay
/// on the device (`DisplayPreferences`).
/// A top-level key of `settings.json` this build does not know, with its
/// value as read and the known key it followed (null at the start).
typedef SettingsExtra = ({String? after, String key, Object? value});

@immutable
class AppSettings {
  const AppSettings({
    this.timelineDefault = false,
    this.seasonalThemeDefault = true,
    this.defaultPlatform = defaultPlatformDefault,
    this.languages,
    this.composers = false,
    this.releaseDates = ReleaseDates.both,
    this.upcomingEnabled = true,
    this.unfollowed = const {},
    this.followed = const {},
    this.notInterested = const {},
    this.hiddenReleased = const {},
    this.lastOpened,
    this.justReleased = const [],
    this.extra = const [],
    this.groupExtra = const {},
  });

  static const version = 1;
  static const defaults = AppSettings();
  static const defaultPlatformDefault = 'PC';

  /// The platforms Settings offers as the default (the mockup's list).
  static const platformChoices = [
    'PC',
    'PlayStation 5',
    'Xbox Series X|S',
    'Switch 2',
    'Steam Deck',
  ];

  /// What a new plan's Timeline switch starts as (Plans › New plan).
  final bool timelineDefault;

  /// What a new plan's Seasonal theme switch starts as.
  final bool seasonalThemeDefault;

  /// Pre-selected on a new game that came out on it (Add / edit entry);
  /// null means none.
  final String? defaultPlatform;

  /// The languages the owner reads, as ISO 639-1 codes, sorted (Settings ›
  /// Books › Languages you read): Coming soon lists only the book editions
  /// in them and the add-a-book search ranks those first. Null until the
  /// list is first written: the first run with the library writes the
  /// phone's system languages plus English (`defaultReadingLanguages`), so
  /// every device reads the same list from then on.
  final List<String>? languages;

  /// Whether the optional Composers tag category is switched on (Settings ›
  /// Music › Composers tag group; `music.composers`). Off by default. The
  /// category also shows while the library holds a tag under it, whatever
  /// this says (`Library.composersActive`).
  final bool composers;

  /// Which of a movie's release dates Coming soon and the details show
  /// (Settings › Movies › Release dates). `released` is never changed by it.
  final ReleaseDates releaseDates;

  /// The master switch of Settings › Upcoming releases: off, nothing is
  /// followed and nothing is fetched.
  final bool upcomingEnabled;

  /// Per kind, the ids of the follows the owner unticked although they are
  /// on by default ([FollowKind.defaultOn], and the creator active).
  final Map<FollowKind, Set<String>> unfollowed;

  /// Per kind, the ids the owner ticked although they are off by default:
  /// actors, and creators who are no longer active.
  final Map<FollowKind, Set<String>> followed;

  /// The rows of Library › Coming soon: Discover tab that the owner
  /// marked Not interested, by the row's key: an entry's id, `<show id>#<season>`
  /// for a season, a lookup id for a found release or a series part.
  final Set<String> notInterested;

  /// The wanted titles the owner took off Coming soon and the home once
  /// they were out (Hide from Coming soon, `upcoming.hidden_released`), by
  /// the row's key: an entry's id, `<show id>#<season>`, or
  /// `<show id>#<season>.<part>`. It hides nothing that is still ahead
  /// (`ownUpcoming`).
  final Set<String> hiddenReleased;

  /// The day Libri was last opened on either app (`last_opened`), which
  /// Just released counts from; null until the first open that records it.
  final DateTime? lastOpened;

  /// The titles waiting on Home's Just released card (`just_released`), by
  /// id then season.
  final List<JustReleasedItem> justReleased;

  /// The top-level keys this build does not know, each with its value as
  /// read and the known key it followed (null at the start of the file),
  /// so a save writes them back where they were.
  final List<SettingsExtra> extra;

  /// The keys this build does not know inside `games`, `books`, `music`,
  /// `movies` and `upcoming`, by group, and the kinds of follow it does not know
  /// under `upcoming.unfollowed` and `upcoming.followed`; written back
  /// after the group's known keys.
  final Map<String, Map<String, Object?>> groupExtra;

  /// The items of [justReleased] this build can list.
  List<JustReleasedItem> get justReleasedKnown => [
    for (final item in justReleased)
      if (item.isKnown) item,
  ];

  Set<String> unfollowedOf(FollowKind kind) => unfollowed[kind] ?? const {};

  Set<String> followedOf(FollowKind kind) => followed[kind] ?? const {};

  /// Whether the follow [id] of [kind] is on: on by default
  /// ([defaultOn]: the kind's default, and the creator still active) unless
  /// unticked, else off unless ticked.
  bool isFollowed(FollowKind kind, String id, {required bool defaultOn}) =>
      defaultOn
      ? !unfollowedOf(kind).contains(id)
      : followedOf(kind).contains(id);

  /// With the follow [id] of [kind] set [on], stored as the exception to
  /// its default ([defaultOn]) or removed from both lists when it is the
  /// default.
  AppSettings withFollow(
    FollowKind kind,
    String id, {
    required bool on,
    required bool defaultOn,
  }) {
    final exception = on != defaultOn;
    return copyWith(
      unfollowed: _put(unfollowed, kind, id, exception && !on),
      followed: _put(followed, kind, id, exception && on),
    );
  }

  static Map<FollowKind, Set<String>> _put(
    Map<FollowKind, Set<String>> all,
    FollowKind kind,
    String id,
    bool present,
  ) {
    final ids = {...all[kind] ?? const <String>{}};
    if (present) {
      ids.add(id);
    } else {
      ids.remove(id);
    }
    return {
      for (final e in all.entries)
        if (e.key != kind) e.key: e.value,
      if (ids.isNotEmpty) kind: ids,
    };
  }

  AppSettings copyWith({
    bool? timelineDefault,
    bool? seasonalThemeDefault,
    Object? defaultPlatform = _keep,
    List<String>? languages,
    bool? composers,
    ReleaseDates? releaseDates,
    bool? upcomingEnabled,
    Map<FollowKind, Set<String>>? unfollowed,
    Map<FollowKind, Set<String>>? followed,
    Set<String>? notInterested,
    Set<String>? hiddenReleased,
    DateTime? lastOpened,
    List<JustReleasedItem>? justReleased,
  }) => AppSettings(
    timelineDefault: timelineDefault ?? this.timelineDefault,
    seasonalThemeDefault: seasonalThemeDefault ?? this.seasonalThemeDefault,
    defaultPlatform: defaultPlatform == _keep
        ? this.defaultPlatform
        : defaultPlatform as String?,
    languages: languages ?? this.languages,
    composers: composers ?? this.composers,
    releaseDates: releaseDates ?? this.releaseDates,
    upcomingEnabled: upcomingEnabled ?? this.upcomingEnabled,
    unfollowed: unfollowed ?? this.unfollowed,
    followed: followed ?? this.followed,
    notInterested: notInterested ?? this.notInterested,
    hiddenReleased: hiddenReleased ?? this.hiddenReleased,
    lastOpened: lastOpened ?? this.lastOpened,
    justReleased: justReleased == null
        ? this.justReleased
        : ([...justReleased]..sort(JustReleasedItem.compare)),
    extra: extra,
    groupExtra: groupExtra,
  );

  /// Sentinel for [copyWith], so a null [defaultPlatform] can be set.
  static const _keep = Object();

  /// The top-level keys this build knows, in the order they are written.
  static const knownKeys = [
    'version',
    'timeline_default',
    'seasonal_theme_default',
    'games',
    'books',
    'music',
    'movies',
    'upcoming',
    'last_opened',
    'just_released',
  ];

  static const _groupKeys = {
    'games': {'default_platform'},
    'books': {'languages'},
    'music': {'composers'},
    'movies': {'release_dates'},
    'upcoming': {
      'enabled',
      'unfollowed',
      'followed',
      'not_interested',
      'hidden_released',
    },
  };

  /// The canonical form: keys in this order, only the keys that differ from
  /// the defaults (`"default_platform": null` is such a key: None differs
  /// from PC), lists sorted. `version` is always written. A key this build
  /// does not know keeps its value and its place after the known key it
  /// followed; one inside a group goes after the group's known keys.
  Map<String, Object?> toJson() {
    const d = defaults;
    final games = <String, Object?>{
      if (defaultPlatform != d.defaultPlatform)
        'default_platform': defaultPlatform,
      ...?groupExtra['games'],
    };
    final books = <String, Object?>{
      if (languages case final languages?)
        'languages': [...languages.map((c) => c.toLowerCase()).toSet()]..sort(),
      ...?groupExtra['books'],
    };
    final music = <String, Object?>{
      if (composers != d.composers) 'composers': composers,
      ...?groupExtra['music'],
    };
    final movies = <String, Object?>{
      if (releaseDates != d.releaseDates) 'release_dates': releaseDates.key,
      ...?groupExtra['movies'],
    };
    final upcoming = <String, Object?>{
      if (upcomingEnabled != d.upcomingEnabled) 'enabled': upcomingEnabled,
      for (final (key, ids) in [
        ('unfollowed', unfollowed),
        ('followed', followed),
      ])
        if (ids.values.any((s) => s.isNotEmpty) ||
            groupExtra.containsKey('upcoming.$key'))
          key: {..._idsJson(ids), ...?groupExtra['upcoming.$key']},
      if (notInterested.isNotEmpty)
        'not_interested': [...notInterested]..sort(),
      if (hiddenReleased.isNotEmpty)
        'hidden_released': [...hiddenReleased]..sort(),
      ...?groupExtra['upcoming'],
    };
    final known = <String, Object?>{
      'version': version,
      if (timelineDefault != d.timelineDefault)
        'timeline_default': timelineDefault,
      if (seasonalThemeDefault != d.seasonalThemeDefault)
        'seasonal_theme_default': seasonalThemeDefault,
      if (games.isNotEmpty) 'games': games,
      if (books.isNotEmpty) 'books': books,
      if (music.isNotEmpty) 'music': music,
      if (movies.isNotEmpty) 'movies': movies,
      if (upcoming.isNotEmpty) 'upcoming': upcoming,
      if (lastOpened case final day?)
        'last_opened': DateOnlyConverter.formatDate(day),
      if (justReleased.isNotEmpty)
        'just_released': [
          for (final item in [...justReleased]..sort(JustReleasedItem.compare))
            item.toJson(),
        ],
    };
    final json = <String, Object?>{};
    void extras(String? after) {
      for (final e in extra) {
        if (e.after == after) json[e.key] = e.value;
      }
    }

    extras(null);
    for (final key in knownKeys) {
      if (known.containsKey(key)) json[key] = known[key];
      extras(key);
    }
    return json;
  }

  static Map<String, List<String>> _idsJson(Map<FollowKind, Set<String>> ids) =>
      {
        for (final kind in FollowKind.values)
          if (ids[kind] case final set? when set.isNotEmpty)
            kind.key: [...set]..sort(),
      };

  static Map<FollowKind, Set<String>> _idsFromJson(Object? raw) => {
    if (raw is Map)
      for (final MapEntry(:key, :value) in raw.entries)
        if (FollowKind.byKey(key as String?) case final kind?
            when value is List && value.isNotEmpty)
          kind: {...value.whereType<String>()},
  };

  /// Reads [toJson]'s form. Anything missing or unreadable falls back to
  /// its default; a key this build does not know, such as one from a newer
  /// build or the desktop, is kept as read ([extra], [groupExtra]) and
  /// written back on the next save.
  factory AppSettings.fromJson(Map<String, Object?> json) {
    const d = defaults;
    final games = json['games'];
    final books = json['books'];
    final music = json['music'];
    final movies = json['movies'];
    final upcoming = json['upcoming'];
    final gamesMap = games is Map<String, Object?>
        ? games
        : const <String, Object?>{};
    final booksMap = books is Map<String, Object?>
        ? books
        : const <String, Object?>{};
    final musicMap = music is Map<String, Object?>
        ? music
        : const <String, Object?>{};
    final moviesMap = movies is Map<String, Object?>
        ? movies
        : const <String, Object?>{};
    final upcomingMap = upcoming is Map<String, Object?>
        ? upcoming
        : const <String, Object?>{};
    final platform = gamesMap['default_platform'];
    final extra = <SettingsExtra>[];
    String? after;
    for (final MapEntry(:key, :value) in json.entries) {
      if (knownKeys.contains(key)) {
        after = key;
      } else {
        extra.add((after: after, key: key, value: value));
      }
    }
    final groupExtra = <String, Map<String, Object?>>{};
    for (final MapEntry(key: group, value: keys) in _groupKeys.entries) {
      final map = json[group];
      if (map is! Map<String, Object?>) continue;
      final unknown = {
        for (final e in map.entries)
          if (!keys.contains(e.key)) e.key: e.value,
      };
      if (unknown.isNotEmpty) groupExtra[group] = unknown;
    }
    // A kind of follow this build does not know keeps its ids.
    for (final key in const ['unfollowed', 'followed']) {
      final kinds = upcomingMap[key];
      if (kinds is! Map<String, Object?>) continue;
      final unknown = {
        for (final e in kinds.entries)
          if (FollowKind.byKey(e.key) == null) e.key: e.value,
      };
      if (unknown.isNotEmpty) groupExtra['upcoming.$key'] = unknown;
    }
    DateTime? lastOpened;
    if (json['last_opened'] case final String day) {
      try {
        lastOpened = const DateOnlyConverter().fromJson(day);
      } on FormatException {
        // Not a day: as if it had never been written.
      }
    }
    return AppSettings(
      lastOpened: lastOpened,
      justReleased: switch (json['just_released']) {
        final List<Object?> items => [
          for (final item in items) ?JustReleasedItem.tryParse(item),
        ]..sort(JustReleasedItem.compare),
        _ => const [],
      },
      extra: extra,
      groupExtra: groupExtra,
      timelineDefault: switch (json['timeline_default']) {
        final bool on => on,
        _ => d.timelineDefault,
      },
      seasonalThemeDefault: switch (json['seasonal_theme_default']) {
        final bool on => on,
        _ => d.seasonalThemeDefault,
      },
      defaultPlatform: !gamesMap.containsKey('default_platform')
          ? d.defaultPlatform
          : platform is String
          ? platform
          : null,
      languages: switch (booksMap['languages']) {
        final List<Object?> codes => [
          for (final c in codes)
            if (c is String && c.isNotEmpty) c.toLowerCase(),
        ],
        _ => null,
      },
      composers: switch (musicMap['composers']) {
        final bool on => on,
        _ => d.composers,
      },
      releaseDates:
          ReleaseDates.byKey(moviesMap['release_dates'] as String?) ??
          d.releaseDates,
      upcomingEnabled: switch (upcomingMap['enabled']) {
        final bool on => on,
        _ => d.upcomingEnabled,
      },
      unfollowed: _idsFromJson(upcomingMap['unfollowed']),
      followed: _idsFromJson(upcomingMap['followed']),
      notInterested: _keysFromJson(upcomingMap['not_interested']),
      hiddenReleased: _keysFromJson(upcomingMap['hidden_released']),
    );
  }

  static Set<String> _keysFromJson(Object? json) => {
    if (json is List<Object?>)
      for (final k in json)
        if (k is String) k,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.timelineDefault == timelineDefault &&
      other.seasonalThemeDefault == seasonalThemeDefault &&
      other.defaultPlatform == defaultPlatform &&
      listEquals(other.languages, languages) &&
      other.composers == composers &&
      other.releaseDates == releaseDates &&
      other.upcomingEnabled == upcomingEnabled &&
      _sameIds(other.unfollowed, unfollowed) &&
      _sameIds(other.followed, followed) &&
      setEquals(other.notInterested, notInterested) &&
      setEquals(other.hiddenReleased, hiddenReleased) &&
      other.lastOpened == lastOpened &&
      listEquals(other.justReleased, justReleased) &&
      jsonEncode(other._extraJson) == jsonEncode(_extraJson);

  /// The unknown keys in one comparable value.
  Object get _extraJson => [
    [
      for (final e in extra) [e.after, e.key, e.value],
    ],
    groupExtra,
  ];

  static bool _sameIds(
    Map<FollowKind, Set<String>> a,
    Map<FollowKind, Set<String>> b,
  ) {
    for (final kind in FollowKind.values) {
      if (!setEquals(a[kind] ?? const {}, b[kind] ?? const {})) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    timelineDefault,
    seasonalThemeDefault,
    defaultPlatform,
    languages == null ? null : Object.hashAll(languages!),
    composers,
    releaseDates,
    upcomingEnabled,
    _idsHash(unfollowed),
    _idsHash(followed),
    Object.hashAllUnordered(notInterested),
    Object.hashAllUnordered(hiddenReleased),
  );

  static int _idsHash(Map<FollowKind, Set<String>> ids) => Object.hashAll([
    for (final kind in FollowKind.values)
      Object.hashAllUnordered(ids[kind] ?? const {}),
  ]);

  @override
  String toString() => 'AppSettings(${toJson()})';
}
