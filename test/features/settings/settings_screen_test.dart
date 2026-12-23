import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/release_dates.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/features/settings/about_screen.dart';
import 'package:library_app/features/settings/connection_screen.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/settings/language_picker_sheet.dart';
import 'package:library_app/features/settings/settings_screen.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:library_app/widgets/app_icons.dart';
import 'package:library_app/widgets/setting_row.dart';
import 'package:library_app/widgets/switch_row.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('shows every section, the version and the current choices', (
    tester,
  ) async {
    await pumpApp(tester, const SettingsScreen());
    expect(find.text('PREVIEW'), findsOneWidget);
    expect(find.text('THEME'), findsOneWidget);
    expect(find.text('ACCENT COLOR'), findsOneWidget);
    expect(isSelected(tester, find.text('Dark')), isTrue);
    // One row of seven colors, the strengths, and Mono apart from them.
    for (final name in [
      'Mauve',
      'Rose',
      'Peach',
      'Beige',
      'Green',
      'Teal',
      'Blue',
      'Mono',
    ]) {
      expect(find.bySemanticsLabel(name), findsOneWidget, reason: name);
    }
    expect(find.text('Strength'), findsOneWidget);
    expect(find.text('Gray, no color'), findsOneWidget);
    expect(isSelected(tester, find.text('Pastel')), isTrue);
    expect(isSelected(tester, find.bySemanticsLabel('Green')), isTrue);
    expect(isSelected(tester, find.bySemanticsLabel('Mono')), isFalse);
    expect(
      find.text('Soft and Pastel look the same in the dark theme.'),
      findsOneWidget,
    );
    // The list is lazy, so scroll to the rest.
    await tester.scrollUntilVisible(find.text('GAMES'), 150);
    expect(find.text('PLANS'), findsOneWidget);
    expect(isSelected(tester, find.text('PC')), isTrue);
    await tester.scrollUntilVisible(find.text('Library data'), 150);
    expect(find.text('DATA'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Version 0.1.0'), 150);
    expect(find.text('ABOUT'), findsOneWidget);
    expect(find.text('Libri'), findsOneWidget);
    expect(find.text('Version 0.1.0'), findsOneWidget);
  });

  group('Music › Composers tag group', () {
    Finder composersSwitch() => find.descendant(
      of: find.widgetWithText(SwitchRow, 'Composers tag group'),
      matching: find.byType(Switch),
    );

    testWidgets('off by default; the switch turns the category on and off', (
      tester,
    ) async {
      final container = await pumpApp(tester, const SettingsScreen());
      Future<AppSettings> settings() =>
          container.read(libraryRepositoryProvider).loadSettings();
      await tester.scrollUntilVisible(find.text('MUSIC'), 150);
      expect(find.text('MUSIC'), findsOneWidget);
      await tester.scrollUntilVisible(composersSwitch(), 150);
      await tester.pumpAndSettle();
      const help =
          'A tag group for composers, on music. For libraries with '
          'classical music.';
      expect(find.text(help), findsOneWidget);
      expect(tester.widget<Switch>(composersSwitch()).value, isFalse);
      expect(tester.widget<Switch>(composersSwitch()).onChanged, isNotNull);

      await tester.tap(composersSwitch());
      await tester.pumpAndSettle();
      expect((await settings()).composers, isTrue);
      expect(tester.widget<Switch>(composersSwitch()).value, isTrue);
      // The same help in both positions.
      expect(find.text(help), findsOneWidget);

      // No composer tags: off just hides the category again.
      await tester.tap(composersSwitch());
      await tester.pumpAndSettle();
      expect((await settings()).composers, isFalse);
      expect(tester.widget<Switch>(composersSwitch()).value, isFalse);
    });

    for (final (tags, help) in [
      (
        ['beethoven'],
        '1 composer in your library. The group stays while it has tags.',
      ),
      (
        [for (var i = 1; i <= 19; i++) 'composer-$i'],
        '19 composers in your library. The group stays while it has tags.',
      ),
    ]) {
      testWidgets('with ${tags.length} composer tags the switch is on and '
          'disabled, whatever the setting says', (tester) async {
        final fixture = loadFixture();
        final container = await pumpApp(
          tester,
          const SettingsScreen(),
          library: fixture.copyWith(
            tags: {...fixture.tags, TagCategory.composers: tags},
          ),
        );
        await tester.scrollUntilVisible(find.text('MUSIC'), 150);
        await tester.scrollUntilVisible(composersSwitch(), 150);
        await tester.pumpAndSettle();
        expect(find.text(help), findsOneWidget);
        expect(tester.widget<Switch>(composersSwitch()).value, isTrue);
        expect(tester.widget<Switch>(composersSwitch()).onChanged, isNull);
        await tester.tap(composersSwitch(), warnIfMissed: false);
        await tester.pumpAndSettle();
        // Nothing was written: the setting itself is still off.
        expect(
          (await container.read(libraryRepositoryProvider).loadSettings())
              .composers,
          isFalse,
        );
      });
    }
  });

  testWidgets(
    'theme, accent, plan defaults and platform change the preferences',
    (tester) async {
      final container = await pumpApp(tester, const SettingsScreen());
      DisplayPreferences prefs() => container.read(displayPreferencesProvider);
      Future<AppSettings> settings() =>
          container.read(libraryRepositoryProvider).loadSettings();

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(prefs().themeMode, ThemeMode.light);

      await tester.tap(find.bySemanticsLabel('Mauve'));
      await tester.pumpAndSettle();
      expect(
        prefs().accent,
        const AccentPick(AccentHue.mauve, AccentStrength.pastel),
      );
      expect(isSelected(tester, find.bySemanticsLabel('Mauve')), isTrue);
      expect(isSelected(tester, find.bySemanticsLabel('Green')), isFalse);

      expect(find.textContaining('plain checklist'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect((await settings()).timelineDefault, isTrue);
      expect(
        find.textContaining('place entries on a timeline'),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(find.text('GAMES'), 150);
      expect(find.textContaining('themed artwork'), findsOneWidget);
      await tester.tap(find.byType(Switch).at(1));
      await tester.pumpAndSettle();
      expect((await settings()).seasonalThemeDefault, isFalse);
      // The list's extent is re-measured on the rebuild (the test font is
      // wide), so the row may have left the viewport: scroll back to it.
      await tester.scrollUntilVisible(
        find.textContaining('all look the same'),
        -150,
      );
      expect(find.textContaining('all look the same'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('None'), 200);
      await tester.tap(find.text('None'));
      await tester.pumpAndSettle();
      expect((await settings()).defaultPlatform, isNull);
      await tester.ensureVisible(find.text('Steam Deck'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Steam Deck'));
      await tester.pumpAndSettle();
      expect((await settings()).defaultPlatform, 'Steam Deck');
    },
  );

  testWidgets('Books lists the languages read as chips, the last one not '
      'removable, and + Add language opens the sheet', (tester) async {
    final container = await pumpApp(tester, const SettingsScreen());
    Future<AppSettings> settings() =>
        container.read(libraryRepositoryProvider).loadSettings();
    await tester.scrollUntilVisible(find.text('Languages you read'), 150);
    expect(find.text('Languages you read'), findsOneWidget);
    expect(find.text(SettingsScreen.languagesHelp), findsOneWidget);
    // The fake phone speaks Swedish and English.
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Swedish'), findsOneWidget);
    expect(find.bySemanticsLabel('Remove Swedish'), findsOneWidget);
    await tester.ensureVisible(find.bySemanticsLabel('Remove Swedish'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Remove Swedish'));
    await tester.pumpAndSettle();
    expect((await settings()).languages, ['en']);
    expect(find.text('Swedish'), findsNothing);
    // The last one has no cross and is no button.
    expect(find.bySemanticsLabel('Remove English'), findsNothing);
    expect(find.text('English'), findsOneWidget);

    await tester.ensureVisible(find.bySemanticsLabel('Add language'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add language'));
    await tester.pumpAndSettle();
    expect(find.byType(LanguagePickerSheet), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'turk');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('language-tr')));
    await tester.pumpAndSettle();
    expect((await settings()).languages, ['en', 'tr']);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(LanguagePickerSheet), findsNothing);
    expect(find.text('Turkish'), findsOneWidget);
  });

  testWidgets('Movies picks the release dates shown, with a help line per '
      'pick', (tester) async {
    final container = await pumpApp(tester, const SettingsScreen());
    Future<AppSettings> settings() =>
        container.read(libraryRepositoryProvider).loadSettings();
    await tester.scrollUntilVisible(find.text('Release dates'), 150);
    await tester.pumpAndSettle();
    expect(find.text('MOVIES'), findsOneWidget);
    expect(isSelected(tester, find.text('Both')), isTrue);
    expect(
      find.text(SettingsScreen.releaseDatesHelp(ReleaseDates.both)),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Digital'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Digital'));
    await tester.pumpAndSettle();
    expect((await settings()).releaseDates, ReleaseDates.digital);
    expect(isSelected(tester, find.text('Digital')), isTrue);
    expect(
      find.text(SettingsScreen.releaseDatesHelp(ReleaseDates.digital)),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Cinema'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cinema'));
    await tester.pumpAndSettle();
    expect((await settings()).releaseDates, ReleaseDates.cinema);
    expect(find.textContaining('opens in cinemas'), findsOneWidget);
  });

  testWidgets('a single row puts its value at the right edge', (tester) async {
    await pumpApp(tester, const SettingsScreen());
    await tester.scrollUntilVisible(find.text('Version 0.1.0'), 300);
    // Both rows open a screen, so the value ends right before the chevron,
    // which sits at the row's right edge.
    for (final (label, value) in [
      ('Library source', 'GitHub, private repo'),
      ('Libri', 'Version 0.1.0'),
    ]) {
      final row = find.widgetWithText(SettingRow, label);
      final chevron = tester.getRect(
        find.descendant(of: row, matching: find.byType(StrokeIcon)),
      );
      expect(chevron.right, tester.getRect(row).right, reason: label);
      expect(tester.getRect(find.text(value)).right, chevron.left - 6);
    }
  });

  testWidgets('the library source row opens the connection screen', (
    tester,
  ) async {
    await pumpApp(tester, const SettingsScreen());
    // Scroll past the row, so it is fully inside the short viewport.
    await tester.scrollUntilVisible(find.text('Version 0.1.0'), 200);
    await tester.tap(find.text('Library source'));
    await tester.pumpAndSettle();
    expect(find.byType(ConnectionScreen), findsOneWidget);
    expect(find.text('Library connection'), findsOneWidget);
  });

  testWidgets('the Libri row opens About', (tester) async {
    await pumpApp(tester, const SettingsScreen());
    await tester.scrollUntilVisible(find.text('Version 0.1.0'), 200);
    await tester.ensureVisible(find.text('Libri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Libri'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutScreen), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
  });

  testWidgets('the light theme renders without overflow', (tester) async {
    await pumpApp(
      tester,
      const SettingsScreen(),
      prefs: const DisplayPreferences(themeMode: ThemeMode.light),
    );
    await tester.scrollUntilVisible(find.text('Version 0.1.0'), 200);
    expect(tester.takeException(), isNull);
  });

  group('the accent picker', () {
    const green = Color(0xFFA6E3A1);

    // Settings under a theme that follows the preferences, as the app's is.
    Future<ProviderContainer> pumpSettings(WidgetTester tester) => pumpApp(
      tester,
      Consumer(
        builder: (context, ref, _) {
          final prefs = ref.watch(displayPreferencesProvider);
          return Theme(
            data: buildTheme(
              brightness: prefs.themeMode == ThemeMode.light
                  ? Brightness.light
                  : Brightness.dark,
              accent: prefs.accent,
            ),
            child: const SettingsScreen(),
          );
        },
      ),
    );
    Finder swatch(String label) => find.bySemanticsLabel(label);
    Color discOf(WidgetTester tester, String label) {
      final discs = tester
          .widgetList<Container>(
            find.descendant(
              of: swatch(label),
              matching: find.byType(Container),
            ),
          )
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.color != null);
      return discs.single.color!;
    }

    testWidgets('a strength changes the pick, the names and the swatches', (
      tester,
    ) async {
      final container = await pumpSettings(tester);
      AccentPick pick() => container.read(displayPreferencesProvider).accent;
      expect(discOf(tester, 'Green'), green);
      expect(discOf(tester, 'Peach'), const Color(0xFFFBC19D));

      await tester.tap(find.text('Vivid'));
      await tester.pumpAndSettle();
      expect(pick(), const AccentPick(AccentHue.green, AccentStrength.vivid));
      for (final name in ['Violet', 'Pink', 'Amber', 'Gold']) {
        expect(swatch(name), findsOneWidget, reason: name);
      }
      expect(swatch('Mauve'), findsNothing);
      expect(discOf(tester, 'Green'), const Color(0xFF6DC284));
      expect(discOf(tester, 'Amber'), const Color(0xFFF6AD55));
      expect(isSelected(tester, swatch('Green')), isTrue);

      await tester.tap(swatch('Amber'));
      await tester.pumpAndSettle();
      expect(pick(), const AccentPick(AccentHue.peach, AccentStrength.vivid));

      // Dark shows Soft as its Pastel.
      await tester.tap(find.text('Soft'));
      await tester.pumpAndSettle();
      expect(pick(), const AccentPick(AccentHue.peach, AccentStrength.soft));
      expect(discOf(tester, 'Peach'), const Color(0xFFFBC19D));
    });

    testWidgets('the picked swatch has the ring and a check in the color for '
        'the accent', (tester) async {
      await pumpSettings(tester);
      final theme = Theme.of(tester.element(swatch('Green')));
      Color ringOf(String label) =>
          (tester
                      .widgetList<Container>(
                        find.descendant(
                          of: swatch(label),
                          matching: find.byType(Container),
                        ),
                      )
                      .first
                      .decoration!
                  as BoxDecoration)
              .border!
              .top
              .color;
      expect(ringOf('Green'), theme.colorScheme.onSurface);
      expect(ringOf('Blue'), Colors.transparent);
      final check = tester.widget<StrokeIcon>(
        find.descendant(of: swatch('Green'), matching: find.byType(StrokeIcon)),
      );
      expect(check.color, const Color(0xFF131416));
      expect(
        find.descendant(of: swatch('Blue'), matching: find.byType(StrokeIcon)),
        findsNothing,
      );
    });

    testWidgets('Mono is one choice with no strength: the control then only '
        'changes what the row shows', (tester) async {
      final container = await pumpSettings(tester);
      AccentPick pick() => container.read(displayPreferencesProvider).accent;
      await tester.tap(swatch('Mono'));
      await tester.pumpAndSettle();
      expect(pick(), AccentPick.mono);
      expect(isSelected(tester, swatch('Mono')), isTrue);
      expect(isSelected(tester, swatch('Green')), isFalse);
      expect(discOf(tester, 'Mono'), const Color(0xFF8E8E8E));
      expect(
        Theme.of(tester.element(swatch('Mono'))).colorScheme.primary,
        const Color(0xFF8E8E8E),
      );

      await tester.tap(find.text('Vivid'));
      await tester.pumpAndSettle();
      expect(pick(), AccentPick.mono);
      expect(isSelected(tester, find.text('Vivid')), isTrue);
      expect(swatch('Violet'), findsOneWidget);

      await tester.tap(swatch('Violet'));
      await tester.pumpAndSettle();
      expect(pick(), const AccentPick(AccentHue.mauve, AccentStrength.vivid));
      expect(isSelected(tester, swatch('Mono')), isFalse);
    });

    testWidgets('light shows the light values and no help line; every '
        'swatch is a 48 dp target', (tester) async {
      final container = await pumpSettings(tester);
      container
          .read(displayPreferencesProvider.notifier)
          .setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(discOf(tester, 'Green'), const Color(0xFFBCECC8));
      expect(discOf(tester, 'Mono'), const Color(0xFFC6C6C6));
      expect(find.textContaining('look the same'), findsNothing);
      await tester.tap(find.text('Soft'));
      await tester.pumpAndSettle();
      expect(discOf(tester, 'Green'), const Color(0xFFDBF5E2));
      await tester.tap(find.text('Vivid'));
      await tester.pumpAndSettle();
      expect(discOf(tester, 'Green'), const Color(0xFF48B264));
      final check = tester.widget<StrokeIcon>(
        find.descendant(of: swatch('Green'), matching: find.byType(StrokeIcon)),
      );
      expect(check.color, const Color(0xFFFFFFFF));
      for (final name in ['Violet', 'Blue', 'Mono']) {
        final size = tester.getSize(swatch(name));
        expect(size.width, greaterThanOrEqualTo(48), reason: name);
        expect(size.height, greaterThanOrEqualTo(48), reason: name);
      }
    });
  });
}
