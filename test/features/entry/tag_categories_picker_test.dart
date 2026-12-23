import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/features/entry/entry_form_screen.dart';
import 'package:library_app/features/entry/tag_picker_sheet.dart';
import 'package:library_app/widgets/app_dialog.dart';
import 'package:library_app/widgets/chips.dart';
import 'package:library_app/widgets/labels.dart';
import 'package:library_app/widgets/tag_group.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

/// A tag in more than one category in Add / edit entry (Tag in two
/// categories: entry form, tag picker; New tag): ticked per category, its
/// categories edited with a long press or "+ Add to", created with several
/// categories, and ticked per role by a lookup.
void main() {
  const babyId = 'movies/million-dollar-baby-2004';
  const westernId = 'movies/the-good-the-bad-and-the-ugly-1966';

  FixtureLibraryRepository repo(ProviderContainer c) =>
      c.read(libraryRepositoryProvider) as FixtureLibraryRepository;

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  /// The tag chip in one group of the picker.
  Finder chipIn(String group, String tag) => find.descendant(
    of: find.widgetWithText(TagGroup, group),
    matching: find.widgetWithText(PillChip, tag),
  );

  Finder pickerField() => find.descendant(
    of: find.byType(TagPickerSheet),
    matching: find.byType(TextField),
  );

  /// Edits Million Dollar Baby and opens its tag picker.
  Future<ProviderContainer> openPicker(WidgetTester tester) async {
    final container = await pumpApp(
      tester,
      EntryFormScreen.edit(loadFixture().entryById(babyId)!),
    );
    await scrollTo(tester, find.text('Tags'));
    await tester.tap(find.widgetWithText(TagChip, '#drama'));
    await tester.pumpAndSettle();
    expect(find.text('Add tags'), findsOneWidget);
    return container;
  }

  /// Scrolls the sheet to the chip, then taps or long-presses it.
  Future<void> press(
    WidgetTester tester,
    Finder finder, {
    bool long = false,
  }) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    if (long) {
      await tester.longPress(finder);
    } else {
      await tester.tap(finder);
    }
    await tester.pumpAndSettle();
  }

  Future<void> done(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(FilledButton, label));
    await tester.pumpAndSettle();
  }

  testWidgets('the form shows a chip per role; the picker ticks per group', (
    tester,
  ) async {
    final container = await openPicker(tester);
    // Behind the picker, the form: one chip per category the tag has here.
    expect(find.text('#clint-eastwood · Director'), findsOneWidget);
    expect(find.text('#clint-eastwood · Actor'), findsOneWidget);
    expect(find.widgetWithText(TagChip, '#hilary-swank'), findsOneWidget);
    // The picker lists the tag in both groups, ticked in both; both groups
    // start open since they hold a tag on the entry.
    expect(chipIn('Directors', '#clint-eastwood'), findsOneWidget);
    expect(chipIn('Actors', '#clint-eastwood'), findsOneWidget);
    expect(
      tester.widget<PillChip>(chipIn('Actors', '#clint-eastwood')).selected,
      isTrue,
    );
    expect(find.text('3 selected'), findsOneWidget); // Actors.
    await press(tester, chipIn('Actors', '#clint-eastwood'));
    expect(find.text('2 selected'), findsOneWidget);
    expect(
      tester.widget<PillChip>(chipIn('Directors', '#clint-eastwood')).selected,
      isTrue,
    );
    await done(tester);
    expect(find.text('#clint-eastwood · Director'), findsOneWidget);
    expect(find.text('#clint-eastwood · Actor'), findsNothing);
    await save(tester, 'Save');
    final saved = repo(container).current!.entryById(babyId)!;
    expect(saved.tags, [
      'drama',
      'clint-eastwood',
      'hilary-swank',
      'morgan-freeman',
    ]);
    expect(saved.tagCategories, {
      'clint-eastwood': [TagCategory.directors],
    });
  });

  testWidgets('the last category unticked takes the tag off the entry', (
    tester,
  ) async {
    final container = await openPicker(tester);
    await press(tester, chipIn('Actors', '#clint-eastwood'));
    await press(tester, chipIn('Directors', '#clint-eastwood'));
    await done(tester);
    // Off the entry; the creator field offers it again under the Tags box.
    expect(
      find.descendant(
        of: find.byType(TagChip),
        matching: find.textContaining('#clint-eastwood'),
      ),
      findsNothing,
    );
    expect(
      find.widgetWithText(DashedChip, '#clint-eastwood · Director'),
      findsOneWidget,
    );
    await save(tester, 'Save');
    final saved = repo(container).current!.entryById(babyId)!;
    expect(saved.tags, ['drama', 'hilary-swank', 'morgan-freeman']);
    expect(saved.tagCategories, isNull);
  });

  testWidgets('a long press edits the categories; a category taken away '
      'reaches every entry when the form is saved', (tester) async {
    final container = await openPicker(tester);
    await press(tester, chipIn('Directors', '#clint-eastwood'), long: true);
    expect(
      find.text('Used on 2 entries: as an actor on 2, as a director on 1.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'A tag can be in several categories; only Season stands alone. At '
        'least one stays picked.',
      ),
      findsOneWidget,
    );
    Finder dialogChip(String label) => find.descendant(
      of: find.byType(AppDialog),
      matching: find.widgetWithText(PillChip, label),
    );
    // Every category is a chip: a tag can be in any of them. Composers
    // is optional and not active here (composers_picker_test.dart).
    for (final category in TagCategory.shown(composers: false)) {
      expect(dialogChip(category.label), findsOneWidget);
    }
    expect(dialogChip('Composers'), findsNothing);
    expect(tester.widget<PillChip>(dialogChip('Actors')).selected, isTrue);
    await tester.tap(dialogChip('Actors'));
    await tester.pumpAndSettle();
    // At least one stays: the last one cannot be unticked.
    await tester.tap(dialogChip('Directors'));
    await tester.pumpAndSettle();
    expect(tester.widget<PillChip>(dialogChip('Directors')).selected, isTrue);
    await tester.ensureVisible(
      find.descendant(of: find.byType(AppDialog), matching: find.text('Save')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(AppDialog), matching: find.text('Save')),
    );
    await tester.pumpAndSettle();
    // One category now: listed once, and the form's chip has no role.
    expect(chipIn('Actors', '#clint-eastwood'), findsNothing);
    expect(chipIn('Directors', '#clint-eastwood'), findsOneWidget);
    await done(tester);
    expect(find.text('#clint-eastwood'), findsOneWidget);
    expect(find.text('#clint-eastwood · Director'), findsNothing);
    await save(tester, 'Save');
    final library = repo(container).current!;
    expect(library.categoriesOf('clint-eastwood'), [TagCategory.directors]);
    expect(library.entryById(babyId)!.tagCategories, isNull);
    // Only an actor there: the western lost the tag.
    expect(library.entryById(westernId)!.tags, ['adventure', 'classic']);
  });

  testWidgets('a long press moves a tag to another category, and it stays '
      'on all its entries; Season stands alone', (tester) async {
    final container = await openPicker(tester);
    // Other is folded: nothing of it is on this entry.
    await press(tester, find.text('Other'));
    await press(tester, chipIn('Other', '#favorite'), long: true);
    expect(find.text('CATEGORIES'), findsOneWidget);
    Finder dialogChip(String label) => find.descendant(
      of: find.byType(AppDialog),
      matching: find.widgetWithText(PillChip, label),
    );
    bool on(String label) =>
        tester.widget<PillChip>(dialogChip(label)).selected;
    Future<void> tapChip(String label) async {
      await tester.ensureVisible(dialogChip(label));
      await tester.tap(dialogChip(label));
      await tester.pumpAndSettle();
    }

    expect(on('Other'), isTrue);
    // Any category can be added to the one it has.
    await tapChip('Languages');
    await tapChip('Music genres');
    expect([
      on('Other'),
      on('Languages'),
      on('Music genres'),
    ], everyElement(isTrue));
    // Season stands alone: picking it unpicks everything else.
    await tapChip('Season');
    expect(on('Season'), isTrue);
    expect([
      on('Other'),
      on('Languages'),
      on('Music genres'),
    ], everyElement(isFalse));
    // The last one picked cannot be unpicked.
    await tapChip('Season');
    expect(on('Season'), isTrue);
    // And picking any other category unpicks Season.
    await tapChip('Languages');
    expect(on('Season'), isFalse);
    expect(on('Languages'), isTrue);
    expect(on('Other'), isFalse);
    await tester.ensureVisible(
      find.descendant(of: find.byType(AppDialog), matching: find.text('Save')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(AppDialog), matching: find.text('Save')),
    );
    await tester.pumpAndSettle();
    expect(chipIn('Other', '#favorite'), findsNothing);
    await press(tester, find.text('Languages'));
    expect(chipIn('Languages', '#favorite'), findsOneWidget);
    await done(tester);
    await save(tester, 'Save');
    final before = loadFixture();
    final library = repo(container).current!;
    expect(library.categoriesOf('favorite'), [TagCategory.languages]);
    expect(library.tags[TagCategory.other], ['classic']);
    // Every entry that had it still has it.
    for (final entry in before.entries) {
      expect(
        library.entryById(entry.id)!.tags.contains('favorite'),
        entry.tags.contains('favorite'),
        reason: entry.id,
      );
    }
  });

  testWidgets('a search offers "Add to" the other people categories only', (
    tester,
  ) async {
    final container = await openPicker(tester);
    await tester.enterText(pickerField(), 'hilary');
    await tester.pumpAndSettle();
    expect(chipIn('Actors', '#hilary-swank'), findsOneWidget);
    expect(find.text('Not a director tag yet'), findsOneWidget);
    expect(find.text('Not an author tag yet'), findsOneWidget);
    // A row for each of the other people categories and for no other: not
    // one per category the tag could join. The search is not the tag's
    // whole name, so there is no "Add to another category" either.
    expect(
      tester
          .widgetList<DashedChip>(find.byType(DashedChip))
          .map((c) => c.label)
          .toList(),
      ['Add to Authors', 'Add to Directors'],
    );
    // The tag's whole name adds the one row to its other categories, last.
    await tester.enterText(pickerField(), 'Hilary Swank');
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<DashedChip>(find.byType(DashedChip))
          .map((c) => c.label)
          .toList(),
      ['Add to Authors', 'Add to Directors', 'Add to another category'],
    );
    expect(find.text('In Actors'), findsOneWidget);
    await tester.enterText(pickerField(), 'hilary');
    await tester.pumpAndSettle();
    await press(
      tester,
      find.bySemanticsLabel('Add #hilary-swank to Directors'),
    );
    // The search is cleared; the tag now sits in Directors too, ticked.
    expect(find.text('Add to Directors'), findsNothing);
    expect(
      tester.widget<PillChip>(chipIn('Directors', '#hilary-swank')).selected,
      isTrue,
    );
    await done(tester);
    expect(find.text('#hilary-swank · Director'), findsOneWidget);
    expect(find.text('#hilary-swank · Actor'), findsOneWidget);
    await save(tester, 'Save');
    final library = repo(container).current!;
    expect(library.categoriesOf('hilary-swank'), [
      TagCategory.directors,
      TagCategory.actors,
    ]);
    expect(library.entryById(babyId)!.tagCategories!['hilary-swank'], [
      TagCategory.directors,
      TagCategory.actors,
    ]);
  });

  group('#spanish, a language and a music genre', () {
    const albumId = 'music/discovery-daft-punk';
    const filmId = 'movies/the-mummy-1999';

    /// The fixture with #spanish under Languages, on The Mummy.
    Library spanishFilm() {
      final fixture = loadFixture();
      return fixture.copyWith(
        tags: {
          ...fixture.tags,
          TagCategory.languages: [
            ...fixture.tags[TagCategory.languages]!,
            'spanish',
          ],
        },
        entries: [
          for (final e in fixture.entries)
            e.id == filmId ? e.copyWith(tags: [...e.tags, 'spanish']) : e,
        ],
      );
    }

    Future<ProviderContainer> openAlbumPicker(
      WidgetTester tester,
      Library library,
    ) async {
      final container = await pumpApp(
        tester,
        EntryFormScreen.edit(library.entryById(albumId)!),
        library: library,
      );
      await scrollTo(tester, find.text('Tags'));
      await tester.tap(find.widgetWithText(TagChip, '#electronic'));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('its whole name offers "Add to another category", and the '
        'album gets it as a genre only', (tester) async {
      final container = await openAlbumPicker(tester, spanishFilm());
      // Part of the name: the match, and no row for any category.
      await tester.enterText(pickerField(), 'spani');
      await tester.pumpAndSettle();
      expect(chipIn('Languages', '#spanish'), findsOneWidget);
      expect(find.byType(DashedChip), findsNothing);
      // The whole name: one row after the match, whatever the categories.
      await tester.enterText(pickerField(), 'Spanish');
      await tester.pumpAndSettle();
      expect(chipIn('Languages', '#spanish'), findsOneWidget);
      expect(find.text('In Languages'), findsOneWidget);
      expect(
        tester
            .widgetList<DashedChip>(find.byType(DashedChip))
            .map((c) => c.label)
            .toList(),
        ['Add to another category'],
      );
      expect(
        tester.getTopLeft(chipIn('Languages', '#spanish')).dy,
        lessThan(tester.getTopLeft(find.text('In Languages')).dy),
      );
      await press(
        tester,
        find.bySemanticsLabel('Add #spanish to another category'),
      );
      // The tag's categories, as on a long press.
      expect(find.text('Used on 1 entry.'), findsOneWidget);
      Finder dialogChip(String label) => find.descendant(
        of: find.byType(AppDialog),
        matching: find.widgetWithText(PillChip, label),
      );
      expect(tester.widget<PillChip>(dialogChip('Languages')).selected, isTrue);
      await tester.tap(dialogChip('Music genres'));
      await tester.pumpAndSettle();
      final saveButton = find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('Save'),
      );
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      // The search is cleared; the added category is ticked, the one the
      // tag had is not.
      expect(find.byType(DashedChip), findsNothing);
      expect(
        tester.widget<PillChip>(chipIn('Music genres', '#spanish')).selected,
        isTrue,
      );
      await press(tester, find.text('Languages'));
      expect(
        tester.widget<PillChip>(chipIn('Languages', '#spanish')).selected,
        isFalse,
      );
      await done(tester);
      // On the album as the genre, not as its language.
      expect(find.text('#spanish · Music genre'), findsOneWidget);
      expect(find.text('#spanish · Language'), findsNothing);
      await save(tester, 'Save');
      final library = repo(container).current!;
      expect(library.categoriesOf('spanish'), [
        TagCategory.musicGenre,
        TagCategory.languages,
      ]);
      expect(library.entryById(albumId)!.tagCategories, {
        'spanish': [TagCategory.musicGenre],
      });
      // The film keeps the meaning it had.
      expect(library.entryById(filmId)!.tagCategories, {
        'spanish': [TagCategory.languages],
      });
    });

    testWidgets('a Season tag is offered to no other category', (tester) async {
      await openAlbumPicker(tester, spanishFilm());
      await tester.enterText(pickerField(), 'halloween');
      await tester.pumpAndSettle();
      expect(chipIn('Season', '#halloween'), findsOneWidget);
      expect(find.byType(DashedChip), findsNothing);
    });

    testWidgets('a tag already on the entry keeps its tick and gets the '
        'added one', (tester) async {
      final container = await openAlbumPicker(tester, spanishFilm());
      await tester.enterText(pickerField(), 'electronic');
      await tester.pumpAndSettle();
      expect(find.text('In Music genres'), findsOneWidget);
      await press(
        tester,
        find.bySemanticsLabel('Add #electronic to another category'),
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.widgetWithText(PillChip, 'Mood'),
        ),
      );
      await tester.pumpAndSettle();
      final saveButton = find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('Save'),
      );
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      await done(tester);
      expect(find.text('#electronic · Music genre'), findsOneWidget);
      expect(find.text('#electronic · Mood'), findsOneWidget);
      await save(tester, 'Save');
      final library = repo(container).current!;
      expect(library.categoriesOf('electronic'), [
        TagCategory.musicGenre,
        TagCategory.mood,
      ]);
      expect(library.entryById(albumId)!.tagCategories, {
        'electronic': [TagCategory.musicGenre, TagCategory.mood],
      });
    });

    testWidgets('once in both, it is ticked per group', (tester) async {
      final both = const SetTagCategories('spanish', [
        TagCategory.languages,
        TagCategory.musicGenre,
      ]).apply(spanishFilm());
      final container = await openAlbumPicker(tester, both);
      await press(tester, find.text('Languages'));
      expect(
        tester.widget<PillChip>(chipIn('Languages', '#spanish')).selected,
        isFalse,
      );
      await press(tester, chipIn('Music genres', '#spanish'));
      expect(
        tester.widget<PillChip>(chipIn('Languages', '#spanish')).selected,
        isFalse,
      );
      await done(tester);
      expect(find.text('#spanish · Music genre'), findsOneWidget);
      await save(tester, 'Save');
      final library = repo(container).current!;
      expect(library.entryById(albumId)!.tagCategories, {
        'spanish': [TagCategory.musicGenre],
      });
      expect(library.entryById(filmId)!.tagCategories, {
        'spanish': [TagCategory.languages],
      });
    });
  });

  for (final (type, shown) in [
    (MediaType.shows, true),
    (MediaType.books, false),
    (MediaType.anime, false),
  ]) {
    testWidgets('Streaming is in the picker and the new-tag dialog for movies '
        'and shows only: ${type.name}', (tester) async {
      Finder dialogChip(String label) => find.descendant(
        of: find.byType(AppDialog),
        matching: find.widgetWithText(PillChip, label),
      );
      await pumpApp(tester, EntryFormScreen.create(type: type));
      await scrollTo(tester, find.text('Choose from your tags'));
      await tester.tap(find.text('Choose from your tags'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TagGroup, 'Streaming'),
        shown ? findsOneWidget : findsNothing,
      );
      await tester.enterText(pickerField(), 'mubi');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Create #mubi'));
      await tester.pumpAndSettle();
      expect(dialogChip('Studios'), findsOneWidget);
      expect(dialogChip('Streaming'), shown ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('a new tag takes several categories; Season starts '
      'over', (tester) async {
    final container = await pumpApp(
      tester,
      const EntryFormScreen.create(type: MediaType.movies),
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Title',
      ),
      'A Fistful of Dollars',
    );
    await scrollTo(tester, find.text('Choose from your tags'));
    await tester.tap(find.text('Choose from your tags'));
    await tester.pumpAndSettle();
    await tester.enterText(pickerField(), 'sergio-leone');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Create #sergio-leone'));
    await tester.pumpAndSettle();
    Finder chip(String label) => find.descendant(
      of: find.byType(AppDialog),
      matching: find.widgetWithText(PillChip, label),
    );
    expect(find.textContaining('under Genres.'), findsOneWidget);
    await tester.tap(chip('Languages')); // Any category joins the first.
    await tester.pumpAndSettle();
    expect(find.textContaining('under Genres and Languages.'), findsOneWidget);
    await tester.tap(chip('Actors'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('under Genres, Languages and Actors.'),
      findsOneWidget,
    );
    // Season stands alone: picking it unpicks everything else.
    await tester.tap(chip('Season'));
    await tester.pumpAndSettle();
    expect(find.textContaining('under Season.'), findsOneWidget);
    expect(tester.widget<PillChip>(chip('Genres')).selected, isFalse);
    // And picking any other category unpicks Season.
    await tester.tap(chip('Mood'));
    await tester.pumpAndSettle();
    expect(find.textContaining('under Mood.'), findsOneWidget);
    expect(tester.widget<PillChip>(chip('Season')).selected, isFalse);
    await tester.tap(chip('Mood'));
    await tester.pumpAndSettle();
    expect(find.text('Pick at least one category.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Create tag'))
          .onPressed,
      isNull,
    );
    await tester.tap(chip('Directors'));
    await tester.pumpAndSettle();
    await tester.tap(chip('Actors'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create tag'));
    await tester.tap(find.text('Create tag'));
    await tester.pumpAndSettle();
    expect(find.text('New on this entry'), findsOneWidget);
    await done(tester);
    expect(find.text('#sergio-leone · Director'), findsOneWidget);
    expect(find.text('#sergio-leone · Actor'), findsOneWidget);
    await save(tester, 'Add');
    final library = repo(container).current!;
    expect(library.categoriesOf('sergio-leone'), [
      TagCategory.directors,
      TagCategory.actors,
    ]);
    expect(library.entries.last.tagCategories, {
      'sergio-leone': [TagCategory.directors, TagCategory.actors],
    });
  });

  group('a lookup ticks a genre and a language under their own meaning', () {
    testWidgets('a tag in one category is ticked as it is, whatever the '
        'suggestion is for', (tester) async {
      final container = await pumpApp(
        tester,
        const EntryFormScreen.create(
          match: LookupMatch(
            type: MediaType.games,
            title: 'Dead Space',
            source: 'igdb:1',
            tags: ['Horror', 'Puzzle', 'Epic', 'Classic'],
          ),
        ),
      );
      await scrollTo(tester, find.text('Tags'));
      // #horror is a genre of movies and books, #epic a mood, #classic in
      // Other: a game's lookup ticks each as it is, with no role and no
      // offer to make it a game genre.
      for (final tag in ['#horror', '#puzzle', '#epic', '#classic']) {
        expect(find.widgetWithText(TagChip, tag), findsOneWidget);
      }
      expect(find.text('Suggested · tap to add'), findsNothing);
      expect(find.textContaining('Game genre'), findsNothing);
      await save(tester, 'Add');
      final library = repo(container).current!;
      expect(library.categoriesOf('horror'), [TagCategory.genre]);
      expect(library.categoriesOf('epic'), [TagCategory.mood]);
      expect(library.entries.last.tags, [
        'horror',
        'puzzle',
        'epic',
        'classic',
      ]);
      expect(library.entries.last.tagCategories, isNull);
    });

    testWidgets('a tag in several categories, none of them the one the '
        'suggestion is for, goes on as it is', (tester) async {
      final fixture = loadFixture();
      final container = await pumpApp(
        tester,
        const EntryFormScreen.create(
          match: LookupMatch(
            type: MediaType.music,
            title: 'Buena Vista Social Club',
            source: 'deezer:album:1',
            creator: 'Buena Vista Social Club',
            tags: ['French'],
          ),
        ),
        library: fixture.copyWith(
          tags: {
            ...fixture.tags,
            TagCategory.other: [...fixture.tags[TagCategory.other]!, 'french'],
          },
        ),
      );
      await scrollTo(tester, find.text('Tags'));
      // Languages and Other, and the album's genre is neither: no offer.
      expect(find.text('#french · Language'), findsOneWidget);
      expect(find.text('#french · Other'), findsOneWidget);
      expect(find.textContaining('Music genre'), findsNothing);
      await save(tester, 'Add');
      final library = repo(container).current!;
      expect(library.categoriesOf('french'), [
        TagCategory.languages,
        TagCategory.other,
      ]);
      expect(library.entries.last.tagCategories, {
        'french': [TagCategory.languages, TagCategory.other],
      });
    });

    testWidgets('a genre in several genre categories but not the type\'s is '
        'offered with the new role', (tester) async {
      final fixture = loadFixture();
      await pumpApp(
        tester,
        const EntryFormScreen.create(
          match: LookupMatch(
            type: MediaType.music,
            title: 'Jock Jams',
            source: 'deezer:album:2',
            creator: 'Various Artists',
            tags: ['Horror'],
          ),
        ),
        library: fixture.copyWith(
          tags: {
            ...fixture.tags,
            TagCategory.gameGenre: [
              ...fixture.tags[TagCategory.gameGenre]!,
              'horror',
            ],
          },
        ),
      );
      await scrollTo(tester, find.text('Suggested · tap to add'));
      // As a known director who turns up in the cast.
      expect(
        find.widgetWithText(DashedChip, '#horror · Music genre'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(TagChip),
          matching: find.textContaining('#horror'),
        ),
        findsNothing,
      );
    });

    testWidgets('a tag in both is ticked as the genre of the type, and the '
        'language as a language', (tester) async {
      final fixture = loadFixture();
      final container = await pumpApp(
        tester,
        const EntryFormScreen.create(
          match: LookupMatch(
            type: MediaType.music,
            title: 'Buena Vista Social Club',
            source: 'deezer:album:1',
            creator: 'Buena Vista Social Club',
            tags: ['French'],
          ),
        ),
        library: fixture.copyWith(
          tags: {
            ...fixture.tags,
            TagCategory.musicGenre: [
              ...fixture.tags[TagCategory.musicGenre]!,
              'french',
            ],
          },
        ),
      );
      await scrollTo(tester, find.text('Tags'));
      expect(find.text('#french · Music genre'), findsOneWidget);
      expect(find.text('#french · Language'), findsNothing);
      await save(tester, 'Add');
      expect(repo(container).current!.entries.last.tagCategories, {
        'french': [TagCategory.musicGenre],
      });
    });

    testWidgets('the original language ticks Languages', (tester) async {
      final fixture = loadFixture();
      final container = await pumpApp(
        tester,
        const EntryFormScreen.create(
          match: LookupMatch(
            type: MediaType.movies,
            title: 'Amélie',
            source: 'tmdb:movie:194',
            language: 'fr',
          ),
        ),
        library: fixture.copyWith(
          tags: {
            ...fixture.tags,
            TagCategory.musicGenre: [
              ...fixture.tags[TagCategory.musicGenre]!,
              'french',
            ],
          },
        ),
      );
      await scrollTo(tester, find.text('Tags'));
      expect(find.text('#french · Language'), findsOneWidget);
      expect(find.text('#french · Music genre'), findsNothing);
      await save(tester, 'Add');
      expect(repo(container).current!.entries.last.tagCategories, {
        'french': [TagCategory.languages],
      });
    });
  });

  group('a lookup ticks a person per role', () {
    const match = LookupMatch(
      type: MediaType.movies,
      title: 'Gran Torino',
      source: 'tmdb:movie:13223',
      creator: 'Clint Eastwood',
      cast: ['Clint Eastwood', 'Bee Vang'],
    );

    testWidgets('the director who also stars is ticked as both', (
      tester,
    ) async {
      final container = await pumpApp(
        tester,
        const EntryFormScreen.create(match: match),
      );
      await scrollTo(tester, find.text('Tags'));
      expect(find.text('#clint-eastwood · Director'), findsOneWidget);
      expect(find.text('#clint-eastwood · Actor'), findsOneWidget);
      expect(find.bySemanticsLabel('Add #bee-vang'), findsOneWidget);
      await save(tester, 'Add');
      expect(repo(container).current!.entries.last.tagCategories, {
        'clint-eastwood': [TagCategory.directors, TagCategory.actors],
      });
    });

    testWidgets('a person the library has under another role is offered '
        'with the new one', (tester) async {
      final fixture = loadFixture();
      final container = await pumpApp(
        tester,
        const EntryFormScreen.create(match: match),
        library: fixture.copyWith(
          tags: {
            ...fixture.tags,
            TagCategory.actors: ['hilary-swank', 'morgan-freeman'],
          },
        ),
      );
      await scrollTo(tester, find.text('Suggested · tap to add'));
      // Ticked as the director, which is the tag's only category.
      expect(find.widgetWithText(TagChip, '#clint-eastwood'), findsOneWidget);
      expect(
        find.widgetWithText(DashedChip, '#clint-eastwood · Actor'),
        findsOneWidget,
      );
      await press(tester, find.bySemanticsLabel('Add #clint-eastwood · Actor'));
      expect(find.text('#clint-eastwood · Director'), findsOneWidget);
      expect(find.text('#clint-eastwood · Actor'), findsOneWidget);
      expect(find.byType(DashedChip), findsOneWidget); // #bee-vang.
      await save(tester, 'Add');
      final library = repo(container).current!;
      expect(library.categoriesOf('clint-eastwood'), [
        TagCategory.directors,
        TagCategory.actors,
      ]);
      expect(library.entries.last.tagCategories, {
        'clint-eastwood': [TagCategory.directors, TagCategory.actors],
      });
    });
  });
}
