import 'package:material_ui/material_ui.dart';

import '../../data/lookup/movie_dates.dart';
import '../../data/lookup/season_parts.dart';
import '../../data/lookup/series_check.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/day.dart';
import '../../data/models/entry.dart';
import '../../data/models/entry_status.dart';
import '../../data/models/media_type.dart';
import '../../data/models/season.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cover_image.dart';
import '../../widgets/entry_row.dart';
import '../../widgets/labels.dart';
import '../../widgets/row_ink_well.dart';
import '../entry/series.dart';
import '../plans/plan_dates.dart';
import '../settings/display_preferences.dart';
import 'library_sort.dart';
import 'upcoming.dart';

/// The three sections of the library home on All (Library › Home), each
/// shown only when it has something, up to [HomeSection.limit] rows each.
enum HomeSectionKind {
  /// What the owner wants that came out in the last thirty days, newest
  /// first, then what is not out, nearest first, what has no date last
  /// (`ownUpcoming`).
  comingSoon('Coming soon'),

  /// Entries In progress, the most recently changed first.
  inProgress('In progress'),

  /// Entries added in the last [HomeSection.recentDays] days, newest first.
  recentlyAdded('Recently added');

  const HomeSectionKind(this.title);

  final String title;
}

/// One row of a home section: the entry, the detail after its type
/// ("Stephen King", "Season 2", "2024"), and what stands on the right ("Nov
/// 10", "Today"), [emphasized] in the text color rather than the muted one
/// (every date is; only Coming soon's "Date not set" stays muted).
/// Library › Coming soon: All tab puts an [action] under it
/// ("Want" in the accent when [actionEmphasized], else "Add" muted), and
/// rows there for a part not in the library have no entry ([HomeRowData.text]).
@immutable
class HomeRowData {
  HomeRowData(
    Entry this.entry, {
    String? id,
    this.kind,
    this.detail,
    this.right = '',
    this.emphasized = false,
    this.isOut = false,
    this.action,
    this.actionEmphasized = false,
    this.upcoming,
  }) : id = id ?? entry.id,
       title = entry.title,
       type = entry.type;

  const HomeRowData.text({
    required this.id,
    required this.title,
    required this.type,
    this.kind,
    this.detail,
    this.right = '',
    this.emphasized = false,
    this.isOut = false,
    this.action,
    this.actionEmphasized = false,
  }) : entry = null,
       upcoming = null;

  /// The entry the row stands for; null for a part not in the library.
  final Entry? entry;

  /// What tells the row apart in its section.
  final String id;
  final String title;
  final MediaType type;

  /// What the row calls itself where the type's word will not do: "Album"
  /// or "Song" for music among search results. The type's word when null.
  final String? kind;
  final String? detail;
  final String right;
  final bool emphasized;

  /// Whether [right] says the title is out already, in the success color.
  final bool isOut;
  final String? action;
  final bool actionEmphasized;

  /// The Coming soon row this is, on the home: a long press on one that is
  /// out opens its actions.
  final UpcomingItem? upcoming;

  /// "Book · Stephen King", or just "Book".
  String get subtitle =>
      [kind ?? type.singular, ?detail].where((s) => s.isNotEmpty).join(' · ');
}

/// A home section with its rows, at most [limit] of [total].
@immutable
class HomeSection {
  const HomeSection(this.kind, this.rows, {required this.total});

  final HomeSectionKind kind;
  final List<HomeRowData> rows;

  /// How many entries belong to the section before the cap, for "See all 7".
  final int total;

  /// Rows per section on the home.
  static const limit = 10;

  /// How far back Recently added looks.
  static const recentDays = 30;
}

/// The home's sections for [entries] (seasonal-only ones already left out by
/// the filter), skipping the empty ones. [changes] says when an entry last
/// changed on this phone ([RecentChanges]); an entry without a record counts
/// from the day it was added. [movieDates] (by lookup id) and the Release
/// dates of [settings] pick the date a movie is listed by; the settings
/// also hold what is hidden from Coming soon.
List<HomeSection> homeSections(
  Iterable<Entry> entries, {
  required DateTime today,
  Map<String, DateTime> changes = const {},
  Map<String, MovieDates> movieDates = const {},
  AppSettings settings = AppSettings.defaults,
  List<ComingPart> comingParts = const [],
}) {
  final list = entries.toList();
  final sections = [
    _comingSoon(
      list,
      today,
      movieDates: movieDates,
      settings: settings,
      comingParts: comingParts,
    ),
    _inProgress(list, changes),
    _recentlyAdded(list, today),
  ];
  return [
    for (final section in sections)
      if (section.rows.isNotEmpty) section,
  ];
}

/// Whether [season] of [entry], still to come, is one the owner asked for:
/// it is Want, or not set in a show that is (owner's decision, 2026-10-29:
/// the home shows only what is set Want). A season with a status of its own
/// goes by that, whatever the show's; a show Done or In progress whose
/// announced season is not set stays out.
bool wantsRelease(Entry entry, Season season) =>
    (season.status ?? entry.status) == EntryStatus.want;

/// The parts the daily series check recorded ([SeriesCheck]) that are worth
/// listing: of a series still followed (a part of it in [library] Done or
/// In progress), not in the library by now (matched to the library's
/// entries as the Series section matches them), not hidden by the owner in
/// Choose what to show ([prefs]), and not an extra of the automatic rules
/// the owner has not shown. The home does not list them (only entries set
/// Want, [wantsRelease]); Library › Coming soon: Discover tab does
/// (`upcomingItems` in `upcoming.dart`).
List<UpcomingPart> upcomingPartsToShow(
  List<UpcomingPart> parts, {
  required Iterable<Entry> library,
  required DisplayPreferences prefs,
}) {
  final entries = library.toList();
  final shown = <UpcomingPart>[];
  final seen = <String>{};
  for (final part in parts) {
    final owned = entriesInSeries(entries, part.type, part.seriesName);
    if (!SeriesCheck.isFollowed(owned)) continue;
    final key = '${part.type.name}/${part.seriesName}/${part.partKey}';
    if (!seen.add(key)) continue;
    final choices = seriesPartChoices(
      prefs,
      seriesKey(part.type, part.seriesName),
    );
    if (choices.hidden.contains(part.partKey) ||
        (part.extra && !choices.shown.contains(part.partKey))) {
      continue;
    }
    final rows = seriesRows(
      current: owned.first,
      library: entries,
      parts: (
        name: part.seriesName,
        parts: [
          (
            number: part.number,
            title: part.title,
            year: part.released?.year,
            released: part.released,
            source: part.source,
            creator: null,
            cover: part.cover,
            extra: part.extra,
          ),
        ],
      ),
    );
    final row = rows.where((r) => r.partKey == part.partKey).firstOrNull;
    if (row == null || row.owned) continue;
    shown.add(part);
  }
  return shown;
}

/// The first rows of Library › Coming soon: Library tab, in its order.
HomeSection _comingSoon(
  List<Entry> entries,
  DateTime today, {
  required Map<String, MovieDates> movieDates,
  required AppSettings settings,
  List<ComingPart> comingParts = const [],
}) {
  final items = wantedUpcoming(
    ownUpcoming(
      entries,
      comingParts: comingParts,
      settings: settings,
      movieDates: movieDates,
      today: today,
    ),
  );
  return HomeSection(HomeSectionKind.comingSoon, [
    for (final item in items.take(HomeSection.limit))
      HomeRowData(
        item.entry!,
        id: item.id,
        detail: item.detail,
        right: item.rightLabel(today),
        emphasized: item.emphasized,
        isOut: item.isOut(today),
        upcoming: item,
      ),
  ], total: items.length);
}

HomeSection _inProgress(List<Entry> entries, Map<String, DateTime> changes) {
  final going = [
    for (final entry in entries)
      if (entry.status == EntryStatus.inProgress) entry,
  ];
  // Newest added first breaks ties and orders entries never changed here;
  // same-day pairs keep the later in the library first, as that sort does.
  final byAdded = sortEntries(going, LibrarySort.newestAdded);
  final position = {for (final (i, entry) in byAdded.indexed) entry.id: i};
  DateTime changed(Entry e) => changes[e.id] ?? dateOnly(e.added);
  byAdded.sort((a, b) {
    final c = changed(b).compareTo(changed(a));
    return c != 0 ? c : position[a.id]!.compareTo(position[b.id]!);
  });
  return HomeSection(HomeSectionKind.inProgress, [
    for (final entry in byAdded.take(HomeSection.limit))
      HomeRowData(entry, detail: inProgressDetail(entry)),
  ], total: byAdded.length);
}

HomeSection _recentlyAdded(List<Entry> entries, DateTime today) {
  final recent = sortEntries(
    entries.where((e) => daysBetween(e.added, today) <= HomeSection.recentDays),
    LibrarySort.newestAdded,
  );
  return HomeSection(HomeSectionKind.recentlyAdded, [
    for (final entry in recent.take(HomeSection.limit))
      HomeRowData(
        entry,
        detail: recentlyAddedDetail(entry, today: today),
        right: addedLabel(entry.added, today: today),
        emphasized: true,
      ),
  ], total: recent.length);
}

String? _creator(Entry entry) {
  final creator = entry.creator;
  return creator == null || creator.isEmpty ? null : creator;
}

/// The In progress detail: the season being watched ("Season 2"), else the
/// creator, else the year.
String? inProgressDetail(Entry entry) {
  if (entry.usesSeasons) {
    final seasons = entry.seasons ?? const <Season>[];
    Season? current;
    for (final season in seasons) {
      if (season.status == EntryStatus.inProgress) {
        current = season;
        break;
      }
    }
    if (current != null) return 'Season ${current.season}';
  }
  return _creator(entry) ?? entry.year?.toString();
}

/// The Recently added detail: the creator and the year ("Frank Herbert ·
/// 1969"), a show's years ("2025–2026"), or the year alone.
String? recentlyAddedDetail(Entry entry, {DateTime? today}) {
  final years = entry.usesSeasons
      ? showYears(entry, today: today)
      : entry.year?.toString();
  final detail = [?_creator(entry), ?years].join(' · ');
  return detail.isEmpty ? null : detail;
}

/// "Today", "Yesterday", "3 days ago" up to six days, then the date ("Oct
/// 20", with the year when it is not this year).
String addedLabel(DateTime added, {required DateTime today}) {
  final days = daysBetween(added, today);
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  final date = formatMonthDay(added);
  return added.year == today.year ? date : '$date, ${added.year}';
}

/// One row of a home section (Library › Home): the title, a dot in the
/// type's color before "Type · detail", and the date or when on the right,
/// with the row's action under it when it has one (Library › Coming soon:
/// Discover tab). No chevron.
class HomeRow extends StatelessWidget {
  const HomeRow(
    this.row, {
    super.key,
    this.onTap,
    this.onLongPress,
    this.minHeight = 56,
    this.leading,
    this.padding = EdgeInsets.zero,
  });

  final HomeRowData row;
  final VoidCallback? onTap;

  /// A long press: the entry's cover, larger (Library › Cover, larger).
  final VoidCallback? onLongPress;

  /// 56 on the home, 60 on the Coming soon screen, as the mockup draws them.
  final double minHeight;

  /// A small cover before the text (Library › Home; Library › Coming soon:
  /// list with covers), such as [HomeRow.cover].
  final Widget? leading;

  /// Room around the row's content: 8 above and below a cover on the home,
  /// 10 on the Coming soon screen.
  final EdgeInsets padding;

  /// The cover's width on the home in List with covers, as the mockup draws
  /// it (40 × 60 for a poster, square for an album).
  static const homeCoverWidth = 40.0;

  /// Room above and below a cover on the home.
  static const homeCoverPadding = EdgeInsets.symmetric(vertical: 8);

  /// [entry]'s cover, [width] wide, for [leading]: fetched and cached when
  /// the row comes on screen; without art, the placeholder with no text,
  /// since the title is right next to it.
  static Widget cover(Entry entry, {required double width}) =>
      CoverImage(entry: entry, width: width);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final subtitleStyle = theme.textTheme.bodySmall!.copyWith(fontSize: 13.5);
    return RowInkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: BoxConstraints(minHeight: minHeight),
        padding: padding,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.divider)),
        ),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    row.title,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.forType(row.type),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          row.subtitle,
                          style: subtitleStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (row.right.isNotEmpty || row.action != null) ...[
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (row.right.isNotEmpty)
                    Text(
                      row.right,
                      style: subtitleStyle.copyWith(
                        fontWeight: FontWeight.w600,
                        color: row.isOut
                            ? colors.success
                            : row.emphasized
                            ? theme.textTheme.bodyMedium!.color
                            : null,
                      ),
                    ),
                  if (row.action case final action?) ...[
                    if (row.right.isNotEmpty) const SizedBox(height: 3),
                    Text(
                      action,
                      style: subtitleStyle.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: row.actionEmphasized
                            ? AccentColors.of(context).link
                            : null,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What the home says when none of its sections has anything (Library ›
/// Home: nothing to show).
class HomeNothingToShow extends StatelessWidget {
  const HomeNothingToShow({super.key});

  static const text =
      'Nothing coming up, in progress or new.\nPick a type above to browse.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall!.copyWith(fontSize: 15, height: 1.45),
      ),
    );
  }
}
