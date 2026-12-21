import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// This app's package name (`name:` in pubspec.yaml), under which the build
/// bundles the project's own `LICENSE` with those of the packages.
const ownPackage = 'library_app';

/// Makes the licenses page (Settings › Licenses) list third-party packages
/// only. The build puts the project's own `LICENSE`, an all-rights-reserved
/// notice and no open-source license, in the bundled notices with every
/// package's, and Flutter registers them all; this registers
/// [thirdPartyLicenses] in their place. Called once at startup, before any
/// package adds licenses of its own.
void listThirdPartyLicensesOnly() {
  // The registry has no way to remove or replace a collector but this one.
  // ignore: invalid_use_of_visible_for_testing_member
  LicenseRegistry.reset();
  LicenseRegistry.addLicense(thirdPartyLicenses);
}

/// The bundled notices without this app's own, read as Flutter reads them
/// (`ServicesBinding`): the gzipped `NOTICES.Z` asset, decoded and parsed
/// off the main isolate.
Stream<LicenseEntry> thirdPartyLicenses() async* {
  final bytes = await rootBundle.load('NOTICES.Z');
  final entries = await compute(_decode, bytes.buffer.asUint8List());
  yield* Stream.fromIterable(entries);
}

List<LicenseEntry> _decode(Uint8List notices) =>
    parseThirdPartyLicenses(utf8.decode(gzip.decode(notices)));

/// The entries of a notices file: licenses separated by a line of 80
/// hyphens, each the names of its packages, a blank line, then its text,
/// which is kept as it is. [ownPackage] is taken out of the names, and a
/// license left with no package is dropped.
List<LicenseEntry> parseThirdPartyLicenses(String notices) {
  final separator = '\n${'-' * 80}\n';
  final entries = <LicenseEntry>[];
  for (final license in notices.split(separator)) {
    final split = license.indexOf('\n\n');
    if (split < 0) {
      entries.add(LicenseEntryWithLineBreaks(const [], license));
      continue;
    }
    final packages = license.substring(0, split).split('\n');
    final others = [
      for (final package in packages)
        if (package != ownPackage) package,
    ];
    if (others.isEmpty) continue;
    entries.add(
      LicenseEntryWithLineBreaks(others, license.substring(split + 2)),
    );
  }
  return entries;
}
