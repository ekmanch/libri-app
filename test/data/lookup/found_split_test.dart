import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/images/artwork_resolver.dart';
import 'package:library_app/data/lookup/found_split.dart';
import 'package:library_app/data/lookup/lookup_service.dart';
import 'package:library_app/data/lookup/season_split_service.dart';
import 'package:library_app/data/lookup/season_split_store.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_kind.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/models/season.dart';
import 'package:library_app/data/models/season_span.dart';
import 'package:library_app/data/models/season_split.dart';
import 'package:library_app/data/storage/json_file.dart';
import 'package:library_app/dev/fake_lookup.dart';

/// The split a show's seasons are in, found from their shape, is saved
/// once it is known (decided 2026-12-05 for both apps; DESIGN.md 10c).
void main() {
  final now = DateTime(2026, 12, 5, 12);
  setUp(() => seasonClock = () => now);
  tearDown(() => seasonClock = DateTime.now);

  // Frieren as AniList splits it, and as its TMDB show does.
  const chain = SeasonSplit(
    ids: [SeasonSplit.anilistId],
    seasons: [
      SeasonSpan(season: 1, episodes: 28, released: Released(2023, 9, 29)),
      SeasonSpan(season: 2, episodes: 10, released: Released(2026, 1, 16)),
    ],
  );
  const tmdb = SeasonSplit(
    ids: [SeasonSplit.tmdbSeasonsId],
    seasons: [
      SeasonSpan(season: 1, episodes: 38, released: Released(2023, 9, 29)),
    ],
  );

  Entry frieren({int seasons = 2, String? from, bool byHand = false}) => Entry(
    id: 'anime/frieren-2023',
    type: MediaType.anime,
    title: 'Frieren',
    status: EntryStatus.done,
    added: DateTime(2026, 1, 1),
    source: 'anilist:154587',
    kind: EntryKind.series,
    seasonsFrom: from,
    seasons: [
      for (final s in chain.toSeasons().take(seasons))
        s.copyWith(status: EntryStatus.done, manual: byHand ? true : null),
    ],
  );

  ({FindSplit find, MemoryFoundSplitStore found, FakeLookupSource fake}) build({
    Map<String, String> found = const {},
    bool kept = true,
  }) {
    final fake = FakeLookupSource();
    final lookups = LookupService([fake]);
    final splits = MemorySeasonSplitStore();
    if (kept) {
      splits.write(SeasonSplitService.keyFor('anilist:154587', null), const [
        chain,
        tmdb,
      ], now);
    }
    final store = MemoryFoundSplitStore(found);
    return (
      find: findSplitIn(
        store,
        SeasonSplitService(
          lookups: lookups,
          store: splits,
          resolver: ArtworkResolver(lookups: lookups),
        ),
      ),
      found: store,
      fake: fake,
    );
  }

  test('the split the check recorded is the one found', () async {
    final b = build(found: {'anime/frieren-2023': 'tmdb:group:arcs'});
    expect(await b.find(frieren()), 'tmdb:group:arcs');
    expect(b.fake.calls, isEmpty);
  });

  test('else the one the seasons fit among the splits kept for the entry, '
      'with no lookup asked', () async {
    final b = build();
    expect(await b.find(frieren()), SeasonSplit.anilistId);
    expect(await b.find(frieren(seasons: 1)), SeasonSplit.tmdbSeasonsId);
    expect(b.fake.calls, isEmpty);
    // Nothing recorded and nothing kept: not known yet.
    final nothing = build(kept: false);
    expect(await nothing.find(frieren()), isNull);
    expect(nothing.fake.calls, isEmpty);
  });

  test('nothing is found for seasons all set by hand, for an entry that '
      'names its split, or for one without seasons', () async {
    final b = build(found: {'anime/frieren-2023': SeasonSplit.anilistId});
    expect(await b.find(frieren(byHand: true)), isNull);
    expect(await b.find(frieren(from: 'tmdb:group:arcs')), isNull);
    expect(await b.find(frieren(seasons: 0)), isNull);
    expect(frieren().lacksSplit, isTrue);
    expect(frieren(byHand: true).lacksSplit, isFalse);
  });

  test('only a change to an entry that names no split has one to write', () {
    final old = frieren();
    final named = frieren(from: SeasonSplit.anilistId)
        .copyWith(id: 'anime/named');
    final before = Library(entries: [old, named]);
    expect(changedWithoutSplit(before, before), isEmpty);
    final rated = Library(
      entries: [old.copyWith(rating: 9), named.copyWith(rating: 9)],
    );
    expect(changedWithoutSplit(before, rated).map((e) => e.id), [old.id]);
    // An entry the change added carries its split from the form.
    expect(changedWithoutSplit(const Library(), before), isEmpty);
  });

  test('the file store keeps the splits by entry id, sorted', () async {
    final dir = Directory.systemTemp.createTempSync('libri-found-splits-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/found_splits.json');
    expect(await FileFoundSplitStore(JsonFile(file)).read(), isEmpty);
    await FileFoundSplitStore(JsonFile(file)).write({
      'shows/wednesday-2022': 'tmdb:seasons',
      'anime/frieren-2023': 'anilist',
    });
    expect(
      file.readAsStringSync(),
      '{\n'
      '  "splits": {\n'
      '    "anime/frieren-2023": "anilist",\n'
      '    "shows/wednesday-2022": "tmdb:seasons"\n'
      '  }\n'
      '}\n',
    );
    expect(await FileFoundSplitStore(JsonFile(file)).read(), {
      'anime/frieren-2023': 'anilist',
      'shows/wednesday-2022': 'tmdb:seasons',
    });
  });
}
