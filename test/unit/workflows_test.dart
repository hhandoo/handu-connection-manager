// The rules for the GitHub Actions workflows in .github/workflows:
// - only main publishes releases (release.yml), and nothing runs on its own
//   for pushes to other branches, tags or pull requests;
// - build-check.yml, which tests and builds any branch before it reaches
//   main, runs only when started by hand and publishes nothing.
// See docs/RELEASING.md.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _dir = '.github/workflows';

String _text(String name) => File('$_dir/$name').readAsStringSync().replaceAll('\r\n', '\n');

YamlMap _load(String name) => loadYaml(_text(name)) as YamlMap;

/// The `on:` section as a map: event name -> its settings (null when none).
Map<String, Object?> _triggers(YamlMap workflow) {
  final on = workflow['on'];
  if (on is String) return {on: null};
  if (on is YamlList) return {for (final e in on) e as String: null};
  return {for (final e in (on as YamlMap).entries) e.key as String: e.value};
}

List<YamlMap> _steps(YamlMap job) => [for (final s in (job['steps'] as YamlList? ?? YamlList())) s as YamlMap];

Map<String, YamlMap> _jobs(YamlMap workflow) => {
  for (final e in (workflow['jobs'] as YamlMap).entries) e.key as String: e.value as YamlMap,
};

/// Action name -> the commit SHAs a workflow pins it to.
Map<String, Set<String>> _pins(String text) {
  final pins = <String, Set<String>>{};
  for (final m in RegExp(r'uses:\s*([^@\s]+)@([0-9a-f]{40})', multiLine: true).allMatches(text)) {
    pins.putIfAbsent(m.group(1)!, () => {}).add(m.group(2)!);
  }
  return pins;
}

/// Jobs whose `if:` limits them to main.
bool _mainOnly(Object? condition) => condition is String && condition.contains("github.ref == 'refs/heads/main'");

void main() {
  test('the workflows are the four known ones', () {
    final names = Directory(_dir).listSync().map((e) => e.uri.pathSegments.last).toSet();
    // A new workflow needs a look at its triggers and a rule here.
    expect(names, {'build-check.yml', 'ci.yml', 'release.yml', 'security.yml'});
  });

  group('no workflow runs for pull requests or for pushes to other branches', () {
    for (final name in ['build-check.yml', 'ci.yml', 'release.yml', 'security.yml']) {
      test(name, () {
        final triggers = _triggers(_load(name));
        for (final event in ['pull_request', 'pull_request_target', 'pull_request_review', 'issue_comment']) {
          expect(triggers, isNot(contains(event)));
        }
        expect(triggers, isNot(contains('workflow_run')));
        if (triggers.containsKey('push')) {
          final push = triggers['push']! as YamlMap;
          expect(push['branches'], ['main']);
          expect(push.keys, isNot(contains('tags')));
          expect(push.keys, isNot(contains('branches-ignore')));
        }
        if (triggers.containsKey('schedule')) {
          // Schedules run on the default branch, main; only the security scan has one.
          expect(name, 'security.yml');
        }
      });
    }
  });

  test('ci.yml only runs when another workflow calls it', () {
    expect(_triggers(_load('ci.yml')).keys, ['workflow_call']);
    // Only release.yml calls it.
    for (final name in ['build-check.yml', 'security.yml']) {
      expect(_text(name), isNot(contains('uses: ./.github/workflows/')));
    }
    expect(_text('release.yml'), contains('uses: ./.github/workflows/ci.yml'));
  });

  group('release.yml', () {
    final workflow = _load('release.yml');
    final jobs = _jobs(workflow);

    test('runs only for pushes to main and by hand', () {
      final triggers = _triggers(workflow);
      expect(triggers.keys.toSet(), {'push', 'workflow_dispatch'});
      expect((triggers['push']! as YamlMap)['branches'], ['main']);
    });

    test('every job waits for the version job, which runs only on main', () {
      expect(_mainOnly(jobs['version']!['if']), isTrue);
      expect(_text('release.yml'), contains('if [ "\$GITHUB_REF" != refs/heads/main ]'));
      // Every other job depends, directly or through others, on the version job.
      bool reaches(String job, Set<String> seen) {
        if (job == 'version') return true;
        if (!seen.add(job)) return false;
        final needs = jobs[job]!['needs'];
        final list = needs is String ? [needs] : [...?(needs as YamlList?)?.cast<String>()];
        return list.any((n) => reaches(n, seen));
      }

      for (final job in jobs.keys) {
        expect(reaches(job, {}), isTrue, reason: '$job does not wait for the version check');
      }
    });

    test('the only workflow that writes to the repository or signs', () {
      final permissions = workflow['permissions'] as YamlMap;
      expect(permissions.entries.map((e) => '${e.key}: ${e.value}'), ['contents: read']);
      expect((jobs['publish']!['permissions'] as YamlMap)['contents'], 'write');
    });
  });

  group('security.yml', () {
    test('every job runs only on main', () {
      for (final job in _jobs(_load('security.yml')).entries) {
        expect(_mainOnly(job.value['if']), isTrue, reason: job.key);
      }
    });
  });

  group('build-check.yml', () {
    final text = _text('build-check.yml');
    final workflow = _load('build-check.yml');
    final jobs = _jobs(workflow);

    test('runs only when started by hand, with an optional ref', () {
      final triggers = _triggers(workflow);
      expect(triggers.keys, ['workflow_dispatch']);
      final inputs = (triggers['workflow_dispatch']! as YamlMap)['inputs'] as YamlMap;
      expect(inputs.keys, ['ref']);
      expect((inputs['ref'] as YamlMap)['required'], isFalse);
      expect((inputs['ref'] as YamlMap)['type'], 'string');
    });

    test('can only read the repository, and uses no secret or environment', () {
      final permissions = workflow['permissions'] as YamlMap;
      expect(permissions.entries.map((e) => '${e.key}: ${e.value}'), ['contents: read']);
      for (final job in jobs.entries) {
        expect(job.value.keys, isNot(contains('permissions')), reason: job.key);
        expect(job.value.keys, isNot(contains('environment')), reason: job.key);
        expect(job.value.keys, isNot(contains('secrets')), reason: job.key);
        expect(job.value.keys, isNot(contains('uses')), reason: '${job.key} calls another workflow');
      }
      expect(text, isNot(contains('secrets.')));
      expect(text, isNot(contains('secrets:')));
      expect(text, isNot(contains('github.token')));
      expect(text, isNot(contains('GITHUB_TOKEN')));
      expect(text, isNot(contains('GH_TOKEN')));
      expect(text, isNot(contains('id-token')));
    });

    test('never signs with the release key', () {
      expect(text, isNot(contains('key.properties')));
      expect(text, isNot(contains('REQUIRE_RELEASE_KEY')));
      expect(text, isNot(contains('KEYSTORE')));
    });

    test('publishes nothing: no release, tag, page, push, attestation or deployment', () {
      const allowedActions = {
        'actions/checkout',
        'actions/upload-artifact',
        'actions/cache',
        'actions/setup-java',
        'subosito/flutter-action',
      };
      for (final job in jobs.entries) {
        for (final step in _steps(job.value)) {
          final uses = step['uses'] as String?;
          if (uses != null) expect(allowedActions, contains(uses.split('@').first), reason: '${job.key}: $uses');
          final run = step['run'] as String? ?? '';
          for (final forbidden in [
            RegExp(r'\bgh\s'),
            RegExp(r'\bgit\s+(push|tag)\b'),
            RegExp(r'api\.github\.com'),
            RegExp(r'\bcurl\b[^\n]*-X\s*(POST|PUT|PATCH|DELETE)'),
            // `--release` builds and build\...\Release folders are fine; a release step is not.
            RegExp(r'(?<![-\w\\/])(release|deploy|publish)\b(?![\\/])', caseSensitive: false),
          ]) {
            expect(run, isNot(matches(forbidden)), reason: '${job.key}: ${step['name'] ?? run}');
          }
        }
      }
      // Without the comments, which may explain what the workflow does not do.
      final code = text.split('\n').where((l) => !RegExp(r'^\s*#').hasMatch(l)).join('\n');
      for (final word in ['download-artifact', 'attest', 'pages', 'deploy', 'gh release', 'contents: write']) {
        expect(code, isNot(contains(word)));
      }
    });

    test('keeps only logs and test results, for a few days', () {
      var uploads = 0;
      for (final job in jobs.entries) {
        for (final step in _steps(job.value)) {
          if (!(step['uses'] as String? ?? '').startsWith('actions/upload-artifact@')) continue;
          uploads++;
          final settings = step['with'] as YamlMap;
          expect(settings['retention-days'], lessThanOrEqualTo(7), reason: job.key);
          final paths = (settings['path'] as String).split('\n').map((p) => p.trim()).where((p) => p.isNotEmpty);
          expect(paths, everyElement(isIn(['logs/', 'test-results/'])), reason: job.key);
          expect(step['if'], 'always()', reason: 'keep the logs of a failed ${job.key} too');
        }
      }
      expect(uploads, jobs.length, reason: 'every job keeps its logs');
    });

    test('builds every system the release builds', () {
      final release = _jobs(_load('ci.yml')).keys.where((j) => j.startsWith('build-')).toSet();
      expect(release, {'build-linux', 'build-windows', 'build-macos', 'build-android'});
      expect(jobs.keys.where((j) => j.startsWith('build-')).toSet(), release);
      expect(jobs.keys, contains('test'));
      for (final command in [
        'flutter analyze',
        'dart format --output=none --set-exit-if-changed',
        'flutter test',
        'flutter build linux --release',
        'tool/package_linux.sh',
        'flutter build windows --release',
        'handu_link.iss',
        'flutter build macos --release',
        'tool/package_macos.sh',
        'tool/build_android.sh',
        'tool/package_android.sh',
      ]) {
        expect(text, contains(command));
      }
      expect(jobs['build-linux']!['container'], (_jobs(_load('ci.yml'))['build-linux']!)['container']);
    });

    test('checks out the chosen ref without keeping the token', () {
      var checkouts = 0;
      for (final job in jobs.entries) {
        for (final step in _steps(job.value)) {
          if (!(step['uses'] as String? ?? '').startsWith('actions/checkout@')) continue;
          checkouts++;
          final settings = step['with'] as YamlMap;
          expect(settings['ref'], r'${{ inputs.ref }}', reason: job.key);
          expect(settings['persist-credentials'], isFalse, reason: job.key);
        }
      }
      expect(checkouts, jobs.length);
      // The input reaches no shell script, where it could inject commands.
      for (final job in jobs.values) {
        for (final step in _steps(job)) {
          expect(step['run'] as String? ?? '', isNot(contains('inputs.')));
        }
      }
    });

    test('pins every action to the same commit as the release workflows', () {
      final release = <String, Set<String>>{};
      for (final name in ['release.yml', 'ci.yml']) {
        _pins(_text(name)).forEach((action, shas) => release.putIfAbsent(action, () => {}).addAll(shas));
      }
      final pins = _pins(text);
      expect(pins, isNotEmpty);
      final uses = RegExp(r'^\s*(-\s+)?uses:', multiLine: true).allMatches(text).length;
      expect(pins.values.fold<int>(0, (n, s) => n + s.length), lessThanOrEqualTo(uses));
      expect(RegExp(r'uses:\s*[^@\s]+@[0-9a-f]{40}\s').allMatches(text).length, uses, reason: 'unpinned action');
      for (final entry in pins.entries) {
        expect(release[entry.key], isNotNull, reason: '${entry.key} is not used by the release');
        expect(release[entry.key]!.containsAll(entry.value), isTrue, reason: '${entry.key} is pinned differently');
      }
    });
  });
}
