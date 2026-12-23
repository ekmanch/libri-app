// Captures the states the phone walk in design/screens.md could not reach
// read-only: the splash and the first run, the sync banners and dialogs,
// the empty states and the loading skeleton. Writes
// design/screenshots/<area>/<name>-dark.png and -light.png (git-ignored)
// at the phone's 1080 x 2340 px (360 x 780 dp at 3x), like the device
// captures there. Fixture data and fakes only. Run on the Linux dev target:
//
//   tool/test_headless.sh integration_test/design_captures_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/data/sync/sync_status.dart';
import 'package:library_app/dev/fake_github_api.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/dev/linked_albums.dart';
import 'package:library_app/features/first_run/first_run_flow.dart';
import 'package:library_app/features/library/coming_soon_screen.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/features/sync/sync_state.dart';
import 'package:library_app/main.dart';
import 'package:library_app/widgets/underline_tabs.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps the whole app, including dialogs in the root overlay.
final _root = GlobalKey();

const _latency = Duration(milliseconds: 300);

String _fixtureText() =>
    File(FixtureLibraryRepository.assetPath).readAsStringSync();

/// The fixture after [change], as the repository's file.
FixtureLibraryRepository _library(void Function(Map<String, Object?>) change) {
  final json = jsonDecode(_fixtureText()) as Map<String, Object?>;
  change(json);
  final text = jsonEncode(json);
  return FixtureLibraryRepository(loadJson: () async => text);
}

List<Map<String, Object?>> _maps(Object? list) =>
    (list! as List).cast<Map<String, Object?>>();

Override _gitHub() {
  final github = FakeGitHubApi.demo(_fixtureText(), latency: _latency);
  return gitHubApiFactoryProvider.overrideWithValue(
    ({required token, required repository}) => github,
  );
}

final _syncedRecently = syncStatusProvider.overrideWithValue(
  AsyncValue.data(
    SyncStatus(lastSynced: DateTime.now().subtract(const Duration(minutes: 3))),
  ),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    final theme = mode.name;

    Future<void> capture(String name) async {
      final boundary =
          _root.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('design/screenshots/$name-$theme.png');
      await file.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      debugPrint('Wrote ${file.path}');
    }

    /// Pumps the app in this pass's theme. With [settle] false only the
    /// first frames are pumped (the splash, which leaves on a timer).
    Future<ProviderContainer> pumpApp(
      WidgetTester tester, {
      List<Override> overrides = const [],
      FixtureLibraryRepository? repository,
      bool settle = true,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...fakeLookupOverrides(),
            libraryRepositoryProvider.overrideWithValue(
              repository ??
                  FixtureLibraryRepository(loadJson: linkedFixtureJson),
            ),
            ...overrides,
          ],
          child: RepaintBoundary(key: _root, child: const LibraryApp()),
        ),
      );
      await tester.pump();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LibraryApp)),
      );
      container.read(displayPreferencesProvider.notifier).setThemeMode(mode);
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        // Past the theme's cross-fade, short of the splash's own timer.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
      return container;
    }

    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    Future<void> openConnection(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Library source'), 300);
      await tester.pumpAndSettle();
      await tapText(tester, 'Library source');
    }

    testWidgets('$theme: splash', (tester) async {
      await pumpApp(
        tester,
        overrides: [
          initialConnectionProvider.overrideWithValue(
            LibraryConnection.disconnected,
          ),
        ],
        settle: false,
      );
      await capture('system/splash');
      await tester.pump(FirstRunFlow.splashDuration);
      await tester.pumpAndSettle();
    });

    testWidgets('$theme: banners, conflict, disconnect and first run', (
      tester,
    ) async {
      final container = await pumpApp(
        tester,
        overrides: [_syncedRecently, _gitHub()],
      );
      final banners = container.read(syncBannerProvider.notifier);
      for (final (banner, name) in [
        (SyncBanner.saving, 'saving'),
        (SyncBanner.offline, 'offline'),
        (SyncBanner.couldNotSave, 'failed'),
        (SyncBanner.tokenProblem, 'token'),
      ]) {
        banners.show(banner);
        await tester.pumpAndSettle();
        await capture('system/banner-$name');
      }
      banners.show(SyncBanner.conflict);
      await tester.pumpAndSettle();
      await tapText(tester, 'Choose');
      await capture('system/conflict-dialog');
      await tapText(tester, 'Decide later');
      banners.clear();
      await tester.pumpAndSettle();

      await openConnection(tester);
      await tapText(tester, 'Disconnect');
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Disconnect'),
        ),
      );
      await tester.pumpAndSettle();
      await capture('system/keep-library-dialog');
      await tapText(tester, 'Delete it from this phone');
      await capture('system/first-run-welcome');
      await tapText(tester, 'Get started');
      await capture('system/first-run-connect');
      await tester.enterText(find.byType(TextField).last, 'github_pat_example');
      await tester.pumpAndSettle();
      await capture('system/first-run-connect-filled');
    });

    testWidgets('$theme: not connected and which library', (tester) async {
      await pumpApp(
        tester,
        overrides: [
          initialConnectionProvider.overrideWithValue(
            const LibraryConnection(connected: false, keptLocally: true),
          ),
          _gitHub(),
        ],
      );
      await openConnection(tester);
      await capture('system/connection-not-connected');
      await tapText(tester, 'Connect to GitHub');
      await tester.enterText(find.byType(TextField).last, 'github_pat_example');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Connect'));
      await tester.pump(_latency * 2);
      await tester.pumpAndSettle();
      await tester.pump(_latency * 2);
      await tester.pumpAndSettle();
      await tapText(tester, 'Continue');
      await tapText(tester, 'Use a file I already have');
      await tester.tap(find.text('Continue'));
      await tester.pump(_latency * 8);
      await tester.pumpAndSettle();
      await tapText(tester, 'backup/library-2025.json');
      await tapText(tester, 'Use this file');
      await capture('system/which-library-dialog');
      await tapText(tester, 'Cancel');
    });

    testWidgets('$theme: token expiry dialog', (tester) async {
      await pumpApp(
        tester,
        overrides: [
          _syncedRecently,
          _gitHub(),
          initialConnectionProvider.overrideWithValue(
            LibraryConnection(
              connected: true,
              tokenExpires: DateTime.now().add(const Duration(days: 6)),
            ),
          ),
        ],
      );
      await capture('system/token-expiry-dialog');
      await tapText(tester, 'Later');
    });

    testWidgets('$theme: library skeleton', (tester) async {
      final never = Completer<String>();
      await pumpApp(
        tester,
        repository: FixtureLibraryRepository(loadJson: () => never.future),
      );
      await capture('system/library-skeleton');
    });

    testWidgets('$theme: empty library and empty Coming soon tab', (
      tester,
    ) async {
      await pumpApp(
        tester,
        repository: _library((json) {
          json['entries'] = <Object?>[];
          json['plans'] = <Object?>[];
        }),
      );
      await capture('library/empty-library');
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const ComingSoonScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Discover').first);
      await tester.pumpAndSettle();
      expect(find.text(ComingSoonScreen.emptyDiscover), findsOneWidget);
      await capture('coming-soon/empty-discover-tab');
    });

    testWidgets('$theme: empty type', (tester) async {
      await pumpApp(
        tester,
        repository: _library((json) {
          bool anime(Object? id) => (id! as String).startsWith('anime/');
          json['entries'] = _maps(json['entries'])
              .where((e) => e['type'] != 'anime')
              .toList();
          for (final plan in _maps(json['plans'])) {
            plan['items'] = _maps(plan['items'])
                .where((i) => !anime(i['entry']))
                .toList();
          }
        }),
      );
      final chip = find.widgetWithText(ScrollingTab, 'Anime');
      await tester.dragUntilVisible(
        chip,
        find.byWidgetPredicate(
          (w) => w is ListView && w.scrollDirection == Axis.horizontal,
        ),
        const Offset(-80, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.text('No anime yet'), findsOneWidget);
      await capture('library/empty-type');
    });

    testWidgets('$theme: no plans', (tester) async {
      await pumpApp(
        tester,
        repository: _library((json) => json['plans'] = <Object?>[]),
      );
      await tapText(tester, 'Plans');
      expect(find.text('No plans yet'), findsOneWidget);
      await capture('plans/plans-list-empty');
    });

    testWidgets('$theme: empty plan', (tester) async {
      await pumpApp(
        tester,
        repository: _library(
          (json) => (json['plans']! as List).insert(0, {
            'id': 'road-trip-2027',
            'name': 'Road trip',
            'year': 2027,
            'tags': <String>[],
            'timeline': false,
            'seasonal_theme': false,
            'started': false,
            'items': <Object?>[],
          }),
        ),
      );
      await tapText(tester, 'Plans');
      await tester.tap(find.textContaining('Road trip').first);
      await tester.pumpAndSettle();
      expect(find.text('Nothing in this plan yet'), findsOneWidget);
      await capture('plans/plan-empty');
    });
  }
}
