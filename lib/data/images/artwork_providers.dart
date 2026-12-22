import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dev/demo_states.dart';
import '../../dev/fake_images.dart';
import '../library_providers.dart';
import '../lookup/lookup_providers.dart';
import '../models/library.dart';
import '../models/online_matches.dart';
import '../models/entry_kind.dart';
import '../lookup/album_match_service.dart';
import '../lookup/episode_service.dart';
import '../lookup/series_check.dart';
import '../lookup/public_rating_service.dart';
import '../lookup/series_service.dart';
import '../lookup/track_list_service.dart';
import '../upcoming/creator_lookup.dart';
import '../storage/json_file.dart';
import 'artwork_resolver.dart';
import 'image_cache_store.dart';
import 'image_fetcher.dart';

/// Downloads images. The FIRST_RUN dev switch draws them instead (see
/// `lib/dev/fake_images.dart`); the tests and walks override this too.
final imageFetcherProvider = Provider<ImageFetcher>((ref) {
  if (firstRunDemo) return FakeImageFetcher();
  return HttpImageFetcher(ref.watch(httpClientProvider));
});

/// The image files on the device, under the app cache folder.
final imageCacheProvider = Provider<ImageCacheStore>(
  (ref) => ImageCacheStore(
    Directory(ref.watch(appCacheDirectoryProvider).path),
    fetcher: ref.watch(imageFetcherProvider),
    covers: ref.watch(coverStoreProvider),
  ),
);

/// Covers and artist photos resolved for entries, with the records in
/// `artwork.json` under the app cache folder.
final artworkResolverProvider = Provider<ArtworkResolver>((ref) {
  final cache = ref.watch(appCacheDirectoryProvider);
  final resolver = ArtworkResolver(
    lookups: ref.watch(lookupServiceProvider),
    cache: JsonFile(File('${cache.path}${Platform.pathSeparator}artwork.json')),
  );
  ref.onDispose(resolver.dispose);
  return resolver;
});

/// Once per session, a little after the library first loads: drops the
/// records and image files of entries and artists that are gone. The app
/// shell watches it so it runs. Does nothing unless `main` overrides it
/// with [startArtworkPruner], so no test has a timer it did not ask for.
final artworkPrunerProvider = Provider<void>((ref) {});

/// The real pruner, for the root scope in `main`.
void startArtworkPruner(Ref ref) {
  var done = false;
  Timer? timer;
  ref.listen(libraryProvider, (_, next) {
    final library = next.value;
    if (library == null || done) return;
    done = true;
    timer = Timer(ArtworkPruner.delay, () async {
      final current = ref.read(libraryProvider).value ?? library;
      await ArtworkPruner(
        resolver: ref.read(artworkResolverProvider),
        images: ref.read(imageCacheProvider),
        matches: ref.read(albumMatchServiceProvider),
        tracks: ref.read(trackListServiceProvider),
        episodes: ref.read(episodeServiceProvider),
        series: ref.read(seriesServiceProvider),
        ratings: ref.read(publicRatingServiceProvider),
        upcoming: ref.read(seriesCheckProvider)?.upcoming,
        releases: ref.read(creatorCheckProvider)?.releases,
        links: await _links(ref),
      ).run(current);
    });
  }, fireImmediately: true);
  ref.onDispose(() => timer?.cancel());
}

Future<OnlineMatches> _links(Ref ref) async {
  try {
    return await ref.read(libraryRepositoryProvider).loadMatches();
  } on Object {
    return OnlineMatches.none;
  }
}

/// The prune itself, also run by the tests. The covers of the upcoming
/// parts and found releases on record ([upcoming], [releases]) are kept
/// too, so a cover the add sheet fetched (Library › Coming soon: add an
/// upcoming entry) stays until the row is gone, and so are those of the
/// albums' possible matches ([matches]) and of the broken links ([links]).
class ArtworkPruner {
  const ArtworkPruner({
    required this.resolver,
    required this.images,
    this.matches,
    this.tracks,
    this.episodes,
    this.series,
    this.ratings,
    this.upcoming,
    this.releases,
    this.links = OnlineMatches.none,
  });

  final ArtworkResolver resolver;
  final ImageCacheStore images;
  final AlbumMatchService? matches;
  final TrackListService? tracks;
  final EpisodeService? episodes;
  final SeriesService? series;
  final PublicRatingService? ratings;
  final UpcomingPartsStore? upcoming;
  final FoundReleaseStore? releases;

  /// The broken links, whose two covers are kept while they are listed.
  final OnlineMatches links;

  static const delay = Duration(seconds: 15);

  Future<void> run(Library library) async {
    final keep = await resolver.prune(entries: library.entries);
    for (final part in await upcoming?.read() ?? const <UpcomingPart>[]) {
      if (part.cover case final cover?) keep.add(cover);
    }
    for (final release in await releases?.read() ?? const <FoundRelease>[]) {
      if (release.match.cacheCoverUrl case final cover?) keep.add(cover);
    }
    keep.addAll(
      await matches?.prune({
            for (final e in library.entries)
              if (e.isUnlinkedAlbum) e.id,
          }) ??
          const {},
    );
    for (final row in links.broken.values) {
      if (row.lastSeen.cover case final cover?) keep.add(cover);
      if (row.replacement?.cover case final cover?) keep.add(cover);
    }
    await images.prune(keep);
    await tracks?.prune([
      for (final e in library.entries)
        if (e.kind == EntryKind.album) e,
    ]);
    await episodes?.prune([
      for (final e in library.entries)
        if (e.usesSeasons) e,
    ]);
    await series?.prune([
      for (final e in library.entries)
        if (e.series != null) e,
    ]);
    await ratings?.prune(library.entries);
  }
}
