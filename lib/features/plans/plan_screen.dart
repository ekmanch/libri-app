import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/models/entry.dart';
import '../../data/models/library.dart';
import '../../data/models/media_type.dart';
import '../../data/models/entry_kind.dart';
import '../../data/models/plan.dart';
import '../../data/models/plan_item.dart';
import '../../data/models/season.dart';
import '../../data/operations/operations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/entry_row.dart';
import '../../widgets/labels.dart';
import '../../widgets/lifted_card.dart';
import '../../widgets/row_ink_well.dart';
import '../../widgets/section_heading.dart';
import '../../widgets/fitted_title.dart';
import '../../widgets/touch_target.dart';
import '../../widgets/segmented_control.dart';
import '../entry/add_to_plan_sheet.dart';
import '../entry/delete_entry_dialog.dart';
import '../entry/entry_details_sheet.dart';
import '../entry/entry_form_screen.dart';
import '../entry/new_entry_screen.dart';
import '../entry/status_sheet.dart';
import '../settings/display_preferences.dart';
import '../shell/app_shell.dart';
import '../shell/fab_action.dart';
import '../shell/floating_nav_bar.dart';
import 'plan_actions_sheet.dart';
import 'plan_builders.dart';
import 'plan_dates.dart';
import 'plan_dialogs.dart';
import 'plan_done.dart';
import 'plan_entry_sheet.dart';
import 'plan_finish.dart';
import 'plan_form_screen.dart';
import 'plan_item_actions.dart';
import 'plan_progress.dart';
import 'plan_season.dart';
import 'plan_timeline.dart';
import 'seasonal_art.dart';
import 'seasonal_art_data.dart';
import '../../widgets/check_box_mark.dart';
import '../../widgets/type_kicker.dart';

/// Opens a plan inside the current tab, so the floating navigation stays.
Future<void> openPlanScreen(
  BuildContext context,
  String planId, {
  required ShellTab tab,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PlanScreen(planId: planId, tab: tab),
    ),
  );
}

enum PlanTab { thisPlan, pool }

/// One plan: the checklist grouped by type (Plans › Plan checklist) or the
/// timeline (Plans › Plan with timing on), and with linked tags a second tab
/// with everything that has them (Plans › All Halloween: add, edit, remove).
/// The header has the year chip, the plan menu (Plans › Plan menu), progress
/// and the tabs. With the seasonal theme on, the strip, icon, marker and accent
/// of Plans › Halloween touches or Christmas touches apply, only inside
/// this screen.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key, required this.planId, required this.tab});

  final String planId;

  /// The shell tab this screen lives in, for the "+" button.
  final ShellTab tab;

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  late String _planId = widget.planId;
  PlanTab _tab = PlanTab.thisPlan;
  late final FabActionNotifier _fab;
  final _menuKey = GlobalKey();

  /// On the scaffold inside the plan's theme, so the sheets opened from a row
  /// keep the seasonal accent.
  final _bodyKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _fab = ref.read(fabActionProvider.notifier);
  }

  @override
  void dispose() {
    final fab = _fab;
    WidgetsBinding.instance.addPostFrameCallback((_) => fab.clear(this));
    super.dispose();
  }

  /// Tells the shell what "+" does here: open the pool from the checklist,
  /// make a new entry with the plan's tags from the pool.
  void _publishFab(Plan plan) {
    final FabAction? action;
    final accent = seasonOf(plan)?.accent;
    if (plan.tags.isEmpty) {
      action = null;
    } else if (_tab == PlanTab.thisPlan) {
      action = FabAction(
        owner: this,
        tab: widget.tab,
        label: 'Add from All ${plan.name}',
        accent: accent,
        onPressed: () => setState(() => _tab = PlanTab.pool),
      );
    } else {
      action = FabAction(
        owner: this,
        tab: widget.tab,
        label: 'New ${plan.name} entry',
        accent: accent,
        onPressed: () => openNewEntryScreen(context, tags: plan.tags),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = ref.read(fabActionProvider);
      if (action == null) {
        _fab.clear(this);
      } else if (current?.owner != this ||
          current?.label != action.label ||
          current?.accent != action.accent) {
        _fab.set(action);
      }
    });
  }

  Future<void> _toggleDone(Plan plan, PlanItem item, Entry entry) =>
      togglePlanItemDone(ref, plan: plan, item: item, entry: entry);

  /// The ✓ or + at the end of a row in "All Christmas": out of the plan at
  /// once with an Undo toast, or in.
  Future<void> _togglePoolEntry(Plan plan, Entry entry) {
    final repository = ref.read(libraryRepositoryProvider);
    return plan.itemFor(entry.id) == null
        ? addToPlan(repository, plan: plan, entry: entry)
        : removeFromPlanWithUndo(
            ScaffoldMessenger.of(context),
            repository,
            planId: plan.id,
            entry: entry,
          );
  }

  /// A long press on a row: the actions sheet, then what was picked there.
  Future<void> _openActions(String planId, String entryId) async {
    final action = await showPlanEntryActions(
      _bodyKey.currentContext!,
      planId: planId,
      entryId: entryId,
      allTab: _tab == PlanTab.pool,
    );
    if (action == null) return;
    final repository = ref.read(libraryRepositoryProvider);
    final library = await repository.load();
    // As they are now: the sheet's switch may have changed the item.
    final plan = library.planById(planId);
    final entry = library.entryById(entryId);
    final item = plan?.itemFor(entryId);
    final context = _bodyKey.currentContext;
    if (plan == null || entry == null || context == null) return;
    if (!mounted || !context.mounted) return;
    switch (action) {
      case PlanEntryAction.toggleDone:
        if (item != null) await _toggleDone(plan, item, entry);
      case PlanEntryAction.note:
        if (item == null) return;
        await editPlanNote(
          context,
          repository,
          planId: planId,
          item: item,
          entry: entry,
        );
      case PlanEntryAction.dates:
        if (item == null) return;
        await pickPlanItemWhen(context, repository, planId: planId, item: item);
      case PlanEntryAction.move:
        final to = await showMoveToPlanSheet(
          context,
          entry: entry,
          plans: moveTargets(library, plan, entryId),
        );
        if (to == null || !mounted) return;
        await movePlanItem(ref, fromId: planId, toId: to, entryId: entryId);
      case PlanEntryAction.remove:
        await removeFromPlanWithUndo(
          ScaffoldMessenger.of(context),
          repository,
          planId: planId,
          entry: entry,
        );
      case PlanEntryAction.add:
        await addToPlan(repository, plan: plan, entry: entry);
      case PlanEntryAction.addAsRepeat:
        await addToPlan(repository, plan: plan, entry: entry, asRepeat: true);
      case PlanEntryAction.openDetails:
        await (item == null
            ? showEntryDetailsSheet(context, entryId)
            : showPlanEntrySheet(context, planId: planId, entryId: entryId));
      case PlanEntryAction.edit:
        await openEditEntryForm(context, entry);
      case PlanEntryAction.status:
        final status = await showStatusSheet(context, entry);
        if (status != null && status != entry.status) {
          await repository.apply(SetStatus(entryId, status));
        }
      case PlanEntryAction.rate:
        await pickEntryRating(context, repository, entry: entry);
      case PlanEntryAction.addToOtherPlan:
        await showAddToPlanSheet(context, entryId);
      case PlanEntryAction.removeTags:
        await repository.apply(
          UpdateEntry(
            entry.copyWith(
              tags: entry.tags.where((t) => !plan.tags.contains(t)).toList(),
            ),
          ),
        );
      case PlanEntryAction.delete:
        await confirmDeleteEntry(
          context,
          ref,
          entry: entry,
          plans: library.plans
              .where((p) => p.itemFor(entryId) != null)
              .toList(),
        );
    }
  }

  Future<void> _openMenu(Plan plan) async {
    final action = await showPlanMenu(
      context,
      _menuKey.currentContext!,
      plan: plan,
    );
    if (action == null || !mounted) return;
    switch (action) {
      case PlanMenuAction.edit:
        final outcome = await openEditPlanForm(context, plan);
        if (outcome == PlanFormOutcome.deleted && mounted) {
          Navigator.pop(context);
        }
      case PlanMenuAction.finish:
        await _toggleFinished(plan);
      case PlanMenuAction.copy:
        await _copyToNewYear(plan);
      case PlanMenuAction.delete:
        final ok = await confirmDeletePlan(context, plan);
        if (!ok || !mounted) return;
        await ref.read(libraryRepositoryProvider).apply(DeletePlan(plan.id));
        if (mounted) Navigator.pop(context);
    }
  }

  /// Finish plan or Reopen plan, from the menu and from the card over the
  /// checklist: at once, a finish with an Undo toast.
  Future<void> _toggleFinished(Plan plan) => toggleFinished(
    ScaffoldMessenger.of(context),
    ref.read(libraryRepositoryProvider),
    plan,
  );

  Future<void> _copyToNewYear(Plan plan) async {
    final id = await openNewPlanForm(context, copyFrom: plan);
    if (id != null && mounted) setState(() => _planId = id);
  }

  Future<void> _pickYear(
    Plan plan,
    Library library,
    BuildContext anchor,
  ) async {
    // The anchor sits inside the plan's theme, so a seasonal accent applies.
    final theme = Theme.of(anchor);
    final colors = LibraryColors.of(anchor);
    final button = anchor.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final origin = button.localToGlobal(Offset.zero, ancestor: overlay);
    final years = planYears(library, plan);
    final picked = await showMenu<String>(
      context: context,
      useRootNavigator: true,
      position: RelativeRect.fromLTRB(
        origin.dx,
        origin.dy + button.size.height + 4,
        overlay.size.width - origin.dx - 170,
        0,
      ),
      constraints: const BoxConstraints(minWidth: 170, maxWidth: 170),
      popUpAnimationStyle: AppMotion.menu,
      items: [
        for (final other in years)
          PopupMenuItem<String>(
            value: other.id,
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: other.id == plan.id ? colors.neutralFill : null,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.centerLeft,
              child: Text(
                other.year?.toString() ?? 'No year',
                style: theme.textTheme.labelLarge,
              ),
            ),
          ),
        PopupMenuDivider(height: 1, color: colors.navBorder),
        PopupMenuItem<String>(
          value: '',
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Text(
            'New year…',
            style: theme.textTheme.labelLarge!.copyWith(
              color: AccentColors.of(context).link,
            ),
          ),
        ),
      ],
    );
    if (picked == null || !mounted) return;
    if (picked.isEmpty) {
      await _copyToNewYear(plan);
    } else if (picked != plan.id) {
      setState(() => _planId = picked);
    }
  }

  /// The card over the checklist and the timeline: "All 7 done" with Finish
  /// plan once everything is done, "Finished Nov 1" with Reopen plan on a
  /// finished plan; none otherwise.
  Widget? _finishCard(Plan plan) => plan.finished != null || isAllDone(plan)
      ? FinishPlanCard(plan: plan, onPressed: () => _toggleFinished(plan))
      : null;

  @override
  Widget build(BuildContext context) {
    final libraryAsync = ref.watch(libraryProvider);
    final library = libraryAsync.value;
    final plan = library?.planById(_planId);
    if (library == null || plan == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeaderBack(onBack: () => Navigator.pop(context)),
              if (library != null)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('This plan is gone.'),
                ),
            ],
          ),
        ),
      );
    }
    _publishFab(plan);
    final prefs = ref.watch(displayPreferencesProvider);
    final season = seasonOf(plan);
    final base = Theme.of(context);
    final theme = season == null
        ? base
        : buildTheme(
            brightness: base.brightness,
            accent: prefs.accent,
            seasonal: season.accent,
          );
    return Theme(
      data: theme,
      child: Builder(
        builder: (context) => Scaffold(
          key: _bodyKey,
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (season != null)
                  Stack(
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) => SeasonalArtView(
                          season.strip,
                          width: constraints.maxWidth,
                          height:
                              88 * constraints.maxWidth / season.strip.width,
                        ),
                      ),
                      if (season == PlanSeason.halloween)
                        const Positioned(
                          top: 0,
                          right: 0,
                          child: SeasonalArtView(
                            halloweenWeb,
                            width: 120,
                            height: 120,
                            opacity: 0.4,
                          ),
                        ),
                    ],
                  ),
                _Header(
                  plan: plan,
                  library: library,
                  season: season,
                  tab: _tab,
                  menuKey: _menuKey,
                  hasStrip: season != null,
                  onPickYear: (anchor) => _pickYear(plan, library, anchor),
                  onMenu: () => _openMenu(plan),
                  onTab: (tab) => setState(() => _tab = tab),
                ),
                Expanded(
                  child: switch (_tab) {
                    PlanTab.pool => _Pool(
                      plan: plan,
                      library: library,
                      onToggle: (entry) => _togglePoolEntry(plan, entry),
                      onActions: (entry) => _openActions(plan.id, entry.id),
                    ),
                    PlanTab.thisPlan when plan.timeline => _Timeline(
                      plan: plan,
                      library: library,
                      card: _finishCard(plan),
                      onToggle: (item, entry) => _toggleDone(plan, item, entry),
                      onActions: (entry) => _openActions(plan.id, entry.id),
                    ),
                    PlanTab.thisPlan => _Checklist(
                      plan: plan,
                      library: library,
                      card: _finishCard(plan),
                      onToggle: (item, entry) => _toggleDone(plan, item, entry),
                      onActions: (entry) => _openActions(plan.id, entry.id),
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Just a back arrow, for the empty fallback screen.
class PageHeaderBack extends StatelessWidget {
  const PageHeaderBack({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 20, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: IconButton(
          onPressed: onBack,
          tooltip: 'Back',
          color: Theme.of(context).colorScheme.onSurface,
          icon: const StrokeIcon(AppIcons.back, size: 24),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.plan,
    required this.library,
    required this.season,
    required this.tab,
    required this.menuKey,
    required this.hasStrip,
    required this.onPickYear,
    required this.onMenu,
    required this.onTab,
  });

  final Plan plan;
  final Library library;
  final PlanSeason? season;
  final PlanTab tab;
  final GlobalKey menuKey;
  final bool hasStrip;
  final void Function(BuildContext anchor) onPickYear;
  final VoidCallback onMenu;
  final ValueChanged<PlanTab> onTab;

  static const _nameSizes = <double>[32, 28, 24];
  static const _datesGap = 8.0;

  /// The ⋮ button's width: its 48 dp touch area.
  static const _menuWidth = 48.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = LibraryColors.of(context);
    final total = plan.items.length;
    final done = doneCount(plan);
    final fraction = total == 0 ? 0.0 : done / total;
    final years = planYears(library, plan);
    final showYearChip = plan.year != null || years.length > 1;
    final dates = formatPlanDates(plan);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, hasStrip ? 0 : 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The name's line, with the plan's dates right after the name on
          // the checklist and the timeline alike (Plans › Plan (Christmas,
          // this plan)). The name comes first: where it would not fit in
          // full beside them even at its smallest size (a long name, large
          // text), the dates move to a line of their own under it.
          LayoutBuilder(
            builder: (context, constraints) {
              final nameStyle = theme.textTheme.headlineMedium!;
              final datesStyle = theme.textTheme.bodyMedium!.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                height: 1.2,
                color: colors.muted,
              );
              final iconSize = season == PlanSeason.christmas ? 36.0 : 34.0;
              final indent = season == null ? 0.0 : iconSize + 8;
              var beside = false;
              if (dates != null) {
                final painter = TextPainter(
                  text: TextSpan(text: dates, style: datesStyle),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout();
                beside =
                    FittedTitle.widthAt(
                          context,
                          plan.name,
                          nameStyle,
                          _nameSizes.last,
                        ) +
                        _datesGap +
                        painter.width <=
                    constraints.maxWidth - indent - _menuWidth;
                painter.dispose();
              }
              final datesText = dates == null
                  ? null
                  : Text(
                      dates,
                      key: const Key('plan-dates'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: datesStyle,
                    );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      // No back arrow, as on the artboards: the system back
                      // and the navigation pill lead out of a plan.
                      if (season != null) ...[
                        // The title's line box has room for descenders
                        // below the letters; lift the icon so it sits on
                        // the caps.
                        Transform.translate(
                          offset: const Offset(0, -3),
                          child: SeasonalArtView(
                            season!.icon,
                            width: iconSize,
                            height: iconSize,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: FittedTitle(
                                plan.name,
                                style: nameStyle,
                                sizes: _nameSizes,
                              ),
                            ),
                            if (beside) ...[
                              const SizedBox(width: _datesGap),
                              datesText!,
                            ],
                          ],
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(10, 0),
                        child: IconButton(
                          key: menuKey,
                          onPressed: onMenu,
                          tooltip: 'Plan options',
                          icon: const StrokeIcon(AppIcons.more, size: 22),
                        ),
                      ),
                    ],
                  ),
                  if (datesText != null && !beside)
                    Padding(
                      padding: EdgeInsets.only(left: indent, right: _menuWidth),
                      child: datesText,
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (showYearChip) ...[
                Builder(
                  builder: (anchor) => TouchTarget(
                    child: Semantics(
                      button: true,
                      label: 'Choose year',
                      excludeSemantics: true,
                      child: Material(
                        color: colors.tray,
                        shape: StadiumBorder(
                          side: BorderSide(color: colors.trayBorder),
                        ),
                        child: InkWell(
                          onTap: () => onPickYear(anchor),
                          customBorder: const StadiumBorder(),
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  plan.year?.toString() ?? 'No year',
                                  style: theme.textTheme.labelLarge,
                                ),
                                const SizedBox(width: 4),
                                StrokeIcon(
                                  AppIcons.chevronDown,
                                  size: 16,
                                  color: scheme.onSurface,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              // The bar shows on every tab, so the header looks the same on
              // the checklist, the timeline and the "All <plan>" tab.
              ...[
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => SizedBox(
                      height: 8,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: fraction,
                              minHeight: 8,
                            ),
                          ),
                          if (season != null)
                            Positioned(
                              left: constraints.maxWidth * fraction - 10,
                              top: -6,
                              child: SeasonalArtView(
                                season!.marker,
                                width: 20,
                                height: 20,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(progressLabel(plan), style: theme.textTheme.labelMedium),
              ],
            ],
          ),
          if (plan.tags.isNotEmpty) ...[
            const SizedBox(height: 12),
            SegmentedControl<PlanTab>(
              segments: [
                for (final t in PlanTab.values)
                  SegmentOption(
                    t,
                    t == PlanTab.thisPlan ? 'This plan' : 'All ${plan.name}',
                  ),
              ],
              selected: tab,
              trackColor: colors.tray,
              equalWidths: true,
              onChanged: onTab,
            ),
          ],
        ],
      ),
    );
  }
}

/// The round check on a plan row (Plans › Plan checklist; Plan with timing on).
class PlanCheck extends StatelessWidget {
  const PlanCheck({
    super.key,
    required this.done,
    required this.title,
    required this.onTap,
  });

  final bool done;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      checked: done,
      label: '${done ? 'Mark not done' : 'Mark done'}: $title',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(child: CheckBoxMark(checked: done, round: true)),
        ),
      ),
    );
  }
}

/// Items with their entries, in plan order, skipping entries that are gone.
List<(PlanItem, Entry)> _resolved(Plan plan, Library library) => [
  for (final item in plan.items)
    if (library.entryById(item.entry) case final entry?) (item, entry),
];

/// A plan with everything done, or a finished one, over its checklist and
/// its timeline (Plans › Plan (Christmas, all done); Plan (Halloween,
/// finished)): the state on two lines and the button that finishes the plan
/// or reopens it.
class FinishPlanCard extends StatelessWidget {
  const FinishPlanCard({
    super.key,
    required this.plan,
    required this.onPressed,
  });

  final Plan plan;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finished = plan.finished != null;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      child: LiftedCard(
        radius: 18,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      finished
                          ? planStateLabel(plan)
                          : 'All ${plan.items.length} done',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      finished
                          ? progressLabel(plan)
                          : "Finish it when you're ready.",
                      style: theme.textTheme.bodySmall!.copyWith(
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AppButton(
                label: finishLabel(plan),
                compact: true,
                kind: finished ? AppButtonKind.outline : AppButtonKind.primary,
                onPressed: onPressed,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nothing in the plan, under the [card] of a finished one.
class _EmptyPlan extends StatelessWidget {
  const _EmptyPlan({required this.plan, required this.card});

  final Plan plan;
  final Widget? card;

  @override
  Widget build(BuildContext context) {
    final empty = EmptyState(
      icon: AppIcons.plans,
      title: 'Nothing in this plan yet',
      body: plan.tags.isEmpty
          ? 'Add entries from their details in the library.'
          : 'Pick from All ${plan.name} with the + button.',
    );
    if (card == null) return empty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: card,
        ),
        Expanded(child: empty),
      ],
    );
  }
}

class _Checklist extends StatelessWidget {
  const _Checklist({
    required this.plan,
    required this.library,
    required this.card,
    required this.onToggle,
    required this.onActions,
  });

  final Plan plan;
  final Library library;

  /// [FinishPlanCard] over the rows, or null.
  final Widget? card;
  final void Function(PlanItem item, Entry entry) onToggle;

  /// A long press on a row: [showPlanEntryActions].
  final ValueChanged<Entry> onActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _resolved(plan, library);
    if (rows.isEmpty) return _EmptyPlan(plan: plan, card: card);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        20,
        0,
        20,
        AppShell.contentBottomPadding,
      ),
      children: [
        ?card,
        for (final type in MediaType.values)
          if (rows.any((r) => r.$2.type == type)) ...[
            SectionHeading(
              type.label,
              type: type,
              padding: const EdgeInsets.fromLTRB(0, 9, 0, 2),
            ),
            for (final (item, entry) in rows)
              if (entry.type == type)
                _CheckRow(
                  item: item,
                  entry: entry,
                  onToggle: () => onToggle(item, entry),
                  onOpen: () => showPlanEntrySheet(
                    context,
                    planId: plan.id,
                    entryId: entry.id,
                  ),
                  onActions: () => onActions(entry),
                  theme: theme,
                ),
          ],
      ],
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.item,
    required this.entry,
    required this.onToggle,
    required this.onOpen,
    required this.onActions,
    required this.theme,
  });

  final PlanItem item;
  final Entry entry;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
  final VoidCallback onActions;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final colors = LibraryColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 3),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.divider)),
      ),
      child: Row(
        children: [
          PlanCheck(done: item.done, title: entry.title, onTap: onToggle),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              onLongPressHint: _actionsHint,
              child: RowInkWell(
                onTap: onOpen,
                onLongPress: onActions,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        entry.title,
                        style: theme.textTheme.titleMedium!.copyWith(
                          color: item.done ? colors.muted : null,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        [
                          planRowSubtitle(entry),
                          if (item.repeat) repeatLabel(entry.type),
                        ].where((s) => s.isNotEmpty).join(' · '),
                        style: theme.textTheme.bodySmall!.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.plan,
    required this.library,
    required this.card,
    required this.onToggle,
    required this.onActions,
  });

  final Plan plan;
  final Library library;

  /// [FinishPlanCard] over the rows, or null.
  final Widget? card;
  final void Function(PlanItem item, Entry entry) onToggle;

  /// A long press on a row: [showPlanEntryActions].
  final ValueChanged<Entry> onActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = LibraryColors.of(context);
    final groups = timelineGroups(
      plan,
      today: seasonClock(),
      typeRank: (item) =>
          library.entryById(item.entry)?.type.index ?? MediaType.values.length,
    );
    if (plan.items.isEmpty) return _EmptyPlan(plan: plan, card: card);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        20,
        4,
        20,
        AppShell.contentBottomPadding,
      ),
      children: [
        ?card,
        for (final group in groups)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  // "Whenever" fits at normal size; at large text sizes the
                  // column grows only a little, so the cards keep room for
                  // their titles, and a label may wrap instead.
                  width:
                      76 *
                      MediaQuery.textScalerOf(context)
                          .scale(1)
                          .clamp(1.0, 1.15),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.title,
                          style: theme.textTheme.labelMedium!.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: switch (group.state) {
                              TimelineState.current => AccentColors.of(
                                context,
                              ).link,
                              TimelineState.undated => colors.muted,
                              _ => scheme.onSurface,
                            },
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          group.dates,
                          style: theme.textTheme.bodySmall!.copyWith(
                            fontSize: 12,
                            fontStyle: FontStyle.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // The gap to the next group is inside the row, so the rail
                // runs through it as one line (Plans › Plan with timing on).
                _Rail(group: group),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (j, item) in group.items.indexed)
                          if (library.entryById(item.entry) case final entry?)
                            Padding(
                              padding: EdgeInsets.only(top: j == 0 ? 0 : 8),
                              child: _TimelineCard(
                                item: item,
                                entry: entry,
                                onToggle: () => onToggle(item, entry),
                                onOpen: () => showPlanEntrySheet(
                                  context,
                                  planId: plan.id,
                                  entryId: entry.id,
                                ),
                                onActions: () => onActions(entry),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The 2 px line on the left of a timeline group: filled for the past,
/// filled up to today for the current group (with a dot for today), empty
/// for what is to come, none for undated items.
class _Rail extends StatelessWidget {
  const _Rail({required this.group});

  final TimelineGroup group;

  @override
  Widget build(BuildContext context) {
    final accent = AccentColors.of(context).progress;
    final colors = LibraryColors.of(context);
    final fraction = group.todayFraction;
    final painter = CustomPaint(
      key: fraction == null ? null : const Key('timeline-today'),
      painter: _RailPainter(
        line: switch (group.state) {
          TimelineState.past => accent,
          TimelineState.undated => Colors.transparent,
          _ => colors.rail,
        },
        fill: accent,
        fraction: fraction,
      ),
    );
    return SizedBox(
      width: 2,
      child: fraction == null
          ? painter
          : Semantics(label: 'Today', child: painter),
    );
  }
}

class _RailPainter extends CustomPainter {
  const _RailPainter({
    required this.line,
    required this.fill,
    required this.fraction,
  });

  final Color line;
  final Color fill;
  final double? fraction;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Rect.fromLTWH(0, 0, 2, size.height), Paint()..color = line);
    final f = fraction;
    if (f == null) return;
    final y = size.height * f;
    canvas.drawRect(Rect.fromLTWH(0, 0, 2, y), Paint()..color = fill);
    // The today dot overhangs the 2 px column on both sides.
    canvas.drawCircle(Offset(1, y), 5, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.line != line || old.fill != fill || old.fraction != fraction;
}

class _TimelineCard extends StatelessWidget {
  const _TimelineCard({
    required this.item,
    required this.entry,
    required this.onToggle,
    required this.onOpen,
    required this.onActions,
  });

  final PlanItem item;
  final Entry entry;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.divider),
        boxShadow: colors.cardShadow,
      ),
      padding: const EdgeInsets.fromLTRB(2, 6, 12, 6),
      child: Row(
        children: [
          PlanCheck(done: item.done, title: entry.title, onTap: onToggle),
          const SizedBox(width: 2),
          Expanded(
            child: InkWell(
              onTap: onOpen,
              onLongPress: onActions,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.centerLeft,
                child: Builder(
                  builder: (context) {
                    final title = Text(
                      entry.title,
                      style: theme.textTheme.titleMedium!.copyWith(
                        fontSize: 15.5,
                        height: 1.25,
                        color: item.done ? colors.muted : null,
                      ),
                      // Two lines before cutting off, as on Plans › Plan with
                      // timing on.
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    );
                    final kind = TypeKicker(
                      entryKindLabel(entry).toUpperCase(),
                      type: entry.type,
                      style: theme.textTheme.labelSmall!.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    );
                    final subtitle = Text(
                      planRowSubtitle(entry),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall!.copyWith(
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                      ),
                    );
                    // A narrow card (large text on a small phone) gives the
                    // title the full width and puts the type label above
                    // it, so words are never split.
                    // The card sits in an IntrinsicHeight row, so its width
                    // comes from the screen: margins, the label column, the
                    // rail and the check ring.
                    final scaler = MediaQuery.textScalerOf(context);
                    final labelColumn = 76 * scaler.scale(1).clamp(1.0, 1.15);
                    final textWidth =
                        MediaQuery.sizeOf(context).width -
                        40 -
                        labelColumn -
                        26 -
                        14 -
                        50;
                    final narrow = textWidth < scaler.scale(170);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: narrow
                          ? [kind, title, const SizedBox(height: 2), subtitle]
                          : [
                              Row(
                                children: [
                                  Expanded(child: title),
                                  const SizedBox(width: 8),
                                  kind,
                                ],
                              ),
                              const SizedBox(height: 2),
                              subtitle,
                            ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a long press on a row does, for a screen reader.
const _actionsHint = 'More actions';

/// Everything in the library with any of the plan's tags (Plans › Plan
/// (Christmas, all tab)): a ✓ or a + at the end of each row takes the title out
/// of this plan or puts it in, and a long press opens its actions.
class _Pool extends StatelessWidget {
  const _Pool({
    required this.plan,
    required this.library,
    required this.onToggle,
    required this.onActions,
  });

  final Plan plan;
  final Library library;
  final ValueChanged<Entry> onToggle;

  /// A long press on a row: [showPlanEntryActions].
  final ValueChanged<Entry> onActions;

  @override
  Widget build(BuildContext context) {
    final entries = library.entries
        .where((e) => e.tags.any(plan.tags.contains))
        .toList();
    if (entries.isEmpty) {
      return EmptyState(
        icon: AppIcons.filters,
        title: 'Nothing tagged ${plan.tags.map((t) => '#$t').join(', ')} yet',
        body: 'New entries with the tag show up here.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        20,
        0,
        20,
        AppShell.contentBottomPadding,
      ),
      children: [
        for (final type in MediaType.values)
          if (entries.any((e) => e.type == type)) ...[
            SectionHeading(
              type.label,
              type: type,
              padding: const EdgeInsets.fromLTRB(0, 9, 0, 2),
            ),
            for (final entry in entries)
              if (entry.type == type)
                _PoolRow(
                  plan: plan,
                  entry: entry,
                  onToggle: () => onToggle(entry),
                  onActions: () => onActions(entry),
                ),
          ],
      ],
    );
  }
}

class _PoolRow extends StatelessWidget {
  const _PoolRow({
    required this.plan,
    required this.entry,
    required this.onToggle,
    required this.onActions,
  });

  final Plan plan;
  final Entry entry;
  final VoidCallback onToggle;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = [
      planRowSubtitle(entry),
      if (entry.seasonalOnly) 'only in ${plan.name}',
    ].where((s) => s.isNotEmpty).join(' · ');
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: LibraryColors.of(context).divider),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              onLongPressHint: _actionsHint,
              child: RowInkWell(
                onLongPress: onActions,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 57),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        entry.title,
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (meta.isNotEmpty)
                        Text(meta, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          PlanToggle(
            inPlan: plan.itemFor(entry.id) != null,
            title: entry.title,
            onTap: onToggle,
          ),
        ],
      ),
    );
  }
}

/// The button at the end of a row in "All Christmas" (Plans › Plan (Christmas,
/// all tab)): a ✓ on the picked accent for a title in the plan, an outlined +
/// for one that is not. 40 dp, with a 48 dp touch area.
class PlanToggle extends StatelessWidget {
  const PlanToggle({
    super.key,
    required this.inPlan,
    required this.title,
    required this.onTap,
  });

  final bool inPlan;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accents = AccentColors.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: inPlan
          ? BorderSide.none
          : BorderSide(color: LibraryColors.of(context).buttonOutline),
    );
    return TouchTarget(
      child: Semantics(
        button: true,
        label: '${inPlan ? 'Remove from plan' : 'Add to plan'}: $title',
        onTap: onTap,
        excludeSemantics: true,
        child: Material(
          color: inPlan ? accents.tint : Colors.transparent,
          shape: shape,
          child: InkWell(
            onTap: onTap,
            customBorder: shape,
            child: SizedBox.square(
              dimension: 40,
              child: Center(
                child: StrokeIcon(
                  inPlan ? AppIcons.check : AppIcons.plus,
                  size: 18,
                  color: inPlan
                      ? accents.onTint
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A plan row's subtitle: as in the library, except that a song names its
/// artist ("Wham! · 1984"), since plans mix every type and artist.
String planRowSubtitle(Entry entry) =>
    entry.type == MediaType.music && entry.kind == EntryKind.song
    ? songSubtitle(entry)
    : entrySubtitle(entry);
