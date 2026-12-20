import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/security/command_policy.dart';
import 'package:handu_link/core/security/network_policy.dart';
import 'package:handu_link/core/security/path_guard.dart';
import 'package:handu_link/core/security/redaction.dart';
import 'package:handu_link/core/security/shell.dart';
import 'package:handu_link/core/security/validators.dart';
import 'package:path/path.dart' as p;

void main() {
  group('shell quoting', () {
    test('plain values stay readable', () {
      expect(shellQuote('nginx.service'), 'nginx.service');
      expect(shellQuote('/var/log/syslog'), '/var/log/syslog');
      expect(shellQuote(''), "''");
      expect(shellJoin(['ls', '-la', 'my dir']), "ls -la 'my dir'");
    });

    test('quotes are escaped', () {
      expect(shellQuote("it's"), r"'it'\''s'");
      expect(powerShellQuote("it's"), "'it''s'");
      expect(powerShellQuote('a\u2019b'), "'a\u2019\u2019b'");
      expect(powerShellQuote(r'$env:PATH `whoami`'), r"'$env:PATH `whoami`'");
    });

    test('NUL is rejected', () {
      expect(() => shellQuote('a\u0000b'), throwsArgumentError);
      expect(() => powerShellQuote('a\u0000b'), throwsArgumentError);
    });

    // The decisive check: a real POSIX shell receives exactly the value.
    final nasty = [
      r'$(touch /tmp/pwned)',
      '`id`',
      "'; rm -rf / #",
      r'a"b\c',
      'line1\nline2',
      r'$HOME ${PATH}',
      '*',
      '-n',
      'tab\there',
      'emoji 🚀 and ünïcode',
      r"\'",
      '',
    ];
    for (final value in nasty) {
      test('sh receives ${value.replaceAll('\n', r'\n')} unchanged', () async {
        final r = await Process.run('/bin/sh', ['-c', 'printf %s ${shellQuote(value)}']);
        expect(r.exitCode, 0, reason: '${r.stderr}');
        expect(r.stdout, value);
      }, skip: Platform.isWindows ? 'needs /bin/sh' : null);
    }
  });

  group('login shell command line', () {
    // What SshCommandRunner sends: a marker, then the quoted command in sh.
    String wire(String command) => loginShellCommand('echo m\$\$ >&2; exec sh -c ${shellQuote(command)}');

    test('the outer quotes hold no backslash, quote or newline, and the script round-trips', () {
      const script = "printf '%s\\n' 'it'\\''s' \"\$HOME\" `id`\nsecond line";
      final line = loginShellCommand(script);
      final m = RegExp(r"^sh -c '([^']*)'$").firstMatch(line);
      expect(m, isNotNull, reason: line);
      final inner = m!.group(1)!;
      expect(inner, isNot(contains(r'\')));
      expect(inner, isNot(contains('\n')));
      expect(inner, isNot(contains('!')), reason: 'csh history expansion');
      final encoded = RegExp(r'b=([A-Za-z0-9+/=]+);').firstMatch(inner)!.group(1)!;
      expect(utf8.decode(base64.decode(encoded)), script);
      expect(() => loginShellCommand('a\u0000b'), throwsArgumentError);
    });

    // Every login shell found here must hand the command to sh unchanged.
    // fish reads \' and \\ inside single quotes as escapes, which broke
    // nested shellQuote output.
    final shells = [
      for (final s in ['sh', 'bash', 'dash', 'zsh', 'fish'])
        if (!Platform.isWindows && Process.runSync('sh', ['-c', 'command -v $s']).exitCode == 0) s,
    ];
    for (final shell in shells) {
      test('$shell passes quoted values through intact', () async {
        final dir = await Directory.systemTemp.createTemp('login-shell-');
        addTearDown(() => dir.delete(recursive: true));
        for (final value in [
          "/a';touch PWNED;#",
          r"a\';touch PWNED;#",
          r'a\\b \n $(touch PWNED) `touch PWNED`',
          'line1\nline2',
          "'",
          r'\',
          '',
        ]) {
          final r = await Process.run(shell, [
            '-c',
            wire("printf '%s' ${shellQuote(value)}"),
          ], workingDirectory: dir.path);
          expect(r.exitCode, 0, reason: '$shell: ${r.stderr}');
          expect(r.stdout, value, reason: shell);
          expect(r.stderr, matches(RegExp(r'^m\d+\n$')), reason: shell);
        }
        expect(dir.listSync(), isEmpty, reason: 'nothing may run but printf');
      });
    }

    test('without base64 on the server nothing runs and sh fails', () async {
      final bin = await Directory.systemTemp.createTemp('no-base64-');
      addTearDown(() => bin.delete(recursive: true));
      Link(p.join(bin.path, 'sh')).createSync('/bin/sh');
      final r = await Process.run(
        '/bin/sh',
        ['-c', loginShellCommand('touch ${p.join(bin.path, 'ran')}')],
        environment: {'PATH': bin.path},
        includeParentEnvironment: false,
      );
      expect(r.exitCode, isNot(0));
      expect(File(p.join(bin.path, 'ran')).existsSync(), isFalse);
    }, skip: Platform.isWindows ? 'needs /bin/sh' : null);
  });

  group('validators', () {
    test('process ids', () {
      expect(Validators.pid('1'), isNull);
      expect(Validators.pid('4194304'), isNull);
      for (final bad in ['0', '-1', '1;id', '4194305', 'abc', '']) {
        expect(Validators.pid(bad), isNotNull, reason: bad);
      }
    });

    test('signals', () {
      expect(Validators.signal('term'), isNull);
      expect(Validators.signal('KILL'), isNull);
      expect(Validators.signal('SEGV; id'), isNotNull);
    });

    test('systemd units', () {
      for (final ok in ['nginx.service', 'getty@tty1.service', r'dev-disk-by\x2duuid.device', 'sshd']) {
        expect(Validators.unitName(ok), isNull, reason: ok);
      }
      for (final bad in ['', '-H evil', 'a b', 'x;id', r'$(id)', 'a/b']) {
        expect(Validators.unitName(bad), isNotNull, reason: bad);
      }
    });

    test('docker names and images', () {
      expect(Validators.dockerName('web-1'), isNull);
      expect(Validators.dockerName('3f4e5d6c7b8a'), isNull);
      expect(Validators.dockerName('-f'), isNotNull);
      expect(Validators.dockerName('a b'), isNotNull);
      expect(Validators.imageReference('registry.local:5000/team/app:1.2@sha256:abc'), isNull);
      expect(Validators.imageReference('nginx'), isNull);
      expect(Validators.imageReference('--privileged'), isNotNull);
      expect(Validators.imageReference('a//b'), isNotNull);
    });

    test('kubernetes names', () {
      expect(Validators.kubernetesName('my-app.v1'), isNull);
      expect(Validators.kubernetesName('MyApp'), isNotNull);
      expect(Validators.kubernetesName('-x'), isNotNull);
    });

    test('hosts and addresses', () {
      for (final ok in [
        'example.com',
        'host',
        'a-b.c',
        '192.0.2.1',
        '::1',
        'fe80::1%eth0',
        '::ffff:192.0.2.1',
        '2001:db8::',
        'example.com.',
      ]) {
        expect(Validators.host(ok), isNull, reason: ok);
      }
      for (final bad in [
        '',
        '-x',
        'a..b',
        'host name',
        '256.1.1.1',
        '01.2.3.4',
        '1::2::3',
        'a_b.com',
        'x;id',
        '1:2:3:4:5:6:7:8:9',
      ]) {
        expect(Validators.host(bad), isNotNull, reason: bad);
      }
      expect(Validators.isIpAddress('1.2.3.4'), isTrue);
      expect(Validators.isIpAddress('1:2:3:4:5:6:7:8'), isTrue);
      expect(Validators.isIpAddress('example.com'), isFalse);
    });

    test('SSH hosts: names people use, never a pattern', () {
      for (final ok in [
        'example.com',
        'my_box',
        'web-1.internal',
        '10.0.0.1',
        '::1',
        'fe80::1%eth0',
        'bücher.de',
        'h.',
      ]) {
        expect(Validators.sshHost(ok), isNull, reason: ok);
      }
      for (final bad in [
        '',
        '*',
        '*,x.attacker.tld',
        'a,b',
        'x?',
        '!x',
        '[::1]',
        '[h]:2222',
        'a b',
        'a\tb',
        '-oProxyCommand=x',
        'a..b',
        'user@host',
        'a/b',
        'line\nProxyCommand x',
      ]) {
        expect(Validators.sshHost(bad), isNotNull, reason: bad);
      }
    });

    test('bind addresses', () {
      for (final any in ['0.0.0.0', '*', '', '::', '[::]', '0:0:0:0:0:0:0:0']) {
        expect(Validators.bindsAllInterfaces(any), isTrue, reason: any);
      }
      for (final one in ['127.0.0.1', 'localhost', '::1', '192.168.1.5', '::ffff:0.0.0.0']) {
        expect(Validators.bindsAllInterfaces(one), isFalse, reason: one);
      }
      for (final loop in ['127.0.0.1', '127.1.2.3', 'LOCALHOST', '::1', '[::1]']) {
        expect(Validators.isLoopback(loop), isTrue, reason: loop);
      }
      for (final open in ['0.0.0.0', '192.168.1.5', '::', 'example.com']) {
        expect(Validators.isLoopback(open), isFalse, reason: open);
      }
    });

    test('remote paths', () {
      expect(Validators.remotePath('/var/log'), isNull);
      expect(Validators.remotePath('var/log'), isNotNull);
      expect(Validators.remotePath('/a\nb'), isNotNull);
    });

    test('ensure throws a validation error', () {
      expect(
        () => Validators.ensure(Validators.pid('x')),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
      );
      Validators.ensure(null);
    });
  });

  group('path guard', () {
    final posix = p.posix;
    final windows = p.windows;

    test('ordinary names are joined', () {
      expect(PathGuard.child('/home/me/dl', 'report.pdf', context: posix), '/home/me/dl/report.pdf');
      expect(PathGuard.child('/home/me/dl', '..hidden', context: posix), '/home/me/dl/..hidden');
      expect(PathGuard.child(r'C:\Users\me', 'a b.txt', context: windows), r'C:\Users\me\a b.txt');
    });

    test('names that leave the folder are refused', () {
      for (final bad in ['..', '.', '', '../x', '/etc/passwd', 'a/b', 'a\u0000b']) {
        expect(
          () => PathGuard.child('/home/me/dl', bad, context: posix),
          throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
          reason: bad,
        );
      }
      for (final bad in [r'..\x', r'C:\x', 'C:x', 'a:stream', 'CON', 'nul.txt', 'a|b']) {
        expect(() => PathGuard.child(r'C:\Users\me', bad, context: windows), throwsA(isA<AppException>()), reason: bad);
      }
    });

    test('names Windows would change or treat as a device are refused there', () {
      for (final bad in [
        'a.txt.',
        'a.txt ',
        'folder.',
        r'CONIN$',
        r'conout$.txt',
        'COM0',
        'COM¹',
        'com².log',
        'LPT³',
        'lpt¹ .txt',
      ]) {
        expect(
          () => PathGuard.child(r'C:\Users\me', bad, context: windows),
          throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
          reason: bad,
        );
        expect(PathGuard.child('/home/me/dl', bad, context: posix), '/home/me/dl/$bad', reason: 'fine off Windows');
      }
      for (final good in ['COM10', 'CONSOLE', 'LPT', 'a.b.c', '.profile', 'COM¹x']) {
        expect(PathGuard.entryNameError(good, context: windows), isNull, reason: good);
      }
    });

    test('names with text direction characters are refused everywhere and never shown as they are', () {
      for (final bad in ['photo\u202Egpj.exe', 'a\u202Ab', 'a\u2066b\u2069', 'a\u200Eb', 'a\u200Fb', 'a\u061Cb']) {
        for (final (dir, ctx) in [('/home/me/dl', posix), (r'C:\Users\me', windows)]) {
          expect(
            () => PathGuard.child(dir, bad, context: ctx),
            throwsA(
              isA<AppException>()
                  .having((e) => e.kind, 'kind', FailureKind.validation)
                  .having(
                    (e) => e.message,
                    'message',
                    isNot(matches(RegExp('[\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]'))),
                  ),
            ),
            reason: bad,
          );
        }
      }
      expect(PathGuard.entryNameError('تقرير.pdf', context: posix), isNull, reason: 'right-to-left text is fine');
    });

    test('network paths are told apart from local ones', () {
      for (final network in [
        r'\\attacker\share',
        '//attacker/share',
        r'\/attacker\share',
        r'/\attacker\share',
        r'\\?\UNC\attacker\share',
        r'\\.\pipe\x',
        r'\??\UNC\attacker\share',
      ]) {
        expect(PathGuard.isNetworkPath(network), isTrue, reason: network);
      }
      for (final local in [r'C:\Users\me', 'C:/Users/me', '/home/me', r'\Users\me', 'relative', '~/x', '']) {
        expect(PathGuard.isNetworkPath(local), isFalse, reason: local);
      }
    });

    test('isWithin', () {
      expect(PathGuard.isWithin('/a/b', '/a/b/c', context: posix), isTrue);
      expect(PathGuard.isWithin('/a/b', '/a/b', context: posix), isTrue);
      expect(PathGuard.isWithin('/a/b', '/a/b/../c', context: posix), isFalse);
      expect(PathGuard.isWithin('/a/b', '/a/bc', context: posix), isFalse);
    });
  });

  group('command policy', () {
    CommandAssessment a(String c) => CommandPolicy.assess(c);

    for (final c in [
      'ls -la /var/log',
      'df -h',
      'free -m',
      'ps aux --sort=-%cpu | head -20',
      'systemctl status nginx',
      'systemctl list-units --type=service --state=failed --no-pager',
      'systemctl',
      'journalctl -u nginx --since "1 hour ago" --no-pager',
      "cat /var/log/syslog | grep -i 'error' | tail -50",
      'ip addr show',
      'ip -s link',
      'ip route get 192.0.2.1',
      'ss -tlnp',
      'docker ps -a',
      'docker compose -f stack.yml ps',
      'docker container ls',
      'kubectl get pods -n default -o wide',
      'kubectl logs deploy/web --tail 100',
      'git status',
      'git log --oneline -5',
      'git branch -a',
      'du -sh /var/* 2>/dev/null | sort -h',
      'find /var/log -name "*.log" -size +100M',
      'uptime; uname -a && hostname -f',
      'top -bn1 | head -15',
      'dpkg -l nginx',
      'rpm -qa',
      'curl -sI http://localhost:8080/health',
      'curl -s -X GET http://localhost/status',
      'cd /var/log && ls',
      'LC_ALL=C df -P',
      'timeout 5 ping -c 3 192.0.2.1',
      'iptables -L -n',
      'smartctl -a /dev/sda',
      'echo "a | b > c"',
      '# just a comment',
    ]) {
      test('read-only: $c', () {
        final r = a(c);
        expect(r.risk, CommandRisk.readOnly, reason: r.reasons.join('; '));
        expect(r.readsSecrets, isFalse, reason: r.sensitive.join('; '));
      });
    }

    for (final c in [
      'systemctl restart nginx',
      'sudo ls',
      'echo hi > /etc/motd',
      'echo hi >> notes.txt',
      'ls \$(whoami)',
      'ls `whoami`',
      'echo "\$(id)"',
      'curl -o x http://h',
      'curl -d a=b http://h',
      'curl -X POST http://h',
      'find / -name x -exec cat {} \\;',
      'python3 -c "print(1)"',
      'ip link set eth0 down',
      'ip netns exec x ls',
      'kill 123',
      'git -c core.pager=sh log',
      'git branch new-feature',
      'docker run -it ubuntu',
      'docker exec web ls',
      'kubectl apply -f x.yaml',
      'apt-get install x',
      'sleep 10 &',
      'cat <<EOF\nx\nEOF',
      'date -s "2020-01-01"',
      'date 010112002020',
      'hostname newname',
      'unknowncmd --flag',
      'tee /tmp/x',
      'ls | xargs cat',
      "echo 'unterminated",
      'ls > ',
      '(cd /tmp && ls)',
      'sort -o out.txt in.txt',
      'journalctl --vacuum-time=1d',
      'ss -K dst 192.0.2.1',
      'iptables -A INPUT -j DROP',
      'smartctl -t long /dev/sda',
      'env -i ls',
    ]) {
      test('not read-only: ${c.replaceAll('\n', r'\n')}', () {
        final r = a(c);
        expect(r.risk, isNot(CommandRisk.readOnly), reason: 'should not be read-only');
        expect(r.reasons, isNotEmpty);
      });
    }

    for (final c in [
      'rm -rf /',
      'docker rm web',
      'docker rmi nginx',
      'DELETE FROM users;',
      'pacman -Rs foo',
      'crontab -r',
      'systemctl stop nginx',
      'find /tmp -name "*.tmp" -delete',
      'redis-cli FLUSHALL',
      'docker compose down -v',
      'kubectl scale deploy/web --replicas=0',
      'Remove-Item C:\\data -Recurse -Force',
      'echo b > /proc/sysrq-trigger',
    ]) {
      test('destructive: $c', () => expect(a(c).risk, CommandRisk.destructive));
    }

    test('DELETE with WHERE is not destructive', () {
      expect(a('DELETE FROM users WHERE id = 1;').risk, isNot(CommandRisk.destructive));
    });

    for (final c in [
      'cat /etc/shadow',
      'sudo cat /etc/gshadow',
      'cat ~/.ssh/id_ed25519',
      'cat /etc/ssh/ssh_host_ed25519_key',
      'cat ~/.ssh/*',
      'env',
      'printenv',
      'cat .env',
      'cat /srv/app/production.env',
      'docker inspect web',
      'kubectl get secret db -o yaml',
      'kubectl config view --raw',
      'cat /proc/1/environ',
      'cat ~/.aws/credentials',
      'cat ~/.bash_history',
      'git config --list',
      'openssl x509 -in server.key -noout',
      'grep x < /etc/shadow',
    ]) {
      test('reads secrets: $c', () => expect(a(c).readsSecrets, isTrue));
    }

    for (final c in [
      'cat ~/.ssh/id_ed25519.pub',
      'cat ~/.ssh/authorized_keys',
      'cat /etc/ssh/sshd_config',
      'kubectl get secrets',
    ]) {
      test('does not read secrets: $c', () => expect(a(c).readsSecrets, isFalse));
    }
  });

  group('redaction of tokens', () {
    final cases = {
      'AWS_SECRET_ACCESS_KEY=wJalrXUtnFEMI/K7MDENG': 'wJalrXUtnFEMI',
      'export API_TOKEN=abc123xyz': 'abc123xyz',
      'Authorization: Bearer abc.def.ghi': 'abc.def.ghi',
      'authorization: Basic dXNlcjpwYXNz': 'dXNlcjpwYXNz',
      'token eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.c2lnbmF0dXJl': 'eyJzdWIiOiIxMjM0In0',
      'remote: ghp_ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789': 'ghp_ABCDEFGHIJKLMNOPQRSTUVWX',
      'key AKIAIOSFODNN7EXAMPLE used': 'AKIAIOSFODNN7EXAMPLE',
      r'root:$6$saltsalt$hashhashhashhash:19000:0:99999:7:::': 'hashhashhash',
      r'admin:$y$j9T$abc$def:1:::': r'$def',
      '"client_secret": "s3cr3t-value"': 's3cr3t-value',
      'mysql -uroot -pS3cr3tPw mydb': 'S3cr3tPw',
      'mysqldump -u root -p"two words" mydb': 'two words',
      'sshpass -p hunter22 ssh u@h': 'hunter22',
      "sshpass -p'hunter 22' ssh u@h": 'hunter 22',
      'restic --password hunter22 backup': 'hunter22',
      'restic --password=hunter22 backup': 'hunter22',
      'Password for deploy@web.example: hunter22': 'hunter22',
      '[sudo] password for alice: hunter22': 'hunter22',
      'Cookie: session=abc123def; theme=dark': 'abc123def',
      'set-cookie: sid=abc123def; Path=/; HttpOnly': 'abc123def',
      'redis://:hunter22@cache.lan:6379': 'hunter22',
      'https://deploy:pa/ss@git.example.com/repo': 'pa/ss',
      // Split so secret scanners don't take these examples for real keys.
      'key sk_'
              'live_4eC39HqLyjWDarjtT1zdp7dc':
          '4eC39HqLyjWDarjtT1zdp7dc',
      'key sk_'
              'test_4eC39HqLyjWDarjtT1zdp7dc':
          '4eC39HqLyjWDarjtT1zdp7dc',
      'key rk_'
              'live_4eC39HqLyjWDarjtT1zdp7dc':
          '4eC39HqLyjWDarjtT1zdp7dc',
      '//registry.npmjs.org/:_authToken npm_'
              'abcdefghijklmnopqrstuvwxyz0123456789':
          'abcdefghijklmnopqrstuvwxyz',
      'VAULT hvs.'
              'CAESIJlU9JMYEhOPYv4KMseLRDkbTN6Oq0gqhbo':
          'CAESIJlU9JMYEhOPYv4KMseLRDkbTN6Oq0gqhbo',
      'PuTTY-User-Key-File-3: ssh-ed25519\nEncryption: none\nPublic-Lines: 2\nAAAAC3NzaC1lZDI1NTE5\nAAAAIOHX\n'
              'Private-Lines: 1\nAAAAIGVkMjU1MTkAAAAgSECRETLINE\nPrivate-MAC: ab12':
          'SECRETLINE',
      '-----BEGIN PGP PRIVATE KEY BLOCK-----\n\nlQOYBGSECRETLINE\n-----END PGP PRIVATE KEY BLOCK-----': 'SECRETLINE',
      '---- BEGIN SSH2 ENCRYPTED PRIVATE KEY ----\nP2/56wAAAiSECRETLINE\n---- END SSH2 ENCRYPTED PRIVATE KEY ----':
          'SECRETLINE',
      'cut off: -----BEGIN ENCRYPTED PRIVATE KEY-----\nMIIFHzBJBgkqSECRETLINE': 'SECRETLINE',
    };
    cases.forEach((input, secret) {
      test('hides ${input.split(' ').first}', () {
        final out = redact(input);
        expect(out, isNot(contains(secret)));
        expect(out, contains(redactedMarker));
      });
    });

    test('ordinary diagnostics stay readable', () {
      for (final text in [
        'nginx.service - A high performance web server',
        'passive mode enabled',
        'Filesystem Size Used Avail Use% Mounted on',
        'tcp LISTEN 0 511 0.0.0.0:80',
        'mysql -u root -p mydb',
        'mysql -P3306 -h db.lan -p mydb',
        'ssh -p 2222 deploy@web.example',
        'mkdir -p /srv/app && cp -pr a b',
        'sshpass -f ~/.pw ssh u@h',
        'restic --password-file /etc/restic.pw backup',
        'The password for this account is managed elsewhere.',
        "Enter passphrase for key '/home/u/.ssh/id_ed25519':",
        'cookies are disabled in this browser',
        'redis://cache.lan:6379/0',
        'https://example.com:8443/path?x=1',
        'ssh://git@github.com:22/org/repo.git',
        'skip_live_tests disk_live_x npm_config_cache=/tmp hvs.example.com',
        '-----BEGIN PUBLIC KEY-----\nMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE\n-----END PUBLIC KEY-----',
        'Public-Lines: 2',
      ]) {
        expect(redact(text), text);
      }
    });

    test('a private key block ends at its end marker', () {
      final out = redact(
        'before\n-----BEGIN PGP PRIVATE KEY BLOCK-----\nx\n-----END PGP PRIVATE KEY BLOCK-----\nafter',
      );
      expect(out, 'before\n$redactedMarker(private key)\nafter');
    });
  });

  group('local network policy', () {
    bool local(String a) => LocalNetworkPolicy.isLocalAddress(InternetAddress(a));

    test('local addresses', () {
      for (final a in [
        '127.0.0.1',
        '127.8.9.10',
        '10.1.2.3',
        '172.16.0.1',
        '172.31.255.254',
        '192.168.1.20',
        '169.254.10.1',
        '100.64.0.1',
        '100.127.255.254',
        '::1',
        'fe80::1',
        'fd12:3456::1',
        'fc00::1',
        '::ffff:192.168.0.1',
      ]) {
        expect(local(a), isTrue, reason: a);
      }
    });

    test('public and unspecified addresses', () {
      for (final a in [
        '8.8.8.8',
        '172.32.0.1',
        '172.15.255.255',
        '192.169.0.1',
        '100.128.0.1',
        '0.0.0.0',
        '::',
        '2001:4860:4860::8888',
        '::ffff:8.8.8.8',
        'fec0::1',
      ]) {
        expect(local(a), isFalse, reason: a);
      }
    });

    test('names are checked after resolution', () async {
      Future<List<InternetAddress>> fake(String host) async => switch (host) {
        'ollama.lan' => [InternetAddress('192.168.1.5')],
        'mixed.example' => [InternetAddress('10.0.0.2'), InternetAddress('203.0.113.9')],
        _ => throw const SocketException('no such host'),
      };
      expect((await LocalNetworkPolicy.resolveLocal('ollama.lan', lookup: fake)).single.address, '192.168.1.5');
      expect((await LocalNetworkPolicy.resolveLocal('127.0.0.1', lookup: fake)).single.address, '127.0.0.1');
      expect((await LocalNetworkPolicy.resolveLocal('[::1]', lookup: fake)).single.address, '::1');
      await expectLater(
        LocalNetworkPolicy.resolveLocal('mixed.example', lookup: fake),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
      );
      await expectLater(
        LocalNetworkPolicy.resolveLocal('api.example.com', lookup: fake),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.network)),
      );
      await expectLater(
        LocalNetworkPolicy.resolveLocal('8.8.8.8', lookup: fake),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
      );
    });
  });
}
