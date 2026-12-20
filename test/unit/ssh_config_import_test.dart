import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/ssh_config_parser.dart';
import 'package:handu_link/features/connections/ssh_config_importer.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';

void main() {
  late TestEnv env;
  late SshConfigImporter importer;
  setUp(() {
    env = TestEnv();
    importer = SshConfigImporter(
      connections: env.connections,
      forwards: env.forwards,
      vault: env.vault,
      keys: env.keys,
    );
  });
  tearDown(() => env.dispose());

  SshConfigParseResult parse(String config) => SshConfigParser(
    fs: const IoSshConfigFileSystem(),
    homeDirectory: '/nonexistent',
    localUser: 'me',
  ).parseString(config);

  test('an identity file on a network share is never opened', () async {
    final host = SshConfigHost('a')
      ..hostName = 'a.example'
      ..user = 'me';
    host.identityFiles.addAll([r'\\attacker\share\key', '//attacker/share/key']);
    final result = await importer.import([ImportCandidate(host, selected: true)], settings: const AppSettings());
    expect(result.created, 1);
    expect(result.keysImported, 0);
    expect(result.warnings.where((w) => w.contains('network share')), hasLength(2));
  });

  test('a forward on all interfaces is imported with a warning', () async {
    final parsed = parse('Host a\n HostName a.example\n User me\n DynamicForward *:1080\n LocalForward 8080 db:5432\n');
    final result = await importer.import(await importer.candidates(parsed), settings: const AppSettings());
    expect(result.forwardsCreated, 2);
    expect(result.warnings.single, allOf(contains('a:'), contains('1080'), contains('all interfaces')));
    final rules = await env.forwards.getAll();
    expect(rules.firstWhere((r) => r.type == ForwardType.dynamic).bindHost, '0.0.0.0');
  });

  test('reading a config file stops at the size limit', () async {
    final dir = await Directory.systemTemp.createTemp('ssh-config-');
    addTearDown(() => dir.delete(recursive: true));
    final small = File(p.join(dir.path, 'small'))..writeAsStringSync('Host a\n');
    final big = File(p.join(dir.path, 'big'))..writeAsBytesSync(List.filled(SshConfigParser.maxFileBytes + 1, 0x23));
    final exact = File(p.join(dir.path, 'exact'))..writeAsBytesSync(List.filled(SshConfigParser.maxFileBytes, 0x23));
    const fs = IoSshConfigFileSystem();
    expect(fs.read(small.path), 'Host a\n');
    expect(fs.read(exact.path), hasLength(SshConfigParser.maxFileBytes));
    expect(() => fs.read(big.path), throwsA(isA<SshConfigFileTooLarge>()));
    expect(fs.read(p.join(dir.path, 'missing')), isNull);

    final parsed = SshConfigParser(fs: fs, homeDirectory: dir.path, localUser: 'me').parseFile(big.path);
    expect(parsed.hosts, isEmpty);
    expect(parsed.warnings.single, contains('larger than 1 MiB'));
  }, skip: Platform.isWindows ? 'POSIX paths' : null);
}
