# Development

## Setup

Flutter 3.50.3 or later on the stable channel, plus the platform toolchain:

**Linux (Debian/Ubuntu)**

```bash
sudo apt-get install -y clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-14-dev libsecret-1-dev
```

Saving passwords also needs a running Secret Service keyring, such as GNOME
Keyring, KWallet or KeePassXC.

**macOS**: Xcode 15 or later. **Windows**: Visual Studio 2022 with "Desktop
development with C++".

**Android** (from any of them): JDK 17 or later, and the Android SDK with its
licences accepted. Android Studio installs both. Check with `flutter doctor`.

```bash
flutter pub get
flutter run -d linux
```

## Before you commit

```bash
dart format lib test tool integration_test
flutter analyze
flutter test
```

## Tests

| Folder | What it covers |
| --- | --- |
| `test/unit` | Parsers, known hosts, key codec, redaction, snippets, pane layout |
| `test/data` | Repositories, vault, backups, migrations, database recovery |
| `test/widget` | The real app shell: every page at two window sizes and at phone size (upright and sideways), dialogs, app lock |
| `test/integration` | A real OpenSSH server: authentication, host keys, shells, SFTP, forwarding, and the whole app driven live |

The integration tests start their own `sshd` as your user, on a random port on
127.0.0.1, with throwaway keys. They skip themselves if there is no server
binary. To get one on Debian or Ubuntu without installing anything:

```bash
tool/setup_test_sshd.sh
```

Elsewhere, install OpenSSH server or point `SSHD_ROOT` at a folder that contains
`usr/sbin/sshd` and `usr/lib/openssh`.

A server without root cannot check passwords, so successful password login is
tested only when these are set (the release workflow does this):

```bash
SSH_TEST_HOST=127.0.0.1 SSH_TEST_PORT=2222 SSH_TEST_USER=someone SSH_TEST_PASSWORD=… flutter test test/integration/password_auth_test.dart
```

To test the native app itself, including the window and the system keyring, run
this in a desktop session. It opens a window for about ten seconds, keeps its
data in a temporary folder and deletes the secrets it stores:

```bash
flutter test integration_test -d linux
```

Skip integration tests with `flutter test --exclude-tags integration`. Save
screenshots of the live test with `SHOTS_DIR=/some/folder`.

To see every page at phone size, save pictures of them:

```bash
flutter test --update-goldens --dart-define=PHONE_SHOTS=/some/folder test/widget/phone_test.dart
```

The README's screenshots (`docs/screenshots`) come from the real app driven
against a local sshd, with real terminal output and real monitor figures from
your computer. Retake them on Linux after a visible change; it takes about 15
minutes, because the monitor's live view needs that long to fill:

```bash
tool/screenshots.sh
```

Widget tests call `expectNoOverflow`, because shadcn_flutter's own `Row` and
`Column` draw outside their bounds without reporting an error.

## Database changes

1. Change `lib/data/database/tables.dart`.
2. Raise `AppMigrations.currentVersion` and add a `case` to `_step` in
   `lib/data/migrations/migrations.dart`.
3. Regenerate the code, dump the schema and refresh the test helpers:

```bash
dart run build_runner build --delete-conflicting-outputs
dart run drift_dev schema dump lib/data/database/app_database.dart drift_schemas/
dart run drift_dev schema generate drift_schemas/ test/data/generated/
```

`test/data/database_test.dart` then upgrades every earlier schema to the new one.
A schema version that has been merged is never edited: a further change gets a
new version. Update [docs/DATABASE_SCHEMA.md](docs/DATABASE_SCHEMA.md) as well.

## Icons

The icon is drawn by code. After changing it:

```bash
flutter test tool/generate_icons.dart
```
