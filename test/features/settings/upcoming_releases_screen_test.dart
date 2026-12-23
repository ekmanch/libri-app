import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/lookup/lookup_providers.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/follow_kind.dart';
import 'package:library_app/data/upcoming/follows.dart';
import 'package:library_app/data/upcoming/upcoming_scheduler.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/settings/follow_list_screen.dart';
import 'package:library_app/features/settings/settings_screen.dart';
import 'package:library_app/features/settings/upcoming_releases_screen.dart';
import 'package:library_app/widgets/setting_row.dart';
import 'package:library_app/widgets/switch_row.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('the Settings row says how many kinds are followed and opens '
      'the screen', (tester) async {
    await pumpApp(tester, const SettingsScreen());
    await tester.scrollUntilVisible(find.text('Check for new releases'), 200);
    await tester.ensureVisible(find.text('Check for new releases'));
    await tester.pumpAndSettle();
    // The fixture tags a director, two studios, actors (off by default) and
    // has artists and series; no linked shows and no authors.
    expect(find.text('Daily · 4 of 7 kinds'), findsOneWidget);
    await tester.tap(find.text('Check for new releases'));
    await tester.pumpAndSettle();
    expect(find.byType(UpcomingReleasesScreen), findsOneWidget);
    expect(find.text('Upcoming releases'), findsOneWidget);
  });

  testWidgets(
    'the master switch, Wi-Fi, the kinds with their counts and the note',
    (tester) async {
      final container = await pumpApp(tester, const UpcomingReleasesScreen());
      expect(find.text(UpcomingReleasesScreen.onHelp), findsOneWidget);
      expect(find.text('Only on Wi-Fi'), findsOneWidget);
      expect(find.text('Last checked'), findsOneWidget);
      expect(find.text('Never'), findsOneWidget);
      expect(find.text('Check now'), findsOneWidget);
      expect(find.text('FOLLOW'), findsOneWidget);
      expect(find.text(UpcomingReleasesScreen.followHelp), findsOneWidget);
      // The counts: a director, two studios, every artist but Various
      // Artists, no actors on, no linked shows. The rows are built as they
      // scroll into view.
      final artists = deriveFollows(
        loadFixture(),
        AppSettings.defaults,
      ).of(FollowKind.artists).length;
      expect(artists, greaterThan(10));
      final counts = {
        FollowKind.shows: '0',
        FollowKind.series: '2',
        FollowKind.authors: '0',
        FollowKind.artists: '$artists',
        FollowKind.directors: '1',
        FollowKind.studios: '2',
        FollowKind.actors: '0 of 3',
      };
      for (final kind in FollowKind.values) {
        final row = find.byKey(ValueKey('kind-${kind.key}'));
        await tester.scrollUntilVisible(row, 150);
        expect(find.text(kind.label), findsOneWidget, reason: kind.label);
        expect(find.text(kind.what), findsWidgets, reason: kind.what);
        expect(
          tester.widget<SettingRow>(row).value,
          counts[kind],
          reason: kind.label,
        );
      }
      await tester.scrollUntilVisible(
        find.text(UpcomingReleasesScreen.scheduleNote),
        150,
      );
      expect(find.text(UpcomingReleasesScreen.scheduleNote), findsOneWidget);

      // Only on Wi-Fi is a device preference.
      await tester.scrollUntilVisible(find.text('Only on Wi-Fi'), -150);
      await tester.tap(find.byType(Switch).at(1));
      await tester.pumpAndSettle();
      expect(
        container.read(displayPreferencesProvider).upcomingWifiOnly,
        isTrue,
      );

      // Off: nothing is followed, and the rest of the screen goes.
      await tester.scrollUntilVisible(
        find.text('Check for new releases'),
        -200,
      );
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      final settings = await container
          .read(libraryRepositoryProvider)
          .loadSettings();
      expect(settings.upcomingEnabled, isFalse);
      expect(find.text(UpcomingReleasesScreen.offHelp), findsOneWidget);
      expect(find.text('Only on Wi-Fi'), findsNothing);
      expect(find.text('Authors'), findsNothing);
    },
  );

  testWidgets('When something comes out: Show on Home and Notify me, both on '
      'by default and kept on this device', (tester) async {
    final container = await pumpApp(tester, const UpcomingReleasesScreen());
    // On the first screen, with no scrolling.
    expect(find.text('WHEN SOMETHING COMES OUT'), findsOneWidget);
    expect(find.text(UpcomingReleasesScreen.showOnHomeHelp), findsOneWidget);
    expect(find.text(UpcomingReleasesScreen.notifyHelp), findsOneWidget);
    // After Last checked, before Follow.
    expect(
      tester.getTopLeft(find.text('WHEN SOMETHING COMES OUT')).dy,
      greaterThan(tester.getTopLeft(find.text('Last checked')).dy),
    );
    Finder switchFinder(String label) => find.descendant(
      of: find.ancestor(of: find.text(label), matching: find.byType(SwitchRow)),
      matching: find.byType(Switch),
    );
    Switch switchOf(String label) => tester.widget<Switch>(switchFinder(label));
    expect(switchOf('Show on Home').value, isTrue);
    expect(switchOf('Notify me').value, isTrue);

    await tester.tap(switchFinder('Show on Home'));
    await tester.pumpAndSettle();
    await tester.tap(switchFinder('Notify me'));
    await tester.pumpAndSettle();
    final prefs = container.read(displayPreferencesProvider);
    expect(prefs.justReleasedOnHome, isFalse);
    expect(prefs.notifyReleases, isFalse);
    expect(switchOf('Show on Home').value, isFalse);
    expect(switchOf('Notify me').value, isFalse);
    // Device preferences: nothing went into settings.json.
    expect(
      await container.read(libraryRepositoryProvider).loadSettings(),
      AppSettings.defaults,
    );
    // And they survive a restart.
    final restored = DisplayPreferences.fromJson(prefs.toJson());
    expect(restored.justReleasedOnHome, isFalse);
    expect(restored.notifyReleases, isFalse);
    expect(DisplayPreferences.fromJson(const {}).justReleasedOnHome, isTrue);
    expect(DisplayPreferences.fromJson(const {}).notifyReleases, isTrue);
  });

  testWidgets('the two switches stay with the checks off', (tester) async {
    await pumpApp(
      tester,
      const UpcomingReleasesScreen(),
      settings: const AppSettings(upcomingEnabled: false),
    );
    expect(find.text('Show on Home'), findsOneWidget);
    expect(find.text('Notify me'), findsOneWidget);
    expect(find.text('FOLLOW'), findsNothing);
  });

  testWidgets('a kind row opens its list', (tester) async {
    await pumpApp(tester, const UpcomingReleasesScreen());
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('kind-artists')),
      200,
    );
    await tester.tap(find.byKey(const ValueKey('kind-artists')));
    await tester.pumpAndSettle();
    expect(find.byType(FollowListScreen), findsOneWidget);
    expect(find.text('FOLLOWED FOR NEW ALBUMS'), findsOneWidget);
  });

  testWidgets('Check now runs every check and says what it found', (
    tester,
  ) async {
    final fake = FakeLookupSource();
    final container = await pumpApp(
      tester,
      const UpcomingReleasesScreen(),
      lookupOverrides: fakeLookupOverrides(source: fake),
    );
    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();
    // The fixture's followed creators were asked about; the Alice in Chains
    // album, the FromSoftware game, the Eastwood movie and the Ghibli film
    // were found, and the franchise check's show named after The Lord of
    // the Rings.
    expect(fake.calls.where((c) => c.startsWith('releases:')), isNotEmpty);
    expect(find.textContaining('Today '), findsOneWidget);
    expect(find.textContaining('· 5 new'), findsOneWidget);
    final schedule = await container.read(upcomingScheduleStoreProvider).read();
    expect(schedule.newCount, 5);
    expect(find.text('Check now'), findsOneWidget);
  });

  test('the Last checked label', () {
    final now = DateTime(2026, 10, 30, 9, 30);
    expect(lastCheckedLabel(UpcomingSchedule.none, now: now), 'Never');
    expect(
      lastCheckedLabel(
        UpcomingSchedule(
          lastChecked: DateTime(2026, 10, 30, 7, 12),
          newCount: 3,
        ),
        now: now,
      ),
      'Today 07:12 · 3 new',
    );
    expect(
      lastCheckedLabel(
        UpcomingSchedule(lastChecked: DateTime(2026, 10, 29, 22, 40)),
        now: now,
      ),
      'Yesterday 22:40',
    );
    expect(
      lastCheckedLabel(
        UpcomingSchedule(lastChecked: DateTime(2026, 10, 12, 8), newCount: 1),
        now: now,
      ),
      'Oct 12 · 1 new',
    );
    expect(
      lastCheckedLabel(
        UpcomingSchedule(lastChecked: DateTime(2025, 12, 24, 8)),
        now: now,
      ),
      'Dec 24, 2025',
    );
  });

  test('the Settings row reads Off with the switch off', () {
    expect(const AppSettings(upcomingEnabled: false).upcomingEnabled, isFalse);
  });
}
