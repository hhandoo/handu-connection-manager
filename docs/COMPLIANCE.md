# Licence and compliance record

What handuLINK ships that it did not write, how each licence is met, and the
questions only the owner or a lawyer can settle. This is an engineering
record, not legal advice. It was last reviewed in December 2026, for version
0.4.2.

## How the notices are kept

| Where | What | Made by |
| --- | --- | --- |
| `LICENSE` | Apache License 2.0, unmodified | |
| `NOTICE` | The product's copyright line, and the NOTICE text of each runtime package that has one (Apache-2.0 section 4(d)) | By hand; `test/unit/licence_files_test.dart` checks it |
| `THIRD_PARTY_NOTICES.txt` | Part 1: every Dart package the app depends on at run time. Part 2: fonts, icons, platform libraries, vendored code, the AppImage runtime, source-code offers. Part 3: the Flutter engine | `python3 tool/third_party_notices.py`, from `pubspec.lock` and local files only. It stops on a licence it does not recognise or on any GPL-family licence |
| The app's **Settings → About → Open-source licenses** | Flutter's list (each package's LICENSE and the engine's notices), the font licences, and `assets/licenses/other_components.txt`: Part 2 and the NOTICE file | The same script writes `other_components.txt`; `pubspec.yaml` registers it |
| Desktop packages | `LICENSE`, `NOTICE` and `THIRD_PARTY_NOTICES.txt` beside the program | `tool/package_*.sh`; `tool/check_linux_packages.sh` checks the Linux ones |
| Android | No files beside the APK; the in-app list carries everything above | |
| AppImage | The runtime's source, published with each release as `handu-link-<version>-appimage-runtime-source.tar.gz` | `tool/appimage_runtime_source.sh`, in the Linux CI job |

`python3 tool/third_party_notices.py --check` and `flutter test
test/unit/licence_files_test.dart test/unit/font_licences_test.dart` fail when
either generated file is out of date.

## Inventory

| Component | Licence | Ships in | How it is met |
| --- | --- | --- | --- |
| 127 Dart and Flutter packages | BSD-3-Clause (88), MIT (31), Apache-2.0 (6), BSD-2-Clause (1), MPL-2.0 (1: `dbus`) | Every build | Texts in Part 1; MPL source location in Part 2 |
| Flutter engine and Dart runtime | BSD-3-Clause and the components it lists | Every build | Part 3 |
| IBM Plex Sans and Mono | OFL-1.1 (Reserved Font Name "Plex") | Every build | IBM's own TTF files from IBM Plex v6.4.0, unmodified (they replaced files converted from IBM's web fonts, which OFL counts as a Modified Version that may not keep the reserved name); IBM's license.txt verbatim |
| Geist, Lucide, Bootstrap Icons, Radix Icons, Material Icons | OFL-1.1, ISC and MIT, MIT, MIT, CC-BY-4.0 | Every build (through shadcn_flutter and Flutter) | Own licence files under `assets/licenses/` and in Part 2 |
| `email_validator` and `phonecodes`, vendored inside shadcn_flutter | MIT, BSD-3-Clause | Every build, where the code is reachable | Part 2 |
| scrypt in pointycastle | Apache-2.0 | Every build | Part 2 |
| SQLite | Public domain | Every build | Part 2 |
| Android libraries (AndroidX, Kotlin, Tink, Gson…) | Apache-2.0 | APK | Part 2, now also inside the APK through the in-app list |
| Microsoft Visual C++ runtime DLLs | Microsoft Visual Studio distributable code terms | Windows | Named in Part 2. See open item 3 |
| AppImage runtime 20251108 (commit dd6cebe), statically linked with libfuse 3.15.0, squashfuse 0.5.2, zstd, zlib, musl | MIT, LGPL-2.1, BSD-2-Clause, BSD-3-Clause, Zlib, MIT | `.AppImage` only | Licence files copied unmodified into `packaging/linux/appimage-runtime/` and Part 2; complete source of the runtime and libfuse published with each release. See open item 1 |
| The crest logo (`assets/branding`) | Not recorded | Every build | See open item 2 |

No dependency is paid, and none needs an account or a network service.

## Open items for the owner or counsel

1. **LGPL-2.1 libfuse in the AppImage runtime.** The engineering steps are
   done: licence texts, a statement of the patch the runtime applies, and the
   corresponding source (runtime at the pinned commit plus libfuse 3.15.0)
   published next to every `.AppImage`, with rebuild instructions. Counsel
   should confirm this satisfies section 6 for a statically linked work, and
   whether a written offer is also wanted. *Needs a lawyer.*
2. **The crest's provenance.** Record who made the artwork, with what tool,
   and on what terms (assignment, licence, or a generator's terms of
   service), in [BRANDING.md](BRANDING.md). Until then the artwork has no
   recorded chain of title. *Owner; a lawyer if the terms are unclear.*
3. **Visual C++ runtime terms.** The Windows build redistributes
   `msvcp140.dll`, `vcruntime140.dll` and `vcruntime140_1.dll` beside the app.
   Microsoft's distributable-code terms generally require end users to be
   bound by terms that protect that code; the installer shows no licence
   page. Counsel should read the Visual Studio edition's terms that apply to
   the build machine and say whether a licence page in
   `packaging/windows/handu_link.iss` (InfoBeforeFile or LicenseFile) is
   needed and what it must say. Switching to Microsoft's own redistributable
   installer is not a drop-in fix: it needs administrator rights, and the
   app installs per user. *Needs a lawyer.*
4. **The name "handuLINK".** No trademark clearance search is recorded. Before
   wider distribution, a knockout and similar-marks search in software
   classes (9 and 42) in the main markets would show whether the name is
   safe to keep. The `APP_NAME` build define keeps a rename cheap. The README
   states only what Apache-2.0 section 6 already says: the licence does not
   grant use of the name or logo. *Owner; a lawyer for the search opinion.*
5. **Store distribution.** The app is distributed from GitHub releases. A
   store listing (Google Play, Microsoft Store, Mac App Store) would bring
   its own requirements, such as a privacy policy URL and data-safety forms;
   [PRIVACY.md](../PRIVACY.md) has the facts they ask for.

## Product claims

User-facing text (README, release notes, docs, in-app copy) was checked for
claims the code does not support. Absolute statements were narrowed to what
the code does: the update check is disclosed with what GitHub can see; "no
secrets in plain exports" now says typed text is exported as written; the
diagnostics report warns that it holds names and paths; command history is
said to be absent from the backups and exports the user makes, not from the
app's own safety copies; Windows secrets are described as a DPAPI-encrypted
file, not a keychain. There are no claims such as "military-grade",
"zero-knowledge" or "guaranteed".
