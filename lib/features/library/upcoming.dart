import 'package:flutter/foundation.dart';

import '../../data/lookup/movie_dates.dart';
import '../../data/lookup/season_check.dart';
import '../../data/lookup/book_match.dart';
import '../../data/lookup/lookup_match.dart';
import '../../data/lookup/public_rating.dart';
import '../../data/lookup/season_parts.dart';
import '../../data/lookup/series_check.dart';
import '../../data/lookup/text_clean.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/release_dates.dart';
import '../../data/models/entry.dart';
import '../../data/models/follow_kind.dart';
import '../../data/models/entry_status.dart';
import '../../data/models/media_type.dart';
import '../../data/models/released.dart';
import '../../data/models/season.dart';
import '../../data/upcoming/creator_lookup.dart';
import '../../widgets/labels.dart';
import '../entry/series.dart';
import '../settings/display_preferences.dart';
import 'home_sections.dart';
import 'library_sort.dart';

/// Where an upcoming row comes from.
enum UpcomingKind {
  /// An entry of the library with a release date still ahead, or one set
  /// Want that nothing says is out ("Date not set").
  entry,

  /// A coming season of a show or anime series in the library, or a later
  /// part of one of its seasons ("Season 3, Part 2").
  season,

  /// A part of a followed series that is not in the library, as the daily
  /// series check recorded it.
  part,

  /// A new release of a followed creator that is not in the library, as the
  /// creator check recorded it (Settings › Upcoming releases).
  release,
}

/// A follow by its kind and its id among them (`Follows.find`).
typedef FollowId = ({FollowKind kind, String id});

String _seriesFollowId(UpcomingPart part) =>
    '${part.type.name}/${titleKey(part.seriesName)}';

/// One row of Library › Coming soon (Coming soon: Library tab, Discover tab
/// and All tab). [wanted] rows are what the owner asked for
/// ([wantsRelease]); the rest are listed under Discover with "Add", and
/// [reason] says why they are there (Coming soon: add an upcoming entry).
@immutable
class UpcomingItem {
  const UpcomingItem._({
    required this.kind,
    required this.id,
    required this.type,
    required this.title,
    required this.wanted,
    required this.reason,
    this.released,
    this.detail,
    this.creator,
    this.description = '',
    this.entry,
    this.season,
    this.seasonPart,
    this.part,
    this.release,
    this.dates,
    this.follows = const [],
  });

  /// An entry with a release ahead, or set Want and not known to be out; a
  /// movie
  /// listed by the date Settings › Movies › Release dates picks from its
  /// [dates] by kind ([shownRelease]).
  factory UpcomingItem.entry(
    Entry entry, {
    MovieDates? dates,
    ReleaseDates releaseDates = ReleaseDates.both,
  }) => UpcomingItem._(
    kind: UpcomingKind.entry,
    id: entry.id,
    type: entry.type,
    title: entry.title,
    released: shownRelease(entry.released, dates, releaseDates),
    dates: dates,
    detail: _creator(entry),
    creator: _creator(entry),
    description: entry.description,
    wanted: entry.status == EntryStatus.want,
    reason:
        '${entry.title} is in your library (${entry.status.labelFor(entry.type)}).',
    entry: entry,
  );

  /// A coming [season] of [show] (a show or an anime series), announced
  /// with a date or without.
  factory UpcomingItem.season(Entry show, Season season, {DateTime? today}) =>
      UpcomingItem._(
        kind: UpcomingKind.season,
        id: seasonKey(show.id, season.season),
        type: show.type,
        title: show.title,
        released: season.released,
        detail: 'Season ${season.season}',
        creator: _creator(show),
        description: show.description,
        wanted: wantsRelease(show, season),
        reason: seasonReason(show, today: today),
        entry: show,
        season: season,
        follows: [(kind: FollowKind.shows, id: show.id)],
      );

  /// A later [part] of [season] of [show] still to come (owner's decision,
  /// 2026-11-04: new episodes of something watched are what Coming soon
  /// is for): its own row, "Season 3, Part 2", wanted when the season is
  /// Want, In progress or Done, or not set in a show otherwise watched
  /// ([wantsPartOf]).
  factory UpcomingItem.seasonPart(
    Entry show,
    Season season,
    ComingPart part, {
    DateTime? today,
  }) => UpcomingItem._(
    kind: UpcomingKind.season,
    id: part.key,
    type: show.type,
    title: show.title,
    released: part.released,
    detail: partLabel(season.season, part.part),
    creator: _creator(show),
    description: show.description,
    wanted: wantsPartOf(show, season),
    reason: seasonReason(show, today: today),
    entry: show,
    season: season,
    seasonPart: part,
  );

  /// Episodes of [show] on their way that the split its seasons are in
  /// has no season for ([ComingPart.newEpisodes]; owner's decision,
  /// 2026-12-05): "New episodes" with their date, never a season numbered
  /// as a source numbers it. Wanted when a season of the show is Want, In
  /// progress or Done, or the show is Want ([wantsNewEpisodes]).
  factory UpcomingItem.newEpisodes(
    Entry show,
    ComingPart part, {
    DateTime? today,
  }) => UpcomingItem._(
    kind: UpcomingKind.season,
    id: part.key,
    type: show.type,
    title: show.title,
    released: part.released,
    detail: newEpisodesLabel,
    creator: _creator(show),
    description: show.description,
    wanted: wantsNewEpisodes(show),
    reason: seasonReason(show, today: today),
    entry: show,
    seasonPart: part,
  );

  /// A part of a followed series not in the library; [owned] are the
  /// library's entries of that series. A [release] of a followed creator
  /// that is the same title ([sameUpcoming]) is folded in: one row, the
  /// series as its detail, with the release's creator, description, cover
  /// and movie [dates], and both reasons.
  factory UpcomingItem.part(
    UpcomingPart part, {
    required List<Entry> owned,
    FoundRelease? release,
    MovieDates? dates,
    ReleaseDates releaseDates = ReleaseDates.both,
  }) {
    final match = release?.match;
    return UpcomingItem._(
      kind: UpcomingKind.part,
      id: 'part:${part.type.name}/${part.seriesName}/${part.partKey}',
      type: part.type,
      title: seriesPartTitle(part.title, part.seriesName),
      released: shownRelease(part.released, dates, releaseDates),
      dates: dates,
      detail: seriesDisplayName(part.seriesName),
      creator: release == null ? null : match!.creator ?? release.creatorName,
      description: match?.description ?? '',
      wanted: false,
      reason: [
        partReason(part, owned: owned),
        if (release != null) releaseReason(release),
      ].join(' '),
      part: part,
      release: release,
      follows: [
        (kind: FollowKind.series, id: _seriesFollowId(part)),
        if (release != null) (kind: release.kind, id: release.creatorId),
      ],
    );
  }

  /// A release of a followed creator not in the library, or a title of
  /// another type named after a followed series (the franchise check's;
  /// its detail is the series, "Show · Blade Runner"); a movie listed by
  /// the date Settings › Movies › Release dates picks from its [dates].
  /// [also] are the other ways the same title was found, a followed
  /// series' title that is a followed creator's too: one row, the series
  /// as its detail, the creator from the creator's release, and every
  /// reason.
  factory UpcomingItem.release(
    FoundRelease release, {
    List<FoundRelease> also = const [],
    MovieDates? dates,
    ReleaseDates releaseDates = ReleaseDates.both,
  }) {
    final all = [release, ...also];
    final lead = all.firstWhere((r) => r.isFranchise, orElse: () => release);
    final by = all.where((r) => !r.isFranchise).firstOrNull;
    final creator = by == null
        ? lead.match.creator
        : by.match.creator ?? by.creatorName;
    final reasons = <String>[];
    for (final r in [lead, ...all]) {
      final reason = releaseReason(r);
      if (!reasons.contains(reason)) reasons.add(reason);
    }
    return UpcomingItem._(
      kind: UpcomingKind.release,
      id: release.key,
      type: lead.match.type,
      title: lead.match.title,
      released: shownRelease(lead.match.released, dates, releaseDates),
      dates: dates,
      detail: lead.isFranchise ? seriesDisplayName(lead.creatorName) : creator,
      creator: creator,
      description: all
          .map((r) => r.match.description)
          .firstWhere((d) => d.isNotEmpty, orElse: () => ''),
      wanted: false,
      reason: reasons.join(' '),
      release: lead,
      follows: [
        for (final r in {lead, ...all}) (kind: r.kind, id: r.creatorId),
      ],
    );
  }

  final UpcomingKind kind;

  /// Tells the row apart, and is the key Not interested hides an entry, a
  /// season or a found release by (`AppSettings.notInterested`); a part of a
  /// series is hidden by its [source] ([hiddenBy]).
  final String id;

  /// The key Not interested writes for this row; null for a part of a
  /// series without a lookup id, which is hidden through its series' Choose
  /// what to show.
  String? get hiddenBy => kind == UpcomingKind.part ? source : id;

  final MediaType type;
  final String title;

  /// Null for a title announced, or set Want, without a date ("Date not
  /// set").
  final Released? released;

  /// After the type: the creator, "Season 3", or the series name.
  final String? detail;
  final String? creator;
  final String description;
  final bool wanted;

  /// "Why it's here", for a row that is not wanted.
  final String reason;

  final Entry? entry;
  final Season? season;

  /// The part of [season] this row is, for a part row; for a "New
  /// episodes" row the episodes themselves, with no [season].
  final ComingPart? seasonPart;
  final UpcomingPart? part;
  final FoundRelease? release;

  /// A movie's dates by kind as the checks recorded them, for the add
  /// sheet's "In cinemas Dec 18 · Digital Feb 2027" line under Both.
  final MovieDates? dates;

  /// The follows the row was found for, which its sheet offers to unfollow;
  /// none for an entry.
  final List<FollowId> follows;

  /// "Severance · Season 3", a part's full title, else the title: what the
  /// toasts call it, as on the desktop.
  String get fullTitle => switch (part) {
    final part? => part.title,
    null when kind == UpcomingKind.season => '$title · $detail',
    null => title,
  };

  /// What a source is asked the public rating of a title that is not in the
  /// library for; an entry or a season has the entry's own rating.
  RatingAsk get ratingAsk => (
    type: type,
    kind: null,
    source: source,
    tmdb: null,
    title: part?.title ?? title,
    year: released?.year,
    creator: creator,
  );

  /// The lookup id Add to library starts the entry form from, for a part
  /// or a found release; null when the source gave none.
  String? get source => release?.match.source ?? part?.source;

  /// The cover of a part or a found release not in the library, as the
  /// daily check recorded it from the lookup's list, at the size the cache
  /// keeps; null while the title has no art yet (the add sheet then shows
  /// the placeholder). An entry or a season has the entry's own cover.
  String? get coverUrl => release?.match.cacheCoverUrl ?? part?.cover;

  /// Whether the title is out already: Discover lists it for a month after
  /// its release ([isInDiscover]), the Library tab and the home for thirty
  /// days ([staysListed]).
  bool isOut(DateTime today) => released?.isReleasedOn(today) ?? false;

  /// "Nov 10", "Jan 2027", "2027", or "Date not set"; "Out Nov 24" for a
  /// title that is out ("Out Nov" for a month alone), never with the year, since it is a month old at
  /// most.
  String rightLabel(DateTime today) => switch (released) {
    final released? when isOut(today) => _outLabel(released),
    final released? => comingSoonLabel(released, today: today),
    null => 'Date not set',
  };

  static String _outLabel(Released released) {
    final day = released.day;
    final month = monthAbbreviations[(released.month ?? 1) - 1];
    return released.month == null
        ? 'Out ${released.year}'
        : ['Out', month, ?day].join(' ');
  }

  /// Every date stands in the text color on the row, exact, month-only or
  /// year-only alike; only "Date not set" stays muted.
  bool get emphasized => released != null;

  /// What the add sheet calls it: "Stranger Things, Season 5" for a
  /// season ("Frieren, Season 3, Part 2" for a part of one, "One Punch
  /// Man, New episodes" for episodes the split has no season for), a
  /// part's full title as the lookup lists it, else the title.
  String get sheetTitle => switch ((season, part)) {
    (final season?, _) =>
      '$title, ${seasonPart == null ? 'Season ${season.season}' : detail}',
    (_, final part?) => part.title,
    _ when isNewEpisodes => '$title, $newEpisodesLabel',
    _ => title,
  };

  /// Whether this row is new episodes with no place in the show's split.
  bool get isNewEpisodes => seasonPart?.isUnplaced ?? false;

  /// The detail of a "New episodes" row.
  static const newEpisodesLabel = 'New episodes';

  /// The key a season is hidden by.
  static String seasonKey(String entryId, int season) => '$entryId#$season';

  /// "Season 3, Part 2".
  static String partLabel(int season, int part) => 'Season $season, Part $part';
}

/// Whether a later part of [season] still to come is one the owner asked
/// for: the season is Want, In progress or Done (new episodes of something
/// watched; owner's decision, 2026-11-04). A season Not set or DNF is not.
bool wantsPart(Season season) => switch (season.status) {
  EntryStatus.want || EntryStatus.inProgress || EntryStatus.done => true,
  _ => false,
};

/// The same for a part of [season] of [show]: a season not set counts too
/// while the show wants its new episodes ([wantsNewEpisodes]). A re-split brings a season the old split had no episodes for
/// in without a status, and the check adds seasons without one: the part
/// is new episodes of something watched all the same (One Punch Man's
/// season 3 after "Split into", 2026-12-06; the desktop's
/// `wants_part_of`). What decides a part's row in Coming soon and on the
/// home.
bool wantsPartOf(Entry show, Season season) =>
    wantsPart(season) || (season.status == null && wantsNewEpisodes(show));

/// Whether new episodes of [show] with no place in its split are ones the
/// owner asked for: the show is Want, or it is not dropped and one of its
/// seasons is Want, In progress or Done, as a part's season must be
/// ([wantsPart]).
bool wantsNewEpisodes(Entry show) =>
    show.status == EntryStatus.want ||
    (show.status != EntryStatus.dnf &&
        (show.seasons ?? const []).any(wantsPart));

/// The rows of the coming parts of seasons ([ComingPart], as the season
/// check recorded them) among [entries]: each part whose show and season
/// are still there and whose date is still ahead, and the new episodes a
/// show's split has no season for ("New episodes"), unless the show has a
/// season of its own coming on that date by now. A part that is out stays
/// with a season that is Want, as a season does ([staysListed]).
List<UpcomingItem> comingPartItems(
  List<Entry> entries,
  List<ComingPart> parts, {
  required DateTime today,
}) {
  final byId = {for (final e in entries) e.id: e};
  final items = <UpcomingItem>[];
  for (final part in parts) {
    final show = byId[part.entryId];
    if (show == null) continue;
    final out = part.released.isReleasedOn(today);
    if (out && !staysListed(part.released, today)) continue;
    final seasons = show.seasons ?? const <Season>[];
    if (part.isUnplaced) {
      if (out) continue;
      final placed = seasons.any(
        (s) =>
            s.released != null &&
            !s.released!.isReleasedOn(today) &&
            SeasonCheck.sameRelease(part.released, s.released),
      );
      if (!placed) {
        items.add(UpcomingItem.newEpisodes(show, part, today: today));
      }
      continue;
    }
    final season = seasons.where((s) => s.season == part.season).firstOrNull;
    if (season != null && (!out || wantsRelease(show, season))) {
      items.add(UpcomingItem.seasonPart(show, season, part, today: today));
    }
  }
  return items;
}

/// "Out now", a month, a year or "Date not set" of the list, with its rows.
@immutable
class UpcomingGroup {
  const UpcomingGroup(this.name, this.items);

  final String name;
  final List<UpcomingItem> items;
}

/// What the library itself has on its way (DESIGN.md section 8; owner's
/// decision, 2026-12-23, the same in the desktop app, whose `upcoming` and
/// `discover` run the same `coming_titles.json`), in the order of
/// [compareUpcoming]. [entries] have the seasonal-only ones left out.
///
/// Wanted, for the home and the Library tab, is everything set Want that is
/// not out, or came out within the last thirty days (owner's decision,
/// 2026-12-27; [staysListed]): every such season, dated or only announced,
/// that is Want, or not set in a show that is; the later parts of seasons
/// ([comingParts], [wantsPartOf]); any other entry; and, without a date,
/// what nothing says is out ([Standing]). What is out leaves by itself
/// after those days, when it is started, done or dropped, or by Hide from
/// Coming soon ([AppSettings.hiddenReleased]), which hides nothing that is
/// still ahead.
///
/// The rest is for Discover: the seasons to come, or out within the last
/// month, without a status of a show followed and not dropped, and an entry of another status than Want
/// whose release is ahead. What was dropped is in neither. The keys of
/// [AppSettings.notInterested] hide Discover's rows and parts of seasons,
/// never what is set Want.
List<UpcomingItem> ownUpcoming(
  Iterable<Entry> entries, {
  List<ComingPart> comingParts = const [],
  AppSettings settings = AppSettings.defaults,
  Map<String, MovieDates> movieDates = const {},
  required DateTime today,
}) {
  final list = entries.toList();
  final hidden = settings.notInterested;
  return [
      for (final entry in list)
        ..._entryUpcoming(
          entry,
          today,
          dates: movieDates[entry.source],
          settings: settings,
        ).where((item) => item.wanted || !hidden.contains(item.id)),
      for (final item in comingPartItems(list, comingParts, today: today))
        if (item.wanted && !hidden.contains(item.id)) item,
    ]
    ..removeWhere(
      (item) =>
          item.wanted &&
          item.isOut(today) &&
          settings.hiddenReleased.contains(item.id),
    )
    ..sort((a, b) => compareUpcoming(a, b, today: today));
}

/// What of [entry] is on its way: a row for each season of a show or an
/// anime series, else one for the entry itself.
Iterable<UpcomingItem> _entryUpcoming(
  Entry entry,
  DateTime today, {
  required MovieDates? dates,
  required AppSettings settings,
}) sync* {
  final wanted = entry.status == EntryStatus.want;
  UpcomingItem row() => UpcomingItem.entry(
    entry,
    dates: dates,
    releaseDates: settings.releaseDates,
  );
  if (entry.usesSeasons) {
    final seasons = entry.settledSeasons;
    final followed = settings.isFollowed(
      FollowKind.shows,
      entry.id,
      defaultOn: FollowKind.shows.defaultOn,
    );
    var any = false;
    for (final season in seasons) {
      final standing = season.standing(seasons, today);
      final asked = wantsRelease(entry, season);
      final offered =
          season.status == null && entry.status != EntryStatus.dnf && followed;
      final listed = switch (standing) {
        Standing.out =>
          season.released != null &&
              (asked
                  ? staysListed(season.released!, today)
                  : offered && isRecentlyOut(season.released!, today)),
        Standing.ahead => asked || offered,
        // Typed in without a date: only when it is set Want itself.
        Standing.unknown => season.status == EntryStatus.want,
      };
      any = any || standing == Standing.out || listed;
      if (listed) yield UpcomingItem.season(entry, season, today: today);
    }
    if (any || !wanted) return;
    yield row();
    return;
  }
  if (wanted) {
    final released = shownRelease(entry.released, dates, settings.releaseDates);
    if (entry.standingBy(released, today) != Standing.out ||
        (released != null && staysListed(released, today))) {
      yield row();
    }
  } else if (entry.status != EntryStatus.dnf && !entry.isReleasedOn(today)) {
    // By its first release: a movie seen in the cinema is not on its way
    // for its digital date.
    yield row();
  }
}

/// Everything coming for [entries] (seasonal-only ones already left out),
/// nearest first: what the library has ([ownUpcoming], with [comingParts]),
/// the parts of followed series the series check recorded ([parts], sifted
/// by [upcomingPartsToShow]), and the [releases] of followed creators the
/// creator check recorded that are not in the library, each while its date
/// is still ahead and for a month after ([isInDiscover]); one recorded
/// without a date was found to be announced (`Announced`) and stands last.
/// What the owner has since unfollowed is left out ([inactive] are the keys,
/// "authors/stephen-king", of the creators no longer active, who are followed
/// only while ticked). Rows the owner marked Not
/// interested are left out ([AppSettings.notInterested]; a part through its
/// series in [prefs] too). Movies are listed by the date [settings]'
/// Release dates picks from their [movieDates] (by lookup id). The Library
/// tab is [wantedUpcoming] of this, Discover the rest, which is empty with
/// "Check for new releases" off.
List<UpcomingItem> upcomingItems(
  Iterable<Entry> entries, {
  required List<UpcomingPart> parts,
  List<ComingPart> comingParts = const [],
  List<FoundRelease> releases = const [],
  required DisplayPreferences prefs,
  AppSettings settings = AppSettings.defaults,
  Map<String, MovieDates> movieDates = const {},
  Set<String> inactive = const {},
  required DateTime today,
}) {
  final list = entries.toList();
  final own = ownUpcoming(
    list,
    comingParts: comingParts,
    settings: settings,
    movieDates: movieDates,
    today: today,
  );
  if (!settings.upcomingEnabled) return wantedUpcoming(own);
  final items = <UpcomingItem>[];
  final releaseDates = settings.releaseDates;
  // What is off by default (an actor, a creator no longer active) is
  // followed only while it is ticked.
  bool follows(FollowKind kind, String id) => settings.isFollowed(
    kind,
    id,
    defaultOn: kind.defaultOn && !inactive.contains('${kind.key}/$id'),
  );
  final kept = [
    for (final part in parts)
      if (follows(FollowKind.series, _seriesFollowId(part))) part,
  ];
  // A release that is a recorded part of a followed series is that part's
  // row (or nothing, when the owner hid the part); one that is an entry of
  // the library, or another release already listed, is left out.
  final shown = upcomingPartsToShow(kept, library: list, prefs: prefs);
  final followed = [
    for (final part in kept)
      if (SeriesCheck.isFollowed(
        entriesInSeries(list, part.type, part.seriesName),
      ))
        part,
  ];
  // A title named after a followed series (the franchise check's) that a
  // followed creator's release is too is one row with both reasons; of two
  // releases of creators the first is kept, as before.
  final folded = <UpcomingPart, FoundRelease>{};
  final owned = {for (final e in list) ?e.source};
  final listed = <FoundRelease>[];
  final also = <FoundRelease, List<FoundRelease>>{};
  for (final release in releases) {
    if (!follows(release.kind, release.creatorId)) continue;
    if (owned.contains(release.key)) continue;
    final match = release.match;
    if (list.any((e) => sameUpcoming(match, entryUpcoming(e)))) continue;
    final part = followed
        .where(
          (p) =>
              p.source == release.key || sameUpcoming(match, partUpcoming(p)),
        )
        .firstOrNull;
    if (part != null) {
      // The part's own row already says which series it is of.
      if (release.isFranchise) continue;
      final row = shown.where((p) => _samePart(p, part)).firstOrNull;
      if (row != null) folded.putIfAbsent(row, () => release);
      continue;
    }
    final same = listed
        .where(
          (r) =>
              r.key == release.key || sameUpcoming(match, releaseUpcoming(r)),
        )
        .firstOrNull;
    if (same != null) {
      final others = also[same] ?? const <FoundRelease>[];
      if ([
        same,
        ...others,
      ].every((r) => r.isFranchise != release.isFranchise)) {
        also[same] = [...others, release];
      }
      continue;
    }
    listed.add(release);
  }
  for (final part in shown) {
    final release = folded[part];
    final item = UpcomingItem.part(
      part,
      owned: entriesInSeries(list, part.type, part.seriesName),
      release: release,
      dates: movieDates[release?.key ?? part.source],
      releaseDates: releaseDates,
    );
    if (isInDiscover(item.released, today)) items.add(item);
  }
  for (final release in listed) {
    final item = UpcomingItem.release(
      release,
      also: also[release] ?? const [],
      dates: movieDates[release.key],
      releaseDates: releaseDates,
    );
    if (isInDiscover(item.released, today)) items.add(item);
  }
  items.removeWhere((item) => settings.notInterested.contains(item.hiddenBy));
  items
    ..addAll(own)
    ..sort((a, b) => compareUpcoming(a, b, today: today));
  return items;
}

bool _samePart(UpcomingPart a, UpcomingPart b) =>
    a.type == b.type && a.seriesName == b.seriesName && a.partKey == b.partKey;

/// What [sameUpcoming] compares of a title found by a check.
typedef UpcomingTitle = ({
  MediaType type,
  String title,
  Released? released,
  String? creator,
});

UpcomingTitle entryUpcoming(Entry e) =>
    (type: e.type, title: e.title, released: e.released, creator: e.creator);

UpcomingTitle releaseUpcoming(FoundRelease r) => (
  type: r.match.type,
  title: r.match.title,
  released: r.match.released,
  creator: r.match.creator,
);

UpcomingTitle partUpcoming(UpcomingPart p) =>
    (type: p.type, title: p.title, released: p.released, creator: null);

/// Whether [match], found for a followed creator, is the same title as
/// [other], an entry, a recorded part or another release that came by
/// another path (Incredibles 3 as part 3 of the series and as Pixar's new
/// movie; Berserk volume 43 in the library and as Kentaro Miura's new
/// book): the same type and title, "Vol." aside ([volumeTitleKey]), dated
/// within a year of each other when both are dated, and for a book an
/// author in common when both name one.
bool sameUpcoming(LookupMatch match, UpcomingTitle other) {
  if (match.type != other.type) return false;
  if (volumeTitleKey(match.title) != volumeTitleKey(other.title)) {
    return false;
  }
  final a = match.released, b = other.released;
  if (a != null && b != null && (a.year - b.year).abs() > 1) return false;
  final x = match.creator, y = other.creator;
  if (match.type == MediaType.books &&
      x != null &&
      x.isNotEmpty &&
      y != null &&
      y.isNotEmpty &&
      !shareAuthor(x, y)) {
    return false;
  }
  return true;
}

/// [titleKey] without the word "Vol." or "Volume": "Berserk Vol. 43",
/// "Berserk, Volume 43" and "Berserk 43" are one key.
String volumeTitleKey(String title) => titleKey(
  title.replaceAll(RegExp(r'\b(vol(ume)?|v)\b\.?', caseSensitive: false), ' '),
);

/// "A new album by Alice in Chains, whom you follow."; for a credit other
/// than directing or creating, "A new show from a director you follow:
/// Ridley Scott · Executive producer."; for a title named after a followed
/// series, "In the Blade Runner series you follow."
String releaseReason(FoundRelease release) {
  if (release.isFranchise) {
    final name = seriesDisplayName(release.creatorName);
    return 'In the ${name.startsWith('The ') ? name.substring(4) : name} '
        'series you follow.';
  }
  final what = switch (release.match.type) {
    MediaType.movies => 'movie',
    MediaType.shows => 'show',
    MediaType.books => 'book',
    MediaType.games => 'game',
    MediaType.music => 'album',
    MediaType.anime => 'anime',
  };
  final by = switch (release.kind) {
    FollowKind.actors => 'with',
    FollowKind.studios => 'from',
    _ => 'by',
  };
  if (release.match.creditRole case final role?) {
    return 'A new $what from a director you follow: '
        '${release.creatorName} · $role.';
  }
  return 'A new $what $by ${release.creatorName}, whom you follow.';
}

/// The rows of the Library tab: those the owner asked for.
List<UpcomingItem> wantedUpcoming(List<UpcomingItem> items) => [
  for (final item in items)
    if (item.wanted) item,
];

/// What is out first, the newest release before the older; then by the first
/// day the release counts as out (so within a month the exact dates come
/// before the month alone), undated rows last, then by title.
int compareUpcoming(UpcomingItem a, UpcomingItem b, {required DateTime today}) {
  final ra = a.released, rb = b.released;
  final outA = a.isOut(today), outB = b.isOut(today);
  if (outA != outB) return outA ? -1 : 1;
  if (outA) {
    final c = rb!.availableFrom.compareTo(ra!.availableFrom);
    if (c != 0) return c;
  } else if (ra == null || rb == null) {
    if (ra != null) return -1;
    if (rb != null) return 1;
  } else {
    final c = ra.availableFrom.compareTo(rb.availableFrom);
    if (c != 0) return c;
  }
  return compareTitles(a.title, b.title);
}

/// [items] (already sorted) under "Out now" for what is out, their month ("November", "January 2027"
/// when not this year), their year alone for year-only dates ("2027", after
/// that year's months), and "Date not set" last.
List<UpcomingGroup> upcomingGroups(
  List<UpcomingItem> items, {
  required DateTime today,
}) {
  final groups = <UpcomingGroup>[];
  for (final item in items) {
    final name = upcomingGroupName(item.released, today: today);
    if (groups.isNotEmpty && groups.last.name == name) {
      groups.last.items.add(item);
    } else {
      groups.add(UpcomingGroup(name, [item]));
    }
  }
  return groups;
}

String upcomingGroupName(Released? released, {required DateTime today}) {
  if (released == null) return 'Date not set';
  if (released.isReleasedOn(today)) return 'Out now';
  final month = released.month;
  if (month == null) return '${released.year}';
  final name = monthNames[month - 1];
  return released.year == today.year ? name : '$name ${released.year}';
}

/// "Stranger Things is in your library; seasons 1–4 are Done.", "Frieren
/// is in your library; you're watching season 2.": the seasons that give
/// the show its status. A show whose seasons have no
/// status yet just is in the library.
String seasonReason(Entry show, {DateTime? today}) {
  final (:seasons, :status) = Season.settle(
    show.seasons ?? const [],
    show.status,
    today ?? seasonClock(),
  );
  final numbers = [
    for (final s in seasons)
      if (s.status == status) s.season,
  ];
  if (numbers.isEmpty) return '${show.title} is in your library.';
  final seasonsWord = numberedPhrase('season', numbers);
  if (status == EntryStatus.inProgress) {
    return "${show.title} is in your library; you're watching $seasonsWord.";
  }
  final verb = numbers.length == 1 ? 'is' : 'are';
  return '${show.title} is in your library; $seasonsWord $verb ${status.label}.';
}

/// "Part 3 of Dune; parts 1 and 2 are in your library." when the numbers
/// are known, else "Berserk is in your library (15 volumes)."
String partReason(UpcomingPart part, {required List<Entry> owned}) {
  final series = seriesDisplayName(part.seriesName);
  final numbers = [for (final e in owned) ?e.series?.number];
  if (part.number case final number? when numbers.length == owned.length) {
    final verb = numbers.length == 1 ? 'is' : 'are';
    return 'Part $number of $series; '
        '${numberedPhrase('part', numbers)} $verb in your library.';
  }
  final (one, many) = seriesNouns(part.type);
  final noun = owned.length == 1 ? one : many;
  return '$series is in your library (${owned.length} $noun).';
}

/// "part 3", "parts 1 and 2", "parts 1–3", "parts 1, 2 and 4".
String numberedPhrase(String noun, List<int> numbers) {
  if (numbers.length == 1) return '$noun ${numbers.single}';
  final sorted = [...numbers]..sort();
  final consecutive = sorted.last - sorted.first == sorted.length - 1;
  if (consecutive && sorted.length > 2) {
    return '${noun}s ${sorted.first}–${sorted.last}';
  }
  final head = sorted.sublist(0, sorted.length - 1).join(', ');
  return '${noun}s $head and ${sorted.last}';
}

String? _creator(Entry entry) {
  final creator = entry.creator;
  return creator == null || creator.isEmpty ? null : creator;
}
