import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/security/command_policy.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/domain/services/execution_gate.dart';

void main() {
  group('execution policy', () {
    test('a missing name is the standard; an unknown one is the strictest', () {
      expect(ExecutionPolicy.parse(null), ExecutionPolicy.approval);
      expect(ExecutionPolicy.standard, ExecutionPolicy.approval);
      for (final p in ExecutionPolicy.values) {
        expect(ExecutionPolicy.parse(p.name), p);
      }
      expect(ExecutionPolicy.parse('everything'), ExecutionPolicy.off);
      expect(ExecutionPolicy.parse(''), ExecutionPolicy.off);
    });

    test('strictness is ordered approval < read-only < off', () {
      const a = ExecutionPolicy.approval, r = ExecutionPolicy.readOnly, o = ExecutionPolicy.off;
      expect([o.isStricterThan(r), r.isStricterThan(a), o.isStricterThan(a)], [true, true, true]);
      expect([a.isStricterThan(r), r.isStricterThan(o), a.isStricterThan(o)], [false, false, false]);
      for (final p in ExecutionPolicy.values) {
        expect(p.isStricterThan(p), isFalse);
      }
    });

    test('connections keep their policy through JSON; old and odd files read safely', () {
      final at = DateTime(2026);
      final p = ConnectionProfile(id: 'a', name: 'a', host: 'h', username: 'u', createdAt: at, updatedAt: at);
      expect(p.executionPolicy, ExecutionPolicy.approval);
      final strict = p.copyWith(executionPolicy: ExecutionPolicy.readOnly);
      expect(strict.toJson()['executionPolicy'], 'readOnly');
      expect(ConnectionProfile.fromJson(strict.toJson()).executionPolicy, ExecutionPolicy.readOnly);
      expect(strict.copyWith(host: 'other').executionPolicy, ExecutionPolicy.readOnly);

      final old = p.toJson()..remove('executionPolicy');
      expect(ConnectionProfile.fromJson(old).executionPolicy, ExecutionPolicy.approval);
      expect(ConnectionProfile.fromJson({...old, 'executionPolicy': 'nope'}).executionPolicy, ExecutionPolicy.off);
      expect(ConnectionProfile.fromJson({...old, 'executionPolicy': 3}).executionPolicy, ExecutionPolicy.off);
    });
  });

  group('execution gate', () {
    ExecutionDecision decide(ExecutionPolicy policy, String command, {bool approved = false}) =>
        ExecutionGate.decide(policy: policy, command: command, server: 'web-1', approved: approved);

    test('"off" refuses everything, approved or not, and says where to change it', () {
      for (final command in ['uptime', 'systemctl restart nginx', 'rm -rf /']) {
        for (final approved in [false, true]) {
          final d = decide(ExecutionPolicy.off, command, approved: approved);
          expect(d, isA<ExecutionRefused>(), reason: command);
          expect((d as ExecutionRefused).reason, contains('Commands from the app are off for web-1'));
          expect(d.reason, contains('"Commands from the app"'));
        }
      }
    });

    test('"read-only" runs only read-only commands, and approval does not change that', () {
      expect(decide(ExecutionPolicy.readOnly, 'uptime'), isA<ExecutionAllowed>());
      expect(decide(ExecutionPolicy.readOnly, 'df -h / | tail -n 1'), isA<ExecutionAllowed>());

      final restart = decide(ExecutionPolicy.readOnly, 'systemctl restart nginx', approved: true);
      expect(restart, isA<ExecutionRefused>());
      expect(restart.assessment.risk, CommandRisk.modifying);
      expect((restart as ExecutionRefused).reason, startsWith('web-1 allows only read-only commands from the app'));
      expect(restart.reason, contains('may change the system'));

      final wipe = decide(ExecutionPolicy.readOnly, 'rm -rf /', approved: true);
      expect(wipe, isA<ExecutionRefused>());
      expect((wipe as ExecutionRefused).reason, contains('looks destructive: '));
      expect(wipe.assessment.isDestructive, isTrue);
    });

    test('"ask before changes" runs read-only commands and asks for the rest', () {
      expect(decide(ExecutionPolicy.approval, 'uptime'), isA<ExecutionAllowed>());
      for (final command in ['systemctl restart nginx', 'rm -rf /srv/old', 'echo hi > /etc/motd']) {
        final d = decide(ExecutionPolicy.approval, command);
        expect(d, isA<ExecutionNeedsApproval>(), reason: command);
        expect(d.assessment.isReadOnly, isFalse, reason: command);
        expect(decide(ExecutionPolicy.approval, command, approved: true), isA<ExecutionAllowed>(), reason: command);
      }
    });

    test('the assessment comes with every decision', () {
      for (final p in ExecutionPolicy.values) {
        expect(decide(p, 'cat /etc/shadow').assessment.readsSecrets, isTrue, reason: p.name);
        expect(decide(p, 'uptime').assessment.risk, CommandRisk.readOnly, reason: p.name);
      }
    });
  });
}
