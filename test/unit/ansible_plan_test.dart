@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ansible/ansible_plan.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

void main() {
  final at = DateTime(2026);
  ConnectionProfile conn(
    String id,
    String name, {
    ExecutionPolicy policy = ExecutionPolicy.approval,
    EnvironmentTag env = EnvironmentTag.none,
  }) => ConnectionProfile(
    id: id,
    name: name,
    host: 'h',
    username: 'u',
    executionPolicy: policy,
    environment: env,
    createdAt: at,
    updatedAt: at,
  );
  SshTarget target(
    String host, {
    AuthMethod auth = AuthMethod.publicKey,
    String? keyId = 'k1',
    List<SshTarget> jumps = const [],
    NetworkProxy? proxy,
    String user = 'deploy',
    int port = 22,
    String? fingerprint,
  }) => SshTarget(
    label: host,
    host: host,
    port: port,
    username: user,
    authMethod: auth,
    keyId: keyId,
    jumpChain: jumps,
    proxy: proxy,
    agentKeyFingerprint: fingerprint,
  );
  final keys = {
    'k1': SshKeyMetadata(
      id: 'k1',
      label: 'deploy key',
      algorithm: 'ssh-ed25519',
      publicKey: 'ssh-ed25519 AAAA',
      fingerprint: 'SHA256:abc',
      encrypted: false,
      privateKeyRef: 'secret-ref-should-not-leak',
      createdAt: at,
      updatedAt: at,
    ),
  };
  final proxy = NetworkProxy(id: 'p', name: 'tor', host: '127.0.0.1', port: 9050, createdAt: at, updatedAt: at);

  AnsiblePlan plan(List<AnsibleCandidate> c, {bool checkMode = true}) =>
      AnsiblePlanner.plan(c, checkMode: checkMode, keys: keys);

  group('who takes part', () {
    test('key and agent logins are in; the rest is left out with the reason', () {
      final result = plan([
        AnsibleCandidate(conn('1', 'Web 1'), target: target('10.0.0.1')),
        AnsibleCandidate(
          conn('2', 'agent'),
          target: target('10.0.0.2', auth: AuthMethod.agent, fingerprint: 'SHA256:x'),
        ),
        AnsibleCandidate(conn('3', 'tor'), target: target('10.0.0.3', proxy: proxy)),
        AnsibleCandidate(conn('4', 'pw'), target: target('10.0.0.4', auth: AuthMethod.password)),
        AnsibleCandidate(conn('5', 'kbd'), target: target('10.0.0.5', auth: AuthMethod.keyboardInteractive)),
        AnsibleCandidate(conn('6', 'nokey'), target: target('10.0.0.6', keyId: 'gone')),
        AnsibleCandidate(conn('7', 'off', policy: ExecutionPolicy.off), target: target('10.0.0.7')),
        AnsibleCandidate(conn('8', 'broken'), error: 'The jump host no longer exists.'),
        AnsibleCandidate(
          conn('9', 'jump-pw'),
          target: target('10.0.0.9', jumps: [target('bastion', auth: AuthMethod.password)]),
        ),
        AnsibleCandidate(
          conn('10', 'jump-proxy'),
          target: target('10.0.0.10', jumps: [target('b', proxy: proxy)]),
        ),
        AnsibleCandidate(conn('11', 'odd'), target: target('-oProxyCommand=x')),
        AnsibleCandidate(conn('12', 'odd user'), target: target('10.0.0.12', user: 'a b')),
      ]);
      expect(result.hosts.map((h) => h.profile.id), ['1', '2']);
      final why = {for (final e in result.excluded) e.profile.id: e.reason};
      expect(why['3'], contains('through a proxy'));
      expect(why['4'], contains('password'));
      expect(why['5'], contains('password'));
      expect(why['6'], contains('no saved SSH key'));
      expect(why['7'], contains('Off'));
      expect(why['8'], 'The jump host no longer exists.');
      expect(why['9'], contains('jump host bastion signs in with a password'));
      expect(why['10'], contains('proxy'));
      expect(why['11'], contains('address'));
      expect(why['12'], contains('user name'));
    });

    test('read-only servers take part in check mode only', () {
      final c = [AnsibleCandidate(conn('1', 'ro', policy: ExecutionPolicy.readOnly), target: target('h'))];
      expect(plan(c).hosts, hasLength(1));
      final real = plan(c, checkMode: false);
      expect(real.hosts, isEmpty);
      expect(real.excluded.single.reason, contains('check mode only'));
    });

    test('names become unique, safe aliases', () {
      final result = plan([
        AnsibleCandidate(conn('1', 'Web 1'), target: target('a')),
        AnsibleCandidate(conn('2', 'web-1'), target: target('b')),
        AnsibleCandidate(conn('3', r'$(rm -rf /); `x`'), target: target('c')),
        AnsibleCandidate(conn('4', '42'), target: target('d')),
        AnsibleCandidate(conn('5', '日本'), target: target('e')),
      ]);
      final aliases = result.hosts.map((h) => h.alias).toList();
      expect(aliases.toSet(), hasLength(5));
      for (final a in aliases) {
        expect(a, matches(RegExp(r'^[a-z][a-z0-9_-]*$')), reason: a);
      }
      expect(aliases.take(2), ['web-1', 'web-1-2']);
    });

    test('lists the keys to serve, agent fingerprints and production hosts', () {
      final result = plan([
        AnsibleCandidate(conn('1', 'a', env: EnvironmentTag.production), target: target('a')),
        AnsibleCandidate(
          conn('2', 'b'),
          target: target('b', auth: AuthMethod.agent, fingerprint: 'SHA256:x'),
        ),
      ]);
      expect(result.keyIds, {'k1'});
      expect(result.usesAgent, isTrue);
      expect(result.agentFingerprints, {'SHA256:x'});
      expect(result.production.map((p) => p.id), ['1']);
      final any = plan([AnsibleCandidate(conn('3', 'c'), target: target('c', auth: AuthMethod.agent))]);
      expect(any.agentFingerprints, isEmpty);
    });
  });

  group('files', () {
    final result = plan([
      AnsibleCandidate(conn('1', 'web'), target: target('10.0.0.1', port: 2222, jumps: [target('bastion.example')])),
    ]);

    test('the inventory holds names, addresses, ports and users only', () {
      final inv = AnsiblePlanner.inventory(result);
      expect(inv, contains('"web"'));
      expect(inv, contains('"ansible_port": 2222'));
      expect(inv, isNot(contains('secret-ref')));
      expect(inv, isNot(contains('k1')));
      expect(inv.toLowerCase(), isNot(contains('password')));
      expect(inv, isNot(contains('PRIVATE KEY')));
    });

    test('the ssh configuration is strict and holds no secrets', () {
      final cfg = AnsiblePlanner.sshConfig(
        result,
        agentSocket: '/tmp/r/agent/s',
        knownHostsCommand: '/tmp/r/known-hosts.sh',
        noKeyFile: '/tmp/r/no-default-keys',
        publicKeyPath: (id) => '/tmp/r/keys/$id.pub',
      );
      expect(cfg, contains('Host web--jump0\n  HostName bastion.example\n'));
      expect(cfg, contains('Host web\n  HostName 10.0.0.1\n  Port 2222\n  User deploy\n  ProxyJump web--jump0\n'));
      for (final line in [
        'StrictHostKeyChecking yes',
        'BatchMode yes',
        'PasswordAuthentication no',
        'KbdInteractiveAuthentication no',
        'ForwardAgent no',
        'UserKnownHostsFile /dev/null',
        'GlobalKnownHostsFile /dev/null',
        'KnownHostsCommand "/tmp/r/known-hosts.sh" %H %t %K',
        'IdentityAgent "/tmp/r/agent/s"',
        'IdentityFile "/tmp/r/keys/k1.pub"',
        'ControlMaster no',
      ]) {
        expect(cfg, contains(line));
      }
      expect(cfg, isNot(contains('StrictHostKeyChecking no')));
      expect(cfg, isNot(contains('ProxyCommand')));
      expect(cfg, isNot(contains('secret-ref')));
      expect(
        () => AnsiblePlanner.sshConfig(
          result,
          agentSocket: '/tmp/"x',
          knownHostsCommand: '/k',
          noKeyFile: '/n',
          publicKeyPath: (_) => '/p',
        ),
        throwsArgumentError,
      );
    });

    test('trusted host keys: matching entries of every hop, never revoked ones', () {
      KnownHost host(String pattern, String fp, {bool revoked = false, String type = 'ssh-ed25519'}) =>
          KnownHost(id: fp, hostPattern: pattern, keyType: type, fingerprint: fp, revoked: revoked, createdAt: at);
      final text = AnsiblePlanner.trustedKeys(result, [
        host('[10.0.0.1]:2222', 'SHA256:target'),
        host('10.0.0.1', 'SHA256:wrongport'),
        host('bastion.example', 'SHA256:bastion'),
        host('*.example', 'SHA256:wild', type: 'ssh-rsa'),
        host('bastion.example', 'SHA256:old', revoked: true),
        host('other', 'SHA256:old'),
        host('[10.0.0.1]:2222', 'SHA256:bad fp'),
      ]);
      expect(text.trim().split('\n').toSet(), {
        '[10.0.0.1]:2222 ssh-ed25519 SHA256:target',
        'bastion.example ssh-ed25519 SHA256:bastion',
        'bastion.example ssh-rsa SHA256:wild',
      });
    });
  });

  group('options and arguments', () {
    test('validation refuses option injection', () {
      const ok = AnsibleOptions(playbook: '/p/site.yml');
      expect(ok.validate(), isNull);
      expect(ok.copyWith(playbook: '').validate(), isNotNull);
      expect(ok.copyWith(playbook: '/p/site.sh').validate(), isNotNull);
      expect(ok.copyWith(limit: '-e@/etc/passwd').validate(), isNotNull);
      expect(ok.copyWith(limit: '@hosts.txt').validate(), isNotNull);
      expect(ok.copyWith(limit: 'web --become').validate(), isNotNull);
      expect(ok.copyWith(tags: 'a b').validate(), isNotNull);
      expect(ok.copyWith(tags: '--vault-password-file=x').validate(), isNotNull);
      expect(ok.copyWith(forks: 0).validate(), isNotNull);
      expect(ok.copyWith(tags: 'web,db', limit: 'web*:!db1').validate(), isNull);
    });

    test('the playbook comes after --, so it is never read as an option', () {
      final args = AnsiblePlanner.arguments(
        const AnsibleOptions(playbook: '/p/-x.yml', diff: true, tags: 'a', limit: 'web', forks: 3),
        inventoryPath: '/r/inventory.json',
      );
      expect(args, [
        '-i',
        '/r/inventory.json',
        '--check',
        '--diff',
        '--tags',
        'a',
        '--limit',
        'web',
        '--forks',
        '3',
        '--',
        '/p/-x.yml',
      ]);
      expect(
        AnsiblePlanner.arguments(
          const AnsibleOptions(playbook: '/p/a.yml', checkMode: false, become: true),
          inventoryPath: '/i',
        ),
        ['-i', '/i', '--forks', '5', '--become', '--', '/p/a.yml'],
      );
    });
  });

  test('the recap is read from the fixture', () {
    final lines = File(p.join('test', 'fixtures', 'cloud', 'ansible_playbook_recap.txt')).readAsLinesSync();
    final recap = AnsibleRecap.parse(lines);
    expect(recap.single.host, 'web-1');
    expect(recap.single.count('ok'), 1);
    expect(recap.single.failed, isFalse);
    expect(AnsibleRecap.summary(recap), '1 host, none failed');
    final failed = AnsibleRecap.parse([
      'PLAY RECAP ***',
      'a : ok=1 changed=2 unreachable=0 failed=1 skipped=0',
      'b : ok=1 changed=0 unreachable=1 failed=0',
    ]);
    expect(AnsibleRecap.summary(failed), '2 hosts, 2 changed, 2 failed');
  });

  group('host key script', () {
    final keygen = ['/usr/bin/ssh-keygen', '/usr/local/bin/ssh-keygen'].where((f) => File(f).existsSync()).firstOrNull;
    late Directory dir;
    late String script;
    late String keyType;
    late String keyB64;
    late String fingerprint;

    setUp(() async {
      if (keygen == null) return;
      dir = await Directory.systemTemp.createTemp('khs-');
      final key = p.join(dir.path, 'hk');
      await Process.run(keygen, ['-q', '-t', 'ed25519', '-N', '', '-f', key]);
      final pub = File('$key.pub').readAsStringSync().trim().split(' ');
      keyType = pub[0];
      keyB64 = pub[1];
      fingerprint = '${(await Process.run(keygen, ['-l', '-E', 'sha256', '-f', '$key.pub'])).stdout}'.split(' ')[1];
      final trusted = File(p.join(dir.path, 'trusted'))
        ..writeAsStringSync('[10.0.0.1]:2222 ssh-ed25519 $fingerprint\n');
      script = p.join(dir.path, 'kh.sh');
      File(script).writeAsStringSync(AnsiblePlanner.knownHostsScript(sshKeygen: keygen, trustedFile: trusted.path));
      await Process.run('chmod', ['700', script]);
    });

    tearDown(() async {
      if (keygen != null) await dir.delete(recursive: true);
    });

    Future<String> ask(List<String> args) async => '${(await Process.run(script, args)).stdout}';

    test('prints the key only when its fingerprint is trusted for that host and type', () async {
      expect(await ask(['[10.0.0.1]:2222', keyType, keyB64]), '[10.0.0.1]:2222 $keyType $keyB64\n');
      expect(await ask(['[10.0.0.1]:2222'.toUpperCase(), keyType, keyB64]), isNotEmpty);
      expect(await ask(['10.0.0.1', keyType, keyB64]), isEmpty);
      expect(await ask(['[10.0.0.1]:2222', 'ssh-rsa', keyB64]), isEmpty);
      expect(await ask(['[10.0.0.1]:2222', keyType, 'AAAAC3NzaC1lZDI1NTE5AAAAIGarbage']), isEmpty);
      expect(await ask(['[10.0.0.1]:2222', keyType]), isEmpty);
    }, skip: keygen == null ? 'ssh-keygen not found' : null);

    test('arguments are data, never run', () async {
      final marker = p.join(dir.path, 'pwned');
      for (final evil in [r'$(touch ' + marker + ')', '`touch $marker`', '; touch $marker', '\$IFS']) {
        await ask([evil, keyType, keyB64]);
        await ask(['[10.0.0.1]:2222', evil, keyB64]);
        await ask(['[10.0.0.1]:2222', keyType, evil]);
      }
      expect(File(marker).existsSync(), isFalse);
    }, skip: keygen == null ? 'ssh-keygen not found' : null);
  });
}
