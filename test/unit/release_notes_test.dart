import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/features/updates/release_notes.dart';
import 'package:handu_link/features/updates/update_model.dart';

void main() {
  test('a published release shows what changed, without the picture, downloads or install steps', () {
    final lines = releaseNoteLines(File('test/fixtures/release_v0.3.4.md').readAsStringSync());
    final text = lines.map((l) => l.text).join('\n');
    expect(text, isNot(contains('<img')));
    expect(text, isNot(contains('.png')));
    expect(text, isNot(contains('setup.exe')), reason: 'the download table is left out');
    expect(text, isNot(contains('Run anyway')), reason: 'install instructions are the same for every release');
    expect(text, isNot(contains('Full Changelog')));
    expect(lines.first, (kind: NoteKind.bullet, text: 'Release 0.3.4: security, transfers, licensing and packaging'));
    expect(text, isNot(contains('@hhandoo')), reason: 'the PR line is reduced to its title');
  });

  test('notes from the changelog come first, under their own heading', () {
    const body = '''
Intro text.

![shot](https://example.com/a.png)

## What's new

- **Android:** the menu opens from the left. See [the guide](https://x/y).
- Release notes in About

## Download

| System | File |
| --- | --- |

## What's Changed
* Release 0.3.5 by @someone in https://github.com/o/r/pull/14
''';
    expect(releaseNoteLines(body), [
      (kind: NoteKind.heading, text: "What's new"),
      (kind: NoteKind.bullet, text: 'Android: the menu opens from the left. See the guide.'),
      (kind: NoteKind.bullet, text: 'Release notes in About'),
      (kind: NoteKind.heading, text: "What's Changed"),
      (kind: NoteKind.bullet, text: 'Release 0.3.5'),
    ]);
  });

  test('a release without those sections shows its text, still without pictures or HTML', () {
    expect(releaseNoteLines('Fixes a crash.\n<img src="x.png">\n<p>Thanks</p>'), [
      (kind: NoteKind.text, text: 'Fixes a crash.'),
      (kind: NoteKind.text, text: 'Thanks'),
    ]);
  });

  test('the release list leaves out drafts and pre-releases', () {
    Map<String, Object?> r(String tag, {bool pre = false, bool draft = false}) => {
      'tag_name': tag,
      'html_url': 'https://github.com/o/r/releases/tag/$tag',
      'prerelease': pre,
      'draft': draft,
      'body': 'x',
    };
    final list = ReleaseInfo.listFromJson([
      r('v1.0.1'),
      r('v1.1.0-beta.1', pre: true),
      r('v1.2.0', draft: true),
      r('v1.0.0'),
    ]);
    expect(list.map((e) => e.tag), ['v1.0.1', 'v1.0.0']);
    expect(ReleaseInfo.listFromJson({'message': 'Not Found'}), isEmpty);
  });
}
