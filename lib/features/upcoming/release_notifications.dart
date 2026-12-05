import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';

import '../../data/library_providers.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/date_only_converter.dart';
import '../../data/models/entry.dart';
import '../../data/models/entry_status.dart';
import '../../data/models/just_released.dart';
import '../../data/models/library.dart';
import '../../data/upcoming/just_released.dart';
import '../settings/display_preferences.dart';
import 'just_released_state.dart';
import 'release_job.dart';

/// The notification on the day a wanted title comes out (DESIGN.md section
/// 4, Just released; the canvas note of that name on Library). Phone only:
/// everything here does nothing off Android.

/// What a tap on a release notification asks for: the details of
/// [entryId] (with the status set first when a button asked, [start]), or
/// Home with the popover down when there is no entry (See them).
@immutable
class ReleaseTap {
  const ReleaseTap({this.entryId, this.season, this.part, this.start = false});

  final String? entryId;
  final int? season;
  final int? part;
  final bool start;

  /// The notification's payload.
  String get payload =>
      jsonEncode({'entry': ?entryId, 'season': ?season, 'part': ?part});

  /// Reads [payload]; [actionId] is the button pressed, if one was.
  static ReleaseTap? parse(String? payload, {String? actionId}) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final json = jsonDecode(payload);
      if (json is! Map<String, Object?>) return null;
      return ReleaseTap(
        entryId: json['entry'] as String?,
        season: json['season'] as int?,
        part: json['part'] as int?,
        start: actionId == ReleaseNotice.startAction,
      );
    } on Object {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ReleaseTap &&
      other.entryId == entryId &&
      other.season == season &&
      other.part == part &&
      other.start == start;

  @override
  int get hashCode => Object.hash(entryId, season, part, start);

  @override
  String toString() =>
      'ReleaseTap($entryId, season: $season, part: $part, start: $start)';
}

/// A title that comes out today, for the notification.
@immutable
class ReleasedTitle {
  const ReleasedTitle(this.entry, {this.season, this.part});

  final Entry entry;
  final int? season;
  final int? part;

  String get key => JustReleasedItem.keyOf(entry.id, season, part);

  /// "Frieren · Season 2" for a season, "Frieren · Season 3, Part 2" for a
  /// later part.
  String get title => releasedTitle(entry, season: season, part: part);
}

/// What one notification says: "Rayman Legends Retold is out", "Game · from
/// your Coming soon list", with Open and the action that fits the type, for
/// one title; "2 out today" with the titles as the text and See them for
/// two or more on one day.
@immutable
class ReleaseNotice {
  const ReleaseNotice({
    required this.id,
    required this.title,
    required this.body,
    required this.actions,
    required this.tap,
    this.lines = const [],
  });

  static const openAction = 'open';
  static const startAction = 'start';

  /// The id of the notification for several titles; one title's is made
  /// from its key.
  static const groupId = 1;

  final int id;
  final String title;
  final String body;

  /// The titles, one per line, when there are several.
  final List<String> lines;

  /// The buttons, as (action id, label).
  final List<(String, String)> actions;
  final ReleaseTap tap;

  /// The notice for [titles], which is not empty.
  factory ReleaseNotice.of(List<ReleasedTitle> titles) {
    if (titles.length == 1) {
      final t = titles.single;
      final type = t.season == null
          ? typeWordOf(t.entry)
          : '${typeWordOf(t.entry)} · new ${t.part == null ? 'season' : 'part'}';
      return ReleaseNotice(
        // Never the group's id, and stable for the title.
        id: 2 + (t.key.hashCode & 0x3fffffff),
        title: '${t.title} is out',
        body: '$type · from your Coming soon list',
        actions: [
          (openAction, 'Open'),
          (startAction, releaseAction(t.entry, season: t.season).label),
        ],
        tap: ReleaseTap(entryId: t.entry.id, season: t.season, part: t.part),
      );
    }
    final names = [for (final t in titles) t.title];
    return ReleaseNotice(
      id: groupId,
      title: '${titles.length} out today',
      body: names.join(', '),
      lines: names,
      actions: const [(openAction, 'See them')],
      tap: const ReleaseTap(),
    );
  }
}

/// What has been notified, kept on the phone so nothing is notified twice:
/// each key with the day it was told, forgotten after [keepDays].
class NotifiedRecord {
  NotifiedRecord(this.days);

  static const keepDays = 60;

  final Map<String, DateTime> days;

  factory NotifiedRecord.fromJson(Map<String, Object?>? json) {
    final days = <String, DateTime>{};
    final notified = json?['notified'];
    if (notified is Map<String, Object?>) {
      for (final MapEntry(:key, :value) in notified.entries) {
        if (value is! String) continue;
        try {
          days[key] = const DateOnlyConverter().fromJson(value);
        } on FormatException {
          // Not a day: as if never told, which at worst tells it again.
        }
      }
    }
    return NotifiedRecord(days);
  }

  bool has(String key) => days.containsKey(key);

  /// With [keys] told on [today], and what was told long ago forgotten.
  NotifiedRecord told(Iterable<String> keys, DateTime today) {
    final oldest = today.subtract(const Duration(days: keepDays));
    return NotifiedRecord({
      for (final e in days.entries)
        if (!e.value.isBefore(oldest)) e.key: e.value,
      for (final key in keys) key: today,
    });
  }

  Map<String, Object?> toJson() => {
    'notified': {
      for (final key in days.keys.toList()..sort())
        key: DateOnlyConverter.formatDate(days[key]!),
    },
  };
}

/// The titles to tell about on [today]: the just released candidates whose
/// release day is today, that were not told before ([notified]) and that
/// the owner has not already handled today: with Libri opened today, a
/// title no longer in `just_released` was dismissed, started or planned.
/// [dates] has what only the phone holds: the movies' dates by kind (a
/// movie is told on the day picked in Settings › Movies › Release dates)
/// and the later parts of seasons.
List<ReleasedTitle> titlesToNotify(
  Library library,
  AppSettings settings, {
  required NotifiedRecord notified,
  required DateTime today,
  DeviceDates dates = DeviceDates.none,
}) {
  final day = DateTime(today.year, today.month, today.day);
  final waiting = {for (final i in settings.justReleased) i.key};
  final openedToday = settings.lastOpened == day;
  final titles = <ReleasedTitle>[];
  for (final c in justReleasedCandidates(
    library,
    settings,
    today: day,
    dates: dates,
  )) {
    if (c.released != day || notified.has(c.key)) continue;
    if (openedToday && !waiting.contains(c.key)) continue;
    final entry = library.entryById(c.id);
    if (entry == null) continue;
    titles.add(ReleasedTitle(entry, season: c.season, part: c.part));
  }
  return titles..sort((a, b) => a.title.compareTo(b.title));
}

/// Whether a notification could come for [library]: something wanted has
/// an exact date today or ahead (a movie by the date picked in Settings,
/// [dates]). The permission is asked for then, once.
bool couldNotify(
  Library library,
  AppSettings settings,
  DateTime today, [
  DeviceDates dates = DeviceDates.none,
]) {
  final day = DateTime(today.year, today.month, today.day);
  bool ahead(DateTime? released) => released != null && !released.isBefore(day);
  for (final entry in library.entries) {
    if (entry.usesSeasons) {
      if (entry.status == EntryStatus.dnf) continue;
      final follows =
          followsShow(entry, settings) || entry.status == EntryStatus.want;
      for (final season in entry.seasons ?? const []) {
        if ((follows || season.status == EntryStatus.want) &&
            (season.status == null || season.status == EntryStatus.want) &&
            ahead(exactDay(season.released))) {
          return true;
        }
      }
    } else if (entry.status == EntryStatus.want &&
        ahead(exactDay(countedRelease(entry, settings, dates)))) {
      return true;
    }
  }
  for (final part in dates.parts) {
    final show = library.entryById(part.entryId);
    if (show != null &&
        show.status != EntryStatus.dnf &&
        (followsShow(show, settings) || show.status == EntryStatus.want) &&
        ahead(exactDay(part.released))) {
      return true;
    }
  }
  return false;
}

/// How long until the job should first run: the next 9:00 after [now].
/// Android decides the exact time from there.
Duration untilNextNine(DateTime now) {
  var next = DateTime(now.year, now.month, now.day, 9);
  if (!next.isAfter(now)) next = DateTime(now.year, now.month, now.day + 1, 9);
  return next.difference(now);
}

/// The release notifications as the app sees them: does nothing by
/// default (the tests, the Linux dev build); on Android
/// [AndroidReleaseNotifications].
class ReleaseNotifications {
  /// The taps on notifications and their buttons, the one that started
  /// the app included.
  Stream<ReleaseTap> get taps => const Stream.empty();

  /// Libri was opened: the daily job is set up or taken down by Notify me,
  /// and the permission asked for the first time it would be needed.
  Future<void> appOpened() async {}

  /// Notify me was switched (Settings › Upcoming releases).
  Future<void> setEnabled(bool on) async {}
}

final releaseNotificationsProvider = Provider<ReleaseNotifications>((ref) {
  if (kIsWeb || !Platform.isAndroid) return ReleaseNotifications();
  final notifications = AndroidReleaseNotifications(ref);
  ref.onDispose(notifications.dispose);
  return notifications;
});

/// The channel, shared with the background job.
const releaseChannel = AndroidNotificationDetails(
  'releases',
  'Just released',
  channelDescription: 'When something you want comes out.',
  icon: '@mipmap/ic_launcher_monochrome',
);

const releaseInitialization = InitializationSettings(
  android: AndroidInitializationSettings('@mipmap/ic_launcher_monochrome'),
);

/// Shows [notice]. The buttons open Libri, which applies the change through
/// the normal save queue.
Future<void> showReleaseNotice(
  FlutterLocalNotificationsPlugin plugin,
  ReleaseNotice notice,
) => plugin.show(
  id: notice.id,
  title: notice.title,
  body: notice.body,
  payload: notice.tap.payload,
  notificationDetails: NotificationDetails(
    android: AndroidNotificationDetails(
      releaseChannel.channelId,
      releaseChannel.channelName,
      channelDescription: releaseChannel.channelDescription,
      icon: releaseChannel.icon,
      styleInformation: notice.lines.isEmpty
          ? null
          : InboxStyleInformation(notice.lines, contentTitle: notice.title),
      actions: [
        for (final (id, label) in notice.actions)
          AndroidNotificationAction(id, label, showsUserInterface: true),
      ],
    ),
  ),
);

class AndroidReleaseNotifications implements ReleaseNotifications {
  AndroidReleaseNotifications(this._ref);

  static const jobName = 'libri.releases';

  final Ref _ref;
  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<ReleaseTap>.broadcast();
  final _early = <ReleaseTap>[];
  Future<void>? _ready;

  @override
  Stream<ReleaseTap> get taps async* {
    // Taps that came before anyone listened: the one that started the app.
    final early = [..._early];
    _early.clear();
    yield* Stream.fromIterable(early);
    yield* _taps.stream;
  }

  void _tapped(NotificationResponse response) {
    final tap = ReleaseTap.parse(response.payload, actionId: response.actionId);
    if (tap == null) return;
    if (_taps.hasListener) {
      _taps.add(tap);
    } else {
      _early.add(tap);
    }
  }

  Future<void> _initialize() => _ready ??= () async {
    await _plugin.initialize(
      settings: releaseInitialization,
      onDidReceiveNotificationResponse: _tapped,
    );
    await Workmanager().initialize(releaseJobDispatcher);
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch != null && launch.didNotificationLaunchApp) {
      if (launch.notificationResponse case final response?) _tapped(response);
    }
  }();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> appOpened() async {
    try {
      await _initialize();
      final prefs = _ref.read(displayPreferencesProvider);
      await _schedule(prefs.notifyReleases);
      if (!prefs.notifyReleases || prefs.notificationsAsked) return;
      final library = _ref.read(libraryProvider).value;
      final settings = _ref.read(appSettingsProvider).value;
      if (library == null || settings == null) return;
      if (!couldNotify(
        library,
        settings,
        justReleasedClock(),
        await _ref.read(justReleasedKeeperProvider).deviceDates(),
      )) {
        return;
      }
      _ref.read(displayPreferencesProvider.notifier).markNotificationsAsked();
      await _android?.requestNotificationsPermission();
    } on Object catch (e) {
      debugPrint('Release notifications: $e');
    }
  }

  @override
  Future<void> setEnabled(bool on) async {
    try {
      await _initialize();
      await _schedule(on);
      if (on) {
        _ref.read(displayPreferencesProvider.notifier).markNotificationsAsked();
        await _android?.requestNotificationsPermission();
      }
    } on Object catch (e) {
      debugPrint('Release notifications: $e');
    }
  }

  /// The daily job: kept as it is when already set up, so its hour does
  /// not move with every open; taken down while Notify me is off.
  Future<void> _schedule(bool on) async {
    if (!on) {
      await Workmanager().cancelByUniqueName(jobName);
      return;
    }
    await Workmanager().registerPeriodicTask(
      jobName,
      jobName,
      frequency: const Duration(hours: 24),
      initialDelay: untilNextNine(DateTime.now()),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  void dispose() => _taps.close();
}
