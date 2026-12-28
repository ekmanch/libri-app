import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../entry/dropped_season_dialog.dart';
import '../entry/entry_details_sheet.dart';
import '../entry/new_entry_screen.dart';
import '../plans/plan_form_screen.dart';
import '../library/home_return_provider.dart';
import '../library/home_type_provider.dart';
import '../library/library_home_screen.dart';
import '../library/open_day.dart';
import '../library/recent_changes.dart';
import '../library_data/link_check_runner.dart';
import '../library_data/links_nudge.dart';
import '../music/artist_photo_sheet.dart';
import '../settings/display_preferences.dart';
import '../../theme/app_theme.dart';
import '../../data/models/just_released.dart';
import '../../data/models/plan.dart';
import '../../data/models/season.dart';
import '../plans/plan_screen.dart';
import '../plans/plan_progress.dart';
import '../plans/plans_screen.dart';
import '../first_run/first_run_flow.dart';
import '../sync/notice_dialog.dart';
import '../sync/sync_scheduler.dart';
import '../sync/sync_state.dart';
import '../sync/token_expiry.dart';
import '../sync/token_expiry_dialog.dart';
import '../upcoming/just_released_state.dart';
import '../upcoming/release_notifications.dart';
import '../upcoming/upcoming_checks.dart';
import '../../data/covers/artist_photo_providers.dart';
import '../../data/images/anime_cover_default.dart';
import '../../data/images/artwork_providers.dart';
import '../../data/images/large_cover_providers.dart';
import '../../data/library_providers.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/operations/operations.dart';
import 'fab_action.dart';
import 'floating_nav_bar.dart';

/// The app frame: one navigator per tab, the floating pill navigation and
/// the round "+" button laid over the content.
///
/// Screens inside a tab keep the pill visible (Library › Movies, text view), so
/// lists add [contentBottomPadding] at the end to scroll clear of it.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    this.libraryHome,
    this.plansHome,
    this.onAddEntry,
    this.onAddPlan,
  });

  /// Override the tab roots, mainly for tests.
  final Widget? libraryHome;
  final Widget? plansHome;

  /// Called with the Library tab's navigator context when "+" is pressed. By
  /// default "+" starts the new-entry flow (Add / edit entry › New entry: pick
  /// a match).
  final void Function(BuildContext context)? onAddEntry;
  final void Function(BuildContext context)? onAddPlan;

  /// Navigation height (60: 48 dp items in a 6 dp padded pill) plus its
  /// 20 px margin and 20 px of air.
  static const contentBottomPadding = 100.0;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  ShellTab _tab = ShellTab.library;
  final _keys = {
    ShellTab.library: GlobalKey<NavigatorState>(),
    ShellTab.plans: GlobalKey<NavigatorState>(),
  };

  late final SyncScheduler _scheduler;
  AppLifecycleListener? _lifecycle;
  LinkCheckRunner? _linkChecks;
  StreamSubscription<ReleaseTap>? _taps;

  /// Whether the Library › Token expires soon dialog is being shown, so a
  /// resume meanwhile adds no second.
  bool _warning = false;

  /// Whether a notice is being shown, so the next one waits for it.
  bool _telling = false;

  /// Whether the move to seasons is being applied, so it is queued once.
  bool _movingShows = false;

  /// Whether the show status recompute is being applied, so it is queued
  /// once.
  bool _refreshingShows = false;

  NavigatorState? get _current => _keys[_tab]!.currentState;

  @override
  void initState() {
    super.initState();
    _scheduler = SyncScheduler(sync: () => ref.read(librarySyncProvider))
      ..start();
    // Covers and photos of entries that are gone get cleaned up once per
    // session, a little after the library loads.
    ref.listenManual(artworkPrunerProvider, (_, _) {});
    ref.listenManual(artistPhotoFetchProvider, (_, _) {});
    ref.listenManual(animeCoverCheckProvider, (_, _) {});
    ref.listenManual(largeCoverFetchProvider, (_, _) {});
    // A photo pick a sync dropped for another device's is said once, with
    // Pick again (Music › Artist photo: your pick wasn't saved).
    ref.listenManual(droppedPhotosProvider, (_, dropped) {
      if (dropped.isEmpty || !mounted) return;
      showDroppedPhotos(
        context,
        dropped,
        margin: const EdgeInsets.fromLTRB(
          20,
          0,
          20,
          AppShell.contentBottomPadding,
        ),
      );
      ref.read(coverStoreProvider).clearDropped();
    }, fireImmediately: true);
    // What a sync could not save, and a file here that could not be read.
    ref.listenManual(noticesProvider, (_, notices) {
      if (notices.isNotEmpty) unawaited(_tell());
    }, fireImmediately: true);
    // The book search ranks by the languages read (DESIGN.md 10c).
    ref.listenManual(readingLanguagesProvider, (_, languages) {
      ref.read(lookupServiceProvider).readingLanguages = languages;
    }, fireImmediately: true);
    // When entries change is recorded from the first change on, for the
    // home's In progress order (Library › Home).
    ref.listenManual(recentChangesProvider, (_, _) {});
    // A plan whose first date has come turns its Started switch on, so the
    // switch always shows the real state (Plans › Edit plan). Plans never stop
    // on their own.
    ref.listenManual(libraryProvider, (_, next) {
      final library = next.value;
      if (library == null) return;
      final repository = ref.read(libraryRepositoryProvider);
      for (final start in dueStarts(library)) {
        repository.apply(start);
      }
      // Shows from before seasons move their date and status into seasons,
      // once, as one change synced like any other.
      if (!_movingShows && library.entries.any(needsSeasonMove)) {
        _movingShows = true;
        repository
            .apply(const MoveShowsToSeasons())
            .whenComplete(() => _movingShows = false);
      }
      // Shows whose status their seasons no longer give (saved under an
      // older rule) get the new one, as one change for all of them, after
      // the move to seasons when that is still running.
      final today = seasonClock();
      if (!_movingShows &&
          !_refreshingShows &&
          library.entries.any((e) => hasStaleShowStatus(e, today))) {
        _refreshingShows = true;
        repository
            .apply(const RefreshShowStatuses())
            .whenComplete(() => _refreshingShows = false);
      }
    }, fireImmediately: true);
    // The token expiry warning (Library › Token expires soon) on the first open
    // of the day, in the last week of the token: when the app starts or comes
    // back to the foreground, and when GitHub first says when the token
    // expires.
    ref.listenManual(
      libraryConnectionProvider.select((c) => c.tokenExpires),
      (_, _) => unawaited(_warnAboutToken()),
      fireImmediately: true,
    );
    // The daily checks (new seasons of the shows being watched, the dates
    // of entries not out yet, the parts still to come of the series being
    // followed), once a day: when the library first loads and when the
    // app comes back to the foreground.
    ref.listenManual(libraryProvider.select((l) => l.hasValue), (_, loaded) {
      if (loaded) unawaited(_runDailyChecks());
    }, fireImmediately: true);
    // Just released (DESIGN.md section 4 and 8): the open is recorded when
    // the library first loads and on each return, and a title started,
    // dropped or added to a plan leaves the list whatever screen did it.
    ref.listenManual(libraryProvider.select((l) => l.hasValue), (_, loaded) {
      if (loaded) unawaited(_recordOpen());
    }, fireImmediately: true);
    ref.listenManual(libraryProvider, (previous, next) {
      final library = next.value;
      if (library == null) return;
      unawaited(
        ref
            .read(justReleasedKeeperProvider)
            .libraryChanged(previous?.value, library),
      );
    });
    // A tap on a release notification, or on one of its buttons.
    ref.listenManual(releaseNotificationsProvider, (_, _) {});
    _taps = ref
        .read(releaseNotificationsProvider)
        .taps
        .listen((tap) => unawaited(_onNotificationTap(tap)));
    ref.listenManual(droppedSeasonsProvider, (_, dropped) {
      if (dropped.isNotEmpty) unawaited(_askAboutDroppedSeasons());
    });
    // The online links, a title at a time while the app is open and nobody
    // uses it (DESIGN.md 10c).
    if (ref.read(linkChecksRunProvider)) {
      _linkChecks = LinkCheckRunner(
        check: () => ref.read(linkCheckerProvider).checkNext(),
        isFree: _linkCheckIsFree,
      )..start();
    }
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) =>
          _linkChecks?.inFront = state == AppLifecycleState.resumed,
      onResume: () {
        ref.read(openDayProvider.notifier).refresh();
        unawaited(_warnAboutToken());
        unawaited(_recordOpen());
        unawaited(_runDailyChecks());
      },
    );
  }

  /// Shows the notices, one after the other.
  Future<void> _tell() async {
    if (_telling) return;
    _telling = true;
    try {
      await WidgetsBinding.instance.endOfFrame;
      while (mounted) {
        final notice = ref.read(noticesProvider).firstOrNull;
        if (notice == null || !mounted) return;
        await showNotice(context, notice);
        if (mounted) ref.read(noticesProvider.notifier).read();
      }
    } finally {
      _telling = false;
    }
  }

  /// Whether a link may be checked now: the library is there, nothing lies
  /// over the home, no other check runs, and the connection is one the
  /// checks may use.
  Future<bool> _linkCheckIsFree() async {
    if (!mounted ||
        !ref.read(libraryProvider).hasValue ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        ref.read(artworkResolverProvider).isBusy ||
        ref.read(upcomingSchedulerProvider).progress.value.running) {
      return false;
    }
    final wifiOnly = ref.read(displayPreferencesProvider).upcomingWifiOnly;
    if (wifiOnly && await ref.read(networkKindProvider).isOnMobileData()) {
      return false;
    }
    return mounted;
  }

  /// Records the open for Just released, then sets up the notifications:
  /// the daily job, and the permission the first time one could come.
  Future<void> _recordOpen() async {
    await ref.read(justReleasedKeeperProvider).opened();
    if (!mounted) return;
    await ref.read(releaseNotificationsProvider).appOpened();
  }

  /// Opens what a release notification was about: the title's details, with
  /// the status set first when a button asked for it, or Home with the
  /// popover down for several titles.
  Future<void> _onNotificationTap(ReleaseTap tap) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    setState(() => _tab = ShellTab.library);
    _keys[ShellTab.library]!.currentState?.popUntil((r) => r.isFirst);
    final id = tap.entryId;
    if (id == null) {
      ref.read(homeTypeProvider.notifier).set(null);
      ref.read(justReleasedOpenRequestProvider.notifier).request();
      return;
    }
    // The library may still be loading when the tap started the app.
    final library = await ref.read(libraryProvider.future);
    final entry = library.entryById(id);
    if (entry == null || !mounted) return;
    if (tap.start) {
      final repository = ref.read(libraryRepositoryProvider);
      await repository.apply(releaseActionOperation(entry, season: tap.season));
      // A later part's season is often In progress already, so the status
      // does not change and nothing else would take the part off the card.
      if (tap.part != null) {
        await repository.applySettings(
          RemoveJustReleased([
            JustReleasedItem.keyOf(id, tap.season, tap.part),
          ], title: releasedTitle(entry, season: tap.season, part: tap.part)),
        );
      }
    }
    if (!mounted) return;
    await showEntryDetailsSheet(context, id);
  }

  /// Runs the checks for new releases that are due (DESIGN.md 10c; the
  /// scheduler decides what today asks about), then asks about the seasons
  /// the lookup dropped, one at a time.
  Future<void> _runDailyChecks() async {
    await ref.read(upcomingChecksProvider).run();
    if (!mounted) return;
    await _askAboutDroppedSeasons();
  }

  /// Seasons TMDB dropped that the user gave a status: ask, one at a time
  /// (Show & seasons › Announced season dropped). One left unanswered is asked
  /// again after the next check.
  Future<void> _askAboutDroppedSeasons() async {
    final dropped = ref.read(droppedSeasonsProvider.notifier).take();
    if (dropped.isEmpty) return;
    final repository = ref.read(libraryRepositoryProvider);
    for (final season in dropped) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final show = ref.read(libraryProvider).value?.entryById(season.entryId);
      if (show == null ||
          !(show.seasons?.any((s) => s.season == season.season) ?? false)) {
        continue;
      }
      final choice = await showDroppedSeasonDialog(
        context,
        show: show,
        season: season.season,
        status: season.status,
      );
      switch (choice) {
        case DroppedSeasonChoice.keep:
          await repository.apply(KeepSeason(show.id, season.season));
        case DroppedSeasonChoice.remove:
          await repository.apply(RemoveSeason(show.id, season.season));
        case null:
          break;
      }
    }
  }

  @override
  void dispose() {
    _taps?.cancel();
    _linkChecks?.dispose();
    _lifecycle?.dispose();
    _scheduler.dispose();
    super.dispose();
  }

  /// Shows Library › Token expires soon when it is due ([tokenWarningDue]) and
  /// records the day, so it comes once a day. Replace token opens the token
  /// step with the repo kept; Later leaves it until the next day.
  Future<void> _warnAboutToken() async {
    if (_warning) return;
    _warning = true;
    try {
      // Not during a build (the first check runs from initState) and not
      // before the first frame: the dialog needs the navigator.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final connection = ref.read(libraryConnectionProvider);
      final now = DateTime.now();
      if (!connection.connected ||
          !tokenWarningDue(
            expires: connection.tokenExpires,
            warnedOn: connection.tokenWarnedOn,
            now: now,
          )) {
        return;
      }
      unawaited(
        ref.read(libraryConnectionProvider.notifier).markTokenWarned(now),
      );
      final choice = await showTokenExpiryDialog(
        context,
        repository: connection.repository,
        expires: connection.tokenExpires!,
        now: now,
      );
      if (choice == TokenExpiryChoice.replace && mounted) {
        await openReplaceTokenScreen(context);
      }
    } finally {
      _warning = false;
    }
  }

  /// The current tab's item returns to its overview one step at a time: a
  /// screen above it is popped (Plans to Plans › Plans overview, Library to the
  /// home); on the Library home, the next tap scrolls to the top and the one
  /// after returns to All (Library › Home, DESIGN.md section 3).
  void _select(ShellTab tab) {
    if (tab == _tab) {
      final navigator = _current;
      if (navigator != null && navigator.canPop()) {
        navigator.popUntil((route) => route.isFirst);
      } else if (tab == ShellTab.library) {
        ref.read(homeReturnProvider.notifier).goHome();
      }
      return;
    }
    setState(() => _tab = tab);
    _scheduler.onTabSwitch();
  }

  /// Android back: pop inside the tab, then return to Library, then leave.
  void _onPop(bool didPop, Object? result) {
    if (didPop) return;
    final navigator = _current;
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    } else if (_tab != ShellTab.library) {
      setState(() => _tab = ShellTab.library);
    } else {
      SystemNavigator.pop();
    }
  }

  /// The active plan card on the home (Library › Home) opens the plan in the
  /// Plans tab, so the pill says where you are and back lands on the overview.
  void _openPlan(Plan plan) {
    setState(() => _tab = ShellTab.plans);
    final plans = _keys[ShellTab.plans]!.currentState!;
    plans.popUntil((route) => route.isFirst);
    openPlanScreen(plans.context, plan.id, tab: ShellTab.plans);
  }

  void _add() {
    final context = _current?.context ?? this.context;
    switch (_tab) {
      case ShellTab.library:
        if (widget.onAddEntry case final onAdd?) {
          onAdd(context);
        } else {
          openNewEntryScreen(context, type: ref.read(homeTypeProvider));
        }
      case ShellTab.plans:
        if (widget.onAddPlan case final onAdd?) {
          onAdd(context);
        } else {
          openNewPlanForm(context);
        }
    }
  }

  Widget _tabNavigator(ShellTab tab, Widget home) {
    return Navigator(
      key: _keys[tab],
      onGenerateRoute: (settings) =>
          MaterialPageRoute(builder: (_) => home, settings: settings),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onPop,
      child: Scaffold(
        body: Stack(
          children: [
            IndexedStack(
              index: _tab.index,
              children: [
                _tabNavigator(
                  ShellTab.library,
                  widget.libraryHome ??
                      LibraryHomeScreen(
                        onOpenEntry: (entry) =>
                            showEntryDetailsSheet(context, entry.id),
                        onOpenPlan: _openPlan,
                        onAddEntry: ({type, title}) => openNewEntryScreen(
                          context,
                          type: type,
                          title: title,
                        ),
                      ),
                ),
                _tabNavigator(
                  ShellTab.plans,
                  widget.plansHome ?? const PlansScreen(),
                ),
              ],
            ),
            if (_tab == ShellTab.library)
              Positioned(
                left: 16,
                right: 16,
                // Where the other messages come up, 16 dp over the pill.
                bottom:
                    AppShell.contentBottomPadding -
                    2 +
                    MediaQuery.paddingOf(context).bottom,
                child: const LinksNudgeToast(),
              ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 20 + MediaQuery.paddingOf(context).bottom,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  FloatingNavBar(selected: _tab, onSelect: _select),
                  Builder(
                    builder: (context) {
                      // A screen inside the tab may claim the button (Plans ›
                      // Plan checklist; All Halloween: add, edit, remove).
                      final fab = ref.watch(fabActionProvider);
                      final claimed = fab != null && fab.tab == _tab;
                      final button = AddButton(
                        label: claimed
                            ? fab.label
                            : _tab == ShellTab.library
                            ? newEntryLabel(ref.watch(homeTypeProvider))
                            : 'New plan',
                        onPressed: claimed ? fab.onPressed : _add,
                      );
                      final seasonal = claimed ? fab.accent : null;
                      if (seasonal == null) return button;
                      // Inside a themed plan the button wears its accent.
                      final theme = Theme.of(context);
                      return Theme(
                        data: buildTheme(
                          brightness: theme.brightness,
                          accent: ref.watch(displayPreferencesProvider).accent,
                          seasonal: seasonal,
                        ),
                        child: button,
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
