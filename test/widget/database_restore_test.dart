import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/app_harness.dart';
import '../support/saving_file_picker.dart';

void main() {
  testWidgets('restoring a database backup says what it brings and to restore only your own', (tester) async {
    final picker = SavingFilePicker.install(tester);
    final backup = p.join(picker.folder, 'backup.sqlite');
    final env = await pumpApp(tester, location: '/settings?section=data', before: (env) => env.db.backupTo(backup));
    picker.picks = [backup];
    await tester.tap(find.text('Restore…'));
    await settle(tester);
    expect(find.text('Restore this backup?'), findsOneWidget);
    for (final told in [
      'Restore only a backup you made',
      'its settings',
      'the host keys it trusts',
      'forwarding rules set to start automatically',
      'reopen its last workspace',
    ]) {
      expect(find.textContaining(told), findsOneWidget, reason: told);
    }
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.text('Restore this backup?'), findsNothing);
    await finish(tester, env);
  });
}
