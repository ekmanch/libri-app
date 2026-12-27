# Libri

Phone-first Flutter app (Android, Samsung Galaxy S25; a Linux desktop build may come later) that is the front end for my personal media library: movies, shows, books, games, music and anime. The data lives in a separate private GitHub repo, `ekmanch/library`, as `library.json`.

## Read these first

- `docs/DESIGN.md`: every settled product and design decision, the screen list, the data format and the sync rules. This is the source of truth. If code and DESIGN.md disagree, ask me.
- The phone design source is `libri-design/libri-phone.figcraft`, in the sibling `libri-design` repo (read it with FigCraft; dark and light screens are on separate pages). It is the design reference since 2026-12-08. The pages "Screens (dark)" and "Screens (light)" hold one 360 × 780 frame per mockup, named "Screen › state" (Library › Filters sheet, Settings › Settings). DESIGN.md, TODO.md and the code refer to mockups by those names, or by the screen name alone for the whole screen. Read it only; I edit the design myself.
- There is no `design/canvas.html`; don't mention it or check against it. "Mockup revision of …" in DESIGN.md and TODO.md dates a change to the mockups; where such a note and the FigCraft file differ, the FigCraft file wins. Older commits use retired codes (A1, D14, F3…); the map from codes to names is in commit a9d7816 (`git show a9d7816:design/screen-map.md`).
- `TODO.md`: the build order. Work through it top to bottom unless I say otherwise.
- `lib/theme/app_theme.dart`: colors, fonts and the theme extension. Never hard-code a color or font in a widget; add it to the theme instead.

## Git rules

- **Never commit, amend, push, tag or create a branch unless I explicitly ask for it in that message.** Finishing a task is not a request to commit. A general instruction earlier in the conversation is not one either.
- When a task is done, end your reply with the **suggested commits**, in the format and the commit message style that `~/.claude/CLAUDE.md` sets under "Git rules" for every project. The phase in the style is the TODO.md phase, with its letter where there is one, e.g. `feat(music): Add artist list with alphabet rail (phase 1d)`.
- When I have asked for commits, commit a step only after its formatter, analyzer and tests have passed: chain the checks and the commit with `&&`, never `;`, and never commit on a pipeline whose exit status comes from `tail` or `grep` (use `set -o pipefail` or check the test command's own status). A commit that lands over failing tests must not happen.
- Never touch the `ekmanch/library` data repo from this project except through the app's own sync code, and never during development unless I ask. Use the fixture file for testing.
- Phases 0 and 1 never write to the data repo. Switching `ekmanch/library` from Markdown to JSON as the source of truth, including reversing its pre-commit hook so Markdown is generated from JSON, happens on a feature branch in that repo at the start of the wiring phase (TODO.md phase 3), and not before.

## Working rules

- Tick off items in `TODO.md` as they are completed. Add new items there when you find missing work, instead of doing unplanned work silently.
- Phase 1 is UI only, on fixture data. Do not add networking, GitHub access or file writing before the phase that calls for it.
- Linux desktop is a dev and test target only, not a shipping platform. Use it for the integration tests; never add Linux-only features.
- Integration tests and captures never open a window on my desktop. Run them only through `tool/test_headless.sh`, which draws on a virtual X display; never run `flutter test -d linux` or `flutter run -d linux` directly. The script takes the arguments of `flutter test`: with no path it runs all of `integration_test`, with a path only that file. The same goes for every screenshot or capture run (`screenshots_test.dart`, `sizes_test.dart`, `design_captures_test.dart`).
- To look at a screen, run `tool/test_headless.sh integration_test/screenshots_test.dart`; it writes PNGs to `screenshots/` (git-ignored) from inside the app. Never capture the desktop with a system screenshot tool.
- The fixture is small. To try long lists (the jump rail and the grid's fast scroll) on a device, run with `--dart-define=LONG_LISTS=true`; `lib/dev/long_lists.dart` then pads every type with generated entries. Development only, never on by default.
- States that nothing produces yet can be forced for a look: `--dart-define=FIRST_RUN=true` starts at the splash and the First run screen, and `--dart-define=SYNC_BANNER=saving|offline|failed|token` shows that banner (Library › Sync and errors). Both live in `lib/dev/demo_states.dart`. Development only, never on by default.
- The lookups need API keys: copy `secrets.example.json` to `secrets.json`, fill it in, and run with `--dart-define-from-file=secrets.json`. `secrets.json` is git-ignored and never committed. Without it, movies, shows and games say their lookup is not set up; AniList, Open Library and Deezer need no key. The tests and walks never need keys: they use the fake in `lib/dev/fake_lookup.dart`.
- The launcher icon is picked at build time: `--dart-define=APP_ICON=niagara` (the blue outline, for launchers such as Niagara) or `APP_ICON=libri` (the adaptive peach and paper icon, the default). `android/app/build.gradle.kts` reads it; any other value fails the build.
- Verifying a screen: capture it at the phone's 360 × 780 dp (the Linux window is set to that size) and again at text scale 1.3 (the `large-text-` captures in `screenshots_test.dart`). The FigCraft frames are 360 × 780 too, but have a status bar and a home indicator the captures lack, so compare proportions, not pixels. Every screen, sheet and dialog gets a capture when it is built. Before calling a phase done, have a subagent that did not write the code compare each capture with its frame in `libri-phone.figcraft` (rendered with the figcraft screenshot tool, dark and light) and list the differences.
- The mockups show one example of each screen and pattern, not every state. Something the app has and the mockup doesn't is not a mistake: never remove or change it for that reason.
- For anything the mockup doesn't show, follow DESIGN.md and how this app already does it (the shared widgets in `lib/widgets/`, the nearest screen).
- If the app and the mockup disagree on something the task doesn't mention, leave the app as it is and tell me.
- Rules shared with the desktop app, `libri-kde` (the data model, sync, tags, the lookups, what counts as coming or released), must behave the same in both. When a task changes one, change `libri-kde` too, or tell me if the desktop isn't part of the task. Rules with shared test cases, like `coming_titles.json`, get their cases updated in both repos: `test/fixtures/` here, `assets/fixtures/` there.
- A change that only affects the phone's layout or platform (sheets, touch, Android) needs nothing done in the desktop app.
- UI that repeats across screens (search box, chips, buttons, rows) is one shared widget in `lib/widgets/`, never copied.
- Ask before adding a package. Say what it is for and what the alternative is.
- Ask before changing anything that DESIGN.md marks as settled. Proposals are welcome; silent changes are not.
- UI text uses American spelling ("color", "favorite") and sentence case.
- Test in proportion to the change. For a fix or a small feature, first work out what the change could plausibly break: the code it touches, what calls that code, and the screens that show it. Then check only that: run the test files for those areas (for example `flutter test test/features/library/`), capture only the affected screens (one walk with `--plain-name`, e.g. `tool/test_headless.sh integration_test/screenshots_test.dart --plain-name "library screens in dark and light"`), and look only at those captures. Say in the reply what you checked and why that was enough. Do not rerun every walk, the sizes walk or the accessibility audit for a local change.
- The full pass runs at the end of a phase, and when a change reaches every screen (the theme, a widely used widget in `lib/widgets/`, the models, the codec or the repository): all of `flutter test`, every screenshot walk at 360 and at 1.3, the sizes walk, the accessibility audit, and the subagent review of the captures against the mockups.
- Before finishing a task, always run the formatter, `flutter analyze` and `flutter test` on the tests chosen above (all three are headless already), and tell me if any of them fail. Run integration tests only when the task touches something they cover, and then only through `tool/test_headless.sh`:

```bash
dart format .
```

```bash
flutter analyze
```

```bash
flutter test test/features/library/  # The affected areas; plain `flutter test` for a full pass.
```

## Code conventions

- State management: Riverpod. Navigation: Flutter's built-in Navigator; no routing package unless I ask.
- Feature-first folders: `lib/features/<feature>/` with widgets and state together; shared widgets in `lib/widgets/`; models in `lib/data/models/`.
- All reading and writing of the library goes through one `LibraryRepository` interface. Phase 1 uses a fixture implementation; the GitHub implementation comes later. Widgets never know which one they have.
- Models are immutable, built with freezed and json_serializable. The generated `*.freezed.dart` and `*.g.dart` files are committed so the repo builds without a generation step; after changing a model run `dart run build_runner build` and commit the output.
- Every change to the library is expressed as a small operation ("set status", "add entry", "rate track") so it can be re-applied after a sync conflict. Operations never reorder existing entries or plans.
- All `library.json` text goes through `lib/data/library_codec.dart`, so that a save produces a minimal git diff. After editing the fixture by hand, run `dart run tool/format_fixture.dart` to restore the canonical form.
- Display preferences (theme, accent, view per type, sort) are stored on the device, never in `library.json`.
- Touch targets are at least 48 dp (40 dp chips get a 48 dp touch area; see `lib/widgets/touch_target.dart`). Every icon-only button has a tooltip or semantic label.
- Every action is a real button or a full-width row, with at least a 40 dp tap target (the floor; build for the 48 above). No small text links for actions in footers or dialogs.
- Write widget tests for anything with logic (filtering, sorting, similar-tag check, replace dialogs) and unit tests for the models and operations.
- Write a widget test for each screen as it is built, not in a later pass.
