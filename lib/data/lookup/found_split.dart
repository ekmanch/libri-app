import '../models/entry.dart';
import '../models/library.dart';
import '../storage/json_file.dart';
import 'season_split_service.dart';

/// The split each show's seasons were found to be in from their shape, by
/// entry id, for a show that names none (`seasons_from`; DESIGN.md 10c):
/// the daily season check records it, and the next change saved to the
/// entry writes it, so neither app has to guess again. Kept on the phone,
/// never in `library.json`.
abstract class FoundSplitStore {
  Future<Map<String, String>> read();

  Future<void> write(Map<String, String> splits);
}

/// `found_splits.json` under the cache folder:
/// `{"splits": {"anime/frieren-2023": "anilist"}}`. A cleared cache only
/// means the split is worked out again by the next check.
class FileFoundSplitStore implements FoundSplitStore {
  FileFoundSplitStore(this._file);

  final JsonFile _file;

  @override
  Future<Map<String, String>> read() async {
    final splits = (await _file.read())?['splits'];
    return {
      if (splits is Map)
        for (final MapEntry(:key, :value) in splits.entries)
          if (key is String && value is String) key: value,
    };
  }

  @override
  Future<void> write(Map<String, String> splits) => _file.write({
    'splits': {for (final id in splits.keys.toList()..sort()) id: splits[id]},
  });
}

class MemoryFoundSplitStore implements FoundSplitStore {
  MemoryFoundSplitStore([Map<String, String>? splits])
    : _splits = splits ?? const {};

  Map<String, String> _splits;

  @override
  Future<Map<String, String>> read() async => _splits;

  @override
  Future<void> write(Map<String, String> splits) async => _splits = splits;
}

/// The split [entry]'s seasons were found to be in, for an entry that
/// names none ([Entry.lacksSplit]); null when nothing has told yet.
typedef FindSplit = Future<String?> Function(Entry entry);

/// [FindSplit] from what the phone knows: the split the daily check
/// recorded for the entry ([store]), else the one its seasons' shape fits
/// among the splits kept for it ([SeasonSplitService.currentId], which is
/// what its season names and episodes are read by). Never asks a lookup.
FindSplit findSplitIn(FoundSplitStore store, SeasonSplitService splits) =>
    (entry) async {
      if (!entry.lacksSplit) return null;
      return (await store.read())[entry.id] ?? await splits.currentId(entry);
    };

/// The entries of [after] that a change made to [before] touched and that
/// still name no split ([Entry.lacksSplit]): those whose split, once
/// found, is written with that change. An entry the change added is not
/// one: the form writes a new entry's split itself.
List<Entry> changedWithoutSplit(Library before, Library after) => [
  for (final entry in after.entries)
    if (entry.lacksSplit)
      if (before.entryById(entry.id) case final old?
          when !identical(old, entry) && old != entry)
        entry,
];
