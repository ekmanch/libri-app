import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dev/demo_states.dart';
import '../../dev/fake_lookup.dart';
import '../library_providers.dart';
import '../storage/json_file.dart';
import 'album_match_service.dart';
import 'anilist_source.dart';
import 'arm_ids.dart';
import 'anime_chain_store.dart';
import 'anime_link_store.dart';
import 'check_day_store.dart';
import 'deezer_source.dart';
import 'episode_service.dart';
import 'episode_store.dart';
import 'found_split.dart';
import 'google_books.dart';
import 'igdb_source.dart';
import 'igdb_token_store.dart';
import 'itunes_books.dart';
import 'itunes_music.dart';
import 'link_check_store.dart';
import 'link_checker.dart';
import 'lookup_keys.dart';
import 'lookup_service.dart';
import 'lookup_source.dart';
import 'movie_dates.dart';
import 'open_library_source.dart';
import 'public_rating.dart';
import 'public_rating_service.dart';
import 'release_check.dart';
import 'season_check.dart';
import 'season_parts.dart';
import 'season_split_service.dart';
import 'season_split_store.dart';
import 'series_check.dart';
import 'series_service.dart';
import 'series_store.dart';
import 'steam_reviews.dart';
import 'tmdb_source.dart';
import 'track_list_service.dart';
import 'track_list_store.dart';
import 'wikidata_series.dart';
import '../images/artwork_providers.dart';
import '../models/entry.dart';
import '../models/entry_status.dart';
import '../models/link_snapshot.dart';
import '../models/season.dart';
import '../models/season_split.dart';
import '../models/track.dart';
import '../net/network_kind.dart';
import '../upcoming/creator_check.dart';
import '../upcoming/creator_lookup.dart';
import '../upcoming/creator_status.dart';
import '../upcoming/franchise_check.dart';
import '../upcoming/upcoming_scheduler.dart';

/// The one client for the iTunes Search API: Apple allows about twenty
/// requests a minute per address, so the books lookup, the second music
/// catalog and the artist photos share its limiter.
final appleApiProvider = Provider<ITunesBooks>(
  (ref) => ITunesBooks(ref.watch(httpClientProvider)),
);

/// The sources this build looks titles up in. The FIRST_RUN dev switch,
/// the widget tests and the screenshot walks get the fake instead (see
/// `lib/dev/fake_lookup_overrides.dart`). The real sources are added here
/// as they are built.
final lookupSourcesProvider = Provider<List<LookupSource>>((ref) {
  if (firstRunDemo) {
    return [FakeLookupSource(latency: FakeLookupSource.demoLatency)];
  }
  final client = ref.watch(httpClientProvider);
  final cache = ref.watch(appCacheDirectoryProvider);
  // AniList's chains lean on TMDB for episode titles and on ARM for the
  // map between the two (section 10c).
  final tmdb = TmdbSource(client, token: LookupKeys.tmdbReadToken);
  // Apple Books, Apple Music and the artist photos ask one host at one
  // pace.
  final apple = ref.watch(appleApiProvider);
  return [
    IgdbSource(
      client,
      clientId: LookupKeys.igdbClientId,
      clientSecret: LookupKeys.igdbClientSecret,
      tokens: IgdbTokenStore(
        JsonFile(File('${cache.path}${Platform.pathSeparator}igdb_token.json')),
      ),
      platformsFile: JsonFile(
        File('${cache.path}${Platform.pathSeparator}igdb_platforms.json'),
      ),
      steam: SteamReviews(client),
    ),
    tmdb,
    AniListSource(
      client,
      tmdb: tmdb,
      arm: ArmIds(client),
      links: FileAnimeLinkStore(cache),
      chains: FileAnimeChainStore(cache),
    ),
    OpenLibrarySource(
      client,
      apple: apple,
      google: GoogleBooks(client, key: LookupKeys.googleBooksKey),
      wikidata: WikidataSeries(client),
    ),
    DeezerSource(client),
    ITunesMusicSource(apple),
  ];
});

final lookupServiceProvider = Provider<LookupService>(
  (ref) => LookupService(ref.watch(lookupSourcesProvider)),
);

/// The platforms a game search can be narrowed to (Add / edit entry ›
/// Platform picker), asked once a session; a failure is not kept, so the
/// next open asks again.
final gamePlatformsProvider = FutureProvider<List<GamePlatform>>(
  (ref) => ref.watch(lookupServiceProvider).platforms(),
  retry: (_, _) => null,
);

/// The daily check for new seasons, or null for none. Off by default, so a
/// scope without a cache folder never runs it; `main` turns on
/// [fileSeasonCheck], and the fake overrides one that keeps its day in
/// memory.
final seasonCheckProvider = Provider<SeasonCheck?>((ref) => null);

SeasonCheck fileSeasonCheck(Ref ref) => SeasonCheck(
  lookups: ref.watch(lookupServiceProvider),
  store: FileSeasonCheckStore(ref.watch(appCacheDirectoryProvider)),
  parts: FileComingPartsStore(_cacheFile(ref, 'season_parts.json')),
  splits: ref.watch(foundSplitStoreProvider),
);

/// Where the split the season check found a show's seasons to be in is
/// kept until the show's next change writes it (DESIGN.md 10c): in memory
/// unless `main` gives it the file.
final foundSplitStoreProvider = Provider<FoundSplitStore>(
  (ref) => MemoryFoundSplitStore(),
);

FoundSplitStore fileFoundSplitStore(Ref ref) =>
    FileFoundSplitStore(_cacheFile(ref, 'found_splits.json'));

/// What `main` gives [findSplitProvider]: the split the check recorded,
/// else the one the entry's seasons fit among the splits kept for it.
FindSplit knownFindSplit(Ref ref) => findSplitIn(
  ref.watch(foundSplitStoreProvider),
  ref.watch(seasonSplitServiceProvider),
);

/// The coming parts of seasons ("Season 3, Part 2") as the last season
/// check recorded them; empty without a check. The shell invalidates it
/// after each run.
final comingPartsProvider = FutureProvider<List<ComingPart>>(
  (ref) => ref.watch(seasonCheckProvider)?.parts.read() ?? Future.value([]),
);

JsonFile _cacheFile(Ref ref, String name) => JsonFile(
  File(
    '${ref.watch(appCacheDirectoryProvider).path}${Platform.pathSeparator}$name',
  ),
);

/// The daily check of the release dates of entries not out yet (Library ›
/// Home: Coming soon), or null for none; off by default like
/// [seasonCheckProvider]. `main` turns on [fileReleaseCheck].
final releaseCheckProvider = Provider<ReleaseCheck?>((ref) => null);

ReleaseCheck fileReleaseCheck(Ref ref) => ReleaseCheck(
  lookups: ref.watch(lookupServiceProvider),
  store: FileCheckDayStore(_cacheFile(ref, 'release_check.json')),
  movieDates: ref.watch(movieDateStoreProvider),
);

/// Where the movies' dates by kind (in cinemas, digital) are kept, for
/// Settings › Movies › Release dates (DESIGN.md 10c): in memory unless
/// `main` gives it the file. The release date check and the creator check
/// write it; [movieDatesProvider] reads it.
final movieDateStoreProvider = Provider<MovieDateStore>(
  (ref) => MemoryMovieDateStore(),
);

MovieDateStore fileMovieDateStore(Ref ref) =>
    FileMovieDateStore(_cacheFile(ref, 'movie_dates.json'));

/// The movies' dates by kind as last recorded, by lookup id; empty before
/// the first check. The shell reads it again after each run.
final movieDatesProvider = FutureProvider<Map<String, MovieDates>>(
  (ref) => ref.watch(movieDateStoreProvider).read(),
);

/// The daily check of the series the owner follows, for the parts still to
/// come (for the place that will list everything coming; the home lists
/// only entries set Want), or null for none; off by default
/// like [seasonCheckProvider]. `main` turns on [fileSeriesCheck].
final seriesCheckProvider = Provider<SeriesCheck?>((ref) => null);

SeriesCheck fileSeriesCheck(Ref ref) => SeriesCheck(
  series: ref.watch(seriesServiceProvider),
  store: FileCheckDayStore(_cacheFile(ref, 'series_check.json')),
  upcoming: FileUpcomingPartsStore(_cacheFile(ref, 'upcoming_parts.json')),
);

/// The parts of followed series still to come, as the last series check
/// recorded them; empty without a check. The shell invalidates it after
/// each run. Nothing reads it yet: the home lists only entries set Want,
/// and the place that lists everything coming is still to be built.
final upcomingPartsProvider = FutureProvider<List<UpcomingPart>>(
  (ref) => ref.watch(seriesCheckProvider)?.upcoming.read() ?? Future.value([]),
);

/// The check of the creators the owner follows (Settings › Upcoming
/// releases; DESIGN.md 10c), or null for none; off by default like
/// [seasonCheckProvider]. `main` turns on [fileCreatorCheck].
final creatorCheckProvider = Provider<CreatorCheck?>((ref) => null);

CreatorCheck fileCreatorCheck(Ref ref) => CreatorCheck(
  lookups: ref.watch(lookupServiceProvider),
  statuses: FileCreatorStatusStore(_cacheFile(ref, 'creator_status.json')),
  releases: FileFoundReleaseStore(_cacheFile(ref, 'found_releases.json')),
  store: FileCheckDayStore(_cacheFile(ref, 'creator_check.json')),
  movieDates: ref.watch(movieDateStoreProvider),
);

/// The check of followed series across types (DESIGN.md 10c), which shares
/// the series check's stored lists and the creator check's record of found
/// releases; null while either is off.
final franchiseCheckProvider = Provider<FranchiseCheck?>((ref) {
  final series = ref.watch(seriesCheckProvider);
  final creators = ref.watch(creatorCheckProvider);
  if (series == null || creators == null) return null;
  return FranchiseCheck(
    series: series.series,
    releases: creators.releases,
    store: ref.watch(franchiseCheckDayProvider),
    movieDates: creators.movieDates,
  );
});

/// The day the franchise check last ran; in memory unless `main` gives it
/// the file.
final franchiseCheckDayProvider = Provider<CheckDayStore>(
  (ref) => MemoryCheckDayStore(),
);

CheckDayStore fileFranchiseCheckDay(Ref ref) =>
    FileCheckDayStore(_cacheFile(ref, 'franchise_check.json'));

/// The scheduler that runs the five checks on their days (DESIGN.md 10c),
/// built from whichever checks this scope has. Its progress is what
/// Settings › Upcoming releases shows while Check now runs.
final upcomingSchedulerProvider = Provider<UpcomingScheduler>((ref) {
  final scheduler = UpcomingScheduler(
    seasons: ref.watch(seasonCheckProvider),
    releases: ref.watch(releaseCheckProvider),
    series: ref.watch(seriesCheckProvider),
    franchises: ref.watch(franchiseCheckProvider),
    creators: ref.watch(creatorCheckProvider),
    store: ref.watch(upcomingScheduleStoreProvider),
    network: ref.watch(networkKindProvider),
  );
  ref.onDispose(scheduler.dispose);
  return scheduler;
});

/// Where the scheduler keeps its last run; in memory unless `main` gives it
/// the file.
final upcomingScheduleStoreProvider = Provider<UpcomingScheduleStore>(
  (ref) => MemoryUpcomingScheduleStore(),
);

UpcomingScheduleStore fileUpcomingScheduleStore(Ref ref) =>
    FileUpcomingScheduleStore(_cacheFile(ref, 'check_schedule.json'));

/// Whether the phone is on mobile data (Only on Wi-Fi). Never says mobile
/// unless `main` gives it the interfaces to look at.
final networkKindProvider = Provider<NetworkKind>(
  (ref) => const FixedNetworkKind(),
);

/// What the creator check knows about the followed creators (who is no
/// longer active), as last recorded; empty without a check. The shell
/// invalidates it after each run.
final creatorStatusesProvider = FutureProvider<Map<String, CreatorStatus>>(
  (ref) => ref.watch(creatorCheckProvider)?.statuses.read() ?? Future.value({}),
);

/// The releases the creator check found, as last recorded; empty without a
/// check. The shell invalidates it after each run.
final foundReleasesProvider = FutureProvider<List<FoundRelease>>(
  (ref) => ref.watch(creatorCheckProvider)?.releases.read() ?? Future.value([]),
);

/// Album track lists (Music › Album with track ratings), stored under the app
/// cache folder. The fake overrides keep them in memory.
final trackListServiceProvider = Provider<TrackListService>(
  (ref) => TrackListService(
    lookups: ref.watch(lookupServiceProvider),
    store: FileTrackListStore(ref.watch(appCacheDirectoryProvider)),
  ),
);

/// Finds the online match an album may have and remembers it in
/// `album_matches.json` under the app cache folder. The fake overrides keep
/// it in memory.
final albumMatchServiceProvider = Provider<AlbumMatchService>(
  (ref) => AlbumMatchService(
    lookups: ref.watch(lookupServiceProvider),
    cache: _cacheFile(ref, 'album_matches.json'),
  ),
);

/// What this phone remembers of the background check of the online links
/// (DESIGN.md 10c): in memory unless `main` gives it the files.
final linkCheckStoreProvider = Provider<LinkCheckStore>(
  (ref) => LinkCheckStore(),
);

/// [linkCheckStoreProvider], read from the files and rebuilt with every
/// change, for the screens that show it.
final linkChecksProvider = Provider<LinkCheckStore>((ref) {
  final store = ref.watch(linkCheckStoreProvider);
  store.addListener(ref.notifyListeners);
  ref.onDispose(() => store.removeListener(ref.notifyListeners));
  unawaited(store.load());
  return store;
});

/// In the data folder and not the cache's: the days a link was not found on
/// are not to be had again. The FIRST_RUN demo's stay out of the files.
LinkCheckStore fileLinkCheckStore(Ref ref) => LinkCheckStore(
  directory: firstRunDemo ? null : ref.watch(appDataDirectoryProvider),
);

/// Checks the online links and carries out what the owner answers about
/// them (Settings › Library data). It asks nothing on its own: the shell's
/// `LinkCheckRunner` says when.
final linkCheckerProvider = Provider<LinkChecker>((ref) {
  final tracks = ref.watch(trackListServiceProvider).store;
  return LinkChecker(
    repository: ref.watch(libraryRepositoryProvider),
    lookups: ref.watch(lookupServiceProvider),
    albums: ref.watch(albumMatchServiceProvider),
    store: ref.watch(linkCheckStoreProvider),
    knownTracks: (album) async => [
      for (final track in await tracks.read(album.source ?? '') ?? const [])
        SeenTrack(
          title: track.title,
          id: track.id,
          length: track.length,
          disc: track.disc,
        ),
    ],
    onRelinked: (entryId) => ref.read(artworkResolverProvider).forget(entryId),
    now: seasonClock,
  );
});

/// Whether the background check of the online links runs while the app is
/// open. Off unless `main` turns it on, so no test has a timer it did not
/// ask for.
final linkChecksRunProvider = Provider<bool>((ref) => false);

/// The match to suggest for the album entry `entryId` (Entry › Details:
/// album, possible match), looked for quietly while its details are open;
/// null when there is none, when the album is linked and when its
/// suggestions are stopped.
final albumSuggestionProvider = FutureProvider.autoDispose
    .family<FoundMatch?, String>((ref, entryId) async {
      final album = ref.watch(
        libraryProvider.select((l) => _matchKey(l.value?.entryById(entryId))),
      );
      final matches = await ref.watch(onlineMatchesProvider.future);
      if (album == null) return null;
      return ref.watch(albumMatchServiceProvider).suggest(album, matches);
    }, retry: (_, _) => null);

/// The fields the suggestion depends on: not the status or the ratings.
Entry? _matchKey(Entry? entry) => _albumKey(entry)?.copyWith(
  status: EntryStatus.want,
  tracks: [
    for (final track in entry?.tracks ?? const <Track>[])
      track.copyWith(rating: null),
  ],
);

/// The track list of the album entry [entryId]: null when none could be
/// found, an error when the fetch failed (offline, or the source did not
/// answer). Fetched again when the entry's source, title or artist change,
/// not when a track is rated.
final trackListProvider = FutureProvider.autoDispose.family<TrackList?, String>(
  (ref, entryId) async {
    final album = ref.watch(
      libraryProvider.select((l) => _albumKey(l.value?.entryById(entryId))),
    );
    if (album == null) return null;
    return ref.watch(trackListServiceProvider).load(album);
  },
  // No automatic retry: offline is said as such, and opening the album
  // again asks again.
  retry: (_, _) => null,
);

/// Season episodes (Show & seasons › Season episodes (all out) and Season
/// episodes (airing weekly)), stored under the app cache folder. The fake
/// overrides keep them in memory.
final episodeServiceProvider = Provider<EpisodeService>(
  (ref) => EpisodeService(
    lookups: ref.watch(lookupServiceProvider),
    resolver: ref.watch(artworkResolverProvider),
    store: FileEpisodeStore(ref.watch(appCacheDirectoryProvider)),
    splits: ref.watch(seasonSplitServiceProvider),
  ),
);

/// The splits of each show's seasons (Add / edit entry › Split into: pick
/// a split), stored under the app cache folder. The fake overrides keep
/// them in memory.
final seasonSplitServiceProvider = Provider<SeasonSplitService>(
  (ref) => SeasonSplitService(
    lookups: ref.watch(lookupServiceProvider),
    store: FileSeasonSplitStore(ref.watch(appCacheDirectoryProvider)),
    resolver: ref.watch(artworkResolverProvider),
  ),
);

/// The splits the sources offer for the entry `entryId`'s seasons: stored
/// ones, else fetched; null when the entry has no lookup id or nothing
/// answered. Fetched again when the entry's source or TMDB show change.
final seasonSplitsProvider = FutureProvider.autoDispose
    .family<List<SeasonSplit>?, String>(
      (ref, entryId) async {
        final entry = ref.watch(
          libraryProvider.select((l) => _splitKey(l.value?.entryById(entryId))),
        );
        if (entry == null) return null;
        return ref.watch(seasonSplitServiceProvider).load(entry);
      },
      // No automatic retry: the next open asks again.
      retry: (_, _) => null,
    );

/// The season names of the entry `entryId`, by number (the arc names of an
/// arcs split, section 10c); empty while unknown or in another split, so
/// the rows read "Season 3".
final seasonNamesProvider = Provider.autoDispose
    .family<Map<int, String>, String>((ref, entryId) {
      final entry = ref.watch(
        libraryProvider.select((l) => l.value?.entryById(entryId)),
      );
      final splits = ref.watch(seasonSplitsProvider(entryId)).value;
      if (entry == null || splits == null) return const {};
      return SeasonSplitService.names(entry, splits, seasonClock());
    });

/// The fields the splits depend on: those the episodes do ([_showKey]).
Entry? _splitKey(Entry? entry) => _showKey(entry);

/// The episodes of season `season` of the show `showId`: the stored ones,
/// then the fetched ones; null when none could be found, an error when the
/// fetch failed with nothing stored. Fetched again when the show's source
/// or title change, not when a season's status does.
final seasonEpisodesProvider = StreamProvider.autoDispose
    .family<SeasonEpisodes?, ({String showId, int season})>(
      (ref, key) {
        final show = ref.watch(
          libraryProvider.select(
            (l) => _showKey(l.value?.entryById(key.showId)),
          ),
        );
        if (show == null) return Stream.value(null);
        return ref.watch(episodeServiceProvider).load(show, key.season);
      },
      // No automatic retry: offline is said as such, and opening the
      // season again asks again.
      retry: (_, _) => null,
    );

/// Where the public ratings are kept (Entry › Details; DESIGN.md 10f): in
/// memory unless `main` gives it the file.
final publicRatingStoreProvider = Provider<PublicRatingStore>(
  (ref) => MemoryPublicRatingStore(),
);

/// The FIRST_RUN demo's ratings are the fake's and stay out of the file.
PublicRatingStore filePublicRatingStore(Ref ref) => firstRunDemo
    ? MemoryPublicRatingStore()
    : FilePublicRatingStore(_cacheFile(ref, 'public_ratings.json'));

final publicRatingServiceProvider = Provider<PublicRatingService>(
  (ref) => PublicRatingService(
    lookups: ref.watch(lookupServiceProvider),
    store: ref.watch(publicRatingStoreProvider),
  ),
);

/// The public rating of the entry `entryId`: the kept one, then the
/// fetched one when the kept one was due; null while unknown and when no
/// source has one, so the details show no line. Asked again when the
/// entry's lookup id, title, year, creator or kind change, not when its
/// status or your own rating do.
final publicRatingProvider = StreamProvider.autoDispose
    .family<PublicRating?, String>(
      (ref, entryId) {
        final entry = ref.watch(
          libraryProvider.select(
            (l) => _ratingKey(l.value?.entryById(entryId)),
          ),
        );
        if (entry == null) return Stream.value(null);
        return ref.watch(publicRatingServiceProvider).load(entry);
      },
      // No automatic retry: opening the details again asks again.
      retry: (_, _) => null,
    );

/// The same for a title Discover found that is out and not in the library
/// (Coming soon: add an upcoming entry), by its lookup id.
final foundRatingProvider = StreamProvider.autoDispose
    .family<PublicRating?, ({String id, RatingAsk ask})>(
      (ref, found) =>
          ref.watch(publicRatingServiceProvider).loadAsk(found.id, found.ask),
      retry: (_, _) => null,
    );

/// The fields the public rating depends on.
Entry? _ratingKey(Entry? entry) => entry == null
    ? null
    : Entry(
        id: entry.id,
        type: entry.type,
        title: entry.title,
        released: entry.released,
        creator: entry.creator,
        status: EntryStatus.want,
        added: entry.added,
        source: entry.source,
        tmdb: entry.tmdb,
        kind: entry.kind,
      );

/// The parts of the series an entry belongs to (Library › Movie in a series;
/// Book in a long series), stored under the app cache folder. The fake
/// overrides keep them in memory.
final seriesServiceProvider = Provider<SeriesService>(
  (ref) => SeriesService(
    lookups: ref.watch(lookupServiceProvider),
    resolver: ref.watch(artworkResolverProvider),
    store: FileSeriesStore(ref.watch(appCacheDirectoryProvider)),
  ),
);

/// The series of the entry `entryId`: the stored parts, then the fetched
/// ones; null when none could be found, an error when the fetch failed with
/// nothing stored. Fetched again when the entry's source, title, creator or
/// series change, not when its status does.
final seriesPartsProvider = StreamProvider.autoDispose
    .family<SeriesList?, String>(
      (ref, entryId) {
        final entry = ref.watch(
          libraryProvider.select(
            (l) => _seriesKey(l.value?.entryById(entryId)),
          ),
        );
        if (entry == null || entry.series == null) return Stream.value(null);
        return ref.watch(seriesServiceProvider).load(entry);
      },
      // No automatic retry: opening the details again asks again.
      retry: (_, _) => null,
    );

/// The fields the series depend on, so a status pick does not refetch.
Entry? _seriesKey(Entry? entry) => entry == null
    ? null
    : Entry(
        id: entry.id,
        type: entry.type,
        title: entry.title,
        released: entry.released,
        creator: entry.creator,
        status: EntryStatus.want,
        added: entry.added,
        source: entry.source,
        kind: entry.kind,
        series: entry.series,
      );

/// The fields the episodes depend on, so a status pick does not refetch:
/// the split too, since a split's seasons have their own episodes, and
/// every field the artwork resolver keys its match on (`keyFor`: the
/// seasons' dates give the year), so the match the details' preload made
/// serves the screen rather than being thrown away for a changed key.
Entry? _showKey(Entry? entry) => entry == null
    ? null
    : Entry(
        id: entry.id,
        type: entry.type,
        title: entry.title,
        released: entry.released,
        creator: entry.creator,
        status: EntryStatus.want,
        added: entry.added,
        source: entry.source,
        tmdb: entry.tmdb,
        coverFrom: entry.coverFrom,
        kind: entry.kind,
        seasonsFrom: entry.seasonsFrom,
        seasons: entry.seasons == null
            ? null
            : [
                for (final s in entry.seasons!)
                  Season(
                    season: s.season,
                    released: s.released,
                    manual: s.manual,
                  ),
              ],
      );

/// The fields the track list depends on, so a rating does not refetch.
Entry? _albumKey(Entry? entry) => entry == null
    ? null
    : Entry(
        id: entry.id,
        type: entry.type,
        title: entry.title,
        released: entry.released,
        creator: entry.creator,
        status: entry.status,
        added: entry.added,
        source: entry.source,
        kind: entry.kind,
        album: entry.album,
        // Only that it is a list made by hand: that list is not fetched.
        tracks: entry.hasOwnTracks ? const [Track(title: '', n: 1)] : null,
      );
