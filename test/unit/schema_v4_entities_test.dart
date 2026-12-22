import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/protocols/protocol.dart';

/// The records and settings added with schema v4: what older files and rows
/// without the new keys read as, and that secrets never reach JSON.
void main() {
  final at = DateTime.utc(2026, 1, 2);

  group('ConnectionProfile', () {
    final minimal = <String, Object?>{'id': 'a', 'host': 'a.example', 'username': 'u'};

    test('a file without the new keys reads as today\'s behaviour', () {
      final p = ConnectionProfile.fromJson(minimal);
      expect(p.agentForwarding, AgentForwarding.off);
      expect(p.proxyId, isNull);
      expect(p.envVars, isEmpty);
      expect(p.agentKeyFingerprint, isNull);
      expect(p.inheritedFields, isEmpty);
    });

    test('the new fields round-trip through JSON and copyWith', () {
      final p = ConnectionProfile(
        id: 'a',
        name: 'a',
        host: 'a.example',
        username: 'u',
        createdAt: at,
        updatedAt: at,
        agentForwarding: AgentForwarding.ask,
        proxyId: 'px',
        envVars: const [ConnectionEnvVar(id: 'v1', name: 'LANG', value: 'C.UTF-8')],
        agentKeyFingerprint: 'SHA256:abc',
        inheritedFields: const {InheritableField.username, InheritableField.login},
      );
      final back = ConnectionProfile.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, Object?>);
      expect(back.agentForwarding, AgentForwarding.ask);
      expect(back.proxyId, 'px');
      expect(back.envVars, p.envVars);
      expect(back.agentKeyFingerprint, 'SHA256:abc');
      expect(back.inheritedFields, {InheritableField.username, InheritableField.login});

      final cleared = back.copyWith(proxyId: () => null, agentKeyFingerprint: () => null, inheritedFields: const {});
      expect((cleared.proxyId, cleared.agentKeyFingerprint), (null, null));
      expect(cleared.inheritedFields, isEmpty);
      expect(cleared.agentForwarding, AgentForwarding.ask, reason: 'untouched fields are kept');
      expect(back.copyWith(name: 'b').envVars, p.envVars);
    });

    test('a secret variable\'s value is never written to JSON', () {
      final p = ConnectionProfile(
        id: 'a',
        name: 'a',
        host: 'h',
        username: 'u',
        createdAt: at,
        updatedAt: at,
        envVars: const [ConnectionEnvVar(id: 'v', name: 'API_TOKEN', value: 'hunter2', secret: true)],
      );
      expect(jsonEncode(p.toJson()), isNot(contains('hunter2')));
    });

    test('unknown agent forwarding and inherited field names are read safely', () {
      final p = ConnectionProfile.fromJson({
        ...minimal,
        'agentForwarding': 'always',
        'inheritedFields': ['username', 'teleport', 3],
        'envVars': 'not a list',
      });
      expect(p.agentForwarding, AgentForwarding.off);
      expect(p.inheritedFields, {InheritableField.username});
      expect(p.envVars, isEmpty);
    });
  });

  group('SftpProfile', () {
    test('proxy and agent key round-trip; older files have neither', () {
      final old = SftpProfile.fromJson({'id': 's', 'host': 'h'});
      expect((old.proxyId, old.agentKeyFingerprint), (null, null));
      final s = old.copyWith(proxyId: () => 'px', agentKeyFingerprint: () => 'SHA256:k');
      final back = SftpProfile.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
      expect((back.proxyId, back.agentKeyFingerprint), ('px', 'SHA256:k'));
    });

    test('a copy of an SSH connection takes its proxy and agent key', () {
      final c = ConnectionProfile(
        id: 'c',
        name: 'c',
        host: 'h',
        username: 'u',
        createdAt: at,
        updatedAt: at,
        proxyId: 'px',
        agentKeyFingerprint: 'SHA256:k',
      );
      final s = SftpProfile.copiedFrom(c, id: 's', now: at);
      expect((s.proxyId, s.agentKeyFingerprint), ('px', 'SHA256:k'));
    });
  });

  group('ConnectionEnvVar', () {
    test('names and values are checked', () {
      ConnectionEnvVar v(String name, [String value = '']) => ConnectionEnvVar(id: 'i', name: name, value: value);
      expect(v('LANG').validate(), isNull);
      expect(v('_x9').validate(), isNull);
      expect(v('9X').validate(), isNotNull);
      expect(v('A-B').validate(), isNotNull);
      expect(v('').validate(), isNotNull);
      expect(v('A' * 64).validate(), isNull);
      expect(v('A' * 65).validate(), isNotNull);
      expect(v('A', 'x\x00y').validate(), contains('NUL'));
      expect(v('A', 'x' * 4096).validate(), isNull);
      expect(v('A', 'é' * 2049).validate(), contains('4096'), reason: 'the limit is in UTF-8 bytes');
    });

    test('a list is checked for repeats and size', () {
      final dup = [const ConnectionEnvVar(id: 'a', name: 'X'), const ConnectionEnvVar(id: 'b', name: 'X')];
      expect(ConnectionEnvVar.validateAll(dup), [contains('more than once')]);
      final many = [for (var i = 0; i <= ConnectionEnvVar.maxCount; i++) ConnectionEnvVar(id: '$i', name: 'V$i')];
      expect(ConnectionEnvVar.validateAll(many), [contains('At most')]);
    });

    test('names that look secret are marked secret when added', () {
      for (final name in ['GITHUB_TOKEN', 'db_password', 'AWS_SECRET', 'API_KEY', 'X_AUTH', 'MY_CREDS', 'SESSION']) {
        expect(ConnectionEnvVar.create(name).secret, isTrue, reason: name);
      }
      expect(ConnectionEnvVar.create('LANG').secret, isFalse);
      expect(ConnectionEnvVar.create('LANG').id, matches(RegExp(r'^[0-9a-f-]{36}$')));
    });

    test('JSON never trusts a secret value and drops unreadable entries', () {
      final list = ConnectionEnvVar.decodeList([
        {'id': 'a', 'name': 'A', 'value': '1'},
        {'id': 'b', 'name': 'B', 'value': 'leaked', 'secret': true},
        {'id': '../evil', 'name': 'C'},
        {'value': 'no name'},
        'junk',
      ]);
      expect(list.map((v) => v.name), ['A', 'B', 'C']);
      expect(list[1].value, '', reason: 'a secret value in a file is not taken as the value');
      expect(ConnectionEnvVar.isValidId(list[2].id), isTrue, reason: 'an unusable id is replaced');
      expect(list[2].id, isNot('../evil'));
    });
  });

  group('InheritableField', () {
    test('encodes in declaration order and ignores unknown names', () {
      expect(InheritableField.encode({InheritableField.proxy, InheritableField.username}), ['username', 'proxy']);
      expect(InheritableField.decode(['proxy', 'nope']), {InheritableField.proxy});
      expect(InheritableField.decode(null), isEmpty);
    });
  });

  group('GroupDefaults', () {
    test('an empty record sets nothing; each slot counts', () {
      const empty = GroupDefaults(groupId: 'g');
      expect(empty.isEmpty, isTrue);
      expect(empty.toJson(), {'groupId': 'g'});
      expect(const GroupDefaults(groupId: 'g', envVars: []).sets(InheritableField.envVars), isTrue);
      expect(const GroupDefaults(groupId: 'g', proxyJump: 'b@h').sets(InheritableField.jump), isTrue);
      expect(const GroupDefaults(groupId: 'g', compression: false).isEmpty, isFalse);
    });

    test('every slot round-trips through JSON', () {
      const d = GroupDefaults(
        groupId: 'g',
        username: 'deploy',
        port: 2222,
        authMethod: AuthMethod.publicKey,
        credentialId: 'c',
        keyId: 'k',
        jumpHostId: 'j',
        proxyJump: 'a@b',
        proxyId: 'px',
        connectTimeoutSeconds: 20,
        keepAliveSeconds: 0,
        compression: true,
        terminalProfileId: 'tp',
        startupCommand: 'tmux a',
        executionPolicy: ExecutionPolicy.readOnly,
        environment: EnvironmentTag.production,
        agentForwarding: AgentForwarding.ask,
        envVars: [ConnectionEnvVar(id: 'v', name: 'LANG', value: 'C')],
      );
      final back = GroupDefaults.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map<String, Object?>);
      expect(back.toJson(), d.toJson());
      expect(InheritableField.values.every(back.sets), isTrue);
      expect(back.copyWith(username: () => null).username, isNull);
      expect(back.copyWith(username: () => null).port, 2222);
    });

    test('out-of-range numbers are clamped and unknown policies read as off', () {
      final d = GroupDefaults.fromJson({'groupId': 'g', 'port': 70000, 'executionPolicy': 'yolo'});
      expect(d.port, 65535);
      expect(d.executionPolicy, ExecutionPolicy.off);
    });
  });

  group('AgentForwarding', () {
    test('is ordered from the most to the least restrictive', () {
      expect(AgentForwarding.on.allowsMoreThan(AgentForwarding.ask), isTrue);
      expect(AgentForwarding.ask.allowsMoreThan(AgentForwarding.off), isTrue);
      expect(AgentForwarding.off.allowsMoreThan(AgentForwarding.off), isFalse);
      expect(AgentForwarding.parse(null), AgentForwarding.off);
    });
  });

  group('NetworkProxy', () {
    test('round-trips, and reads defaults for missing keys', () {
      final p = NetworkProxy(
        id: 'p',
        name: 'Tor',
        host: '127.0.0.1',
        port: 9050,
        username: 'me',
        credentialId: 'c',
        remoteDns: false,
        createdAt: at,
        updatedAt: at,
      );
      final back = NetworkProxy.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, Object?>);
      expect(back.toJson(), p.toJson());
      expect(back.address, 'socks5://127.0.0.1:9050');
      final bare = NetworkProxy.fromJson({'id': 'q', 'type': 'http', 'host': '::1'});
      expect((bare.port, bare.remoteDns, bare.address), (8080, true, 'http://[::1]:8080'));
      expect(NetworkProxy.fromJson({'id': 'r', 'type': 'gopher', 'host': 'h'}).type, ProxyType.socks5);
    });
  });

  group('SshKeyMetadata', () {
    test('certificates round-trip and the security-key source keeps its stored name', () {
      final k = SshKeyMetadata(
        id: 'k',
        label: 'yubikey',
        algorithm: 'sk-ssh-ed25519@openssh.com',
        publicKey: 'sk-ssh-ed25519@openssh.com AAAA',
        fingerprint: 'SHA256:x',
        encrypted: false,
        privateKeyRef: 'key.k.private',
        source: SshKeySource.securityKey,
        createdAt: at,
        updatedAt: at,
      );
      expect(k.toJson()['source'], 'security_key');
      expect(SshKeySource.parse('security_key'), SshKeySource.securityKey);
      expect(SshKeySource.parse('generated'), SshKeySource.generated);
      expect(SshKeySource.parse('quantum'), SshKeySource.imported);
      expect(k.hasCertificate, isFalse);
      final withCert = k.copyWith(certificate: () => 'ssh-ed25519-cert-v01@openssh.com AAAA');
      expect(withCert.hasCertificate, isTrue);
      expect(withCert.toJson()['certificate'], 'ssh-ed25519-cert-v01@openssh.com AAAA');
      expect(withCert.copyWith(certificatePath: () => '/tmp/c').certificatePath, '/tmp/c');
    });
  });

  group('AppSettings', () {
    test('the new settings are off or at their defaults in older documents', () {
      final s = AppSettings.fromJson(const {});
      expect(s.appLockBiometric, isFalse);
      expect(s.appLockBiometricDeviceCredential, isFalse);
      expect(s.commandHistoryEnabled, isFalse);
      expect(s.commandHistoryMaxPerServer, 1000);
      expect(s.commandHistoryMaxDays, 90);
      expect(s.commandHistoryIgnorePatterns, isEmpty);
      expect(s.autocompleteMode, AutocompleteMode.onDemand);
      expect(s.launchLinksCommandLine, isTrue);
      expect(s.launchLinksUrls, isFalse);
      expect(s.toolPaths, isEmpty);
    });

    test('they round-trip and out-of-range values are clamped', () {
      const s = AppSettings(
        appLockBiometric: true,
        commandHistoryEnabled: true,
        commandHistoryMaxPerServer: 5000,
        commandHistoryMaxDays: 30,
        commandHistoryIgnorePatterns: ['*password*'],
        autocompleteMode: AutocompleteMode.whileTyping,
        launchLinksCommandLine: false,
        launchLinksUrls: true,
        toolPaths: {'aws': '/opt/aws/bin/aws'},
      );
      final back = AppSettings.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
      expect(back.toJson(), s.toJson());
      final clamped = AppSettings.fromJson({
        'commandHistoryMaxPerServer': 5,
        'commandHistoryMaxDays': 0,
        'commandHistoryIgnorePatterns': ['', ' ', 'ok', 4],
        'autocompleteMode': 'psychic',
        'toolPaths': {'aws': '  /bin/aws ', 'Bad Name': '/x', 'az': 3, 'doctl': ''},
      });
      expect(clamped.commandHistoryMaxPerServer, AppSettings.commandHistoryMinPerServer);
      expect(clamped.commandHistoryMaxDays, 1);
      expect(clamped.commandHistoryIgnorePatterns, ['ok']);
      expect(clamped.autocompleteMode, AutocompleteMode.onDemand);
      expect(clamped.toolPaths, {'aws': '/bin/aws'});
    });
  });

  group('Telnet and serial endpoints', () {
    test('are saved as endpoints and carry a warning', () {
      expect(ProtocolRegistry.byId('telnet')?.store, ProtocolStore.endpoints);
      expect(ProtocolRegistry.byId('serial')?.store, ProtocolStore.endpoints);
      expect(ProtocolRegistry.telnet.defaultPort, 23);
      expect(ProtocolRegistry.telnet.securityNote, contains('not encrypted'));
      expect(ProtocolRegistry.telnet.supports(ProtocolFeature.openExternally), isFalse);
    });

    test('options read defaults and refuse unknown values', () {
      final e = Endpoint(id: 'e', name: 'switch', protocol: 'telnet', host: '10.0.0.1', createdAt: at, updatedAt: at);
      expect(e.telnet.toJson(), {'encoding': 'utf-8', 'enterKey': 'crlf', 'localEcho': 'auto'});
      expect(e.uri.toString(), 'telnet://10.0.0.1');
      expect(TelnetEndpointOptions.fromJson({'encoding': 'ebcdic', 'enterKey': 'lf'}).toJson(), {
        'encoding': 'utf-8',
        'enterKey': 'lf',
        'localEcho': 'auto',
      });
      final serial = SerialEndpointOptions.fromJson({
        'baudRate': 10,
        'dataBits': 9,
        'parity': 'even',
        'stopBits': 'two',
        'flowControl': 'rtsCts',
      });
      expect(serial.baudRate, SerialEndpointOptions.minBaudRate);
      expect(serial.dataBits, 8);
      expect(serial.summary, '50 8E2');
      expect(SerialEndpointOptions.fromJson(serial.toJson()).toJson(), serial.toJson());
      expect(const SerialEndpointOptions().summary, '9600 8N1');
      final port = Endpoint(
        id: 's',
        name: 'console',
        protocol: 'serial',
        host: '/dev/ttyUSB0',
        createdAt: at,
        updatedAt: at,
      );
      expect(port.uri.toString(), 'serial:/dev/ttyUSB0');
    });
  });

  group('EnvironmentTag', () {
    test('production is the most severe; none when there is nothing', () {
      expect(EnvironmentTag.mostSevere(const []), EnvironmentTag.none);
      expect(
        EnvironmentTag.mostSevere(const [
          EnvironmentTag.development,
          EnvironmentTag.production,
          EnvironmentTag.staging,
        ]),
        EnvironmentTag.production,
      );
      expect(EnvironmentTag.mostSevere(const [EnvironmentTag.testing, EnvironmentTag.staging]), EnvironmentTag.staging);
      expect(
        EnvironmentTag.mostSevere(const [EnvironmentTag.none, EnvironmentTag.development]),
        EnvironmentTag.development,
      );
    });
  });
}
