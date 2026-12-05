import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/library_codec.dart';
import 'package:library_app/data/library_providers.dart';
import 'package:library_app/data/models/app_settings.dart';
import 'package:library_app/data/models/entry.dart';
import 'package:library_app/data/models/entry_status.dart';
import 'package:library_app/data/models/library.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/data/operations/operations.dart';
import 'package:library_app/data/repository/fixture_library_repository.dart';
import 'package:library_app/data/storage/json_file.dart';
import 'package:library_app/data/upcoming/just_released.dart';
import 'package:library_app/features/upcoming/just_released_state.dart';

Entry _game(String id, String released) => Entry(
  id: id,
  type: MediaType.games,
  title: id.split('/').last,
  released: Released.parse(released),
  status: EntryStatus.want,
  added: DateTime(2026, 1, 1),
);

void main() {
  final today = DateTime(2026, 12, 5);
  late Directory dir;
  setUp(() {
    justReleasedClock = () => today;
    dir = Directory.systemTemp.createTempSync('libri-keeper-');
  });
  tearDown(() {
    justReleasedClock = DateTime.now;
    dir.deleteSync(recursive: true);
  });

  final library = Library(
    entries: [
      _game('games/out', '2026-12-04'),
      _game('games/month', '2026-12'),
    ],
  );

  Future<(ProviderContainer, FixtureLibraryRepository)> start({
    AppSettings? settings,
  }) async {
    final repository = FixtureLibraryRepository(
      loadJson: () async => encodeLibrary(library),
      settings: settings ?? AppSettings(lastOpened: DateTime(2026, 12, 1)),
    );
    final container = ProviderContainer(
      overrides: [
        libraryRepositoryProvider.overrideWithValue(repository),
        appDataDirectoryProvider.overrideWithValue(dir),
      ],
    );
    addTearDown(container.dispose);
    container.listen(libraryProvider, (_, _) {});
    await container.read(libraryProvider.future);
    return (container, repository);
  }

  List<String> waiting(FixtureLibraryRepository repository) => [
    for (final i in repository.currentSettings.justReleased) i.key,
  ];

  test(
    'an open lists what came out since the last one and moves the day',
    () async {
      final (container, repository) = await start();
      await container.read(justReleasedKeeperProvider).opened();
      expect(waiting(repository), ['games/out']);
      expect(repository.currentSettings.lastOpened, today);
      // A second open the same day changes nothing.
      final before = repository.currentSettings;
      await container.read(justReleasedKeeperProvider).opened();
      expect(repository.currentSettings, before);
    },
  );

  test('starting a title, anywhere, takes it off the list', () async {
    final (container, repository) = await start();
    final keeper = container.read(justReleasedKeeperProvider);
    await keeper.opened();
    final started = const SetStatus(
      'games/out',
      EntryStatus.inProgress,
    ).apply(library);
    await keeper.libraryChanged(library, started);
    expect(waiting(repository), isEmpty);
  });

  test('a date a check found late is listed from today', () async {
    final (container, repository) = await start(
      settings: AppSettings(lastOpened: today),
    );
    final after = SetReleased(
      'games/month',
      Released.parse('2026-12-02'),
    ).apply(library);
    await container.read(justReleasedKeeperProvider).found(library, after);
    expect(waiting(repository), ['games/month']);
    expect(repository.currentSettings.justReleased.single.shown, today);
  });

  test(
    'what the background job kept is saved on the next open, once',
    () async {
      final (container, repository) = await start(
        settings: AppSettings(lastOpened: today),
      );
      final file = JsonFile(File('${dir.path}/$backgroundFoundName'));
      final date = SetReleased('games/month', Released.parse('2026-12-03'));
      await file.write({
        'operations': [
          encodeOperation(date),
          encodeOperation(
            AddJustReleased(
              today,
              lateFound(
                library,
                date.apply(library),
                AppSettings.defaults,
                today: today,
              ),
            ),
          ),
          {'op': 'from a newer build'},
        ],
      });
      await container.read(justReleasedKeeperProvider).opened();
      final saved = await repository.load();
      expect(
        saved.entryById('games/month')!.released,
        Released.parse('2026-12-03'),
      );
      expect(waiting(repository), ['games/month']);
      expect((await file.read())!['operations'], isEmpty);
    },
  );
}
