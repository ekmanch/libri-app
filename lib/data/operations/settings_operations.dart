import 'package:flutter/foundation.dart';

import '../lookup/iso_languages.dart';
import '../models/app_settings.dart';
import '../models/date_only_converter.dart';
import '../models/follow_kind.dart';
import '../models/just_released.dart';
import '../models/release_dates.dart';

/// One small change to `settings.json`, the counterpart of
/// `LibraryOperation` for the settings (DESIGN.md section 8). Queued in
/// `pending.json` with the library's operations and sent as its own commit
/// whose message is the summary ("Unfollow J. K. Rowling"); re-applied to a
/// fresh copy after a conflict like any operation. Every operation is
/// tolerant and gives the settings back unchanged when nothing changes.
abstract class SettingsOperation {
  const SettingsOperation();

  AppSettings apply(AppSettings settings);

  /// A short account of the change in the imperative, the commit message
  /// when saving to GitHub.
  String summary(AppSettings before);

  /// The operation's own fields, for the queue (`operation_json.dart` adds
  /// the `op` key).
  Map<String, Object?> toJson();
}

/// Plans › New plan starts with the Timeline switch [on].
@immutable
class SetTimelineDefault extends SettingsOperation {
  const SetTimelineDefault(this.on);

  final bool on;

  factory SetTimelineDefault.fromJson(Map<String, Object?> json) =>
      SetTimelineDefault(json['on'] == true);

  @override
  AppSettings apply(AppSettings settings) =>
      settings.copyWith(timelineDefault: on);

  @override
  String summary(AppSettings before) =>
      'Turn ${on ? 'on' : 'off'} the timeline for new plans';

  @override
  Map<String, Object?> toJson() => {'on': on};
}

/// Plans › New plan starts with the Seasonal theme switch [on].
@immutable
class SetSeasonalThemeDefault extends SettingsOperation {
  const SetSeasonalThemeDefault(this.on);

  final bool on;

  factory SetSeasonalThemeDefault.fromJson(Map<String, Object?> json) =>
      SetSeasonalThemeDefault(json['on'] == true);

  @override
  AppSettings apply(AppSettings settings) =>
      settings.copyWith(seasonalThemeDefault: on);

  @override
  String summary(AppSettings before) =>
      'Turn ${on ? 'on' : 'off'} seasonal touches for new plans';

  @override
  Map<String, Object?> toJson() => {'on': on};
}

/// The default game platform (Settings), or none.
@immutable
class SetDefaultPlatform extends SettingsOperation {
  const SetDefaultPlatform(this.platform);

  final String? platform;

  factory SetDefaultPlatform.fromJson(Map<String, Object?> json) =>
      SetDefaultPlatform(json['platform'] as String?);

  @override
  AppSettings apply(AppSettings settings) =>
      settings.copyWith(defaultPlatform: platform);

  @override
  String summary(AppSettings before) => platform == null
      ? 'Clear the default platform'
      : 'Set default platform to $platform';

  @override
  Map<String, Object?> toJson() => {'platform': platform};
}

/// The languages the owner reads (Settings › Books › Languages you read),
/// as ISO 639-1 codes; also what the first run writes when the file has
/// none yet. Never empty: the last language cannot be removed.
@immutable
class SetReadingLanguages extends SettingsOperation {
  SetReadingLanguages(Iterable<String> codes)
    : codes = ([
        ...{for (final c in codes) c.toLowerCase()},
      ]..sort());

  final List<String> codes;

  factory SetReadingLanguages.fromJson(Map<String, Object?> json) =>
      SetReadingLanguages([
        for (final c in json['codes'] as List<Object?>? ?? const [])
          if (c is String) c,
      ]);

  @override
  AppSettings apply(AppSettings settings) =>
      codes.isEmpty ? settings : settings.copyWith(languages: codes);

  @override
  String summary(AppSettings before) =>
      'Set the languages you read to ${isoLanguageNames(codes)}';

  @override
  Map<String, Object?> toJson() => {'codes': codes};
}

/// The optional Composers tag category switched [on] or off (Settings ›
/// Music › Composers tag group). Changes nothing in `library.json`: off
/// only hides a category that has no tags.
@immutable
class SetComposersGroup extends SettingsOperation {
  const SetComposersGroup(this.on);

  final bool on;

  factory SetComposersGroup.fromJson(Map<String, Object?> json) =>
      SetComposersGroup(json['on'] == true);

  @override
  AppSettings apply(AppSettings settings) => settings.copyWith(composers: on);

  @override
  String summary(AppSettings before) =>
      'Turn ${on ? 'on' : 'off'} the Composers tag group';

  @override
  Map<String, Object?> toJson() => {'on': on};
}

/// Which release date Coming soon and the details show for a movie
/// (Settings › Movies › Release dates). Changes nothing in `library.json`.
@immutable
class SetReleaseDates extends SettingsOperation {
  const SetReleaseDates(this.dates);

  final ReleaseDates dates;

  factory SetReleaseDates.fromJson(Map<String, Object?> json) =>
      SetReleaseDates(
        ReleaseDates.byKey(json['dates'] as String?) ?? ReleaseDates.both,
      );

  @override
  AppSettings apply(AppSettings settings) =>
      settings.copyWith(releaseDates: dates);

  @override
  String summary(AppSettings before) => switch (dates) {
    ReleaseDates.cinema => 'Show movies by their cinema release dates',
    ReleaseDates.digital => 'Show movies by their digital release dates',
    ReleaseDates.both => 'Show both release dates for movies',
  };

  @override
  Map<String, Object?> toJson() => {'dates': dates.key};
}

/// The master switch of Settings › Upcoming releases.
@immutable
class SetUpcomingEnabled extends SettingsOperation {
  const SetUpcomingEnabled(this.on);

  final bool on;

  factory SetUpcomingEnabled.fromJson(Map<String, Object?> json) =>
      SetUpcomingEnabled(json['on'] == true);

  @override
  AppSettings apply(AppSettings settings) =>
      settings.copyWith(upcomingEnabled: on);

  @override
  String summary(AppSettings before) =>
      'Turn ${on ? 'on' : 'off'} the checks for new releases';

  @override
  Map<String, Object?> toJson() => {'on': on};
}

/// Ticks or unticks one follow (Settings › Follow: authors; the follow mark
/// on a creator's tag in Library › Entry details). [defaultOn] is whether the
/// follow is on by default (the kind's default, and the creator active), so
/// the settings store only the exception; [name] is for the summary.
@immutable
class SetFollow extends SettingsOperation {
  const SetFollow(
    this.kind,
    this.id, {
    required this.name,
    required this.on,
    required this.defaultOn,
  });

  final FollowKind kind;
  final String id;
  final String name;
  final bool on;
  final bool defaultOn;

  factory SetFollow.fromJson(Map<String, Object?> json) => SetFollow(
    FollowKind.byKey(json['kind'] as String?) ?? FollowKind.authors,
    json['followId'] as String,
    name: json['name'] as String? ?? json['followId'] as String,
    on: json['on'] == true,
    defaultOn: json['defaultOn'] == true,
  );

  @override
  AppSettings apply(AppSettings settings) =>
      settings.withFollow(kind, id, on: on, defaultOn: defaultOn);

  @override
  String summary(AppSettings before) => '${on ? 'Follow' : 'Unfollow'} $name';

  @override
  Map<String, Object?> toJson() => {
    'kind': kind.key,
    // Not 'id': the queue's own key.
    'followId': id,
    'name': name,
    'on': on,
    'defaultOn': defaultOn,
  };
}

/// Follow all or Unfollow all on a kind's list: every follow in [defaults]
/// (id to whether it is on by default) set [on].
@immutable
class SetFollows extends SettingsOperation {
  const SetFollows(this.kind, this.defaults, {required this.on});

  final FollowKind kind;

  /// The follows to set, each with whether it is on by default.
  final Map<String, bool> defaults;
  final bool on;

  factory SetFollows.fromJson(Map<String, Object?> json) => SetFollows(
    FollowKind.byKey(json['kind'] as String?) ?? FollowKind.authors,
    {
      if (json['defaults'] case final Map<String, Object?> defaults)
        for (final e in defaults.entries) e.key: e.value == true,
    },
    on: json['on'] == true,
  );

  @override
  AppSettings apply(AppSettings settings) {
    var result = settings;
    for (final MapEntry(key: id, value: defaultOn) in defaults.entries) {
      result = result.withFollow(kind, id, on: on, defaultOn: defaultOn);
    }
    return result;
  }

  @override
  String summary(AppSettings before) =>
      '${on ? 'Follow' : 'Unfollow'} all ${kind.label.toLowerCase()}';

  @override
  Map<String, Object?> toJson() => {
    'kind': kind.key,
    'defaults': defaults,
    'on': on,
  };
}

/// Not interested on a row of Library › Coming soon: Discover tab
/// ([hidden]), or the row shown again. [title] is for the summary.
@immutable
class SetNotInterested extends SettingsOperation {
  const SetNotInterested(this.key, {required this.title, this.hidden = true});

  /// The row's key: an entry's id, `<show id>#<season>` for a season, a
  /// lookup id for a found release or series part.
  final String key;
  final String title;
  final bool hidden;

  factory SetNotInterested.fromJson(Map<String, Object?> json) =>
      SetNotInterested(
        json['key'] as String,
        title: json['title'] as String? ?? json['key'] as String,
        hidden: json['hidden'] != false,
      );

  @override
  AppSettings apply(AppSettings settings) => settings.copyWith(
    notInterested: hidden
        ? {...settings.notInterested, key}
        : ({...settings.notInterested}..remove(key)),
  );

  @override
  String summary(AppSettings before) =>
      hidden ? 'Hide $title from upcoming' : 'Show $title in upcoming';

  @override
  Map<String, Object?> toJson() => {
    'key': key,
    'title': title,
    'hidden': hidden,
  };
}

/// Hide from Coming soon on a wanted title that is out ([hidden]), or its
/// Undo. The title leaves Coming soon and the home and stays in the library
/// as Want. [title] is for the summary.
@immutable
class SetHiddenReleased extends SettingsOperation {
  const SetHiddenReleased(this.key, {required this.title, this.hidden = true});

  /// The row's key: an entry's id, `<show id>#<season>` for a season,
  /// `<show id>#<season>.<part>` for a later part of one.
  final String key;
  final String title;
  final bool hidden;

  factory SetHiddenReleased.fromJson(Map<String, Object?> json) =>
      SetHiddenReleased(
        json['key'] as String,
        title: json['title'] as String? ?? json['key'] as String,
        hidden: json['hidden'] != false,
      );

  @override
  AppSettings apply(AppSettings settings) => settings.copyWith(
    hiddenReleased: hidden
        ? {...settings.hiddenReleased, key}
        : ({...settings.hiddenReleased}..remove(key)),
  );

  @override
  String summary(AppSettings before) =>
      hidden ? 'Take $title off Coming soon' : 'Put $title back in Coming soon';

  @override
  Map<String, Object?> toJson() => {
    'key': key,
    'title': title,
    'hidden': hidden,
  };
}

/// Forgets Not interested keys whose rows can no longer come back: the entry
/// is gone or released, the season is out, the recorded part or release has
/// come out or is in the library by now (`staleNotInterested`, run after
/// the daily checks), so the list does not grow for ever; and the Hide from
/// Coming soon keys of titles that have left the lists by themselves.
@immutable
class ForgetNotInterested extends SettingsOperation {
  const ForgetNotInterested(this.keys, {this.released = const []});

  final List<String> keys;

  /// The keys of `AppSettings.hiddenReleased` to forget
  /// (`staleHiddenReleased`).
  final List<String> released;

  factory ForgetNotInterested.fromJson(Map<String, Object?> json) =>
      ForgetNotInterested(
        [
          for (final k in json['keys'] as List<Object?>? ?? const [])
            if (k is String) k,
        ],
        released: [
          for (final k in json['released'] as List<Object?>? ?? const [])
            if (k is String) k,
        ],
      );

  @override
  AppSettings apply(AppSettings settings) => settings.copyWith(
    notInterested: {...settings.notInterested}..removeAll(keys),
    hiddenReleased: {...settings.hiddenReleased}..removeAll(released),
  );

  @override
  String summary(AppSettings before) {
    final n =
        keys.where(before.notInterested.contains).length +
        released.where(before.hiddenReleased.contains).length;
    return 'Forget $n hidden upcoming ${n == 1 ? 'row' : 'rows'} that came out';
  }

  @override
  Map<String, Object?> toJson() => {
    'keys': keys,
    if (released.isNotEmpty) 'released': released,
  };
}

/// The day [json] holds under [key], or null.
DateTime? _day(Map<String, Object?> json, String key) {
  final text = json[key];
  if (text is! String) return null;
  try {
    return const DateOnlyConverter().fromJson(text);
  } on FormatException {
    return null;
  }
}

List<JustReleasedCandidate> _candidates(Object? json) => [
  if (json is List)
    for (final c in json) ?JustReleasedCandidate.tryParse(c),
];

/// "Dune: Part Three" for one title, "3 titles" for more.
String _titles(Iterable<String> titles, int count) {
  final named = titles.where((t) => t.isNotEmpty).toList();
  return count == 1 && named.length == 1
      ? named.single
      : '$count ${count == 1 ? 'title' : 'titles'}';
}

/// Libri was opened on [today] (DESIGN.md section 8, Just released): one
/// operation that takes out of `just_released` what has waited its seven
/// days and what is [gone] (started, dropped or deleted since), adds the
/// [candidates] that came out since `last_opened`, and moves `last_opened`
/// to [today].
///
/// The candidates are every title whose exact release day is within the
/// last month, whatever `last_opened` said when the operation was made:
/// they are judged against the settings the operation lands on, so one
/// re-applied over GitHub's copy never brings back a title the other app
/// already showed and removed. A title counts when
/// `last_opened < released <= today`; the first open ever, with no
/// `last_opened`, only records the day.
@immutable
class OpenLibri extends SettingsOperation {
  const OpenLibri(
    this.today, {
    this.candidates = const [],
    this.gone = const [],
  });

  final DateTime today;
  final List<JustReleasedCandidate> candidates;

  /// The keys ([JustReleasedItem.key]) of the items to take out.
  final List<String> gone;

  factory OpenLibri.fromJson(Map<String, Object?> json) => OpenLibri(
    _day(json, 'today') ?? DateTime(1970),
    candidates: _candidates(json['candidates']),
    gone: [
      for (final k in json['gone'] as List<Object?>? ?? const [])
        if (k is String) k,
    ],
  );

  /// The first day a release still counts on [today]: a month back.
  static DateTime monthBefore(DateTime today) =>
      DateTime(today.year, today.month - 1, today.day);

  @override
  AppSettings apply(AppSettings settings) {
    final last = settings.lastOpened;
    final items = [
      for (final item in settings.justReleased)
        if (!item.expiredOn(today) && !gone.contains(item.key)) item,
    ];
    if (last != null) {
      final from = monthBefore(today);
      for (final c in candidates) {
        if (!c.released.isAfter(last) ||
            c.released.isAfter(today) ||
            c.released.isBefore(from) ||
            gone.contains(c.key) ||
            items.any((i) => i.key == c.key)) {
          continue;
        }
        items.add(JustReleasedItem.of(c, today));
      }
    }
    return settings.copyWith(
      lastOpened: last == null || today.isAfter(last) ? today : last,
      justReleased: items,
    );
  }

  @override
  String summary(AppSettings before) {
    final had = {for (final i in before.justReleased) i.key};
    final added = [
      for (final i in apply(before).justReleased)
        if (!had.contains(i.key)) i.key,
    ];
    if (added.isEmpty) {
      return 'Open Libri on ${DateOnlyConverter.formatDate(today)}';
    }
    final titles = [
      for (final c in candidates)
        if (added.contains(c.key)) c.title,
    ];
    return 'List ${_titles(titles, added.length)} as just released';
  }

  @override
  Map<String, Object?> toJson() => {
    'today': DateOnlyConverter.formatDate(today),
    'candidates': [for (final c in candidates) c.toJson()],
    'gone': gone,
  };
}

/// Titles whose exact release day was only found after it had passed (a
/// daily check gave "2026-12" its day, or moved a date back): they count
/// from the day they are found, [today], while that day is within a month
/// of the release, whatever `last_opened` says.
@immutable
class AddJustReleased extends SettingsOperation {
  const AddJustReleased(this.today, this.candidates);

  final DateTime today;
  final List<JustReleasedCandidate> candidates;

  factory AddJustReleased.fromJson(Map<String, Object?> json) =>
      AddJustReleased(
        _day(json, 'today') ?? DateTime(1970),
        _candidates(json['candidates']),
      );

  List<JustReleasedCandidate> _added(AppSettings settings) {
    final from = OpenLibri.monthBefore(today);
    final have = {for (final i in settings.justReleased) i.key};
    return [
      for (final c in candidates)
        if (!c.released.isAfter(today) &&
            !c.released.isBefore(from) &&
            have.add(c.key))
          c,
    ];
  }

  @override
  AppSettings apply(AppSettings settings) {
    final added = _added(settings);
    if (added.isEmpty) return settings;
    return settings.copyWith(
      justReleased: [
        ...settings.justReleased,
        for (final c in added) JustReleasedItem.of(c, today),
      ],
    );
  }

  @override
  String summary(AppSettings before) {
    final added = _added(before);
    return 'List ${_titles(added.map((c) => c.title), added.length)} '
        'as just released';
  }

  @override
  Map<String, Object?> toJson() => {
    'today': DateOnlyConverter.formatDate(today),
    'candidates': [for (final c in candidates) c.toJson()],
  };
}

/// Takes titles out of `just_released`, by [JustReleasedItem.key]: Dismiss
/// and Dismiss all on Home's Just released card, and a title that was
/// started or added to a plan. [title] is for the summary of one.
@immutable
class RemoveJustReleased extends SettingsOperation {
  const RemoveJustReleased(this.keys, {this.title = ''});

  final List<String> keys;
  final String title;

  factory RemoveJustReleased.fromJson(Map<String, Object?> json) =>
      RemoveJustReleased([
        for (final k in json['keys'] as List<Object?>? ?? const [])
          if (k is String) k,
      ], title: json['title'] as String? ?? '');

  @override
  AppSettings apply(AppSettings settings) {
    if (!settings.justReleased.any((i) => keys.contains(i.key))) {
      return settings;
    }
    return settings.copyWith(
      justReleased: [
        for (final i in settings.justReleased)
          if (!keys.contains(i.key)) i,
      ],
    );
  }

  @override
  String summary(AppSettings before) {
    final n = before.justReleased.where((i) => keys.contains(i.key)).length;
    return 'Take ${_titles([title], n)} off just released';
  }

  @override
  Map<String, Object?> toJson() => {
    'keys': keys,
    if (title.isNotEmpty) 'title': title,
  };
}

/// The commit message for several settings operations saved together.
/// Ticks of one kind in one direction read as one ("Unfollow 3 authors",
/// every name in the body); anything else is the first summary and how
/// many more, like the library's.
String settingsMessage(
  List<({SettingsOperation operation, String summary})> ops,
) {
  if (ops.length == 1) return ops.single.summary;
  final follows = ops.map((o) => o.operation).whereType<SetFollow>().toList();
  if (follows.length == ops.length &&
      follows.every(
        (f) => f.kind == follows.first.kind && f.on == follows.first.on,
      )) {
    final kind = follows.first.kind;
    final noun = kind == FollowKind.shows
        ? 'shows'
        : kind == FollowKind.series
        ? 'series'
        : kind.label.toLowerCase();
    final subject =
        '${follows.first.on ? 'Follow' : 'Unfollow'} ${ops.length} $noun';
    return '$subject\n\n${ops.map((o) => '- ${o.summary}').join('\n')}';
  }
  final others = ops.length - 1;
  final subject =
      '${ops.first.summary} and $others other change${others == 1 ? '' : 's'}';
  return '$subject\n\n${ops.map((o) => '- ${o.summary}').join('\n')}';
}
