# Renaming the app

| What | Where |
| --- | --- |
| Name shown in the app | `APP_NAME` and `APP_SHORT_NAME` build defines, or the defaults in `lib/app/configuration/app_identity.dart` |
| Icon | `tool/generate_icons.dart` |
| Linux | `APPLICATION_ID` and `BINARY_NAME` in `linux/CMakeLists.txt`, the title in `linux/runner/my_application.cc`, the `.desktop` file (its name and `StartupWMClass` must match the application id), `tool/package_linux.sh` |
| macOS | `macos/Runner/Configs/AppInfo.xcconfig`, the names in `macos/Runner/Info.plist`, `tool/package_macos.sh` |
| Windows | `windows/runner/Runner.rc`, the title in `windows/runner/main.cpp`, `packaging/windows/handu_ssh_manager.iss` |

After the first release, do not change:

- `secretNamespace` in `app_identity.dart`: saved passwords and keys would no
  longer be found.
- The Linux application id, macOS bundle id or Windows company and product names:
  the data folder moves with them.
- `AppId` in the Inno Setup script: upgrades would install a second copy.
