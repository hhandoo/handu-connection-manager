# Releasing

## Once, before the first release

```bash
tool/setup_android_signing.sh
```

This creates the key that signs the Android app, in `~/handu-android-signing`,
and stores it as a secret in the GitHub repository. **Back up that folder in a
private place.** Android installs an update only if it has the same key, so if
the key is lost, people must uninstall the app, and lose their data, to get a
new version.

## Branches

| Branch | Purpose | Runs |
| --- | --- | --- |
| `main` | Default branch. Every merge publishes a release | Release workflow: tests, builds for all four systems, publishes |
| `dev` | Day-to-day development: push changes here | Nothing on its own. The Build check, when you start it by hand |

The cycle: push to `dev`, open a pull request from `dev` into `main`, and merge
it. Merging publishes the release. No GitHub Actions run on their own except on
`main`: not for pushes to `dev`, and not for the pull request. So run the
checks on your computer before merging (`dart format`, `flutter analyze`,
`flutter test`), and start the [Build check](#build-check-before-merging) to
test and build all four systems. On `main`, the release workflow tests and
builds everything again, and if anything fails, nothing is published.

## Build check before merging

`.github/workflows/build-check.yml` runs the same tests and builds as a release
(format, analyze, every test, then Linux packages, the Windows installer, the
macOS disk image and the Android APK) on any branch, tag or commit, and
publishes nothing. Use it before merging into `main`, for example to see the
first Windows, macOS or Android build of a change you could only try on Linux.

To run it:

1. On GitHub, open **Actions → Build check → Run workflow**.
2. Choose the branch under **Use workflow from** (for example `dev`), or type a
   branch, tag or commit in **Branch, tag or commit to check**. Left empty, the
   chosen branch is checked.
3. Select **Run workflow** and follow the run. A newer run for the same branch
   cancels one still running.

What it does not do, on purpose:

- It never starts on its own: no push, pull request or schedule runs it.
- It makes no release, tag, GitHub Pages site or deployment, and uses no
  environment. Its token can only read the repository.
- It uses no secret. The Android app is signed with the debug key, never the
  release key. The Windows and macOS files are unsigned, as in a release.
- It keeps no installers. Each job uploads only its logs and test results
  (`logs/`, `test-results/`, the tests as JSON), kept for 5 days; the files
  it built go away with the runner.
- It does not run the release's install checks of the Linux packages on
  other distributions (they need the packages kept as a file between jobs).
  The Windows installer is still installed, updated and uninstalled, and the
  macOS disk image is still checked.

A green Build check does not publish or approve anything; only a merge into
`main` releases. `test/unit/workflows_test.dart` checks these rules, and that
no workflow runs for pull requests or for pushes to other branches.

## Every release

Only the `main` branch makes releases. Every push to `main` publishes one:
`.github/workflows/release.yml` picks the next patch version after the latest
release (v0.2.0, v0.2.1, …), tests and builds the app for Linux, Windows,
macOS and Android, and, if all of that succeeds, tags the commit and publishes
the release. Installed copies then offer it through the in-app updater.

- To start a new minor or major version, raise `version:` in `pubspec.yaml`
  on `dev` (for example to `0.4.0`) and merge it into `main` with the pull
  request: a version higher than the latest release is used as it is.
- Pushes that change only documentation (`*.md`, `docs/`) publish nothing,
  nor does a commit whose message contains `[skip release]`.
- Pushes to `dev` (or any branch but `main`) and pull requests run no
  workflow. `.github/workflows/ci.yml` holds the test and build jobs, and only
  the release workflow on `main` starts them. The Build check runs only when
  you start it, and publishes nothing. Pushing a `v…` tag does nothing
  either: the workflow creates the tags itself.
- To retry a release, run the Release workflow by hand on `main` (Actions →
  Release → Run workflow). It refuses any other branch.

### Keeping `main` the only way in

The workflows refuse to release anything but `main`, but anyone with write
access could still publish a release by hand on the Releases page, and the
app would offer it. In **Settings → Rules → Rulesets** on GitHub:

1. Add a branch ruleset for `main`: require a pull request, and block force
   pushes and deletion. (Do not require status checks: pull requests run no
   workflow, so they would never arrive.)
2. Optionally, add a tag ruleset for `v*` that blocks updates and deletion,
   so a published version's tag can never be moved to other code. (Do not
   restrict creation unless GitHub Actions can bypass the rule: the release
   workflow creates the tags.)

A release has:

| System | File |
| --- | --- |
| Windows | `…-windows-x64-setup.exe` |
| macOS (Intel and Apple Silicon) | `…-macos.dmg` |
| Android 7 or later | `…-android.apk` |
| Debian, Ubuntu | `…-linux-x64.deb` |
| Fedora | `…-linux-x64.rpm` |
| Other Linux | `…-linux-x64.AppImage`, `…-linux-x64.tar.gz` |
| Checksums | `SHA256SUMS` |

If a build fails, nothing is published. Fix the problem and push again; the
version that failed is used by the next release.

- A version with a suffix, such as `1.0.0-beta.1`, is marked as a pre-release.
- The text at the top of each release is in `.github/release-notes.md`. GitHub
  adds the list of changes below it.
- The Windows and macOS files are not signed, so those systems warn users the
  first time. See [Code signing](#code-signing) and
  [PACKAGING.md](PACKAGING.md).
- Android's version code comes from the version: 1.4.2 becomes 10402. Keep the
  second and third numbers below 100.

## Code signing

Nothing is signed with a publicly trusted certificate today. The effect:
Windows SmartScreen warns about the installer, and **Smart App Control**
(Windows 11) blocks it outright; macOS Gatekeeper asks for confirmation. Only
a code-signing certificate fixes this, and that is a decision and an account
that belongs to the owner, so it is not set up yet. The realistic options for
an open-source project:

- **SignPath Foundation** signs open-source projects' Windows builds for free
  from GitHub Actions after an application (the project must be OSI-licensed
  and publish its build from CI, both true here).
- **Azure Trusted Signing** or a commercial certificate: paid.
- **macOS**: an Apple Developer Program membership (paid) for Developer ID
  signing and notarization.

- **Android**: the APK is already signed with the project's own release key,
  which is what Android needs to install it and to accept updates. Google Play
  Protect still warns about apps it has not seen, from developers it has not
  verified. What ends that, all owner decisions:
  - publish on Google Play (one-time developer fee), or
  - register the developer and the package name
    `io.github.hhandoo.handu_connection_manager` with its signing-key
    fingerprint in the Android Developer Console (developer verification), and
  - in the meantime, ask Google to review the APK through Play Protect's
    appeal form for app developers.

Until one of these is configured, do not describe the installers as signed by
a trusted certificate, and do not promise an install without warnings.
Signing also needs the release workflow to call the signer before the files
are checksummed.

## In-app updates

Installed copies check `https://api.github.com/repos/hhandoo/handu-link/releases/latest`
about once a day and offer the new version. For that to keep working:

- Keep the file names the release workflow produces
  (`handu-link-<version>-…`): the app picks its file by them, and takes only
  a file named with the version of the release's tag.
- Keep `SHA256SUMS` in every release. Without it the app refuses to install
  the release and sends the user to the release page.
- Tag versions as `vMAJOR.MINOR.PATCH`. Pre-releases are not offered.
- Sign Android builds with the same key every time (see above), or Android
  refuses the update.
- Never change the Windows installer's `AppId`.

Copies of 0.3.1 and earlier cannot install current releases on their own
(0.1.0 had no updater; later ones look for the file names used before the
rename): their users install the new version once by hand, over the old
one. Their data is kept, and the database is upgraded with a copy made first.
