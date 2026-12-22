import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/features/library_data/link_check_runner.dart';

void main() {
  testWidgets('checks one title at a time, after a while and only when idle', (
    tester,
  ) async {
    var checks = 0;
    var free = true;
    var now = DateTime(2026, 12, 22);
    final runner = LinkCheckRunner(
      check: () async => checks++,
      isFree: () => free,
      now: () => now,
    )..start();
    addTearDown(runner.dispose);
    Future<void> pass(Duration time) async {
      now = now.add(time);
      await tester.pump(time);
    }

    await tester.pumpWidget(
      const Listener(
        behavior: HitTestBehavior.opaque,
        child: SizedBox.expand(),
      ),
    );
    await pass(LinkCheckRunner.delay - const Duration(seconds: 1));
    expect(checks, 0);
    await pass(const Duration(seconds: 1));
    expect(checks, 1);
    await pass(LinkCheckRunner.every);
    expect(checks, 2);
    // Touched just before.
    await pass(LinkCheckRunner.every - const Duration(seconds: 5));
    await tester.tapAt(const Offset(10, 10), kind: PointerDeviceKind.touch);
    await pass(const Duration(seconds: 5));
    expect(checks, 2);
    // A screen over the home, or the app in the background.
    free = false;
    await pass(LinkCheckRunner.every);
    expect(checks, 2);
    free = true;
    runner.inFront = false;
    await pass(LinkCheckRunner.every);
    expect(checks, 2);
    runner
      ..inFront = true
      ..dispose();
  });
}
