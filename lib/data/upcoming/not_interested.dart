import '../lookup/movie_dates.dart';
import '../lookup/season_parts.dart';
import '../lookup/series_check.dart';
import '../models/app_settings.dart';
import '../models/library.dart';
import '../models/released.dart';
import 'creator_lookup.dart';

/// The Not interested keys of [settings] whose rows cannot come back, so
/// they can be forgotten (`ForgetNotInterested`) and the list does not grow
/// for ever: an entry's id when the entry is gone or its release is out, a
/// season key when the show or the season is gone or the season has been
/// out for longer than Discover lists it ([isInDiscover]), the
/// key of a season's later part (`anime/frieren#3.2`) or of a show's "New
/// episodes" row (`anime/one-punch-man#new`) when the show is gone or the
/// season check no longer records it as still to come ([comingParts]), and
/// a lookup id when the recorded part or release has been out for as long
/// (a movie by its digital date in [movieDates] too) or an entry with that
/// id is in the library by now. A lookup id that nothing records
/// (a release of a creator since unfollowed, a part of a series no longer
/// followed) is kept: re-following must not bring the row back.
List<String> staleNotInterested(
  AppSettings settings,
  Library library, {
  required List<UpcomingPart> parts,
  required List<FoundRelease> releases,
  List<ComingPart> comingParts = const [],
  Map<String, MovieDates> movieDates = const {},
  required DateTime today,
}) {
  final day = DateTime(today.year, today.month, today.day);
  final owned = {for (final e in library.entries) ?e.source};
  final partDates = {for (final p in parts) ?p.source: p.released};
  final releaseDates = {for (final r in releases) r.key: r.match.released};
  final stale = <String>[];
  for (final key in settings.notInterested) {
    final hash = key.indexOf('#');
    if (hash > 0 && int.tryParse(key.substring(hash + 1)) == null) {
      // A part of a season, or new episodes: numbered in the show's
      // split, and only the season check's record knows them.
      final ahead = comingParts.any(
        (p) => p.key == key && !p.released.isReleasedOn(day),
      );
      if (library.entryById(key.substring(0, hash)) == null || !ahead) {
        stale.add(key);
      }
      continue;
    }
    if (hash > 0) {
      final show = library.entryById(key.substring(0, hash));
      final number = int.parse(key.substring(hash + 1));
      final season = show?.seasons
          ?.where((s) => s.season == number)
          .firstOrNull;
      final listed =
          show != null &&
          season != null &&
          (!season.isOut(show.seasons!, day) ||
              (season.released != null &&
                  isRecentlyOut(season.released!, day)));
      if (!listed) stale.add(key);
      continue;
    }
    final entry = library.entryById(key);
    if (entry != null) {
      final released = entry.released;
      if (released != null && released.isReleasedOn(day)) stale.add(key);
      continue;
    }
    if (owned.contains(key)) {
      stale.add(key);
      continue;
    }
    if (key.contains('/') && !key.contains(':')) {
      // An entry id that is no longer in the library.
      stale.add(key);
      continue;
    }
    final released = releaseDates.containsKey(key)
        ? releaseDates[key]
        : partDates[key];
    if (released != null &&
        !isRecentOrAhead(released, day) &&
        !isRecentOrAhead(movieDates[key]?.digital, day)) {
      stale.add(key);
    }
  }
  return stale;
}

/// The Hide from Coming soon keys of [settings] that no longer hide a row
/// (`AppSettings.hiddenReleased`): the entry, the season or the part is
/// gone, or its thirty days are over ([staysListed]). A title whose date
/// was moved ahead again keeps its key, which hides nothing until it is
/// out.
List<String> staleHiddenReleased(
  AppSettings settings,
  Library library, {
  List<ComingPart> comingParts = const [],
  Map<String, MovieDates> movieDates = const {},
  required DateTime today,
}) {
  bool over(Released? released) =>
      released == null ||
      (released.isReleasedOn(today) && !staysListed(released, today));
  return [
    for (final key in settings.hiddenReleased)
      if (switch (key.split('#')) {
        [final id] => switch (library.entryById(id)) {
          final entry? => over(
            shownRelease(
              entry.released,
              movieDates[entry.source],
              settings.releaseDates,
            ),
          ),
          null => true,
        },
        [final id, final number] => switch (int.tryParse(number)) {
          final season? => over(
            library
                .entryById(id)
                ?.seasons
                ?.where((s) => s.season == season)
                .firstOrNull
                ?.released,
          ),
          null =>
            library.entryById(id) == null ||
                over(
                  comingParts.where((p) => p.key == key).firstOrNull?.released,
                ),
        },
        _ => true,
      })
        key,
  ];
}
