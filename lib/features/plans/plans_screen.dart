import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/library_providers.dart';
import '../../data/models/library.dart';
import '../../data/models/plan.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/page_header.dart';
import '../../widgets/row_ink_well.dart';
import '../../widgets/section_heading.dart';
import '../settings/settings_screen.dart';
import '../shell/app_shell.dart';
import '../shell/floating_nav_bar.dart';
import '../sync/sync_banner.dart';
import 'plan_builders.dart';
import 'plan_dates.dart';
import 'plan_form_screen.dart';
import 'plan_list_actions.dart';
import 'plan_progress.dart';
import 'plan_screen.dart';

/// The plans overview (Plans › Plans overview): active plans as cards with
/// their progress and what is next, then the ones not started and the finished
/// ones as rows. A long press on a plan opens its actions.
class PlansScreen extends ConsumerWidget {
  const PlansScreen({super.key, this.onOpenSettings});

  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider).value;
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);

    List<Plan> inState(PlanState state) => (library?.plans ?? const [])
        .where((p) => planState(p) == state)
        .toList();
    final active = inState(PlanState.active);
    final notStarted = inState(PlanState.notStarted);
    final finished = inState(PlanState.finished);

    void open(Plan plan) =>
        openPlanScreen(context, plan.id, tab: ShellTab.plans);
    void actions(Plan plan) => unawaited(
      showPlanActions(context, ref, plan, onOpen: () => open(plan)),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AccentColors.of(context).progress,
          onRefresh: () async =>
              ref.read(librarySyncProvider)?.checkForChanges(),
          child: ListView(
            padding: const EdgeInsets.only(
              bottom: AppShell.contentBottomPadding,
            ),
            children: [
              PageHeader(
                title: 'Plans',
                actions: [
                  SettingsButton(
                    onPressed:
                        onOpenSettings ?? () => openSettingsScreen(context),
                  ),
                ],
              ),
              const SyncBannerCard(),
              if (library != null && library.plans.isEmpty)
                EmptyState(
                  icon: AppIcons.plans,
                  title: 'No plans yet',
                  body: 'A plan is a list for a season, a trip or a mood.',
                  actionLabel: 'New plan',
                  onAction: () => openNewPlanForm(context),
                )
              else if (library != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...[
                        const SectionHeading(
                          'Active',
                          padding: EdgeInsets.fromLTRB(0, 18, 0, 6),
                        ),
                        if (active.isEmpty)
                          Text(
                            'No active plan.',
                            style: theme.textTheme.bodyMedium!.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        for (final (i, plan) in active.indexed) ...[
                          if (i > 0) const SizedBox(height: 10),
                          _ActiveCard(
                            plan: plan,
                            library: library,
                            onTap: () => open(plan),
                            onLongPress: () => actions(plan),
                          ),
                        ],
                      ],
                      if (notStarted.isNotEmpty) ...[
                        const SectionHeading(
                          'Not started',
                          padding: EdgeInsets.fromLTRB(0, 18, 0, 6),
                        ),
                        for (final plan in notStarted)
                          _PlanRow(
                            plan: plan,
                            onTap: () => open(plan),
                            onLongPress: () => actions(plan),
                          ),
                      ],
                      if (finished.isNotEmpty) ...[
                        const SectionHeading(
                          'Finished',
                          padding: EdgeInsets.fromLTRB(0, 18, 0, 6),
                        ),
                        for (final plan in finished)
                          _PlanRow(
                            plan: plan,
                            onTap: () => open(plan),
                            onLongPress: () => actions(plan),
                          ),
                      ],
                    ],
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Loading…',
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({
    required this.plan,
    required this.library,
    required this.onTap,
    required this.onLongPress,
  });

  final Plan plan;
  final Library library;
  final VoidCallback onTap;

  /// A long press: [showPlanActions].
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final total = plan.items.length;
    final done = doneCount(plan);
    final next = nextUp(plan, library);
    final dates = formatPlanDates(plan);
    final name = Text(
      planTitle(plan),
      style: theme.textTheme.titleLarge,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Semantics(
      button: true,
      label: '${planTitle(plan)}, ${progressLabel(plan)}',
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: colors.cardShadow,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    // With the dates under the name the count sits beside
                    // the two lines; alone it shares the name's baseline.
                    crossAxisAlignment: dates == null
                        ? CrossAxisAlignment.baseline
                        : CrossAxisAlignment.center,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: dates == null
                            ? name
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  name,
                                  const SizedBox(height: 2),
                                  Text(
                                    dates,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall!.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      fontStyle: FontStyle.normal,
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        progressLabel(plan),
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : done / total,
                      minHeight: 8,
                    ),
                  ),
                  if (next.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Next up: ${next.join(', ')}',
                      style: theme.textTheme.bodyMedium!.copyWith(
                        fontSize: 14,
                        height: 1.3,
                        color: colors.soft,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    required this.plan,
    required this.onTap,
    required this.onLongPress,
  });

  final Plan plan;
  final VoidCallback onTap;

  /// A long press: [showPlanActions].
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return RowInkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.divider)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(planTitle(plan), style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    // "Finished Nov 1 · Linked to #halloween".
                    [
                      if (plan.finished != null) planStateLabel(plan),
                      planSubtitle(plan),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall!.copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            StrokeIcon(AppIcons.chevronRight, size: 18, color: colors.muted),
          ],
        ),
      ),
    );
  }
}
