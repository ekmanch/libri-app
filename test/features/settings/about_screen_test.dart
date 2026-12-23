import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/features/settings/about_screen.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:library_app/widgets/libri_logo.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('says how many larger covers are on the phone', (tester) async {
    await pumpApp(tester, const AboutScreen());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(find.text('Larger covers'), findsOneWidget);
    expect(find.text('0 on this phone'), findsOneWidget);
  });

  test('the larger covers line counts, sizes and times', () {
    expect(
      AboutScreen.largeCoversLine((files: 412, bytes: 96300000, last: null)),
      '412 on this phone · 96.3 MB',
    );
    expect(
      AboutScreen.largeCoversLine((
        files: 1104,
        bytes: 187300000,
        last: (
          wanted: 1104,
          fetched: 692,
          took: const Duration(minutes: 3, seconds: 12),
        ),
      )),
      '1104 of 1104 on this phone · 187.3 MB\nLast run: 692 in 3 min 12 s',
    );
    expect(
      AboutScreen.largeCoversLine((
        files: 3,
        bytes: 400000,
        last: (wanted: 9, fetched: 0, took: Duration.zero),
      )),
      '3 of 9 on this phone · 400 KB',
    );
  });

  testWidgets('shows the icon, the name, the version and build, and the '
      'licenses row', (tester) async {
    await pumpApp(tester, const AboutScreen());
    expect(find.text('About'), findsOneWidget);
    expect(find.byType(LibriLogo), findsOneWidget);
    expect(find.text('Libri'), findsOneWidget);
    expect(find.text('Version 0.1.0 (build 1)'), findsOneWidget);
    // The copyright line sits right under the version, as muted and smaller.
    const copyright = '© 2026 Christian Ekman. All rights reserved.';
    final line = tester.widget<Text>(find.text(copyright));
    final version = tester.widget<Text>(find.text('Version 0.1.0 (build 1)'));
    expect(line.style!.fontSize, 13.5);
    expect(line.style!.color, version.style!.color);
    expect(
      tester.getTopLeft(find.text(copyright)).dy -
          tester.getBottomLeft(find.text('Version 0.1.0 (build 1)')).dy,
      6,
    );
    expect(find.text('APP'), findsOneWidget);
    expect(find.text('Open-source licenses'), findsOneWidget);
    expect(find.text('DATA SOURCES'), findsOneWidget);
  });

  testWidgets('credits every lookup source, TMDB with its logo and sentence', (
    tester,
  ) async {
    await pumpApp(tester, const AboutScreen());
    for (final name in [
      'TMDB',
      'IGDB',
      'Apple Books',
      'Open Library',
      'Google Books',
      'Deezer',
      'AniList',
      'Wikidata',
    ]) {
      await tester.scrollUntilVisible(find.text(name), 200);
      // The rows at the new place are built before the next search drags
      // on, which would otherwise pass the row it is looking for.
      await tester.pump();
      expect(find.text(name), findsOneWidget, reason: name);
      expect(find.bySemanticsLabel('$name, opens website'), findsOneWidget);
    }
    // Wikipedia is not a source, so it is not credited; Wikidata is, last.
    expect(find.text('Wikipedia'), findsNothing);
    expect(
      find.text('Books: which series a book belongs to, and its number.'),
      findsOneWidget,
    );
    expect(dataSources.last.name, 'Wikidata');
    await tester.scrollUntilVisible(find.text('TMDB'), -200);
    expect(
      find.textContaining(
        'This product uses the TMDB API but is not endorsed or certified '
        'by TMDB.',
      ),
      findsOneWidget,
    );
    final logo = tester.widget<Image>(find.byType(Image).first);
    expect((logo.image as AssetImage).assetName, 'assets/logos/tmdb/tmdb.png');
    expect(logo.height, 13);
  });

  testWidgets('Deezer shows its logo, the white wordmark on the dark theme '
      'and the black one on the light theme', (tester) async {
    String deezerLogo() {
      final images = tester
          .widgetList<Image>(find.byType(Image))
          .map((i) => (i.image as AssetImage).assetName);
      return images.singleWhere((name) => name.contains('deezer'));
    }

    await pumpApp(tester, const AboutScreen());
    await tester.scrollUntilVisible(find.text('Deezer'), 200);
    expect(deezerLogo(), 'assets/logos/deezer/deezer_on_dark.png');
    await pumpApp(
      tester,
      Theme(
        data: buildTheme(brightness: Brightness.light),
        child: const AboutScreen(),
      ),
    );
    await tester.scrollUntilVisible(find.text('Deezer'), 200);
    expect(deezerLogo(), 'assets/logos/deezer/deezer.png');
  });

  testWidgets('tapping a source opens its website', (tester) async {
    final opened = <Uri>[];
    await pumpApp(tester, AboutScreen(openUrl: (url) async => opened.add(url)));
    await tester.tap(find.text('TMDB'));
    await tester.scrollUntilVisible(find.text('AniList'), 200);
    await tester.ensureVisible(find.text('AniList'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AniList'));
    expect(opened.map((u) => u.toString()), [
      'https://www.themoviedb.org',
      'https://anilist.co',
    ]);
  });

  testWidgets('Open-source licenses opens the license page', (tester) async {
    await pumpApp(tester, const AboutScreen());
    await tester.tap(find.text('Open-source licenses'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Version 0.1.0'), findsOneWidget);
    // The legalese: under the version, above "Powered by Flutter".
    const copyright = '© 2026 Christian Ekman. All rights reserved.';
    final at = tester.getCenter(find.text(copyright)).dy;
    expect(at, greaterThan(tester.getCenter(find.text('Version 0.1.0')).dy));
    expect(at, lessThan(tester.getCenter(find.text('Powered by Flutter')).dy));
  });

  testWidgets('the light theme and a large text size render without '
      'overflow', (tester) async {
    await pumpApp(
      tester,
      Theme(
        data: buildTheme(brightness: Brightness.light),
        child: const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: AboutScreen(),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('AniList'), 200);
    expect(tester.takeException(), isNull);
  });
}
