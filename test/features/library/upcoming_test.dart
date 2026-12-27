import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/lookup/movie_dates.dart';
import 'package:library_app/data/lookup/season_parts.dart';
import 'package:library_app/data/lookup/series_check.dart';
import 'package:library_app/data/models/release_dates.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/models/series.dart';
import 'package:library_app/data/upcoming/creator_lookup.dart';
import 'package:library_app/features/entry/series.dart';
import 'package:library_app/features/library/upcoming.dart';
import 'package:library_app/features/settings/display_preferences.dart';

void main() {
  final today = DateTime(2026, 10, 28);
  setUp(() => seasonClock = () => today);
  tearDown(() => seasonClock = DateTime.now);

  Entry entry(
    String id,
    MediaType type, {
    String? title,
    Released? released,
    String? creator,
    EntryStatus status = EntryStatus.want,
    List<Season>? seasons,
    EntryKind? kind,
    Series? series,
  }) => Entry(
    id: id,
    type: type,
    title: title ?? id,
    released: released,
    creator: creator,
    status: status,
    added: DateTime(2026, 1, 1),
    seasons: seasons,
    kind: kind,
    series: series,
  );

  const gollum = UpcomingPart(
    type: MediaType.movies,
    seriesName: 'The Lord of the Rings',
    entryId: 'fellowship',
    title: 'The Lord of the Rings: The Hunt for Gollum',
    released: Released(2027, 12, 17),
    number: 4,
    source: 'fake:gollum',
  );
  final fellowship = entry(
    'fellowship',
    MediaType.movies,
    title: 'The Fellowship of the Ring',
    released: const Released(2001),
    status: EntryStatus.done,
    series: const Series(name: 'The Lord of the Rings', number: 1),
  );
  final towers = entry(
    'towers',
    MediaType.movies,
    title: 'The Two Towers',
    released: const Released(2002),
    status: EntryStatus.done,
    series: const Series(name: 'The Lord of the Rings', number: 2),
  );

  group('upcomingItems', () {
    test('lists releases ahead of every status, coming seasons, undated wants and series parts, nearest first', () {
      final strangerThings = entry(
        'stranger-things',
        MediaType.shows,
        title: 'Stranger Things',
        status: EntryStatus.done,
        seasons: const [
          Season(season: 1, released: Released(2016), status: EntryStatus.done),
          Season(season: 2, released: Released(2017), status: EntryStatus.done),
          Season(season: 5, released: Released(2026, 11, 26)),
        ],
      );
      final items = upcomingItems(
        [
          entry('out', MediaType.movies, released: const Released(2024)),
          entry(
            'werwulf',
            MediaType.movies,
            title: 'Werwulf',
            released: const Released(2026, 12, 25),
            creator: 'Robert Eggers',
          ),
          entry(
            'king',
            MediaType.books,
            title: 'Other Worlds Than These',
            released: const Released(2026, 11, 10),
            creator: 'Stephen King',
          ),
          entry(
            'winds',
            MediaType.books,
            title: 'The Winds of Winter',
            creator: 'George R. R. Martin',
          ),
          // Not Want and undated: out, like any undated entry.
          entry('old', MediaType.books, status: EntryStatus.done),
          entry(
            'silksong',
            MediaType.games,
            title: 'Silksong',
            released: const Released(2027),
            status: EntryStatus.inProgress,
          ),
          entry(
            'junji',
            MediaType.anime,
            title: 'Strange: Junji Ito',
            released: const Released(2027, 1),
            kind: EntryKind.movie,
          ),
          strangerThings,
          fellowship,
          towers,
        ],
        parts: const [gollum],
        prefs: const DisplayPreferences(),
        today: today,
      );
      expect(items.map((i) => i.title), [
        'Other Worlds Than These',
        'Stranger Things',
        'Werwulf',
        'Strange: Junji Ito',
        // A year alone counts as out from the next year, so it sorts
        // after that year's dates.
        'The Hunt for Gollum',
        'Silksong',
        'The Winds of Winter',
      ]);
      expect(items.map((i) => i.wanted), [
        true,
        false,
        true,
        true,
        false,
        false,
        true,
      ]);
      expect(items.map((i) => i.kind), [
        UpcomingKind.entry,
        UpcomingKind.season,
        UpcomingKind.entry,
        UpcomingKind.entry,
        UpcomingKind.part,
        UpcomingKind.entry,
        UpcomingKind.entry,
      ]);
      expect(items.map((i) => i.detail), [
        'Stephen King',
        'Season 5',
        'Robert Eggers',
        null,
        'The Lord of the Rings',
        null,
        'George R. R. Martin',
      ]);
      expect(items.map((i) => i.rightLabel(today)), [
        'Nov 10',
        'Nov 26',
        'Dec 25',
        'Jan 2027',
        'Dec 17, 2027',
        '2027',
        'Date not set',
      ]);
      expect(items.map((i) => i.emphasized), [
        true,
        true,
        true,
        true,
        true,
        true,
        false,
      ]);
      expect(items[1].id, 'stranger-things#5');
      expect(items[4].id, 'part:movies/The Lord of the Rings/fake:gollum');
      expect(
        items[1].reason,
        'Stranger Things is in your library; seasons 1 and 2 are Done.',
      );
      expect(
        items[4].reason,
        'Part 4 of The Lord of the Rings; parts 1 and 2 are in your library.',
      );
      expect(items[5].reason, 'Silksong is in your library (Playing).');
      expect(items[0].sheetTitle, 'Other Worlds Than These');
      expect(items[1].sheetTitle, 'Stranger Things, Season 5');
      expect(items[4].sheetTitle, 'The Lord of the Rings: The Hunt for Gollum');

      expect(wantedUpcoming(items).map((i) => i.title), [
        'Other Worlds Than These',
        'Werwulf',
        'Strange: Junji Ito',
        'The Winds of Winter',
      ]);
    });

    test(
      'a movie is listed and sorted by the date Release dates picks from '
      'its dates by kind; under Digital a movie out in cinemas is coming',
      () {
        final dune = entry(
          'dune-3',
          MediaType.movies,
          title: 'Dune: Part Three',
          released: const Released(2026, 12, 18),
        ).copyWith(source: 'tmdb:movie:3');
        final out = entry(
          'out',
          MediaType.movies,
          title: 'Out in Cinemas',
          released: const Released(2026, 9, 1),
        ).copyWith(source: 'tmdb:movie:4');
        const dates = {
          'tmdb:movie:3': MovieDates(
            cinema: Released(2026, 12, 18),
            digital: Released(2027, 2),
          ),
          'tmdb:movie:4': MovieDates(
            cinema: Released(2026, 9, 1),
            digital: Released(2026, 11, 5),
          ),
          'fake:last-round': MovieDates(
            cinema: Released(2026, 12, 20),
            digital: Released(2027, 3, 1),
          ),
        };
        final found = FoundRelease(
          kind: FollowKind.directors,
          creatorId: 'clint-eastwood',
          creatorName: 'Clint Eastwood',
          match: const LookupMatch(
            type: MediaType.movies,
            title: 'The Last Round',
            source: 'fake:last-round',
            released: Released(2026, 12, 20),
          ),
          foundOn: today,
        );
        List<UpcomingItem> items(ReleaseDates setting) => upcomingItems(
          [dune, out],
          parts: const [],
          releases: [found],
          prefs: const DisplayPreferences(),
          settings: AppSettings(releaseDates: setting),
          movieDates: dates,
          today: today,
        );
        final both = items(ReleaseDates.both);
        expect(both.map((i) => i.title), [
          'Dune: Part Three',
          'The Last Round',
        ]);
        expect(both.first.released, const Released(2026, 12, 18));
        expect(both.first.dates, dates['tmdb:movie:3']);
        final digital = items(ReleaseDates.digital);
        expect(digital.map((i) => i.title), [
          'Out in Cinemas',
          'Dune: Part Three',
          'The Last Round',
        ]);
        expect(digital.map((i) => i.rightLabel(today)), [
          'Nov 5',
          'Feb 2027',
          'Mar 1, 2027',
        ]);
        final cinema = items(ReleaseDates.cinema);
        expect(cinema.map((i) => i.title), [
          'Dune: Part Three',
          'The Last Round',
        ]);
        expect(cinema.last.released, const Released(2026, 12, 20));
      },
    );

    test('a season set Want is wanted; a show set Want with no coming season is not listed', () {
      final wednesday = entry(
        'wednesday',
        MediaType.shows,
        title: 'Wednesday',
        status: EntryStatus.done,
        seasons: const [
          Season(season: 1, released: Released(2022), status: EntryStatus.done),
          Season(season: 3, released: Released(2027), status: EntryStatus.want),
        ],
      );
      final bear = entry(
        'bear',
        MediaType.shows,
        title: 'The Bear',
        seasons: const [
          Season(season: 1, released: Released(2022), status: EntryStatus.want),
        ],
      );
      final items = upcomingItems(
        [wednesday, bear],
        parts: const [],
        prefs: const DisplayPreferences(),
        today: today,
      );
      expect(items.map((i) => i.title), ['Wednesday']);
      expect(items.single.wanted, isTrue);
      expect(items.single.detail, 'Season 3');
    });

    test('Not interested rows stay out; a hidden part through its series', () {
      final show = entry(
        'show',
        MediaType.shows,
        status: EntryStatus.done,
        seasons: const [
          Season(season: 1, released: Released(2020), status: EntryStatus.done),
          Season(season: 2, released: Released(2027, 3)),
        ],
      );
      final movie = entry(
        'movie',
        MediaType.movies,
        released: const Released(2027),
        status: EntryStatus.done,
      );
      List<String> titles(
        DisplayPreferences prefs, {
        AppSettings settings = AppSettings.defaults,
      }) => upcomingItems(
        [show, movie, fellowship, towers],
        parts: const [gollum],
        prefs: prefs,
        settings: settings,
        today: today,
      ).map((i) => i.title).toList();
      expect(titles(const DisplayPreferences()), [
        'show',
        'The Hunt for Gollum',
        'movie',
      ]);
      expect(
        titles(
          const DisplayPreferences(),
          settings: const AppSettings(notInterested: {'show#2', 'movie'}),
        ),
        ['The Hunt for Gollum'],
      );
      expect(
        titles(
          DisplayPreferences(
            hiddenSeriesParts: {
              seriesKey(MediaType.movies, 'The Lord of the Rings'): {
                'fake:gollum',
              },
            },
          ),
        ),
        ['show', 'movie'],
      );
    });
  });

  group('coming parts of seasons (owner\'s decision, 2026-11-04)', () {
    final frieren = entry(
      'frieren',
      MediaType.anime,
      title: 'Frieren',
      status: EntryStatus.inProgress,
      kind: EntryKind.series,
      seasons: const [
        Season(
          season: 1,
          released: Released(2023, 9, 29),
          status: EntryStatus.done,
        ),
        Season(
          season: 2,
          released: Released(2026, 1, 16),
          status: EntryStatus.inProgress,
        ),
        Season(season: 3, released: Released(2027, 10)),
      ],
    );
    const part = ComingPart(
      entryId: 'frieren',
      season: 2,
      part: 2,
      released: Released(2027, 1, 10),
    );

    test('episodes the show\'s split has no season for are "New episodes" '
        'with their date, never a numbered season', () {
      // Kept as two story arcs (a TMDB group), both watched; AniList
      // dates a "Season 3 Part 2" the group has no season for.
      final show = frieren.copyWith(
        status: EntryStatus.done,
        seasonsFrom: 'tmdb:group:arcs',
        seasons: const [
          Season(
            season: 1,
            released: Released(2023, 9, 29),
            status: EntryStatus.done,
          ),
          Season(
            season: 2,
            released: Released(2024, 1, 5),
            status: EntryStatus.done,
          ),
        ],
      );
      final episodes = ComingPart.newEpisodes(
        entryId: 'frieren',
        released: const Released(2027, 1, 10),
      );
      List<UpcomingItem> rows(Entry show, {AppSettings? settings}) =>
          upcomingItems(
            [show],
            parts: const [],
            comingParts: [episodes],
            prefs: const DisplayPreferences(),
            settings: settings ?? AppSettings.defaults,
            today: today,
          );
      final row = rows(show).single;
      expect(row.detail, 'New episodes');
      expect(row.kind, UpcomingKind.season);
      expect(row.isNewEpisodes, isTrue);
      expect(row.season, isNull);
      expect(row.id, 'frieren#new');
      expect(row.released, const Released(2027, 1, 10));
      expect(row.sheetTitle, 'Frieren, New episodes');
      // Watched, so it is on the Library tab.
      expect(row.wanted, isTrue);
      // Not interested hides it by its key.
      expect(
        rows(show, settings: const AppSettings(notInterested: {'frieren#new'})),
        isEmpty,
      );
      // A show never started but set Want: its new episodes are too.
      final unset = show.copyWith(
        status: EntryStatus.want,
        seasons: [for (final s in show.seasons!) s.copyWith(status: null)],
      );
      expect(rows(unset).single.wanted, isTrue);
      // A season of the show's own coming on that date (the split got
      // one since, or an older build wrote one): that row alone.
      final placed = show.copyWith(
        seasons: [
          ...show.seasons!,
          const Season(season: 3, released: Released(2027, 1, 9)),
        ],
      );
      expect(rows(placed).map((i) => i.detail), ['Season 3']);
    });

    test('its own row, "Season 2, Part 2", wanted when the season is '
        'watched, or not set in a show otherwise watched', () {
      final items = upcomingItems(
        [frieren],
        parts: const [],
        comingParts: const [part],
        prefs: const DisplayPreferences(),
        today: today,
      );
      expect(items.map((i) => i.detail), ['Season 2, Part 2', 'Season 3']);
      final row = items.first;
      expect(row.kind, UpcomingKind.season);
      expect(row.id, 'frieren#2.2');
      expect(row.wanted, isTrue);
      expect(row.released, const Released(2027, 1, 10));
      expect(row.season!.season, 2);
      expect(row.sheetTitle, 'Frieren, Season 2, Part 2');
      expect(
        row.reason,
        "Frieren is in your library; you're watching season 2.",
      );
      expect(wantedUpcoming(items).single, row);
      // Not interested hides it by its key.
      expect(
        upcomingItems(
          [frieren],
          parts: const [],
          comingParts: const [part],
          prefs: const DisplayPreferences(),
          settings: const AppSettings(notInterested: {'frieren#2.2'}),
          today: today,
        ).map((i) => i.detail),
        ['Season 3'],
      );
      // A season Not set in a show otherwise watched (a re-split brought
      // it in without a status; One Punch Man's season 3, 2026-12-06):
      // new episodes of something watched all the same.
      final unset = frieren.copyWith(
        seasons: [
          for (final s in frieren.seasons!)
            s.season == 2 ? s.copyWith(status: null) : s,
        ],
      );
      List<UpcomingItem> rows(Entry show) =>
          comingPartItems([show], const [part], today: today);
      expect(rows(unset).single.wanted, isTrue);
      expect(wantsPartOf(unset, unset.seasons![1]), isTrue);
      // Not once the show is dropped, nor when no season of it is set
      // (never started: Discover's), nor a season dropped itself.
      expect(
        rows(unset.copyWith(status: EntryStatus.dnf)).single.wanted,
        isFalse,
      );
      final never = frieren.copyWith(
        seasons: [for (final s in frieren.seasons!) s.copyWith(status: null)],
      );
      expect(rows(never).single.wanted, isFalse);
      final dropped = frieren.copyWith(
        seasons: [
          for (final s in frieren.seasons!)
            s.season == 2 ? s.copyWith(status: EntryStatus.dnf) : s,
        ],
      );
      expect(rows(dropped).single.wanted, isFalse);
      expect(
        wantsPart(const Season(season: 1, status: EntryStatus.dnf)),
        isFalse,
      );
      expect(
        wantsPart(const Season(season: 1, status: EntryStatus.want)),
        isTrue,
      );
    });

    test('a part out, of a season gone, or of a show gone is not listed', () {
      expect(
        comingPartItems(
          [frieren],
          const [
            ComingPart(
              entryId: 'frieren',
              season: 2,
              part: 2,
              released: Released(2026, 1, 16),
            ),
            ComingPart(
              entryId: 'frieren',
              season: 9,
              part: 2,
              released: Released(2027),
            ),
            ComingPart(
              entryId: 'gone',
              season: 1,
              part: 2,
              released: Released(2027),
            ),
          ],
          today: today,
        ),
        isEmpty,
      );
    });
  });

  group('one title found two ways (2026-10-31)', () {
    FoundRelease found(
      String source,
      String title, {
      MediaType type = MediaType.movies,
      Released? released,
      String? creator,
      String creatorName = 'Pixar',
      FollowKind kind = FollowKind.studios,
    }) => FoundRelease(
      kind: kind,
      creatorId: creatorName.toLowerCase(),
      creatorName: creatorName,
      match: LookupMatch(
        type: type,
        title: title,
        source: source,
        released: released,
        creator: creator,
        description: 'Gollum is hunted.',
      ),
      foundOn: today,
    );

    List<UpcomingItem> items(
      List<FoundRelease> releases, {
      List<Entry>? library,
      DisplayPreferences prefs = const DisplayPreferences(),
    }) => upcomingItems(
      library ?? [fellowship, towers],
      parts: const [gollum],
      releases: releases,
      prefs: prefs,
      today: today,
    );

    test('a followed creator\'s release that is a part of a followed series '
        'is one row: the series detail, the release\'s creator and '
        'description, both reasons', () {
      for (final release in [
        // The same lookup id.
        found('fake:gollum', 'The Lord of the Rings: The Hunt for Gollum'),
        // Another id, the same title and year.
        found(
          'tmdb:movie:9',
          'The Lord of the Rings: The Hunt for Gollum',
          released: const Released(2027, 12, 17),
        ),
      ]) {
        final list = items([release]);
        expect(list, hasLength(1));
        final row = list.single;
        expect(row.kind, UpcomingKind.part);
        expect(row.title, 'The Hunt for Gollum');
        expect(row.detail, 'The Lord of the Rings');
        expect(row.creator, 'Pixar');
        expect(row.description, 'Gollum is hunted.');
        expect(
          row.reason,
          endsWith('A new movie from Pixar, whom you follow.'),
        );
        expect(row.reason, startsWith('Part 4 of The Lord of the Rings'));
        expect(row.source, release.key);
      }
    });

    test('a release whose part the owner hid stays hidden', () {
      final prefs = DisplayPreferences(
        hiddenSeriesParts: {
          seriesKey(MediaType.movies, 'The Lord of the Rings'): {'fake:gollum'},
        },
      );
      expect(
        items([found('fake:gollum', 'The Hunt for Gollum')], prefs: prefs),
        isEmpty,
      );
    });

    test('what is ahead is listed, and what came out within the last month, '
        'but not an entry that is out (2026-12-24)', () {
      const outPart = UpcomingPart(
        type: MediaType.movies,
        seriesName: 'The Lord of the Rings',
        entryId: 'fellowship',
        title: 'The Lord of the Rings: The War of the Rohirrim',
        released: Released(2026, 10, 10),
        number: 5,
        source: 'fake:rohirrim',
      );
      final list = upcomingItems(
        [
          fellowship,
          towers,
          // Klara and the Sun once set Want: an entry out on Oct 21.
          entry('klara', MediaType.movies, released: Released(2026, 10, 21)),
        ],
        parts: const [gollum, outPart],
        releases: [
          found(
            'tmdb:movie:1',
            'Out three weeks ago',
            released: const Released(2026, 10, 6),
          ),
          found(
            'tmdb:movie:6',
            'Out a month and a day ago',
            released: const Released(2026, 9, 27),
          ),
          found(
            'tmdb:movie:2',
            'Out today',
            released: const Released(2026, 10, 28),
          ),
          found(
            'tmdb:movie:3',
            'Out tomorrow',
            released: const Released(2026, 10, 29),
          ),
          found(
            'ol:work:4',
            'A book of this year',
            type: MediaType.books,
            creatorName: 'Stephen King',
            kind: FollowKind.authors,
            released: const Released(2026),
          ),
          found('tmdb:movie:5', 'No date'),
        ],
        prefs: const DisplayPreferences(),
        today: today,
      );
      expect(
        [for (final item in list) item.title],
        // A book dated to this year counts as coming until the year is out.
        // What the checks recorded without a date is announced, and last.
        [
          // What is out first, the newest before the older, Klara among
          // them as a wanted title out for less than thirty days.
          'Out today',
          'klara',
          'The War of the Rohirrim',
          'Out three weeks ago',
          'Out tomorrow',
          'A book of this year',
          'The Hunt for Gollum',
          'No date',
        ],
      );
    });

    test('nothing of a series or a creator unfollowed since is listed', () {
      final list = upcomingItems(
        [fellowship, towers],
        parts: const [gollum],
        releases: [found('tmdb:movie:3', 'By Pixar')],
        prefs: const DisplayPreferences(),
        settings: AppSettings.defaults.copyWith(
          unfollowed: {
            FollowKind.series: {'movies/lordoftherings'},
          },
        ),
        today: today,
      );
      expect([for (final item in list) item.title], ['By Pixar']);
    });

    test('a release of the same title in another year is its own row', () {
      final list = items([
        found(
          'tmdb:movie:10',
          'The Lord of the Rings: The Hunt for Gollum',
          released: const Released(2031, 5, 1),
        ),
      ]);
      expect(list.map((i) => i.kind), [
        UpcomingKind.part,
        UpcomingKind.release,
      ]);
    });

    test('a book in the library is not listed again as an author\'s new '
        'book, "Vol." aside', () {
      final berserk = entry(
        'berserk-43',
        MediaType.books,
        title: 'Berserk Vol. 43',
        released: const Released(2026, 11, 24),
        creator: 'Kentaro Miura, Studio Gaga, Kouji Mori',
      );
      final release = found(
        'openlibrary:OL45045598W',
        'Berserk 43',
        type: MediaType.books,
        released: const Released(2026, 10, 26),
        creator: 'Kentaro Miura',
        creatorName: 'Kentaro Miura',
        kind: FollowKind.authors,
      );
      expect(items([release], library: [berserk]).map((i) => i.id), [
        'berserk-43',
      ]);
      // Another author's book of that title is listed.
      final other = found(
        'openlibrary:OL2W',
        'Berserk 43',
        type: MediaType.books,
        released: const Released(2026, 11, 26),
        creator: 'Someone Else',
        creatorName: 'Someone Else',
        kind: FollowKind.authors,
      );
      expect(items([other], library: [berserk]), hasLength(2));
    });

    test('two releases of one title from two creators are one row', () {
      final list = items([
        found(
          'tmdb:movie:11',
          'Toy Story 5',
          released: const Released(2027, 6, 19),
        ),
        found(
          'tmdb:movie:12',
          'Toy Story 5',
          released: const Released(2027, 6, 19),
          creatorName: 'Andrew Stanton',
          kind: FollowKind.directors,
        ),
      ], library: const []);
      expect(list.map((i) => i.title), ['Toy Story 5']);
    });

    test('volumeTitleKey sets "Vol." aside', () {
      expect(volumeTitleKey('Berserk Vol. 43'), volumeTitleKey('Berserk 43'));
      expect(
        volumeTitleKey('Berserk, Volume 43'),
        volumeTitleKey('berserk 43'),
      );
      expect(
        volumeTitleKey('Berserk 42') == volumeTitleKey('Berserk 43'),
        isFalse,
      );
    });
  });

  group('covers', () {
    test('a part and a found release carry the cover the check recorded, at '
        'the cache size; an entry has the entry\'s own', () {
      const part = UpcomingPart(
        type: MediaType.movies,
        seriesName: 'The Lord of the Rings',
        entryId: 'movies/fellowship',
        title: 'The Hunt for Gollum',
        released: Released(2027, 12, 17),
        cover: 'https://image.tmdb.org/t/p/w342/gollum.jpg',
      );
      expect(
        UpcomingItem.part(part, owned: const []).coverUrl,
        'https://image.tmdb.org/t/p/w342/gollum.jpg',
      );
      expect(
        UpcomingItem.part(
          const UpcomingPart(
            type: MediaType.books,
            seriesName: 'Dune',
            entryId: 'books/dune',
            title: 'Dune: Part Eight',
            released: Released(2028),
          ),
          owned: const [],
        ).coverUrl,
        isNull,
      );
      final release = FoundRelease(
        kind: FollowKind.artists,
        creatorId: 'alice in chains',
        creatorName: 'Alice in Chains',
        match: const LookupMatch(
          type: MediaType.music,
          title: 'Rainier Fog II',
          source: 'deezer:album:1',
          coverUrl: 'https://cdn/medium.jpg',
          largeCoverUrl: 'https://cdn/big.jpg',
        ),
        foundOn: DateTime(2026, 10, 31),
      );
      expect(UpcomingItem.release(release).coverUrl, 'https://cdn/big.jpg');
      expect(
        UpcomingItem.entry(
          entry('a', MediaType.movies, released: const Released(2027)),
        ).coverUrl,
        isNull,
      );
    });
  });

  group('upcomingGroups', () {
    test(
      'months of this year, months with their year, years, then Date not set',
      () {
        final items = upcomingItems(
          [
            entry(
              'a',
              MediaType.movies,
              released: const Released(2026, 11, 10),
            ),
            entry('b', MediaType.movies, released: const Released(2026, 11)),
            entry('c', MediaType.movies, released: const Released(2026)),
            entry('d', MediaType.movies, released: const Released(2027, 1, 5)),
            entry('e', MediaType.movies, released: const Released(2027, 3)),
            entry('f', MediaType.movies, released: const Released(2027)),
            entry('g', MediaType.movies),
            entry('h', MediaType.movies, released: const Released(2026, 11, 2)),
          ],
          parts: const [],
          prefs: const DisplayPreferences(),
          today: today,
        );
        final groups = upcomingGroups(items, today: today);
        expect(groups.map((g) => g.name), [
          'November',
          '2026',
          'January 2027',
          'March 2027',
          '2027',
          'Date not set',
        ]);
        // Exact dates in day order, then the month alone.
        expect(groups.first.items.map((i) => i.id), ['h', 'a', 'b']);
      },
    );
  });

  group('reasons', () {
    test('a season names the seasons with the show\'s status', () {
      expect(
        seasonReason(
          entry(
            'frieren',
            MediaType.anime,
            title: 'Frieren',
            kind: EntryKind.series,
            status: EntryStatus.inProgress,
            seasons: const [
              Season(
                season: 1,
                released: Released(2023),
                status: EntryStatus.done,
              ),
              Season(
                season: 2,
                released: Released(2026, 1),
                status: EntryStatus.inProgress,
              ),
              Season(season: 3, released: Released(2027, 1)),
            ],
          ),
          today: today,
        ),
        "Frieren is in your library; you're watching season 2.",
      );
      expect(
        seasonReason(
          entry(
            'new',
            MediaType.shows,
            title: 'New',
            seasons: const [Season(season: 1, released: Released(2027))],
          ),
          today: today,
        ),
        // One season is the show: saved without a status, it has the show's.
        'New is in your library; season 1 is Want.',
      );
    });

    test('a part counts the parts in the library when numbers are missing', () {
      final unnumbered = towers.copyWith(
        series: const Series(name: 'The Lord of the Rings'),
      );
      expect(
        partReason(gollum, owned: [fellowship, unnumbered]),
        'The Lord of the Rings is in your library (2 movies).',
      );
      expect(
        partReason(gollum, owned: [fellowship]),
        'Part 4 of The Lord of the Rings; part 1 is in your library.',
      );
    });

    test('numberedPhrase', () {
      expect(numberedPhrase('part', [3]), 'part 3');
      expect(numberedPhrase('part', [2, 1]), 'parts 1 and 2');
      expect(numberedPhrase('part', [3, 1, 2]), 'parts 1–3');
      expect(numberedPhrase('part', [1, 2, 4]), 'parts 1, 2 and 4');
    });
  });
}
