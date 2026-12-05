import '../lookup/found_split.dart';
import '../models/app_settings.dart';
import '../models/library.dart';
import '../operations/library_operation.dart';
import '../operations/season_operations.dart';
import '../operations/settings_operations.dart';

/// The only way the app reads and changes the library, and the settings
/// kept with it (`settings.json`, DESIGN.md section 8).
///
/// Widgets never know which implementation they have: a fixture in phase 1,
/// a local file in phase 2, the GitHub repo in phase 4.
abstract class LibraryRepository {
  /// Loads the library. Later calls may return a cached copy.
  Future<Library> load();

  /// Emits the current library first, then every change.
  Stream<Library> watch();

  /// Applies one operation and returns the resulting library.
  Future<Library> apply(LibraryOperation operation);

  /// Loads the settings. Later calls may return a cached copy.
  Future<AppSettings> loadSettings();

  /// Emits the current settings first, then every change.
  Stream<AppSettings> watchSettings();

  /// Applies one settings operation and returns the resulting settings.
  Future<AppSettings> applySettings(SettingsOperation operation);
}

/// A repository that saves a show's split once it is known (DESIGN.md
/// 10c): an entry with seasons that names no split (`seasons_from`) has
/// the one found from their shape ([findSplit]) written with the next
/// change saved to it, as a change of its own right after ("Save the
/// split of the seasons of X (anilist)"). Nothing is written for the
/// split alone, and nothing while [findSplit] is null.
mixin SavesFoundSplits implements LibraryRepository {
  /// Set by the provider that builds the repository.
  FindSplit? findSplit;

  /// Call at the end of [apply] with the library [before] the change and
  /// [after] it; returns the library with the splits written. A split
  /// that cannot be found now waits for the entry's next change.
  Future<Library> saveFoundSplits(Library before, Library after) async {
    final find = findSplit;
    if (find == null) return after;
    var result = after;
    for (final entry in changedWithoutSplit(before, after)) {
      try {
        final from = await find(entry);
        if (from != null) result = await apply(SaveSeasonSplit(entry.id, from));
      } on Object {
        // The change itself is saved; the split goes with a later one.
      }
    }
    return result;
  }
}
