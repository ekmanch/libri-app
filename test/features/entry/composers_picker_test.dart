import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/features/entry/entry_details_sheet.dart';
import 'package:library_app/features/entry/entry_form_screen.dart';
import 'package:library_app/features/entry/tag_picker_sheet.dart';
import 'package:library_app/widgets/app_dialog.dart';
import 'package:library_app/widgets/chips.dart';
import 'package:library_app/widgets/tag_group.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

/// The optional Composers category in Add / edit entry › Tag picker and its
/// dialogs (owner's decision, 2026-12-20; DESIGN.md section 7): there only
/// while the setting is on or the library has composer tags, and by
/// default only on music.
void main() {
  const dirtId = 'music/dirt-alice-in-chains';
  const mummyId = 'movies/the-mummy-1999';
  const on = AppSettings(composers: true);

  FixtureLibraryRepository repo(ProviderContainer c) =>
      c.read(libraryRepositoryProvider) as FixtureLibraryRepository;

  /// The fixture with two composer tags, #beethoven on Dirt.
  Library withComposers() {
    final fixture = loadFixture();
    return fixture.copyWith(
      tags: {
        ...fixture.tags,
        TagCategory.composers: ['beethoven', 'saint-saëns'],
      },
      entries: [
        for (final e in fixture.entries)
          e.id == dirtId ? e.copyWith(tags: [...e.tags, 'beethoven']) : e,
      ],
    );
  }

  Finder pickerField() => find.descendant(
    of: find.byType(TagPickerSheet),
    matching: find.byType(TextField),
  );

  Finder dialogChip(String label) => find.descendant(
    of: find.byType(AppDialog),
    matching: find.widgetWithText(PillChip, label),
  );

  Finder chipIn(String group, String tag) => find.descendant(
    of: find.widgetWithText(TagGroup, group),
    matching: find.widgetWithText(PillChip, tag),
  );

  /// Edits the entry [id] and opens its tag picker by its chip [tag].
  Future<ProviderContainer> openPicker(
    WidgetTester tester,
    String id,
    String tag, {
    Library? library,
    AppSettings? settings,
  }) async {
    final lib = library ?? loadFixture();
    final container = await pumpApp(
      tester,
      EntryFormScreen.edit(lib.entryById(id)!),
      library: lib,
      settings: settings,
    );
    await tester.scrollUntilVisible(
      find.text('Tags'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TagChip, tag));
    await tester.pumpAndSettle();
    expect(find.text('Add tags'), findsOneWidget);
    return container;
  }

  /// Types [name] in the picker and opens the New tag dialog for it.
  Future<void> startTag(WidgetTester tester, String name) async {
    await tester.enterText(pickerField(), name);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Create #$name'));
    await tester.pumpAndSettle();
    expect(find.text('Create a new tag?'), findsOneWidget);
  }

  testWidgets('off and no composer tags: no group, no chip in either dialog, '
      'even on music', (tester) async {
    await openPicker(tester, dirtId, '#grunge');
    expect(find.widgetWithText(TagGroup, 'Composers'), findsNothing);
    // The categories dialog of a tag.
    await tester.ensureVisible(chipIn('Music genres', '#grunge'));
    await tester.pumpAndSettle();
    await tester.longPress(chipIn('Music genres', '#grunge'));
    await tester.pumpAndSettle();
    expect(dialogChip('Music genres'), findsOneWidget);
    expect(dialogChip('Composers'), findsNothing);
    await tester.ensureVisible(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    // The New tag dialog.
    await startTag(tester, 'beethoven');
    expect(dialogChip('Music genres'), findsOneWidget);
    expect(dialogChip('Composers'), findsNothing);
  });

  testWidgets('switched on: a music entry\'s new tag can be a composer, '
      'which creates the group', (tester) async {
    final container = await openPicker(tester, dirtId, '#grunge', settings: on);
    // No tags yet, so no group to show.
    expect(find.widgetWithText(TagGroup, 'Composers'), findsNothing);
    await tester.ensureVisible(chipIn('Music genres', '#grunge'));
    await tester.pumpAndSettle();
    await tester.longPress(chipIn('Music genres', '#grunge'));
    await tester.pumpAndSettle();
    expect(dialogChip('Composers'), findsOneWidget);
    await tester.ensureVisible(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await startTag(tester, 'saint-saëns');
    // Between Actors and Studios; Streaming is not for music.
    expect(dialogChip('Composers'), findsOneWidget);
    expect(dialogChip('Streaming'), findsNothing);
    await tester.ensureVisible(dialogChip('Composers'));
    await tester.tap(dialogChip('Composers'));
    await tester.pumpAndSettle();
    // Music genres, the category a music entry's new tag starts on, off.
    await tester.ensureVisible(dialogChip('Music genres'));
    await tester.tap(dialogChip('Music genres'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create tag'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create tag'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    final library = repo(container).current!;
    expect(library.tags[TagCategory.composers], ['saint-saëns']);
    expect(library.categoriesOf('saint-saëns'), [TagCategory.composers]);
    expect(library.entryById(dirtId)!.tags, contains('saint-saëns'));
    // Data shows whatever the setting says from here on.
    expect(library.composersActive(false), isTrue);
  });

  testWidgets('switched on: not offered for a movie\'s new tag', (
    tester,
  ) async {
    await openPicker(tester, mummyId, '#adventure', settings: on);
    expect(find.widgetWithText(TagGroup, 'Composers'), findsNothing);
    await startTag(tester, 'beethoven');
    expect(dialogChip('Studios'), findsOneWidget);
    expect(dialogChip('Composers'), findsNothing);
  });

  testWidgets('composer tags show the group on music whatever the setting '
      'says', (tester) async {
    await openPicker(tester, dirtId, '#grunge', library: withComposers());
    // Open, since it holds a tag on the entry.
    expect(find.widgetWithText(TagGroup, 'Composers'), findsOneWidget);
    expect(chipIn('Composers', '#beethoven'), findsOneWidget);
    expect(
      tester.widget<PillChip>(chipIn('Composers', '#beethoven')).selected,
      isTrue,
    );
    expect(chipIn('Composers', '#saint-saëns'), findsOneWidget);
    await startTag(tester, 'mozart');
    expect(dialogChip('Composers'), findsOneWidget);
  });

  testWidgets('on a movie the group is left out until a search finds its '
      'tags', (tester) async {
    await openPicker(tester, mummyId, '#adventure', library: withComposers());
    expect(find.widgetWithText(TagGroup, 'Composers'), findsNothing);
    // Folded accents match too.
    await tester.enterText(pickerField(), 'saens');
    await tester.pumpAndSettle();
    expect(chipIn('Composers', '#saint-saëns'), findsOneWidget);
    // The category has no "Add to" row of its own.
    expect(find.textContaining('Add to Composers'), findsNothing);
    expect(find.text('Not a composer tag yet'), findsNothing);
  });

  testWidgets('a composer tag in details carries no follow state', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showEntryDetailsSheet(context, dirtId),
            child: const Text('Open'),
          ),
        ),
      ),
      library: withComposers(),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('#beethoven'), findsOneWidget);
    expect(find.textContaining('beethoven · Follow'), findsNothing);
  });
}
