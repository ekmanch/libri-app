import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const strengths = AccentStrength.values;
  final picks = [
    for (final hue in AccentHue.values)
      for (final strength in strengths) AccentPick(hue, strength),
    AccentPick.mono,
  ];
  AccentColors of(Brightness brightness, AccentPick pick, {Color? seasonal}) =>
      buildTheme(
        brightness: brightness,
        accent: pick,
        seasonal: seasonal,
      ).extension<AccentColors>()!;

  test('a pick has a stable id that reads back', () {
    final ids = picks.map((p) => p.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(ids, hasLength(22));
    for (final pick in picks) {
      expect(AccentPick.fromId(pick.id), pick, reason: pick.id);
    }
    expect(
      const AccentPick(AccentHue.green, AccentStrength.pastel).id,
      'pastel-green',
    );
    // A Vivid pick is stored under the color's one name, not "amber".
    expect(
      const AccentPick(AccentHue.peach, AccentStrength.vivid).id,
      'vivid-peach',
    );
    expect(AccentPick.mono.id, 'mono');
    expect(AccentPick.mono.isMono, isTrue);
    expect(AccentPick.defaultPick.id, 'pastel-green');
  });

  test('an id of the older picker becomes the Pastel of its closest color; '
      'anything unknown is Pastel Green', () {
    const closest = {
      'vivid/Violet': AccentHue.mauve,
      'pastel/Mauve': AccentHue.mauve,
      'pastel/Lavender': AccentHue.mauve,
      'vivid/Hot pink': AccentHue.rose,
      'pastel/Pink': AccentHue.rose,
      'pastel/Flamingo': AccentHue.rose,
      'pastel/Rosewater': AccentHue.rose,
      'pastel/Red': AccentHue.rose,
      'vivid/Amber': AccentHue.peach,
      'pastel/Peach': AccentHue.peach,
      'pastel/Beige': AccentHue.beige,
      'vivid/Green': AccentHue.green,
      'pastel/Green': AccentHue.green,
      'pastel/Sky': AccentHue.teal,
      'pastel/Teal': AccentHue.teal,
      'vivid/Blue': AccentHue.blue,
      'pastel/Blue': AccentHue.blue,
    };
    closest.forEach((id, hue) {
      expect(
        AccentPick.fromId(id),
        AccentPick(hue, AccentStrength.pastel),
        reason: id,
      );
    });
    for (final unknown in ['vivid/Plaid', 'nope', 'loud-green', '', 7, null]) {
      expect(
        AccentPick.fromId(unknown),
        AccentPick.defaultPick,
        reason: '$unknown',
      );
    }
  });

  test('the table: light as picked, dark with Soft and Pastel alike', () {
    // Light Soft, Light Pastel, Light Vivid, Dark Pastel, Dark Vivid.
    const table = {
      AccentHue.mauve: [0xECE3FC, 0xDBCAF9, 0x9970F7, 0xCBA6F7, 0xAE8DF9],
      AccentHue.rose: [0xFBE3EC, 0xF7CADB, 0xE85E8D, 0xF2A7C3, 0xED7FA4],
      AccentHue.peach: [0xFCE7DA, 0xF9D1B9, 0xF49829, 0xFBC19D, 0xF6AD55],
      AccentHue.beige: [0xFAF0D5, 0xF6E2B0, 0xEBAE33, 0xF9E2AF, 0xEFBF5D],
      AccentHue.green: [0xDBF5E2, 0xBCECC8, 0x48B264, 0xA6E3A1, 0x6DC284],
      AccentHue.teal: [0xDBF3F1, 0xBCE8E4, 0x30AEA6, 0x94E2D5, 0x5BBFB8],
      AccentHue.blue: [0xDCE8FC, 0xBED4F9, 0x4C88F7, 0x89B4FA, 0x71A0F9],
    };
    expect(table.keys, AccentHue.values);
    int rgb(AccentPick pick, Brightness brightness) =>
        accentFor(pick, brightness).accent.toARGB32() & 0xFFFFFF;
    table.forEach((hue, row) {
      for (final (i, strength) in strengths.indexed) {
        final pick = AccentPick(hue, strength);
        expect(rgb(pick, Brightness.light), row[i], reason: pick.id);
        expect(
          rgb(pick, Brightness.dark),
          strength == AccentStrength.vivid ? row[4] : row[3],
          reason: pick.id,
        );
      }
    });
    expect(rgb(AccentPick.mono, Brightness.light), 0xC6C6C6);
    expect(rgb(AccentPick.mono, Brightness.dark), 0x8E8E8E);
  });

  test('on the accent: dark ink on light, white on a light Vivid, the page '
      'color on dark', () {
    for (final pick in picks) {
      final vivid = !pick.isMono && pick.strength == AccentStrength.vivid;
      expect(
        accentFor(pick, Brightness.light).onAccent,
        vivid ? const Color(0xFFFFFFFF) : const Color(0xFF1F2328),
        reason: pick.id,
      );
      expect(
        accentFor(pick, Brightness.dark).onAccent,
        const Color(0xFF131416),
        reason: pick.id,
      );
    }
  });

  test('the accent names: Violet, Pink, Amber and Gold at Vivid', () {
    String names(AccentStrength strength) =>
        AccentHue.values.map((h) => h.labelAt(strength)).join(' ');
    expect(
      names(AccentStrength.soft),
      'Mauve Rose Peach Beige Green Teal Blue',
    );
    expect(names(AccentStrength.pastel), names(AccentStrength.soft));
    expect(
      names(AccentStrength.vivid),
      'Violet Pink Amber Gold Green Teal Blue',
    );
  });

  test('one color for every accent element, in every theme and pick', () {
    const on = {WidgetState.selected};
    for (final brightness in Brightness.values) {
      for (final pick in picks) {
        final reason = '${brightness.name} ${pick.id}';
        final expected = accentFor(pick, brightness);
        final theme = buildTheme(brightness: brightness, accent: pick);
        final accent = theme.extension<AccentColors>()!;
        final scheme = theme.colorScheme;
        expect(accent.accent, expected.accent, reason: reason);
        expect(accent.onAccent, expected.onAccent, reason: reason);
        expect(scheme.primary, expected.accent, reason: reason);
        expect(scheme.primaryContainer, expected.accent, reason: reason);
        expect(scheme.onPrimary, expected.onAccent, reason: reason);
        expect(scheme.onPrimaryContainer, expected.onAccent, reason: reason);
        // Progress bars and spinners have their own token, the accent
        // for now.
        expect(expected.progress, expected.accent, reason: reason);
        expect(accent.progress, expected.progress, reason: reason);
        expect(
          theme.progressIndicatorTheme.color,
          expected.progress,
          reason: reason,
        );
        expect(
          theme.switchTheme.trackColor!.resolve(on),
          expected.accent,
          reason: reason,
        );
        expect(
          theme.switchTheme.thumbColor!.resolve(on),
          expected.onAccent,
          reason: reason,
        );
        expect(
          theme.floatingActionButtonTheme.backgroundColor,
          expected.accent,
          reason: reason,
        );
        expect(
          theme.floatingActionButtonTheme.foregroundColor,
          expected.onAccent,
          reason: reason,
        );
        expect(
          theme.inputDecorationTheme.focusedBorder!.borderSide.color,
          expected.accent,
          reason: reason,
        );
      }
    }
  });

  test('dark: the accent is a text color too, selections are gray', () {
    final accent = of(Brightness.dark, AccentPick.defaultPick);
    expect(accent.accent, const Color(0xFFA6E3A1));
    expect(accent.link, accent.accent);
    expect(accent.selection, LibraryColors.dark.selectedFill);
    expect(accent.onSelection, const Color(0xFFEEF0F2));
    expect(accent.tickShadow, isEmpty);
    expect(accent.boxFill, const Color(0x00000000));
  });

  test('light: selections wear the accent, text stays neutral', () {
    final accent = of(Brightness.light, AccentPick.defaultPick);
    expect(accent.accent, const Color(0xFFBCECC8));
    expect(accent.selection, accent.accent);
    expect(accent.onSelection, const Color(0xFF1F2328));
    expect(accent.link, const Color(0xFF2F343B));
    expect(accent.tickShadow, isNotEmpty);
    expect(accent.boxFill, const Color(0xFFFFFFFF));
    // A Vivid selection is written in white, as a Vivid button is.
    final vivid = of(
      Brightness.light,
      const AccentPick(AccentHue.peach, AccentStrength.vivid),
    );
    expect(vivid.selection, const Color(0xFFF49829));
    expect(vivid.onSelection, const Color(0xFFFFFFFF));
    expect(vivid.link, const Color(0xFF2F343B));
  });

  test('a switch that is off is the same gray whatever the accent', () {
    const off = <WidgetState>{};
    final light = buildTheme(brightness: Brightness.light);
    expect(
      light.switchTheme.trackColor!.resolve(off),
      LibraryColors.light.rail,
    );
    expect(
      light.switchTheme.thumbColor!.resolve(off),
      LibraryColors.light.muted,
    );
  });

  test('light type colors are bright fills; dark ones are unchanged', () {
    const light = LibraryColors.light, dark = LibraryColors.dark;
    expect(light.typeColorsAreFills, isTrue);
    expect(dark.typeColorsAreFills, isFalse);
    expect(light.movies, const Color(0xFFFFC400));
    expect(light.shows, const Color(0xFF0A84FF));
    expect(light.books, const Color(0xFF34C759));
    expect(light.games, const Color(0xFFFF5A4F));
    expect(light.anime, const Color(0xFFF74F9E));
    expect(light.music, const Color(0xFFAF52DE));
    expect(dark.movies, const Color(0xFFF2B544));
    expect(dark.music, const Color(0xFFC4A7FF));
    // A heading in a type's list: the type color on dark, gray on light.
    expect(light.typeHeading(MediaType.movies), light.muted);
    expect(dark.typeHeading(MediaType.movies), dark.movies);
    // Covers are lifted on light only, small ones by the smaller shadow.
    expect(dark.coverShadowFor(40), isEmpty);
    expect(light.coverShadowFor(40), light.smallCoverShadow);
    expect(light.coverShadowFor(110), light.coverShadow);
  });

  test('a seasonal color leaves the tint at the picked accent', () {
    for (final brightness in Brightness.values) {
      final plain = of(brightness, AccentPick.defaultPick);
      expect(plain.tint, plain.accent);
      expect(plain.onTint, plain.onAccent);
      final seasonal = of(
        brightness,
        AccentPick.defaultPick,
        seasonal: SeasonalAccents.christmas,
      );
      expect(seasonal.accent, SeasonalAccents.christmas);
      expect(seasonal.tint, plain.accent);
      expect(seasonal.onTint, plain.onAccent);
    }
  });

  test('a seasonal color replaces the accent, light too', () {
    final theme = buildTheme(
      brightness: Brightness.light,
      seasonal: SeasonalAccents.halloween,
    );
    expect(theme.colorScheme.primary, SeasonalAccents.halloween);
    expect(theme.colorScheme.primaryContainer, SeasonalAccents.halloween);
    final accent = theme.extension<AccentColors>()!;
    expect(accent.accent, SeasonalAccents.halloween);
    // One dark ink: the same as on a picked Soft or Pastel accent.
    expect(accent.onAccent, const Color(0xFF1F2328));
    expect(accent.link, SeasonalAccents.halloween);
    expect(accent.selection, LibraryColors.light.selectedFill);
    expect(accent.onSelection, const Color(0xFF17181B));
  });

  test('titles are Figtree ExtraBold, tightened; body is Figtree', () {
    final theme = buildTheme(brightness: Brightness.dark);
    for (final style in [
      theme.textTheme.headlineLarge,
      theme.textTheme.headlineMedium,
      theme.textTheme.headlineSmall,
      theme.textTheme.titleLarge,
    ]) {
      expect(style?.fontFamily, 'Figtree');
      expect(style?.fontWeight, FontWeight.w800);
      expect(style?.letterSpacing, -0.03 * style!.fontSize!);
    }
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Figtree');
    expect(theme.textTheme.bodyMedium?.fontWeight, isNot(FontWeight.w800));
    expect(theme.textTheme.headlineLarge?.fontSize, 34);
  });
}
