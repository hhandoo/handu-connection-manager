import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/ssh_config_parser.dart';
import 'package:handu_link/features/connections/ssh_config_exporter.dart';
import 'package:path/path.dart' as p;

class _FakeFs implements SshConfigFileSystem {
  _FakeFs(this.files);
  final Map<String, String> files;
  final touched = <String>[];
  final reads = <String>[];
  @override
  String? read(String path) {
    touched.add(path);
    reads.add(path);
    return files[path];
  }

  @override
  List<String> glob(String pattern) {
    touched.add(pattern);
    final re = RegExp('^${RegExp.escape(pattern).replaceAll(r'\*', '[^/]*')}\$');
    return files.keys.where(re.hasMatch).toList();
  }
}

SshConfigParser _parser([Map<String, String> files = const {}]) =>
    SshConfigParser(fs: _FakeFs(files), homeDirectory: '/home/me', localUser: 'me', paths: p.posix);

SshConfigParser _windowsParser([Map<String, String> files = const {}]) =>
    SshConfigParser(fs: _FakeFs(files), homeDirectory: r'C:\Users\me', localUser: 'me', paths: p.windows);

void main() {
  SshConfigHost one(String config) => _parser().parseString(config).hosts.single;

  test('basic directives and forms of assignment', () {
    final h = one(
      'Host web\n  HostName = web.example.com\n  User=deploy\n  Port 2222\n  IdentityFile "~/.ssh/my key"\n',
    );
    expect(h.alias, 'web');
    expect(h.hostName, 'web.example.com');
    expect(h.user, 'deploy');
    expect(h.port, 2222);
    expect(h.identityFiles, ['/home/me/.ssh/my key']);
    expect(h.warnings, isEmpty);
  });

  test('first value wins; wildcard blocks supply defaults; patterns are not imported as hosts', () {
    final r = _parser().parseString('Host a\n User first\nHost a b !c\n User second\nHost *\n User last\n Port 2200\n');
    expect(r.hosts.map((h) => h.alias), ['a', 'b']);
    expect(r.hosts[0].user, 'first');
    expect(r.hosts[1].user, 'second');
    expect(r.hosts[1].port, 2200);
  });

  test('negated pattern excludes a host', () {
    final r = _parser().parseString('Host a\nHost b\nHost * !b\n User x\n');
    expect(r.hosts.firstWhere((h) => h.alias == 'a').user, 'x');
    expect(r.hosts.firstWhere((h) => h.alias == 'b').user, isNull);
  });

  test('comments start only at a word boundary', () {
    final h = one('# top\nHost a # trailing\n User foo#bar # note\n');
    expect(h.user, 'foo#bar');
  });

  test('%-tokens use final values even when IdentityFile comes first', () {
    final h = one('Host a\n IdentityFile ~/.ssh/%h_%r\n HostName real.example\n User bob\n');
    expect(h.identityFiles, ['/home/me/.ssh/real.example_bob']);
  });

  test('includes are followed and cycles end with a warning', () {
    final p = _parser({
      '/home/me/.ssh/config': 'Include conf.d/*\nHost main\n',
      '/home/me/.ssh/conf.d/a': 'Host included\n Port 23\n',
    });
    final r = p.parseFile('/home/me/.ssh/config');
    expect(r.hosts.map((h) => h.alias), containsAll(['included', 'main']));
    expect(r.hosts.firstWhere((h) => h.alias == 'included').port, 23);

    final loop = _parser({'/home/me/.ssh/config': 'Include config\nHost x\n'}).parseFile('/home/me/.ssh/config');
    expect(loop.warnings.join(), contains('too deep'));
  });

  test('Windows paths: home directory, drive letters and includes', () {
    for (final (written, expected) in [
      ('~/.ssh/id_ed25519', r'C:\Users\me\.ssh\id_ed25519'),
      (r'~\.ssh\id_ed25519', r'C:\Users\me\.ssh\id_ed25519'),
      (r'D:\keys\id', r'D:\keys\id'),
    ]) {
      final r = _windowsParser().parseString('Host a\n IdentityFile $written\n');
      expect(r.hosts.single.identityFiles, [expected]);
    }
    final r = _windowsParser({
      r'C:\Users\me\.ssh\config': 'Include conf.d/work\nHost main\n',
      r'C:\Users\me\.ssh\conf.d\work': 'Host included\n',
    }).parseFile(r'C:\Users\me\.ssh\config');
    expect(r.hosts.map((h) => h.alias), containsAll(['included', 'main']));
    expect(r.warnings, isEmpty);
  });

  test('forwards: all three kinds, bind addresses and IPv6', () {
    final h = one(
      'Host a\n LocalForward 8080 db:5432\n LocalForward 0.0.0.0:81 [::1]:80\n RemoteForward 9000 localhost:3000\n DynamicForward 1080\n',
    );
    expect(h.forwards.map((f) => '${f.kind} ${f.bindHost}:${f.bindPort} ${f.targetHost}:${f.targetPort}'), [
      'L 127.0.0.1:8080 db:5432',
      'L 0.0.0.0:81 ::1:80',
      'R 127.0.0.1:9000 localhost:3000',
      'D 127.0.0.1:1080 :0',
    ]);
  });

  test('unsupported directives always produce a warning', () {
    final h = one('Host a\n ProxyCommand nc %h %p\n StrictHostKeyChecking no\n FrobnicateLevel 9\n');
    expect(
      h.warnings.join('\n'),
      allOf(contains('ProxyCommand'), contains('StrictHostKeyChecking'), contains('frobnicatelevel')),
    );
    expect(_parser().parseString('Match user root\n Port 1\nHost a\n').warnings.single, contains('Match'));
    expect(one('Host a\n Port 99999\n').warnings.single, contains('invalid Port'));
  });

  test('ProxyJump specs', () {
    final hops = JumpHop.parseList('alice@bastion:2222, [2001:db8::1]:23,plain');
    expect(hops.map((h) => '${h.user}|${h.host}|${h.port}'), [
      'alice|bastion|2222',
      'null|2001:db8::1|23',
      'null|plain|22',
    ]);
    expect(JumpHop.parseList('none'), isEmpty);
    for (final bad in ['*', 'bastion,*.corp', 'a b', '!x', '[*]:22', 'host:0', 'host:70000', '-oProxyCommand=x']) {
      expect(() => JumpHop.parseList(bad), throwsFormatException, reason: bad);
    }
  });

  test('hosts that are not plain names or addresses are not imported', () {
    final r = _parser().parseString(
      'Host good\n HostName good.example\n'
      'Host wild\n HostName *.attacker.tld\n'
      'Host list\n HostName a.example,b.example\n'
      'Host a,b\n'
      'Host hop\n HostName h.example\n ProxyJump *.corp\n',
    );
    expect(r.hosts.map((h) => h.alias), ['good']);
    expect(r.warnings.where((w) => w.contains('not imported')), hasLength(4));
    expect(r.warnings.join('\n'), allOf(contains('*.attacker.tld'), contains('ProxyJump "*.corp"')));
  });

  test('network paths are never opened', () {
    final fs = _FakeFs({
      '/home/me/.ssh/config':
          'Include \\\\attacker\\share\\x //attacker/share/y\n'
          'Host a\n IdentityFile \\\\attacker\\share\\key\n IdentityFile //attacker/k\n IdentityFile ~/.ssh/id\n',
    });
    final r = SshConfigParser(
      fs: fs,
      homeDirectory: '/home/me',
      localUser: 'me',
      paths: p.posix,
    ).parseFile('/home/me/.ssh/config');
    expect(fs.touched.where((t) => t.contains('attacker')), isEmpty);
    expect(r.warnings.where((w) => w.contains('network share')), hasLength(2));
    final h = r.hosts.single;
    expect(h.identityFiles, ['/home/me/.ssh/id']);
    expect(h.warnings.where((w) => w.contains('network share')), hasLength(2));

    final win = _windowsParser({r'C:\Users\me\.ssh\config': 'Include //attacker/share/x\nHost a\n'});
    expect(win.parseFile(r'C:\Users\me\.ssh\config').warnings.single, contains('network share'));
    expect(SshConfigParser.isNetworkPath(r'\\?\UNC\attacker\share'), isTrue);
    expect(SshConfigParser.isNetworkPath(r'C:\Users\me'), isFalse);
    expect(SshConfigParser.isNetworkPath('/home/me'), isFalse);
  });

  test('Include fan-out is bounded', () {
    final files = {
      '/home/me/.ssh/config': 'Include conf.d/*\n',
      for (var i = 0; i < 300; i++) '/home/me/.ssh/conf.d/h${i.toString().padLeft(3, '0')}': 'Host h$i\n',
    };
    final many = _parser(files).parseFile('/home/me/.ssh/config');
    expect(many.hosts, hasLength(SshConfigParser.maxIncludedFiles));
    expect(many.warnings.where((w) => w.contains('included files; stopped')), hasLength(1));

    // Each file including itself twice would read 2^16 files without a cap.
    final fs = _FakeFs({'/home/me/.ssh/config': 'Include config config\nHost x\n'});
    final loop = SshConfigParser(
      fs: fs,
      homeDirectory: '/home/me',
      localUser: 'me',
      paths: p.posix,
    ).parseFile('/home/me/.ssh/config');
    expect(fs.reads, hasLength(SshConfigParser.maxIncludedFiles + 1));
    expect(loop.warnings.join(), contains('included files; stopped'));
    expect(loop.hosts.single.alias, 'x');

    final big = _parser({
      '/home/me/.ssh/config': 'Include big\nHost a\n',
      '/home/me/.ssh/big': 'Host b\n${'#' * SshConfigParser.maxFileBytes}',
    }).parseFile('/home/me/.ssh/config');
    expect(big.hosts.map((h) => h.alias), ['a']);
    expect(big.warnings.single, contains('larger than 1 MiB'));
  });

  test('forwards reachable from other machines are pointed out', () {
    final h = one(
      'Host a\n DynamicForward *:1080\n LocalForward 0.0.0.0:81 db:80\n LocalForward 192.168.1.5:82 db:80\n'
      ' RemoteForward *:9000 localhost:3000\n'
      ' DynamicForward 1081\n LocalForward localhost:83 db:80\n LocalForward [::1]:84 db:80\n RemoteForward 10.0.0.1:9001 localhost:3000\n',
    );
    expect(h.forwards, hasLength(8));
    expect(h.warnings, hasLength(4));
    expect(h.warnings[0], allOf(contains('DynamicForward on port 1080'), contains('all interfaces')));
    expect(h.warnings[1], contains('port 81 listens on all interfaces'));
    expect(h.warnings[2], contains('port 82 listens on 192.168.1.5'));
    expect(h.warnings[3], contains('all interfaces of the server'));
  });

  group('export', () {
    ConnectionProfile profile(
      String id, {
      String? name,
      String host = 'h.example',
      String user = 'u',
      String? jump,
      int port = 22,
    }) => ConnectionProfile(
      id: id,
      name: name ?? id,
      host: host,
      username: user,
      port: port,
      jumpHostId: jump,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    test('round-trips through the parser', () {
      final text = SshConfigExporter.export([
        profile('bastion'),
        profile('web', name: 'My Web', jump: 'bastion', port: 2200),
        profile('dup', name: 'My Web'),
      ], const []);
      final r = _parser().parseString(text);
      expect(r.hosts.map((h) => h.alias), ['bastion', 'My-Web', 'My-Web-2']);
      expect(r.hosts[1].proxyJump, 'bastion');
      expect(r.hosts[1].port, 2200);
      expect(r.hosts.expand((h) => h.warnings), isEmpty);
    });

    test('a crafted host name cannot inject directives', () {
      final text = SshConfigExporter.export([
        profile('x', host: 'evil\n    ProxyCommand touch /tmp/pwned', user: 'a\rProxyCommand b'),
      ], const []);
      expect(text.split(RegExp(r'[\r\n]')).where((l) => l.trim().startsWith('ProxyCommand')), isEmpty);
    });

    test('the host is sanitised too when it stands in for a missing alias', () {
      final text = SshConfigExporter.export([
        profile('a', name: '', host: 'evil\n    ProxyCommand touch /tmp/pwned'),
        profile('b', name: '!!!', host: '*'),
        profile('c', name: ' ', host: 'ok.example'),
      ], const []);
      final hosts = RegExp(r'^Host (.*)$', multiLine: true).allMatches(text).map((m) => m.group(1)).toList();
      expect(hosts, ['evil-ProxyCommand-touch-tmp-pwned', 'host', 'ok.example']);
      expect(
        text.split(RegExp(r'[\r\n\u0085\u2028\u2029]')).where((l) => l.trim().startsWith('ProxyCommand')),
        isEmpty,
      );
      final r = _parser().parseString(text);
      expect(r.hosts.expand((h) => h.warnings).where((w) => w.toLowerCase().contains('proxycommand')), isEmpty);
    });

    test('forwarding, plain variables and a certificate file are written; secrets are not', () {
      final p = profile('web').copyWith(
        agentForwarding: AgentForwarding.ask,
        keyId: () => 'k',
        envVars: const [
          ConnectionEnvVar(id: 'a', name: 'HANDU_ENV', value: 'two words'),
          ConnectionEnvVar(id: 'b', name: 'API_TOKEN', value: 'never-written', secret: true),
        ],
      );
      final key = SshKeyMetadata(
        id: 'k',
        label: 'deploy',
        algorithm: 'ssh-ed25519',
        publicKey: 'ssh-ed25519 AAAA',
        fingerprint: 'SHA256:x',
        encrypted: false,
        privateKeyRef: 'key.k.private',
        certificatePath: '/home/me/.ssh/id_ed25519-cert.pub',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final text = SshConfigExporter.export([p], [key]);
      expect(text, contains('ForwardAgent yes'));
      expect(text, contains('SetEnv HANDU_ENV="two words"'));
      expect(text, isNot(contains('API_TOKEN')));
      expect(text, isNot(contains('never-written')));
      expect(text, contains('CertificateFile /home/me/.ssh/id_ed25519-cert.pub'));
    });

    test('a host behind a proxy refuses to connect instead of going direct', () {
      final proxy = NetworkProxy(
        id: 'px',
        name: 'Tor\n    ProxyCommand touch /tmp/pwned',
        host: '127.0.0.1',
        port: 9050,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final profiles = [
        profile('bastion').copyWith(proxyId: () => 'px'),
        profile('web', jump: 'bastion'),
        profile('db', jump: 'bastion').copyWith(proxyId: () => 'px'),
        profile('plain'),
      ];
      final text = SshConfigExporter.export(profiles, const [], proxies: [proxy]);
      List<String> block(String alias) {
        final lines = text.split('\n');
        final start = lines.indexOf('Host $alias');
        final end = lines.indexWhere((l) => l.startsWith('Host '), start + 1);
        return lines.sublist(start + 1, end < 0 ? lines.length : end).map((l) => l.trim()).toList();
      }

      for (final alias in ['bastion', 'db']) {
        final b = block(alias);
        expect(b, contains('ProxyCommand false'), reason: alias);
        final jump = b.indexWhere((l) => l.startsWith('ProxyJump'));
        if (jump >= 0) expect(b.indexOf('ProxyCommand false'), lessThan(jump), reason: 'the first one wins');
      }
      expect(block('plain').where((l) => l.startsWith('ProxyCommand')), isEmpty);
      // Jumping through a refusing host fails too, so web is never reached directly.
      expect(block('web'), contains('ProxyJump bastion'));
      // The proxy's name cannot start a directive.
      expect(text.split('\n').where((l) => l.trim().startsWith('ProxyCommand touch')), isEmpty);
      expect(SshConfigExporter.proxiedNames(profiles), ['bastion', 'db']);
    });
  });
}
