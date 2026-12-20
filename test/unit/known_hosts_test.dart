import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/known_hosts.dart';

void main() {
  const ed = 'AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl';

  KnownHost entry(String pattern, {String type = 'ssh-ed25519', String fp = 'SHA256:A', bool revoked = false}) =>
      KnownHost(
        id: '$pattern$type$fp',
        hostPattern: pattern,
        keyType: type,
        fingerprint: fp,
        revoked: revoked,
        createdAt: DateTime(2026),
      );

  HostKeyStatus check(
    List<KnownHost> store, {
    String host = 'h',
    int port = 22,
    String alg = 'ssh-ed25519',
    String fp = 'SHA256:A',
  }) => KnownHostsMatcher.check(store, host, port, alg, fp).status;

  test('pattern matching: ports, case, wildcard, negation, lists', () {
    bool m(String p, String h, [int port = 22]) => KnownHostsMatcher.matches(p, h, port);
    expect(m('Example.com', 'example.COM'), isTrue);
    expect(m('example.com', 'example.com', 2222), isFalse, reason: 'a key for port 22 does not cover other ports');
    expect(m('[example.com]:2222', 'example.com', 2222), isTrue);
    expect(m('a,b,10.0.0.*', '10.0.0.7'), isTrue);
    expect(m('*.example.com,!bad.example.com', 'bad.example.com'), isFalse);
    expect(m('*.example.com', 'example.com'), isFalse);
    expect(m('exampleXcom', 'example.com'), isFalse);
  });

  test('hashed entries', () {
    final salt = List<int>.generate(20, (i) => i);
    final mac = Hmac(sha1, salt).convert(utf8.encode('[secret.host]:2022')).bytes;
    final pattern = '|1|${base64.encode(salt)}|${base64.encode(mac)}';
    expect(KnownHostsMatcher.matches(pattern, 'secret.host', 2022), isTrue);
    expect(KnownHostsMatcher.matches(pattern, 'secret.host', 22), isFalse);
    expect(KnownHostsMatcher.matches('|1|not base64|x', 'secret.host', 22), isFalse);
  });

  test('classification', () {
    expect(check(const []), HostKeyStatus.unknown);
    expect(check([entry('h')]), HostKeyStatus.trusted);
    expect(check([entry('h')], fp: 'SHA256:B'), HostKeyStatus.changed);
    expect(check([entry('h')], alg: 'ecdsa-sha2-nistp256', fp: 'SHA256:B'), HostKeyStatus.newKeyType);
    expect(check([entry('h', type: 'ssh-rsa')], alg: 'rsa-sha2-512'), HostKeyStatus.trusted);
    expect(check([entry('h', revoked: true)]), HostKeyStatus.revoked);
    expect(
      check([entry('other', revoked: true), entry('h')]),
      HostKeyStatus.revoked,
      reason: 'a revoked key is bad on any host',
    );
  });

  test('literal hosts: only a plain name or address can become a trusted pattern', () {
    for (final ok in ['example.com', 'Host-1', 'my_box', '10.0.0.1', '2001:db8::1', 'fe80::1%eth0']) {
      expect(KnownHostsMatcher.isLiteralHost(ok), isTrue, reason: ok);
    }
    for (final bad in ['', '*', '*,x.attacker.tld', 'a?', '!x', 'a,b', '[x]:2222', '|1|abc|def', 'a b', 'a\tb', '#x']) {
      expect(KnownHostsMatcher.isLiteralHost(bad), isFalse, reason: bad);
    }
  });

  test('exact patterns stand for one host only', () {
    expect(KnownHostsMatcher.isExactPattern('H.example', 'h.example'), isTrue);
    expect(KnownHostsMatcher.isExactPattern('[h.example]:2222', '[h.example]:2222'), isTrue);
    expect(KnownHostsMatcher.isExactPattern('|1|c2FsdA==|aGFzaA==', 'h.example'), isTrue);
    expect(KnownHostsMatcher.isExactPattern('h.example,other', 'h.example'), isFalse);
    expect(KnownHostsMatcher.isExactPattern('*.example', 'h.example'), isFalse);
  });

  test('trusted key types of a host ignore other hosts and revoked keys', () {
    final store = [
      entry('h', type: 'ssh-rsa'),
      entry('*.corp,h', type: 'ecdsa-sha2-nistp256'),
      entry('h', type: 'ssh-ed25519', revoked: true),
      entry('other', type: 'ecdsa-sha2-nistp384'),
      entry('[h]:2222', type: 'ecdsa-sha2-nistp521'),
    ];
    expect(KnownHostsMatcher.trustedKeyTypes(store, 'h', 22), {'ssh-rsa', 'ecdsa-sha2-nistp256'});
    expect(KnownHostsMatcher.trustedKeyTypes(store, 'h', 2222), {'ecdsa-sha2-nistp521'});
    expect(KnownHostsMatcher.trustedKeyTypes(store, 'nobody', 22), isEmpty);
  });

  test('file parsing reports what it skips', () {
    final r = KnownHostsParser.parse(
      '# comment\n\nh1,h2 ssh-ed25519 $ed note here\n@revoked h3 ssh-ed25519 $ed\n@cert-authority *.x ssh-ed25519 $ed\nbroken line\nh4 ssh-ed25519 %%%\n',
    );
    expect(r.entries, hasLength(2));
    expect(r.entries.first.hostPattern, 'h1,h2');
    expect(r.entries.first.comment, 'note here');
    expect(r.entries.first.fingerprint, 'SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU');
    expect(r.entries.last.revoked, isTrue);
    expect(r.skipped, hasLength(3));
  });
}
