#!/usr/bin/env python3
"""Writes THIRD_PARTY_NOTICES.txt: the licences of what handuLINK ships but did not write.

Run it after `flutter pub get` whenever pubspec.lock or the Flutter version changes:

    python3 tool/third_party_notices.py          # rewrite THIRD_PARTY_NOTICES.txt
    python3 tool/third_party_notices.py --check  # exit 1 if the file is out of date

It reads only local files (Python 3 standard library, no network):
- pubspec.lock, for names and versions;
- .dart_tool/package_graph.json, to keep the packages reachable from `dependencies` and
  leave out those only `dev_dependencies` bring in (the set `flutter pub deps --no-dev` shows);
- .dart_tool/package_config.json, to find each package's licence file (for a path dependency
  kept in this repository, such as one under packages/, its own LICENSE and NOTICE);
- the Flutter SDK, for the engine's notices and the Material Icons licence;
- the Gradle files of the app and of its Android plugins, for the Android libraries;
- packaging/linux/appimage-runtime/, the licence files of the AppImage runtime and the libraries
  linked into it, copied unmodified from their projects.

It also writes assets/licenses/other_components.txt, the same Part 2 texts for the app's own
licence page, and --check checks both files.

It stops on a licence it does not recognise, so a new dependency gets a human look.
test/unit/licence_files_test.dart fails when the file no longer matches pubspec.lock.
"""

import argparse
import json
import re
import sys
from collections import Counter
from pathlib import Path
from urllib.parse import urljoin, urlparse
from urllib.request import url2pathname

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / 'THIRD_PARTY_NOTICES.txt'
# The Part 2 texts the app shows under Settings > About > Open-source licences.
# Flutter collects only each package's root LICENSE, so without this file the
# Android app, which has no THIRD_PARTY_NOTICES.txt beside it, would not carry
# them. Listed under `flutter: licenses:` in pubspec.yaml.
APP_OUTPUT = ROOT / 'assets' / 'licenses' / 'other_components.txt'
# Part 2 components whose licence pubspec.yaml already registers with a file of its own.
REGISTERED_ELSEWHERE = {
    'IBM Plex Sans and IBM Plex Mono fonts',
    'Geist and Geist Mono fonts',
    'Lucide icons (LucideIcons font)',
    'Bootstrap Icons (BootstrapIcons font)',
    'Radix Icons (RadixIcons font)',
    'Material Icons font',
}
APPIMAGE = ROOT / 'packaging' / 'linux' / 'appimage-runtime'
RULE = '=' * 80
PART_RULE = '#' * 80

# Licence texts that no local file carries. shadcn_flutter bundles these icon
# fonts without their licences; the texts are the upstream LICENSE files.
LUCIDE_LICENCE = """\
ISC License

Copyright (c) 2026 Lucide Icons and Contributors

Permission to use, copy, modify, and/or distribute this software for any
purpose with or without fee is hereby granted, provided that the above
copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.

---

The following Lucide icons are derived from the Feather project:

airplay, alert-circle, alert-octagon, alert-triangle, aperture, arrow-down-circle, arrow-down-left, \
arrow-down-right, arrow-down, arrow-left-circle, arrow-left, arrow-right-circle, arrow-right, arrow-up-circle, \
arrow-up-left, arrow-up-right, arrow-up, at-sign, calendar, cast, check, chevron-down, chevron-left, \
chevron-right, chevron-up, chevrons-down, chevrons-left, chevrons-right, chevrons-up, circle, clipboard, clock, \
code, columns, command, compass, corner-down-left, corner-down-right, corner-left-down, corner-left-up, \
corner-right-down, corner-right-up, corner-up-left, corner-up-right, crosshair, database, divide-circle, \
divide-square, dollar-sign, download, external-link, feather, frown, hash, headphones, help-circle, info, italic, \
key, layout, life-buoy, link-2, link, loader, lock, log-in, log-out, maximize, meh, minimize, minimize-2, \
minus-circle, minus-square, minus, monitor, moon, more-horizontal, more-vertical, move, music, navigation-2, \
navigation, octagon, pause-circle, percent, plus-circle, plus-square, plus, power, radio, rss, search, server, \
share, shopping-bag, sidebar, smartphone, smile, square, table-2, tablet, target, terminal, trash-2, trash, \
triangle, tv, type, upload, x-circle, x-octagon, x-square, x, zoom-in, zoom-out

The MIT License (MIT) (for the icons listed above)

Copyright (c) 2013-present Cole Bemis

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE."""

RADIX_LICENCE = """\
MIT License

Copyright (c) 2022 WorkOS

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE."""

SQLITE_BLESSING = """\
    The author disclaims copyright to this source code.  In place of
    a legal notice, here is a blessing:

       May you do good and not evil.
       May you find forgiveness for yourself and forgive others.
       May you share freely, never taking more than you give."""

# Licences of the Maven groups the Android build uses: Tink, ReLinker and
# Kotlin as their Maven Central POMs declare; AndroidX as the Android Open
# Source Project publishes it. A group not listed here stops the script.
MAVEN_LICENCES = {
    'androidx.': 'Apache-2.0',
    'com.google.crypto.tink': 'Apache-2.0',
    'com.getkeepsafe.relinker': 'Apache-2.0',
    'org.jetbrains.kotlin': 'Apache-2.0',
}


def fail(message):
    sys.exit(f'third_party_notices.py: {message}')


def read_text(path):
    """The file's text with LF line endings, no trailing spaces and no blank lines at either end."""
    text = path.read_text(encoding='utf-8').replace('\r\n', '\n')
    return '\n'.join(line.rstrip() for line in text.split('\n')).strip('\n')


def wrap(text, width=100):
    words, lines, line = text.split(), [], ''
    for word in words:
        if line and len(line) + 1 + len(word) > width:
            lines.append(line)
            line = word
        else:
            line = f'{line} {word}' if line else word
    return '\n'.join(lines + [line])


def parse_lock():
    packages, section, name = {}, None, None
    for line in read_text(ROOT / 'pubspec.lock').split('\n'):
        if line and not line.startswith(' '):
            section = line.rstrip(':')
        elif section == 'packages':
            if m := re.fullmatch(r'  ([A-Za-z0-9_]+):', line):
                name = m.group(1)
                packages[name] = {}
            elif m := re.fullmatch(r'    (source|version): "?([^"]*)"?', line):
                packages[name][m.group(1)] = m.group(2)
    return packages


def runtime_packages():
    path = ROOT / '.dart_tool' / 'package_graph.json'
    if not path.exists():
        fail('.dart_tool/package_graph.json is missing; run flutter pub get first.')
    graph = json.loads(path.read_text(encoding='utf-8'))
    nodes = {p['name']: p for p in graph['packages']}
    seen, pending = set(), list(nodes[graph['roots'][0]]['dependencies'])
    while pending:
        name = pending.pop()
        if name not in seen:
            seen.add(name)
            pending.extend(nodes[name].get('dependencies', []))
    return seen, nodes


def package_dirs():
    path = ROOT / '.dart_tool' / 'package_config.json'
    config = json.loads(path.read_text(encoding='utf-8'))
    base = path.parent.resolve().as_uri() + '/'
    return {p['name']: Path(url2pathname(urlparse(urljoin(base, p['rootUri'])).path)) for p in config['packages']}


def classify(text):
    """SPDX identifier(s) of a licence text, or None when it is not one of the known permissive ones."""
    flat = ' '.join(text.split())
    if re.search(r'GNU (LESSER |LIBRARY |AFFERO )?GENERAL PUBLIC LICENSE', text):
        return None  # GPL-family: needs a decision, not a notice
    found = []
    if 'Apache License' in flat and 'Version 2.0' in flat:
        found.append('Apache-2.0')
    if re.search(r'Mozilla Public License,? [Vv]ersion 2\.0', flat):
        found.append('MPL-2.0')
    if 'Permission is hereby granted, free of charge' in flat:
        found.append('MIT')
    if 'Permission to use, copy, modify, and/or distribute this software for any purpose' in flat:
        found.append('ISC')
    if 'Redistribution and use in source and binary forms' in flat:
        third = re.search(r'Neither the name|names of (its|their) contributors may', flat)
        found.append('BSD-3-Clause' if third else 'BSD-2-Clause')
    return ' AND '.join(found) or None


def licence_file(directory, sdk_root):
    for name in ('LICENSE', 'LICENSE.md', 'LICENSE.txt', 'COPYING'):
        if (directory / name).is_file():
            return directory / name
    # Some Flutter SDK packages have no licence file of their own; the SDK's applies.
    if sdk_root in directory.parents and (sdk_root / 'LICENSE').is_file():
        return sdk_root / 'LICENSE'
    return None


def package_source(name, entry, directory, flutter_version):
    """The version and source shown for a package, by its pubspec.lock `source`.

    A path dependency (a package kept in this repository, such as one under packages/) is not on
    pub.dev: its entry names the folder instead, and its own LICENSE and NOTICE files are used.
    """
    kind = entry.get('source')
    if kind == 'sdk':
        return f'(Flutter SDK {flutter_version})', f'https://github.com/flutter/flutter/tree/{flutter_version}'
    if kind == 'hosted':
        return entry['version'], f'https://pub.dev/packages/{name}/versions/{entry["version"]}'
    if kind == 'path':
        try:
            folder = directory.resolve().relative_to(ROOT)
        except ValueError:
            fail(f'{name} is a path dependency outside the repository ({directory}); its source cannot be cited.')
        return entry['version'], f'{folder.as_posix()} in the handuLINK source repository'
    fail(f'{name} comes from a {kind!r} source; extend package_source() to say where its source code is.')


def block(kind, title, licence, source, *paragraphs):
    head = [RULE, f'{kind}: {title}', f'Licence: {licence}'] + ([f'Source: {source}'] if source else []) + [RULE]
    return '\n'.join(head) + '\n\n' + '\n\n'.join(p for p in paragraphs if p) + '\n'


def gradle_dependencies(path):
    """Maven coordinates (group:artifact:version) that a Gradle file adds to the release app."""
    configurations = r'(?:implementation|api|runtimeOnly|releaseImplementation|releaseRuntimeOnly)'
    declaration = re.compile(rf'''^\s*(?:{configurations}\b|add\(\s*["']{configurations}["'])''')
    coordinate = re.compile(r'''["']([^"'$:]+:[^"'$:]+:[^"'$:]+)["']''')
    found = []
    for line in read_text(path).split('\n'):
        if not declaration.match(line) or 'project(' in line:  # project(): a module of the same build
            continue
        if not (m := coordinate.search(line)):
            fail(f'{path}: cannot read the dependency in {line.strip()!r}; extend gradle_dependencies().')
        found.append(m.group(1))
    return found


def maven_licence(coordinate):
    for prefix, licence in MAVEN_LICENCES.items():
        if coordinate.startswith(prefix):
            return licence
    fail(f'no licence known for the Android library {coordinate}; check it and add it to MAVEN_LICENCES.')


def android_block(runtime, dirs, lock, sdk_root, flutter_version, apache_text):
    declared = {}  # coordinate -> who declares it
    app_gradle = ROOT / 'android' / 'app' / 'build.gradle.kts'
    for coordinate in gradle_dependencies(app_gradle):
        declared.setdefault(coordinate, []).append('the app')
    for name in sorted(runtime):
        for file in ('build.gradle', 'build.gradle.kts'):
            path = dirs[name] / 'android' / file
            if path.is_file():
                for coordinate in gradle_dependencies(path):
                    declared.setdefault(coordinate, []).append(f'{name} {lock[name]["version"]}')
    embedding = sdk_root / 'engine' / 'src' / 'flutter' / 'tools' / 'androidx' / 'files.json'
    if not embedding.is_file():
        fail(f'{embedding} is missing; it lists the Flutter Android embedding\'s libraries.')
    for entry in json.loads(embedding.read_text(encoding='utf-8')):
        # Entries without `provides` are not in the embedding's POM (see generate_pom_file.py).
        if entry['provides']:
            declared.setdefault(entry['maven_dependency'], []).append(f'Flutter {flutter_version} embedding')
    settings = read_text(ROOT / 'android' / 'settings.gradle.kts')
    kotlin = re.search(r'id\("org\.jetbrains\.kotlin\.android"\) version "([^"]+)"', settings)
    if not kotlin:
        fail('android/settings.gradle.kts: cannot find the Kotlin Gradle plugin version.')
    declared.setdefault(f'org.jetbrains.kotlin:kotlin-stdlib:{kotlin.group(1)}', []).append(
        'Kotlin Gradle plugin'
    )

    def version_key(coordinate):
        group, artifact, version = coordinate.split(':')
        return group, artifact, [int(part) if part.isdigit() else part for part in re.split(r'[.-]', version)]

    rows, licences, previous = [f'  {"Library":<46}{"Version":<10}{"Licence":<12}Declared by'], set(), None
    for coordinate in sorted(declared, key=version_key):
        group, artifact, version = coordinate.split(':')
        licence = maven_licence(coordinate)
        licences.add(licence)
        library = f'{group}:{artifact}' if f'{group}:{artifact}' != previous else ''
        rows.append(f'  {library:<46}{version:<10}{licence:<12}{"; ".join(declared[coordinate])}')
        previous = f'{group}:{artifact}'
    return block(
        'Component',
        'Android libraries in the APK (Android builds only)',
        ' AND '.join(sorted(licences)),
        'Google Maven and Maven Central',
        wrap(
            'The Android app also contains Java and Kotlin libraries that Gradle adds from Maven repositories. '
            'They are not Dart packages, so Part 1 does not list them. The app, its plugins and the Flutter '
            'Android embedding declare these:'
        ),
        '\n'.join(rows),
        wrap(
            'Gradle uses the highest declared version of each library and also adds the libraries they depend on '
            '(for example Tink brings Gson and annotation libraries, and the Kotlin standard library brings the '
            'JetBrains annotations; those checked are also Apache-2.0). This command prints the exact list for '
            'a build:'
        ),
        '    cd android && ./gradlew :app:dependencies --configuration releaseRuntimeClasspath',
        'The text of the Apache License 2.0 follows.',
        apache_text,
    )


def other_components(runtime, nodes, dirs, lock, sdk_root, flutter_version, licences, apache_text):
    shadcn = dirs['shadcn_flutter']
    shadcn_name = f'shadcn_flutter {lock["shadcn_flutter"]["version"]}'

    def required(path):
        if not path.is_file():
            fail(f'{path} is missing; check where this licence moved.')
        return read_text(path)

    blocks = [
        block(
            'Component',
            'IBM Plex Sans and IBM Plex Mono fonts',
            'OFL-1.1',
            'https://github.com/IBM/plex',
            wrap(
                'The interface and monospace fonts, bundled by the app (assets/fonts): IBM Plex Sans regular, '
                'italic, medium, semibold and bold, and IBM Plex Mono regular, medium, semibold and bold. They are '
                'IBM\'s own TrueType files from IBM Plex release v6.4.0 (TrueType.zip at '
                'https://github.com/IBM/plex/releases/tag/v6.4.0), unmodified. This is the license.txt beside them.'
            ),
            required(ROOT / 'assets' / 'licenses' / 'ibm_plex.txt').split('\n\n', 1)[1],
        ),
        block(
            'Component',
            'Geist and Geist Mono fonts',
            'OFL-1.1',
            'https://github.com/vercel/geist-font',
            wrap(
                f'The interface and monospace fonts, bundled by {shadcn_name} (lib/fonts). The font files themselves '
                'read: Copyright 2024 The Geist Project Authors (https://github.com/vercel/geist-font.git).'
            ),
            required(shadcn / 'lib' / 'fonts' / 'LICENSE.txt'),
        ),
        block(
            'Component',
            'Lucide icons (LucideIcons font)',
            'ISC AND MIT',
            'https://github.com/lucide-icons/lucide',
            wrap(
                f'Icon font bundled by {shadcn_name} (lib/icons/LucideIcons.ttf). The package has no licence file '
                'for it; this is the LICENSE file of the Lucide project.'
            ),
            LUCIDE_LICENCE,
        ),
        block(
            'Component',
            'Bootstrap Icons (BootstrapIcons font)',
            'MIT',
            'https://github.com/twbs/icons',
            f'Icon font bundled by {shadcn_name} (lib/icons/BootstrapIcons.otf).',
            required(shadcn / 'icons' / 'bootstrap' / 'LICENSE'),
        ),
        block(
            'Component',
            'Radix Icons (RadixIcons font)',
            'MIT',
            'https://github.com/radix-ui/icons',
            wrap(
                f'Icon font bundled by {shadcn_name} (lib/icons/RadixIcons.otf). The package has no licence file '
                'for it; this is the LICENSE file of the Radix Icons project.'
            ),
            RADIX_LICENCE,
        ),
        block(
            'Component',
            'Material Icons font',
            'CC-BY-4.0',
            f'Flutter SDK {flutter_version} (bin/cache/artifacts/material_fonts)',
            wrap(
                'MaterialIcons-Regular.otf by Google, bundled because pubspec.yaml sets uses-material-design to true. '
                'The build keeps only the glyphs the compiled code refers to, so the app ships a subset of the font.'
            ),
            required(sdk_root / 'bin' / 'cache' / 'artifacts' / 'material_fonts' / 'MaterialIcons_LICENSE.txt'),
        ),
    ]

    # MPL-2.0 section 3.2(a): tell recipients where the source code is.
    for name in sorted(n for n in runtime if 'MPL-2.0' in licences[n]):
        version = lock[name]['version']
        users = sorted(n for n in runtime if name in nodes[n].get('dependencies', []))
        users = ' and '.join([', '.join(users[:-1]), users[-1]] if len(users) > 1 else users)
        homepage = re.search(r'^(?:repository|homepage): *(\S+)', read_text(dirs[name] / 'pubspec.yaml'), re.M)
        blocks.append(
            block(
                'Component',
                f'{name} {version} source code',
                'MPL-2.0',
                f'https://pub.dev/packages/{name}/versions/{version}',
                wrap(
                    f'The {name} package is compiled, unmodified, into the app (used by {users}). '
                    f'Its source code is available at https://pub.dev/packages/{name}/versions/{version}'
                    + (f' and {homepage.group(1)}' if homepage else '')
                    + f'. The Mozilla Public License 2.0 text is in the {name} entry in Part 1.'
                ),
            )
        )

    pointycastle = dirs['pointycastle']
    blocks += [
        block(
            'Component',
            f'scrypt key derivation in pointycastle {lock["pointycastle"]["version"]}',
            'Apache-2.0',
            'https://github.com/wg/scrypt',
            wrap(
                'pointycastle\'s scrypt implementation (lib/key_derivators/scrypt.dart) is based on the Java scrypt '
                'implementation by Will Glozer. pointycastle ships its licence as licenses/LICENSE-scrypt.txt, '
                'reproduced here. The rest of pointycastle is under the licence in its entry in Part 1.'
            ),
            required(pointycastle / 'licenses' / 'LICENSE-scrypt.txt'),
        ),
        block(
            'Component',
            'SQLite library',
            'Public domain',
            'https://sqlite.org/copyright.html',
            wrap(
                f'When the app is built, the build hook of sqlite3 {lock["sqlite3"]["version"]} downloads a prebuilt '
                'SQLite library from the sqlite3.dart project (https://github.com/simolus3/sqlite3.dart), and the app '
                'ships it. SQLite is in the public domain; its source files carry this notice instead of a licence:'
            ),
            SQLITE_BLESSING,
        ),
        block(
            'Component',
            'Microsoft Visual C++ runtime (Windows builds only)',
            'Microsoft Visual Studio distributable code terms (not open source)',
            'https://learn.microsoft.com/visualstudio/releases/2022/redistribution',
            wrap(
                'Windows builds place msvcp140.dll, vcruntime140.dll and vcruntime140_1.dll next to handu_link.exe '
                '(windows/CMakeLists.txt, InstallRequiredSystemLibraries), so the app runs where the Visual C++ '
                'Redistributable is not installed. These files are Microsoft components, redistributed unmodified '
                'under the distributable code terms of Microsoft Visual Studio. They are not covered by the '
                'handuLINK licence.'
            ),
        ),
        block(
            'Component',
            f'Code vendored in {shadcn_name}: email_validator',
            'MIT',
            'https://github.com/fredeil/email-validator.dart',
            wrap(
                f'{shadcn_name} includes a copy of the email_validator package (lib/src/vendor/email_validator). '
                'This is its licence file there.'
            ),
            required(shadcn / 'lib' / 'src' / 'vendor' / 'email_validator' / 'LICENSE'),
        ),
        block(
            'Component',
            f'Code vendored in {shadcn_name}: phonecodes',
            'BSD-3-Clause',
            'https://pub.dev/packages/phonecodes',
            wrap(
                f'{shadcn_name} includes a copy of the phonecodes package (lib/src/vendor/phonecodes). This is its '
                'licence file there.'
            ),
            required(shadcn / 'lib' / 'src' / 'vendor' / 'phonecodes' / 'LICENSE'),
        ),
        android_block(runtime, dirs, lock, sdk_root, flutter_version, apache_text),
        appimage_block(required),
    ]
    return blocks


def appimage_block(required):
    libraries = [
        ('The runtime', 'MIT', 'runtime-LICENSE'),
        ('libfuse 3.15.0', 'LGPL-2.1 (the library; the licence file says which files)', 'libfuse-LICENSE'),
        ('libfuse 3.15.0: GNU Lesser General Public License 2.1', None, 'libfuse-LGPL2.txt'),
        ('squashfuse 0.5.2', 'BSD-2-Clause', 'squashfuse-LICENSE'),
        ('zstd', 'BSD-3-Clause', 'zstd-LICENSE'),
        ('zlib', 'Zlib', 'zlib-LICENSE'),
        ('musl libc', 'MIT', 'musl-COPYRIGHT'),
    ]
    texts = []
    for name, licence, file in libraries:
        head = f'--- {name}' + (f' ({licence})' if licence else '') + ' ---'
        texts.append(f'{head}\n\n{required(APPIMAGE / file).strip()}')
    return block(
        'Component',
        'AppImage runtime (Linux .AppImage only)',
        'MIT AND LGPL-2.1-only AND BSD-2-Clause AND BSD-3-Clause AND Zlib',
        'https://github.com/AppImage/type2-runtime',
        wrap(
            'Every .AppImage of handuLINK begins with the AppImage runtime, the program that mounts the image and '
            'starts the app: release 20251108 of AppImage/type2-runtime (commit '
            'dd6cebedcbddde9c82f89b011e8e1d40b6e43868), used unmodified (tool/fetch_appimage_tools.sh). It is '
            'statically linked with libfuse 3.15.0, squashfuse 0.5.2, zstd, zlib and musl libc. The other '
            'packages (.deb, .rpm, .tar.gz) and the other systems do not contain it.'
        ),
        wrap(
            'libfuse is under the GNU Lesser General Public License 2.1, and the runtime applies a patch to it '
            '(patches/libfuse/mount.c.diff in the runtime\'s source). The complete source code of the runtime and '
            'of that libfuse is published with every release that has an .AppImage, as '
            'handu-link-<version>-appimage-runtime-source.tar.gz (made by tool/appimage_runtime_source.sh), and '
            'its README says how to rebuild and relink the runtime. It is also at '
            'https://github.com/AppImage/type2-runtime/tree/dd6cebedcbddde9c82f89b011e8e1d40b6e43868 and '
            'https://github.com/libfuse/libfuse/releases/tag/fuse-3.15.0.'
        ),
        'The licence files of the runtime and of each library follow, copied from their projects.',
        '\n\n'.join(texts),
    )


def app_licences(part2, notice):
    """assets/licenses/other_components.txt: Flutter's licence format, blocks of names, a blank line, then text."""
    entries = [f'{notice_name()}\n\n{notice.strip()}']
    for text in part2:
        lines = text.split('\n')
        title = lines[1].split(': ', 1)[1]
        if title in REGISTERED_ELSEWHERE:
            continue
        end = lines.index(RULE, 1)
        details = '\n'.join(lines[2:end])
        body = '\n'.join(lines[end + 1 :]).strip()
        entries.append(f'{title}\n\n{details}\n\n{body}')
    return f'\n{"-" * 80}\n'.join(entries) + '\n'


def notice_name():
    return 'handuLINK NOTICE file'


def generate():
    lock = parse_lock()
    runtime, nodes = runtime_packages()
    stale = sorted(n for n in runtime if n not in lock)
    if stale:
        fail(f'pubspec.lock does not list {", ".join(stale)}; run flutter pub get.')
    dirs = package_dirs()
    sdk_root = dirs['flutter'].parent.parent
    version_file = sdk_root / 'bin' / 'cache' / 'flutter.version.json'
    if not version_file.is_file():
        fail(f'{version_file} is missing; run flutter --version once.')
    sdk = json.loads(version_file.read_text(encoding='utf-8'))
    flutter_version, engine = sdk['frameworkVersion'], sdk['engineRevision']
    apache_text = read_text(ROOT / 'LICENSE')

    licences, entries = {}, {}
    for name in sorted(runtime):
        path = licence_file(dirs[name], sdk_root)
        if path is None:
            fail(f'{name} has no licence file in {dirs[name]}.')
        text = read_text(path)
        if name == 'sky_engine':
            licences[name] = 'BSD-3-Clause, with third-party components under their own licences'
        else:
            licences[name] = classify(text) or fail(f'{name}: unrecognised or copyleft licence in {path}; review it.')
        version, source = package_source(name, lock[name], dirs[name], flutter_version)
        notice = dirs[name] / 'NOTICE'
        entries[name] = (version, source, text, read_text(notice) if notice.is_file() else None)

    counts = Counter(licences[n] for n in runtime if n != 'sky_engine')
    copyleft = sorted(n for n in runtime if 'MPL' in licences[n])
    out = [
        'handuLINK: third-party notices',
        '==============================',
        '',
        wrap(
            'handuLINK is licensed under the Apache License, Version 2.0 (see LICENSE and NOTICE). It is built '
            'from, and ships, the third-party software, fonts and icons below, each under its own licence. The app '
            'also shows the notices of its Dart and Flutter packages and of the Flutter engine under:'
        ),
        '',
        '    Settings > About > Open-source licences',
        '',
        wrap(
            'This file is generated by tool/third_party_notices.py from pubspec.lock. Do not edit it by hand. After '
            'changing dependencies or the Flutter version, run:'
        ),
        '',
        '    flutter pub get',
        '    python3 tool/third_party_notices.py',
        '',
        f'Flutter {flutter_version}, engine {engine}.',
        '',
        'Contents',
        f'  Part 1. Dart and Flutter packages: the {len(runtime)} packages the app depends on at run time',
        '          (pubspec.lock without development-only packages). A few of them only run at build time',
        '          or in tests, so not all of their code ends up in the app.',
        '  Part 2. Other components: fonts, icons, platform libraries and source code offers.',
        '  Part 3. The Flutter engine and its third-party components.',
        '',
        'Licences in Part 1 (the Flutter engine, sky_engine, is counted in Part 3):',
    ]
    out += [f'  {licence:<28}{count:>4}' for licence, count in sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))]
    out += ['']
    out += [
        wrap(
            'No Dart package is under the GPL, LGPL or AGPL. The .AppImage alone also contains libfuse, under the '
            'LGPL-2.1, in its AppImage runtime: Part 2 has its licence and says where its source code is.'
            + (
                f' Under the file-level copyleft MPL-2.0: {", ".join(copyleft)}, used unmodified; Part 2 says where '
                'the source code is.'
                if copyleft
                else ''
            )
        ),
        '',
        f'  {"Package":<44}{"Version":<24}Licence',
    ]
    out += [f'  {name:<44}{entries[name][0]:<24}{licences[name]}' for name in sorted(runtime)]
    out += ['', '', PART_RULE, 'Part 1. Dart and Flutter packages', PART_RULE, '']
    for name in sorted(runtime - {'sky_engine'}):
        version, source, text, notice = entries[name]
        notice = notice and f'NOTICE file of {name}:\n\n{notice}'
        out.append(block('Package', f'{name} {version}', licences[name], source, notice, text))
    out += ['', PART_RULE, 'Part 2. Other components', PART_RULE, '']
    part2 = other_components(runtime, nodes, dirs, lock, sdk_root, flutter_version, licences, apache_text)
    out += part2
    out += ['', PART_RULE, 'Part 3. The Flutter engine', PART_RULE, '']
    version, source, text, _ = entries['sky_engine']
    out.append(
        block(
            'Package',
            f'sky_engine {version}',
            licences['sky_engine'],
            source,
            wrap(
                'The Flutter engine and the Dart runtime are compiled into every build. This is the engine\'s licence '
                'file from the Flutter SDK (bin/cache/pkg/sky_engine/LICENSE); each section names the components it '
                'covers.'
            ),
            text,
        )
    )
    return '\n'.join(out), app_licences(part2, read_text(ROOT / 'NOTICE'))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--check', action='store_true', help='exit 1 if THIRD_PARTY_NOTICES.txt is out of date')
    args = parser.parse_args()
    outputs = dict(zip((OUTPUT, APP_OUTPUT), generate()))
    if args.check:
        for path, text in outputs.items():
            current = path.read_text(encoding='utf-8').replace('\r\n', '\n') if path.exists() else ''
            if current != text:
                fail(f'{path.relative_to(ROOT)} is out of date; run python3 tool/third_party_notices.py')
        print('THIRD_PARTY_NOTICES.txt and the app\'s licence file are up to date.')
        return
    for path, text in outputs.items():
        with open(path, 'w', encoding='utf-8', newline='\n') as f:
            f.write(text)
        print(f'Wrote {path.relative_to(ROOT)} ({len(text) // 1024} KB).')


if __name__ == '__main__':
    main()
