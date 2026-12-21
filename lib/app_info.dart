import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The app's name, shown on the splash (First run › Splash), the welcome screen
/// (First run › Welcome) and in the About row of Settings.
const appName = 'Libri';

/// The copyright line under the version on About (Settings › About) and, as
/// the legalese, on the licenses page (Settings › Licenses).
const appCopyright = '© 2026 Christian Ekman. All rights reserved.';

/// The version from the build (`version:` in pubspec.yaml), for About.
final appVersionProvider = FutureProvider<String>(
  (ref) async => (await PackageInfo.fromPlatform()).version,
);

/// The build number from the build (after the "+" in `version:`), for About.
final appBuildNumberProvider = FutureProvider<String>(
  (ref) async => (await PackageInfo.fromPlatform()).buildNumber,
);
