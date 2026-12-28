import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/repository/local_cache.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('libri-cache-'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a change after the cache is closed is dropped, and a deleted file '
      'stays away', () async {
    final file = File('${dir.path}/value.txt');
    final cache = LocalCache<String>(
      file,
      seed: () async => 'seed',
      encode: (value) => value,
      decode: (text) => text,
    );
    await cache.update((_) => 'changed');
    expect(file.readAsStringSync(), 'changed');
    await cache.delete();
    cache.dispose();
    expect(await cache.update((_) => 'late'), 'changed');
    expect(await cache.replace('late'), 'changed');
    await cache.flush();
    expect(file.existsSync(), isFalse);
  });
}
