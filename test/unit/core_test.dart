import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/logging/app_logger.dart';
import 'package:handu_link/core/security/redaction.dart';
import 'package:handu_link/core/utilities/format.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/snippet_template.dart';
import 'package:handu_link/features/connections/ui/quick_connect.dart';
import 'package:handu_link/features/terminal/workspace_model.dart';

void main() {
  group('redaction', () {
    const secrets = ['hunter2', 'two words', 'b3BlbnNzaC1rZXk'];
    for (final input in [
      'password=hunter2',
      'Passphrase: hunter2 rest',
      '{"password": "two words", "port": 22}',
      "pwd='two words'",
      'sftp://me:hunter2@host/path',
      '-----BEGIN OPENSSH PRIVATE KEY-----\nb3BlbnNzaC1rZXk\n-----END OPENSSH PRIVATE KEY-----',
      'cut off: -----BEGIN RSA PRIVATE KEY-----\nb3BlbnNzaC1rZXk',
    ]) {
      test('hides secrets in ${input.split('\n').first}', () {
        final out = redact(input);
        for (final s in secrets) {
          expect(out, isNot(contains(s)));
        }
        expect(out, contains(redactedMarker));
      });
    }

    test('keeps ordinary text', () {
      const text = 'Connecting to web.example.com:22 as deploy';
      expect(redact(text), text);
    });

    test('long runs of text take little time', () {
      // Each took seconds at 20 KB when patterns could look arbitrarily far.
      final watch = Stopwatch()..start();
      for (final text in ['x' * 100000, 'a.' * 50000, 'token_' * 17000, '0123456789abcdef' * 6000, 'sftp://' * 15000]) {
        redact(text);
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('bounded patterns still find the usual secrets', () {
      for (final input in [
        'DB_PASSWORD_FOR_THE_PRODUCTION_REPLICA_READONLY_USER=hunter2',
        'see git+ssh://deploy:hunter2@git.example.com/repo.git',
        '${'a' * 200}sftp://me:hunter2@host',
      ]) {
        expect(redact(input), isNot(contains('hunter2')), reason: input);
      }
    });

    test('known values are removed wherever they appear', () {
      expect(redactKnown('server echoed hunter2!', ['hunter2', null, 'ab']), isNot(contains('hunter2')));
    });

    test('exceptions and the log buffer are redacted', () {
      expect(AppException(FailureKind.unknown, 'password=hunter2').message, isNot(contains('hunter2')));
      AppLogging.init();
      AppLogging.clear();
      Logger('t')
        ..event('login', {
          'password': 'hunter2',
          'userToken': 'hunter2',
          'host': 'h',
          'list': ['password=hunter2'],
        })
        ..warn('failed password=hunter2', error: 'passphrase: hunter2');
      final text = AppLogging.exportText();
      expect(text, isNot(contains('hunter2')));
      expect(text, contains('host'));
    });
  });

  group('snippets', () {
    test('placeholders are unique, ordered, with defaults', () {
      const c = 'ssh {{ user:root }}@{{host}} && echo {{host}} {{not valid}}';
      expect(SnippetTemplate.placeholders(c).map((p) => '${p.name}=${p.defaultValue}'), ['user=root', 'host=']);
      expect(SnippetTemplate.render(c, {'host': 'h'}), 'ssh root@h && echo h {{not valid}}');
    });

    test('a value that looks like a placeholder is not expanded again', () {
      expect(SnippetTemplate.render('{{a}} {{b}}', {'a': '{{b}}', 'b': 'x'}), '{{b}} x');
    });

    for (final c in [
      'rm -rf /tmp/x',
      'sudo rm -r -f x',
      'dd if=a of=/dev/sda',
      'DROP TABLE users',
      'reboot',
      'git push origin main --force',
      'kubectl delete pod x',
    ]) {
      test('flags "$c"', () => expect(SnippetTemplate.destructiveReasons(c), isNotEmpty));
    }
    for (final c in ['ls -la', 'rm file.txt', 'df -h', 'git push', 'echo format', 'systemctl status nginx']) {
      test('does not flag "$c"', () => expect(SnippetTemplate.destructiveReasons(c), isEmpty));
    }
  });

  test('quick connect address parsing', () {
    String? f(String s) {
      final r = parseAddress(s);
      return r == null ? null : '${r.user}|${r.host}|${r.port}';
    }

    expect(f('me@host:2222'), 'me|host|2222');
    expect(f('ssh me@host'), 'me|host|null');
    expect(f('host'), 'null|host|null');
    expect(f('a@b@host'), 'a@b|host|null');
    expect(f('[::1]:2200'), 'null|::1|2200');
    expect(f('me@fe80::1'), 'me|fe80::1|null');
    for (final bad in ['', '  ', 'host:abc', 'host:0', 'host:70000', 'two words', '[::1']) {
      expect(f(bad), isNull, reason: bad);
    }
  });

  group('settings', () {
    test('round trip', () {
      const s = AppSettings(
        themePreference: ThemePreference.light,
        defaultPort: 2200,
        hostKeyPolicy: HostKeyPolicy.strict,
        autoLockMinutes: 3,
      );
      expect(AppSettings.fromJson(s.toJson()).toJson(), s.toJson());
    });
    test('unknown and out-of-range values fall back safely', () {
      final s = AppSettings.fromJson({
        'hostKeyPolicy': 'trust-everything',
        'defaultPort': 99999,
        'autoLockMinutes': -5,
        'accent': 7,
      });
      expect(s.hostKeyPolicy, const AppSettings().hostKeyPolicy);
      expect(s.defaultPort, 65535);
      expect(s.autoLockMinutes, 1);
    });
    test('watched servers and the monitor interval survive a round trip, within their limits', () {
      const watched = AppSettings(monitoredServers: ['a', 'b'], monitorIntervalSeconds: 10);
      final back = AppSettings.fromJson(watched.toJson());
      expect(back.monitoredServers, ['a', 'b']);
      expect(back.monitorIntervalSeconds, 10);

      // A settings file edited by hand cannot make the monitor poll every
      // millisecond or watch every server.
      final edited = AppSettings.fromJson({
        'monitoredServers': ['a', 'a', 7, null, for (var i = 0; i < 20; i++) 'server-$i'],
        'monitorIntervalSeconds': 0,
      });
      expect(edited.monitoredServers, hasLength(AppSettings.maxMonitoredServers));
      expect(edited.monitoredServers.take(2), ['a', 'server-0']);
      expect(edited.monitorIntervalSeconds, 2);
      expect(AppSettings.fromJson({'monitorIntervalSeconds': 86400}).monitorIntervalSeconds, 300);
      expect(AppSettings.fromJson({'monitoredServers': 'all'}).monitoredServers, isEmpty);
    });
  });

  group('pane tree', () {
    const a = PaneLeaf('pa', 'a', profileId: 'p1');
    final ab = PaneTree.split(a, 'a', const PaneLeaf('pb', 'b'), SplitAxis.values.first, 's1');
    final abc = PaneTree.split(ab, 'b', const PaneLeaf('pc', 'c'), SplitAxis.values.last, 's2');
    List<String> ids(PaneNode n) => PaneTree.leaves(n).map((l) => l.sessionId).toList();

    test('split, remove and collapse', () {
      expect(ids(abc), ['a', 'b', 'c']);
      expect(ids(PaneTree.remove(abc, 'b')!), ['a', 'c']);
      expect(PaneTree.remove(PaneTree.remove(abc, 'b')!, 'c'), isA<PaneLeaf>());
      expect(PaneTree.remove(a, 'a'), isNull);
    });
    test('neighbours wrap around', () {
      expect(PaneTree.neighbour(abc, 'c'), 'a');
      expect(PaneTree.neighbour(abc, 'a', forward: false), 'c');
    });
    test('ratio is clamped and JSON round-trips; bad JSON is rejected', () {
      final r = PaneTree.setRatio(abc, 's1', 5) as PaneSplit;
      expect(r.ratio, 0.9);
      expect(PaneNode.fromJson(r.toJson())!.toJson(), r.toJson());
      expect(PaneNode.fromJson({'type': 'nonsense'}), isNull);
      expect(PaneNode.fromJson(null), isNull);
    });
  });

  test('group tree survives cycles', () {
    final t = GroupTree(const [
      ConnectionGroup(id: 'a', name: 'A', parentId: 'b'),
      ConnectionGroup(id: 'b', name: 'B', parentId: 'a'),
      ConnectionGroup(id: 'c', name: 'C'),
      ConnectionGroup(id: 'd', name: 'D', parentId: 'c'),
    ]);
    expect(t.path('d'), 'C / D');
    expect(t.ancestors('a'), hasLength(2));
    expect(t.wouldCycle('c', 'd'), isTrue);
    expect(t.wouldCycle('d', 'c'), isFalse);
    expect(t.descendants('c'), {'d'});
  });

  test('printable text: no control characters, nothing that reorders what is shown', () {
    final esc = String.fromCharCode(0x1b), rlo = String.fromCharCode(0x202e), lri = String.fromCharCode(0x2066);
    expect(printable('a\nb\tc$esc[2Jd'), 'a?b?c?[2Jd');
    expect(printable('invoice${rlo}gpj.exe'), 'invoice?gpj.exe');
    expect(printable('x${lri}y', replacement: ' '), 'x y');
    expect(printable('Grüße, 東京 — ok'), 'Grüße, 東京 — ok');
  });

  test('formatting', () {
    expect(formatBytes(1023), '1023 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatOctal(0x81A4), '644');
    expect(formatPermissions(0x1ED), 'rwxr-xr-x');
    expect(formatDuration(const Duration(minutes: 61)), '1h 1m');
  });

  test('plural', () {
    expect(plural(1, 'connection'), '1 connection');
    expect(plural(3, 'connection'), '3 connections');
    expect(plural(0, 'file'), '0 files');
    expect(plural(-1, 'file'), '-1 files');
    expect(plural(1, 'entry', 'entries'), '1 entry');
    expect(plural(2, 'entry', 'entries'), '2 entries');
    expect(plural(5, 'address', 'addresses'), '5 addresses');
  });

  test('home folder shortened to ~ in a report', () {
    expect(homeShortened('/home/ana/.local/share/app/db.sqlite', '/home/ana'), '~/.local/share/app/db.sqlite');
    expect(homeShortened('/home/ana/x', '/home/ana/'), '~/x');
    expect(homeShortened('/home/ana', '/home/ana'), '~');
    expect(homeShortened('/home/anabel/x', '/home/ana'), '/home/anabel/x', reason: 'only a whole folder name');
    expect(homeShortened('/var/lib/x', '/home/ana'), '/var/lib/x');
    expect(homeShortened('/var/lib/x', '/'), '/var/lib/x', reason: 'a root home is not shortened');
    expect(homeShortened('/var/lib/x', null), '/var/lib/x');
    expect(homeShortened('/var/lib/x', ''), '/var/lib/x');
    expect(homeShortened(r'c:\users\Ana\AppData\db.sqlite', r'C:\Users\Ana', windows: true), r'~\AppData\db.sqlite');
    expect(homeShortened(r'C:\Users\Anabel\x', r'C:\Users\Ana', windows: true), r'C:\Users\Anabel\x');
    expect(homeShortened(r'C:\x', 'C:\\', windows: true), r'C:\x');
  });
}
