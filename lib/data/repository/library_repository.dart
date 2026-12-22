import '../lookup/found_split.dart';
import '../lookup/season_check.dart';
import '../models/app_settings.dart';
import '../models/library.dart';
import '../models/online_matches.dart';
import '../operations/library_operation.dart';
import '../operations/match_operations.dart';
import '../operations/season_operations.dart';
import '../operations/settings_operations.dart';

/// The only way the app reads and changes the library, and the files kept
/// with it: the settings (`settings.json`) and what the owner answered
/// about online matches (`matches.json`, DESIGN.md section 8).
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

  /// Loads what the owner answered about online matches.
  Future<OnlineMatches> loadMatches();

  /// Emits the current answers first, then every change.
  Stream<OnlineMatches> watchMatches();

  /// Applies one change to them and returns the result.
  Future<OnlineMatches> applyMatches(MatchOperation operation);
}

/// Keeps `matches.json` in step with the library: a deleted entry takes its
/// rows with it, and an album that was connected the matches it declined
/// ([tidyAfter]), in the same save.
mixin TidiesMatches implements LibraryRepository {
  /// Call in [apply] once the change is applied, with the library [before]
  /// and [after] it.
  Future<void> tidyMatches(Library before, Library after) async {
    if (identical(before, after)) return;
    final operations = tidyAfter(await loadMatches(), before, after);
    for (final operation in operations) {
      await applyMatches(operation);
    }
  }
}

/// A repository that saves a show's split once it is known (DESIGN.md
/// 10c): an entry with seasons that names no split (`seasons_from`) has
/// the one found from their shape ([findSplit]) written with the next
/// change saved to it, as a change of its own right after ("Save the
/// split of the seasons of X (anilist)"). Nothing is written for the
/// split alone, and nothing while [findSplit] is null.
///
/// It also tells when an edit moves a show into another split
/// ([onSplitChanged]), so the season check can ask that show again at
/// once.
mixin SavesFoundSplits implements LibraryRepository {
  /// Set by the provider that builds the repository.
  FindSplit? findSplit;

  /// Hears the id of a show an edit just moved into another split, onto
  /// another TMDB show or another lookup id ([SeasonCheck.splitChange]),
  /// once the change is applied. Set by the provider that builds the
  /// repository; null for none.
  void Function(String entryId)? onSplitChanged;

  /// Call in [apply] once [operation] is applied, with the library
  /// [before] it.
  void noteSplitChange(LibraryOperation operation, Library before) {
    final changed = onSplitChanged;
    if (changed == null) return;
    if (SeasonCheck.splitChange(operation, before) case final id?) changed(id);
  }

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
