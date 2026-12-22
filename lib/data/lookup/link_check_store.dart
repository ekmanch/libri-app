import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/day.dart';
import '../models/entry.dart';
import '../models/entry_kind.dart';
import '../models/library.dart';
import '../models/link_snapshot.dart';
import '../models/media_type.dart';
import '../models/online_matches.dart';
import '../storage/json_file.dart';
import 'link_check.dart';
import 'lookup_service.dart';

/// The most titles checked in a day, and how many days after a full pass
/// began the next one does.
const linkChecksADay = 200;
const _passDays = 14;

/// How long the checks wait after an answer that said nothing.
const _pause = Duration(minutes: 15);

/// The last full pass: the day it was done, and how many titles it went
/// through by type, the songs left out.
typedef FullLinkCheck = ({DateTime day, Map<MediaType, int> counts});

/// When a title was last checked, by which link (empty for an album without
/// one), and the days that link was not found on.
typedef _Checked = ({String source, DateTime day, List<DateTime> misses});

/// What this phone remembers of the background check of the online links
/// (DESIGN.md 10c), so that a full pass spreads over days: `link_checks.json`
/// in the app's storage and the folder `links` beside it with what each link
/// last showed. Never in the library repo, which holds findings alone. In
/// memory without a folder (the tests, the walks).
class LinkCheckStore extends ChangeNotifier {
  LinkCheckStore({Directory? directory})
    : _file = directory == null
          ? null
          : JsonFile(
              File(
                '${directory.path}${Platform.pathSeparator}link_checks.json',
              ),
            ),
      _folder = directory == null
          ? null
          : Directory('${directory.path}${Platform.pathSeparator}links');

  final JsonFile? _file;
  final Directory? _folder;

  final _checked = <String, _Checked>{};

  /// The day the pass under way began.
  DateTime? _pass;
  FullLinkCheck? _full;
  DateTime? _nudged;
  ({DateTime day, int count})? _spent;
  final _snapshots = <String, LinkSnapshot>{};

  /// The title being checked.
  String? _looking;

  /// The titles whose checks got no answer since the app opened: they come
  /// after the others, so one a source chokes on never holds them up.
  final _stalled = <String>[];
  DateTime? _pausedUntil;

  Future<void>? _loading;

  FullLinkCheck? get full => _full;

  /// When the home last mentioned what is new.
  DateTime? get nudged => _nudged;

  /// Whether the record was read, so [nudged] says something.
  bool get isLoaded => _loaded;
  bool _loaded = false;

  /// Reads the record once.
  Future<void> load() => _loading ??= () async {
    final json = await _file?.read();
    _loaded = true;
    if (json == null) return;
    _pass = tryDay(json['pass']);
    _nudged = tryDay(json['nudged']);
    if ((tryDay(json['spent_on']), json['spent']) case (
      final day?,
      final int count,
    )) {
      _spent = (day: day, count: count);
    }
    if (json['full'] case final Map<String, Object?> full) {
      final counts = full['counts'];
      if (tryDay(full['day']) case final day?) {
        _full = (
          day: day,
          counts: {
            for (final type in MediaType.values)
              if (counts is Map<String, Object?>)
                if (counts[type.name] case final int count) type: count,
          },
        );
      }
    }
    if (json['checked'] case final Map<String, Object?> rows) {
      for (final MapEntry(key: id, value: row) in rows.entries) {
        if (row is! Map<String, Object?>) continue;
        final day = tryDay(row['day']);
        if (day == null) continue;
        final misses = row['not_found'];
        _checked[id] = (
          source: row['source'] as String? ?? '',
          day: day,
          misses: [
            if (misses is List<Object?>)
              for (final miss in misses) ?tryDay(miss),
          ],
        );
      }
    }
    notifyListeners();
  }();

  void _save() {
    notifyListeners();
    final file = _file;
    if (file == null) return;
    String? text(DateTime? day) => day == null ? null : dayText(day);
    final write = file.write({
      'pass': text(_pass),
      'full': {
        'day': text(_full?.day),
        'counts': {
          for (final MapEntry(key: type, value: count)
              in (_full?.counts ?? const <MediaType, int>{}).entries)
            type.name: count,
        },
      },
      'nudged': text(_nudged),
      'spent_on': text(_spent?.day),
      'spent': _spent?.count ?? 0,
      'checked': {
        for (final MapEntry(key: id, value: row) in _checked.entries)
          id: {
            'source': row.source,
            'day': dayText(row.day),
            if (row.misses.isNotEmpty)
              'not_found': [for (final day in row.misses) dayText(day)],
          },
      },
    });
    // A record that could not be written costs a check made twice.
    unawaited(write.catchError((Object e) => debugPrint('link checks: $e')));
  }

  // What each link last showed.

  /// The key of what a link showed that Libri put another in the place of,
  /// for Undo.
  static String before(String entryId) => '$entryId~before';

  JsonFile? _snapshotFile(String key) {
    final folder = _folder;
    if (folder == null) return null;
    return JsonFile(
      File('${folder.path}${Platform.pathSeparator}${_fileName(key)}'),
    );
  }

  static String _fileName(String key) =>
      '${key.replaceAll(RegExp(r'[/\\]'), '.')}.json';

  /// What the link [source] kept under [key] showed when it was last read
  /// here; null for another link, or none.
  Future<LinkSnapshot?> snapshot(String key, String source) async {
    final known =
        _snapshots[key] ??
        LinkSnapshot.fromJson(await _snapshotFile(key)?.read());
    return known?.source == source ? known : null;
  }

  /// Keeps what a link shows now.
  Future<void> keep(String key, LinkSnapshot snapshot) async {
    final file = _snapshotFile(key);
    if (file == null) {
      _snapshots[key] = snapshot;
      return;
    }
    try {
      await file.write(snapshot.toJson());
    } on Object catch (e) {
      debugPrint('link snapshot: $e');
    }
  }

  // What is next.

  /// Whether the background check goes through the entry at all: a link whose
  /// source can be asked, or an album that may be suggested a match.
  static bool covers(
    Entry entry,
    OnlineMatches matches,
    LookupService lookups,
  ) => switch (entry.source) {
    final source? => lookups.sourceOf(source)?.isConfigured ?? false,
    null => entry.isUnlinkedAlbum && !matches.isQuiet(entry.id),
  };

  /// The first title to check now, which then counts as under way; null
  /// while another is, after one that got no answer, once the day's are
  /// done, and between two passes.
  Entry? next(
    Library library,
    OnlineMatches matches,
    LookupService lookups, {
    required DateTime now,
  }) {
    final today = dayOf(now);
    final paused = _pausedUntil;
    if (_looking != null || (paused != null && now.isBefore(paused))) {
      return null;
    }
    if (_spent case (:final day, :final count)
        when day == today && count >= linkChecksADay) {
      return null;
    }
    Entry start(Entry entry) {
      _looking = entry.id;
      return entry;
    }

    final again = _again(library, today);
    final last = _pass;
    final done = last != null && _full != null && !_full!.day.isBefore(last);
    if (done && daysBetween(last, today) < _passDays) {
      // The last pass is done: the next one begins two weeks after it did.
      return again == null ? null : start(again);
    }
    final pass = last == null || done ? _pass = today : last;
    if (again != null) return start(again);
    final covered = [
      for (final entry in library.entries)
        if (covers(entry, matches, lookups)) entry,
    ];
    final due = [
      for (final entry in covered)
        if (!_isDone(entry, pass)) entry,
    ];
    if (due.isNotEmpty) {
      final fresh = due.where((e) => !_stalled.contains(e.id)).firstOrNull;
      if (fresh != null) return start(fresh);
      due.sort((a, b) => _stalled.indexOf(a.id) - _stalled.indexOf(b.id));
      return start(due.first);
    }
    // A pass over nothing (no title yet) is no pass.
    if (covered.isNotEmpty) {
      final counts = <MediaType, int>{};
      for (final entry in covered) {
        if (entry.kind == EntryKind.song) continue;
        counts[entry.type] = (counts[entry.type] ?? 0) + 1;
      }
      _full = (day: today, counts: counts);
      final ids = {for (final entry in library.entries) entry.id};
      _checked.removeWhere((id, _) => !ids.contains(id));
      _save();
      unawaited(_prune(ids));
    }
    return null;
  }

  /// Drops what the links of entries that are gone showed.
  Future<void> _prune(Set<String> ids) async {
    final folder = _folder;
    if (folder == null) return;
    final keep = {
      for (final id in ids) ...[_fileName(id), _fileName(before(id))],
    };
    try {
      if (!await folder.exists()) return;
      await for (final file in folder.list()) {
        if (!keep.contains(file.uri.pathSegments.last)) await file.delete();
      }
    } on FileSystemException catch (e) {
      debugPrint('link snapshots: $e');
    }
  }

  /// Whether the entry was checked, by the link it has, since the pass
  /// began.
  bool _isDone(Entry entry, DateTime pass) => switch (_checked[entry.id]) {
    final row? => row.source == (entry.source ?? '') && !row.day.isBefore(pass),
    null => false,
  };

  /// A title whose link was not found lately, once it may count again.
  Entry? _again(Library library, DateTime today) {
    for (final id in _checked.keys.toList()..sort()) {
      final row = _checked[id]!;
      if (row.misses.isEmpty ||
          daysBetween(row.misses.last, today) < missesApart ||
          !row.day.isBefore(today)) {
        continue;
      }
      final entry = library.entryById(id);
      if (entry != null && entry.source == row.source) return entry;
    }
    return null;
  }

  /// The days the link [source] of the entry was not found on so far.
  List<DateTime> misses(String entryId, String source) =>
      switch (_checked[entryId]) {
        final row? when row.source == source => row.misses,
        _ => const [],
      };

  /// A check came back: the title is done for this pass, with the days its
  /// link was not found on.
  void finish(
    String entryId, {
    required String source,
    required DateTime now,
    List<DateTime> misses = const [],
  }) {
    final today = dayOf(now);
    _looking = null;
    _pausedUntil = null;
    _stalled.remove(entryId);
    _checked[entryId] = (source: source, day: today, misses: misses);
    final spent = _spent;
    _spent = (
      day: today,
      count: spent != null && spent.day == today ? spent.count + 1 : 1,
    );
    _save();
  }

  /// A check got no answer: the title stays due, and the next check waits a
  /// while. The one that failed last goes last.
  void failed(DateTime now) {
    if (_looking case final id?) {
      _stalled
        ..remove(id)
        ..add(id);
    }
    _looking = null;
    _pausedUntil = now.add(_pause);
  }

  /// The home mentioned what is new.
  void mentioned(DateTime today) {
    _nudged = dayOf(today);
    _save();
  }

  /// How far the first pass is: the titles done and all there are to check;
  /// null before it began, and once a pass was done.
  ({int done, int all})? progress(
    Library library,
    OnlineMatches matches,
    LookupService lookups,
  ) {
    final pass = _pass;
    if (pass == null || _full != null) return null;
    var (done, all) = (0, 0);
    for (final entry in library.entries) {
      if (!covers(entry, matches, lookups)) continue;
      all++;
      if (_isDone(entry, pass)) done++;
    }
    return (done: done, all: all);
  }

  /// Waits for the last write, for the tests.
  @visibleForTesting
  Future<void> flush() async => _file?.flush();

  /// Sets the last full pass, for the walks and the demo.
  @visibleForTesting
  void showFull(FullLinkCheck full) {
    _pass = full.day;
    _full = full;
    notifyListeners();
  }

  /// The record as text, for the tests.
  @visibleForTesting
  String get text => jsonEncode({
    for (final MapEntry(key: id, value: row) in _checked.entries)
      id: [
        row.source,
        dayText(row.day),
        for (final d in row.misses) dayText(d),
      ],
  });
}
