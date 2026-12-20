# Renaming the app

| What | Where |
| --- | --- |
| Name shown in the app | `APP_NAME` build define, or the default in `lib/app/configuration/app_identity.dart` |
| Icon and splash screen | Replace `assets/branding/logo.png` (512 px, transparent background; also the splash screen's logo) and `assets/branding/app_mark.png` (the small logo next to the name in the app), then run `flutter test tool/generate_icons.dart`, which also makes Android's splash images |
| Linux | `APPLICATION_ID` and `BINARY_NAME` in `linux/CMakeLists.txt`, the title in `linux/runner/my_application.cc`, the `.desktop` file (its name and `StartupWMClass` must match the application id), `tool/package_linux.sh` |
| macOS | `macos/Runner/Configs/AppInfo.xcconfig`, the names in `macos/Runner/Info.plist`, `tool/package_macos.sh` |
| Android | `app_name` in `android/app/src/main/res/values/strings.xml`, `applicationId` in `android/app/build.gradle.kts`, `tool/package_android.sh` |
| Windows | `windows/runner/Runner.rc`, the title in `windows/runner/main.cpp`, `packaging/windows/handu_link.iss` |

After the first release, do not change:

- `secretNamespace` in `app_identity.dart`: saved passwords and keys would no
  longer be found.
- The Linux application id, macOS bundle id or Windows company and product names:
  the data folder moves with them.
- The Android `applicationId` and signing key: updates would install as a second
  app, or not at all.
- `AppId` in the Inno Setup script: upgrades would install a second copy.

## Names that stay as they are

The app is handuLINK, the repository `hhandoo/handu-link`, the Dart package
`handu_link` and the program `handu_link`. A few stored identifiers predate
that and stay unchanged, because changing them would lose people's data or
break upgrades:

- the application id `io.github.hhandoo.handu_connection_manager` (Linux
  data folder and launcher, Android `applicationId`, `secretNamespace` for
  saved passwords and keys) and the macOS bundle id;
- the database file name;
- the alias of the Android signing key in CI;
- the Inno Setup `AppId`.

The Windows data folder follows the product name. Releases up to 0.3.0 used
another one; `lib/data/migrations/data_folder_migration.dart` moves that
folder's data across once. The Linux packages replace the earlier package
name, the Windows installer removes the earlier program file, and exports
from earlier releases still import.
