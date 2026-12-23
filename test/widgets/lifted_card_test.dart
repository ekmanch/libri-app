import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:library_app/widgets/lifted_card.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Brightness brightness, {
    VoidCallback? onTap,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(brightness: brightness),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: LiftedCard(
            radius: 20,
            onTap: onTap,
            child: const SizedBox(height: 72, width: double.infinity),
          ),
        ),
      ),
    ),
  );

  Material face(WidgetTester tester) => tester.widget<Material>(
    find.descendant(
      of: find.byType(LiftedCard),
      matching: find.byType(Material),
    ),
  );

  BorderSide edge(WidgetTester tester) =>
      (face(tester).shape! as RoundedRectangleBorder).side;

  BoxDecoration lift(WidgetTester tester) =>
      tester
              .widget<DecoratedBox>(
                find
                    .descendant(
                      of: find.byType(LiftedCard),
                      matching: find.byType(DecoratedBox),
                    )
                    .first,
              )
              .decoration
          as BoxDecoration;

  // The desktop's values (lifted_card in libri-kde's src/theme.rs).
  testWidgets('light: white, a dark hairline and a soft shadow', (
    tester,
  ) async {
    await pump(tester, Brightness.light);
    expect(face(tester).color, const Color(0xFFFFFFFF));
    // rgba(20,22,28,0.08), 1 px.
    expect(edge(tester).color.toARGB32(), 0x1414161C);
    expect(edge(tester).width, 1);
    final shadow = lift(tester).boxShadow!.single;
    // 0 4px 14px rgba(20,22,28,0.10).
    expect(shadow.color.toARGB32(), 0x1A14161C);
    expect(shadow.offset, const Offset(0, 4));
    expect(shadow.blurRadius, 14);
  });

  testWidgets('dark: the page 3 % toward white, a light hairline and a deeper '
      'shadow', (tester) async {
    await pump(tester, Brightness.dark);
    final page = buildTheme(brightness: Brightness.dark)
        .scaffoldBackgroundColor;
    expect(page, const Color(0xFF131416));
    expect(face(tester).color, const Color(0xFF1A1B1D));
    expect(
      Color.lerp(page, const Color(0xFFFFFFFF), 0.03)!.toARGB32(),
      0xFF1A1B1D,
    );
    // rgba(255,255,255,0.08), 1 px.
    expect(edge(tester).color.toARGB32(), 0x14FFFFFF);
    expect(edge(tester).width, 1);
    final shadow = lift(tester).boxShadow!.single;
    // 0 6px 18px rgba(0,0,0,0.45).
    expect(shadow.color.toARGB32(), 0x73000000);
    expect(shadow.offset, const Offset(0, 6));
    expect(shadow.blurRadius, 18);
  });

  testWidgets('the shadow never shows past the room asked for', (tester) async {
    for (final colors in [LibraryColors.light, LibraryColors.dark]) {
      for (final shadow in colors.liftedCardShadow) {
        final reach = LiftedCard.shadowReach;
        expect(
          shadow.blurRadius - shadow.offset.dx,
          lessThanOrEqualTo(reach.left),
        );
        expect(
          shadow.blurRadius + shadow.offset.dx,
          lessThanOrEqualTo(reach.right),
        );
        expect(
          shadow.blurRadius - shadow.offset.dy,
          lessThanOrEqualTo(reach.top),
        );
        expect(
          shadow.blurRadius + shadow.offset.dy,
          lessThanOrEqualTo(reach.bottom),
        );
      }
    }
  });

  testWidgets('a tap anywhere on the card', (tester) async {
    var taps = 0;
    await pump(tester, Brightness.dark, onTap: () => taps++);
    await tester.tap(find.byType(LiftedCard));
    expect(taps, 1);
  });
}
