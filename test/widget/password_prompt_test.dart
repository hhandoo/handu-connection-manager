import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ui/dialog_ssh_interaction.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> prompt(WidgetTester tester, PromptTarget target, String expected) async {
    final env = await pumpApp(tester);
    final answer = DialogSshInteraction(rootNavigatorKey).requestPassword(target, retry: true);
    await settle(tester);
    expect(find.text(expected), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(await answer, isNull);
    await finish(tester, env);
  }

  testWidgets('saving a password that other servers share says so', (tester) async {
    await prompt(
      tester,
      const PromptTarget(host: 'a.example', port: 22, username: 'me', label: 'server A', savedPassword: 'ops'),
      'Update the saved password "ops" for every server that uses it',
    );
  });

  testWidgets('a password not saved before is saved in the keychain', (tester) async {
    await prompt(
      tester,
      const PromptTarget(host: 'a.example', port: 22, username: 'me', label: 'server A'),
      'Save in the system credential store',
    );
  });
}
