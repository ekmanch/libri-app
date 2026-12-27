import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'helpers/shared_fixtures.dart';

/// The rules both apps follow are tested on the same files in both. Without
/// the desktop app's repo beside this one nothing is compared, and the run
/// says so.
void main() {
  final skip = desktopRepo.existsSync()
      ? null
      : 'NOT COMPARED with the desktop app\'s copy: there is no '
            '${desktopRepo.absolute.uri.normalizePath().toFilePath()} on this '
            'computer';

  for (final MapEntry(key: here, value: there) in sharedFixtures.entries) {
    test('$here is the desktop app\'s copy, byte for byte', () {
      final desktop = File('${desktopRepo.path}/$there');
      expect(desktop.existsSync(), isTrue, reason: '${desktop.path} is gone');
      expect(
        File(here).readAsBytesSync(),
        desktop.readAsBytesSync(),
        reason: '$here and ${desktop.path} differ: change both',
      );
    }, skip: skip);
  }
}
