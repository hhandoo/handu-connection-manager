# Renaming the app

| What | Where |
| --- | --- |
| Name shown in the app | `APP_NAME` build define, or the default in `lib/app/configuration/app_identity.dart` |
| Icon | Replace `assets/branding/logo.png` (512 px, transparent background) and `assets/branding/app_mark.png` (the small logo next to the name in the app), then run `flutter test tool/generate_icons.dart` |
| Linux | `APPLICATION_ID` and `BINARY_NAME` in `linux/CMakeLists.txt`, the title in `linux/runner/my_application.cc`, the `.desktop` file (its name and `StartupWMClass` must match the application id), `tool/package_linux.sh` |
| macOS | `macos/Runner/Configs/AppInfo.xcconfig`, the names in `macos/Runner/Info.plist`, `tool/package_macos.sh` |
| Android | `app_name` in `android/app/src/main/res/values/strings.xml`, `applicationId` in `android/app/build.gradle.kts`, `tool/package_android.sh` |
| Windows | `windows/runner/Runner.rc`, the title in `windows/runner/main.cpp`, `packaging/windows/handu_connection_manager.iss` |

After the first release, do not change:

- `secretNamespace` in `app_identity.dart`: saved passwords and keys would no
  longer be found.
- The Linux application id, macOS bundle id or Windows company and product names:
  the data folder moves with them.
- The Android `applicationId` and signing key: updates would install as a second
  app, or not at all.
- `AppId` in the Inno Setup script: upgrades would install a second copy.

## The handuLINK rename

The app was called Handu Connection Manager until 0.3.x. Only the name people
see changed: the window titles, launcher entries, installer and disk image
names, the text in the app and the repository (now `hhandoo/handuLINK`;
GitHub redirects the old address, so earlier versions still find updates).
These keep the old name on purpose, so that upgrades find the existing data,
saved passwords and installation:

- the Dart package `handu_connection_manager` and the executable name;
- the application id, bundle id, Android `applicationId` and Inno Setup `AppId`;
- `secretNamespace`, the database file name and the log file name;
- the release asset names (`handu-connection-manager-<version>-…`), which
  earlier versions look for when they update, and the Linux package name;
- the export format names inside backup files.
