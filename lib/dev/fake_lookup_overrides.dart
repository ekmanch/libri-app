import 'dart:io';

import 'package:flutter_riverpod/misc.dart';

import '../data/covers/artist_photo_providers.dart';
import '../data/images/artwork_providers.dart';
import '../data/images/artwork_resolver.dart';
import '../data/library_providers.dart';
import '../data/lookup/album_match_service.dart';
import '../data/lookup/check_day_store.dart';
import '../data/lookup/episode_service.dart';
import '../data/lookup/episode_store.dart';
import '../data/lookup/lookup_failure.dart';
import '../data/lookup/lookup_providers.dart';
import '../data/lookup/movie_dates.dart';
import '../data/lookup/release_check.dart';
import '../data/lookup/season_check.dart';
import '../data/lookup/season_parts.dart';
import '../data/lookup/season_split_service.dart';
import '../data/lookup/season_split_store.dart';
import '../data/lookup/series_check.dart';
import '../data/lookup/series_service.dart';
import '../data/lookup/series_store.dart';
import '../data/lookup/track_list_service.dart';
import '../data/lookup/track_list_store.dart';
import '../data/upcoming/creator_check.dart';
import '../data/upcoming/creator_lookup.dart';
import '../data/upcoming/creator_status.dart';
import 'fake_artists.dart';
import 'fake_images.dart';
import 'fake_lookup.dart';

/// The part of [fakeLookupOverrides] that stands in for the network alone:
/// the lookups, the images and Apple's artists. The stores stay as they
/// are, so an integration test can run the app as `bootstrap` builds it, on
/// its real files. The parameters are those of [fakeLookupOverrides].
List<Override> fakeNetworkOverrides({
  Duration latency = Duration.zero,
  LookupFailure? failure,
  bool configured = true,
  Set<String>? failingImages,
  FakeLookupSource? source,
  FakeAppleArtists? appleArtists,
}) => [
  // Apple's artists and their photos: nobody is asked.
  appleArtistsProvider.overrideWithValue(appleArtists ?? FakeAppleArtists()),
  lookupSourcesProvider.overrideWithValue([
    source ??
        FakeLookupSource(
          latency: latency,
          failure: failure,
          configured: configured,
        ),
  ]),
  imageFetcherProvider.overrideWithValue(
    FakeImageFetcher(latency: latency, failing: failingImages),
  ),
];

/// Provider overrides that keep every lookup and image off the network,
/// for the widget tests, the screenshot walks and the accessibility
/// audit: the fake catalog answers, covers are drawn, and the cache lives
/// in [cacheDirectory] (a fresh temporary folder when not given).
/// [latency] shows the loading states, [failure] an error state, and
/// `configured: false` the "not set up" state; [source] replaces the fake
/// those three would build, [seasonStore] the daily season check's
/// memory, and [upcomingParts] the series check's record of parts still to
/// come (seeded for a test, read back after a run); [creatorStatuses] and
/// [foundReleases] the creator check's records the same way, and
/// [movieDates] the movies' dates by kind both checks record. The phone's
/// languages are [systemLanguages] (Swedish and English unless given), so
/// the languages read start the same in every test and walk.
List<Override> fakeLookupOverrides({
  Duration latency = Duration.zero,
  LookupFailure? failure,
  bool configured = true,
  Directory? cacheDirectory,
  Set<String>? failingImages,
  FakeLookupSource? source,
  SeasonCheckStore? seasonStore,
  ComingPartsStore? comingParts,
  UpcomingPartsStore? upcomingParts,
  CreatorStatusStore? creatorStatuses,
  FoundReleaseStore? foundReleases,
  MovieDateStore? movieDates,
  List<String> systemLanguages = const ['sv', 'en'],
  FakeAppleArtists? appleArtists,
}) => [
  ...fakeNetworkOverrides(
    latency: latency,
    failure: failure,
    configured: configured,
    failingImages: failingImages,
    source: source,
    appleArtists: appleArtists,
  ),
  systemLanguagesProvider.overrideWithValue(systemLanguages),
  movieDateStoreProvider.overrideWithValue(
    movieDates ?? MemoryMovieDateStore(),
  ),
  appCacheDirectoryProvider.overrideWithValue(
    cacheDirectory ?? Directory.systemTemp.createTempSync('libri-cache-'),
  ),
  // The resolver's records, the track lists, the episodes and the series stay in memory: no file
  // the widget tests would have to wait for, no write timer pending.
  artworkResolverProvider.overrideWith(
    (ref) => ArtworkResolver(lookups: ref.watch(lookupServiceProvider)),
  ),
  seasonCheckProvider.overrideWith(
    (ref) => SeasonCheck(
      lookups: ref.watch(lookupServiceProvider),
      store: seasonStore ?? MemorySeasonCheckStore(),
      parts: comingParts ?? MemoryComingPartsStore(),
    ),
  ),
  releaseCheckProvider.overrideWith(
    (ref) => ReleaseCheck(
      lookups: ref.watch(lookupServiceProvider),
      store: MemoryCheckDayStore(),
      movieDates: ref.watch(movieDateStoreProvider),
    ),
  ),
  seriesCheckProvider.overrideWith(
    (ref) => SeriesCheck(
      series: ref.watch(seriesServiceProvider),
      store: MemoryCheckDayStore(),
      upcoming: upcomingParts ?? MemoryUpcomingPartsStore(),
    ),
  ),
  creatorCheckProvider.overrideWith(
    (ref) => CreatorCheck(
      lookups: ref.watch(lookupServiceProvider),
      statuses: creatorStatuses ?? MemoryCreatorStatusStore(),
      releases: foundReleases ?? MemoryFoundReleaseStore(),
      store: MemoryCheckDayStore(),
      movieDates: ref.watch(movieDateStoreProvider),
    ),
  ),
  albumMatchServiceProvider.overrideWith(
    (ref) => AlbumMatchService(lookups: ref.watch(lookupServiceProvider)),
  ),
  trackListServiceProvider.overrideWith(
    (ref) => TrackListService(
      lookups: ref.watch(lookupServiceProvider),
      store: MemoryTrackListStore(),
    ),
  ),
  seasonSplitServiceProvider.overrideWith(
    (ref) => SeasonSplitService(
      lookups: ref.watch(lookupServiceProvider),
      store: MemorySeasonSplitStore(),
      resolver: ref.watch(artworkResolverProvider),
    ),
  ),
  episodeServiceProvider.overrideWith(
    (ref) => EpisodeService(
      lookups: ref.watch(lookupServiceProvider),
      resolver: ref.watch(artworkResolverProvider),
      store: MemoryEpisodeStore(),
      splits: ref.watch(seasonSplitServiceProvider),
    ),
  ),
  seriesServiceProvider.overrideWith(
    (ref) => SeriesService(
      lookups: ref.watch(lookupServiceProvider),
      resolver: ref.watch(artworkResolverProvider),
      store: MemorySeriesStore(),
    ),
  ),
];
