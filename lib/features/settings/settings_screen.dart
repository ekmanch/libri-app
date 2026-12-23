import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_info.dart';
import '../../data/library_providers.dart';
import '../../data/lookup/iso_languages.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/follow_kind.dart';
import '../../data/models/release_dates.dart';
import '../../data/operations/settings_operations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chips.dart';
import '../../widgets/page_header.dart';
import '../../widgets/section_heading.dart';
import '../../widgets/segmented_control.dart';
import '../../widgets/setting_row.dart';
import '../../widgets/switch_row.dart';
import '../library_data/library_data_screen.dart';
import '../library_data/online_links.dart';
import '../sync/sync_state.dart';
import 'about_screen.dart';
import 'connection_screen.dart';
import 'display_preferences.dart';
import 'follow_list_screen.dart';
import 'language_picker_sheet.dart';
import 'upcoming_releases_screen.dart';
import '../../widgets/check_box_mark.dart';

/// Opens Settings above everything, so the floating navigation is covered.
Future<void> openSettingsScreen(BuildContext context) {
  return Navigator.of(
    context,
    rootNavigator: true,
  ).push<void>(MaterialPageRoute(builder: (_) => const SettingsScreen()));
}

/// Settings: a preview of the accent, theme, accent color in the Vivid and
/// Pastel groups, the defaults for new plans, the default game platform, the
/// languages read (Books), the optional Composers tag group (Music), the
/// release dates shown for movies (Movies), the
/// library connection and the About row that opens Settings › About Libri.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const languagesHelp =
      'Books and manga. Only editions in these languages show under Coming '
      'soon, and they come first when you add a book.';

  static const composersLabel = 'Composers tag group';

  /// The help line under Composers tag group: what it is, or, while the
  /// library has [count] composer tags, why the switch cannot be turned
  /// off.
  static String composersHelp(int count) => count == 0
      ? 'A tag group for composers, on music. For libraries with classical '
            'music.'
      : '$count ${count == 1 ? 'composer' : 'composers'} in your library. '
            'The group stays while it has tags.';

  /// The help line under Release dates, for the pick.
  static String releaseDatesHelp(ReleaseDates dates) => switch (dates) {
    ReleaseDates.cinema =>
      'Coming soon uses the date a movie opens in cinemas.',
    ReleaseDates.digital =>
      'Coming soon uses the date a movie can be rented or bought at home. '
          'Streaming premieres count as digital.',
    ReleaseDates.both =>
      'Coming soon uses the first date; details show both, '
          '“In cinemas Dec 18 · Digital Feb 2027”.',
  };

  static const _firstHeading = EdgeInsets.fromLTRB(0, 8, 0, 8);
  static const _heading = EdgeInsets.fromLTRB(0, 16, 0, 8);
  static const _lineHeading = EdgeInsets.fromLTRB(0, 16, 0, 2);
  static const _laterLineHeading = EdgeInsets.fromLTRB(0, 12, 0, 2);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final prefs = ref.watch(displayPreferencesProvider);
    final notifier = ref.read(displayPreferencesProvider.notifier);
    final settings =
        ref.watch(appSettingsProvider).value ?? AppSettings.defaults;
    void set(SettingsOperation operation) =>
        unawaited(ref.read(libraryRepositoryProvider).applySettings(operation));
    final labelStyle = theme.textTheme.bodyLarge!.copyWith(fontSize: 16);
    final helpStyle = theme.textTheme.bodySmall!.copyWith(
      fontSize: 13,
      fontStyle: FontStyle.normal,
      height: 1.4,
    );
    // The tags under Composers: while there are any, the group shows
    // whatever the setting says, so the switch is on and disabled.
    final composerCount = ref.watch(
      libraryProvider.select((l) => l.value?.composerCount ?? 0),
    );
    final links = ref.watch(onlineLinksProvider);
    final languages = ref.watch(readingLanguagesProvider);
    final chosen = [for (final c in languages) ?isoLanguage(c)]
      ..sort((a, b) => a.name.compareTo(b.name));
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(title: 'Settings', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  const SectionHeading('Preview', padding: _firstHeading),
                  const _PreviewCard(),
                  const SectionHeading('Theme', padding: _heading),
                  SegmentedControl<ThemeMode>(
                    segments: const [
                      SegmentOption(ThemeMode.system, 'System'),
                      SegmentOption(ThemeMode.dark, 'Dark'),
                      SegmentOption(ThemeMode.light, 'Light'),
                    ],
                    selected: prefs.themeMode,
                    onChanged: notifier.setThemeMode,
                    equalWidths: true,
                  ),
                  const SectionHeading('Accent color', padding: _heading),
                  const _AccentPicker(),
                  const SectionHeading('Plans', padding: _lineHeading),
                  SwitchRow(
                    label: 'Timeline',
                    value: settings.timelineDefault,
                    onChanged: (on) => set(SetTimelineDefault(on)),
                    style: SwitchRowStyle.line,
                    help: settings.timelineDefault
                        ? 'New plans place entries on a timeline. '
                              'You can change it per plan.'
                        : 'New plans are a plain checklist without dates. '
                              'You can change it per plan.',
                  ),
                  SwitchRow(
                    label: 'Seasonal touches',
                    value: settings.seasonalThemeDefault,
                    onChanged: (on) => set(SetSeasonalThemeDefault(on)),
                    style: SwitchRowStyle.line,
                    help: settings.seasonalThemeDefault
                        ? 'New Halloween and Christmas plans get themed '
                              'artwork and colors. You can change it per plan.'
                        : 'New plans all look the same. '
                              'You can change it per plan.',
                  ),
                  const SectionHeading('Games', padding: _laterLineHeading),
                  Container(
                    padding: const EdgeInsets.fromLTRB(0, 6, 0, 12),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: colors.divider)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Default platform', style: labelStyle),
                        const SizedBox(height: 2),
                        Text(
                          'Selected automatically when you add a game that '
                          'came out on it.',
                          style: helpStyle,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final platform in AppSettings.platformChoices)
                              PillChip(
                                label: platform,
                                height: 40,
                                style: PillChipStyle.accent,
                                selected: settings.defaultPlatform == platform,
                                onTap: () => set(SetDefaultPlatform(platform)),
                              ),
                            PillChip(
                              label: 'None',
                              height: 40,
                              style: PillChipStyle.accent,
                              selected: settings.defaultPlatform == null,
                              onTap: () => set(const SetDefaultPlatform(null)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SectionHeading('Books', padding: _laterLineHeading),
                  Container(
                    padding: const EdgeInsets.fromLTRB(0, 6, 0, 12),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: colors.divider)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Languages you read', style: labelStyle),
                        const SizedBox(height: 2),
                        Text(languagesHelp, style: helpStyle),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final language in chosen)
                              RemovableChip(
                                key: ValueKey('language-${language.code}'),
                                label: language.name,
                                style: PillChipStyle.accent,
                                // The last one cannot be removed.
                                onRemove: chosen.length == 1
                                    ? null
                                    : () => set(
                                        SetReadingLanguages(
                                          languages.difference({language.code}),
                                        ),
                                      ),
                              ),
                            DashedChip(
                              label: 'Add language',
                              height: 44,
                              semanticsLabel: 'Add language',
                              onTap: () => showLanguagePicker(context),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SectionHeading('Music', padding: _laterLineHeading),
                  SwitchRow(
                    label: composersLabel,
                    value: settings.composers || composerCount > 0,
                    onChanged: composerCount > 0
                        ? null
                        : (on) => set(SetComposersGroup(on)),
                    style: SwitchRowStyle.line,
                    help: composersHelp(composerCount),
                  ),
                  const SectionHeading('Movies', padding: _laterLineHeading),
                  Container(
                    padding: const EdgeInsets.fromLTRB(0, 6, 0, 12),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: colors.divider)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Release dates', style: labelStyle),
                        const SizedBox(height: 2),
                        Text(
                          releaseDatesHelp(settings.releaseDates),
                          style: helpStyle,
                        ),
                        const SizedBox(height: 10),
                        SegmentedControl<ReleaseDates>(
                          segments: [
                            for (final dates in ReleaseDates.values)
                              SegmentOption(dates, dates.label),
                          ],
                          selected: settings.releaseDates,
                          onChanged: (dates) => set(SetReleaseDates(dates)),
                          equalWidths: true,
                        ),
                      ],
                    ),
                  ),
                  const SectionHeading('Data', padding: _laterLineHeading),
                  SettingRow(
                    label: 'Library source',
                    value:
                        ref.watch(
                          libraryConnectionProvider.select(
                            (c) => c.keptLocally,
                          ),
                        )
                        ? 'This phone only'
                        : 'GitHub, private repo',
                    onTap: () => openConnectionScreen(context),
                  ),
                  SettingRow(
                    label: 'Library data',
                    badge: links.waiting,
                    detail: links.summary,
                    onTap: () => openLibraryDataScreen(context),
                  ),
                  const SectionHeading(
                    'Upcoming releases',
                    padding: _laterLineHeading,
                  ),
                  // Two lines, like Check for changes in Settings › Library
                  // connection: the label and the value do not fit one line
                  // on a 360 dp phone.
                  SettingRow(
                    label: 'Check for new releases',
                    detail: settings.upcomingEnabled
                        ? 'Daily · ${ref.watch(followsProvider).kindsFollowed} '
                              'of ${FollowKind.values.length} kinds'
                        : 'Off',
                    onTap: () => openUpcomingReleasesScreen(context),
                  ),
                  const SectionHeading('About', padding: _laterLineHeading),
                  SettingRow(
                    label: appName,
                    value: switch (ref.watch(appVersionProvider)) {
                      AsyncData(:final value) => 'Version $value',
                      AsyncError() => 'Version unknown',
                      _ => 'Version …',
                    },
                    onTap: () => openAboutScreen(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A sample row, progress bar and button, so an accent can be judged
/// before leaving the screen.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = LibraryColors.of(context);
    return Semantics(
      label: 'Preview of the accent color',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.divider),
          boxShadow: colors.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const CheckBoxMark(checked: true, round: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('The Mummy', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 1),
                      Text(
                        'All-time favorite chill movie',
                        style: theme.textTheme.bodySmall!.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: 0.33,
                      minHeight: 8,
                      backgroundColor: colors.divider,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    'Add',
                    style: theme.textTheme.labelMedium!.copyWith(
                      fontSize: 13,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Settings › Accent color: one row of the seven colors, a Strength
/// control under it, and Mono on its own. The swatches show the values of
/// the strength on the control, for the theme on screen.
///
/// The saved choice is one [AccentPick]: a color at a strength, or Mono.
/// So while Mono is picked the control only changes what the row shows,
/// and the next color tapped is picked at that strength.
class _AccentPicker extends ConsumerStatefulWidget {
  const _AccentPicker();

  @override
  ConsumerState<_AccentPicker> createState() => _AccentPickerState();
}

class _AccentPickerState extends ConsumerState<_AccentPicker> {
  /// The strength on the control while Mono is picked.
  AccentStrength? _shown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final brightness = theme.brightness;
    final pick = ref.watch(displayPreferencesProvider.select((p) => p.accent));
    final notifier = ref.read(displayPreferencesProvider.notifier);
    final strength = pick.isMono
        ? (_shown ?? AccentStrength.pastel)
        : pick.strength;
    final groupStyle = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 17 / 14,
    );
    final helpStyle = theme.textTheme.bodySmall!.copyWith(
      fontSize: 12.5,
      fontStyle: FontStyle.normal,
      color: colors.muted,
    );
    Widget swatch(AccentPick option, String label) {
      final values = accentFor(option, brightness);
      return _Swatch(
        label: label,
        color: values.accent,
        onColor: values.onAccent,
        selected: option == pick,
        onTap: () => notifier.setAccent(option),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SwatchRow(
          children: [
            for (final hue in AccentHue.values)
              swatch(AccentPick(hue, strength), hue.labelAt(strength)),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 14, 0, 8),
          child: Text('Strength', style: groupStyle),
        ),
        SegmentedControl<AccentStrength>(
          segments: [
            for (final strength in AccentStrength.values)
              SegmentOption(strength, strength.label),
          ],
          selected: strength,
          onChanged: (picked) {
            setState(() => _shown = picked);
            if (pick.hue case final hue?) {
              notifier.setAccent(AccentPick(hue, picked));
            }
          },
          equalWidths: true,
        ),
        if (brightness == Brightness.dark)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Soft and Pastel look the same in the dark theme.',
              style: helpStyle,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 0, 8),
          child: Text('Mono', style: groupStyle),
        ),
        Row(
          children: [
            SizedBox(
              width: _SwatchRow.cell,
              child: swatch(AccentPick.mono, 'Mono'),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text('Gray, no color', style: helpStyle)),
          ],
        ),
      ],
    );
  }
}

/// The swatches spread over one row, each in a 48 dp wide touch area. Seven
/// of them are a little wider than a 360 dp phone has room for (320 / 7 is
/// 45.7), so neighbors overlap by the few pixels of empty space between two
/// rings instead of shrinking under 48.
class _SwatchRow extends StatelessWidget {
  const _SwatchRow({required this.children});

  final List<Widget> children;

  static const cell = 48.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final step = (constraints.maxWidth - cell) / (children.length - 1);
        return Stack(
          children: [
            // Gives the row its height: the others are positioned.
            Visibility.maintain(
              visible: false,
              child: ExcludeSemantics(
                child: SizedBox(width: cell, child: children.first),
              ),
            ),
            for (final (i, child) in children.indexed)
              Positioned(left: i * step, top: 0, width: cell, child: child),
          ],
        );
      },
    );
  }
}

/// A 30 px disc of an accent in a 38 px ring over its name. The picked one
/// has the ring, 2 px in the main text color, and a check in the color for
/// what is drawn on the accent.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.label,
    required this.color,
    required this.onColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final Color onColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? theme.colorScheme.onSurface
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: selected
                    ? StrokeIcon(AppIcons.check, size: 14, color: onColor)
                    : null,
              ),
            ),
            const SizedBox(height: 5),
            // A name wider than its column at a large text size shrinks to
            // fit; the disc stays legible.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: theme.textTheme.bodySmall!.copyWith(
                  fontSize: 11,
                  height: 13 / 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  fontStyle: FontStyle.normal,
                  color: selected ? theme.colorScheme.onSurface : colors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
