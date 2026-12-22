import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/lookup/lookup_providers.dart';
import 'package:library_app/data/lookup/season_parts.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/online_matches.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/models/season_split.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/data/repository/local_library_repository.dart';
import 'package:library_app/dev/fake_lookup.dart';
import 'package:library_app/dev/fake_lookup_overrides.dart';
import 'package:library_app/features/upcoming/upcoming_checks.dart';

import '../../helpers/pump_app.dart';

/// An edit that moves a show into another split has the checks ask that
/// show again at once (DESIGN.md 10c "After a re-split"): the repository
/// tells of the edit, as `main` wires it, and the season check runs for
/// the show alone, though everything was asked today.
void main() {
  const frierenId = 'anime/frieren-beyond-journeys-end-2023';
  const source = 'anilist:154587';
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('libri-checks-'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  test('a show whose split an edit changed is asked again the same day, it '
      'alone, and its parts are read again', () async {
    final fake = FakeLookupSource(
      partsBySource: {
        source: const [(season: 2, part: 2, released: Released(2027, 1, 10))],
      },
    );
    final parts = MemoryComingPartsStore();
    final repository = LocalLibraryRepository(
      File('${dir.path}/library.json'),
      // The fixture's Frieren, linked to AniList and in its split.
      seed: () async {
        final fixture = loadFixture();
        return encodeLibrary(
          fixture.copyWith(
            entries: [
              for (final e in fixture.entries)
                e.id == frierenId
                    ? e.copyWith(
                        source: source,
                        kind: EntryKind.series,
                        seasonsFrom: SeasonSplit.anilistId,
                      )
                    : e,
            ],
          ),
        );
      },
    );
    final container = ProviderContainer(
      overrides: [
        libraryRepositoryProvider.overrideWithValue(repository),
        ...fakeLookupOverrides(
          source: fake,
          comingParts: parts,
          cacheDirectory: dir,
        ),
        splitChangedProvider.overrideWith(askAgainAfterSplitChange),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(repository.dispose);
    // What `main`'s repository does through `splitChangedProvider`.
    repository.onSplitChanged = (id) =>
        container.read(splitChangedProvider)?.call(id);
    final keep = container.listen(libraryProvider, (_, _) {});
    addTearDown(keep.close);
    final library = await container.read(libraryProvider.future);
    final frieren = library.entryById(frierenId)!;
    expect(frieren.source, source);

    // The day's run: everything asked, the part recorded.
    final checks = container.read(upcomingChecksProvider);
    expect((await checks.run())!.complete, isTrue);
    expect(fake.calls, contains('seasons:$source'));
    expect((await parts.read()).single.key, '$frierenId#2.2');
    fake.calls.clear();

    // An edit that leaves the split alone asks nothing.
    await repository.apply(UpdateEntry(frieren.copyWith(title: 'Frieren')));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(fake.calls.where((c) => c.startsWith('seasons:')), isEmpty);

    // Moved to TMDB's list: asked at once, and a part numbered in
    // AniList's seasons goes.
    final edited = (await repository.load()).entryById(frierenId)!;
    await repository.apply(
      UpdateEntry(edited.copyWith(seasonsFrom: 'tmdb:seasons')),
    );
    await until(() => fake.calls.any((c) => c.startsWith('split:')));
    await until(() => !container.read(upcomingSchedulerProvider).isRunning);
    expect(fake.calls.where((c) => c.startsWith('seasons:')), [
      'seasons:$source',
    ]);
    expect(
      (await parts.read()).where((p) => !p.isUnplaced),
      isEmpty,
      reason: 'no part numbered in the old split is left',
    );
    // Asked once: nothing is left to ask again.
    fake.calls.clear();
    await checks.run();
    expect(fake.calls, isEmpty);
  });

  for (final waits in [false, true]) {
    test(
      waits
          ? 'a show relinked to another split keeps its seasons until the '
                'split was looked at'
          : 'a new season is added to a show',
      () async {
        const severance = 'shows/severance-2022';
        const link = 'tmdb:tv:2';
        const seasons = [
          Season(season: 1, released: Released(2022)),
          Season(season: 2, released: Released(2025)),
          Season(season: 3, released: Released(2026, 2)),
        ];
        final repository = FixtureLibraryRepository(
          loadJson: () async => encodeLibrary(
            Library(
              entries: [
                Entry(
                  id: severance,
                  type: MediaType.shows,
                  title: 'Severance',
                  status: EntryStatus.done,
                  added: DateTime(2026, 5),
                  source: link,
                  seasons: seasons.sublist(0, 2),
                ),
              ],
            ),
          ),
          matches: OnlineMatches.none.relink(
            severance,
            Relinked(
              from: 'tmdb:tv:1',
              to: link,
              reason: RelinkReason.merged,
              date: DateTime(2026, 12, 18),
              split: waits,
            ),
          ),
        );
        final container = ProviderContainer(
          overrides: [
            libraryRepositoryProvider.overrideWithValue(repository),
            ...fakeLookupOverrides(
              source: FakeLookupSource(seasonsBySource: {link: seasons}),
              cacheDirectory: dir,
            ),
          ],
        );
        addTearDown(container.dispose);
        final keep = container.listen(libraryProvider, (_, _) {});
        addTearDown(keep.close);
        await container.read(libraryProvider.future);
        await container.read(upcomingChecksProvider).run();
        final show = repository.current!.entryById(severance)!;
        expect(show.seasons, hasLength(waits ? 2 : 3));
      },
    );
  }
}
