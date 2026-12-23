// Theme for Libri.
//
// Colors and fonts come from the design file
// (libri-design/libri-phone.figcraft) and docs/DESIGN.md. Widgets read colors from Theme.of(context) or from
// LibraryColors.of(context), never from literals.
//
// Accent mapping. The stored accent is one [AccentPick]: a color at a
// strength, or Mono. [accentFor] is the one place that turns a pick and a
// theme into the accent, the color of what is drawn on it and the color of
// progress bars and spinners; the desktop
// app (`libri-kde`) has the same table, keep them identical.
//
// One color everywhere: the "+" button, main buttons, chosen chips, the
// picked rating, the line under the selected tab, radios, check marks,
// ticked boxes, status dots, a switch that is on, focus outlines and
// selection rings are all [AccentColors.accent], and text and icons on it
// are [AccentColors.onAccent]. Progress bars and spinners read their own
// token, [AccentColors.progress], which equals the accent for now.
//
// Dark: the accent is a text color and an icon color too. Light (the
// Library "Light theme, the rule" note): colors are fills, text is neutral,
// so links and icons that wear the accent on dark are dark gray
// ([AccentColors.link]), and a selection that is gray on dark is the accent
// ([AccentColors.selection]).
// In Material terms:
//   colorScheme.primary and primaryContainer     = the accent
//   colorScheme.onPrimary and onPrimaryContainer = the color on it
// Text and icons never read colorScheme.primary; they read
// AccentColors.of(context).link.
//
// One font is bundled: Figtree (Regular, Italic, Medium, SemiBold, Bold,
// ExtraBold) in assets/fonts/, declared in pubspec.yaml. Titles are the
// ExtraBold cut, tightened a little.

import 'package:material_ui/material_ui.dart';

import '../data/models/media_type.dart';

/// How strong the accent is (Settings › Accent color, "Strength").
enum AccentStrength {
  soft('Soft'),
  pastel('Pastel'),
  vivid('Vivid');

  const AccentStrength(this.label);
  final String label;
}

/// The seven accent colors, in the picker's order. A color has two names:
/// [label] at Soft and Pastel, [vividLabel] at Vivid.
enum AccentHue {
  mauve('Mauve', 'Violet'),
  rose('Rose', 'Pink'),
  peach('Peach', 'Amber'),
  beige('Beige', 'Gold'),
  green('Green', 'Green'),
  teal('Teal', 'Teal'),
  blue('Blue', 'Blue');

  const AccentHue(this.label, this.vividLabel);
  final String label;
  final String vividLabel;

  String labelAt(AccentStrength strength) =>
      strength == AccentStrength.vivid ? vividLabel : label;
}

/// The accent chosen in Settings: one of the [AccentHue]s at a strength, or
/// Mono (gray, no color). One choice, shared by both themes.
@immutable
class AccentPick {
  const AccentPick(AccentHue this.hue, this.strength);
  const AccentPick._mono() : hue = null, strength = AccentStrength.pastel;

  static const mono = AccentPick._mono();

  /// The default for a new install, and for a stored value nobody knows.
  static const defaultPick = AccentPick(AccentHue.green, AccentStrength.pastel);

  /// Null for Mono.
  final AccentHue? hue;

  /// Means nothing for Mono, which has one value per theme.
  final AccentStrength strength;

  bool get isMono => hue == null;

  /// Stable id for device preferences: `pastel-green`, `vivid-peach`,
  /// `mono`. The hue is stored under its Soft and Pastel name.
  String get id => switch (hue) {
    null => 'mono',
    final hue => '${strength.name}-${hue.name}',
  };

  /// Reads [id]. An id of the older picker (`vivid/Hot pink`,
  /// `pastel/Sky`: fifteen colors in a Vivid and a Pastel group) becomes
  /// the Pastel strength of the closest color. Anything else is
  /// [defaultPick].
  static AccentPick fromId(Object? id) {
    if (id is! String) return defaultPick;
    if (id == 'mono') return mono;
    final dash = id.indexOf('-');
    if (dash > 0) {
      for (final strength in AccentStrength.values) {
        if (strength.name != id.substring(0, dash)) continue;
        for (final hue in AccentHue.values) {
          if (hue.name == id.substring(dash + 1)) {
            return AccentPick(hue, strength);
          }
        }
      }
    }
    final slash = id.indexOf('/');
    final legacy = slash < 0 ? null : _legacyHues[id.substring(slash + 1)];
    return legacy == null
        ? defaultPick
        : AccentPick(legacy, AccentStrength.pastel);
  }

  static const _legacyHues = {
    'Violet': AccentHue.mauve,
    'Mauve': AccentHue.mauve,
    'Lavender': AccentHue.mauve,
    'Hot pink': AccentHue.rose,
    'Pink': AccentHue.rose,
    'Flamingo': AccentHue.rose,
    'Rosewater': AccentHue.rose,
    'Red': AccentHue.rose,
    'Peach': AccentHue.peach,
    'Amber': AccentHue.peach,
    'Beige': AccentHue.beige,
    'Green': AccentHue.green,
    'Sky': AccentHue.teal,
    'Teal': AccentHue.teal,
    'Blue': AccentHue.blue,
  };

  @override
  bool operator ==(Object other) =>
      other is AccentPick &&
      other.hue == hue &&
      (hue == null || other.strength == strength);

  @override
  int get hashCode => hue == null ? 0 : Object.hash(hue, strength);

  @override
  String toString() => 'AccentPick($id)';
}

/// One accent color's values: the three light strengths, and the two the
/// dark theme has.
class _HueValues {
  const _HueValues(
    this.lightSoft,
    this.lightPastel,
    this.lightVivid,
    this.darkPastel,
    this.darkVivid,
  );

  final Color lightSoft;
  final Color lightPastel;
  final Color lightVivid;
  final Color darkPastel;
  final Color darkVivid;
}

// The table (the Settings › Settings frame of `libri-phone.figcraft`, 2026-12-08).
const _hueValues = <AccentHue, _HueValues>{
  AccentHue.mauve: _HueValues(
    Color(0xFFECE3FC),
    Color(0xFFDBCAF9),
    Color(0xFF9970F7),
    Color(0xFFCBA6F7),
    Color(0xFFAE8DF9),
  ),
  AccentHue.rose: _HueValues(
    Color(0xFFFBE3EC),
    Color(0xFFF7CADB),
    Color(0xFFE85E8D),
    Color(0xFFF2A7C3),
    Color(0xFFED7FA4),
  ),
  AccentHue.peach: _HueValues(
    Color(0xFFFCE7DA),
    Color(0xFFF9D1B9),
    Color(0xFFF49829),
    Color(0xFFFBC19D),
    Color(0xFFF6AD55),
  ),
  AccentHue.beige: _HueValues(
    Color(0xFFFAF0D5),
    Color(0xFFF6E2B0),
    Color(0xFFEBAE33),
    Color(0xFFF9E2AF),
    Color(0xFFEFBF5D),
  ),
  AccentHue.green: _HueValues(
    Color(0xFFDBF5E2),
    Color(0xFFBCECC8),
    Color(0xFF48B264),
    Color(0xFFA6E3A1),
    Color(0xFF6DC284),
  ),
  AccentHue.teal: _HueValues(
    Color(0xFFDBF3F1),
    Color(0xFFBCE8E4),
    Color(0xFF30AEA6),
    Color(0xFF94E2D5),
    Color(0xFF5BBFB8),
  ),
  AccentHue.blue: _HueValues(
    Color(0xFFDCE8FC),
    Color(0xFFBED4F9),
    Color(0xFF4C88F7),
    Color(0xFF89B4FA),
    Color(0xFF71A0F9),
  ),
};

const _monoLight = Color(0xFFC6C6C6);
const _monoDark = Color(0xFF8E8E8E);
const _onAccentLight = Color(0xFF1F2328);
const _onAccentLightVivid = Color(0xFFFFFFFF);
const _onAccentDark = Color(0xFF131416);

/// The accent of [pick] in the theme with [brightness], and the color of
/// text and icons on it (the design file's `accent/on`). The whole table
/// is read here and nowhere else.
///
/// Light uses the strength as picked. Dark has two strengths: a Soft pick
/// and a Pastel pick both use its Pastel, a Vivid pick its Vivid. Mono has
/// one value per theme.
///
/// `progress` is the color of progress bars and spinners. It is the accent
/// in every pick and theme for now; a stronger shade is a change to
/// [_progressOf] alone.
({Color accent, Color onAccent, Color progress}) accentFor(
  AccentPick pick,
  Brightness brightness,
) {
  final dark = brightness == Brightness.dark;
  final vivid = !pick.isMono && pick.strength == AccentStrength.vivid;
  final onAccent = dark
      ? _onAccentDark
      : (vivid ? _onAccentLightVivid : _onAccentLight);
  final values = _hueValues[pick.hue];
  if (values == null) {
    final mono = dark ? _monoDark : _monoLight;
    return (accent: mono, onAccent: onAccent, progress: _progressOf(mono));
  }
  final accent = switch (pick.strength) {
    AccentStrength.soft => dark ? values.darkPastel : values.lightSoft,
    AccentStrength.pastel => dark ? values.darkPastel : values.lightPastel,
    AccentStrength.vivid => dark ? values.darkVivid : values.lightVivid,
  };
  return (accent: accent, onAccent: onAccent, progress: _progressOf(accent));
}

/// The color of progress bars and spinners for an accent (a picked one or
/// a seasonal one): the accent itself for now.
Color _progressOf(Color accent) => accent;

/// Seasonal accents, used only inside a plan with the seasonal theme on.
class SeasonalAccents {
  static const halloween = Color(0xFFF08A3C);
  static const christmas = Color(0xFF35A56A);
}

/// Font families. Figtree is bundled; the code font falls back to the
/// platform's monospace face (the First run › Create a new library preview).
class AppFonts {
  AppFonts._();
  static const body = 'Figtree';
  static const code = 'monospace';
}

/// The Libri mark (First run › Splash; Welcome): a peach left half with a play
/// triangle and a paper right half with three lines. Fixed colors, the same on
/// both themes.
class BrandColors {
  BrandColors._();
  static const peach = Color(0xFFF8B289);
  static const paper = Color(0xFFEDEEF0);
  static const ink = Color(0xFF232428);
}

/// Motion timings shared by widgets.
class AppMotion {
  /// Anchored popup menus (the view menu, the plan menu, the year chip).
  /// Material's default 300 ms reveal feels sluggish for a small menu, so
  /// they open in 150 ms and close in 100 ms.
  static const menu = AnimationStyle(
    duration: Duration(milliseconds: 150),
    reverseDuration: Duration(milliseconds: 100),
  );

  /// A short list or row sliding to a new position on its own, such as the
  /// chip row returning to All. Quick, but visible, so the move is not a
  /// jump.
  static const slide = Duration(milliseconds: 200);

  /// A pushed screen opening and closing ([QuickPageTransitionsBuilder]).
  /// Flutter's 450 ms made every tap feel slow.
  static const page = Duration(milliseconds: 200);
}

/// Flutter's own Android page transition (the new screen fades and slides
/// in a little from the right; the back gesture peeks at the screen
/// below), only quicker: [AppMotion.page] instead of 450 ms. Used on every
/// platform, so the Linux runs show what the phone does.
class QuickPageTransitionsBuilder extends PredictiveBackPageTransitionsBuilder {
  const QuickPageTransitionsBuilder();

  @override
  Duration get transitionDuration => AppMotion.page;
}

/// Colors that Material's ColorScheme has no slot for.
@immutable
class LibraryColors extends ThemeExtension<LibraryColors> {
  const LibraryColors({
    required this.surfaceHigh,
    required this.dialog,
    required this.divider,
    required this.muted,
    required this.soft,
    required this.placeholder,
    required this.dangerText,
    required this.neutralFill,
    required this.selectedFill,
    required this.navFill,
    required this.navBorder,
    required this.tray,
    required this.trayBorder,
    required this.scrim,
    required this.movies,
    required this.shows,
    required this.books,
    required this.games,
    required this.music,
    required this.anime,
    required this.cardShadow,
    required this.liftedCard,
    required this.liftedCardEdge,
    required this.liftedCardShadow,
    required this.navShadow,
    required this.coverPlaceholders,
    this.coverHighlight = const Color(0x29FFFFFF),
    this.coverShade = const Color(0x6B000000),
    this.onCover = const Color(0xFFFFFFFF),
    this.onCoverMuted = const Color(0xCCFFFFFF),
    this.artistPlaceholders = _artistPlaceholders,
    required this.coverBadge,
    required this.dangerFill,
    required this.success,
    required this.skeleton,
    required this.buttonOutline,
    required this.caution,
    required this.differs,
    required this.track,
    required this.rail,
    required this.typeColorsAreFills,
    required this.dotRing,
    required this.tagHash,
    required this.coverShadow,
    required this.smallCoverShadow,
    required this.coverMark,
    required this.coverMarkShadow,
    required this.coverMarkInk,
    required this.popover,
    required this.popoverBorder,
    required this.popoverDivider,
    required this.popoverScrim,
    this.popoverShadow = const [
      BoxShadow(
        color: Color(0x73000000),
        blurRadius: 32,
        offset: Offset(0, 12),
      ),
    ],
    this.tipShadow = const [
      BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 4)),
    ],
    this.toastShadow = const [
      BoxShadow(color: Color(0x80000000), blurRadius: 18, offset: Offset(0, 6)),
    ],
  });

  /// Raised fill: tag chips, the floating navigation pill, sheet buttons.
  final Color surfaceHigh;
  final Color dialog;
  final Color divider;

  /// Secondary text: subtitles, labels, unselected items.
  final Color muted;

  /// Body text that is softer than the main text: dialog bodies, "About".
  final Color soft;
  final Color placeholder;

  /// Destructive actions: red text only. Buttons use [neutralFill] behind it,
  /// never a red fill, and never sit next to an accent-colored button.
  final Color dangerText;
  final Color neutralFill;

  /// Fill of a selected item in a neutral control: pill tabs, type chips,
  /// the "In progress" status mark.
  final Color selectedFill;

  /// Fill of the floating navigation pill: raised on dark, white on light.
  final Color navFill;

  /// Border of the floating navigation pill; transparent on light.
  final Color navBorder;

  /// A translucent dark well behind a segmented pair or a chip on a plan header
  /// (Plans › Plan checklist): darker than the page on dark, a neutral fill on
  /// light.
  final Color tray;

  /// Hairline around a chip on that tray.
  final Color trayBorder;
  final Color scrim;

  final Color movies;
  final Color shows;
  final Color books;
  final Color games;
  final Color music;
  final Color anime;

  /// Empty on dark (cards use a fill); a soft shadow on light.
  final List<BoxShadow> cardShadow;

  /// A card that sits on a page (the active plan on Home, the Just released
  /// card; the mockup note "Lifted cards" on Library): no gray fill of its
  /// own, but the page color (3 % toward white on dark), a hairline edge
  /// and a shadow. The desktop's values (`lifted_card` in `libri-kde`'s
  /// `src/theme.rs`); keep them identical. Drawn by `LiftedCard` only.
  final Color liftedCard;
  final Color liftedCardEdge;
  final List<BoxShadow> liftedCardShadow;

  /// Shadow under the floating navigation and the "+" button.
  final List<BoxShadow> navShadow;

  /// Base colors of a cover placeholder (the Library "Placeholder covers"
  /// note), in the desktop app's order: the entry's id picks one, so the
  /// order is part of the contract. The same in every theme.
  final List<Color> coverPlaceholders;

  /// The placeholder's highlight at its top-left corner, white at 16%,
  /// fading out.
  final Color coverHighlight;

  /// The placeholder's bottom edge, black at 42%, fading in from the
  /// middle.
  final Color coverShade;

  /// The title written on a placeholder, and the creator under it.
  final Color onCover;
  final Color onCoverMuted;

  /// Fills for an artist's disc with initials, picked from the name. Not
  /// covers: they keep the four colors and the pick they always had.
  final List<Color> artistPlaceholders;

  /// The label over a tile in the cover and photo pickers ("Yours").
  final Color coverBadge;

  /// Fill of an error banner (Library › Sync and errors); the text on it stays
  /// the main color.
  final Color dangerFill;

  /// The "connected" dot (Settings › Library connection).
  final Color success;

  /// Placeholder blocks while the library loads (First run › First load).
  final Color skeleton;

  /// Outline of an outline button (Cancel, Delete, Replace token): a step
  /// lighter than the field outline.
  final Color buttonOutline;

  /// A heads-up that is not an error yet: the key in the amber circle of the
  /// Library › Token expires soon dialog.
  /// Its field is this at 14% alpha.
  final Color caution;

  /// What differs between an album and its possible online match (Entry ›
  /// Album match review), as text.
  final Color differs;

  /// The track of a progress bar.
  final Color track;

  /// A line that is not a divider: a switch that is off, the part of a
  /// plan's timeline still ahead.
  final Color rail;

  /// True on light, where a type color is too bright to read as text
  /// (yellow is 1.6:1 on white) and is only ever a fill: a dot, the line
  /// under a tab, a bar. What dark writes in the type color, light writes
  /// in neutral text beside a dot ([TypeKicker]) or in the heading gray
  /// ([typeHeading]).
  final bool typeColorsAreFills;

  /// Hairline around a type dot that stands alone with no label (the index
  /// rail in results with several types), so yellow does not vanish on
  /// white. Transparent on dark.
  final Color dotRing;

  /// The "#" of a tag: mid gray on light, the text's own color (null) on
  /// dark.
  final Color? tagHash;

  /// Lifts a cover, an artist photo or an album tile off a white page: a
  /// hairline and a soft shadow. Empty on dark.
  final List<BoxShadow> coverShadow;

  /// The same for the small covers in lists.
  final List<BoxShadow> smallCoverShadow;

  /// The marks on a cover, the Done disc and the series badge (`CoverMark`
  /// in `lib/widgets/`): solid white with a ring and a small shadow on
  /// light, so they read on a white cover too. [coverMarkInk] is the color
  /// of the series badge's stack icon and count; null where each keeps its
  /// own. The Done check is [AccentColors.accent] in every theme.
  final Color coverMark;
  final List<BoxShadow> coverMarkShadow;
  final Color? coverMarkInk;

  /// A popover that drops from a card over the page (Library › Home: just
  /// released, opened): its fill, a step above the surface on dark; the
  /// hairline around it and around the card it drops from; the lines
  /// between its rows; and the dim over the page behind, lighter than a
  /// dialog's [scrim] since the page stays readable.
  final Color popover;
  final Color popoverBorder;
  final Color popoverDivider;
  final Color popoverScrim;
  final List<BoxShadow> popoverShadow;

  /// The shadow of a small tooltip in the popover's fill and border (Entry
  /// › Details: movie (rating source, long-press)).
  final List<BoxShadow> tipShadow;

  /// The shadow of the toast over the navigation (Plans › Plan (Christmas,
  /// all tab, removed)), the same in both themes.
  final List<BoxShadow> toastShadow;

  /// The shadow for a cover [width] dp wide: the small one for the covers
  /// in lists, the large one for tiles, headers and grids.
  List<BoxShadow> coverShadowFor(double width) =>
      width < smallCoverBelow ? smallCoverShadow : coverShadow;

  /// Covers narrower than this are the small ones in lists (40 to 56 dp).
  static const smallCoverBelow = 64.0;

  /// The color of a section heading that names a type or is in a type's
  /// list: the type's color on dark, the heading gray on light.
  Color typeHeading(MediaType t) => typeColorsAreFills ? muted : forType(t);

  Color forType(MediaType t) => switch (t) {
    MediaType.movies => movies,
    MediaType.shows => shows,
    MediaType.books => books,
    MediaType.games => games,
    MediaType.music => music,
    MediaType.anime => anime,
  };

  static LibraryColors of(BuildContext context) =>
      Theme.of(context).extension<LibraryColors>()!;

  static const dark = LibraryColors(
    surfaceHigh: Color(0xFF2A2D31),
    dialog: Color(0xFF26292D),
    divider: Color(0xFF26292D),
    muted: Color(0xFFA3A8AE),
    soft: Color(0xFFD0D4D9),
    // 5:1 on the surface, as the Plans › Edit plan hint color (#8A8F96).
    placeholder: Color(0xFF8A8F96),
    dangerText: Color(0xFFFF6B6B),
    neutralFill: Color(0xFF3A3E44),
    selectedFill: Color(0x24FFFFFF),
    navFill: Color(0xFF2A2D31),
    navBorder: Color(0xFF3A3E44),
    tray: Color(0x660A090D),
    trayBorder: Color(0x38FFFFFF),
    scrim: Color(0xCC08090A),
    movies: Color(0xFFF2B544),
    shows: Color(0xFF7FB7FF),
    books: Color(0xFF8FD694),
    games: Color(0xFFFF8F7A),
    music: Color(0xFFC4A7FF),
    anime: Color(0xFFFF8CC1),
    cardShadow: [],
    liftedCard: Color(0xFF1A1B1D),
    liftedCardEdge: Color(0x14FFFFFF),
    liftedCardShadow: [
      BoxShadow(color: Color(0x73000000), blurRadius: 18, offset: Offset(0, 6)),
    ],
    navShadow: [
      BoxShadow(color: Color(0x80000000), blurRadius: 24, offset: Offset(0, 8)),
    ],
    coverPlaceholders: _coverPlaceholders,
    coverBadge: Color(0xD9131416),
    dangerFill: Color(0xFF3A2323),
    success: Color(0xFF8FD694),
    skeleton: Color(0xFF1D1F22),
    buttonOutline: Color(0xFF4A4F57),
    caution: Color(0xFFF2B544),
    differs: Color(0xFFF08A3C),
    track: Color(0x24FFFFFF),
    rail: Color(0xFF3A3E44),
    typeColorsAreFills: false,
    dotRing: Color(0x00000000),
    tagHash: null,
    coverShadow: [],
    smallCoverShadow: [],
    coverMark: Color(0xD9131416),
    coverMarkShadow: [],
    coverMarkInk: null,
    popover: Color(0xFF24272B),
    popoverBorder: Color(0xFF3A3E44),
    popoverDivider: Color(0xFF33373C),
    popoverScrim: Color(0x8C08090A),
  );

  // Values from the Library "Type colors" and "Light theme, the rule" notes
  // (mockup revision of 2026-11-19). The type colors are bright fills, never
  // text. Grays: dividers and tracks #E1E4E8, raised surfaces #EEF0F2, a gray
  // selection #ECEEF0; the outline of a control stays #D5D9DE (the color
  // scheme's outline), since #E1E4E8 is too faint for an edge outdoors.
  static const light = LibraryColors(
    surfaceHigh: Color(0xFFEEF0F2),
    dialog: Color(0xFFFFFFFF),
    divider: Color(0xFFE1E4E8),
    muted: Color(0xFF5B616B),
    soft: Color(0xFF3C424A),
    // 4.6:1 on white.
    placeholder: Color(0xFF6F757E),
    dangerText: Color(0xFFC62828),
    neutralFill: Color(0xFFEEF0F2),
    selectedFill: Color(0xFFECEEF0),
    navFill: Color(0xFFFFFFFF),
    navBorder: Color(0x00000000),
    tray: Color(0xFFE9EBEE),
    trayBorder: Color(0xFFD5D9DE),
    scrim: Color(0x99000000),
    movies: Color(0xFFFFC400),
    shows: Color(0xFF0A84FF),
    books: Color(0xFF34C759),
    games: Color(0xFFFF5A4F),
    music: Color(0xFFAF52DE),
    anime: Color(0xFFF74F9E),
    cardShadow: [
      BoxShadow(color: Color(0x1A14161C), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x1A14161C), blurRadius: 18, offset: Offset(0, 6)),
    ],
    liftedCard: Color(0xFFFFFFFF),
    liftedCardEdge: Color(0x1414161C),
    liftedCardShadow: [
      BoxShadow(color: Color(0x1A14161C), blurRadius: 14, offset: Offset(0, 4)),
    ],
    navShadow: [
      BoxShadow(color: Color(0x1F14161C), blurRadius: 6, offset: Offset(0, 2)),
      BoxShadow(
        color: Color(0x2914161C),
        blurRadius: 28,
        offset: Offset(0, 10),
      ),
    ],
    coverPlaceholders: _coverPlaceholders,
    coverBadge: Color(0xD9FFFFFF),
    dangerFill: Color(0xFFFBE9E7),
    success: Color(0xFF1E7B34),
    skeleton: Color(0xFFEEF0F2),
    buttonOutline: Color(0xFFC9CED4),
    // The amber of the dark theme darkened for white: 4.5:1.
    caution: Color(0xFF8A5A00),
    differs: Color(0xFFC9611A),
    track: Color(0xFFE1E4E8),
    rail: Color(0xFFE1E4E8),
    typeColorsAreFills: true,
    dotRing: Color(0x1A14161C),
    tagHash: Color(0xFF9AA0A8),
    // 0 0 0 1px rgba(20,22,28,0.06), 0 1px 3px rgba(20,22,28,0.11),
    // 0 6px 14px rgba(20,22,28,0.13).
    coverShadow: [
      BoxShadow(color: Color(0x0F14161C), spreadRadius: 1),
      BoxShadow(color: Color(0x1C14161C), blurRadius: 3, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x2114161C), blurRadius: 14, offset: Offset(0, 6)),
    ],
    // 0 0 0 1px rgba(20,22,28,0.06), 0 1px 2px rgba(20,22,28,0.10),
    // 0 3px 8px rgba(20,22,28,0.12).
    smallCoverShadow: [
      BoxShadow(color: Color(0x0F14161C), spreadRadius: 1),
      BoxShadow(color: Color(0x1A14161C), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x1F14161C), blurRadius: 8, offset: Offset(0, 3)),
    ],
    coverMark: Color(0xFFFFFFFF),
    // A hairline ring, rgba(20,22,28,0.12), and a small shadow,
    // 0 1px 3px rgba(20,22,28,0.25).
    coverMarkShadow: [
      BoxShadow(color: Color(0x1F14161C), spreadRadius: 1),
      BoxShadow(color: Color(0x4014161C), blurRadius: 3, offset: Offset(0, 1)),
    ],
    coverMarkInk: Color(0xFF2F343B),
    popover: Color(0xFFFFFFFF),
    popoverBorder: Color(0xFFE1E4E8),
    popoverDivider: Color(0xFFE1E4E8),
    popoverScrim: Color(0x8C08090A),
  );

  static const _coverPlaceholders = [
    Color(0xFF4B5F8A),
    Color(0xFF8A6E3F),
    Color(0xFF3F6B8A),
    Color(0xFF6B4B8A),
    Color(0xFF8A553F),
    Color(0xFF3F8A6E),
    Color(0xFF8A3F5F),
    Color(0xFF5F6B3F),
  ];

  static const _artistPlaceholders = [
    Color(0xFF4B5F8A),
    Color(0xFF8A6E3F),
    Color(0xFF3F6B8A),
    Color(0xFF8A553F),
  ];

  @override
  LibraryColors copyWith() => this;

  @override
  LibraryColors lerp(ThemeExtension<LibraryColors>? other, double t) =>
      t < 0.5 || other is! LibraryColors ? this : other;
}

/// The accent as a theme uses it. Built per theme by [buildTheme], since
/// every value follows the chosen accent.
///
/// [accent] is the one color of every accent element, in both themes, with
/// [onAccent] for what is drawn on it. What differs between the themes is
/// the rest: on light a [selection] is the accent where dark has neutral
/// gray, there is no accent-colored text ([link] is dark gray), and a tick
/// box is raised. Inside a plan with a seasonal look the accent is the
/// seasonal color and the rest is as on dark (its light look is not decided
/// yet).
@immutable
class AccentColors extends ThemeExtension<AccentColors> {
  const AccentColors({
    required this.accent,
    required this.onAccent,
    required this.tint,
    required this.onTint,
    required this.progress,
    required this.selection,
    required this.onSelection,
    required this.tickShadow,
    required this.boxFill,
    required this.boxBorder,
    required this.link,
  });

  /// Every accent element: the "+" button, main buttons, chosen chips, the
  /// picked rating, the line under the selected tab, a selected radio,
  /// check marks, a ticked box, status dots, a switch that is on, focus
  /// outlines and selection rings. The same as `colorScheme.primary` and
  /// `colorScheme.primaryContainer`.
  final Color accent;

  /// Text and icons on [accent]. The same as `colorScheme.onPrimary` and
  /// `colorScheme.onPrimaryContainer`.
  final Color onAccent;

  /// The accent picked in Settings, which a plan's seasonal color does not
  /// replace (the design file's `accent/tint` and `accent/on-tint`): the ✓
  /// of a title that is in the plan (Plans › Plan (Christmas, all tab)).
  /// Outside a seasonal plan the same as [accent] and [onAccent].
  final Color tint;
  final Color onTint;

  /// Progress bars and spinners: a plan's progress (Home, the plans list,
  /// the plan's bar and the past part of its timeline), the Settings
  /// preview, the lookup line, loading spinners and pull to refresh. Equal
  /// to [accent] for now ([accentFor]); the same as the theme's
  /// `progressIndicatorTheme.color`.
  final Color progress;

  /// A selection that is neutral gray on dark and the accent on light: the
  /// Library / Plans pill, a status chip, an active filter or tag chip, a
  /// picked tag in search results, the index rail's current label. Other
  /// selections (segments, menus, pickers) stay gray in both themes
  /// ([LibraryColors.selectedFill]).
  final Color selection;

  /// Text and icons on [selection]: the main text color on the gray,
  /// [onAccent] on the accent.
  final Color onSelection;

  /// Raises a tick box, ticked or empty, on light. Empty on dark.
  final List<BoxShadow> tickShadow;

  /// An empty tick box: a white disc with a hairline on light, an outline
  /// on dark.
  final Color boxFill;
  final BorderSide boxBorder;

  /// Links and icons that wear the accent on dark ("See all", "Clear all",
  /// "Rate", "Try again", "Edit tracks", the Done check in a list, an
  /// outlined badge): dark gray on light, drawn semibold, not underlined.
  final Color link;

  /// The dark themes, and a seasonal plan: the accent is a text color too,
  /// and selections are gray.
  factory AccentColors.solid(
    Color accent, {
    required Color onAccent,
    required Color progress,
    Color? tint,
    Color? onTint,
    required Color text,
    required LibraryColors colors,
  }) => AccentColors(
    accent: accent,
    onAccent: onAccent,
    tint: tint ?? accent,
    onTint: onTint ?? onAccent,
    progress: progress,
    selection: colors.selectedFill,
    onSelection: text,
    tickShadow: const [],
    boxFill: const Color(0x00000000),
    boxBorder: BorderSide(color: colors.placeholder, width: 2),
    link: accent,
  );

  /// The light theme: the accent is a fill only, and selections wear it.
  factory AccentColors.light(
    Color accent, {
    required Color onAccent,
    required Color progress,
  }) => AccentColors(
    accent: accent,
    onAccent: onAccent,
    tint: accent,
    onTint: onAccent,
    progress: progress,
    selection: accent,
    onSelection: onAccent,
    // 0 1px 3px rgba(20,22,28,0.20).
    tickShadow: const [
      BoxShadow(color: Color(0x3314161C), blurRadius: 3, offset: Offset(0, 1)),
    ],
    boxFill: const Color(0xFFFFFFFF),
    boxBorder: const BorderSide(color: Color(0x1F14161C)),
    link: const Color(0xFF2F343B),
  );

  static AccentColors of(BuildContext context) =>
      Theme.of(context).extension<AccentColors>()!;

  @override
  AccentColors copyWith() => this;

  @override
  AccentColors lerp(ThemeExtension<AccentColors>? other, double t) =>
      t < 0.5 || other is! AccentColors ? this : other;
}

/// Builds the app theme.
///
/// [accent] is the user's choice from Settings. Inside a plan with the
/// seasonal theme on, wrap that screen in a Theme built with [seasonal] set.
ThemeData buildTheme({
  required Brightness brightness,
  AccentPick accent = AccentPick.defaultPick,
  Color? seasonal,
}) {
  final isDark = brightness == Brightness.dark;
  final ext = isDark ? LibraryColors.dark : LibraryColors.light;

  final background = isDark ? const Color(0xFF131416) : const Color(0xFFFFFFFF);
  final surface = isDark ? const Color(0xFF1D1F22) : const Color(0xFFFFFFFF);
  final outline = isDark ? const Color(0xFF3A3E44) : const Color(0xFFD5D9DE);
  final text = isDark ? const Color(0xFFEEF0F2) : const Color(0xFF17181B);
  final picked = accentFor(accent, brightness);
  // On a seasonal color: the same dark ink as on a picked accent.
  final onSeasonal = isDark ? _onAccentDark : _onAccentLight;
  final accents = seasonal != null
      ? AccentColors.solid(
          seasonal,
          onAccent: onSeasonal,
          progress: _progressOf(seasonal),
          tint: picked.accent,
          onTint: picked.onAccent,
          text: text,
          colors: ext,
        )
      : isDark
      ? AccentColors.solid(
          picked.accent,
          onAccent: picked.onAccent,
          progress: picked.progress,
          text: text,
          colors: ext,
        )
      : AccentColors.light(
          picked.accent,
          onAccent: picked.onAccent,
          progress: picked.progress,
        );
  final onFill = accents.onAccent;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: accents.accent,
    onPrimary: onFill,
    primaryContainer: accents.accent,
    onPrimaryContainer: onFill,
    secondary: accents.accent,
    onSecondary: onFill,
    error: ext.dangerText,
    onError: isDark ? const Color(0xFF131416) : const Color(0xFFFFFFFF),
    surface: surface,
    onSurface: text,
    onSurfaceVariant: ext.muted,
    surfaceContainerHighest: ext.surfaceHigh,
    outline: outline,
    outlineVariant: ext.divider,
    scrim: ext.scrim,
  );

  final body =
      (isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme).apply(
        fontFamily: AppFonts.body,
        bodyColor: text,
        displayColor: text,
      );

  // Headings (screen titles, plan names, dialog titles): Figtree ExtraBold
  // with -0.03em letter spacing (mockup revision of 2026-10-18).
  TextStyle title(double size, {double? height}) => TextStyle(
    fontFamily: AppFonts.body,
    fontSize: size,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.03 * size,
    height: height,
    color: text,
  );

  final textTheme = body.copyWith(
    // Screen titles: 34 on top-level screens, 28 with a back arrow, 26 in sheets.
    headlineLarge: title(34),
    headlineMedium: title(28),
    headlineSmall: title(26, height: 1.15),
    // Dialog titles and plan card titles.
    titleLarge: title(22, height: 1.2),
    // Row title.
    titleMedium: body.titleMedium?.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w600,
    ),
    // Row subtitle: use with FontStyle.italic.
    bodySmall: body.bodySmall?.copyWith(fontSize: 13.5, color: ext.muted),
    bodyMedium: body.bodyMedium?.copyWith(fontSize: 15.5, height: 1.45),
    // Section and field labels: uppercase, set in the widget.
    labelSmall: body.labelSmall?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.04,
      color: ext.muted,
    ),
    // Chips, navigation items and small buttons.
    labelMedium: body.labelMedium?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    ),
    // Buttons.
    labelLarge: body.labelLarge?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w600,
    ),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    // The same sizes on every platform: Material would shrink buttons and
    // fields by 8 px on desktop, and the Linux build is for checking
    // screens against the mockup.
    visualDensity: VisualDensity.standard,
    fontFamily: AppFonts.body,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    textTheme: textTheme,
    extensions: [ext, accents],
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: const QuickPageTransitionsBuilder(),
      },
    ),
    dividerTheme: DividerThemeData(color: ext.divider, thickness: 1, space: 1),
    // Messages at the bottom are swiped away sideways, as on Android.
    snackBarTheme: const SnackBarThemeData(
      dismissDirection: DismissDirection.horizontal,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: title(28),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      modalBarrierColor: ext.scrim,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ext.dialog,
      barrierColor: ext.scrim,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accents.accent,
        foregroundColor: accents.onAccent,
        disabledBackgroundColor: ext.surfaceHigh,
        disabledForegroundColor: ext.muted,
        minimumSize: const Size.fromHeight(48),
        shape: const StadiumBorder(),
        textStyle: textTheme.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: const StadiumBorder(),
        foregroundColor: text,
        side: BorderSide(color: ext.buttonOutline),
        textStyle: textTheme.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: text,
        textStyle: textTheme.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: ext.muted,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accents.accent,
      foregroundColor: accents.onAccent,
      shape: const CircleBorder(),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accents.progress,
      linearTrackColor: ext.track,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: isDark ? ext.surfaceHigh : ext.dialog,
      elevation: 12,
      shadowColor: const Color(0x99000000),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: ext.navBorder),
      ),
      textStyle: textTheme.titleMedium,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? onFill : ext.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? accents.accent : ext.rail,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      // An (empty) thumb icon keeps the thumb 24 px when off too, as in
      // the mockups, instead of Material's shrunken 16 px dot.
      thumbIcon: const WidgetStatePropertyAll(Icon(null)),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: accents.accent,
      textColor: accents.onAccent,
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? background : ext.surfaceHigh,
      hintStyle: TextStyle(color: ext.placeholder),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: accents.accent),
      ),
    ),
  );
}
