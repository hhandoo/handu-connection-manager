// Keeps docs/NETWORK_OPERATIONS.md complete: every network, URL and process
// API used in lib/ must be listed there with its call count, and nothing
// listed may be missing from the code.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// APIs that open or accept connections, resolve names, open URLs or start
/// programs. The look-behind keeps `Socket.connect` from matching inside
/// `SSHSocket.connect` or `SecureSocket.connect`.
final _apis = <String, RegExp>{
  'Socket.connect': RegExp(r'(?<![A-Za-z_])Socket\.connect\b'),
  'Socket.startConnect': RegExp(r'(?<![A-Za-z_])Socket\.startConnect\b'),
  'SecureSocket.connect': RegExp(r'(?<![A-Za-z_])SecureSocket\.(connect|startConnect|secure)\b'),
  'RawSocket.connect': RegExp(r'(?<![A-Za-z_])Raw(Secure)?Socket\.(connect|startConnect)\b'),
  'ServerSocket.bind': RegExp(r'(?<![A-Za-z_])(Raw|Secure)?ServerSocket\.bind\b'),
  'HttpServer.bind': RegExp(r'(?<![A-Za-z_])HttpServer\.bind(Secure)?\b'),
  'RawDatagramSocket.bind': RegExp(r'(?<![A-Za-z_])RawDatagramSocket\.bind\b'),
  'HttpClient': RegExp(r'(?<![A-Za-z_])HttpClient(\(|\.new\b)'),
  'WebSocket.connect': RegExp(r'(?<![A-Za-z_])WebSocket\.connect\b'),
  'SSHSocket.connect': RegExp(r'(?<![A-Za-z_])SSHSocket\.connect\b'),
  'InternetAddress.lookup': RegExp(r'(?<![A-Za-z_])InternetAddress\.(lookup|reverse)\b'),
  'launchUrl': RegExp(r'(?<![A-Za-z_.])launchUrl(String)?\b'),
  'Process.run': RegExp(r'(?<![A-Za-z_])Process\.run(Sync)?\b'),
  'Process.start': RegExp(r'(?<![A-Za-z_])Process\.start\b'),
};

/// Packages that would send data to a third party.
const _forbiddenPackages = [
  'sentry',
  'firebase',
  'posthog',
  'mixpanel',
  'amplitude',
  'google_analytics',
  'datadog',
  'bugsnag',
  'instabug',
  'newrelic',
  'appcenter',
  'segment',
  'launchdarkly',
  'flagsmith',
  'countly',
  'matomo',
  'umeng',
  'appsflyer',
  'adjust_sdk',
  'openai',
  'anthropic',
  'google_generative_ai',
  'firebase_vertexai',
];

Map<String, int> _scanCode() {
  final found = <String, int>{};
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'));
  for (final file in files) {
    final path = file.path.replaceAll(r'\', '/');
    for (final line in file.readAsLinesSync()) {
      final code = line.trimLeft();
      if (code.startsWith('//') || code.startsWith('*')) continue;
      for (final MapEntry(key: api, value: re) in _apis.entries) {
        final n = re.allMatches(line).length;
        if (n > 0) found['$path|$api'] = (found['$path|$api'] ?? 0) + n;
      }
    }
  }
  return found;
}

Map<String, int> _readInventory() {
  final doc = File('docs/NETWORK_OPERATIONS.md').readAsStringSync();
  final section = doc.split('## Inventory').last.split('\n## ').first;
  final rows = <String, int>{};
  final row = RegExp(r'^\|\s*`([^`]+)`\s*\|\s*`([^`]+)`\s*\|\s*(\d+)\s*\|');
  for (final line in section.split('\n')) {
    final m = row.firstMatch(line);
    if (m == null) continue;
    final key = '${m.group(1)}|${m.group(2)}';
    expect(rows.containsKey(key), isFalse, reason: 'Listed twice: $key');
    rows[key] = int.parse(m.group(3)!);
  }
  return rows;
}

void main() {
  test('every network and process call is listed in docs/NETWORK_OPERATIONS.md', () {
    final code = _scanCode();
    final listed = _readInventory();
    final missing = {
      for (final e in code.entries)
        if (listed[e.key] != e.value) e.key: 'code has ${e.value}, inventory has ${listed[e.key] ?? 0}',
    };
    final stale = [
      for (final k in listed.keys)
        if (!code.containsKey(k)) k,
    ];
    expect(
      missing,
      isEmpty,
      reason:
          'Add or correct these rows in docs/NETWORK_OPERATIONS.md (file|API: counts). '
          'Every outbound operation must be started by the user or by an option they enabled.',
    );
    expect(stale, isEmpty, reason: 'These rows no longer match the code; remove or move them.');
  });

  test('the inventory is not empty (the scanner works)', () {
    expect(_scanCode().keys, contains('lib/features/ssh/ssh_connector.dart|SSHSocket.connect'));
  });

  test('no analytics, crash reporting, tracking or hosted AI packages', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final lock = File('pubspec.lock').readAsStringSync();
    for (final name in _forbiddenPackages) {
      final dependency = RegExp('^\\s+$name[a-z0-9_]*:', multiLine: true);
      expect(dependency.hasMatch(pubspec), isFalse, reason: 'pubspec.yaml depends on a "$name" package');
      expect(dependency.hasMatch(lock), isFalse, reason: 'pubspec.lock contains a "$name" package');
    }
  });

  test('no fixed remote host is contacted from code', () {
    // URLs in lib/ are allowed only as links the user opens, as documentation
    // or as defaults on this computer (localhost).
    final allowedHosts = {'github.com', 'localhost', '127.0.0.1', 'www.w3.org', 'example.com'};
    final url = RegExp(r'''https?://([A-Za-z0-9.-]+)''');
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.endsWith('.g.dart')) continue;
      for (final m in url.allMatches(file.readAsStringSync())) {
        final host = m.group(1)!.toLowerCase();
        if (!allowedHosts.any((h) => host == h || host.endsWith('.$h'))) offenders.add('${file.path}: $host');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'A URL in the code points at a remote host. If it is only a link the user '
          'clicks, add its host here and explain it in docs/NETWORK_OPERATIONS.md.',
    );
  });
}
