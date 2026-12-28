// Captures the app for a visual check against the mockup. Writes
// screenshots/<name>.png (git-ignored) from the app process. The Linux
// window is the phone's 360 x 780 dp (Galaxy S25), so a capture is
// 720 x 1560 px. Run on the Linux dev target:
//
//   tool/test_headless.sh integration_test/screenshots_test.dart
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:library_app/features/library/coming_soon_screen.dart';
import 'package:library_app/features/library/home_sections.dart';
import 'package:library_app/data/covers/cover_files.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/covers/cover_store.dart';
import 'package:library_app/dev/fake_artists.dart';
import 'package:library_app/dev/fake_covers.dart';
import 'package:library_app/features/music/artist_photo_sheet.dart';
import 'package:library_app/features/music/artist_screen.dart';
import 'package:library_app/dev/fake_images.dart';
import 'package:library_app/dev/fake_music.dart';
import 'package:library_app/data/images/cover_size.dart';
import 'package:library_app/features/entry/album_match_review_screen.dart';
import 'package:library_app/features/entry/entry_details_sheet.dart';
import 'package:library_app/features/music/music_tab.dart';
import 'package:library_app/features/settings/entry_view.dart';
import 'package:library_app/features/shell/app_shell.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/lookup/lookup_failure.dart';
import 'package:library_app/data/lookup/lookup_source.dart';
import 'package:library_app/dev/demo_links.dart';
import 'package:library_app/features/library_data/library_data_screen.dart';
import 'package:library_app/features/library_data/broken_links_screen.dart';
import 'package:library_app/data/lookup/lookup_providers.dart';
import 'package:library_app/data/lookup/lookup_match.dart';
import 'package:library_app/data/lookup/public_rating.dart';
import 'package:library_app/features/entry/public_rating_line.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/dev/fake_github_api.dart';
import 'package:library_app/widgets/app_icons.dart';
import 'package:library_app/dev/disc_albums.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/dev/linked_albums.dart';
import 'package:library_app/dev/long_lists.dart';
import 'package:library_app/features/library/sort_sheet.dart';
import 'package:library_app/features/music/artist_index.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/data/storage/connection_store.dart';
import 'package:library_app/features/entry/dropped_season_dialog.dart';
import 'package:library_app/features/entry/entry_form_screen.dart';
import 'package:library_app/features/entry/new_entry_screen.dart';
import 'package:library_app/features/entry/platform_picker_sheet.dart';
import 'package:library_app/features/first_run/first_run_flow.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/features/library/filter_sheet.dart';
import 'package:library_app/features/library/library_filter.dart';
import 'package:library_app/features/library/library_filter_provider.dart';
import 'package:library_app/features/library/library_sort.dart';
import 'package:library_app/features/plans/plan_entry_sheet.dart';
import 'package:library_app/features/plans/when_sheet.dart';
import 'package:library_app/features/settings/display_preferences.dart';
import 'package:library_app/theme/app_theme.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/just_released.dart';
import 'package:library_app/features/library/just_released_card.dart';
import 'package:library_app/features/upcoming/just_released_state.dart';
import 'package:library_app/features/shell/floating_nav_bar.dart';
import 'package:library_app/data/sync/notice.dart';
import 'package:library_app/data/sync/replay.dart';
import 'package:library_app/data/sync/sync_status.dart';
import 'package:library_app/features/sync/sync_state.dart';
import 'package:library_app/main.dart';
import 'package:library_app/widgets/app_dialog.dart';
import 'package:library_app/widgets/chips.dart';
import 'package:library_app/widgets/cover_choice.dart';
import 'package:library_app/widgets/search_field.dart';
import 'package:library_app/widgets/underline_tabs.dart';
import 'package:library_app/widgets/entry_row.dart';
import 'package:library_app/features/entry/tag_picker_sheet.dart';
import 'package:library_app/features/library/upcoming.dart';
import 'package:library_app/widgets/tag_group.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/tag_category.dart';
import 'package:library_app/features/settings/settings_screen.dart';
import 'package:library_app/widgets/switch_row.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps the whole app, including sheets, dialogs and menus in the root
/// overlay, so a capture shows what the user sees.
final _root = GlobalKey();

/// The repo the first run talks to: the mockup's three files, in memory.
/// [latency] lets a walk capture the "Connecting…" and "Creating…" states.
Override _demoGitHub({Duration latency = Duration.zero}) {
  final fixture = File(FixtureLibraryRepository.assetPath).readAsStringSync();
  final github = FakeGitHubApi.demo(fixture, latency: latency);
  return gitHubApiFactoryProvider.overrideWithValue(
    ({required token, required repository}) => github,
  );
}

const _demoLatency = Duration(milliseconds: 300);

/// Settings › Library connection as the artboard draws it: synced a few minutes
/// ago. The fixture has no sync of its own.
final _syncedRecently = syncStatusProvider.overrideWithValue(
  AsyncValue.data(
    SyncStatus(lastSynced: DateTime.now().subtract(const Duration(minutes: 3))),
  ),
);

/// A status segment of the type view.
Finder segment(String label) =>
    find.descendant(of: find.byType(StatusChips), matching: find.text(label));

/// Scrolls Add / edit entry down until [finder] is built and in view: the
/// form is a lazy list, so a row far down is not there to ensureVisible.
Future<void> scrollFormTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byType(EntryFormScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// Library › Tag picker: all Authors, create a tag and Add / edit entry › New
/// tag: from a category's page: the Authors page opened from a book's tag
/// picker, a name typed that is no tag yet, the dialog with Authors picked,
/// and the page again with the new tag ticked.
Future<void> walkTagListCreate(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  final long = padForLongLists(
    withLinkedAlbums(
      decodeLibrary(
        await File(FixtureLibraryRepository.assetPath).readAsString(),
      ),
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: () async => encodeLibrary(long)),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await pickChip(tester, 'Books');
  await tester.tap(find.byType(EntryRow).first);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Edit'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
  // The tag box opens the picker.
  final tagBox = find.bySemanticsLabel(RegExp('^Tags, '));
  await scrollFormTo(tester, tagBox);
  await tester.tap(tagBox);
  await tester.pumpAndSettle();
  final authorsRow = find.widgetWithText(TagGroupRow, 'Authors');
  await tester.ensureVisible(authorsRow);
  await tester.pumpAndSettle();
  await tester.tap(authorsRow);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).last, 'Fredrik Backman');
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a28-tag-list-create');
  await tester.tap(find.bySemanticsLabel('Create #fredrik-backman in Authors'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}d10-new-tag-from-category');
  await tester.ensureVisible(find.text('Create tag'));
  await tester.tap(find.text('Create tag'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a28-tag-list-created');
}

/// The day the home captures look from: the fixture's newest entry is six
/// days old then, so Recently added has rows (Library › Home).
final homeDay = DateTime(2026, 10, 11);

Future<void> capture(WidgetTester tester, String name) async {
  final boundary =
      _root.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('screenshots/$name.png');
  await file.create(recursive: true);
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  debugPrint('Wrote ${file.absolute.path}');
}

/// The home's header is part of its scroll (Library › Home), so after a list
/// has been scrolled the search box or the chips may be off screen and not
/// built: jump every vertical list back to the top first.
Future<void> revealHeader(WidgetTester tester) async {
  final vertical = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  var moved = false;
  for (final element in vertical.evaluate()) {
    final position =
        ((element as StatefulElement).state as ScrollableState).position;
    if (position.pixels > 0) {
      position.jumpTo(0);
      moved = true;
    }
  }
  if (moved) await tester.pumpAndSettle();
}

/// The home's vertical list (the header scrolls with it), for scrolling to
/// a row.
Finder homeList() => find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .first;

/// The filter sheet's own scroll view, not the Released row inside it.
Finder sheetList() => find
    .descendant(of: find.byType(FilterSheet), matching: find.byType(Scrollable))
    .first;

/// Scrolls the chip row (lazy, so a far chip is not built yet) and taps.
Future<void> pickChip(WidgetTester tester, String label) async {
  await revealHeader(tester);
  final chip = find.widgetWithText(ScrollingTab, label);
  final row = find.byWidgetPredicate(
    (w) => w is ListView && w.scrollDirection == Axis.horizontal,
  );
  await tester.dragUntilVisible(
    chip,
    row,
    Offset(label == 'Home' ? 80 : -80, 0),
  );
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

/// Taps a tag chip in the filter sheet, scrolling the sheet until the chip
/// is clear of the pinned footer (the groups are A to Z, so #horror is
/// not at the top).
Future<void> tapSheetChip(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(PillChip, label);
  await tester.scrollUntilVisible(
    chip,
    80,
    scrollable: find
        .descendant(
          of: find.byType(FilterSheet),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

/// Closes the open sheet with the system back, like the phone's gesture. A tall
/// sheet (Music › Album with track ratings) can leave no scrim to tap on a 780
/// dp screen.
Future<void> closeSheet(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Waits (up to 3 s) until at least [count] images are on screen: covers
/// come from the fake fetcher through the file system, off the frame
/// clock, so settling alone can capture the placeholders.
Future<void> waitForImages(WidgetTester tester, {int count = 1}) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (find.byType(Image).evaluate().length >= count) break;
  }
  await tester.pumpAndSettle();
}

/// Apple Music on the phone at [scale] (DESIGN.md 10c "Apple Music on
/// demand" and 10e): Add / edit entry › Music search: match not shown and
/// the two Extended search states, Pick a cover: more covers found; Music ›
/// Artist, text view with its photo, Artist photo, larger and its "no photo
/// yet" state, Pick a photo and its states, Artist photo: your pick wasn't
/// saved; Settings › Library data: artist photos not ready yet, and
/// ready; Settings › Artists without a photo. Captures are prefixed
/// "large-text-" above 1.
Future<void> walkArtistPhotos(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  const dirtId = 'music/dirt-alice-in-chains';
  final directory = Directory.systemTemp.createTempSync('libri-walk-artists');
  addTearDown(() => directory.deleteSync(recursive: true));
  final store = fakeCoverStore(directory: directory);
  final remote = store.remote! as FakeCoverRemote;
  await tester.runAsync(store.refresh);
  final sources = FakeCoverSources(
    photo: fakeCoverPng('a-photo', square: true),
    file: fakeCoverPng('a-file', square: true),
    clipboard: fakeCoverPng('copied', square: true),
  );
  final pictures = FakeCoverPictures(size: (1000, 1000));
  final fixture = withLinkedAlbums(
    decodeLibrary(
      await rootBundle.loadString(FixtureLibraryRepository.assetPath),
    ),
  );
  final library = fixture.copyWith(
    entries: [
      ...fixture.entries,
      Entry(
        id: 'music/impera-ghost',
        type: MediaType.music,
        title: 'Impera',
        source: 'fake:impera',
        released: const Released(2022),
        creator: 'Ghost',
        status: EntryStatus.done,
        added: DateTime(2026, 10, 1),
        kind: EntryKind.album,
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // Apple has no photo for Pink Floyd here.
        ...fakeLookupOverrides(
          appleArtists: FakeAppleArtists(noPhoto: {'pink-floyd'}),
        ),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(
            loadJson: () async => encodeLibrary(library),
          ),
        ),
        coverStoreProvider.overrideWithValue(store),
        coverSourcesProvider.overrideWithValue(sources),
        coverPicturesProvider.overrideWithValue(pictures),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  Future<void> push(Widget screen) async {
    unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => screen)));
    await tester.pumpAndSettle();
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// The store and the image cache work off the real clock.
  Future<void> settle({int images = 1}) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await waitForImages(tester, count: images);
  }

  // The music search's footer, and what Extended search adds.
  await tester.tap(find.byType(AddButton));
  await tester.pumpAndSettle();
  final music = find.widgetWithText(ScrollingTab, 'Music');
  await tester.dragUntilVisible(
    music,
    find.byWidgetPredicate(
      (w) => w is ListView && w.scrollDirection == Axis.horizontal,
    ),
    const Offset(-80, 0),
  );
  await tester.pumpAndSettle();
  await tester.tap(music);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'But We Did');
  await tester.pump(NewEntryScreen.debounce);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a56-music-match-not-shown');
  await tester.tap(find.text('Extended search'));
  await tester.pumpAndSettle();
  await waitForImages(tester);
  await capture(tester, '${prefix}a56-music-extended-more');
  // The button took the focus: the field gets it back first.
  await tester.tap(find.byType(TextField));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'ghost');
  await tester.pump(NewEntryScreen.debounce);
  await waitForImages(tester, count: 5);
  await tester.tap(find.text('Extended search'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a56-music-extended-none');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();

  // Pick a cover for an album: more covers on demand.
  await push(EntryFormScreen.edit(library.entryById(dirtId)!));
  await waitForImages(tester);
  await tester.tap(find.bySemanticsLabel('Cover. Tap to change'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 3);
  const more = 'None of these? Search for more covers';
  await tester.ensureVisible(find.text(more));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a56-cover-more-link');
  await tester.tap(find.text(more));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 6);
  await capture(tester, '${prefix}a56-cover-more-found');
  await tester.tap(find.text('Done').last);
  await tester.pumpAndSettle();
  await back();

  // An artist's page, text view: the round photo (a library cover for
  // now), larger, and the picker.
  await push(const ArtistScreen(name: 'Alice in Chains'));
  await settle();
  await capture(tester, '${prefix}a56-artist-text-view');
  final photo = find.bySemanticsLabel(
    'Alice in Chains. Tap to see the photo larger and change it',
  );
  await tester.tap(photo);
  await tester.pumpAndSettle();
  await settle();
  // No file of their own yet: the larger view says so.
  await capture(tester, '${prefix}a56-artist-photo-larger-none');
  await tester.tap(find.text('Add a photo'));
  await tester.pumpAndSettle();
  await settle(images: 4);
  await capture(tester, '${prefix}a56-artist-pick-photo');
  await tester.tap(find.text('Upload'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a56-artist-pick-upload-from');
  await tester.tap(find.text('Photo library'));
  await tester.pumpAndSettle();
  await settle(images: 4);
  await capture(tester, '${prefix}a56-artist-pick-own');
  await tester.tap(find.text('Done').last);
  await tester.pumpAndSettle();
  await settle();
  await capture(tester, '${prefix}a56-artist-with-own-photo');
  await tester.tap(photo);
  await tester.pumpAndSettle();
  await settle();
  await capture(tester, '${prefix}a56-artist-photo-larger');
  await tester.tap(find.byTooltip('Close'));
  await tester.pumpAndSettle();
  await back();

  // Several artists of the name: the others, loaded on demand.
  await push(const ArtistScreen(name: 'Ghost'));
  await settle();
  // A long press shows the photo larger; the picker is its button.
  await tester.longPress(find.text('Ghost').first);
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(' photo').last);
  await tester.pumpAndSettle();
  await settle(images: 3);
  await tester.tap(find.textContaining('Not the right artist?'));
  await tester.pumpAndSettle();
  await settle(images: 6);
  await capture(tester, '${prefix}a56-artist-pick-others');
  await tester.tap(find.text('Done').last);
  await tester.pumpAndSettle();
  await back();

  // No photo found: the album covers and Upload.
  await push(const ArtistScreen(name: 'Pink Floyd'));
  await settle();
  await tester.longPress(find.text('Pink Floyd').first);
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(' photo').last);
  await tester.pumpAndSettle();
  await settle(images: 2);
  await capture(tester, '${prefix}a56-artist-pick-none');
  await tester.tap(find.text('Done').last);
  await tester.pumpAndSettle();

  // A pick another device's photo replaced.
  final context = tester.element(find.byType(ArtistScreen));
  showDroppedPhotos(context, const [
    DroppedPhoto(path: 'artists/pink-floyd.jpg', name: 'Pink Floyd'),
  ]);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a56-artist-photo-dropped');
  ScaffoldMessenger.of(context).clearSnackBars();
  await tester.pumpAndSettle();
  await back();

  // The Artists tab with photos: the file, else a library cover.
  await pickChip(tester, 'Music');
  await pickView(tester, 'List with photos');
  await settle(images: 5);
  await capture(tester, '${prefix}a56-music-artists-list');
  await pickView(tester, 'Grid with photos');
  await settle(images: 6);
  await capture(tester, '${prefix}a56-music-artists-grid');
  await pickView(tester, 'Text');

  // Settings › Library data: waiting for the desktop, then counts.
  Future<void> showArtistRow() async {
    await tester.scrollUntilVisible(
      find.text('Artist photos'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(LibraryDataScreen),
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  await push(const LibraryDataScreen());
  await showArtistRow();
  await capture(tester, '${prefix}a56-library-data-artist-photos-waiting');
  remote.files['artists/_missing.json'] = Uint8List.fromList(
    '{\n  "version": 1,\n  "backfilled": "2026-11-15",\n  "artists": {}\n}\n'
        .codeUnits,
  );
  await tester.runAsync(store.refresh);
  await tester.pumpAndSettle();
  await showArtistRow();
  await capture(tester, '${prefix}a56-library-data-artist-photos');
  // Review: every artist with no file of their own.
  await tester.tap(find.text('Review').last);
  await tester.pumpAndSettle();
  await settle(images: 4);
  await capture(tester, '${prefix}a56-artists-without-photo');
  await back();
  await back();
}

/// A tag chip inside one group of the tag picker or the filter sheet.
Finder pickerChip(String group, String tag) => find.descendant(
  of: find.widgetWithText(TagGroup, group),
  matching: find.widgetWithText(PillChip, tag),
);

/// A category chip in a dialog (Add / edit entry › New tag: confirm and
/// pick a category; the tag categories dialog).
Finder dialogChip(String label) => find.descendant(
  of: find.byType(AppDialog),
  matching: find.widgetWithText(PillChip, label),
);

Finder dialogText(String text) =>
    find.descendant(of: find.byType(AppDialog), matching: find.text(text));

Future<void> pickView(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Change view'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// Show & seasons at [scale]: the show rows with a new season,
/// the Seasons section with few and many seasons, all seasons, the status
/// sheet with catch-up, and a season's episodes out and airing. Severance
/// gets a new season 3 (the daily check's work, applied directly).
/// Captures are prefixed "large-text-" above 1.
Future<void> walkSeasons(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.text('Library').first),
  );
  final today = DateTime.now();
  await container
      .read(libraryRepositoryProvider)
      .apply(
        AddSeasons('shows/severance-2022', [
          Season(
            season: 3,
            released: Released(today.year, today.month, today.day),
            fresh: true,
          ),
        ]),
      );
  await tester.pumpAndSettle();

  Future<void> openShow(String title) async {
    await tester.scrollUntilVisible(
      find.text(title),
      200,
      scrollable: homeList(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(title).last);
    await tester.pumpAndSettle();
  }

  Future<void> toSeasons() async {
    await tester.ensureVisible(find.text('SEASONS'));
    await tester.pumpAndSettle();
  }

  await pickChip(tester, 'Shows');
  await capture(tester, '${prefix}a1-shows-new-season');

  // Show & seasons › New season just out.
  await openShow('Severance');
  await capture(tester, '${prefix}a30-show-new-season');
  await toSeasons();
  await capture(tester, '${prefix}a30-show-new-season-seasons');
  await closeSheet(tester);

  // Show & seasons › Show with seasons: a few seasons, all listed.
  await revealHeader(tester);
  await openShow('Twin Peaks');
  await toSeasons();
  await capture(tester, '${prefix}a29-show-seasons');
  // Add / edit entry › Edit a show: a show's seasons in the form.
  await tester.ensureVisible(find.text('Edit'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text('Seasons'),
    100,
    scrollable: find
        .descendant(
          of: find.byType(EntryFormScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Seasons'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a8-edit-show-seasons');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);

  // Show & seasons › Many seasons, then All seasons.
  await revealHeader(tester);
  await openShow('What We Do in the Shadows');
  await tester.ensureVisible(find.text('All 6 seasons'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a31-show-many-seasons');
  await tester.tap(find.text('All 6 seasons'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a32-all-seasons');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);

  // Show & seasons › One season: its status in the Status row's pill, the sheet
  // titled with the show; Episodes of a one-season show: its season; Season 2
  // announced: a second season appears.
  await revealHeader(tester);
  await openShow('The Haunting of Hill House');
  await capture(tester, '${prefix}a34-show-one-season');
  await tester.tap(find.bySemanticsLabel(RegExp('^Status: ')));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a34-show-one-season-status');
  await closeSheet(tester);
  final onlySeason = find.bySemanticsLabel(RegExp(r'^Season 1, .*Episodes$'));
  await tester.ensureVisible(onlySeason);
  await tester.pumpAndSettle();
  await tester.tap(onlySeason);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a41-season-one-season-show');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);
  await container
      .read(libraryRepositoryProvider)
      .apply(
        AddSeasons('shows/the-haunting-of-hill-house-2018', [
          Season(season: 2, released: Released(today.year + 1), fresh: true),
        ]),
      );
  await tester.pumpAndSettle();
  await revealHeader(tester);
  await openShow('The Haunting of Hill House');
  await tester.ensureVisible(find.text('SEASONS'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a35-show-season-announced');
  await closeSheet(tester);

  // Show & seasons › Announced season dropped: a dropped season the user had
  // given a status.
  final hillHouse = (await container.read(libraryRepositoryProvider).load())
      .entryById('shows/the-haunting-of-hill-house-2018')!;
  unawaited(
    showDroppedSeasonDialog(
      tester.element(find.text('Library').first),
      show: hillHouse,
      season: 2,
      status: EntryStatus.want,
    ),
  );
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a36-season-dropped');
  await tester.tap(find.text('Keep it'));
  await tester.pumpAndSettle();

  // Show & seasons › All seasons, just added: catch up: the status sheet with
  // catch-up.
  await revealHeader(tester);
  await openShow('Stranger Things');
  final pill = find.bySemanticsLabel(RegExp('^Season 5 status: '));
  await tester.ensureVisible(pill);
  await tester.pumpAndSettle();
  await tester.tap(pill);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a33-season-status-catch-up');
  await closeSheet(tester);

  // Show & seasons › Season episodes (all out): a season out on one day; Season
  // episodes (airing weekly): one airing weekly (the fake's Severance season 3,
  // from today).
  Future<void> openSeasonRow(int season) async {
    final row = find.bySemanticsLabel(RegExp('^Season $season, .*Episodes\$'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  await openSeasonRow(1);
  await capture(tester, '${prefix}a39-season-episodes');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);
  await revealHeader(tester);
  await openShow('Severance');
  await openSeasonRow(3);
  await capture(tester, '${prefix}a40-season-airing');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);

  // Show & seasons › Anime with seasons (Frieren): an anime series, laid out
  // like a show in the anime color; Anime season episodes: its season 2.
  await revealHeader(tester);
  await pickChip(tester, 'Anime');
  await capture(tester, '${prefix}a1-anime-with-seasons');
  await openShow("Frieren: Beyond Journey's End");
  await toSeasons();
  await capture(tester, '${prefix}a43-anime-seasons');
  await openSeasonRow(2);
  await capture(tester, '${prefix}a44-anime-season-episodes');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  // Add / edit entry › Edit an anime: split into seasons: the Split into
  // field under Seasons (the fake offers AniList's two seasons and the
  // TMDB show's one); Split into: pick a split: its sheet.
  await tester.ensureVisible(find.text('Edit'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text('Split into'),
    100,
    scrollable: find
        .descendant(
          of: find.byType(EntryFormScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first,
  );
  await tester.pumpAndSettle();
  // A nudge back up, so the Seasons label sits above the field as drawn.
  await tester.drag(find.byType(EntryFormScreen), const Offset(0, 40));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a49-edit-anime-split');
  await tester.tap(find.text('Split into'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a50-split-sheet');
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);
}

/// A series as one row of a long type list (Library › Movies, text view;
/// list and grid with covers), the series page it opens (Library › Series
/// page (from a series row)), its menu, Series cover and Choose what to show
/// sheets, a hidden part (Library › Series page: hidden parts) and a list
/// the lookup could not update (Library › Series page: couldn't update), at
/// [scale]. The
/// movies are padded to three screens, so The Lord of the Rings' two parts
/// group. Captures are prefixed "large-text-" above 1.
Future<void> walkSeriesRows(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  final source = _FlakySeries();
  final long = padForLongLists(
    withLinkedAlbums(
      decodeLibrary(
        await File(FixtureLibraryRepository.assetPath).readAsString(),
      ),
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(source: source),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: () async => encodeLibrary(long)),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  final row = find.text('The Lord of the Rings');
  Future<void> toRow() async {
    await tester.scrollUntilVisible(row, 200, scrollable: homeList());
    await tester.pumpAndSettle();
  }

  // Title order: the row sits where its first part would, among the T's.
  await pickChip(tester, 'Movies');
  await tester.tap(find.text('Newest added'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Title, A to Z'));
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
  await toRow();
  await capture(tester, '${prefix}l4-series-row-text');
  await revealHeader(tester);
  await pickView(tester, 'List with covers');
  await toRow();
  await waitForImages(tester, count: 3);
  await capture(tester, '${prefix}l4-series-row-list');
  await revealHeader(tester);
  await pickView(tester, 'Grid with covers');
  await toRow();
  // The scroll stops with the tile's title in view; bring its cover and
  // badge down too, and let the fast-scroll thumb fade.
  await tester.drag(homeList(), const Offset(0, 260));
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 3);
  await capture(tester, '${prefix}l4-series-row-grid');
  // The same rows on light: the series badge and the Done disc are the
  // same solid white mark (the Library "Light theme, the rule" note).
  final preferences = ProviderScope.containerOf(
    tester.element(find.text('Library').first),
  ).read(displayPreferencesProvider.notifier);
  preferences.setThemeMode(ThemeMode.light);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}light-l4-series-row-grid');
  preferences.setThemeMode(ThemeMode.dark);
  await tester.pumpAndSettle();

  // Library › Series page (from a series row), then its cover sheet.
  await tester.tap(row);
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 0);
  await capture(tester, '${prefix}l5-series-page');
  Future<void> menu(String item) async {
    await tester.tap(find.byTooltip('Series options'));
    await tester.pumpAndSettle();
    if (item == 'Series cover') {
      await capture(tester, '${prefix}l5-series-menu');
    }
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

  await menu('Series cover');
  await waitForImages(tester, count: 2);
  await capture(tester, '${prefix}l5-series-cover');
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
  // Library › Series page: choose what to show, then hidden parts.
  await menu('Choose what to show');
  final returnOfTheKing = find.bySemanticsLabel('The Return of the King');
  await tester.tap(returnOfTheKing);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}l5-series-show');
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}l5-series-hidden');
  await menu('Choose what to show');
  await tester.tap(returnOfTheKing);
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
  // Library › Series page: couldn't update. A week on, the lookup does not
  // answer, so the stored list shows with the line.
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  source.failing = true;
  final later = DateTime.now().add(const Duration(days: 8));
  seasonClock = () => later;
  addTearDown(() => seasonClock = DateTime.now);
  await tester.tap(row);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}l5-series-not-updated');
  source.failing = false;
  seasonClock = DateTime.now;
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await revealHeader(tester);
  await pickView(tester, 'Text');
  await tester.tap(find.text('Title, A to Z'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Newest added'));
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
}

/// Acting on a title in a plan, dark and light: the ✓/+ toggle in "All
/// Christmas" with its Undo toast, and the long-press sheet for a title in
/// the plan and for one outside it (Plans › Plan (Christmas, all tab), Plan
/// (Christmas, all tab, removed), Plan entry actions (long-press) and Plan
/// entry actions (all tab, long-press)), with Move to plan and Status.
Future<void> walkPlanActions(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Plans'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Christmas 2026'));
  await tester.pumpAndSettle();

  Future<void> tapText(String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  // The row's own handler: under the live test binding a second long press on
  // a row whose first one opened a sheet is lost, in any InkWell (the press's
  // cancel event never arrives). A finger, and the widget tests, are fine.
  Future<void> hold(String title) async {
    final row = tester.widget<InkResponse>(
      find
          .ancestor(
            of: find.text(title),
            matching: find.byWidgetPredicate(
              (w) => w is InkResponse && w.onLongPress != null,
            ),
          )
          .first,
    );
    row.onLongPress!();
    await tester.pumpAndSettle();
  }

  Future<void> round(String p) async {
    await hold('Klaus');
    await capture(tester, '${p}plan-actions');
    await tapText('Move to plan');
    await capture(tester, '${p}plan-actions-move');
    await closeSheet(tester);
    await hold('Klaus');
    await tapText('Status');
    await capture(tester, '${p}plan-actions-status');
    await closeSheet(tester);
    await tapText('All Christmas');
    await capture(tester, '${p}plan-pool-christmas');
    await hold('The Nightmare Before Christmas');
    await capture(tester, '${p}plan-actions-all-tab');
    await closeSheet(tester);
    await tester.tap(find.bySemanticsLabel('Remove from plan: Klaus'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}plan-pool-removed');
    await tapText('Undo');
    await tapText('This plan');
  }

  await round(prefix);
  final preferences = ProviderScope.containerOf(
    tester.element(find.byType(LibraryApp)),
  ).read(displayPreferencesProvider.notifier);
  preferences.setThemeMode(ThemeMode.light);
  await tester.pumpAndSettle();
  await round('${prefix}light-');
  preferences.setThemeMode(ThemeMode.dark);
  await tester.pumpAndSettle();
}

/// Library › Cover, larger and its states at [scale]: a title from the
/// grid, a series with Choose series cover and its sheet, a title with no
/// cover yet, an artist, and a title on light, where the view stays dark;
/// and the Movies and Shows grids, whose rows are spaced alike now that a
/// show has its years as a second line (the Library "Grid cells" note).
/// The movies are padded to three screens, so The Lord of the Rings'
/// parts group. Captures are prefixed "large-text-" above 1.
/// Plans › Plan form (edit), Plan form dates sheet, Plan (Christmas, this
/// plan) and Plans list: a plan's own dates, set on Christmas 2026 through
/// the sheet, then on the form, in the plan's header and on its card in the
/// plans list; Halloween 2026 shows its items' range on the timeline. Dark,
/// then light.
Future<void> walkPlanDates(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  // In the plan's month, so the sheet opens on December and Christmas is
  // active once it has its dates.
  seasonClock = () => DateTime(2026, 12, 12);
  addTearDown(() => seasonClock = DateTime.now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Plans'));
  await tester.pumpAndSettle();

  Future<void> plansTab() async {
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Plans'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> day(String label) async {
    final cell = find.descendant(
      of: find.byType(WhenSheet),
      matching: find.bySemanticsLabel(label),
    );
    await tester.ensureVisible(cell);
    await tester.pumpAndSettle();
    await tester.tap(cell);
    await tester.pump();
  }

  Future<void> round(String p, {required bool pick}) async {
    await tester.tap(find.text('Christmas 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Plan options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(pick ? 'No dates' : 'Dec 1–24'));
    await tester.pumpAndSettle();
    if (pick) {
      await day('Tue Dec 1');
      await day('Thu Dec 24');
      await tester.pumpAndSettle();
    }
    await capture(tester, '${p}plan-dates-sheet');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}s9-edit-plan-dates');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}plan-header-dates');
    await plansTab();
    await capture(tester, '${p}s5-plans-dates');
    await tester.tap(find.text('Halloween 2026'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}plan-header-dates-timeline');
    await plansTab();
  }

  await round(prefix, pick: true);
  final preferences = ProviderScope.containerOf(
    tester.element(find.byType(LibraryApp)),
  ).read(displayPreferencesProvider.notifier);
  preferences.setThemeMode(ThemeMode.light);
  await tester.pumpAndSettle();
  await round('${prefix}light-', pick: false);
  preferences.setThemeMode(ThemeMode.dark);
  await tester.pumpAndSettle();
}

Future<void> walkLargerCover(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  final fixture = withLinkedAlbums(
    decodeLibrary(
      await File(FixtureLibraryRepository.assetPath).readAsString(),
    ),
  );
  final long = padForLongLists(fixture);
  final mummy = fixture.entries.firstWhere((e) => e.title == 'The Mummy');
  // A title the lookup finds nothing for.
  final library = long.copyWith(
    entries: [
      ...long.entries,
      Entry(
        id: 'movies/werwulf-2027',
        type: MediaType.movies,
        title: 'Werwulf',
        released: const Released(2027),
        status: EntryStatus.want,
        added: mummy.added,
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(
          source: FakeLookupSource(noMatches: const {'werwulf'}),
        ),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(
            loadJson: () async => encodeLibrary(library),
          ),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  Future<void> press(String title) async {
    // A placeholder cover writes the title too, so there may be two.
    for (var i = 0; i < 200 && find.text(title).evaluate().isEmpty; i++) {
      await tester.drag(homeList(), const Offset(0, -300));
      await tester.pump();
    }
    await tester.ensureVisible(find.text(title).last);
    await tester.pumpAndSettle();
    await tester.longPress(find.text(title).last);
    await tester.pumpAndSettle();
    await waitForImages(tester);
  }

  Future<void> close() async {
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await revealHeader(tester);
  }

  await pickChip(tester, 'Movies');
  await tester.tap(find.text('Newest added'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Title, A to Z'));
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
  await pickView(tester, 'Grid with covers');
  await waitForImages(tester, count: 6);
  await capture(tester, '${prefix}peek-grid-movies');

  // A title, from the grid.
  await press('The Mummy');
  await capture(tester, '${prefix}peek-cover-larger');
  await close();

  // A series: its cover, then the covers of its parts; a tap picks.
  await press('The Lord of the Rings');
  await capture(tester, '${prefix}peek-cover-larger-series');
  await tester.tap(find.text('Choose series cover'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 3);
  await capture(tester, '${prefix}peek-cover-larger-series-pick');
  await tester.tap(find.byType(CoverChoice).last);
  await tester.pumpAndSettle();
  await waitForImages(tester);
  await capture(tester, '${prefix}peek-cover-larger-series-picked');
  await close();

  // No cover yet.
  await press('Werwulf');
  await capture(tester, '${prefix}peek-cover-larger-none');
  await close();

  // On light the view is dark all the same.
  final preferences = ProviderScope.containerOf(
    tester.element(find.text('Library').first),
  ).read(displayPreferencesProvider.notifier);
  preferences.setThemeMode(ThemeMode.light);
  await tester.pumpAndSettle();
  await press('The Mummy');
  await capture(tester, '${prefix}light-peek-cover-larger');
  await close();
  preferences.setThemeMode(ThemeMode.dark);
  await tester.pumpAndSettle();

  // From the text view, where it is the way to see a cover.
  await pickView(tester, 'Text');
  await press('The Mummy');
  await capture(tester, '${prefix}peek-cover-larger-from-text');
  await close();
  await tester.tap(find.text('Title, A to Z'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Newest added'));
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();

  // The Shows grid: the years under every title, rows spaced as on Movies.
  await pickChip(tester, 'Shows');
  await pickView(tester, 'Grid with covers');
  await waitForImages(tester, count: 6);
  await capture(tester, '${prefix}peek-grid-shows');
  await pickView(tester, 'Text');
  await pickChip(tester, 'Anime');
  await pickView(tester, 'Grid with covers');
  await waitForImages(tester, count: 6);
  await capture(tester, '${prefix}peek-grid-anime');
  await pickView(tester, 'Text');

  // An artist, from the grid with photos.
  await pickChip(tester, 'Music');
  await pickView(tester, 'Grid with photos');
  await waitForImages(tester, count: 6);
  await press('Alice in Chains');
  await capture(tester, '${prefix}peek-cover-larger-artist');
  await close();
  await pickView(tester, 'Text');
}

/// Library › Movie in a series (The Lord of the Rings), Book in a long series
/// (Berserk 43) and All volumes in a series at [scale], with the Series and
/// Number fields of Add / edit entry and an anime's kind control. Captures
/// are prefixed "large-text-" above 1.
Future<void> walkSeries(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  Future<void> openRow(String title) async {
    await tester.scrollUntilVisible(
      find.text(title),
      200,
      scrollable: homeList(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(title).last);
    await tester.pumpAndSettle();
  }

  Future<void> toSeries() async {
    await tester.ensureVisible(find.text('SERIES'));
    await tester.pumpAndSettle();
  }

  Future<void> openEdit() async {
    await tester.ensureVisible(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
  }

  // Library › Movie in a series: three parts, all listed, this one marked.
  await pickChip(tester, 'Movies');
  await pickView(tester, 'List with covers');
  await openRow('The Lord of the Rings: The Fellowship of the Ring');
  await toSeries();
  await capture(tester, '${prefix}a45-movie-in-series');
  // Add / edit entry: the Series and Number fields under the director.
  await openEdit();
  await capture(tester, '${prefix}a45-edit-movie-series');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);

  // Library › Book in a long series: a window of three and "All 43 volumes";
  // All volumes in a series: the full list, scrolled to this one.
  await revealHeader(tester);
  await pickChip(tester, 'Books');
  await pickView(tester, 'List with covers');
  await openRow('Berserk, Vol. 43');
  await toSeries();
  await capture(tester, '${prefix}a46-book-long-series');
  await tester.ensureVisible(find.text('All 43 volumes'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('All 43 volumes'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a47-all-volumes');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);

  // Add / edit entry for an anime from before kinds: Series or movie, unpicked.
  await revealHeader(tester);
  await pickChip(tester, 'Anime');
  await openRow('Spirited Away');
  await openEdit();
  await capture(tester, '${prefix}a48-edit-anime-kind');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);
}

/// Entry › Details: movie, game and book with their public rating under
/// "Rating", and Entry › Details: movie (rating source, long-press): the
/// tooltip that names the source, for TMDB and for a Steam fallback. In
/// dark, or in light with [light]; captures are prefixed "light-" and, at
/// a [scale] above 1, "large-text-".
Future<void> walkPublicRating(
  WidgetTester tester, {
  bool light = false,
  double scale = 1,
}) async {
  final prefix = '${light ? 'light-' : ''}${scale == 1 ? '' : 'large-text-'}';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(
          source: FakeLookupSource(
            ratingsBySource: const {
              'Hades': PublicRating(
                score: 92,
                scale: 100,
                source: 'Steam',
                detail: '92% positive',
              ),
            },
          ),
        ),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (light) {
    ProviderScope.containerOf(tester.element(find.text('Library').first))
        .read(displayPreferencesProvider.notifier)
        .setThemeMode(ThemeMode.light);
    await tester.pumpAndSettle();
  }

  Future<void> open(String chip, String title) async {
    await pickChip(tester, chip);
    await tester.scrollUntilVisible(
      find.text(title),
      200,
      scrollable: homeList(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(title).last);
    await tester.pumpAndSettle();
  }

  /// Holds a finger on the line, captures the tooltip, lets go and waits
  /// for the tooltip to leave.
  Future<void> source(String name) async {
    final press = await tester.startGesture(
      tester.getCenter(
        find.descendant(
          of: find.byType(PublicRatingLine),
          matching: find.byType(Icon),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    await capture(tester, name);
    await press.up();
    await tester.pump(PublicRatingLine.tipLinger);
    await tester.pumpAndSettle();
  }

  await open('Movies', 'The Mummy');
  await capture(tester, '${prefix}rating-movie');
  await source('${prefix}rating-movie-source');
  await closeSheet(tester);

  await open('Games', 'Elden Ring');
  await capture(tester, '${prefix}rating-game');
  await closeSheet(tester);
  await open('Games', 'Hades');
  await source('${prefix}rating-game-steam-source');
  await closeSheet(tester);

  await open('Books', 'Dracula');
  await capture(tester, '${prefix}rating-book');
  await source('${prefix}rating-book-source');
  await closeSheet(tester);
}

/// Library › Book details (page count) at [scale]: a book's details with its
/// page count under the author, in a photo view as drawn, and the Pages field
/// in Add / edit entry. Captures are prefixed "large-text-" above 1.
Future<void> walkBook(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await pickChip(tester, 'Books');
  await pickView(tester, 'List with covers');
  await tester.tap(find.text('The Shining').last);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a38-book-details');
  await tester.ensureVisible(find.text('Edit'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
  // Author, Released and Pages at the top, as drawn.
  await tester.scrollUntilVisible(
    find.text('Author'),
    100,
    scrollable: find
        .descendant(
          of: find.byType(EntryFormScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first,
  );
  await Scrollable.ensureVisible(tester.element(find.text('Author')));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a38-edit-book-pages');
  // Add / edit entry › Pick a cover, then Cover from another match.
  await tester.scrollUntilVisible(
    find.text('From the match · tap to change'),
    -100,
    scrollable: find
        .descendant(
          of: find.byType(EntryFormScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first,
  );
  await tester.ensureVisible(find.bySemanticsLabel('Cover. Tap to change'));
  await tester.pumpAndSettle();
  await tester.tap(find.bySemanticsLabel('Cover. Tap to change'));
  await tester.pumpAndSettle();
  final paperback = find.bySemanticsLabel('The Shining, 2009 ·\u00a0Paperback');
  await tester.ensureVisible(paperback);
  await tester.pumpAndSettle();
  await tester.tap(paperback);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a49-pick-a-cover');
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a49-edit-cover-from-another-match');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await closeSheet(tester);
  // Add / edit entry › Book: year from the ebook edition: an Apple Books
  // pick with no Open Library year.
  unawaited(
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const EntryFormScreen.create(
              match: LookupMatch(
                type: MediaType.books,
                title: 'Leave the Lights On',
                source: 'itunes:6756269989',
                released: Released(2026, 9, 29),
                releasedFromEbook: true,
                creator: 'Riley Sager',
              ),
            ),
          ),
        ),
  );
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a42-add-book-ebook-year');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
}

/// Your own covers (mockup revision of 2026-11-14): Add / edit entry › Pick
/// a cover and the states after it, Fit your cover, Library › Delete
/// confirmation: with a cover file, and Settings › Your covers: review.
/// The cover files are drawn on the spot and kept in a temporary folder,
/// so the tiles show pictures.
Future<void> walkOwnCovers(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  const mummyId = 'movies/the-mummy-1999';
  const dirtId = 'music/dirt-alice-in-chains';
  final directory = Directory.systemTemp.createTempSync('libri-walk-covers');
  addTearDown(() => directory.deleteSync(recursive: true));
  final store = fakeCoverStore(
    directory: directory,
    files: demoCoverFiles(yours: [mummyId, dirtId]),
  );
  await tester.runAsync(store.refresh);
  final sources = FakeCoverSources(
    photo: fakeCoverPng('a-photo'),
    file: fakeCoverPng('a-file'),
    clipboard: fakeCoverPng('copied'),
  );
  final pictures = FakeCoverPictures();
  final fixture = withLinkedAlbums(
    decodeLibrary(
      await rootBundle.loadString(FixtureLibraryRepository.assetPath),
    ),
  );
  final mummyCover = repoCoverFrom(demoCoverPath(mummyId));
  final rooster = Entry(
    id: 'music/rooster-alice-in-chains',
    type: MediaType.music,
    title: 'Rooster',
    creator: 'Alice in Chains',
    status: EntryStatus.done,
    added: DateTime(2026, 10, 1),
    kind: EntryKind.song,
    album: 'Dirt',
  );
  final library = fixture.copyWith(
    entries: [
      for (final entry in fixture.entries)
        if (entry.id == mummyId)
          // No online cover when the file was picked: one turns up now.
          entry.copyWith(source: 'tmdb:movie:564', coverFrom: mummyCover)
        else if (entry.id == dirtId)
          entry.copyWith(
            coverFrom: repoCoverFrom(demoCoverPath(dirtId)),
            coverKeepMine: true,
          )
        else
          entry,
      rooster,
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(
            loadJson: () async => encodeLibrary(library),
          ),
        ),
        coverStoreProvider.overrideWithValue(store),
        coverSourcesProvider.overrideWithValue(sources),
        coverPicturesProvider.overrideWithValue(pictures),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  Future<void> push(Widget screen) async {
    unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => screen)));
    await tester.pumpAndSettle();
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> openPicker() async {
    await tester.tap(find.bySemanticsLabel('Cover. Tap to change'));
    await tester.pumpAndSettle();
    await waitForImages(tester);
  }

  Future<void> uploadFrom(String source) async {
    await tester.tap(find.text('Upload'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(source));
    await tester.pumpAndSettle();
  }

  // The form on a title that shows one of your files, which had no online
  // cover when it was picked: Pick a cover flags the one there is now.
  await push(EntryFormScreen.edit(library.entryById(mummyId)!));
  await waitForImages(tester);
  await capture(tester, '${prefix}a52-form-your-cover');
  await openPicker();
  await capture(tester, '${prefix}a52-cover-new-online');
  await tester.tap(find.text('Keep mine'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a52-cover-yours');
  // Long-press your cover.
  await tester.longPress(find.bySemanticsLabel('Your cover, Yours'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a52-cover-file-menu');
  await tester.tap(find.text('Cancel'));
  await tester.pumpAndSettle();
  // Upload from, with an image on the clipboard.
  await tester.tap(find.text('Upload'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a52-cover-upload-from');
  // Reading the image.
  sources.gate = Completer<void>();
  await tester.tap(find.text('Photo library'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a52-cover-reading');
  sources.gate!.complete();
  sources.gate = null;
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 2);
  await capture(tester, '${prefix}a52-cover-just-uploaded');
  // Not an image.
  pictures.notAnImage = true;
  await uploadFrom('Files');
  await capture(tester, '${prefix}a52-cover-not-an-image');
  pictures.notAnImage = false;
  // Fit your cover: a wide image, then a tall one.
  pictures.size = (1920, 1080);
  await uploadFrom('Files');
  await capture(tester, '${prefix}a52-cover-fit');
  await tester.tap(find.text('Back'));
  await tester.pumpAndSettle();
  pictures.size = (1080, 2400);
  await uploadFrom('Files');
  await capture(tester, '${prefix}a52-cover-fit-tall');
  await tester.tap(find.text('Back'));
  await tester.pumpAndSettle();
  pictures.size = (1000, 1500);
  // Picking an online cover while yours is in use.
  final matchCover = find.bySemanticsLabel(
    RegExp('^The Mummy, .*The match’s cover'),
  );
  await tester.ensureVisible(matchCover);
  await tester.pumpAndSettle();
  await tester.tap(matchCover);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a52-cover-delete-your-file');
  await tester.tap(find.text('Cancel'));
  await tester.pumpAndSettle();
  await back();
  await back();

  // A title the lookup has no cover for.
  await push(
    const EntryFormScreen.create(type: MediaType.movies, title: 'Gatto'),
  );
  await capture(tester, '${prefix}a52-form-no-cover');
  await openPicker();
  await capture(tester, '${prefix}a52-cover-none-online');
  await back();
  await back();

  // A song uses its album's cover.
  await push(EntryFormScreen.edit(rooster));
  await openPicker();
  await capture(tester, '${prefix}a52-cover-song-album');
  await back();
  await back();

  // Library › Delete confirmation: with a cover file.
  await pickChip(tester, 'Movies');
  // A lazy list: scroll until the row is built.
  await tester.scrollUntilVisible(
    find.text('The Mummy'),
    200,
    scrollable: homeList(),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('The Mummy').last);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Delete'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Delete'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a52-delete-with-cover-file');
  await tester.tap(find.text('Cancel'));
  await tester.pumpAndSettle();
  await closeSheet(tester);

  // Settings › Library data: Your covers, and the review.
  await push(const LibraryDataScreen());
  await tester.scrollUntilVisible(
    find.text('Uploaded covers'),
    100,
    scrollable: find
        .descendant(
          of: find.byType(LibraryDataScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}d6-library-data-your-covers');
  await tester.tap(find.bySemanticsLabel('Review uploaded covers'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 3);
  await capture(tester, '${prefix}d6-your-covers-review');
  await back();
  await back();
}

/// Add / edit entry › Platform picker and Game search on a platform: a
/// game search for "Street Fighter II", the picker over it, then the
/// search narrowed to the Super Nintendo.
Future<void> walkGamePlatform(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byType(AddButton));
  await tester.pumpAndSettle();
  final games = find.widgetWithText(ScrollingTab, 'Games');
  await tester.dragUntilVisible(
    games,
    find.byWidgetPredicate(
      (w) => w is ListView && w.scrollDirection == Axis.horizontal,
    ),
    const Offset(-80, 0),
  );
  await tester.pumpAndSettle();
  await tester.tap(games);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'Street Fighter II');
  await tester.pump(NewEntryScreen.debounce);
  await waitForImages(tester, count: 4);
  await tester.tap(
    find
        .descendant(
          of: find.byType(PlatformChip),
          matching: find.byType(InkWell),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a50-platform-picker');
  await tester.enterText(find.byType(TextField).last, 'snes');
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a50-platform-picker-search');
  await tester.tap(find.text('Super Nintendo'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 2);
  await capture(tester, '${prefix}a50-game-search-on-platform');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
}

/// The optional Composers tag group (owner's decision, 2026-12-20; DESIGN.md
/// sections 4 and 7): Settings › Music with the switch off, on, and on and
/// disabled while the library has composer tags; Add / edit entry › Tag
/// picker on a music entry with the group, and its New tag dialog with the
/// Composers chip. Captures are prefixed "light-" in the light theme and
/// "large-text-" above 1.
Future<void> walkComposers(
  WidgetTester tester, {
  double scale = 1,
  bool light = false,
}) async {
  final prefix = '${light ? 'light-' : ''}${scale == 1 ? '' : 'large-text-'}';
  const dirtId = 'music/dirt-alice-in-chains';
  final fixture = withLinkedAlbums(
    decodeLibrary(File(FixtureLibraryRepository.assetPath).readAsStringSync()),
  );
  const composers = [
    'bach',
    'beethoven',
    'brahms',
    'chopin',
    'debussy',
    'dvořák',
    'grieg',
    'handel',
    'haydn',
    'mahler',
    'max-richter',
    'mozart',
    'rachmaninoff',
    'saint-saëns',
    'schubert',
    'sibelius',
    'tchaikovsky',
    'verdi',
    'vivaldi',
  ];
  final withComposers = fixture.copyWith(
    tags: {...fixture.tags, TagCategory.composers: composers},
    entries: [
      for (final e in fixture.entries)
        e.id == dirtId ? e.copyWith(tags: [...e.tags, 'saint-saëns']) : e,
    ],
  );
  Future<void> pump(Widget home, Library library) async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(
              loadJson: () async => encodeLibrary(library),
            ),
          ),
        ],
        child: RepaintBoundary(
          key: _root,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: TextScaler.linear(scale)),
            // A new app for each pump: [_root] is a global key, so without
            // a key of its own the navigator would be carried over.
            child: MaterialApp(
              key: UniqueKey(),
              debugShowCheckedModeBanner: false,
              theme: buildTheme(
                brightness: light ? Brightness.light : Brightness.dark,
              ),
              home: home,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final toggle = find.descendant(
    of: find.widgetWithText(SwitchRow, 'Composers tag group'),
    matching: find.byType(Switch),
  );
  Future<void> toMusic() async {
    await tester.scrollUntilVisible(
      find.text('Release dates'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  await pump(const SettingsScreen(), fixture);
  await toMusic();
  await capture(tester, '${prefix}s6-settings-music-off');
  await tester.tap(toggle);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}s6-settings-music-on');

  await pump(const SettingsScreen(), withComposers);
  await toMusic();
  await capture(tester, '${prefix}s6-settings-music-has-tags');

  await pump(
    EntryFormScreen.edit(withComposers.entryById(dirtId)!),
    withComposers,
  );
  await scrollFormTo(tester, find.widgetWithText(TagChip, '#saint-saëns'));
  await capture(tester, '${prefix}a8-edit-music-composer');
  await tester.tap(find.widgetWithText(TagChip, '#saint-saëns'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a8-tag-picker-music');
  // The group is down the sheet, after Actors' place (not offered on
  // music) and before Studios.
  await tester.scrollUntilVisible(
    find.text('Composers'),
    120,
    scrollable: find
        .descendant(
          of: find.byType(TagPickerSheet),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  // The heading at the top of the sheet's list, its chips under it.
  await Scrollable.ensureVisible(tester.element(find.text('Composers')));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a8-tag-picker-composers');
  await tester.enterText(
    find.descendant(
      of: find.byType(TagPickerSheet),
      matching: find.byType(TextField),
    ),
    'satie',
  );
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a8-tag-picker-composers-search');
  await tester.tap(find.bySemanticsLabel('Create #satie'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}d10-new-tag-music');
  final chip = find.descendant(
    of: find.byType(AppDialog),
    matching: find.widgetWithText(PillChip, 'Composers'),
  );
  await tester.ensureVisible(chip);
  await tester.tap(chip);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}d10-new-tag-music-composer');
}

/// The library home's search box.
Finder searchBox() => find.descendant(
  of: find.byType(SearchField),
  matching: find.byType(TextField),
);

/// Library › Search: Home, results by type; Search: a tag matches; Search:
/// no results anywhere; Search: nothing here, results in another type;
/// Search: Music › Artists; Search: the query follows you to Albums.
Future<void> walkLibrarySearch(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  seasonClock = () => DateTime(2026, 10, 11);
  addTearDown(() => seasonClock = DateTime.now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  Future<void> search(String query, String name) async {
    await revealHeader(tester);
    await tester.tap(searchBox());
    await tester.pumpAndSettle();
    await tester.enterText(searchBox(), query);
    await tester.pumpAndSettle();
    await waitForImages(tester);
    await capture(tester, '${prefix}a55-search-$name');
  }

  await search('king', 'home');
  await search('class', 'home-tag');
  await search('zelda', 'home-none');
  await pickChip(tester, 'Movies');
  await search('hallow', 'tag');
  // Library › Search: a tag matches: the chip tapped narrows the same list
  // to that tag, and it stays when the query is cleared.
  await tester.tap(find.textContaining('#halloween  '));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a55-search-tag-picked');
  await search('', 'tag-picked-no-query');
  await tester.tap(find.textContaining('#halloween  '));
  await tester.pumpAndSettle();
  await search('king', 'in-other-types');
  await pickChip(tester, 'Games');
  await search('king', 'elsewhere');
  await search('zelda', 'none');
  await pickChip(tester, 'Music');
  await search('pink', 'music-artists');
  await tester.tap(find.text('Albums 1'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a55-search-music-albums');
  // Songs, searched: every track of the artist's album, rated or not.
  await tester.tap(find.text('Songs 10'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a55-search-music-songs');
  await pickView(tester, 'List with photos');
  await waitForImages(tester);
  await capture(tester, '${prefix}a55-search-music-songs-list');
  await pickView(tester, 'Text');
  // Library › Search: a tag finds artists: the artists who have something
  // tagged so, then the list narrowed to the one tag, and a tab without
  // matches saying where they are.
  await tester.tap(find.text('Artists 1'));
  await tester.pumpAndSettle();
  await search('class', 'music-artists-by-tag');
  await tester.tap(find.textContaining('#classic  '));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a55-search-music-artists-tag-picked');
  await tester.tap(find.textContaining('#classic  '));
  await tester.pumpAndSettle();
  await search('human fly', 'music-artists-by-song');
  await tester.tap(find.text('Albums 0'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a55-search-music-empty-tab');
}

/// Library › Music: sort menu, artists; Music: albums, sorted by artist;
/// Music: sort menu, albums and songs: the Artists tab's sheet and the tab by
/// Most albums, then Albums as a list with covers by artist and its sheet.
/// Library › Coming soon: Discover tab, six weeks after the check found
/// what the followed creators have coming, so some of it is out: "Out now"
/// first and "Out Oct 31" on the rows, in the text view, the list with
/// covers and the add sheet.
Future<void> walkOutNow(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  seasonClock = () => homeDay;
  addTearDown(() => seasonClock = DateTime.now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 3);
  seasonClock = () => homeDay.add(const Duration(days: 43));
  await tester.tap(find.text('See all'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Discover'));
  await tester.pumpAndSettle();
  final preferences = ProviderScope.containerOf(
    tester.element(find.text('Discover')),
  ).read(displayPreferencesProvider.notifier);
  await capture(tester, '${prefix}a1m-coming-soon-out');
  preferences.setThemeMode(ThemeMode.light);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}light-a1m-coming-soon-out');
  await pickView(tester, 'List with covers');
  await waitForImages(tester, count: 2);
  await capture(tester, '${prefix}light-a1m-coming-soon-out-covers');
  preferences.setThemeMode(ThemeMode.dark);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Rainier Fog II'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a1m-coming-soon-out-add');
  await closeSheet(tester);
  await pickView(tester, 'Text');

  // A title that is out, in its sheet with the rating; the Unfollow and Not
  // interested toasts; the Library tab with a wanted title out, its
  // long-press sheet and the Hide toast; then Home.
  Future<void> undo() async {
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
  }

  Future<void> tab(String label) async {
    await tester.tap(find.text(label).first);
    await tester.pumpAndSettle();
  }

  Future<void> openFound() async {
    await tester.tap(find.text('The Last Round'));
    await tester.pumpAndSettle();
  }

  Future<void> round(String p) async {
    await tab('Discover');
    await openFound();
    await capture(tester, '${p}a1n-coming-soon-out-rating');
    await tester.tap(find.text('Unfollow Clint Eastwood'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}a1o-coming-soon-unfollowed');
    await undo();
    await openFound();
    await tester.tap(find.text('Not interested'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}a1p-coming-soon-not-interested');
    await undo();
    await tab('Library');
    await capture(tester, '${p}a1q-coming-soon-library-out');
    tester
        .widgetList<HomeRow>(find.byType(HomeRow))
        .firstWhere((r) => r.onLongPress != null)
        .onLongPress!();
    await tester.pumpAndSettle();
    await capture(tester, '${p}a1r-coming-soon-out-actions');
    await tester.tap(find.text('Hide from Coming soon'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}a1s-coming-soon-hidden');
    await undo();
  }

  await round(prefix);
  preferences.setThemeMode(ThemeMode.light);
  await tester.pumpAndSettle();
  await round('${prefix}light-');
  preferences.setThemeMode(ThemeMode.dark);
  await tester.pumpAndSettle();
}

/// Plans › Plans (long-press), Plan (everything done), Plan (finished) and
/// Edit plan (finished): finishing Christmas 2026 by hand from its card once
/// everything is done, then the list with it finished. Dark, then light.
Future<void> walkPlanFinish(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  seasonClock = () => DateTime(2026, 12, 27);
  addTearDown(() => seasonClock = DateTime.now);
  final fixture = withLinkedAlbums(
    decodeLibrary(
      await File(FixtureLibraryRepository.assetPath).readAsString(),
    ),
  );
  final library = fixture.copyWith(
    plans: [
      for (final p in fixture.plans)
        if (p.id == 'christmas-2026')
          p.copyWith(
            started: true,
            items: [for (final i in p.items) i.copyWith(done: true)],
          )
        else
          p,
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(
            loadJson: () async => encodeLibrary(library),
          ),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  Future<void> plansTab() async {
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Plans'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> round(String p) async {
    await plansTab();
    final card = tester.widget<InkResponse>(
      find
          .ancestor(
            of: find.text('Christmas 2026'),
            matching: find.byWidgetPredicate(
              (w) => w is InkResponse && w.onLongPress != null,
            ),
          )
          .first,
    );
    card.onLongPress!();
    await tester.pumpAndSettle();
    await capture(tester, '${p}plan-list-actions');
    await closeSheet(tester);
    await tester.tap(find.text('Christmas 2026'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}plan-all-done');
    await tester.tap(find.text('Finish plan'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}plan-finished');
    await tester.tap(find.byTooltip('Plan options'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}plan-finished-menu');
    await tester.tap(find.text('Edit plan'));
    await tester.pumpAndSettle();
    await capture(tester, '${p}plan-finished-edit');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await plansTab();
    await capture(tester, '${p}plans-finished');
    await tester.tap(find.text('Christmas 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reopen plan'));
    await tester.pumpAndSettle();
  }

  await round(prefix);
  final preferences = ProviderScope.containerOf(
    tester.element(find.byType(LibraryApp)),
  ).read(displayPreferencesProvider.notifier);
  preferences.setThemeMode(ThemeMode.light);
  await tester.pumpAndSettle();
  await round('${prefix}light-');
  preferences.setThemeMode(ThemeMode.dark);
  await tester.pumpAndSettle();
}

Future<void> walkMusicSort(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await pickChip(tester, 'Music');
  await tester.tap(find.text('Name, A to Z'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a54-music-sort-artists');
  await tester.tap(find.text('Most albums'));
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a54-music-artists-most-albums');
  await tester.tap(find.text('Albums'));
  await tester.pumpAndSettle();
  await pickView(tester, 'List with covers');
  await tester.tap(find.text('Title, A to Z'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Artist, A to Z'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a54-music-sort-albums');
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 4);
  await capture(tester, '${prefix}a54-music-albums-by-artist');

  // A long artist list: every sort has its headings and the rail (the
  // n_musicsort and n_rail notes).
  final long = padForLongLists(
    withLinkedAlbums(
      decodeLibrary(
        await File(FixtureLibraryRepository.assetPath).readAsString(),
      ),
    ),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: () async => encodeLibrary(long)),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await pickChip(tester, 'Music');
  for (final (sort, name) in [
    ('Most albums', 'most-albums'),
    ('Most songs', 'most-songs'),
    ('Newest added', 'newest-added'),
  ]) {
    await tester.tap(find.byType(SortButton<ArtistsSort>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(sort).last);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await capture(tester, '${prefix}a54-music-artists-$name-long');
  }
}

/// Add / edit entry › Music search: albums, … songs, … an artist's albums
/// and … an artist's songs: New entry on Music with "ghost" typed, the
/// switch flipped, then Ghost's row opened; then the songs with versions
/// ([_walkSongVersions]).
Future<void> walkMusicSearch(WidgetTester tester, {double scale = 1}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(loadJson: linkedFixtureJson),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byType(AddButton));
  await tester.pumpAndSettle();
  final music = find.widgetWithText(ScrollingTab, 'Music');
  await tester.dragUntilVisible(
    music,
    find.byWidgetPredicate(
      (w) => w is ListView && w.scrollDirection == Axis.horizontal,
    ),
    const Offset(-80, 0),
  );
  await tester.pumpAndSettle();
  await tester.tap(music);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'ghost');
  await tester.pump(NewEntryScreen.debounce);
  await waitForImages(tester, count: 5);
  await capture(tester, '${prefix}a51-music-search-albums');
  await tester.tap(find.widgetWithText(PillChip, 'Songs'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 5);
  await capture(tester, '${prefix}a51-music-search-songs');
  await tester.tap(find.text('Artist · 38 albums').hitTestable());
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 4);
  await capture(tester, '${prefix}a51-music-search-artist-songs');
  await tester.tap(find.widgetWithText(PillChip, 'Albums'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 4);
  await capture(tester, '${prefix}a51-music-search-artist-albums');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await _walkSongVersions(tester, scale: scale);
}

/// New entry: song results, versions grouped, … song versions, … one
/// artist's songs, filtered, … extended results, and the four frames of them
/// loading: "the hills weeknd" under Songs, with the fake's answers held back
/// for the states that wait.
Future<void> _walkSongVersions(
  WidgetTester tester, {
  double scale = 1,
  bool light = false,
}) async {
  final prefix = '${light ? 'light-' : ''}${scale == 1 ? '' : 'large-text-'}';
  // Something turns while an answer is held, so nothing settles.
  Future<void> wait() async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shoot(String name) => capture(tester, '${prefix}a57-$name');

  final fake = FakeLookupSource();
  Future<void> search(String words) async {
    // The app starts afresh, on New entry › Music › Songs.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(source: fake),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
        ],
        child: RepaintBoundary(
          key: _root,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: const LibraryApp(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (light) {
      ProviderScope.containerOf(tester.element(find.byType(LibraryApp)))
          .read(displayPreferencesProvider.notifier)
          .setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byType(AddButton));
    await tester.pumpAndSettle();
    final music = find.widgetWithText(ScrollingTab, 'Music');
    await tester.dragUntilVisible(
      music,
      find.byWidgetPredicate(
        (w) => w is ListView && w.scrollDirection == Axis.horizontal,
      ),
      const Offset(-80, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(music);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PillChip, 'Songs'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), words);
    await tester.pump(NewEntryScreen.debounce);
    await wait();
  }

  Finder filter() => find.byType(TextField).last;

  // Results, still being checked and then done.
  fake.holdFacts = Completer<void>();
  await search('the hills weeknd');
  await shoot('song-results-checking');
  fake.holdFacts!.complete();
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 3);
  await shoot('song-results');
  await tester.tap(find.text('3 versions'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 3);
  await shoot('song-versions');
  await tester.tap(find.text('All results for “the hills weeknd”'));
  await tester.pumpAndSettle();

  // The artist's songs, loading, filtered and with nothing left.
  fake.holdMorePages = Completer<void>();
  await tester.tap(find.text('All songs'));
  await wait();
  await tester.enterText(filter(), 'hills');
  await wait();
  await shoot('artist-songs-loading');
  fake.holdMorePages!.complete();
  await tester.pumpAndSettle();
  await shoot('artist-songs-filtered');
  await tester.enterText(filter(), 'hillz');
  await tester.pumpAndSettle();
  await shoot('artist-songs-no-matches');
  await tester.tap(find.text('All results for “the hills weeknd”'));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Extended search'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 3);
  await shoot('extended-results');

  // Versions while a page is on its way.
  fake.holdMorePages = Completer<void>();
  await search('the hills');
  await tester.tap(find.text('2 versions'));
  await wait();
  await shoot('song-versions-looking');
  fake.holdMorePages!.complete();
  await tester.pumpAndSettle();
}

/// Music › Album: track list couldn't load; Album without an online match;
/// Album: your own track list; Edit tracks and its three variants. Kind of
/// Blue stands in for the album the lookup finds nothing for.
Future<void> walkTracks(
  WidgetTester tester, {
  double scale = 1,
  bool failed = false,
}) async {
  final prefix = scale == 1 ? '' : 'large-text-';
  Future<void> start(FakeLookupSource source) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(source: source),
          libraryRepositoryProvider.overrideWithValue(
            // Kind of Blue is not linked, so its tracks are its owner's.
            FixtureLibraryRepository(
              loadJson: failed ? linkedFixtureJson : null,
            ),
          ),
        ],
        child: RepaintBoundary(
          key: _root,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: const LibraryApp(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await pickChip(tester, 'Music');
  }

  Future<void> openAlbum(String artist, String album) async {
    await tester.scrollUntilVisible(
      find.text(artist),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Clear of the bar at the bottom, whatever the text size.
    await tester.ensureVisible(find.text(artist));
    await tester.pumpAndSettle();
    await tester.tap(find.text(artist));
    await tester.pumpAndSettle();
    await tester.tap(find.text(album).first);
    await tester.pumpAndSettle();
  }

  if (failed) {
    await start(FakeLookupSource(failure: LookupFailure.offline));
    await openAlbum('Alice in Chains', 'Dirt');
    await capture(tester, '${prefix}a53-tracks-failed');
    return;
  }
  await start(FakeLookupSource(noMatches: const {'kind of blue'}));
  await openAlbum('Miles Davis', 'Kind of Blue');
  await capture(tester, '${prefix}a53-tracks-no-match');
  await tester.ensureVisible(find.text('Add tracks manually'));
  await tester.tap(find.text('Add tracks manually'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a53-tracks-edit-empty');

  final fields = find.descendant(
    of: find.byType(BottomSheet).last,
    matching: find.byType(EditableText),
  );
  for (final (title, length) in const [
    ('So What', '922'),
    ('Freddie Freeloader', '946'),
    ('Blue in Green', ''),
  ]) {
    await tester.tap(find.text('Track'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.first, title);
    await tester.enterText(fields.last, length);
    await tester.pumpAndSettle();
    if (length.isEmpty) {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await capture(tester, '${prefix}a53-tracks-add');
    }
    await tester.tap(find.text('Add track'));
    await tester.pumpAndSettle();
  }
  await capture(tester, '${prefix}a53-tracks-edit');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a53-tracks-edit-discard');
  await tester.tap(find.text('Keep editing'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Paste a list'));
  await tester.pumpAndSettle();
  await tester.enterText(
    fields.first,
    'All Blues 11:33\n5. Flamenco Sketches (9:26)',
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Add 2 tracks'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Save'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Blue in Green'));
  await tester.pumpAndSettle();
  await tester.tap(find.bySemanticsLabel('9 out of 10'));
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Edit tracks'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}a53-tracks-own');
}

/// Entry › Details: album, possible match; Entry › Album match review, its
/// tracks open, scrolled, and with a rating that cannot be moved; Entry ›
/// Details: album, no suggestion; and the lookup behind "Look for another…".
/// The album is the mockups': Irish Pub Songs, with its cover in the library
/// repo and one rated track. The fake's covers are small, so the sizes the
/// screen names are given.
Future<void> walkAlbumMatch(
  WidgetTester tester, {
  double scale = 1,
  bool light = false,
}) async {
  final prefix = '${scale == 1 ? '' : 'large-text-'}${light ? 'light-' : ''}';
  const id = 'music/irish-pub-songs-various-artists';
  final directory = Directory.systemTemp.createTempSync('libri-walk-match');
  addTearDown(() => directory.deleteSync(recursive: true));
  final store = fakeCoverStore(
    directory: directory,
    files: {demoCoverPath(id): fakeCoverPng(id, square: true)},
  );
  await tester.runAsync(store.refresh);
  final library = Library(
    entries: [
      irishPubSongs(
        coverFrom: repoCoverFrom(demoCoverPath(id)),
        ratings: const {'The Parting Glass': 9},
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(
            loadJson: () async => encodeLibrary(library),
          ),
        ),
        coverStoreProvider.overrideWithValue(store),
        coverSizeProvider.overrideWith(
          (ref, url) => isRepoCover(url)
              ? (width: 1400, height: 1400)
              : (width: 600, height: 600),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  final preferences = ProviderScope.containerOf(
    tester.element(find.byType(LibraryApp)),
  ).read(displayPreferencesProvider.notifier);
  preferences.replace(
    DisplayPreferences(
      themeMode: light ? ThemeMode.light : ThemeMode.dark,
      musicViewByTab: const {MusicTab.albums: EntryView.grid},
    ),
  );
  await tester.pumpAndSettle();
  unawaited(showEntryDetailsSheet(tester.element(find.byType(AppShell)), id));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 2);
  await capture(tester, '${prefix}album-match-card');

  await tester.tap(find.text('Review…'));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 2);
  await capture(tester, '${prefix}album-match-review');
  final list = find
      .descendant(
        of: find.byType(AlbumMatchReviewScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  Future<void> scroll(double by) async {
    await tester.drag(list, Offset(0, -by));
    await tester.pumpAndSettle();
  }

  await scroll(2000);
  await capture(tester, '${prefix}album-match-review-scrolled');
  await tester.tap(find.text('Keep my track list and ratings'));
  await tester.pumpAndSettle();
  await scroll(2000);
  await capture(tester, '${prefix}album-match-review-rating-lost');
  await tester.tap(find.text('Keep my track list and ratings'));
  await tester.pumpAndSettle();
  await scroll(-2000);
  await tester.scrollUntilVisible(find.text('12 more'), 80, scrollable: list);
  await tester.pumpAndSettle();
  await tester.tap(find.text('12 more'));
  await tester.pumpAndSettle();
  await scroll(300);
  await capture(tester, '${prefix}album-match-review-all-tracks');

  await tester.tap(find.text('Look for another…'));
  await tester.pumpAndSettle();
  await waitForImages(tester);
  await capture(tester, '${prefix}album-match-lookup');
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Stop suggesting'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}album-match-none');
}

/// Entry › Details: album, multi-disc; Add and edit › Edit tracks with its
/// track and heading sheets, disc menu, name dialog, paste sheet and reorder
/// mode; Entry › Album match review, per disc. The albums are the mockups':
/// Karajan's Beethoven on 13 discs and The Fame Monster.
Future<void> walkDiscs(
  WidgetTester tester, {
  double scale = 1,
  bool light = false,
}) async {
  final prefix = '${scale == 1 ? '' : 'large-text-'}${light ? 'light-' : ''}';
  final list = File('test/fixtures/discogs_28162270.txt').readAsStringSync();
  final karajan = karajanBeethoven(list);
  final fame = fameMonster();
  final gone = fameMonster().copyWith(
    id: 'music/the-fame-monster-gone',
    source: 'deezer:album:1',
    tracks: null,
  );
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...fakeLookupOverrides(),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(
            loadJson: () async =>
                encodeLibrary(Library(entries: [karajan, fame, gone])),
            matches: OnlineMatches.none.breakLink(
              gone.id,
              fameMonsterBroken(DateTime(2026, 12, 14)),
            ),
          ),
        ),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  ProviderScope.containerOf(tester.element(find.byType(LibraryApp)))
      .read(displayPreferencesProvider.notifier)
      .replace(
        DisplayPreferences(themeMode: light ? ThemeMode.light : ThemeMode.dark),
      );
  await tester.pumpAndSettle();

  Future<void> tap(Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        160,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  Future<void> closeSheet() async {
    await tester.tapAt(const Offset(180, 20));
    await tester.pumpAndSettle();
  }

  final shell = tester.element(find.byType(AppShell));
  unawaited(showEntryDetailsSheet(shell, karajan.id));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}discs-details');
  await tester.ensureVisible(find.text('Show all 13 discs'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}discs-details-closed');

  await tap(find.text('Edit tracks'));
  await capture(tester, '${prefix}discs-edit');
  final track = find.textContaining('Andante Cantabile Con Moto');
  await tap(track);
  await capture(tester, '${prefix}discs-edit-track');
  await tap(find.text('Symphony No. 1 In C Major, Op. 21'));
  await capture(tester, '${prefix}discs-edit-track-heading');
  await closeSheet();
  await closeSheet();
  await tester.drag(find.byType(ListView).last, const Offset(0, 3000));
  await tester.pumpAndSettle();
  await tap(find.text('Symphony No. 1 In C Major, Op. 21'));
  await capture(tester, '${prefix}discs-edit-heading');
  await closeSheet();
  await tester.drag(find.byType(ListView).last, const Offset(0, -400));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}discs-edit-buttons');
  await tap(find.byTooltip('Disc 3 options'));
  await capture(tester, '${prefix}discs-edit-menu');
  await tap(find.text('Rename…'));
  await tester.enterText(find.byType(EditableText), 'Bonus tracks');
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}discs-edit-name');
  await tap(
    find.descendant(of: find.byType(Dialog), matching: find.text('Save')),
  );
  await tap(find.byTooltip('Disc 4 options'));
  await tap(find.text('Remove disc'));
  await capture(tester, '${prefix}discs-edit-removed');
  await tap(find.text('Undo'));
  await tap(find.text('Paste a list'));
  await capture(tester, '${prefix}discs-edit-paste-empty');
  await tester.enterText(
    find.descendant(
      of: find.byType(BottomSheet).last,
      matching: find.byType(EditableText),
    ),
    list,
  );
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}discs-edit-paste');
  await closeSheet();

  await tester.drag(find.byType(ListView).last, const Offset(0, 3000));
  await tester.pumpAndSettle();
  await tap(find.byTooltip('Reorder'));
  await capture(tester, '${prefix}discs-reorder');
  final handles = find.byWidgetPredicate(
    (widget) => widget is StrokeIcon && widget.data == AppIcons.drag,
  );
  final hand = await tester.startGesture(tester.getCenter(handles.at(3)));
  for (var i = 0; i < 6; i++) {
    await hand.moveBy(const Offset(0, 5));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 400));
  await capture(tester, '${prefix}discs-reorder-dragging');
  await hand.up();
  await tester.pumpAndSettle();
  await tap(find.text('Done'));
  await tap(find.byTooltip('Back'));
  await tap(find.text('Discard'));
  await closeSheet();

  unawaited(showEntryDetailsSheet(shell, fame.id));
  await tester.pumpAndSettle();
  await waitForImages(tester);
  await capture(tester, '${prefix}discs-match-card');
  await tap(find.text('Review…'));
  await waitForImages(tester);
  await capture(tester, '${prefix}discs-review');
  await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}discs-review-scrolled');

  // The same compare behind Settings › Library data › Broken link.
  unawaited(
    Navigator.of(
      shell,
    ).push(MaterialPageRoute<void>(builder: (_) => const BrokenLinksScreen())),
  );
  await tester.pumpAndSettle();
  await waitForImages(tester);
  await capture(tester, '${prefix}discs-broken-link');
  await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}discs-broken-link-scrolled');
}

/// Library › Home: online links nudge; the Library data row on Settings;
/// Settings › Library data and the screens behind it: Suggestions, Broken link
/// (an album, a show with a season open, one without a replacement),
/// Relinked automatically and Not suggesting. The links are the mockups'
/// ([DemoLinks]).
Future<void> walkLibraryData(
  WidgetTester tester, {
  double scale = 1,
  bool light = false,
}) async {
  final prefix = '${scale == 1 ? '' : 'large-text-'}${light ? 'light-' : ''}';
  final clock = seasonClock;
  seasonClock = () => DateTime(2026, 12, 22, 12);
  addTearDown(() => seasonClock = clock);
  final demo = DemoLinks.of(
    decodeLibrary(File(FixtureLibraryRepository.assetPath).readAsStringSync()),
    today: DateTime(2026, 12, 22),
  );
  final directory = Directory.systemTemp.createTempSync('libri-walk-links');
  addTearDown(() => directory.deleteSync(recursive: true));
  const irish = 'music/irish-pub-songs-various-artists';
  final store = fakeCoverStore(
    directory: directory,
    files: {demoCoverPath(irish): fakeCoverPng(irish, square: true)},
  );
  await tester.runAsync(store.refresh);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...fakeLookupOverrides(source: FakeLookupSource(records: demo.records)),
        libraryRepositoryProvider.overrideWithValue(
          FixtureLibraryRepository(
            loadJson: () async => encodeLibrary(demo.library),
            matches: demo.matches,
          ),
        ),
        coverStoreProvider.overrideWithValue(store),
      ],
      child: RepaintBoundary(
        key: _root,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const LibraryApp(),
        ),
      ),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(LibraryApp)),
  );
  container
      .read(displayPreferencesProvider.notifier)
      .replace(
        DisplayPreferences(themeMode: light ? ThemeMode.light : ThemeMode.dark),
      );
  container.read(linkCheckStoreProvider).showFull(demo.full);
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 3);
  await capture(tester, '${prefix}links-nudge');

  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('Version 0.1.0'), 300);
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}settings-library-data-row');
  await tester.ensureVisible(find.text('Library data'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Library data'));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}library-data');

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> back() async {
    await tester.tap(find.byTooltip('Back').last);
    await tester.pumpAndSettle();
  }

  await tap(find.bySemanticsLabel('Review suggestions'));
  await tap(find.byTooltip('Next'));
  await tap(find.byTooltip('Next'));
  await waitForImages(tester, count: 1);
  await capture(tester, '${prefix}library-data-suggestions');
  await back();

  await tap(find.bySemanticsLabel('Review broken links'));
  await waitForImages(tester, count: 2);
  await capture(tester, '${prefix}library-data-broken-link');
  final list = find
      .descendant(
        of: find.byType(BrokenLinksScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.drag(list, const Offset(0, -1000));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}library-data-broken-link-scrolled');
  await tap(find.byTooltip('Next'));
  await tap(find.text('Season 2 · 2025'));
  await tester.drag(list, const Offset(0, 1000));
  await tester.pumpAndSettle();
  await waitForImages(tester, count: 2);
  await capture(tester, '${prefix}library-data-broken-link-show');
  await tester.drag(list, const Offset(0, -1000));
  await tester.pumpAndSettle();
  await capture(tester, '${prefix}library-data-broken-link-show-scrolled');
  await back();

  await tap(find.bySemanticsLabel('Review relinked titles'));
  await waitForImages(tester, count: 3);
  await capture(tester, '${prefix}library-data-relinked');
  await back();
  await tap(find.bySemanticsLabel('Show albums without suggestions'));
  await waitForImages(tester);
  await capture(tester, '${prefix}library-data-not-suggesting');
  await back();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('library data in dark and light', (tester) async {
    await walkLibraryData(tester);
    await tester.pumpWidget(const SizedBox());
    await walkLibraryData(tester, light: true);
  });

  testWidgets('library data at a larger text size', (tester) async {
    await walkLibraryData(tester, scale: 1.3);
  });

  testWidgets('album match in dark and light', (tester) async {
    await walkAlbumMatch(tester);
    // The root key would carry the open sheet over into the next scope.
    await tester.pumpWidget(const SizedBox());
    await walkAlbumMatch(tester, light: true);
  });

  testWidgets('album match at a larger text size', (tester) async {
    await walkAlbumMatch(tester, scale: 1.3);
  });

  testWidgets('album discs in dark and light', (tester) async {
    await walkDiscs(tester);
    await tester.pumpWidget(const SizedBox());
    await walkDiscs(tester, light: true);
  });

  testWidgets('album discs at a larger text size', (tester) async {
    await walkDiscs(tester, scale: 1.3);
  });

  testWidgets('album tracks by hand', (tester) async {
    await walkTracks(tester);
  });

  testWidgets('album tracks that could not load', (tester) async {
    await walkTracks(tester, failed: true);
  });

  testWidgets('album tracks that could not load at a larger text size', (
    tester,
  ) async {
    await walkTracks(tester, scale: 1.3, failed: true);
  });

  testWidgets('album tracks by hand at a larger text size', (tester) async {
    await walkTracks(tester, scale: 1.3);
  });

  testWidgets('library search', (tester) async {
    await walkLibrarySearch(tester);
  });

  testWidgets('library search at a larger text size', (tester) async {
    await walkLibrarySearch(tester, scale: 1.3);
  });

  testWidgets('coming soon out now', (tester) async {
    await walkOutNow(tester);
  });

  testWidgets('coming soon out now at a larger text size', (tester) async {
    await walkOutNow(tester, scale: 1.3);
  });

  testWidgets('music sort', (tester) async {
    await walkMusicSort(tester);
  });

  testWidgets('music sort at a larger text size', (tester) async {
    await walkMusicSort(tester, scale: 1.3);
  });

  testWidgets('music search', (tester) async {
    await walkMusicSearch(tester);
    await _walkSongVersions(tester, light: true);
  });

  testWidgets('music search at a larger text size', (tester) async {
    await walkMusicSearch(tester, scale: 1.3);
  });

  testWidgets('composers tag group in dark and light', (tester) async {
    await walkComposers(tester);
    await walkComposers(tester, light: true);
  });

  testWidgets('composers tag group at a larger text size', (tester) async {
    await walkComposers(tester, scale: 1.3);
  });

  testWidgets('game search on a platform', (tester) async {
    await walkGamePlatform(tester);
  });

  testWidgets('game search on a platform at a larger text size', (
    tester,
  ) async {
    await walkGamePlatform(tester, scale: 1.3);
  });

  testWidgets('public rating in dark and light', (tester) async {
    await walkPublicRating(tester);
    await walkPublicRating(tester, light: true);
  });

  testWidgets('public rating at a larger text size', (tester) async {
    await walkPublicRating(tester, scale: 1.3);
  });

  testWidgets('book page count', (tester) async {
    await walkBook(tester);
  });

  testWidgets('book page count at a larger text size', (tester) async {
    await walkBook(tester, scale: 1.3);
  });

  testWidgets('own covers', (tester) async {
    await walkOwnCovers(tester);
  });

  testWidgets('own covers at a larger text size', (tester) async {
    await walkOwnCovers(tester, scale: 1.3);
  });

  testWidgets('apple music and artist photos', (tester) async {
    await walkArtistPhotos(tester);
  });

  testWidgets('apple music and artist photos at a larger text size', (
    tester,
  ) async {
    await walkArtistPhotos(tester, scale: 1.3);
  });

  testWidgets('show seasons', (tester) async {
    await walkSeasons(tester);
  });

  testWidgets('show seasons at a larger text size', (tester) async {
    await walkSeasons(tester, scale: 1.3);
  });

  testWidgets('series', (tester) async {
    await walkSeries(tester);
  });

  testWidgets('series at a larger text size', (tester) async {
    await walkSeries(tester, scale: 1.3);
  });

  testWidgets('series rows', (tester) async {
    await walkSeriesRows(tester);
  });

  testWidgets('series rows at a larger text size', (tester) async {
    await walkSeriesRows(tester, scale: 1.3);
  });

  testWidgets('larger cover', (tester) async {
    await walkLargerCover(tester);
  });

  testWidgets('larger cover at a larger text size', (tester) async {
    await walkLargerCover(tester, scale: 1.3);
  });

  testWidgets('plan finish', (tester) async {
    await walkPlanFinish(tester);
  });

  testWidgets('plan finish at a larger text size', (tester) async {
    await walkPlanFinish(tester, scale: 1.3);
  });

  testWidgets('plan dates', (tester) async {
    await walkPlanDates(tester);
  });

  testWidgets('plan dates at a larger text size', (tester) async {
    await walkPlanDates(tester, scale: 1.3);
  });

  testWidgets('plan entry actions', (tester) async {
    await walkPlanActions(tester);
  });

  testWidgets('plan entry actions at a larger text size', (tester) async {
    await walkPlanActions(tester, scale: 1.3);
  });

  testWidgets('library screens in dark and light', (tester) async {
    // The home's Recently added looks back 30 days from the app clock, so
    // the capture is taken from a day the fixture was fresh (Library › Home).
    seasonClock = () => homeDay;
    addTearDown(() => seasonClock = DateTime.now);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    // Library › Home opens as a list with covers; then Home: view menu and
    // Home: text view, and back to the covers for the rest of the walk.
    await waitForImages(tester, count: 3);
    await capture(tester, 'a1-home-dark');
    await tester.tap(find.byTooltip('Change view'));
    await tester.pumpAndSettle();
    await capture(tester, 'a1k-home-view-menu');
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    await capture(tester, 'a1l-home-text');
    await pickView(tester, 'List with covers');
    // Scrolled to the end, for Recently added. The list is lazy and its
    // rows and headings differ in height, so one drag stops at the end as
    // estimated; the second reaches the real one.
    await tester.drag(find.byType(HomeRow).first, const Offset(0, -2400));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(HomeRow).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    await waitForImages(tester, count: 3);
    await capture(tester, 'a1a-home-scrolled');
    await revealHeader(tester);

    // Library › In progress, all types (See all): the filter result with
    // just that status.
    await tester.tap(find.textContaining('See all '));
    await tester.pumpAndSettle();
    await capture(tester, 'a1b-home-see-all');
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();

    // Library › Coming soon: Library tab, Discover tab, All tab and the
    // add sheet, from "See all" on the home's Coming soon heading. The
    // series check has recorded The Hunt for Gollum by now (the fake's The
    // Lord of the Rings), the one row not in the library.
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    await capture(tester, 'a1d-coming-soon-library');
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    await capture(tester, 'a1j-coming-soon-discover');
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await capture(tester, 'a1e-coming-soon-all');
    // Library › Coming soon: view menu, then Coming soon: list with covers
    // (the rows on screen fetch their covers; a title without art, the
    // tinted tile), then back to text for the rest of the walk.
    await tester.tap(find.byTooltip('Change view'));
    await tester.pumpAndSettle();
    await capture(tester, 'a1h-coming-soon-view-menu');
    await tester.tap(find.text('List with covers'));
    await tester.pumpAndSettle();
    await waitForImages(tester, count: 2);
    await capture(tester, 'a1i-coming-soon-list-covers');
    await pickView(tester, 'Text');
    // The found releases sit above it now: scroll the row into view (the
    // page's list, not the page view the tabs swipe in).
    await tester.scrollUntilVisible(
      find.text('The Hunt for Gollum'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(find.text('The Hunt for Gollum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Hunt for Gollum'));
    await tester.pumpAndSettle();
    await capture(tester, 'a1f-coming-soon-add');
    Navigator.of(
      tester.element(find.byType(UpcomingAddSheet)),
      rootNavigator: true,
    ).pop();
    await tester.pumpAndSettle();
    // The Clint Eastwood movie the creator check found carries both of its
    // dates (the fake's), so the sheet shows "In cinemas … · Digital …".
    await tester.scrollUntilVisible(
      find.text('The Last Round'),
      -200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(find.text('The Last Round'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Last Round'));
    await tester.pumpAndSettle();
    await capture(tester, 'a1g-coming-soon-add-dates');
    Navigator.of(
      tester.element(find.byType(UpcomingAddSheet)),
      rootNavigator: true,
    ).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    seasonClock = DateTime.now;

    // Library › Movies, text view and grid with covers.
    await tester.tap(find.widgetWithText(ScrollingTab, 'Movies'));
    await tester.pumpAndSettle();
    await capture(tester, 'a4-movies-text');

    // The filter sheet opened from Movies with Done picked, and its result:
    // the type view with Done picked, not a results screen.
    await tester.tap(segment('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await capture(tester, 'a3-filter-from-movies-done');
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
    );
    await tester.pumpAndSettle();
    await capture(tester, 'a11-movies-done');
    await tester.tap(segment('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Change view'));
    await tester.pumpAndSettle();
    await capture(tester, 'a16-view-menu');
    await tester.tap(find.text('Grid with covers'));
    await tester.pumpAndSettle();
    await capture(tester, 'a21-movies-grid');
    await tester.tap(find.text('Newest added'));
    await tester.pumpAndSettle();
    await capture(tester, 'd1-sort');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await pickChip(tester, 'Home');

    // Library › Filter sheet, and a filter that names one type: shows tagged
    // horror are the shows' own view, narrowed in place, the tag a filled
    // chip in the Tags row.
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.widgetWithText(PillChip, 'Shows'),
      ),
    );
    await tapSheetChip(tester, '#horror');
    await capture(tester, 'a2-filter-sheet');
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
    );
    await tester.pumpAndSettle();
    await capture(tester, 'a3-filter-one-type-in-place');
    // The filled chip lifts the tag.
    await tester.tap(find.textContaining('#horror  '));
    await tester.pumpAndSettle();

    // Library › Search: Home, results by type and its sibling states have
    // a walk of their own (walkLibrarySearch).

    // Library › Entry details and what opens from it: Rating picker, Add to
    // plan, Delete confirmation.
    await tester.tap(find.widgetWithText(ScrollingTab, 'Movies'));
    await tester.pumpAndSettle();
    // Movies is still in the grid view, so the sheet shows the cover spot.
    // A tile carries the title twice: on the placeholder and as the caption.
    // Lazy grid: scroll until the tile is built, then tap its caption.
    await tester.scrollUntilVisible(
      find.text('The Mummy'),
      200,
      scrollable: homeList(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Mummy').last);
    await tester.pumpAndSettle();
    await capture(tester, 'a6-entry-details');
    await tester.tap(find.text('9 / 10'));
    await tester.pumpAndSettle();
    await capture(tester, 'd11-rating');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to plan'));
    await tester.pumpAndSettle();
    await capture(tester, 'a7-add-to-plan');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await capture(tester, 'a9-delete');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Add / edit entry: editing, the tag picker, New tag: a similar one
    // exists and New tag: confirm and pick a category.
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await capture(tester, 'a8-edit-entry');
    await scrollFormTo(tester, find.text('#adventure'));
    await tester.tap(find.text('#adventure'));
    await tester.pumpAndSettle();
    await capture(tester, 'a8-tag-picker');
    await tester.enterText(find.byType(TextField).last, 'sci-fi');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Create #sci-fi'));
    await tester.pumpAndSettle();
    await capture(tester, 'd9-similar-tag');
    await tester.tap(find.text('Create #sci-fi anyway'));
    await tester.pumpAndSettle();
    await capture(tester, 'd10-new-tag');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await closeSheet(tester);

    // Library › Entry details: tag in two categories, Add / edit entry › Tag
    // in two categories: entry form and tag picker, the categories dialog
    // (a long press), the "Add to" rows of a search, and New tag with two
    // categories.
    await tester.scrollUntilVisible(
      find.text('Million Dollar Baby'),
      200,
      scrollable: homeList(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Million Dollar Baby').last);
    await tester.pumpAndSettle();
    await capture(tester, 'a6-entry-details-two-cat');
    await tester.ensureVisible(find.text('Edit'));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    // The form's list is lazy: scroll until the Tags box is built.
    await tester.scrollUntilVisible(
      find.text('#clint-eastwood · Director'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await capture(tester, 'a8-edit-entry-two-cat');
    await tester.tap(find.text('#clint-eastwood · Director'));
    await tester.pumpAndSettle();
    await capture(tester, 'a8-tag-picker-two-cat');
    await tester.ensureVisible(pickerChip('Directors', '#clint-eastwood'));
    await tester.pumpAndSettle();
    await tester.longPress(pickerChip('Directors', '#clint-eastwood'));
    await tester.pumpAndSettle();
    await capture(tester, 'd16-tag-categories');
    await tester.tap(dialogText('Cancel'));
    await tester.pumpAndSettle();
    // A one-category tag's long press: the same dialog, where picking
    // another category and unpicking this one moves it.
    final otherGroup = find.descendant(
      of: find.byType(TagPickerSheet),
      matching: find.text('Other'),
    );
    await tester.ensureVisible(otherGroup);
    await tester.pumpAndSettle();
    await tester.tap(otherGroup);
    await tester.pumpAndSettle();
    await tester.ensureVisible(pickerChip('Other', '#favorite'));
    await tester.pumpAndSettle();
    await tester.longPress(pickerChip('Other', '#favorite'));
    await tester.pumpAndSettle();
    await capture(tester, 'd16-tag-move');
    await tester.tap(dialogText('Cancel'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'hilary');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add to Directors'));
    await tester.pumpAndSettle();
    await capture(tester, 'a8-tag-picker-add-to');
    // The tag's whole name: "Add to another category", the last row.
    await tester.enterText(find.byType(TextField).last, 'favorite');
    await tester.pumpAndSettle();
    await capture(tester, 'a8-tag-picker-add-to-another');
    await tester.enterText(find.byType(TextField).last, 'sergio-leone');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Create #sergio-leone'));
    await tester.pumpAndSettle();
    // Genres, the type's default, starts picked: Directors and Actors
    // instead of it.
    await tester.tap(dialogChip('Directors'));
    await tester.pumpAndSettle();
    await tester.tap(dialogChip('Actors'));
    await tester.pumpAndSettle();
    await tester.tap(dialogChip('Genres'));
    await tester.pumpAndSettle();
    await capture(tester, 'd10-new-tag-two-cat');
    await tester.tap(dialogText('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await closeSheet(tester);
    await pickChip(tester, 'Home');

    // Add / edit entry › New entry: pick a match.
    await tester.tap(find.byType(AddButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'The Last of Us');
    await tester.pump(NewEntryScreen.debounce);
    await waitForImages(tester, count: 4);
    await capture(tester, 'a13-new-entry');
    await tester.tap(find.text('GAME · 2013'));
    await tester.pumpAndSettle();
    await capture(tester, 'a8-new-entry');
    await tester.tap(find.text('Jun 14, 2013'));
    await tester.pumpAndSettle();
    await capture(tester, 'a25-released-picker');
    await tester.tap(find.text('2013'));
    await tester.pumpAndSettle();
    await capture(tester, 'a26-released-type');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Suggested · tap to add'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await capture(tester, 'a8-new-entry-tags');
    await tester.tap(find.widgetWithText(TagChip, '#horror'));
    await tester.pumpAndSettle();
    await capture(tester, 'd14-tag-picker');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // Add / edit entry from a movie match (Back lands on New entry: pick a
    // match again): the billed cast as actor suggestions, New tag: confirm
    // and pick a category starting on Actors, and the picker's "New on this
    // entry" group.
    // The field lost focus on the way back, so typing needs a tap first.
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Soul');
    await tester.pump(NewEntryScreen.debounce);
    await tester.pumpAndSettle();
    await tester.tap(find.text('MOVIE · 2020'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Suggested · tap to add'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await capture(tester, 'a8-new-entry-actors');
    await tester.tap(find.bySemanticsLabel('Add #tina-fey'));
    await tester.pumpAndSettle();
    await capture(tester, 'd10-new-actor-tag');
    await tester.ensureVisible(find.text('Create tag'));
    await tester.tap(find.text('Create tag'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TagChip, '#tina-fey'));
    await tester.pumpAndSettle();
    await capture(tester, 'd14-tag-picker-new-tag');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // Library › Music: artists, text view, list with photos and grid with
    // photos: the music tabs in the three views.
    await pickChip(tester, 'Music');
    await capture(tester, 'a14-music-artists');
    await pickView(tester, 'List with photos');
    await capture(tester, 'a17-music-list-photos');
    await pickView(tester, 'Grid with photos');
    await capture(tester, 'a18-music-grid');
    await pickView(tester, 'Text');

    // Music › Artist, text view; Music › Album with track ratings.
    await tester.tap(find.text('Alice in Chains'));
    await tester.pumpAndSettle();
    await capture(tester, 'a15-artist');
    await tester.tap(find.text('Dirt'));
    await tester.pumpAndSettle();
    await capture(tester, 'a22-album-details');
    await closeSheet(tester);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();
    await capture(tester, 'a14-music-albums');
    await tester.tap(find.text('Songs'));
    await tester.pumpAndSettle();
    await capture(tester, 'a14-music-songs');

    // Library › Filter sheet from a type view, for music: opened from Songs,
    // the sheet has Music + Songs; Albums instead comes back as the Albums tab
    // (Library › Music: albums (filter result)).
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await capture(tester, 'a3-filter-from-music-songs');
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
    );
    await tester.pumpAndSettle();
    await capture(tester, 'a23-music-songs');
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    final kind = find.descendant(
      of: find.byType(FilterSheet),
      matching: find.widgetWithText(PillChip, 'Songs'),
    );
    await tester.tap(kind);
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.widgetWithText(PillChip, 'Albums'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
    );
    await tester.pumpAndSettle();
    await capture(tester, 'a24-music-albums');
    await tester.tap(find.text('Songs'));
    await tester.pumpAndSettle();

    // Add / edit entry › Saving an album: songs already saved.
    await tester.tap(find.byType(AddButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fill in the details myself'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Title',
      ),
      'Green River',
    );
    await tester.enterText(
      find
          .byWidgetPredicate(
            (w) => w is TextField && w.decoration?.hintText == 'Optional',
          )
          .first,
      'Creedence Clearwater Revival',
    );
    await tester.pumpAndSettle();
    await capture(tester, 'a8-new-album');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await capture(tester, 'd12-replace-songs');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await pickChip(tester, 'Home');

    // Library › Home, light theme.
    final container = ProviderScope.containerOf(
      tester.element(find.text('Library').first),
    );
    container
        .read(displayPreferencesProvider.notifier)
        .setThemeMode(ThemeMode.light);
    await tester.pumpAndSettle();
    await capture(tester, 'd8-home-light');
  });

  testWidgets('the screens the first pass skips', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.text('Library').first),
    );

    // Library › Empty states: a filter nothing matches.
    container
        .read(libraryFilterProvider.notifier)
        .set(const LibraryFilter(tags: {'horror', 'cozy', 'jazz'}));
    await tester.pumpAndSettle();
    await capture(tester, 'a10-empty-filter');
    container.read(libraryFilterProvider.notifier).clear();
    await tester.pumpAndSettle();

    // Add / edit entry with "Look up again", and New entry: pick a match as
    // the picker it opens (phase 5).
    await pickChip(tester, 'Movies');
    await tester.ensureVisible(find.text('Dune: Part Two'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dune: Part Two'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await capture(tester, 'a8-look-up-again');
    await tester.tap(find.text('Look up again'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Dune');
    await tester.pump(NewEntryScreen.debounce);
    await waitForImages(tester, count: 2);
    await capture(tester, 'a13-look-up-again');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await closeSheet(tester);
    await pickChip(tester, 'Home');

    // Library › Movies, list with covers.
    await pickChip(tester, 'Movies');
    await pickView(tester, 'List with covers');
    await capture(tester, 'a20-movies-list-covers');
    await pickView(tester, 'Text');

    // Music › Artist, with photos.
    await pickChip(tester, 'Music');
    await pickView(tester, 'List with photos');
    await tester.tap(find.text('Alice in Chains'));
    await tester.pumpAndSettle();
    await capture(tester, 'a19-artist-photos');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await pickView(tester, 'Text');

    // Add / edit entry › Saving a song: album already saved.
    await tester.tap(find.byType(AddButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fill in the details myself'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Song'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Title',
      ),
      'Rooster',
    );
    final optional = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Optional',
    );
    await tester.enterText(optional.at(0), 'Alice in Chains');
    await tester.enterText(optional.at(1), 'Dirt');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await capture(tester, 'd13-replace-album');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await pickChip(tester, 'Home');

    // Plans › Entry details (timeline off) and the plan note; the linked tags
    // and copy-from sheets.
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Christmas 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Die Hard'));
    await tester.pumpAndSettle();
    await capture(tester, 's8-plan-entry-no-timeline');
    await tester.tap(find.text('Add a note'));
    await tester.pumpAndSettle();
    await capture(tester, 'plan-note-sheet');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await closeSheet(tester);
    await tester.tap(find.byTooltip('Plan options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#christmas'));
    await tester.pumpAndSettle();
    await capture(tester, 's9-linked-tags-sheet');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Plans'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AddButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy a plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Copy from'));
    await tester.pumpAndSettle();
    await capture(tester, 's10-copy-from-sheet');
  });

  testWidgets('the phone at a larger text size', (tester) async {
    // 1.3 is a common font setting. The window is already the phone's
    // 360 x 780 dp (see linux/runner/my_application.cc).
    seasonClock = () => homeDay;
    addTearDown(() => seasonClock = DateTime.now);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
          _demoGitHub(),
        ],
        child: RepaintBoundary(
          key: _root,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: const LibraryApp(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await waitForImages(tester, count: 3);
    await capture(tester, 'large-text-a1-home');
    await tester.tap(find.byTooltip('Change view'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a1k-home-view-menu');
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a1l-home-text');
    await pickView(tester, 'List with covers');
    await tester.drag(find.byType(HomeRow).first, const Offset(0, -3200));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(HomeRow).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    await waitForImages(tester, count: 3);
    await capture(tester, 'large-text-a1a-home-scrolled');
    await revealHeader(tester);
    await tester.tap(find.textContaining('See all '));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a1b-home-see-all');
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a1d-coming-soon-library');
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a1j-coming-soon-discover');
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a1e-coming-soon-all');
    await tester.tap(find.byTooltip('Change view'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a1h-coming-soon-view-menu');
    await tester.tap(find.text('List with covers'));
    await tester.pumpAndSettle();
    await waitForImages(tester, count: 2);
    await capture(tester, 'large-text-a1i-coming-soon-list-covers');
    await pickView(tester, 'Text');
    // The found releases sit above it now: scroll the row into view (the
    // page's list, not the page view the tabs swipe in).
    await tester.scrollUntilVisible(
      find.text('The Hunt for Gollum'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(find.text('The Hunt for Gollum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Hunt for Gollum'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a1f-coming-soon-add');
    Navigator.of(
      tester.element(find.byType(UpcomingAddSheet)),
      rootNavigator: true,
    ).pop();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('The Last Round'),
      -200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(find.text('The Last Round'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Last Round'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a1g-coming-soon-add-dates');
    Navigator.of(
      tester.element(find.byType(UpcomingAddSheet)),
      rootNavigator: true,
    ).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    seasonClock = DateTime.now;
    await pickChip(tester, 'Movies');
    await capture(tester, 'large-text-a4-movies');
    await tester.ensureVisible(segment('Done'));
    await tester.tap(segment('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a3-filter-from-movies-done');
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
    );
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a11-movies-done');
    await revealHeader(tester);
    await tester.ensureVisible(segment('All'));
    await tester.tap(segment('All'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('The Mummy'),
      200,
      scrollable: homeList(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Mummy').last);
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a6-details');
    await closeSheet(tester);
    // Tag in two categories at the larger size: details, the form, the
    // picker and the categories dialog.
    await tester.scrollUntilVisible(
      find.text('Million Dollar Baby'),
      200,
      scrollable: homeList(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Million Dollar Baby').last);
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a6-details-two-cat');
    await tester.ensureVisible(find.text('Edit'));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    // The form's list is lazy: scroll until the Tags box is built.
    await tester.scrollUntilVisible(
      find.text('#clint-eastwood · Director'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a8-edit-entry-two-cat');
    await tester.tap(find.text('#clint-eastwood · Director'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a8-tag-picker-two-cat');
    await tester.ensureVisible(pickerChip('Directors', '#clint-eastwood'));
    await tester.pumpAndSettle();
    await tester.longPress(pickerChip('Directors', '#clint-eastwood'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-d16-tag-categories');
    await tester.tap(dialogText('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await closeSheet(tester);
    await pickChip(tester, 'Home');
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Halloween 2026'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-s2-halloween');
    await tester.tap(find.text('All Halloween'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-s4-pool');
    await tester.tap(find.text('This plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Mummy'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-s7-plan-entry');
    await closeSheet(tester);
    // Back on the Library tab the "+" starts a new entry.
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Library'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AddButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'The Last of Us');
    await tester.pump(NewEntryScreen.debounce);
    await waitForImages(tester, count: 4);
    await capture(tester, 'large-text-a13-new-entry');
    await tester.tap(find.text('GAME · 2013'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a8-form');
    await tester.tap(find.text('Jun 14, 2013'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a25-released-picker');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    // Add / edit entry › New tag: confirm and pick a category, with its ten
    // category chips: a new suggested tag opens it.
    await tester.scrollUntilVisible(
      find.bySemanticsLabel('Add #stealth'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add #stealth'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-d10-new-tag');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // Settings, Settings › Library connection, First run › Connect GitHub and
    // Library › Sync and errors at the larger text size.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-s6-settings');
    // Settings › Books and Movies (the languages read, the release dates
    // shown), then Settings › Languages you read: add a language.
    await tester.scrollUntilVisible(find.text('Languages you read'), 300);
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-s6-settings-books');
    await tester.ensureVisible(find.bySemanticsLabel('Add language'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add language'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-s6-settings-languages');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Version 0.1.0'), 300);
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-s6-settings-bottom');
    await tester.ensureVisible(find.text('Check for new releases'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for new releases'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-s9-upcoming-releases');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('kind-artists')),
      200,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('kind-artists')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kind-artists')));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-s10-follow-artists');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    // Back on Settings, the list may be laid out afresh: find the row again.
    await tester.scrollUntilVisible(find.text('Libri'), 300);
    await tester.ensureVisible(find.text('Libri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Libri'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-d19-about');
    await tester.scrollUntilVisible(find.text('AniList'), 300);
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-d19-about-bottom');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library source'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-d6-connection');
    await tester.tap(find.text('Replace token'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'github_pat_example');
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-f3-connect');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    final largeTextContainer = ProviderScope.containerOf(
      tester.element(find.text('Library').first),
    );
    largeTextContainer
        .read(syncBannerProvider.notifier)
        .show(SyncBanner.couldNotSave);
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a12-could-not-save');
    largeTextContainer
        .read(syncBannerProvider.notifier)
        .show(SyncBanner.notFound);
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a12-not-found');
    largeTextContainer.read(syncBannerProvider.notifier).clear();
    await tester.pumpAndSettle();

    // First run › Pick a branch at the larger text size: the first run after
    // the library is deleted from the phone (Settings › Disconnect: keep or
    // delete), up to the branch list.
    largeTextContainer
        .read(libraryConnectionProvider.notifier)
        .disconnect(keepLibrary: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'github_pat_example');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-f4-branch');
  });

  testWidgets('settings, connection, first run, banners and first load', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
          _syncedRecently,
          _demoGitHub(latency: _demoLatency),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.text('Library').first),
    );

    // Library › Sync and errors: the four banners on the home.
    final banners = container.read(syncBannerProvider.notifier);
    for (final (banner, name) in [
      (SyncBanner.saving, 'a12-saving'),
      (SyncBanner.offline, 'a12-offline'),
      (SyncBanner.couldNotSave, 'a12-could-not-save'),
      (SyncBanner.tokenProblem, 'a12-token-problem'),
      (SyncBanner.tokenExpired, 'a12-token-expired'),
      (SyncBanner.notFound, 'a12-not-found'),
      (SyncBanner.conflict, 'a27-conflict'),
    ]) {
      banners.show(banner);
      await tester.pumpAndSettle();
      await capture(tester, name);
    }
    // Library › Conflict: keep which copy?, from the conflict banner's Choose.
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    await capture(tester, 'd17-conflict');
    await tester.tap(find.text('Decide later'));
    await tester.pumpAndSettle();
    banners.clear();
    await tester.pumpAndSettle();

    // Settings top and bottom, Settings › Library connection.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await capture(tester, 's6-settings');
    // Settings › Books and Movies (the languages read, the release dates
    // shown), then Settings › Languages you read: add a language.
    await tester.scrollUntilVisible(find.text('Languages you read'), 300);
    await tester.pumpAndSettle();
    await capture(tester, 's6-settings-books');
    await tester.ensureVisible(find.bySemanticsLabel('Add language'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add language'));
    await tester.pumpAndSettle();
    await capture(tester, 's6-settings-languages');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Version 0.1.0'), 300);
    await tester.pumpAndSettle();
    await capture(tester, 's6-settings-bottom');
    // Settings › Upcoming releases, Follow: authors (the fixture has no
    // authors tagged, so Artists stands in; the list is the same) and
    // Follow: actors.
    await tester.ensureVisible(find.text('Check for new releases'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for new releases'));
    await tester.pumpAndSettle();
    await capture(tester, 's9-upcoming-releases');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('kind-artists')),
      200,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('kind-artists')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kind-artists')));
    await tester.pumpAndSettle();
    await capture(tester, 's10-follow-artists');
    await tester.scrollUntilVisible(
      find.text('NO LONGER ACTIVE'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await capture(tester, 's10-follow-artists-inactive');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('kind-actors')),
      200,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('kind-actors')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kind-actors')));
    await tester.pumpAndSettle();
    await capture(tester, 's10-follow-actors');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    // Back on Settings, the list may be laid out afresh: find the row again.
    await tester.scrollUntilVisible(find.text('Libri'), 300);
    await tester.ensureVisible(find.text('Libri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Libri'));
    await tester.pumpAndSettle();
    await capture(tester, 'd19-about');
    await tester.scrollUntilVisible(find.text('AniList'), 300);
    await tester.pumpAndSettle();
    await capture(tester, 'd19-about-bottom');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library source'));
    await tester.pumpAndSettle();
    await capture(tester, 'd6-connection');

    // Disconnect is two steps (Settings › Disconnect: confirm, then keep or
    // delete); deleting the library from the phone starts the first run at the
    // welcome screen (First run › Welcome).
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();
    await capture(tester, 'd15-disconnect-confirm');
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Disconnect'),
      ),
    );
    await tester.pumpAndSettle();
    await capture(tester, 'd16-disconnect-keep');
    await tester.tap(find.text('Delete it from this phone'));
    await tester.pumpAndSettle();
    await capture(tester, 'f2-welcome');
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'github_pat_example');
    await tester.pumpAndSettle();
    await capture(tester, 'f3-connect');
    await tester.tap(find.text('Connect'));
    await tester.pump();
    await capture(tester, 'f3-connecting');
    // The repo call has answered, the branches are still loading.
    await tester.pump(_demoLatency + const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    await capture(tester, 'f4-branch-looking');
    await tester.pump(_demoLatency * 2);
    await tester.pumpAndSettle();
    await capture(tester, 'f4-branch');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await capture(tester, 'f5-file');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await capture(tester, 'f6-create');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use a file I already have'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await capture(tester, 'f7-looking');
    // The listing, three files and two commit lookups, each with latency.
    await tester.pump(_demoLatency * 8);
    await tester.pumpAndSettle();
    await capture(tester, 'f7-existing');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create a new library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'libri.json');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create library'));
    await tester.pump();
    await capture(tester, 'f6-creating');
    await tester.pump(_demoLatency * 2);
    await tester.pumpAndSettle();
    await capture(tester, 'f8-done');
    await tester.tap(find.text('Open Libri'));
    await tester.pumpAndSettle();
    expect(find.text('Library'), findsWidgets);

    // Settings › Library connection with the library kept on this phone
    // (Settings › Disconnect: keep or delete, "Keep it on this phone").
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
          initialConnectionProvider.overrideWithValue(
            const LibraryConnection(connected: false, keptLocally: true),
          ),
          _demoGitHub(latency: _demoLatency),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Library source'), 300);
    await tester.tap(find.text('Library source'));
    await tester.pumpAndSettle();
    await capture(tester, 'd6-connection-local');

    // First run › Different file: which library?: connecting again and picking
    // another file than the kept one.
    await tester.tap(find.text('Connect to GitHub'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'github_pat_example');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect'));
    await tester.pump(_demoLatency * 2);
    await tester.pumpAndSettle();
    await tester.pump(_demoLatency * 2);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use a file I already have'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pump(_demoLatency * 8);
    await tester.pumpAndSettle();
    await tester.tap(find.text('backup/library-2025.json'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this file'));
    await tester.pumpAndSettle();
    await capture(tester, 'd18-which-library');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    // First run › Pick an existing file, Library file: new or existing, Pick a
    // branch, Connect GitHub; then Connect GitHub pops back to Settings ›
    // Library connection.
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    }
    // The navigator outlives the scope swap (the root key), so leave Settings ›
    // Library connection and Settings before the next one.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // First run › Splash, on a cold start without a connection.
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...fakeLookupOverrides(),
          initialConnectionProvider.overrideWithValue(
            LibraryConnection.disconnected,
          ),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pump();
    await capture(tester, 'f1-splash');
    await tester.pump(FirstRunFlow.splashDuration);
    await tester.pumpAndSettle();

    // Settings › Library connection with changes that could not be saved, and
    // its Disconnect dialog.
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
          syncStatusProvider.overrideWithValue(
            AsyncValue.data(
              SyncStatus(
                phase: SyncPhase.failed,
                pendingCount: 2,
                lastSynced: DateTime.now().subtract(const Duration(hours: 3)),
              ),
            ),
          ),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Library source'), 300);
    await tester.tap(find.text('Library source'));
    await tester.pumpAndSettle();
    await capture(tester, 'd6-connection-failed');
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();
    await capture(tester, 'd6-disconnect-confirm-pending');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // First run › First load: a library that never finishes loading.
    final never = Completer<String>();
    await tester.pumpWidget(
      ProviderScope(
        // A new key, or the first ProviderScope's container is kept.
        key: UniqueKey(),
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: () => never.future),
          ),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    await capture(tester, 'd7-first-load');
  });

  /// The app with a connection whose token expires at [tokenExpires], for
  /// Library › Token expires soon and the "Token expired" state.
  Future<ProviderContainer> pumpWithToken(
    WidgetTester tester, {
    required DateTime tokenExpires,
    double textScale = 1,
    Override? syncStatus,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
          syncStatus ?? _syncedRecently,
          _demoGitHub(),
          initialConnectionProvider.overrideWithValue(
            LibraryConnection(connected: true, tokenExpires: tokenExpires),
          ),
          connectionStoreProvider.overrideWithValue(MemoryConnectionStore()),
        ],
        child: RepaintBoundary(
          key: _root,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: const LibraryApp(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.text('Library').first),
    );
  }

  // Library › Movies and Settings under three accent picks, in both themes
  // (the accent rework of 2026-12-08): Pastel Green, the default; Vivid
  // Amber, the one pick with white on the accent in light; and Mono.
  testWidgets('accent picks in dark and light', (tester) async {
    seasonClock = () => homeDay;
    addTearDown(() => seasonClock = DateTime.now);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    final preferences = ProviderScope.containerOf(
      tester.element(find.text('Library').first),
    ).read(displayPreferencesProvider.notifier);
    const picks = {
      'pastel-green': AccentPick(AccentHue.green, AccentStrength.pastel),
      'vivid-amber': AccentPick(AccentHue.peach, AccentStrength.vivid),
      'mono': AccentPick.mono,
    };
    await pickChip(tester, 'Movies');
    await waitForImages(tester, count: 3);
    for (final MapEntry(key: name, value: pick) in picks.entries) {
      preferences.setAccent(pick);
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        preferences.setThemeMode(mode);
        await tester.pumpAndSettle();
        await capture(tester, 'accent-$name-${mode.name}-movies');
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        await capture(tester, 'accent-$name-${mode.name}-settings');
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
      }
    }
    preferences.setThemeMode(ThemeMode.dark);
    preferences.setAccent(AccentPick.defaultPick);
    await tester.pumpAndSettle();
  });

  testWidgets('token expires soon warning in dark and light', (tester) async {
    // Six days left, as the artboard's default variant.
    final container = await pumpWithToken(
      tester,
      tokenExpires: DateTime.now().add(const Duration(days: 6)),
    );
    await capture(tester, 'd20-token-expiry');
    container
        .read(displayPreferencesProvider.notifier)
        .setThemeMode(ThemeMode.light);
    await tester.pumpAndSettle();
    await capture(tester, 'light-d20-token-expiry');
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
  });

  testWidgets('token expires soon at a larger text size', (tester) async {
    await pumpWithToken(
      tester,
      tokenExpires: DateTime.now().add(const Duration(days: 1)),
      textScale: 1.3,
    );
    await capture(tester, 'large-text-d20-token-expiry');
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
  });

  testWidgets('what could not be saved or read, told', (tester) async {
    final container = await pumpWithToken(
      tester,
      tokenExpires: DateTime.now().add(const Duration(days: 90)),
      syncStatus: syncStatusProvider.overrideWithValue(
        const AsyncValue.data(
          SyncStatus(
            phase: SyncPhase.failed,
            pendingCount: 1,
            unreadable: 'settings.json version 2 is not supported',
            unreadableFile: 'settings.json',
          ),
        ),
      ),
    );
    final themes = container.read(displayPreferencesProvider.notifier);
    for (final (mode, name) in [
      (ThemeMode.dark, ''),
      (ThemeMode.light, 'light-'),
    ]) {
      themes.setThemeMode(mode);
      await tester.pumpAndSettle();
      await capture(tester, '${name}a12-settings-unreadable');
      container.read(noticesProvider.notifier)
        ..add(
          Notice.lost(const [
            LostChange('Add Weapons', LostWhy.there),
            LostChange('Rate The Mummy 9 of 10', LostWhy.gone),
          ]),
        )
        ..add(
          Notice.aside(
            const Aside(
              name: 'settings.json',
              reason: 'settings.json version 2 is not supported',
              keptAs: 'settings.json.2026-12-28T10-15-00.unreadable',
            ),
            keptLocally: false,
          ),
        );
      await tester.pumpAndSettle();
      await capture(tester, '${name}d21-changes-not-saved');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await capture(tester, '${name}d21-file-put-aside');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
    themes.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();
  });

  testWidgets('an expired token on the home and in the library connection', (
    tester,
  ) async {
    await pumpWithToken(
      tester,
      tokenExpires: DateTime.now().subtract(const Duration(days: 1)),
      syncStatus: syncStatusProvider.overrideWithValue(
        AsyncValue.data(
          SyncStatus(
            phase: SyncPhase.tokenProblem,
            pendingCount: 2,
            lastSynced: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Library source'), 300);
    await tester.tap(find.text('Library source'));
    await tester.pumpAndSettle();
    await capture(tester, 'd6-connection-expired');
  });

  testWidgets('light theme pass over every screen', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
          _syncedRecently,
          _demoGitHub(),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.text('Library').first),
    );
    container
        .read(displayPreferencesProvider.notifier)
        .setThemeMode(ThemeMode.light);
    await tester.pumpAndSettle();
    Future<void> shot(String name) => capture(tester, 'light-$name');
    Future<void> tapText(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    Future<void> back() async {
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    }

    await waitForImages(tester, count: 3);
    await shot('a1-home');
    await tester.tap(find.widgetWithText(ScrollingTab, 'Movies'));
    await tester.pumpAndSettle();
    await shot('a4-movies-text');
    await tester.tap(segment('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await shot('a3-filter-from-movies-done');
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
    );
    await tester.pumpAndSettle();
    await shot('a11-movies-done');
    await tester.tap(segment('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Change view'));
    await tester.pumpAndSettle();
    await shot('a16-view-menu');
    await tapText('Grid with covers');
    await shot('a21-movies-grid');
    await tapText('Newest added');
    await shot('d1-sort');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await pickView(tester, 'List with covers');
    await shot('a20-movies-list-covers');
    await pickView(tester, 'Text');
    await pickChip(tester, 'Home');
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await tapSheetChip(tester, '#horror');
    await shot('a2-filter-sheet');
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.textContaining('Show '),
      ),
    );
    await tester.pumpAndSettle();
    await shot('l5-filtered-short');
    await tapText('Clear all');
    await tester.enterText(searchBox(), 'king');
    await tester.pumpAndSettle();
    await shot('a55-search-home');
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ScrollingTab, 'Movies'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('The Mummy'),
      200,
      scrollable: homeList(),
    );
    await tester.pumpAndSettle();
    await tapText('The Mummy');
    await shot('a6-entry-details');
    await tapText('9 / 10');
    await shot('d11-rating');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tapText('Add to plan');
    await shot('a7-add-to-plan');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete'));
    await tapText('Delete');
    await shot('a9-delete');
    await tapText('Cancel');
    await tapText('Edit');
    await shot('a8-edit-entry');
    await scrollFormTo(tester, find.text('#adventure'));
    await tapText('#adventure');
    await shot('d14-tag-picker');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await back();
    await closeSheet(tester);
    // Tag in two categories in the light theme.
    await tester.scrollUntilVisible(
      find.text('Million Dollar Baby'),
      200,
      scrollable: homeList(),
    );
    await tester.pumpAndSettle();
    await tapText('Million Dollar Baby');
    await shot('a6-entry-details-two-cat');
    await tester.ensureVisible(find.text('Edit'));
    await tapText('Edit');
    // The form's list is lazy: scroll until the Tags box is built.
    await tester.scrollUntilVisible(
      find.text('#clint-eastwood · Director'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await shot('a8-edit-entry-two-cat');
    await tapText('#clint-eastwood · Director');
    await shot('a8-tag-picker-two-cat');
    await tester.ensureVisible(pickerChip('Directors', '#clint-eastwood'));
    await tester.pumpAndSettle();
    await tester.longPress(pickerChip('Directors', '#clint-eastwood'));
    await tester.pumpAndSettle();
    await shot('d16-tag-categories');
    await tester.tap(dialogText('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await back();
    await closeSheet(tester);
    await pickChip(tester, 'Home');
    await tester.tap(find.byType(AddButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'The Last of Us');
    await tester.pumpAndSettle();
    await shot('a13-new-entry');
    await tapText('GAME · 2013');
    await shot('a8-new-entry');
    await tapText('Jun 14, 2013');
    await shot('a25-released-picker');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await back();
    await back();
    await pickChip(tester, 'Music');
    await shot('a14-music-artists');
    await pickView(tester, 'List with photos');
    await shot('a17-music-list-photos');
    await pickView(tester, 'Grid with photos');
    await shot('a18-music-grid');
    await pickView(tester, 'Text');
    await tapText('Alice in Chains');
    await shot('a15-artist');
    await tapText('Dirt');
    await shot('a22-album-details');
    await closeSheet(tester);
    await back();
    await pickChip(tester, 'Home');

    // Plans.
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    await shot('s5-plans');
    await tapText('Halloween 2026');
    await shot('s2-s11-halloween-timeline');
    await tester.tap(find.bySemanticsLabel('Choose year'));
    await tester.pumpAndSettle();
    await shot('s1-year-menu');
    await tapText('2026');
    await tester.tap(find.byTooltip('Plan options'));
    await tester.pumpAndSettle();
    await shot('d3-plan-menu');
    await tapText('Delete plan');
    await shot('d5-delete-plan');
    await tapText('Cancel');
    await tapText('All Halloween');
    await shot('s4-pool');
    await tapText('This plan');
    await tapText('The Mummy');
    await shot('s7-plan-entry');
    await tester.tap(
      find.descendant(
        of: find.byType(PlanEntrySheet),
        matching: find.text('Oct 19–31'),
      ),
    );
    await tester.pumpAndSettle();
    await shot('d2-when');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Remove'));
    await tapText('Remove');
    await shot('plan-timeline-removed');
    await tapText('Undo');
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Plans'),
      ),
    );
    await tester.pumpAndSettle();
    await tapText('Christmas 2026');
    await shot('s1-s12-christmas-checklist');
    await tester.tap(find.byTooltip('Plan options'));
    await tester.pumpAndSettle();
    await tapText('Edit plan');
    await shot('s9-edit-plan');
    await back();
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Plans'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AddButton));
    await tester.pumpAndSettle();
    await shot('s10-new-plan');
    await back();

    // Settings, connection, banners and the first run.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await shot('s6-settings');
    await tester.scrollUntilVisible(find.text('Languages you read'), 300);
    await tester.pumpAndSettle();
    await shot('s6-settings-books');
    await tester.ensureVisible(find.bySemanticsLabel('Add language'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add language'));
    await tester.pumpAndSettle();
    await shot('s6-settings-languages');
    await tapText('Done');
    await tester.scrollUntilVisible(find.text('Version 0.1.0'), 300);
    await tester.pumpAndSettle();
    await shot('s6-settings-bottom');
    await tester.ensureVisible(find.text('Libri'));
    await tester.pumpAndSettle();
    await tapText('Libri');
    await shot('d19-about');
    await tester.scrollUntilVisible(find.text('AniList'), 300);
    await tester.pumpAndSettle();
    await shot('d19-about-bottom');
    await back();
    await tapText('Library source');
    await shot('d6-connection');
    await back();
    await back();
    final banners = container.read(syncBannerProvider.notifier);
    banners.show(SyncBanner.couldNotSave);
    await tester.pumpAndSettle();
    await shot('a12-could-not-save');
    banners.show(SyncBanner.offline);
    await tester.pumpAndSettle();
    await shot('a12-offline');
    banners.show(SyncBanner.conflict);
    await tester.pumpAndSettle();
    await shot('a27-conflict');
    banners.show(SyncBanner.notFound);
    await tester.pumpAndSettle();
    await shot('a12-not-found');
    banners.show(SyncBanner.tokenExpired);
    await tester.pumpAndSettle();
    await shot('a12-token-expired');
    banners.clear();
    await tester.pumpAndSettle();
    container
        .read(libraryConnectionProvider.notifier)
        .disconnect(keepLibrary: false);
    await tester.pumpAndSettle();
    await shot('f2-welcome');
    await tapText('Get started');
    await tester.enterText(find.byType(TextField).last, 'github_pat_example');
    await tester.pumpAndSettle();
    await shot('f3-connect');
    await tapText('Connect');
    await shot('f4-branch');
    await tapText('Continue');
    await shot('f5-file');
    await tapText('Continue');
    await shot('f6-create');
    await back();
    await tapText('Use a file I already have');
    await tapText('Continue');
    await shot('f7-existing');
    await tapText('Use this file');
    await shot('f8-done');
    await tapText('Open Libri');

    // First run › Splash, on a cold start without a connection.
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...fakeLookupOverrides(),
          initialConnectionProvider.overrideWithValue(
            LibraryConnection.disconnected,
          ),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pump();
    ProviderScope.containerOf(tester.element(find.byType(LibraryApp)))
        .read(displayPreferencesProvider.notifier)
        .setThemeMode(ThemeMode.light);
    await tester.pump();
    await shot('f1-splash');
    await tester.pump(FirstRunFlow.splashDuration);
    await tester.pumpAndSettle();
  });

  testWidgets('plans: overview, checklist, timeline, pool, dialogs', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: linkedFixtureJson),
          ),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    await capture(tester, 's5-plans');

    // Plans › Plans with the sync conflict banner.
    final plansBanners = ProviderScope.containerOf(
      tester.element(find.byType(LibraryApp)),
    ).read(syncBannerProvider.notifier);
    plansBanners.show(SyncBanner.conflict);
    await tester.pumpAndSettle();
    await capture(tester, 's15-plans-conflict');
    plansBanners.clear();
    await tester.pumpAndSettle();

    // Plans › Halloween touches and Plan with timing on: the Halloween plan has
    // the timeline on.
    await tester.tap(find.text('Halloween 2026'));
    await tester.pumpAndSettle();
    await capture(tester, 's2-s11-halloween-timeline');
    await tester.tap(find.bySemanticsLabel('Choose year'));
    await tester.pumpAndSettle();
    await capture(tester, 's1-year-menu');
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    await capture(tester, 's1-s11-halloween-checklist');
    await tester.tap(find.byTooltip('Plan options'));
    await tester.pumpAndSettle();
    await capture(tester, 'd3-plan-menu');
    await tester.tap(find.text('Delete plan'));
    await tester.pumpAndSettle();
    await capture(tester, 'd5-delete-plan');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All Halloween'));
    await tester.pumpAndSettle();
    await capture(tester, 's4-pool');
    await tester.tap(find.text('This plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Choose year'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026'));
    await tester.pumpAndSettle();

    // Plans › Entry details (timeline on), When: a day or a period, and Remove
    // with its Undo toast, from an item on the timeline.
    await tester.tap(find.text('The Mummy'));
    await tester.pumpAndSettle();
    await capture(tester, 's7-plan-entry');
    await tester.tap(
      find.descendant(
        of: find.byType(PlanEntrySheet),
        matching: find.text('Oct 19–31'),
      ),
    );
    await tester.pumpAndSettle();
    await capture(tester, 'd2-when');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Remove'));
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await capture(tester, 'plan-timeline-removed');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Plans'),
      ),
    );
    await tester.pumpAndSettle();

    // Plans › Christmas touches and Plan checklist: the Christmas checklist;
    // then Edit plan and New plan.
    await tester.tap(find.text('Christmas 2026'));
    await tester.pumpAndSettle();
    await capture(tester, 's1-s12-christmas-checklist');
    await tester.tap(find.byTooltip('Plan options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit plan'));
    await tester.pumpAndSettle();
    await capture(tester, 's9-edit-plan');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.text('Plans'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AddButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy a plan'));
    await tester.pumpAndSettle();
    await capture(tester, 's10-new-plan');
  });

  testWidgets('the home with nothing to show', (tester) async {
    // Library › Home: nothing to show. No release ahead, nothing In progress
    // and nothing added in the last 30 days; the plan card stays.
    final fixture = withLinkedAlbums(
      decodeLibrary(
        await File(FixtureLibraryRepository.assetPath).readAsString(),
      ),
    );
    final quiet = fixture.copyWith(
      entries: [
        for (final e in fixture.entries)
          if (e.status != EntryStatus.inProgress &&
              !ownUpcoming([e], today: homeDay).any((i) => i.wanted))
            e.copyWith(added: DateTime(2025, 1, 1)),
      ],
    );
    seasonClock = () => homeDay;
    addTearDown(() => seasonClock = DateTime.now);
    for (final scale in [1.0, 1.3]) {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(scale),
          overrides: [
            ...fakeLookupOverrides(),
            libraryRepositoryProvider.overrideWithValue(
              FixtureLibraryRepository(
                loadJson: () async => encodeLibrary(quiet),
              ),
            ),
          ],
          child: RepaintBoundary(
            key: _root,
            child: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: const LibraryApp(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await capture(
        tester,
        scale == 1.0 ? 'a1c-home-nothing' : 'large-text-a1c-home-nothing',
      );
    }
  });

  testWidgets('just released', (tester) async {
    // Library › Home: just released and Home: just released, opened, in
    // dark and light and at a larger text size; then Settings › Upcoming
    // releases with the When something comes out group.
    final fixture = withLinkedAlbums(
      decodeLibrary(
        await File(FixtureLibraryRepository.assetPath).readAsString(),
      ),
    );
    Entry wanted(String id, String title, MediaType type, String released) =>
        Entry(
          id: id,
          type: type,
          title: title,
          released: Released.parse(released),
          status: EntryStatus.want,
          added: DateTime(2026, 9, 1),
        );
    final library = fixture.copyWith(
      entries: [
        ...fixture.entries,
        wanted(
          'books/berserk-43',
          'Berserk Vol. 43',
          MediaType.books,
          '2026-10-01',
        ),
        wanted(
          'movies/cliff-booth',
          'The Further Mis-Adventures of Cliff Booth',
          MediaType.movies,
          '2026-10-01',
        ),
        wanted(
          'games/rayman-retold',
          'Rayman Legends Retold',
          MediaType.games,
          '2026-10-10',
        ),
        wanted(
          'games/hollow',
          'Hollow Knight: Silksong II',
          MediaType.games,
          '2026-10-05',
        ),
      ],
    );
    final settings = AppSettings(
      lastOpened: homeDay,
      justReleased: [
        JustReleasedItem(id: 'books/berserk-43', shown: homeDay),
        JustReleasedItem(id: 'movies/cliff-booth', shown: homeDay),
        JustReleasedItem(id: 'games/rayman-retold', shown: homeDay),
        JustReleasedItem(id: 'games/hollow', shown: homeDay),
      ],
    );
    seasonClock = () => homeDay;
    justReleasedClock = () => homeDay;
    addTearDown(() {
      seasonClock = DateTime.now;
      justReleasedClock = DateTime.now;
    });
    for (final (scale, light) in [(1.0, false), (1.0, true), (1.3, false)]) {
      final prefix =
          '${scale == 1.0 ? '' : 'large-text-'}${light ? 'light-' : ''}';
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(prefix),
          overrides: [
            ...fakeLookupOverrides(),
            libraryRepositoryProvider.overrideWithValue(
              FixtureLibraryRepository(
                loadJson: () async => encodeLibrary(library),
                settings: settings,
              ),
            ),
          ],
          child: RepaintBoundary(
            key: _root,
            child: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: const LibraryApp(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LibraryApp)),
      );
      container
          .read(displayPreferencesProvider.notifier)
          .setThemeMode(light ? ThemeMode.light : ThemeMode.dark);
      await tester.pumpAndSettle();
      await capture(tester, '${prefix}a1d-home-just-released');
      await tester.tap(find.byType(JustReleasedCardFace));
      await tester.pumpAndSettle();
      await capture(tester, '${prefix}a1e-home-just-released-opened');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      if (light) continue;
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Check for new releases'), 300);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check for new releases'));
      await tester.pumpAndSettle();
      await capture(tester, '${prefix}s9-upcoming-releases-comes-out');
      // Back to Home for the next pass: the app under the capture boundary
      // keeps its screens from one pump to the next.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a tag created from all Authors', (tester) async {
    await walkTagListCreate(tester);
  });

  testWidgets('a tag created from all Authors at a larger text size', (
    tester,
  ) async {
    await walkTagListCreate(tester, scale: 1.3);
  });

  testWidgets('long lists with the rail and the grid thumb', (tester) async {
    // Enough entries for three screens, spread over the decades. Every
    // movie carries #adventure, a tag no other type has, so a filter on it
    // alone gives Library › Filtered results, one type.
    final padded = padForLongLists(
      withLinkedAlbums(
        decodeLibrary(
          await File(FixtureLibraryRepository.assetPath).readAsString(),
        ),
      ),
    );
    final long = padded.copyWith(
      entries: [
        for (final e in padded.entries)
          e.type == MediaType.movies && !e.tags.contains('adventure')
              ? e.copyWith(tags: [...e.tags, 'adventure'])
              : e,
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: () async => encodeLibrary(long)),
          ),
        ],
        child: RepaintBoundary(key: _root, child: const LibraryApp()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ScrollingTab, 'Movies'));
    await tester.pumpAndSettle();
    await capture(tester, 'l2-rail-newest-added');

    // The header scrolls away with the list; Library in the pill brings it back
    // (Library › Home, DESIGN.md section 3).
    await tester.drag(find.byType(EntryRow).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await capture(tester, 'a4-movies-scrolled');
    await tester.tap(find.widgetWithText(FloatingNavBar, 'Library'));
    await tester.pumpAndSettle();
    expect(find.text('Newest added'), findsOneWidget);

    // Library › Filter sheet with a long group as a row, and Filter: all
    // Authors behind it. From All: the authors are on books, so Movies alone
    // would hide the group (Library › Filter sheet).
    await pickChip(tester, 'Home');
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    final authorsRow = find.widgetWithText(TagGroupRow, 'Authors');
    await tester.scrollUntilVisible(authorsRow, 200, scrollable: sheetList());
    await tester.pumpAndSettle();
    await capture(tester, 'a2-filter-long-group');
    await tester.tap(authorsRow);
    await tester.pumpAndSettle();
    await capture(tester, 'a28-tag-list');
    await tester.tap(find.text('Agatha Christie'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'le');
    await tester.pumpAndSettle();
    await capture(tester, 'a28-tag-list-search');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await capture(tester, 'a2-filter-long-group-picked');
    await closeSheet(tester);
    await pickChip(tester, 'Movies');

    await revealHeader(tester);
    await tester.tap(find.text('Newest added'));
    await tester.pumpAndSettle();
    await revealHeader(tester);
    await tester.tap(find.text('Year, newest first'));
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('90s'));
    await tester.pumpAndSettle();
    await capture(tester, 'l1-rail-year');

    await revealHeader(tester);
    await tester.tap(find.text('Year, newest first'));
    await tester.pumpAndSettle();
    await revealHeader(tester);
    await tester.tap(find.text('Rating, highest first'));
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    await capture(tester, 'l1-rail-rating');
    await revealHeader(tester);
    await tester.tap(find.text('Rating, highest first'));
    await tester.pumpAndSettle();
    await revealHeader(tester);
    await tester.tap(find.text('Year, newest first'));
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();

    await revealHeader(tester);
    await tester.tap(find.byTooltip('Change view'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grid with covers'));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(const Offset(342, 330));
    await tester.pump();
    await gesture.moveTo(const Offset(342, 520));
    await tester.pump(const Duration(milliseconds: 250));
    await capture(tester, 'l4-grid-thumb');
    await gesture.up();
    await tester.pumpAndSettle();

    // Library › Filtered results, one type and several types.
    final container = ProviderScope.containerOf(
      tester.element(find.text('Library').first),
    );
    container
        .read(libraryFilterProvider.notifier)
        // A filter that names a type is that type's own view; one that
        // names none and matches one type is Library › Filtered results, one
        // type.
        .set(const LibraryFilter(tags: {'adventure'}));
    container
        .read(displayPreferencesProvider.notifier)
        .setFilteredSort(LibrarySort.yearNewest);
    await tester.pumpAndSettle();
    await tester.tap(find.text('00s'));
    await tester.pumpAndSettle();
    await capture(tester, 'l5-filtered-one-type');
    container
        .read(libraryFilterProvider.notifier)
        .set(const LibraryFilter(tags: {'halloween'}, types: {}));
    await tester.pumpAndSettle();
    container
        .read(libraryFilterProvider.notifier)
        .set(const LibraryFilter(types: {MediaType.movies, MediaType.shows}));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rail-dot-Shows')));
    await tester.pumpAndSettle();
    await capture(tester, 'l6-filtered-several-types');

    // Library › Long list: music artists A–Z: the alphabet rail on a long
    // artist list.
    container.read(libraryFilterProvider.notifier).clear();
    await tester.pumpAndSettle();
    await pickChip(tester, 'Music');
    await tester.tap(find.text('M'));
    await tester.pumpAndSettle();
    await capture(tester, 'l3-rail-artists');
  });

  testWidgets('the long tag group and all Authors at a larger text size', (
    tester,
  ) async {
    final long = padForLongLists(
      withLinkedAlbums(
        decodeLibrary(
          await File(FixtureLibraryRepository.assetPath).readAsString(),
        ),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeLookupOverrides(),
          libraryRepositoryProvider.overrideWithValue(
            FixtureLibraryRepository(loadJson: () async => encodeLibrary(long)),
          ),
        ],
        child: RepaintBoundary(
          key: _root,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: const LibraryApp(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    final authorsRow = find.widgetWithText(TagGroupRow, 'Authors');
    await tester.scrollUntilVisible(authorsRow, 200, scrollable: sheetList());
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a2-filter-long-group');
    await tester.tap(authorsRow);
    await tester.pumpAndSettle();
    await capture(tester, 'large-text-a28-tag-list');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await closeSheet(tester);
  });

  testWidgets('pick a match lookup states: looking up, offline, not set up', (
    tester,
  ) async {
    for (final (name, overrides) in [
      (
        'a13-looking-up',
        fakeLookupOverrides(latency: const Duration(seconds: 30)),
      ),
      ('a13-offline', fakeLookupOverrides(failure: LookupFailure.offline)),
      ('a13-not-set-up', fakeLookupOverrides(configured: false)),
    ]) {
      // The root key would carry the last state's open screen over into
      // the next scope; tear the tree down between them.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            libraryRepositoryProvider.overrideWithValue(
              FixtureLibraryRepository(loadJson: linkedFixtureJson),
            ),
            ...overrides,
          ],
          child: RepaintBoundary(key: _root, child: const LibraryApp()),
        ),
      );
      // The fixture loads off the frame clock, so settling is not enough.
      for (
        var i = 0;
        i < 50 && find.byType(AddButton).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AddButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Carrie');
      // Plain pumps: the spinner of the first state never settles.
      await tester.pump(NewEntryScreen.debounce);
      await tester.pump(const Duration(milliseconds: 200));
      await capture(tester, name);
    }
  });
}

/// The fake lookup, whose series lists fail while [failing] is set.
class _FlakySeries extends FakeLookupSource {
  bool failing = false;

  @override
  Future<SeriesParts?> seriesParts(String source, {String? name}) async {
    if (failing) throw const LookupException(LookupFailure.offline);
    return super.seriesParts(source, name: name);
  }
}
