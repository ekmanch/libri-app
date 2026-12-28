import 'package:flutter/foundation.dart';

import '../models/entry.dart';
import '../models/library.dart';
import '../models/plan.dart';
import '../operations/operations.dart';
import 'pending_queue.dart';

/// Why a queued change was not made.
enum LostWhy {
  /// The added title or plan is on GitHub already with other details,
  /// which stand.
  there,

  /// What it changes is not in GitHub's copy any more.
  gone,
}

/// A queued change that was not made, by its summary.
@immutable
class LostChange {
  const LostChange(this.summary, this.why);

  final String summary;
  final LostWhy why;

  @override
  bool operator ==(Object other) =>
      other is LostChange && other.summary == summary && other.why == why;

  @override
  int get hashCode => Object.hash(summary, why);

  @override
  String toString() => 'LostChange($summary, ${why.name})';
}

/// An added title or plan that goes by another id: every change queued after
/// [after] follows.
typedef Rename = ({int after, bool plan, String from, String to});

/// The queued changes to the library on top of another copy of it from
/// GitHub (DESIGN.md section 10b; the desktop's `sync/replay.rs`, and the
/// cases of both in `test/fixtures/replay.json`).
///
/// An added title or plan may meet its own id there. When it is the same
/// one, saved already by a save whose answer was lost, it is not added
/// again. When it is another one, both are kept: the one added here gets the
/// next number ("-2"), and every change queued after it follows.
///
/// Nothing goes missing without a word: a change that cannot be made, and an
/// added title that is there with other details, are in [lost].
class Replay {
  Replay._(this.library);

  /// Makes the [queued] changes on [library], GitHub's copy.
  factory Replay.onto(Library library, List<PendingOperation> queued) {
    final replay = Replay._(library);
    queued.forEach(replay._make);
    return replay;
  }

  Library library;

  /// The changes that were made, as they are to wait in the queue.
  final List<PendingOperation> queue = [];
  final List<Rename> renames = [];
  final List<LostChange> lost = [];

  void _make(PendingOperation pending) {
    var operation = renamed(pending.operation, renames) as LibraryOperation;
    switch (operation) {
      case AddEntry(:final entry):
        // As it is saved: a show's fields follow its only season.
        final mine = AddEntry(entry)
            .apply(library.copyWith(entries: const []))
            .entries
            .single;
        final place = _place(
          entry.id,
          (id) => switch (library.entryById(id)) {
            final theirs? => _sameEntry(mine, theirs),
            null => null,
          },
        );
        _moved(pending, plan: false, from: entry.id, to: place.id);
        if (place.taken) {
          if (library.entryById(place.id) != mine.copyWith(id: place.id)) {
            _lose(pending, LostWhy.there);
          }
          return;
        }
        operation = AddEntry(entry.copyWith(id: place.id));
      case AddPlan(:final plan):
        final place = _place(
          plan.id,
          (id) => switch (library.planById(id)) {
            final theirs? => _samePlan(plan, theirs),
            null => null,
          },
        );
        _moved(pending, plan: true, from: plan.id, to: place.id);
        if (place.taken) {
          if (!_holdsPlan(library.planById(place.id)!, plan)) {
            _lose(pending, LostWhy.there);
          }
          return;
        }
        operation = AddPlan(plan.copyWith(id: place.id));
      default:
        break;
    }
    if (!_hasTarget(operation)) {
      // Removing what is gone already is done.
      if (operation is! DeleteEntry &&
          operation is! DeletePlan &&
          operation is! RemovePlanItem) {
        _lose(pending, LostWhy.gone);
      }
      return;
    }
    try {
      library = operation.apply(library);
    } on Object catch (e) {
      debugPrint('Dropping "${pending.summary}", it no longer applies: $e');
      _lose(pending, LostWhy.gone);
      return;
    }
    queue.add(PendingOperation(pending.id, operation, pending.summary));
  }

  void _moved(
    PendingOperation pending, {
    required bool plan,
    required String from,
    required String to,
  }) {
    if (from == to) return;
    renames.add((after: pending.id, plan: plan, from: from, to: to));
  }

  void _lose(PendingOperation pending, LostWhy why) =>
      lost.add(LostChange(pending.summary, why));

  /// Whether the title and the plan [operation] changes are there; an
  /// operation on neither (a tag, every show) has nothing to miss.
  bool _hasTarget(LibraryOperation operation) {
    if (operation is AddEntry || operation is AddPlan) return true;
    final json = encodeOperation(operation);
    String? idOf(String key, String object) => switch (json[object]) {
      {'id': final String id} => id,
      _ => json[key] as String?,
    };
    final plan = idOf('planId', 'plan');
    if (plan != null) return library.planById(plan) != null;
    final entry = idOf('entryId', 'entry');
    return entry == null || library.entryById(entry) != null;
  }
}

/// Where what was added as [id] goes: [there] says whether an id is taken
/// (null when it is not), and by the same one.
({String id, bool taken}) _place(String id, bool? Function(String id) there) {
  var at = id;
  for (var number = 2; ; number++) {
    final same = there(at);
    if (same != false) return (id: at, taken: same != null);
    at = '$id-$number';
  }
}

/// Whether two entries with one id are the same title: by their online
/// links, or for one added by hand by what does not change after it was
/// added.
bool _sameEntry(Entry mine, Entry theirs) =>
    mine.source != null && theirs.source != null
    ? mine.source == theirs.source
    : mine.title == theirs.title &&
          mine.creator == theirs.creator &&
          mine.released == theirs.released &&
          mine.kind == theirs.kind &&
          mine.added == theirs.added;

/// Whether two plans with one id are the same: the name and the year, and
/// everything in [mine] is in [theirs].
bool _samePlan(Plan mine, Plan theirs) =>
    mine.name == theirs.name &&
    mine.year == theirs.year &&
    mine.items.every((item) => theirs.itemFor(item.entry) != null);

/// Whether [theirs] has all that [mine] says. Items it has beside those were
/// put in it since, and so was it started or finished.
bool _holdsPlan(Plan theirs, Plan mine) {
  Plan bare(Plan plan) =>
      plan.copyWith(id: '', started: false, finished: null, items: const []);
  return bare(mine) == bare(theirs) &&
      (theirs.started || !mine.started) &&
      (mine.finished == null || mine.finished == theirs.finished) &&
      mine.items.every(theirs.items.contains);
}

/// The [operation], to any of the files, with the ids that changed before it.
Object renamed(Object operation, Iterable<Rename> renames) {
  if (renames.isEmpty) return operation;
  Object? json = encodeOperation(operation);
  for (final rename in renames) {
    json = rename.plan ? _planRenamed(json, rename) : _renamed(json, rename);
  }
  return decodeOperation(json! as Map<String, Object?>);
}

/// An entry's id is like no other text ("movies/dune-2021"), so it is told
/// wherever it stands: the id, or a season of it ("shows/dark-2017#3").
Object? _renamed(Object? json, Rename rename) => switch (json) {
  final String text
      when text == rename.from || text.startsWith('${rename.from}#') =>
    rename.to + text.substring(rename.from.length),
  final List<Object?> items => [for (final i in items) _renamed(i, rename)],
  final Map<String, Object?> fields => {
    for (final MapEntry(:key, :value) in fields.entries)
      _renamed(key, rename)! as String: _renamed(value, rename),
  },
  _ => json,
};

/// A plan's id may be a tag's too ("halloween"): only where a plan is meant.
Object? _planRenamed(Object? json, Rename rename) {
  final fields = {...json! as Map<String, Object?>};
  if (fields['planId'] == rename.from) fields['planId'] = rename.to;
  if (fields['plan'] case final Map<String, Object?> plan
      when plan['id'] == rename.from) {
    fields['plan'] = {...plan, 'id': rename.to};
  }
  return fields;
}
