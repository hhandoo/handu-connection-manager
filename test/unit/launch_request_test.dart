import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/platform/capabilities.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/launch/launch_links.dart';
import 'package:handu_link/features/launch/launch_request.dart';

const id = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';

void main() {
  group('command line', () {
    test('no launch arguments: nothing to do', () {
      expect(LaunchRequestParser.fromArguments(const []), isNull);
      expect(LaunchRequestParser.fromArguments(const ['--verbose', 'x']), isNull);
    });

    test('--open takes an id or a name', () {
      expect(
        LaunchRequestParser.fromArguments(const ['--open', id])!.request,
        const LaunchRequest.byId(LaunchSource.commandLine, LaunchKind.ssh, id),
      );
      expect(
        LaunchRequestParser.fromArguments(['--open=${id.toUpperCase()}'])!.request,
        const LaunchRequest.byId(LaunchSource.commandLine, LaunchKind.ssh, id),
      );
      expect(
        LaunchRequestParser.fromArguments(const ['--open', 'web-1'])!.request,
        const LaunchRequest.byName(LaunchSource.commandLine, 'web-1'),
      );
      expect(
        LaunchRequestParser.fromArguments(const ['--open-name', ' web 1 '])!.request,
        const LaunchRequest.byName(LaunchSource.commandLine, 'web 1'),
      );
      expect(
        LaunchRequestParser.fromArguments(const ['--open-sftp', id])!.request,
        const LaunchRequest.byId(LaunchSource.commandLine, LaunchKind.sftp, id),
      );
    });

    test('refuses what is not one saved connection', () {
      for (final args in [
        ['--open'],
        ['--open='],
        ['--open', '   '],
        ['--open-sftp', 'web-1'],
        ['--open', 'a' * 101],
        ['--open', 'web\x1b[31m'],
        ['--open', 'web\u202e1'],
        ['--open', 'web-1', '--open', 'web-2'],
        ['--open', 'web-1', 'handulink://open/ssh/$id'],
        ['--open', 'handulink://open/ssh/$id'],
      ]) {
        final r = LaunchRequestParser.fromArguments(args);
        expect(r, isNotNull, reason: '$args');
        expect(r!.ok, isFalse, reason: '$args');
        expect(r.error, isNotEmpty);
      }
    });

    test('a bare link argument (from the desktop launcher) is read as a link', () {
      expect(
        LaunchRequestParser.fromArguments(['handulink://open/ssh/$id'])!.request,
        const LaunchRequest.byId(LaunchSource.url, LaunchKind.ssh, id),
      );
    });
  });

  group('links', () {
    test('accepts open/ssh and open/sftp with a UUID', () {
      expect(
        LaunchRequestParser.parseUrl('handulink://open/ssh/$id').request,
        const LaunchRequest.byId(LaunchSource.url, LaunchKind.ssh, id),
      );
      expect(
        LaunchRequestParser.parseUrl('HANDULINK://OPEN/SFTP/${id.toUpperCase()}').request,
        const LaunchRequest.byId(LaunchSource.url, LaunchKind.sftp, id),
      );
    });

    test('rejection table', () {
      for (final link in [
        '',
        'handulink:',
        'handulink:open/ssh/$id',
        'handulink:///ssh/$id',
        'handulink://example.com/ssh/$id',
        'handulink://open.example.com/ssh/$id',
        'handulink://user@open/ssh/$id',
        'handulink://open:22/ssh/$id',
        'handulink://open/ssh/$id?cmd=rm%20-rf',
        'handulink://open/ssh/$id?host=evil.example',
        'handulink://open/ssh/$id#x',
        'handulink://open/ssh/$id/',
        'handulink://open/ssh/$id/extra',
        'handulink://open/ssh',
        'handulink://open/telnet/$id',
        'handulink://open/ssh/web-1',
        'handulink://open/ssh/${id.substring(1)}',
        'handulink://open/ssh/${id}0',
        'handulink://open/ssh/%33f2504e0-4f89-41d3-9a0c-0305e82c3301',
        'handulink://open/%73sh/$id',
        'handulink://%6fpen/ssh/$id',
        'handulink://open/ssh/$id\n',
        'handulink://open/ssh/ $id',
        'handulink://open\\ssh\\$id',
        'handulink://open/ssh/$id${'/a' * 200}',
        'ssh://open/ssh/$id',
        'http://open/ssh/$id',
        'handulinks://open/ssh/$id',
        'javascript:alert(1)',
        'handulink://open/ssh/$id\u202e',
      ]) {
        final r = LaunchRequestParser.parseUrl(link);
        expect(r.ok, isFalse, reason: link);
      }
    });

    test('linkFor round-trips', () {
      final link = LaunchRequestParser.linkFor(LaunchKind.sftp, id);
      expect(link, 'handulink://open/sftp/$id');
      expect(LaunchRequestParser.parseUrl(link).request!.id, id);
    });
  });

  group('resolveLaunch', () {
    final now = DateTime(2026);
    ConnectionProfile conn(String id, String name) =>
        ConnectionProfile(id: id, name: name, host: 'h', username: 'u', createdAt: now, updatedAt: now);
    final all = [conn(id, 'web-1'), conn('b', 'Web-2'), conn('c', 'dup'), conn('d', 'DUP')];
    Future<LaunchTarget> resolve(LaunchRequest r) =>
        resolveLaunch(r, connections: () async => all, sftp: () async => const []);

    test('finds by id and by name, ignoring case', () async {
      expect(
        ((await resolve(
          const LaunchRequest.byId(LaunchSource.url, LaunchKind.ssh, id),
        )) as SshLaunchTarget).profile.name,
        'web-1',
      );
      expect(
        ((await resolve(const LaunchRequest.byName(LaunchSource.commandLine, 'web-2'))) as SshLaunchTarget).profile.id,
        'b',
      );
    });

    test('refuses unknown and ambiguous names, and unknown ids', () async {
      await expectLater(
        resolve(const LaunchRequest.byName(LaunchSource.commandLine, 'nope')),
        throwsA(isA<LaunchRefusal>()),
      );
      await expectLater(
        resolve(const LaunchRequest.byName(LaunchSource.commandLine, 'dup')),
        throwsA(isA<LaunchRefusal>().having((e) => e.message, 'message', contains('2 saved connections'))),
      );
      await expectLater(
        resolve(const LaunchRequest.byId(LaunchSource.url, LaunchKind.sftp, id)),
        throwsA(isA<LaunchRefusal>()),
      );
    });
  });

  test('the command line quotes the program', () {
    expect(
      launchCommandLine(id, executable: "/opt/it's/handu_link", os: HostOs.linux),
      "'/opt/it'\\''s/handu_link' --open $id",
    );
    expect(
      launchCommandLine(
        id,
        kind: LaunchKind.sftp,
        executable: r'C:\Program Files\handuLINK\handu_link.exe',
        os: HostOs.windows,
      ),
      '"C:\\Program Files\\handuLINK\\handu_link.exe" --open-sftp $id',
    );
  });
}
