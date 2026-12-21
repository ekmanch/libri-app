import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/features/settings/third_party_licenses.dart';

void main() {
  final separator = '\n${'-' * 80}\n';

  test('the app\'s own notice is left out, the others are unchanged', () {
    final entries = parseThirdPartyLicenses(
      [
        'collection\n\nCopyright 2015, the Dart project authors.\n\nRedistribution…',
        '$ownPackage\n\nCopyright (c) 2026 Christian Ekman. All rights reserved.',
        'meta\npath\n\nBSD text',
      ].join(separator),
    );
    expect(entries.map((e) => e.packages.toList()), [
      ['collection'],
      ['meta', 'path'],
    ]);
    expect(entries.first.paragraphs.map((p) => p.text), [
      'Copyright 2015, the Dart project authors.',
      'Redistribution…',
    ]);
  });

  test('a license the app shares with a package keeps the package', () {
    final entries = parseThirdPartyLicenses(
      '$ownPackage\nother\n\nShared text',
    );
    expect(entries.single.packages, ['other']);
  });

  test(
    'the registry serves the bundled notices without the app\'s own',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      // The test binding registers no licenses, so the bundle is the check:
      // the test build's notices name this app, and the registry does not.
      final bundled = utf8.decode(
        gzip.decode((await rootBundle.load('NOTICES.Z')).buffer.asUint8List()),
      );
      expect(bundled, contains('\n$ownPackage\n\n'));
      listThirdPartyLicensesOnly();
      final after = await LicenseRegistry.licenses.toList();
      expect(after, isNotEmpty);
      expect(after.expand((e) => e.packages), isNot(contains(ownPackage)));
      expect(after.expand((e) => e.packages), contains('flutter'));
    },
  );
}
