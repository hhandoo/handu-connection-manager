import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/features/ssh/session_setup_notice.dart';
import 'package:path/path.dart' as p;

void main() {
  String refused(String what) => 'SSHClient._setUpSession: the server refused to $what, continuing';

  test("dartssh2's refusal messages become notices", () {
    expect(
      SessionSetupNotice.parse(refused('set environment variable: HANDU_TOKEN')),
      const SessionSetupNotice(SessionNoticeKind.environment, subject: 'HANDU_TOKEN'),
    );
    expect(SessionSetupNotice.parse(refused('request agent forwarding'))?.kind, SessionNoticeKind.agentForwarding);
    expect(SessionSetupNotice.parse(refused('start pty'))?.kind, SessionNoticeKind.terminal);
    expect(SessionSetupNotice.parse(refused('request x11 forwarding'))?.kind, SessionNoticeKind.x11);
    expect(SessionSetupNotice.parse(refused('do something new'))?.kind, SessionNoticeKind.other);
  });

  test('changed wording still gives a generic notice, never a wrong one', () {
    expect(
      SessionSetupNotice.parse('SSHClient._setUpSession: request "env" was refused by the peer')?.kind,
      SessionNoticeKind.other,
    );
    expect(SessionSetupNotice.parse('session: the server refused agent forwarding')?.kind, SessionNoticeKind.other);
    expect(
      SessionSetupNotice.parse('Session setup refused')?.message,
      'Some session options were refused by the server.',
    );
  });

  test('a variable name that does not look like one is not shown', () {
    final n = SessionSetupNotice.parse(refused('set environment variable: \x1b[2Jevil'));
    expect(n?.kind, SessionNoticeKind.environment);
    expect(n?.subject, isNull);
    expect(n?.message, isNot(contains('\x1b')));
  });

  test('other debug output is ignored', () {
    for (final line in [
      'SSHClient._handleUserauthSuccess',
      'SSHChannel._handleDataMessage: len=32768',
      'SSHClient._handleUserauthFailure',
      '<- 127.0.0.1:22: SSH_Message_Channel_Failure(recipientChannel: 0)',
      'connection refused',
    ]) {
      expect(SessionSetupNotice.parse(line), isNull, reason: line);
    }
  });

  test('every notice reads as a sentence', () {
    for (final kind in SessionNoticeKind.values) {
      expect(SessionSetupNotice(kind).message, endsWith('.'));
    }
    expect(const SessionSetupNotice(SessionNoticeKind.environment, subject: 'LANG').message, contains('LANG'));
  });

  // A warning to update the patterns, not a pin: dartssh2 may change the
  // wording, and the generic notice covers that until the patterns follow.
  test('dartssh2 still words a refusal the way the parser expects', () {
    final config = File(p.join('.dart_tool', 'package_config.json'));
    if (!config.existsSync()) return markTestSkipped('no package_config.json');
    final packages = (jsonDecode(config.readAsStringSync()) as Map<String, Object?>)['packages']! as List<Object?>;
    final entry = packages.cast<Map<String, Object?>>().where((e) => e['name'] == 'dartssh2').firstOrNull;
    if (entry == null) return markTestSkipped('dartssh2 not found');
    final root = Uri.parse(entry['rootUri']! as String);
    final dir = root.isAbsolute ? root.toFilePath() : p.normalize(p.join('.dart_tool', root.toFilePath()));
    final source = File(p.join(dir, 'lib', 'src', 'ssh_client.dart'));
    if (!source.existsSync()) return markTestSkipped('dartssh2 source not found');
    final text = source.readAsStringSync();
    final expected = [
      "'SSHClient._setUpSession: the server refused to '",
      "'set environment variable: \${pair.key}'",
      "'request agent forwarding'",
    ];
    final missing = expected.where((s) => !text.contains(s)).toList();
    if (missing.isNotEmpty) {
      // ignore: avoid_print
      print('WARNING: dartssh2 words session refusals differently now; update SessionSetupNotice.parse: $missing');
      markTestSkipped('dartssh2 wording changed');
    }
  });
}
