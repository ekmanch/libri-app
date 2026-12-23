import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/lookup/season_check.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/features/library/home_return_provider.dart';
import 'package:library_app/features/library/home_type_provider.dart';
import 'package:library_app/features/library/library_home_screen.dart';
import 'package:library_app/features/plans/plan_screen.dart';
import 'package:library_app/features/plans/plans_screen.dart';
import 'package:library_app/features/shell/app_shell.dart';
import 'package:library_app/features/shell/floating_nav_bar.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:library_app/widgets/app_buttons.dart';
import 'package:library_app/widgets/sheet_frame.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump.dart';
import '../../helpers/pump_app.dart';

class _Home extends StatelessWidget {
  const _Home(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      Scaffold(body: Center(child: Text('$name detail'))),
                ),
              ),
              child: Text('$name home'),
            ),
            TextButton(
              onPressed: () async {
                final ok = await showAppSheet<bool>(
                  context,
                  builder: (context) => SheetFrame(
                    title: 'Sheet',
                    footer: AppButton(
                      label: 'Apply',
                      onPressed: () => Navigator.pop(context, true),
                    ),
                    child: const SizedBox(height: 40),
                  ),
                );
                if (ok == true && context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('Applied')));
                }
              },
              child: const Text('Open sheet'),
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  Future<void> pumpShell(
    WidgetTester tester, {
    void Function(BuildContext)? onAddEntry,
    void Function(BuildContext)? onAddPlan,
  }) {
    return tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(brightness: Brightness.dark),
          home: AppShell(
            libraryHome: const _Home('Library'),
            plansHome: const _Home('Plans'),
            onAddEntry: onAddEntry,
            onAddPlan: onAddPlan,
          ),
        ),
      ),
    );
  }

  testWidgets('the + button says what it adds for the picked type', (
    tester,
  ) async {
    // Wider than a phone: the test font is wide and the nav row is not
    // meant to shrink.
    final container = await pumpApp(
      tester,
      const AppShell(),
      size: const Size(480, 844),
    );
    expect(find.byType(LibraryHomeScreen), findsOneWidget);
    expect(find.byTooltip('New entry'), findsOneWidget);
    container.read(homeTypeProvider.notifier).set(MediaType.movies);
    await tester.pumpAndSettle();
    expect(find.byTooltip('New movie'), findsOneWidget);
    container.read(homeTypeProvider.notifier).set(MediaType.music);
    await tester.pumpAndSettle();
    expect(find.byTooltip('New album or song'), findsOneWidget);
  });

  testWidgets('the + button wears the open plan\'s seasonal accent', (
    tester,
  ) async {
    await pumpApp(tester, const AppShell(), size: const Size(480, 844));
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    Color fabColor() => (tester
        .widget<Material>(
          find.descendant(
            of: find.byType(AddButton),
            matching: find.byType(Material),
          ),
        )
        .color)!;
    expect(
      fabColor(),
      accentFor(AccentPick.defaultPick, Brightness.dark).accent,
    );
    await tester.tap(find.text('Halloween 2026'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add from All Halloween'), findsOneWidget);
    expect(fabColor(), SeasonalAccents.halloween);
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    expect(
      fabColor(),
      accentFor(AccentPick.defaultPick, Brightness.dark).accent,
    );
  });

  testWidgets('the active plan card opens the plan on the Plans tab', (
    tester,
  ) async {
    await pumpApp(tester, const AppShell(), size: const Size(480, 844));
    await tester.tap(find.text('Halloween 2026'));
    await tester.pumpAndSettle();
    expect(find.byType(PlanScreen), findsOneWidget);
    expect(find.text('2 of 8 done'), findsOneWidget);
    final plansItem = find.descendant(
      of: find.byType(FloatingNavBar),
      matching: find.text('Plans'),
    );
    expect(isSelected(tester, plansItem), isTrue);
    // System back lands on the plans overview; Library is still the home.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PlansScreen), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Library'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LibraryHomeScreen), findsOneWidget);
    expect(find.byType(PlanScreen), findsNothing);
  });

  testWidgets('starts on Library and switches to Plans', (tester) async {
    await pumpShell(tester);
    expect(find.text('Library home'), findsOneWidget);
    expect(find.text('Plans home').hitTestable(), findsNothing);
    expect(isSelected(tester, find.text('Library')), isTrue);

    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    expect(find.text('Plans home').hitTestable(), findsOneWidget);
    expect(isSelected(tester, find.text('Plans')), isTrue);
  });

  testWidgets('the + button changes label and callback per tab', (
    tester,
  ) async {
    final calls = <String>[];
    await pumpShell(
      tester,
      onAddEntry: (_) => calls.add('entry'),
      onAddPlan: (_) => calls.add('plan'),
    );
    expect(find.byTooltip('New entry'), findsOneWidget);
    await tester.tap(find.byType(AddButton));
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('New plan'), findsOneWidget);
    await tester.tap(find.byType(AddButton));
    expect(calls, ['entry', 'plan']);
  });

  testWidgets('the navigation stays visible on pushed screens', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.text('Library home'));
    await tester.pumpAndSettle();
    expect(find.text('Library detail'), findsOneWidget);
    expect(find.byType(FloatingNavBar), findsOneWidget);
  });

  testWidgets('back pops inside the tab, then returns to Library', (
    tester,
  ) async {
    await pumpShell(tester);
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plans home'));
    await tester.pumpAndSettle();
    expect(find.text('Plans detail'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Plans detail'), findsNothing);
    expect(find.text('Plans home').hitTestable(), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Library home').hitTestable(), findsOneWidget);
  });

  testWidgets('tapping the current tab pops to its root', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.text('Library home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Library detail'), findsNothing);
    expect(find.text('Library home'), findsOneWidget);
  });

  testWidgets('tapping Library pops a pushed screen before anything else', (
    tester,
  ) async {
    await pumpShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );
    container.read(homeTypeProvider.notifier).set(MediaType.movies);
    await tester.tap(find.text('Library home'));
    await tester.pumpAndSettle();
    final returns = container.read(homeReturnProvider);
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Library detail'), findsNothing);
    // The home was not asked to return yet: the type stays picked.
    expect(container.read(homeReturnProvider), returns);
    expect(container.read(homeTypeProvider), MediaType.movies);
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(container.read(homeReturnProvider), returns + 1);
  });

  testWidgets('tapping Library again returns the home to All', (tester) async {
    final container = await pumpApp(
      tester,
      const AppShell(),
      size: const Size(480, 844),
    );
    container.read(homeTypeProvider.notifier).set(MediaType.movies);
    await tester.pumpAndSettle();
    expect(find.byTooltip('New movie'), findsOneWidget);
    // The page header says Library too; tap the pill's item.
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Library'),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(homeTypeProvider), isNull);
    expect(find.byTooltip('New entry'), findsOneWidget);
  });

  testWidgets('a sheet from inside a tab covers the navigation', (
    tester,
  ) async {
    await pumpShell(tester);
    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Sheet'), findsOneWidget);
    // The apply button sits where the pill is; the tap must reach it.
    await tester.tap(find.text('Apply'), warnIfMissed: true);
    await tester.pumpAndSettle();
    expect(find.text('Applied'), findsOneWidget);
    expect(find.text('Sheet'), findsNothing);
  });

  testWidgets('the daily check adds a new season to a show being watched', (
    tester,
  ) async {
    final fixture = loadFixture();
    final severance = fixture
        .entryById('shows/severance-2022')!
        .copyWith(source: 'tmdb:tv:95396');
    final today = DateTime.now();
    final soon = DateTime(today.year, today.month, today.day + 3);
    final fake = FakeLookupSource(
      seasonsBySource: {
        'tmdb:tv:95396': [
          ...severance.seasons!,
          Season(
            season: 3,
            released: Released(soon.year, soon.month, soon.day),
          ),
        ],
      },
    );
    final container = await pumpApp(
      tester,
      const AppShell(libraryHome: _Home('Library'), plansHome: _Home('Plans')),
      library: fixture.copyWith(
        entries: [
          for (final e in fixture.entries) e.id == severance.id ? severance : e,
        ],
      ),
      // Wider than a phone: the test font is wide.
      size: const Size(480, 844),
      lookupOverrides: fakeLookupOverrides(source: fake),
    );
    await tester.pumpAndSettle();
    final saved = (await container.read(libraryRepositoryProvider).load())
        .entryById(severance.id)!;
    expect([for (final s in saved.seasons!) s.season], [1, 2, 3]);
    expect(saved.seasons!.last.fresh, isTrue);
    expect(saved.hasNewSeasonOn(soon), isTrue);
    // The series check runs after it, for the fixture's followed series.
    expect(fake.calls.where((c) => c.startsWith('seasons:')), [
      'seasons:tmdb:tv:95396',
    ]);
  });

  testWidgets('a show from before seasons is moved into seasons on load', (
    tester,
  ) async {
    final fixture = loadFixture();
    const id = 'shows/the-bear-2022';
    final old = fixture
        .entryById(id)!
        .copyWith(released: const Released(2022), seasons: null);
    final container = await pumpApp(
      tester,
      const AppShell(libraryHome: _Home('Library'), plansHome: _Home('Plans')),
      size: const Size(480, 844),
      library: fixture.copyWith(
        entries: [for (final e in fixture.entries) e.id == id ? old : e],
      ),
    );
    await tester.pumpAndSettle();
    final moved = (await container.read(libraryRepositoryProvider).load())
        .entryById(id)!;
    expect(moved.released, isNull);
    expect(moved.seasons, const [
      Season(
        season: 1,
        released: Released(2022),
        status: EntryStatus.want,
        manual: true,
      ),
    ]);
  });

  testWidgets('a dropped season with a status is asked about after the check', (
    tester,
  ) async {
    final fixture = loadFixture();
    const id = 'shows/severance-2022';
    final severance = fixture
        .entryById(id)!
        .copyWith(
          source: 'tmdb:tv:95396',
          seasons: [
            ...fixture.entryById(id)!.seasons!,
            const Season(
              season: 3,
              released: Released(2099),
              status: EntryStatus.want,
            ),
          ],
        );
    // TMDB lists seasons 1 and 2 only, and the last check missed 3 too.
    final fake = FakeLookupSource(
      seasonsBySource: {'tmdb:tv:95396': fixture.entryById(id)!.seasons!},
    );
    final store = MemorySeasonCheckStore();
    await store.recordRun(DateTime(2000), {'$id#3'});
    final container = await pumpApp(
      tester,
      const AppShell(libraryHome: _Home('Library'), plansHome: _Home('Plans')),
      size: const Size(480, 844),
      library: fixture.copyWith(
        entries: [for (final e in fixture.entries) e.id == id ? severance : e],
      ),
      lookupOverrides: fakeLookupOverrides(source: fake, seasonStore: store),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Season 3 of Severance is no longer listed'),
      findsOneWidget,
    );
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    final kept = (await container.read(libraryRepositoryProvider).load())
        .entryById(id)!;
    expect(kept.seasons!.last.isManual, isTrue);
  });
}
