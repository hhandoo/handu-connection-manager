# Contributing

Thanks for helping make handuLINK better. Bug reports, ideas,
documentation fixes and code are all welcome.

## Reporting a bug

[Open an issue](https://github.com/hhandoo/handu-link/issues/new/choose)
with the **Bug report** form. The most useful reports include:

- the app version (Settings → About) and your operating system,
- what you did, what you expected, and what happened instead,
- the report from **Settings → Diagnostics** (secrets are removed from it,
  but read it before you paste it: it can contain host and user names).

Security problems go privately to the maintainer instead: see
[SECURITY.md](SECURITY.md).

## Suggesting a feature

Use the **Feature request** form. Say what you're trying to do, not only the
feature you have in mind: there may be a simpler way. Check the
[roadmap](docs/project/IMPLEMENTATION_ROADMAP.md) and [feature matrix](docs/project/FEATURE_MATRIX.md)
first, in case it's already planned.

## Changing the code

1. Set up Flutter and your platform's tools: [DEVELOPMENT.md](docs/DEVELOPMENT.md).
2. Fork the repository and create a branch from `dev`, where development
   happens. Open your pull request into `dev`; `dev` goes into `main` (and a
   release) through its own pull request.
3. Make your change, with tests. Most behaviour is tested against a real
   OpenSSH server that the tests start for you (`tool/setup_test_sshd.sh` gets
   one on Debian or Ubuntu without installing anything).
4. Before you push:

   ```bash
   dart format lib test tool integration_test
   flutter analyze
   flutter test
   ```

5. Open a pull request into `dev`. No GitHub Actions run on `dev` or on pull
   requests, so the checks in step 4 are what keeps a change from breaking
   the build: run them all, and say in the pull request which systems you
   tried. A maintainer can also start the Build check workflow by hand
   (Actions → Build check), which tests and builds the branch on all four
   systems and publishes nothing (see docs/RELEASING.md).

When `dev` is merged into `main`, the change is released automatically:
every push to `main` (except one that changes only documentation, or whose
commit message contains `[skip release]`) is tested and built on Linux,
Windows, macOS and Android, and published as a new version if all of that
passes (see [docs/RELEASING.md](docs/RELEASING.md)). That's why `main` must
always be releasable.

### Ground rules

These keep the app safe and private; pull requests that break them can't be
merged.

- **Local only.** No accounts, cloud services, telemetry or analytics. Any new
  network call must be one the user asked for, and must be listed in
  [docs/NETWORK_OPERATIONS.md](docs/NETWORK_OPERATIONS.md) (a test checks).
- **Secrets stay in the credential store.** Never put a password, token or
  private key in the database, settings, logs or a plain file.
- **Never weaken verification.** Host keys and TLS certificates are always
  checked; there is no "accept anything" option.
- **Ask before destroying.** Anything that deletes data or changes a server in
  a way that can't be undone asks first.
- **New dependencies are free and permissively licensed.** After adding or
  updating one, run `python3 tool/third_party_notices.py`: it rewrites
  THIRD_PARTY_NOTICES.txt and the app's licence page, and stops on a licence
  that needs a decision (such as the GPL). Bundled files that are not Dart
  packages (fonts, icons, binaries) need an entry in that script too.
- **Database changes need a migration** and a test that upgrades a real old
  database: see "Database changes" in [DEVELOPMENT.md](docs/DEVELOPMENT.md).
- **Don't claim more than you tested.** If something only works on the
  platforms you tried, say which in the pull request, and update
  [DEVELOPMENT_STATUS.md](docs/project/DEVELOPMENT_STATUS.md).

### Style

- Follow the existing structure: one folder per feature under `lib/features`,
  logic at the top and widgets in `ui/`. [ARCHITECTURE.md](docs/ARCHITECTURE.md)
  explains the layers.
- Lines up to 120 characters (`dart format` applies this), and no analyzer warnings.
- Interface text is short, plain and specific: "Couldn't connect: the server
  refused the key", not "An error occurred".

## Licence of contributions

handuLINK is licensed under the [Apache License 2.0](LICENSE). Unless you say
otherwise, anything you submit for inclusion is under that licence too
(section 5 of the licence), so only submit work you have the right to
license that way. Keep the copyright and licence notices in any third-party
code you bring in, and add it to THIRD_PARTY_NOTICES.txt as described above.

## Screenshots

The screenshots in the README come from the real app, driven against an SSH
server on your computer: run `tool/screenshots.sh` to update them after a
visible change.
