import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/app_select.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/ssh_certs.dart';
import '../support/test_env.dart';

/// SSH keys page: certificates attached to keys, and security keys.
void main() {
  setUpAll(loadAppFonts);
  final skip = CertFixtures.available ? null : 'needs ssh-keygen';
  late CertFixtures certs;
  late String pem;
  late String valid;
  late String expired;
  late String otherKeys;

  setUpAll(() async {
    if (skip != null) return;
    certs = await CertFixtures.create();
    await certs.key('ca');
    pem = await certs.key('user');
    await certs.key('other');
    otherKeys = await certs.sign('other', ca: 'ca', principals: ['deploy']);
    expired = await certs.sign('user', ca: 'ca', principals: ['deploy'], validity: '20200101:20200102', serial: 9);
    valid = await certs.sign('user', ca: 'ca', principals: ['deploy', 'ops'], serial: 10);
  });
  tearDownAll(() async {
    if (skip == null) await certs.dispose();
  });

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux), skip: skip != null);

  Finder inDialog(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);
  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is LabeledField && w.label == label),
    matching: find.byType(TextField),
  );

  /// Real file reads, each step awaited in turn, finish only as real time
  /// passes.
  Future<void> letFilesLoad(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await settle(tester);
  }

  testApp('a certificate is attached, its details shown, and another key\'s refused', (tester) async {
    late SshKeyMetadata key;
    final env = await pumpApp(
      tester,
      location: '/keys',
      before: (env) async => key = await env.vault.importKey(label: 'deploy key', privatePem: pem),
    );
    await tester.tap(find.byWidgetPredicate((w) => w is IconAction && w.tooltip == 'Attach a certificate…'));
    await settle(tester);
    await tester.enterText(inDialog(field('Certificate')), otherKeys);
    await settle(tester);
    expect(find.textContaining('This certificate is for another key'), findsOneWidget);

    await tester.enterText(inDialog(field('Certificate')), valid);
    await settle(tester);
    expect(find.text('deploy, ops'), findsOneWidget);
    expect(find.text('Valid, never expires'), findsOneWidget);
    await tester.tap(inDialog(find.text('Save')));
    await settle(tester);
    final saved = (await tester.runAsync(() => env.keys.getById(key.id)))!;
    expect(saved.certificate, valid.trim());
    await letFilesLoad(tester);
    expect(find.textContaining('Certificate: Valid, never expires'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('an expired certificate shows red, from a file read again', (tester) async {
    final file = certs.path('user-expired-cert.pub');
    await tester.runAsync(() => certs.writeFile('user-expired-cert.pub', expired));
    final env = await pumpApp(
      tester,
      location: '/keys',
      before: (env) async {
        final key = await env.vault.importKey(label: 'deploy key', privatePem: pem);
        await env.vault.setCertificate(key, certificatePath: file);
      },
    );
    await letFilesLoad(tester);
    expect(find.textContaining('Certificate: Expired'), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is IconAction && w.tooltip == 'Certificate…'));
    await settle(tester);
    final dynamic source = tester.widget(
      find.descendant(of: find.byType(AppDialog), matching: find.byWidgetPredicate((w) => w is AppSelect)).first,
    );
    expect((source.label as Function)(source.value), contains('A file'));
    await letFilesLoad(tester);
    expect(find.textContaining('Expired'), findsWidgets);
    // A relative path is refused.
    await tester.enterText(inDialog(field('Certificate file')), 'relative/cert.pub');
    await tester.tap(inDialog(find.text('Save')));
    await settle(tester);
    expect(find.textContaining('Enter the full path'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('a security key is imported as a public-only reference', (tester) async {
    final env = await pumpApp(tester, location: '/keys');
    await tester.tap(find.text('Import'));
    await settle(tester);
    await tester.enterText(
      inDialog(field('Private key')),
      'sk-ssh-ed25519@openssh.com ${base64.encode(_skBlob())} me@yubikey',
    );
    await settle(tester);
    expect(find.text('security key'), findsWidgets);
    expect(find.text('Passphrase'), findsNothing);
    await tester.tap(inDialog(find.text('Import')));
    await settle(tester);
    final key = (await tester.runAsync(env.keys.getAll))!.single;
    expect(key.source, SshKeySource.securityKey);
    expect(key.label, 'me@yubikey');
    expect(env.secrets.debugValues, isEmpty, reason: 'nothing private is kept');
    expect(find.textContaining('A FIDO2 security key'), findsOneWidget);
    await finish(tester, env);
  });
}

Uint8List _skBlob() {
  Uint8List str(List<int> v) =>
      Uint8List.fromList([...(ByteData(4)..setUint32(0, v.length)).buffer.asUint8List(), ...v]);
  return Uint8List.fromList([
    ...str(utf8.encode('sk-ssh-ed25519@openssh.com')),
    ...str(List.filled(32, 4)),
    ...str(utf8.encode('ssh:')),
  ]);
}
