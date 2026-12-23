# Renaming the app

| What | Where |
| --- | --- |
| Name shown in the app | `APP_NAME` build define, or the default in `lib/app/configuration/app_identity.dart` |
| Icon and splash screen | Replace `assets/branding/logo.png` (512 px, transparent background; also the splash screen's logo) and `assets/branding/app_mark.png` (the small logo next to the name in the app), then run `flutter test tool/generate_icons.dart`, which also makes Android's splash images |
| Linux | `APPLICATION_ID` and `BINARY_NAME` in `linux/CMakeLists.txt`, the title in `linux/runner/my_application.cc`, the `.desktop` file (its name and `StartupWMClass` must match the application id), `tool/package_linux.sh` |
| macOS | `macos/Runner/Configs/AppInfo.xcconfig`, the names in `macos/Runner/Info.plist`, `tool/package_macos.sh` |
| Android | `app_name` in `android/app/src/main/res/values/strings.xml`, `applicationId` in `android/app/build.gradle.kts`, `tool/package_android.sh` |
| Windows | `windows/runner/Runner.rc`, the title in `windows/runner/main.cpp`, `packaging/windows/handu_link.iss` |

## The icon package

`assets/branding` holds the favicon package as supplied: `logo.png` (its
512 px image), `app_mark.png` (its 192 px image), `apple-touch-icon.png`
(180 px), `favicon-16x16.png`, `favicon-32x32.png` and `favicon.ico`
(16 and 32 px). `tool/generate_icons.dart` makes every platform icon from
`logo.png`, except the 16 and 32 px entries of the Windows icon, which use
the package's own small favicons because they stay sharper.

| Platform | Made from |
| --- | --- |
| Windows (`app_icon.ico`, 16 to 256 px) | favicons at 16 and 32 px; `logo.png` scaled for 24, 48, 64, 128, 256 |
| macOS (`AppIcon.appiconset`, 16 to 1024 px) | `logo.png` with an 8% margin; 1024 px is scaled up from 512 |
| Linux (`packaging/linux/icon-*.png`, 64 to 512 px) | `logo.png` |
| Android launcher and splash | `logo.png`; the adaptive foreground keeps a 20% margin so the shield stays inside the launcher's 66 dp safe circle, on a light `icon_background` (#F5F2EC) so the navy shield and gold eagle stand out. The themed-icon layer (`ic_launcher_monochrome`) is made from `logo.png` too, see below |
| In the app | `app_mark.png` beside the name in the title bar; `logo.png` on the splash, lock screen and About |

The package has no vector (SVG) master, no image above 512 px, and no
single-colour variant. So the 1024 px macOS icon is scaled up, Linux ships
no scalable icon, and Android 13's themed icons use a layer derived from
the logo: `tool/generate_icons.dart` takes the shield's outline and cuts
out the eagle (the crest's gold and white areas, away from the gold rim,
lightly smoothed, largest area only), so a launcher with themed icons can
tint it like its other apps. A designer's SVG or 1024 px master, and a
drawn single-colour mark, would replace all three.

**Provenance (to be completed by the owner).** The repository does not record
who made the crest, with what tool, or on what terms, so it is covered by
nothing more than the repository's Apache-2.0 licence on its face. Record the
creator or tool, the date, and the licence or assignment here, and keep the
agreement or invoice outside the repository. See
[COMPLIANCE.md](COMPLIANCE.md).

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

## The repository page

GitHub's About box isn't stored in the repository, so set it by hand in the
repository's settings whenever the app's description changes, to match the
top of the README:

- **Description:** A fast, private SSH client for Windows, macOS, Linux and
  Android: terminals, SFTP file transfer, port forwarding and a live server
  monitor in one app. No account, no cloud, no telemetry.
- **Website:** the latest release,
  `https://github.com/hhandoo/handu-link/releases/latest`.
- **Topics:** `ssh`, `ssh-client`, `sftp`, `sftp-client`, `terminal`,
  `terminal-emulator`, `port-forwarding`, `ssh-tunnel`, `server-monitoring`,
  `flutter`, `dart`, `cross-platform`, `windows`, `macos`, `linux`,
  `android`, `desktop-app`, `privacy`.
- **Social preview** (Settings → General): `docs/social-preview.png`.
- Show **Releases** and hide **Packages** and **Deployments**, since the app
  ships only as release downloads.
