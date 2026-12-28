import 'package:json_annotation/json_annotation.dart';

import '../covers/cover_files.dart';
import '../discs.dart';
import '../lookup/text_clean.dart';
import '../models/entry.dart';
import '../models/entry_id.dart';
import '../models/entry_kind.dart';
import '../models/entry_status.dart';
import '../models/library.dart';
import '../models/media_type.dart';
import '../models/released.dart';
import '../models/season.dart';
import '../models/tag_category.dart';
import '../models/track.dart';
import 'library_operation.dart';

part 'entry_operations.g.dart';

/// The entry's title for a summary, or its id when it is gone.
String _title(Library library, String entryId) =>
    library.entryById(entryId)?.title ?? entryId;

/// Mid-sentence status words: "want", "in progress", "done", "DNF".
String _statusWord(EntryStatus status) => switch (status) {
  EntryStatus.want => 'want',
  EntryStatus.inProgress => 'in progress',
  EntryStatus.done => 'done',
  EntryStatus.dnf => 'DNF',
};

/// [entry] with [status]. A show's (or anime series') status comes from
/// its seasons: one season takes the status; with more, every season that
/// is out does, so ticking a show in a plan marks what has aired Done.
Entry _withStatus(Entry entry, EntryStatus status) {
  final seasons = entry.seasons;
  if (!entry.usesSeasons || seasons == null || seasons.isEmpty) {
    return entry.copyWith(status: status);
  }
  final today = seasonClock();
  return entry.withSeasons([
    for (final s in seasons)
      seasons.length == 1 || !s.isAhead(seasons, today)
          ? s.copyWith(status: status, fresh: null)
          : s,
  ], today: today);
}

/// A show's status as its seasons give it; other entries as they are.
Entry _derived(Entry entry) => _withTidyCover(
  entry.usesSeasons && (entry.seasons?.isNotEmpty ?? false)
      ? entry.withSeasons(entry.seasons)
      : entry,
);

/// `cover_keep_mine` is only ever true, and only beside one of the owner's
/// own covers: anything else is left out.
Entry _withTidyCover(Entry entry) =>
    entry.coverKeepMine == null ||
        (entry.coverKeepMine! && isRepoCover(entry.coverFrom))
    ? entry
    : entry.copyWith(coverKeepMine: null);

/// [entry] with its category picks tidied against [library]'s tag map: a
/// pick only for a tag on the entry that is in more than one category,
/// each in category order, and no key at all when none is left.
Entry _withTidyTagPicks(Library library, Entry entry) {
  final picks = entry.tagCategories;
  final tidy = <String, List<TagCategory>>{};
  for (final tag in entry.tags) {
    final all = library.categoriesOf(tag);
    if (all.length < 2) continue;
    final picked = picks?[tag];
    tidy[tag] = picked == null || picked.isEmpty
        ? all
        : [
            for (final c in all)
              if (picked.contains(c)) c,
          ];
    if (tidy[tag]!.isEmpty) tidy[tag] = all;
  }
  return entry.copyWith(tagCategories: tidy.isEmpty ? null : tidy);
}

/// Replaces the entry with the same id in place. Missing: unchanged.
Library _replaceEntry(Library library, Entry entry) {
  final index = library.entries.indexWhere((e) => e.id == entry.id);
  if (index < 0) return library;
  final entries = [...library.entries];
  entries[index] = entry;
  return library.copyWith(entries: entries);
}

@JsonSerializable()
class SetStatus extends LibraryOperation {
  const SetStatus(this.entryId, this.status);

  factory SetStatus.fromJson(Map<String, Object?> json) =>
      _$SetStatusFromJson(json);

  Map<String, Object?> toJson() => _$SetStatusToJson(this);

  final String entryId;
  final EntryStatus status;

  @override
  Library apply(Library library) {
    final entry = library.entryById(entryId);
    if (entry == null) return library;
    if (!EntryStatus.optionsForEntry(entry).contains(status)) {
      throw ArgumentError.value(
        status,
        'status',
        'not allowed for ${entry.type.name}',
      );
    }
    return _replaceEntry(library, _withStatus(entry, status));
  }

  @override
  String summary(Library before) =>
      'Mark ${_title(before, entryId)} as ${_statusWord(status)}';
}

/// Makes the entry's cover the one that stands for its series in the
/// library list (Library › Series page (from a series row): Cover): sets
/// `cover` on the entry's `series` and clears it on every other part of the
/// same series (same type, same name). Part 1 stands in when no part is
/// marked, so marking part 1 just clears the rest. An entry in no series,
/// or a missing one, changes nothing.
@JsonSerializable()
class SetSeriesCover extends LibraryOperation {
  const SetSeriesCover(this.entryId);

  factory SetSeriesCover.fromJson(Map<String, Object?> json) =>
      _$SetSeriesCoverFromJson(json);

  Map<String, Object?> toJson() => _$SetSeriesCoverToJson(this);

  final String entryId;

  @override
  Library apply(Library library) {
    final entry = library.entryById(entryId);
    final series = entry?.series;
    if (entry == null || series == null) return library;
    return library.copyWith(
      entries: [
        for (final e in library.entries)
          if (e.id == entryId)
            e.copyWith(series: series.copyWith(cover: true))
          else if (e.type == entry.type &&
              e.series != null &&
              e.series!.cover == true &&
              sameTitle(e.series!.name, series.name))
            e.copyWith(series: e.series!.copyWith(cover: null))
          else
            e,
      ],
    );
  }

  @override
  String summary(Library before) =>
      'Use ${_title(before, entryId)} as the cover of its series';
}

/// Sets the cover an entry shows (Add / edit entry › Pick a cover, and
/// Settings › Your covers: review when a cover in use is deleted):
/// [coverFrom] is the lookup id of another match, "repo:" and the path of
/// one of the owner's files, or null for the match's own cover. [keepMine]
/// writes `cover_keep_mine`, which only stays beside one of the owner's
/// files. A missing entry changes nothing. With [ifNone] the cover is set
/// only while the entry has no `cover_from`: the default cover of an
/// anime (TMDB's poster), which never replaces a cover picked meanwhile,
/// here or on another device.
@JsonSerializable()
class SetCover extends LibraryOperation {
  const SetCover(
    this.entryId, {
    this.coverFrom,
    this.keepMine = false,
    this.ifNone = false,
  });

  factory SetCover.fromJson(Map<String, Object?> json) =>
      _$SetCoverFromJson(json);

  Map<String, Object?> toJson() => _$SetCoverToJson(this);

  final String entryId;
  final String? coverFrom;
  final bool keepMine;

  final bool ifNone;

  @override
  Library apply(Library library) {
    final entry = library.entryById(entryId);
    if (entry == null) return library;
    if (ifNone && entry.coverFrom != null) return library;
    final next = _withTidyCover(
      entry.copyWith(
        coverFrom: coverFrom,
        coverKeepMine: keepMine ? true : null,
      ),
    );
    return next == entry ? library : _replaceEntry(library, next);
  }

  @override
  String summary(Library before) {
    final title = _title(before, entryId);
    if (isRepoCover(coverFrom)) {
      return before.entryById(entryId)?.coverFrom == coverFrom
          ? 'Keep your own cover for $title'
          : 'Use your own cover for $title';
    }
    return 'Change the cover of $title';
  }
}

/// Links an anime to the TMDB show its episode titles come from
/// (`Entry.tmdb`), when the daily check found one for an anime without it.
@JsonSerializable()
class SetTmdbShow extends LibraryOperation {
  const SetTmdbShow(this.entryId, this.tmdb);

  factory SetTmdbShow.fromJson(Map<String, Object?> json) =>
      _$SetTmdbShowFromJson(json);

  Map<String, Object?> toJson() => _$SetTmdbShowToJson(this);

  final String entryId;
  final String tmdb;

  /// Only an anime that has none gets it: one set in the meantime (a pick
  /// on another device) stays.
  @override
  Library apply(Library library) {
    final entry = library.entryById(entryId);
    if (entry == null ||
        entry.type != MediaType.anime ||
        entry.kind == EntryKind.movie ||
        entry.tmdb != null) {
      return library;
    }
    return _replaceEntry(library, entry.copyWith(tmdb: tmdb));
  }

  @override
  String summary(Library before) =>
      'Link ${_title(before, entryId)} to its TMDB show';
}

/// Sets an anime's kind, series or movie, when the lookup tells the daily
/// check which it is (an anime linked to AniList before kinds existed).
/// Only the kind changes; the seasons of a series come with [AddSeasons].
@JsonSerializable()
class SetKind extends LibraryOperation {
  const SetKind(this.entryId, this.kind);

  factory SetKind.fromJson(Map<String, Object?> json) =>
      _$SetKindFromJson(json);

  Map<String, Object?> toJson() => _$SetKindToJson(this);

  final String entryId;
  final EntryKind kind;

  @override
  Library apply(Library library) {
    final entry = library.entryById(entryId);
    if (entry == null) return library;
    final allowed = switch (entry.type) {
      MediaType.music => EntryKind.musicKinds,
      MediaType.anime => EntryKind.animeKinds,
      _ => const <EntryKind>[],
    };
    if (!allowed.contains(kind)) {
      throw ArgumentError.value(
        kind,
        'kind',
        'not allowed for ${entry.type.name}',
      );
    }
    return _replaceEntry(library, entry.copyWith(kind: kind));
  }

  @override
  String summary(Library before) {
    final word = switch (kind) {
      EntryKind.album => 'an album',
      EntryKind.song => 'a song',
      EntryKind.series => 'a series',
      EntryKind.movie => 'a movie',
    };
    return 'Mark ${_title(before, entryId)} as $word';
  }
}

/// Sets an entry's release date to what the lookup has now, from the daily
/// check of entries not out yet (Library › Home: Coming soon). A show or an
/// anime series has no date of its own (its seasons carry them, and
/// [SetSeasonDates] keeps those), so on one nothing changes.
@JsonSerializable()
class SetReleased extends LibraryOperation {
  const SetReleased(this.entryId, this.released);

  factory SetReleased.fromJson(Map<String, Object?> json) =>
      _$SetReleasedFromJson(json);

  Map<String, Object?> toJson() => _$SetReleasedToJson(this);

  final String entryId;

  @ReleasedConverter()
  final Released released;

  @override
  Library apply(Library library) {
    final entry = library.entryById(entryId);
    if (entry == null || entry.usesSeasons) return library;
    return _replaceEntry(library, entry.copyWith(released: released));
  }

  @override
  String summary(Library before) =>
      'Update the release date of ${_title(before, entryId)}';
}

@JsonSerializable()
class SetRating extends LibraryOperation {
  const SetRating(this.entryId, this.rating)
    : assert(rating == null || (rating >= 1 && rating <= 10));

  factory SetRating.fromJson(Map<String, Object?> json) =>
      _$SetRatingFromJson(json);

  Map<String, Object?> toJson() => _$SetRatingToJson(this);

  final String entryId;

  /// 1 to 10, or null to clear.
  final int? rating;

  @override
  Library apply(Library library) {
    final entry = library.entryById(entryId);
    if (entry == null) return library;
    return _replaceEntry(library, entry.copyWith(rating: rating));
  }

  @override
  String summary(Library before) => rating == null
      ? 'Clear the rating of ${_title(before, entryId)}'
      : 'Rate ${_title(before, entryId)} $rating of 10';
}

/// Appends an entry. The caller builds the id with [EntryId.generate]; if
/// that id is taken by the time the operation runs (after a sync conflict),
/// a numeric suffix is added. Tags the entry uses must already exist in the
/// tag map (see [AddTag]).
@JsonSerializable()
class AddEntry extends LibraryOperation {
  const AddEntry(this.entry);

  factory AddEntry.fromJson(Map<String, Object?> json) =>
      _$AddEntryFromJson(json);

  Map<String, Object?> toJson() => _$AddEntryToJson(this);

  final Entry entry;

  @override
  Library apply(Library library) {
    final id = EntryId.unique(entry.id, library.entries.map((e) => e.id));
    return library.copyWith(
      entries: [
        ...library.entries,
        _withTidyTagPicks(library, _derived(entry)).copyWith(id: id),
      ],
    );
  }

  @override
  String summary(Library before) => 'Add ${entry.title}';
}

/// Replaces an entry in place, keeping its id and position.
@JsonSerializable()
class UpdateEntry extends LibraryOperation {
  const UpdateEntry(this.entry);

  factory UpdateEntry.fromJson(Map<String, Object?> json) =>
      _$UpdateEntryFromJson(json);

  Map<String, Object?> toJson() => _$UpdateEntryToJson(this);

  final Entry entry;

  @override
  Library apply(Library library) {
    if (library.entryById(entry.id) == null) return library;
    return _replaceEntry(
      library,
      _withTidyTagPicks(library, _derived(entry)),
    ).withUnusedTagsRemoved();
  }

  @override
  String summary(Library before) => 'Edit ${entry.title}';
}

/// Removes an entry everywhere: from the list and from every plan.
@JsonSerializable()
class DeleteEntry extends LibraryOperation {
  const DeleteEntry(this.entryId);

  factory DeleteEntry.fromJson(Map<String, Object?> json) =>
      _$DeleteEntryFromJson(json);

  Map<String, Object?> toJson() => _$DeleteEntryToJson(this);

  final String entryId;

  @override
  Library apply(Library library) {
    if (library.entryById(entryId) == null) return library;
    return library
        .copyWith(
          entries: library.entries.where((e) => e.id != entryId).toList(),
          plans: [
            for (final plan in library.plans)
              plan.copyWith(
                items: plan.items.where((i) => i.entry != entryId).toList(),
              ),
          ],
        )
        .withUnusedTagsRemoved();
  }

  @override
  String summary(Library before) => 'Delete ${_title(before, entryId)}';
}

/// Replaces an album's own track list, made by hand (Add and edit › Edit
/// tracks): the tracks in order, each with the rating it carries, on the disc
/// it says, and [discNames] by the same numbers. The discs and the tracks of
/// each are numbered from 1 here ([numberedTracks]). An empty list stores
/// none.
@JsonSerializable()
class SetTracks extends LibraryOperation {
  const SetTracks(this.entryId, this.tracks, {this.discNames = const {}});

  factory SetTracks.fromJson(Map<String, Object?> json) =>
      _$SetTracksFromJson(json);

  Map<String, Object?> toJson() => _$SetTracksToJson(this);

  final String entryId;
  final List<Track> tracks;

  /// Written into the queue only when there are any.
  @JsonKey(toJson: _namesToJson, includeIfNull: false)
  final Map<int, String> discNames;

  static Map<String, String>? _namesToJson(Map<int, String> names) =>
      names.isEmpty
      ? null
      : {for (final MapEntry(:key, :value) in names.entries) '$key': value};

  @override
  Library apply(Library library) {
    _checkRatings(tracks);
    final entry = library.entryById(entryId);
    if (entry == null) return library;
    final (tracks: list, :names) = numberedTracks(tracks, discNames);
    return _replaceEntry(
      library,
      entry.copyWith(tracks: list.isEmpty ? null : list, discNames: names),
    );
  }

  @override
  String summary(Library before) => tracks.isEmpty
      ? 'Remove the tracks of ${_title(before, entryId)}'
      : 'Edit the tracks of ${_title(before, entryId)}';
}

/// Links an album to the online match the owner confirmed (Entry › Album
/// match review: Connect). Beside the form, only this and [RelinkEntry]
/// write the `source` of an entry already in the library. An album that got
/// a link meanwhile, on another device, keeps that one; with [replaces] the
/// album's link is that dead one, and the match takes its place.
///
/// [keepCover] leaves the cover the album has (one of the owner's own files
/// is then marked as kept, `cover_keep_mine`); without it the cover is the
/// match's own. [tracks] null leaves the track list as it is; else it takes
/// its place: the rated tracks, moved to the match's.
@JsonSerializable()
class ConnectAlbum extends LibraryOperation {
  const ConnectAlbum(
    this.entryId,
    this.source, {
    this.keepCover = true,
    this.tracks,
    this.replaces,
  });

  factory ConnectAlbum.fromJson(Map<String, Object?> json) =>
      _$ConnectAlbumFromJson(json);

  Map<String, Object?> toJson() => _$ConnectAlbumToJson(this);

  final String entryId;
  final String source;
  final bool keepCover;
  final List<Track>? tracks;
  @JsonKey(includeIfNull: false)
  final String? replaces;

  @override
  Library apply(Library library) {
    _checkRatings(tracks);
    final entry = library.entryById(entryId);
    if (entry == null || entry.source != replaces) return library;
    var connected = entry.copyWith(source: source);
    if (!keepCover) {
      connected = connected.copyWith(coverFrom: null, coverKeepMine: null);
    } else if (isRepoCover(entry.coverFrom)) {
      connected = connected.copyWith(coverKeepMine: true);
    }
    if (tracks case final tracks?) {
      connected = connected.copyWith(
        tracks: tracks.isEmpty ? null : tracks,
        discNames: null,
      );
    }
    return _replaceEntry(library, connected);
  }

  @override
  String summary(Library before) =>
      'Connect ${_title(before, entryId)} to its online match';
}

void _checkRatings(List<Track>? tracks) {
  for (final track in tracks ?? const <Track>[]) {
    final rating = track.rating;
    if (rating != null && (rating < 1 || rating > 10)) {
      throw ArgumentError.value(rating, 'rating', 'must be 1 to 10');
    }
  }
}

/// Puts [to] in the place of the entry's link [from], which stopped working,
/// or back again (Undo), or takes the link off the entry ([to] null: Unlink).
/// Everything the owner entered stays. A cover that was the old link's
/// follows the new one, and goes with Unlink, as the TMDB show an anime's
/// match brought does. [tracks] is as in [ConnectAlbum]. An entry whose link
/// is another one meanwhile stays as it is.
@JsonSerializable()
class RelinkEntry extends LibraryOperation {
  const RelinkEntry(this.entryId, {required this.from, this.to, this.tracks});

  factory RelinkEntry.fromJson(Map<String, Object?> json) =>
      _$RelinkEntryFromJson(json);

  Map<String, Object?> toJson() => _$RelinkEntryToJson(this);

  final String entryId;
  final String from;
  final String? to;
  final List<Track>? tracks;

  @override
  Library apply(Library library) {
    _checkRatings(tracks);
    final entry = library.entryById(entryId);
    if (entry == null || entry.source != from) return library;
    final cover = entry.coverFrom;
    final linksCover =
        cover != null && (cover == from || (to == null && cover == entry.tmdb));
    final list = tracks;
    return _replaceEntry(
      library,
      entry.copyWith(
        source: to,
        tmdb: to == null ? null : entry.tmdb,
        coverFrom: linksCover ? null : cover,
        tracks: list == null
            ? entry.tracks
            : list.isEmpty
            ? null
            : list,
        discNames: list == null ? entry.discNames : null,
      ),
    );
  }

  @override
  String summary(Library before) => to == null
      ? 'Unlink ${_title(before, entryId)} from its online match'
      : 'Give ${_title(before, entryId)} a new online link';
}

/// The match an earlier version linked an album to by itself (before
/// 2026-12-22, DESIGN.md 10c), still waiting in its queue. It is read so the
/// changes queued around it are not lost, and does nothing: only the owner
/// links an album now.
class RetiredSetSource extends LibraryOperation {
  const RetiredSetSource(this.entryId, this.source);

  factory RetiredSetSource.fromJson(Map<String, Object?> json) =>
      RetiredSetSource(json['entryId'] as String, json['source'] as String);

  Map<String, Object?> toJson() => {'entryId': entryId, 'source': source};

  final String entryId;
  final String source;

  @override
  Library apply(Library library) => library;

  @override
  String summary(Library before) =>
      'Keep the online match of ${_title(before, entryId)}';
}

/// Where a rated track is on its album, as the screen that rated it saw it.
/// All of it is left out for a track that has no place there (a change
/// queued by an older build).
class TrackPlace {
  const TrackPlace({this.disc, this.n, this.others = const []});

  factory TrackPlace.fromJson(Map<String, Object?> json) => TrackPlace(
    disc: (json['disc'] as num?)?.toInt(),
    n: (json['n'] as num?)?.toInt(),
    others: [
      if (json['discs'] case final List<Object?> discs)
        for (final other in discs)
          if (other case [final String title, final num disc])
            (title, disc.toInt()),
    ],
  );

  /// Its disc, on an album of two or more.
  final int? disc;

  /// Its number in the album's own list.
  final int? n;

  /// The discs of the rated tracks stored before the album's discs were
  /// known, by title: `disc` is on every track of an album or on none.
  final List<(String title, int disc)> others;

  /// The keys a queued change has for it, none for no place.
  Map<String, Object?> toJson() => {
    'disc': ?disc,
    'n': ?n,
    if (others.isNotEmpty)
      'discs': [
        for (final (title, disc) in others) [title, disc],
      ],
  };

  /// Gives stored tracks without a disc theirs, once the album is known to
  /// have several. A list of the owner's own is as they made it.
  List<Track> _withDiscs(List<Track> tracks) {
    if (disc == null || tracks.any((track) => track.n != null)) return tracks;
    return [
      for (final track in tracks)
        track.disc != null
            ? track
            : track.copyWith(
                disc:
                    others
                        .where((other) => _sameWords(other.$1, track.title))
                        .firstOrNull
                        ?.$2 ??
                    1,
              ),
    ];
  }

  /// The stored track that is meant: by lookup id, else by title at the same
  /// place, on the same disc, or anywhere; -1 for none. A title that is only
  /// on another disc of the rated tracks of a linked album is another track.
  int _find(List<Track> tracks, String title, String? id) {
    if (id != null) {
      final at = tracks.indexWhere((track) => track.id == id);
      if (at >= 0) return at;
    }
    // On a box of discs a title comes back on one disc too, and only the ids
    // tell those apart.
    bool another(Track track) =>
        disc != null && id != null && track.id != null && track.id != id;
    int find(bool Function(Track track) fits) => tracks.indexWhere(
      (track) =>
          _sameWords(track.title, title) && !another(track) && fits(track),
    );
    if (n != null) {
      final exact = find((track) => track.disc == disc && track.n == n);
      if (exact >= 0) return exact;
    }
    final onDisc = find((track) => track.disc == disc);
    if (onDisc >= 0) return onDisc;
    final own = tracks.any((track) => track.n != null);
    return own || disc == null ? find((_) => true) : -1;
  }
}

/// Whether two track titles are the same words: the case of A to Z and the
/// style of an apostrophe ("Don’t", "Don't") set aside.
bool _sameWords(String a, String b) => _plain(a) == _plain(b);

String _plain(String title) =>
    asciiLower(title.replaceAll(RegExp('[’‘ʼ`´]'), "'"));

/// [tracks], an album's stored ones, with the rated [track] added so they
/// stay one list: at the end of a list of the owner's own with the next
/// number, and with a disc when the others have one.
List<Track> withRatedTrack(List<Track> tracks, Track track, {int? disc}) {
  final last = tracks.where((other) => other.n != null).lastOrNull;
  final Track added;
  if (last != null) {
    added = track.copyWith(n: last.n! + 1, disc: last.disc);
  } else if (tracks.isEmpty) {
    added = track.copyWith(disc: disc);
  } else if (tracks.any((other) => other.disc != null)) {
    added = track.copyWith(disc: disc ?? 1);
  } else {
    added = track;
  }
  return [...tracks, added];
}

/// Rates a track of an album entry, adding it when it is not stored yet.
/// Tracks match by lookup id, else by title and [place].
class RateTrack extends LibraryOperation {
  const RateTrack(this.entryId, this.track, {this.place = const TrackPlace()});

  factory RateTrack.fromJson(Map<String, Object?> json) => RateTrack(
    json['entryId'] as String,
    Track.fromJson(json['track'] as Map<String, Object?>),
    place: TrackPlace.fromJson(json),
  );

  Map<String, Object?> toJson() => {
    'entryId': entryId,
    'track': track.toJson(),
    ...place.toJson(),
  };

  final String entryId;
  final Track track;
  final TrackPlace place;

  @override
  Library apply(Library library) {
    final rating = track.rating;
    if (rating == null || rating < 1 || rating > 10) {
      throw ArgumentError.value(rating, 'rating', 'must be 1 to 10');
    }
    final entry = library.entryById(entryId);
    if (entry == null) return library;
    var tracks = [...place._withDiscs(entry.tracks ?? const [])];
    final index = place._find(tracks, track.title, track.id);
    if (index < 0) {
      tracks = withRatedTrack(tracks, track, disc: place.disc);
    } else {
      // Only the rating changes: the track keeps the title and the id it is
      // stored under.
      tracks[index] = tracks[index].copyWith(rating: rating);
    }
    return _replaceEntry(library, entry.copyWith(tracks: tracks));
  }

  @override
  String summary(Library before) =>
      'Rate ${track.title} on ${_title(before, entryId)} ${track.rating} of 10';
}

/// Removes a track's rating. A track stored only for its rating goes with
/// it, and with none left the `tracks` field is dropped; a track of the
/// album's own list (with `n`) stays, unrated.
class ClearTrackRating extends LibraryOperation {
  const ClearTrackRating(
    this.entryId, {
    this.trackId,
    this.title,
    this.place = const TrackPlace(),
  }) : assert(trackId != null || title != null);

  factory ClearTrackRating.fromJson(Map<String, Object?> json) =>
      ClearTrackRating(
        json['entryId'] as String,
        trackId: json['trackId'] as String?,
        title: json['title'] as String?,
        place: TrackPlace.fromJson(json),
      );

  Map<String, Object?> toJson() => {
    'entryId': entryId,
    'trackId': trackId,
    'title': title,
    ...place.toJson(),
  };

  final String entryId;
  final String? trackId;
  final String? title;
  final TrackPlace place;

  @override
  Library apply(Library library) {
    final entry = library.entryById(entryId);
    if (entry == null || entry.tracks == null) return library;
    final tracks = [...place._withDiscs(entry.tracks!)];
    final index = place._find(tracks, title ?? '', trackId);
    if (index >= 0) {
      if (tracks[index].n != null) {
        tracks[index] = tracks[index].copyWith(rating: null);
      } else {
        tracks.removeAt(index);
      }
    }
    return _replaceEntry(
      library,
      entry.copyWith(tracks: tracks.isEmpty ? null : tracks),
    );
  }

  @override
  String summary(Library before) {
    var name = title;
    if (trackId != null) {
      for (final track in before.entryById(entryId)?.tracks ?? const []) {
        if (track.id == trackId) name = track.title;
      }
    }
    final album = _title(before, entryId);
    return name == null || name.isEmpty
        ? 'Clear a track rating on $album'
        : 'Clear the rating of $name on $album';
  }
}
