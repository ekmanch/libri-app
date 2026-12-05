import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_providers.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/entry.dart';
import '../../data/models/entry_kind.dart';
import '../../data/models/entry_status.dart';
import '../../data/models/just_released.dart';
import '../../data/models/library.dart';
import '../../data/models/media_type.dart';
import '../../data/models/released.dart';
import '../../data/models/season.dart';
import '../../data/operations/operations.dart';
import '../../data/storage/json_file.dart';
import '../../data/upcoming/just_released.dart';
import '../../widgets/labels.dart';
import '../settings/display_preferences.dart';

/// One title on Home's Just released card (Library › Home: just released,
/// opened): the entry, the season when the title is a new season, and the
/// date it counts by ([released]: a movie's as picked in Settings, a
/// part's from its item).
@immutable
class JustReleasedRow {
  const JustReleasedRow({
    required this.item,
    required this.entry,
    this.season,
    this.released,
  });

  final JustReleasedItem item;
  final Entry entry;
  final Season? season;
  final Released? released;

  String get key => item.key;

  /// "Frieren · Season 2" for a season, "Frieren · Season 3, Part 2" for a
  /// later part, the entry's title otherwise.
  String get title =>
      releasedTitle(entry, season: item.season, part: item.part);

  /// "Movie", "Album", "Anime": the type in one word.
  String get typeWord => typeWordOf(entry);

  /// "Game · out Dec 3", "Anime · new season · out Nov 28", "Anime · new
  /// part · out Dec 3".
  String subtitle({required DateTime today}) => [
    typeWord,
    if (item.part != null) 'new part' else if (season != null) 'new season',
    if (released case final released?)
      'out ${comingSoonLabel(released, today: today)}',
  ].join(' · ');
}

/// "Frieren · Season 2", "Frieren · Season 3, Part 2", or the title alone.
String releasedTitle(Entry entry, {int? season, int? part}) => season == null
    ? entry.title
    : part == null
    ? '${entry.title} · Season $season'
    : '${entry.title} · Season $season, Part $part';

/// "Movie", "Show", "Book", "Game", "Anime"; "Album" or "Song" for music.
String typeWordOf(Entry entry) => entry.type == MediaType.music
    ? (entry.kind == EntryKind.song ? 'Song' : 'Album')
    : entry.type.singular;

/// The action a release notification offers for a title, and what it sets:
/// Start reading, Start watching (a show, an anime, a new season) and Start
/// playing set In progress; Watched (a movie, an anime movie) and Listened
/// (an album, a song) set Done.
({String label, EntryStatus status}) releaseAction(Entry entry, {int? season}) {
  if (season != null || entry.usesSeasons) {
    return (label: 'Start watching', status: EntryStatus.inProgress);
  }
  return switch (entry.type) {
    MediaType.movies => (label: 'Watched', status: EntryStatus.done),
    MediaType.anime => (label: 'Watched', status: EntryStatus.done),
    MediaType.music => (label: 'Listened', status: EntryStatus.done),
    MediaType.books => (label: 'Start reading', status: EntryStatus.inProgress),
    MediaType.games => (label: 'Start playing', status: EntryStatus.inProgress),
    MediaType.shows => (
      label: 'Start watching',
      status: EntryStatus.inProgress,
    ),
  };
}

/// The operation behind [releaseAction]: the season's status for a season,
/// the entry's otherwise.
LibraryOperation releaseActionOperation(Entry entry, {int? season}) {
  final action = releaseAction(entry, season: season);
  return season == null
      ? SetStatus(entry.id, action.status)
      : SetSeasonStatus(entry.id, season, action.status);
}

/// The rows of [settings]' `just_released` that [library] can show, in the
/// order they came out, the latest first, then by title. [dates] has the
/// movies' dates by kind, for the date a movie shows.
List<JustReleasedRow> justReleasedRows(
  Library library,
  AppSettings settings, {
  DeviceDates dates = DeviceDates.none,
}) {
  final rows = <JustReleasedRow>[];
  for (final item in settings.justReleasedKnown) {
    final entry = library.entryById(item.id);
    if (entry == null) continue;
    Season? season;
    if (item.season case final number?) {
      season = entry.seasons?.where((s) => s.season == number).firstOrNull;
      if (season == null) continue;
    }
    final Released? released;
    if (item.part != null) {
      final day = item.released!;
      released = Released(day.year, day.month, day.day);
    } else if (season != null) {
      released = season.released;
    } else {
      released = countedRelease(entry, settings, dates);
    }
    rows.add(
      JustReleasedRow(
        item: item,
        entry: entry,
        season: season,
        released: released,
      ),
    );
  }
  DateTime day(JustReleasedRow r) => exactDay(r.released) ?? r.item.shown;
  rows.sort((a, b) {
    final byDay = day(b).compareTo(day(a));
    return byDay != 0 ? byDay : a.title.compareTo(b.title);
  });
  return rows;
}

/// What Home's Just released card lists: empty while Show on Home is off
/// (Settings › Upcoming releases), so the card is not there.
final justReleasedRowsProvider = Provider.autoDispose<List<JustReleasedRow>>((
  ref,
) {
  if (!ref.watch(
    displayPreferencesProvider.select((p) => p.justReleasedOnHome),
  )) {
    return const [];
  }
  final library = ref.watch(libraryProvider).value;
  final settings = ref.watch(appSettingsProvider).value;
  if (library == null || settings == null) return const [];
  return justReleasedRows(
    library,
    settings,
    dates: DeviceDates(
      movieDates: ref.watch(movieDatesProvider).value ?? const {},
    ),
  );
});

/// Asks Home to drop the Just released popover down: See them on the
/// notification for several titles. Home opens it when the number goes up.
final justReleasedOpenRequestProvider =
    NotifierProvider<JustReleasedOpenRequest, int>(JustReleasedOpenRequest.new);

class JustReleasedOpenRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

/// Today for Just released, so the tests can fix the day.
DateTime Function() justReleasedClock = DateTime.now;

/// Keeps `last_opened` and `just_released` in `settings.json` (DESIGN.md
/// section 8): the open operation when the library loads and when the app
/// comes back, what a daily check found late, and what was started or
/// planned since.
final justReleasedKeeperProvider = Provider<JustReleasedKeeper>(
  (ref) => JustReleasedKeeper(ref),
);

/// What the background job found with Libri closed (DESIGN.md section 4,
/// Just released: notifications): the operations it would have applied,
/// kept in `background_found.json` under the data folder until the next
/// open saves them through the normal queue. Null where there is no job
/// (the tests).
final backgroundFoundFileProvider = Provider<JsonFile?>((ref) {
  final Directory directory;
  try {
    directory = ref.watch(appDataDirectoryProvider);
  } on Object {
    return null;
  }
  return JsonFile(
    File('${directory.path}${Platform.pathSeparator}$backgroundFoundName'),
  );
});

const backgroundFoundName = 'background_found.json';

class JustReleasedKeeper {
  JustReleasedKeeper(this._ref);

  final Ref _ref;
  Future<void> _last = Future.value();

  DateTime get _today {
    final now = justReleasedClock();
    return DateTime(now.year, now.month, now.day);
  }

  /// The dates only this device holds, as recorded now.
  Future<DeviceDates> deviceDates() async {
    try {
      return DeviceDates(
        movieDates: await _ref.read(movieDateStoreProvider).read(),
        parts: await _ref.read(seasonCheckProvider)?.parts.read() ?? const [],
      );
    } on Object {
      return DeviceDates.none;
    }
  }

  /// One at a time, so two opens in a row read each other's result.
  Future<void> _serial(Future<void> Function() task) {
    final run = _last.then((_) => task());
    _last = run.catchError((Object _) {});
    return run;
  }

  /// Libri was opened, or came back to the foreground: first what the
  /// background job found, then the open operation.
  Future<void> opened() => _serial(() async {
    final repository = _ref.read(libraryRepositoryProvider);
    await _replayBackground();
    final library = _ref.read(libraryProvider).value;
    if (library == null) return;
    final AppSettings settings;
    try {
      settings = await repository.loadSettings();
    } on Object {
      return;
    }
    final today = _today;
    await repository.applySettings(
      OpenLibri(
        today,
        candidates: justReleasedCandidates(
          library,
          settings,
          today: today,
          dates: await deviceDates(),
        ),
        gone: noLongerWaiting(settings.justReleased, library),
      ),
    );
  });

  /// The library changed from [previous] to [next]: a title started, set
  /// aside, deleted or added to a plan leaves the list.
  Future<void> libraryChanged(Library? previous, Library next) => _serial(
    () async {
      final repository = _ref.read(libraryRepositoryProvider);
      final AppSettings settings;
      try {
        settings = await repository.loadSettings();
      } on Object {
        return;
      }
      if (settings.justReleased.isEmpty) return;
      final gone = noLongerWaiting(
        settings.justReleased,
        next,
        previous: previous,
      );
      if (gone.isEmpty) return;
      await repository.applySettings(
        RemoveJustReleased(
          gone,
          title: gone.length == 1 ? _titleOf(next, previous, gone.single) : '',
        ),
      );
    },
  );

  static String _titleOf(Library next, Library? previous, String key) {
    final id = key.split('#').first;
    return (next.entryById(id) ?? previous?.entryById(id))?.title ?? '';
  }

  /// A daily check ran and turned [before] into [after], and the device's
  /// dates from [datesBefore] into what they are now: the titles whose
  /// exact date it found already past count from today.
  Future<void> found(
    Library before,
    Library after, {
    DeviceDates datesBefore = DeviceDates.none,
  }) => _serial(() async {
    final repository = _ref.read(libraryRepositoryProvider);
    final AppSettings settings;
    try {
      settings = await repository.loadSettings();
    } on Object {
      return;
    }
    final today = _today;
    final late = lateFound(
      before,
      after,
      settings,
      today: today,
      datesBefore: datesBefore,
      datesAfter: await deviceDates(),
    );
    if (late.isEmpty) return;
    await repository.applySettings(AddJustReleased(today, late));
  });

  /// Dismiss on a row, or Dismiss all.
  Future<void> dismiss(List<JustReleasedRow> rows) => _serial(() async {
    if (rows.isEmpty) return;
    await _ref
        .read(libraryRepositoryProvider)
        .applySettings(
          RemoveJustReleased([
            for (final r in rows) r.key,
          ], title: rows.length == 1 ? rows.single.title : ''),
        );
  });

  /// Applies what the background job kept, through the queue, then forgets
  /// it. An operation this build cannot read is dropped.
  Future<void> _replayBackground() async {
    final file = _ref.read(backgroundFoundFileProvider);
    if (file == null) return;
    final Object? operations;
    try {
      operations = (await file.read())?['operations'];
    } on Object {
      return;
    }
    if (operations is! List || operations.isEmpty) return;
    final repository = _ref.read(libraryRepositoryProvider);
    try {
      for (final json in operations) {
        if (json is! Map<String, Object?>) continue;
        final Object operation;
        try {
          operation = decodeOperation(json);
        } on Object {
          continue;
        }
        if (operation is LibraryOperation) {
          await repository.apply(operation);
        } else if (operation is SettingsOperation) {
          await repository.applySettings(operation);
        }
      }
    } on Object {
      // Not connected: kept for the next open.
      return;
    }
    await file.write({'operations': const <Object?>[]});
  }
}
