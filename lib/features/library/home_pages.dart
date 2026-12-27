import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/entry.dart';
import '../../data/models/entry_status.dart';
import '../../data/models/media_type.dart';
import '../../data/models/plan.dart';
import '../../data/models/season.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/labels.dart';
import '../../widgets/pinned_sliver.dart';
import '../../widgets/section_heading.dart';
import '../../widgets/chips.dart';
import '../entry/series.dart';
import '../music/artist_screen.dart';
import '../music/music_type_body.dart';
import '../plans/plan_progress.dart';
import '../plans/plan_screen.dart';
import '../settings/display_preferences.dart';
import '../settings/entry_view.dart';
import '../shell/app_shell.dart';
import '../upcoming/just_released_state.dart';
import '../shell/floating_nav_bar.dart';
import 'active_plan_card.dart';
import 'coming_soon_screen.dart';
import 'released_actions.dart';
import 'entry_list_body.dart';
import 'entry_list_views.dart';
import 'home_sections.dart';
import 'just_released_card.dart';
import 'larger_cover.dart';
import 'home_type_provider.dart';
import 'library_filter.dart';
import 'library_filter_provider.dart';
import 'library_search.dart';
import 'library_sort.dart';
import 'open_day.dart';
import 'search_results.dart';
import 'recent_changes.dart';
import 'series_groups.dart';
import 'sort_sheet.dart';
import 'view_menu.dart';

/// One page of the library home, kept once built: swiping away and back
/// finds it as it was left, scrolled where it was.
class HomePageKeeper extends StatefulWidget {
  const HomePageKeeper({super.key, required this.child});

  final Widget child;

  @override
  State<HomePageKeeper> createState() => _HomePageKeeperState();
}

class _HomePageKeeperState extends State<HomePageKeeper>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// The Home chip's page: the active plan, then Coming soon, In progress and
/// Recently added (Library › Home), each only when it has something, up to
/// ten rows; the hint when none has (Library › Home: nothing to show). In
/// List with covers every row of the three sections has a small cover on
/// the left (Library › Home), in Text none (Library › Home: text view).
///
/// [top] is the room for the home's header, which lies over the pages and
/// follows this page's scroll ([controller]).
class HomeSectionsPage extends ConsumerWidget {
  const HomeSectionsPage({
    super.key,
    required this.controller,
    required this.top,
    this.onOpenEntry,
    this.onOpenPlan,
    this.onAddEntry,
  });

  final ScrollController controller;
  final Widget top;
  final void Function(Entry entry)? onOpenEntry;
  final void Function(Plan plan)? onOpenPlan;
  final void Function({MediaType? type, String? title})? onAddEntry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider).value;
    if (library == null) return const SizedBox.shrink();
    final covers =
        ref.watch(displayPreferencesProvider.select((p) => p.homeView)) ==
        EntryView.listWithPhotos;
    final plan = activePlan(library);
    final visible = LibraryFilter.none.apply(library.entries);
    final q = ref.watch(pageQueryProvider(null));
    final picked = ref.watch(pageTagsProvider(null));
    if (q.isNotEmpty || picked.tags.isNotEmpty) {
      // Searched, or narrowed to a tag picked from a search: the plan and
      // the sections give way to the results.
      final search = ListSearch.of(
        ref,
        library: library,
        visible: visible,
        type: null,
        q: q,
        picked: picked,
        onAddEntry: onAddEntry,
      );
      return HomeSearchResults(
        controller: controller,
        top: top,
        results: sortEntries(search.apply(visible), LibrarySort.titleAz),
        search: search,
        covers: covers,
        onOpenEntry: onOpenEntry,
      );
    }
    ref.watch(openDayProvider);
    final sections = homeSections(
      visible,
      today: seasonClock(),
      changes: ref.watch(recentChangesProvider),
      movieDates: ref.watch(movieDatesProvider).value ?? const {},
      settings: ref.watch(appSettingsProvider).value ?? AppSettings.defaults,
      comingParts: ref.watch(comingPartsProvider).value ?? const [],
    );
    final rows = <Widget>[];
    for (final section in sections) {
      final seeAll = switch (section.kind) {
        // "See all" on Coming soon: the Coming soon screen on the tab last
        // picked, Library at first (Library › Coming soon: Library tab).
        HomeSectionKind.comingSoon => (
          'See all',
          () => openComingSoon(context),
        ),
        // "See all N" on In progress: the filter result with just that
        // status, across every type (Library › In progress, all types (See
        // all)).
        HomeSectionKind.inProgress => (
          'See all ${section.total}',
          () => ref
              .read(libraryFilterProvider.notifier)
              .set(const LibraryFilter(statuses: {EntryStatus.inProgress})),
        ),
        HomeSectionKind.recentlyAdded => null,
      };
      rows.add(
        SectionHeading(
          section.kind.title,
          action: seeAll?.$1,
          onAction: seeAll?.$2,
          // The same height as the heading with the See all button (its
          // 48 px, centered), so the three headings line up with their rows
          // alike (the mockup's 44 px heading rows).
          padding: seeAll != null
              ? const EdgeInsets.only(top: 10)
              : const EdgeInsets.fromLTRB(0, 26, 0, 16),
        ),
      );
      for (final row in section.rows) {
        rows.add(
          HomeRow(
            row,
            key: ValueKey('home-${section.kind.name}-${row.id}'),
            leading: covers
                ? HomeRow.cover(row.entry!, width: HomeRow.homeCoverWidth)
                : null,
            padding: covers ? HomeRow.homeCoverPadding : EdgeInsets.zero,
            onTap: () => onOpenEntry?.call(row.entry!),
            // A title that is out has its actions; any other its cover.
            onLongPress: switch (row.upcoming) {
              final item? when row.isOut => () => unawaited(
                showReleasedActions(context, ref, item, today: seasonClock()),
              ),
              _ => () => showLargerCover(context, row.entry!),
            },
          ),
        );
      }
    }

    return CustomScrollView(
      controller: controller,
      slivers: [
        top,
        if (plan != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: ActivePlanCard(
                plan: plan,
                onTap: () => onOpenPlan != null
                    ? onOpenPlan!(plan)
                    : openPlanScreen(context, plan.id, tab: ShellTab.library),
              ),
            ),
          ),
        // What came out since Libri was last opened (Library › Home: just
        // released): below the active plan, above Coming soon.
        if (visible.isNotEmpty &&
            ref.watch(justReleasedRowsProvider).isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: JustReleasedCard(onOpenEntry: onOpenEntry),
            ),
          ),
        if (visible.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: AppIcons.library,
              title: 'Your library is empty',
              body: 'Entries you add will show up here.',
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              20,
              4,
              20,
              AppShell.contentBottomPadding,
            ),
            sliver: SliverList.list(
              children: rows.isEmpty ? const [HomeNothingToShow()] : rows,
            ),
          ),
      ],
    );
  }
}

/// A type chip's page: status segments, count, sort, view and the list in
/// the remembered view, all in one scroll; the count row pins at the top
/// once the rest has scrolled away (Library › Movies, text view; Movies,
/// list with covers; Movies, grid with covers). Music gets its artist, album
/// and song tabs instead (Library › Music: artists, text view). The status
/// segment is the type's own ([homeStatusProvider]).
///
/// [top] is the room for the home's header, which lies over the pages and
/// follows this page's scroll ([controller]).
class HomeTypePage extends ConsumerWidget {
  const HomeTypePage({
    super.key,
    required this.type,
    required this.controller,
    required this.top,
    this.onOpenEntry,
    this.onAddEntry,
  });

  final MediaType type;
  final ScrollController controller;
  final Widget top;
  final void Function(Entry entry)? onOpenEntry;
  final void Function({MediaType? type, String? title})? onAddEntry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider).value;
    if (library == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final visible = LibraryFilter.none.apply(library.entriesOfType(type));
    if (visible.isEmpty) {
      return CustomScrollView(
        controller: controller,
        slivers: [
          top,
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: AppIcons.library,
              title: 'No ${type.label.toLowerCase()} yet',
              body: type == MediaType.music
                  ? 'Albums and songs you add will show up here.'
                  : '${type.label} you add will show up here.',
              actionLabel: 'Add ${type.singular.toLowerCase()}',
              onAction: () => onAddEntry?.call(type: type),
            ),
          ),
        ],
      );
    }
    final q = ref.watch(pageQueryProvider(type));
    // The filter that narrows this type's list in place: a filter that
    // names one type is shown here, never as a results screen.
    final filter = ref.watch(libraryFilterProvider);
    final narrowing = filter.typeView?.type == type ? filter : null;
    final picked = ref.watch(pageTagsProvider(type));
    // What the filter leaves of the list before its tags, which the Tags
    // row counts over.
    final untagged = narrowing == null
        ? visible
        : narrowing
              .copyWith(tags: const {}, tagCategories: const {})
              .apply(library.entriesOfType(type));
    final search = q.isEmpty && picked.tags.isEmpty
        ? null
        : ListSearch.of(
            ref,
            library: library,
            visible: LibraryFilter.none.apply(library.entries),
            type: type,
            q: q,
            picked: picked,
            pool: untagged,
            onAddEntry: onAddEntry,
          );
    if (type == MediaType.music) {
      return MusicTypeBody(
        entries: visible,
        narrowed: narrowing == null ? null : untagged,
        narrowing: narrowing,
        search: search,
        controller: controller,
        leadingSlivers: [top],
        onOpenEntry: (entry) => onOpenEntry?.call(entry),
        onOpenArtist: (artist) =>
            openArtistScreen(context, artist, onOpenEntry: onOpenEntry),
      );
    }
    final prefs = ref.watch(displayPreferencesProvider);
    final status = ref.watch(homeStatusProvider.select((s) => s[type]));
    bool ofStatus(Entry e) => status == null || e.status == status;
    final total = visible.where(ofStatus).length;
    final inList = untagged.where(ofStatus);
    final shown = sortEntries(
      search == null ? inList : search.apply(inList),
      prefs.sortFor(type),
    );
    final view = prefs.viewFor(type);

    final segments = SliverToBoxAdapter(
      child: Padding(
        // The chips' 48 dp row holds their touch area: 8 dp above a 32 dp
        // chip, so 4 here gives the mockup's 12.
        padding: const EdgeInsets.only(top: 4),
        child: StatusChips(
          selected: status,
          type: type,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          onChanged: (status) {
            ref.read(homeStatusProvider.notifier).set(type, status);
            // A filter's several statuses give way to the chip picked, so
            // the chips say what the list shows.
            if (narrowing != null && narrowing.statuses.isNotEmpty) {
              ref
                  .read(libraryFilterProvider.notifier)
                  .narrow(narrowing.copyWith(statuses: const {}));
            }
          },
        ),
      ),
    );
    final countExtent = countRowExtent(
      MediaQuery.textScalerOf(context),
      top: 0,
    );
    final count = PinnedSliver(
      height: countExtent,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 10, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                // Searched or narrowed by a filter: "2 of 120 movies".
                search == null && narrowing == null
                    ? countLabel(type, total)
                    : '${shown.length} of ${countLabel(type, total)}',
                style: theme.textTheme.bodySmall!.copyWith(fontSize: 14),
              ),
            ),
            SortButton(
              current: prefs.sortFor(type),
              options: LibrarySort.general,
              onChanged: (sort) => ref
                  .read(displayPreferencesProvider.notifier)
                  .setSort(type, sort),
            ),
            ViewMenuButton(
              current: view,
              onChanged: (v) => ref
                  .read(displayPreferencesProvider.notifier)
                  .setView(type, v),
            ),
          ],
        ),
      ),
    );

    final tagRow = search == null || search.tags.isEmpty
        ? null
        : SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: SearchTagRow(tags: search.tags, onTap: search.onPickTag),
            ),
          );
    if (search != null && q.isNotEmpty && shown.isEmpty) {
      // Library › Search: nothing here, results in another type; Search:
      // no results anywhere.
      return CustomScrollView(
        controller: controller,
        slivers: [
          top,
          segments,
          count,
          ?tagRow,
          SliverToBoxAdapter(
            child: SearchEmpty(
              title: noMatchTitle(countNoun(type, 2), search.what),
              search: search,
            ),
          ),
          const SliverPadding(
            padding: EdgeInsets.only(bottom: AppShell.contentBottomPadding),
          ),
        ],
      );
    }
    if (shown.isEmpty && narrowing != null) {
      // The filter leaves nothing of this list (Library › Empty states);
      // its tags stay in the row, to be lifted.
      return CustomScrollView(
        controller: controller,
        slivers: [
          top,
          segments,
          count,
          ?tagRow,
          SliverFillRemaining(
            hasScrollBody: false,
            child: FilterEmpty(
              filter: narrowing.statuses.isEmpty
                  ? narrowing.copyWith(statuses: {?status})
                  : narrowing,
            ),
          ),
        ],
      );
    }
    if (shown.isEmpty) {
      return CustomScrollView(
        controller: controller,
        slivers: [
          top,
          segments,
          count,
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 40, 20, 0),
              child: Text(
                'Nothing marked ${status!.lowerLabelFor(type)} yet.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: LibraryColors.of(context).muted,
                ),
              ),
            ),
          ),
        ],
      );
    }
    return EntryListBody(
      entries: shown,
      sort: prefs.sortFor(type),
      view: view,
      color: LibraryColors.of(context).forType(type),
      controller: controller,
      leadingSlivers: [top, segments, count, ?tagRow],
      pinnedExtent: countExtent,
      // Searched: every match is a row of its own, a series' parts too.
      groupSeries: search == null && groupsSeriesFor(status),
      flat: search != null,
      trailingSlivers: [
        if (search != null && search.others.isNotEmpty)
          SliverToBoxAdapter(
            child: OtherTypesSection(
              others: search.others,
              onTap: search.onOpenType,
            ),
          ),
      ],
      onTap: (entry) => onOpenEntry?.call(entry),
      onTapSeries: (group) => openSeriesPage(context, group.parts.first.id),
    );
  }
}
