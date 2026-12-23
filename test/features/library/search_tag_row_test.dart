import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/features/library/library_search.dart';
import 'package:library_app/features/library/search_results.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // The colors of "#", the name and the count on each chip, in that order.
  List<Color?> inks(WidgetTester tester, String plain) {
    final rich = tester.widget<RichText>(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText() == plain,
      ),
    );
    final colors = <Color?>[];
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text != null) {
        colors.add(span.style?.color ?? rich.text.style?.color);
      }
      return true;
    });
    return colors;
  }

  Future<void> pump(
    WidgetTester tester,
    Brightness brightness,
    AccentPick pick,
  ) => tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(brightness: brightness, accent: pick),
      home: Scaffold(
        body: SearchTagRow(
          tags: const [
            TagMatch('classic', 79, picked: true),
            TagMatch('noir', 4),
          ],
          onTap: (_) {},
        ),
      ),
    ),
  );

  testWidgets('on the picked chip the #, the name and the count are the '
      'selection\'s ink: white on a light Vivid pick', (tester) async {
    await pump(
      tester,
      Brightness.light,
      const AccentPick(AccentHue.peach, AccentStrength.vivid),
    );
    const white = Color(0xFFFFFFFF);
    expect(inks(tester, '#classic  79'), [white, white, white]);
    // A chip not picked keeps the gray hash and the muted count.
    expect(inks(tester, '#noir  4'), [
      LibraryColors.light.tagHash,
      const Color(0xFF17181B),
      LibraryColors.light.muted,
    ]);
  });

  testWidgets('light Pastel writes them in the dark ink, dark in the main '
      'text color', (tester) async {
    await pump(tester, Brightness.light, AccentPick.defaultPick);
    const ink = Color(0xFF1F2328);
    expect(inks(tester, '#classic  79'), [ink, ink, ink]);
    await pump(tester, Brightness.dark, AccentPick.defaultPick);
    // The theme change is animated.
    await tester.pumpAndSettle();
    const text = Color(0xFFEEF0F2);
    expect(inks(tester, '#classic  79'), [text, text, text]);
  });
}
