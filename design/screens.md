# Screens of the phone app

A checklist of every screen, sheet, dialog and menu the app can show, taken
from the code (`lib/features/`), for the move of the design to Figcraft.
A ticked item has a capture in `design/screenshots/<area>/` (git-ignored),
taken from the Galaxy S25 over wireless ADB at 1080 × 2340 (360 × 780 dp),
dark theme, on 2026-12-05. Those files end in `-dark.png`; the names below
leave that out. The light captures are listed at the end.

- `[x]` captured, with the file name after it
- `[ ]` not captured; the reason follows in italics
- The walk was read-only: nothing was saved, deleted, rated, synced, ticked
  off or switched. Forms were opened and left with Back, dialogs with
  Cancel. What could only be seen by changing something is left unticked
  with the reason.
- A few things were touched and put back, none of them library data: the
  view of each list (switched to Text and List with the owner's go-ahead,
  then back to what it was: Grid for the types and Music, List with covers
  for Home and Coming soon), the Coming soon tab (back on Library), a
  filter of Movies + Want (session only; reset) and the search text
  (cleared).

## Library (`library/`)

### Home

- [x] Home tab: active plan card, Coming soon rows: `home`
- [x] Home tab, scrolled to the recent changes: `home-end`
- [x] View menu on Home (List with covers / Text): `view-menu-home`
- [x] View menu on a type (Text / List with covers / Grid with covers): `view-menu`
- [x] Filter sheet: `filter-sheet`, `filter-sheet-scrolled`, with two filters picked `filter-sheet-picked`
- [x] A filtered list (Movies, Want): `filtered`
- [x] Sort sheet: `sort-sheet`
- [x] Search: field focused `search-focused`, results `search-results`, no results `search-no-results`
- [x] Larger cover, by long-press: `larger-cover`
- [x] Tag list, all tags of one category (from the filter sheet): `tag-list`
- [ ] Home: Just released card. *Nothing had come out since the app was last opened, so Home had no card.*
- [ ] Home: Just released, opened (Dismiss / Dismiss all). *Needs the card.*
- [x] Home in Text view: `home-text`

### Per type

Each type in the view the phone has picked for it, which is Grid with
covers for all six, then in the other two views.

- [x] Movies: `movies`
- [x] Shows: `shows`
- [x] Books (with series tiles): `books`
- [x] Games (with series tiles): `games`
- [x] Anime: `anime`
- [x] Music: see Music below
- [x] A series, opened from its tile: `series-open`
- [x] Text view of each type: `movies-text`, `shows-text`, `books-text`, `games-text`, `anime-text`
- [x] List with covers view of each type: `movies-list`, `shows-list`, `books-list`, `games-list`, `anime-list`
- [ ] The other sort orders. *Picking a sort changes a stored setting.*
- [x] Library skeleton (loading): `system/library-skeleton` (from the test)
- [x] Empty library: `empty-library`; an empty type (Anime): `empty-type` (from the test)

## Coming soon and Discover (`coming-soon/`)

- [x] Coming soon: Library tab: `library-tab`, its end with "Date not set" `library-tab-end`
- [x] Coming soon: Discover tab: `discover-tab`
- [x] Coming soon: All tab: `all-tab`, `all-tab-scrolled`
- [x] Discover: the sheet of a row (Not interested / Add to library): `discover-add-sheet`
- [x] View menu: `view-menu`
- [x] Coming soon in Text view: `library-tab-text`
- [ ] A title that is out, by long-press on its row (Open details, Status, Mark as done, Hide from Coming soon), and the "hidden from Coming soon" toast. *Built 2026-12-27; captured by the walk "coming soon out now" (`a1q` to `a1s`), not yet on the phone.*
- [ ] The add sheet of a title that is out, with its rating and Unfollow, and the Unfollow and Not interested toasts. *Built 2026-12-27; the same walk (`a1n` to `a1p`).*
- [x] An empty tab ("Nothing new is coming up."), Discover in an empty library: `empty-discover-tab` (from the test)
- [ ] A "New episodes" row. *None in the list today.*

## Entry details (`entry/`)

- [x] Details: movie in a series: `details-movie`, `details-movie-end`
- [x] Details: show with seasons: `details-show`, `details-show-end`
- [x] Details: book in a series: `details-book`, `details-book-end`
- [x] Details: book not released yet, status Want: `details-book-unreleased`
- [x] Details: game: `details-game`, `details-game-end`
- [x] Details: anime with seasons: `details-anime`, `details-anime-end`
- [x] Details: album with a track list: `details-album`, `details-album-end`, all tracks shown `details-album-all-tracks`
- [x] Details: song: `details-song`
- [x] Larger cover with "Change cover": `larger-cover`
- [x] Rating sheet: `rating-sheet`
- [x] Add to plan sheet: `add-to-plan-sheet`
- [x] Season status sheet: `season-status-sheet`
- [x] Season screen (one season and its episodes): `season-screen`
- [x] All seasons screen: `all-seasons`
- [x] Series screen with parts not in the library ("Add" rows): `series-with-missing-parts`, `series-with-missing-parts-end`
- [x] Series options menu: `series-options-menu`
- [x] Series cover sheet: `series-cover-sheet`
- [x] "Show in this series" sheet: `series-parts-sheet`
- [x] Delete entry dialog: `delete-dialog`
- [ ] Delete entry dialog with "Also delete its cover file". *Needs Delete on an entry with an uploaded cover; not tried.*
- [ ] Details with a note, with "In cinemas · Digital" dates, with a plan listed. *No such entry was opened; the layout is the same sheet.*
- [ ] Album: track list couldn't load (Retry); album without an online match ("Add tracks manually"). *Needs an offline phone or an album with no match.*
- [ ] Track ratings filled in. *The album opened has none; rating a track changes data.*
- [ ] Dropped season dialog. *Only appears on setting a show to DNF.*

## Add / edit entry (`add-edit/`)

- [x] New entry, empty: `new-entry`
- [x] New entry: results across types: `new-entry-results` (keyboard up), `new-entry-results-full`
- [x] New entry: Games with the platform chip: `new-entry-games`
- [x] Platform picker sheet: `platform-picker`
- [x] New entry: music results, Albums: `new-entry-music-results`; Songs: `new-entry-songs`
- [x] New entry: one artist's albums: `new-entry-artist-albums`
- [x] Entry form, new, filled from a match (movie): `form-new-movie`
- [x] Entry form, new, "Fill in the details myself" (song): `form-new-manual`
- [x] Entry form, edit, movie: `form-edit-movie`, `-2`
- [x] Entry form, edit, show with the seasons editor: `form-edit-show`, `-2`, `-3`
- [x] Entry form, edit, book (pages, formats, series): `form-edit-book`, `-2`, `-3`
- [x] Entry form, edit, game (platforms): `form-edit-game`, `-2`, `-3`
- [x] Entry form, edit, anime ("Split into"): `form-edit-anime`, `-2`, `-3`
- [x] Entry form, edit, album: `form-edit-album`, `-2`
- [x] Entry form, edit, song: `form-edit-song`, `-2`
- [x] Tag picker sheet: `tag-picker`, a category open `tag-picker-category`
- [x] Tag picker: create a tag: `tag-picker-create`
- [x] Tag picker: all tags of a large category: `tag-picker-all-of-category`
- [x] Released sheet (date wheels): `released-sheet`
- [x] Cover picker sheet: `cover-picker`
- [x] Upload a cover sheet (Photo library / Files): `cover-source-sheet`
- [x] Split sheet (how an anime's seasons are split): `split-sheet`
- [ ] Similar tag dialog. *Appears only on tapping Create with a name close to an existing tag; Create was not pressed.*
- [ ] Cover fit sheet, cover file sheet, delete own cover file dialog. *Need a photo picked or an uploaded cover tapped; the system photo picker was not opened.*
- [ ] "Search for more covers" and "Extended search" results. *Not pressed; each is one more lookup with the same layout.*
- [ ] Tracks editor (Edit tracks) and its "Discard your changes?" dialog. *Needs an album with a hand-made track list or no online match.*
- [ ] Entry details of an album with a possible online match, the Review screen "Is this the same album?" and its lookup. *New on 2026-12-22, after these captures.*
- [ ] Replace dialogs (saving an album whose songs are saved; saving a song whose album is saved). *Appear only on Save / Add.*
- [ ] Lookup notices: not set up, failed, offline, "Looking up". *Error and loading states.*
- [ ] Form validation (Add with no title). *Add was never pressed.*

## Music (`music/`)

- [x] Music: Artists tab: `artists`
- [x] Music: Albums tab: `albums`
- [x] Music: Songs tab: `songs`
- [x] One artist: `artist`
- [x] Larger artist photo with "Change photo": `larger-artist-photo`
- [x] Pick a photo sheet: `artist-photo-sheet`
- [ ] One artist with both Albums and Songs sections. *The artist opened has albums only.*
- [x] Text view of the three tabs: `artists-text`, `albums-text`, `songs-text`
- [x] List with photos / covers view of the three tabs: `artists-list`, `albums-list`, `songs-list`

## Plans (`plans/`)

- [x] Plans list (Active, Finished): `plans-list`
- [x] One plan, checklist, Christmas artwork: `plan`
- [x] One plan, "All Christmas" tab: `plan-all-tab`, a row's actions open `row-actions`
- [x] A finished plan, Halloween artwork: `plan-done`, `plan-done-all-tab`
- [x] Plan menu: `plan-menu`
- [ ] A plan's actions, by long-press in the plans list; the card on a plan with everything done, and on a finished one; Edit plan of a finished plan. *Built 2026-12-27; captured by the walk "plan finish" (`plan-list-actions`, `plan-all-done`, `plan-finished`, `plan-finished-menu`, `plan-finished-edit`, `plans-finished`), not yet on the phone.*
- [x] Year menu: `plan-year-menu`
- [x] Plan entry sheet: `plan-entry-sheet`
- [x] Plan note sheet: `plan-note-sheet`
- [x] Remove from plan dialog: `remove-from-plan-dialog`
- [x] Delete plan dialog: `delete-plan-dialog`
- [x] Plan form, new: `plan-form-new`
- [x] Plan form, new, "Copy a plan": `plan-form-new-copy`
- [x] Plan form, "Copy to a new year": `plan-form-copy`
- [x] "Copy from" sheet: `copy-from-sheet`
- [x] Plan form, edit: `plan-form-edit`, `-2`
- [x] Linked hashtags sheet: `plan-form-tags-sheet`
- [x] Timeline view of a plan (the owner switched Christmas 2026 to a timeline for the capture): `plan-timeline`, `plan-timeline-2`
- [x] Plan entry sheet of a timeline plan, with the When row: `plan-entry-sheet-timeline`
- [x] When sheet: `when-sheet`
- [ ] The timeline's "Today" button, and a timeline with Halloween artwork. *No Today button showed on Dec 5, before the plan's first date; the Halloween plan stayed a checklist.*
- [ ] A plan without seasonal artwork, and a free-form plan without the second tab. *Both plans are seasonal and linked to a tag.*
- [x] Plans list, empty ("No plans yet"): `plans-list-empty`; empty plan ("Nothing in this plan yet"), a made-up "Road trip 2027" without a linked tag: `plan-empty` (from the test)
- [ ] "This plan is gone." *Needs the plan deleted from another device while open.*

## Settings (`settings/`)

- [x] Settings: Preview, Theme, Accent color: `settings`
- [x] Settings: Plans, Games, Books: `settings-2`
- [x] Settings: Movies, Data, Upcoming releases, About: `settings-3`
- [x] Languages you read sheet: `language-picker`
- [x] Library connection: `connection`, `connection-2`
- [x] Disconnect dialog: `disconnect-dialog`
- [x] Replace token (Connect GitHub): `replace-token`
- [x] Your covers: `your-covers`
- [x] Artists without a photo: `artists-without-photo`
- [x] Upcoming releases: `upcoming-releases`, `upcoming-releases-2`
- [x] Follow list (Authors): `follow-list`
- [x] About: `about`, `about-2`
- [x] Open-source licenses (Flutter's own page): `licenses`
- [x] "Keep your library on this phone?" dialog: `system/keep-library-dialog` (from the test)
- [ ] Your covers: confirming a delete. *Needs a cover set to Delete.*
- [ ] The other accent colors and the Dark / Light theme buttons. *Each tap changes a setting.*
- [ ] "How do I create a token?" *Not pressed; it may leave the app.*
- [x] Library connection when not connected ("Connect to GitHub"), the library kept on the phone: `system/connection-not-connected` (from the test)

## Sync, first run and notifications (`system/`)

None of these could be reached read-only on the phone, so they come from
the test (see "From the test" below), on fixture data.

- [x] Splash: `splash`
- [x] First run: welcome `first-run-welcome`, token and repository `first-run-connect`, with a token typed `first-run-connect-filled`, "Which library?" dialog `which-library-dialog`
- [x] Sync banner: saving `banner-saving`, offline `banner-offline`, failed `banner-failed`, token `banner-token`
- [x] Conflict dialog: `conflict-dialog`
- [x] Token expiry dialog: `token-expiry-dialog`
- [ ] First run: pick a branch, new or existing file, create a library, pick a file, all set. *Not asked for; the screenshot walk has them (`f4` to `f8`).*
- [ ] Sync banner: token expired, repo not found, conflict. *Not asked for; the screenshot walk has them.*
- [ ] Release notification and the notification permission prompt. *Need a release day; the prompt is Android's.*

## From the test

Captured on 2026-12-06 on the Linux dev target, not on the phone, with

    flutter test integration_test/design_captures_test.dart -d linux

at the same 1080 × 2340 (360 × 780 dp at 3×), on the fixture library with
the fake lookups and the fake GitHub, each in dark and in light: 36 files.
A Linux capture has no status bar or gesture bar, and its covers are the
drawn placeholders, not real artwork. The phone install was not touched.

- [x] `system/`: `splash`, `first-run-welcome`, `first-run-connect`, `first-run-connect-filled`, `which-library-dialog`, `connection-not-connected`, `keep-library-dialog`, `banner-saving`, `banner-offline`, `banner-failed`, `banner-token`, `conflict-dialog`, `token-expiry-dialog`, `library-skeleton`
- [x] `library/`: `empty-library`, `empty-type`
- [x] `coming-soon/`: `empty-discover-tab`
- [x] `plans/`: `plans-list-empty`, `plan-empty`

## Light theme

Captured on 2026-12-06 with Theme set to Light in Settings: 46 files ending
in `-light.png`, of the screens where light differs in more than the
palette (borders and shadows in place of tints, cover marks, artwork,
scrims, the floating navigation). Christmas 2026 was a timeline for all
but the last item.

- [x] `library/`: `home`, `movies`, `movies-text`, `movies-list`, `shows`, `filter-sheet`, `sort-sheet`, `view-menu`
- [x] `coming-soon/`: `library-tab`, `discover-tab`, `discover-add-sheet`
- [x] `entry/`: `details-movie`, `details-movie-end`, `details-show`, `details-album`, `rating-sheet`, `season-status-sheet`, `add-to-plan-sheet`, `delete-dialog`
- [x] `add-edit/`: `new-entry-results`, `form-edit-movie`, `form-edit-movie-2`, `tag-picker`
- [x] `music/`: `artists`, `artist`
- [x] `plans/`: `plans-list`, `plan-timeline`, `plan-all-tab`, `plan-done`, `plan-menu`, `plan-entry-sheet-timeline`, `when-sheet`, `plan-form-edit`
- [x] `settings/`: `settings`, `settings-2`, `settings-3`, `connection`, `disconnect-dialog`, `upcoming-releases`
- [x] The Christmas plan as a checklist again (the owner switched it back): `plans/plan`, `plans/plan-entry-sheet`
- [x] Larger cover, by long-press, and where its button leads: a title `library/larger-cover`, a series tile ("Choose series cover") `library/larger-series-cover`, an artist `music/larger-artist-photo`, a plan row `plans/larger-cover`, and "Change cover" `add-edit/cover-picker`
- [x] Everything under "From the test" above, each as `-light.png` next to its `-dark.png`
- [ ] Everything else in light. *Same structure as dark; only the palette changes.*
