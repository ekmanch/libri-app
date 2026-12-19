import '../models/entry.dart';
import '../models/media_type.dart';
import '../models/season.dart';
import '../storage/json_file.dart';
import 'lookup_service.dart';
import 'public_rating.dart';

/// A rating as kept on the device: what was found ([rating], null when no
/// source had one), when, and what was asked ([asked], [PublicRatingService.keyOf]),
/// so an entry given another lookup id or title is asked again.
typedef StoredRating = ({String asked, DateTime fetched, PublicRating? rating});

/// Where the public ratings are kept, by entry id.
abstract class PublicRatingStore {
  Future<StoredRating?> read(String entryId);

  Future<void> write(String entryId, StoredRating rating);

  /// Drops the ratings of every entry but [keepIds].
  Future<void> prune(Set<String> keepIds);
}

/// For the tests, the walks and the FIRST_RUN demo.
class MemoryPublicRatingStore implements PublicRatingStore {
  final _ratings = <String, StoredRating>{};

  @override
  Future<StoredRating?> read(String entryId) async => _ratings[entryId];

  @override
  Future<void> write(String entryId, StoredRating rating) async =>
      _ratings[entryId] = rating;

  @override
  Future<void> prune(Set<String> keepIds) async =>
      _ratings.removeWhere((id, _) => !keepIds.contains(id));
}

/// `public_ratings.json` under the cache folder: `{"ratings":
/// {"movies/the-mummy-1999": {"asked": "…", "fetched": "…", "rating":
/// {"score": 7.0, "scale": 10, "source": "TMDB"}}}}`, "rating" null when no
/// source had one. A cleared cache means the ratings are asked for again.
class FilePublicRatingStore implements PublicRatingStore {
  FilePublicRatingStore(this._file);

  final JsonFile _file;
  Map<String, StoredRating>? _ratings;

  Future<Map<String, StoredRating>> _all() async {
    if (_ratings case final known?) return known;
    final out = <String, StoredRating>{};
    final ratings = (await _file.read())?['ratings'];
    if (ratings is Map<String, Object?>) {
      for (final MapEntry(:key, :value) in ratings.entries) {
        if (value is! Map<String, Object?>) continue;
        final asked = value['asked'];
        final fetched = value['fetched'];
        final at = fetched is String ? DateTime.tryParse(fetched) : null;
        if (asked is! String || at == null) continue;
        out[key] = (
          asked: asked,
          fetched: at,
          rating: PublicRating.fromJson(value['rating']),
        );
      }
    }
    return _ratings ??= out;
  }

  Future<void> _save(Map<String, StoredRating> ratings) => _file.write({
    'ratings': {
      for (final MapEntry(:key, :value) in ratings.entries)
        key: {
          'asked': value.asked,
          'fetched': value.fetched.toUtc().toIso8601String(),
          'rating': value.rating?.toJson(),
        },
    },
  });

  @override
  Future<StoredRating?> read(String entryId) async => (await _all())[entryId];

  @override
  Future<void> write(String entryId, StoredRating rating) async {
    final ratings = await _all();
    ratings[entryId] = rating;
    await _save(ratings);
  }

  @override
  Future<void> prune(Set<String> keepIds) async {
    final ratings = await _all();
    final before = ratings.length;
    ratings.removeWhere((id, _) => !keepIds.contains(id));
    if (ratings.length != before) await _save(ratings);
  }
}

/// The public rating of an entry (Entry › Details; DESIGN.md 10f), asked
/// for when its details open and kept on the device. One source answers
/// per title: the entry's own lookup (`LookupSource.publicRating`), which
/// knows its preferred service and its fallback. Music has none.
class PublicRatingService {
  PublicRatingService({required this.lookups, required this.store});

  final LookupService lookups;
  final PublicRatingStore store;

  /// How long a kept answer, a score or "no source has a rating" alike,
  /// stands before it is asked for again (the desktop's `MAX_AGE_DAYS`).
  static const refreshAfter = Duration(days: 7);

  /// The entries whose ask failed this session, with what was asked: left
  /// alone until the app starts again.
  final _failed = <(String, String)>{};

  /// What a kept answer was asked for (the desktop's `Ask::key`): the
  /// lookup ids, else the title, year and creator a search goes by. An
  /// answer kept for another key is not this title's any more (the entry
  /// was matched again, or renamed), and it is asked again.
  static String keyOf(Entry entry) {
    final source = entry.source;
    final tmdb = entry.tmdb;
    if (source != null || tmdb != null) {
      return [?source, ?tmdb].join(' ');
    }
    return [
      entry.title,
      '${entry.released?.year ?? ''}',
      entry.creator ?? '',
    ].join('|');
  }

  /// The kept rating first, when one is kept for what the entry is now,
  /// then the fetched one when the kept one was due; null for no rating.
  /// Never fails: when a source cannot answer (offline, rate limited, a
  /// server error), the kept rating stands, nothing is recorded, and the
  /// entry is not asked about again until the app restarts.
  Stream<PublicRating?> load(Entry entry) async* {
    if (entry.type == MediaType.music) {
      yield null;
      return;
    }
    final now = seasonClock();
    final key = keyOf(entry);
    final kept = await store.read(entry.id);
    final stored = kept != null && kept.asked == key ? kept : null;
    if (stored != null) {
      yield stored.rating;
      if (now.difference(stored.fetched) < refreshAfter) return;
    }
    if (_failed.contains((entry.id, key))) {
      if (stored == null) yield null;
      return;
    }
    final lookup = switch (entry.source) {
      final source? => lookups.sourceOf(source),
      null => lookups.sourcesFor(entry.type).firstOrNull,
    };
    if (lookup == null || !lookup.isConfigured) {
      if (stored == null) yield null;
      return;
    }
    final PublicRating? rating;
    try {
      rating = await lookup.publicRating(ratingAskOf(entry));
    } on Object {
      // Offline, refused or a malformed answer: nothing learned.
      _failed.add((entry.id, key));
      if (stored == null) yield null;
      return;
    }
    await store.write(entry.id, (asked: key, fetched: now, rating: rating));
    yield rating;
  }

  /// Drops the ratings of entries that are gone.
  Future<void> prune(Iterable<Entry> entries) =>
      store.prune({for (final entry in entries) entry.id});
}
