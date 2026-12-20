import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/configuration/app_identity.dart';

void main() {
  test('the SSH ident names the app without a version, in the characters SSH allows', () {
    // RFC 4253 §4.2: printable US-ASCII, no spaces or minus signs.
    expect(AppIdentity.sshIdent, matches(RegExp(r'^[!-,.-~]+$')));
    expect(AppIdentity.sshIdent, isNot(contains(RegExp(r'\d'))));
    expect(AppIdentity.sshIdent, 'handuLINK');
  });

  test('the licence link points at the repository', () {
    expect(AppIdentity.licenseUrl, '${AppIdentity.repositoryUrl}/blob/main/LICENSE');
  });
}
