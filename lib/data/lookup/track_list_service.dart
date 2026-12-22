import '../models/entry.dart';
import 'lookup_service.dart';
import 'music_source.dart';
import 'track_info.dart';
import 'track_list_store.dart';

/// A fetched track list, and whether it came from the device; or, with
/// [own], the answer that the album's tracks are the owner's own
/// (`Entry.tracks`) and nothing is looked up.
class TrackList {
  const TrackList(this.tracks, {required this.fromCache}) : own = false;

  const TrackList.own() : tracks = const [], fromCache = false, own = true;

  final List<TrackInfo> tracks;
  final bool fromCache;
  final bool own;
}

/// The track list of an album (Music › Album with track ratings): from the
/// store when it is there, else fetched from the catalog of the album's
/// `source` and stored. An album without a `source` is not looked up, and
/// one with a list made by hand keeps that list, linked or not (DESIGN.md
/// section 8).
class TrackListService {
  TrackListService({required this.lookups, required this.store});

  final LookupService lookups;
  final TrackListStore store;

  /// The source that lists the album [source]: the one that issued the id
  /// (Apple Music for `itunes:album:<id>`), else the music source.
  TrackSource? _tracksOf(String source) {
    final issuer = lookups.sourceOf(source);
    if (issuer != null && issuer.isConfigured && issuer is TrackSource) {
      return issuer as TrackSource;
    }
    return lookups.standardMusic;
  }

  /// [TrackList.own] for an album without a `source` or with a list made by
  /// hand; null when the source has no list for the album. Throws
  /// [LookupException] when the fetch fails, so the sheet can tell a list
  /// that could not be loaded from an album without one.
  Future<TrackList?> load(Entry album) async {
    final source = album.source;
    if (source == null || album.hasOwnTracks) return const TrackList.own();
    final cached = await store.read(source);
    if (cached != null) return TrackList(cached, fromCache: true);
    final music = _tracksOf(source);
    if (music == null) return null;
    final tracks = await music.albumTracks(source);
    if (tracks.isEmpty) return null;
    await store.write(source, tracks);
    return TrackList(tracks, fromCache: false);
  }

  /// Drops the lists of albums that are gone.
  Future<void> prune(Iterable<Entry> albums) =>
      store.prune({for (final album in albums) ?album.source});
}
