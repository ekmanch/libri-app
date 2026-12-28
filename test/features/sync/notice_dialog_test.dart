import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/sync/notice.dart';
import 'package:library_app/data/sync/replay.dart';
import 'package:library_app/features/sync/notice_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('a notice lists what was not saved and closes with OK', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showNotice(
            context,
            Notice.lost(const [
              LostChange('Add Weapons', LostWhy.there),
              LostChange('Rate The Mummy 9 of 10', LostWhy.gone),
            ]),
          ),
          child: const Text('Show'),
        ),
      ),
    );
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('2 changes were not saved'), findsOneWidget);
    expect(find.text('Add Weapons'), findsOneWidget);
    expect(
      find.text('What it changes is no longer in the library.'),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(NoticeDialog), findsNothing);
  });
}
