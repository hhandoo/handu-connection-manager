# Installing Handu Connection Manager

Download the file for your system from the
[latest release](https://github.com/hhandoo/handu-connection-manager/releases/latest).
Every release has the same files; only the version number in their names
changes.

| Your system | File |
| --- | --- |
| Windows 10 or 11, 64-bit | `handu-connection-manager-<version>-windows-x64-setup.exe` |
| macOS 12 or later, Intel or Apple Silicon | `handu-connection-manager-<version>-macos.dmg` |
| Android 7 or later | `handu-connection-manager-<version>-android.apk` |
| Ubuntu 24.04 or later, Debian 13 or later | `handu-connection-manager-<version>-linux-x64.deb` |
| Fedora | `handu-connection-manager-<version>-linux-x64.rpm` |
| Any other 64-bit Linux | `handu-connection-manager-<version>-linux-x64.AppImage` or `.tar.gz` |

The app is free and doesn't come from an app store, so each system asks you to
confirm it the first time. The steps below show what to click.

## Windows

1. Run the `…-windows-x64-setup.exe` file.
2. If **Windows protected your PC** appears, click **More info**, then
   **Run anyway**. (The installer isn't signed with a paid certificate yet.)
3. Follow the installer. It adds a Start menu entry, and optionally a desktop
   icon.

To uninstall: **Settings → Apps → Installed apps → Handu Connection Manager →
Uninstall**.

## macOS

1. Open the `.dmg` file and drag **Handu Connection Manager** into
   **Applications**.
2. Open it from Applications. macOS says it can't check the app for malicious
   software: click **Done** (or **OK**).
3. Open **System Settings → Privacy & Security**, scroll down, and click
   **Open Anyway** next to Handu Connection Manager. Confirm with your password.

You only do this once. The app runs natively on both Intel and Apple Silicon
Macs. It stores secrets in your login keychain; macOS may ask whether the app
may use it.

To uninstall: drag the app from Applications to the Bin.

## Linux

### Ubuntu and Debian (`.deb`)

```bash
sudo apt install ./handu-connection-manager-*-linux-x64.deb
```

### Fedora (`.rpm`)

```bash
sudo dnf install ./handu-connection-manager-*-linux-x64.rpm
```

### Any distribution (AppImage)

```bash
chmod +x handu-connection-manager-*-linux-x64.AppImage
./handu-connection-manager-*-linux-x64.AppImage
```

If it doesn't start, your system may be missing FUSE 2 (`libfuse2` on Ubuntu and
Debian, `fuse-libs` on Fedora).

### Any distribution (`.tar.gz`)

```bash
mkdir -p ~/.local/opt
tar -xzf handu-connection-manager-*-linux-x64.tar.gz -C ~/.local/opt
```

Then run `handu_connection_manager` from the extracted folder.

### What Linux needs

- **A keyring** for saving passwords and keys: GNOME Keyring, KWallet or
  KeePassXC (any Secret Service provider). Most desktops have one. Without
  it the app can't save passwords or keys (it never falls back to a plain
  file), but you can still type a password each time you connect.
- **glibc 2.38 or newer** (Ubuntu 24.04, Debian 13, Fedora 39 and later). On
  older systems the app won't start; build it from source on that system
  instead (see [DEVELOPMENT.md](../DEVELOPMENT.md)).

## Android

1. Download the `.apk` file on your phone.
2. Open it from your notifications or your **Downloads** folder.
3. If Android asks, allow your browser (or file manager) to **install unknown
   apps**, then go back and tap **Install**.

The first time the app installs an update, Android asks you to allow it to
install apps too: that permission is only used for the app's own updates.

To keep sessions alive while the screen is off, allow notifications when
asked; the app shows one while connections are open.

## Checking a download

Each release has a `SHA256SUMS` file listing the checksum of every file. To
check that your download is complete and unchanged:

**Linux and macOS**

```bash
sha256sum --check --ignore-missing SHA256SUMS      # Linux
shasum -a 256 --check --ignore-missing SHA256SUMS  # macOS
```

**Windows (PowerShell)**

```powershell
Get-FileHash .\handu-connection-manager-*-windows-x64-setup.exe -Algorithm SHA256
```

and compare the result with the line for that file in `SHA256SUMS`.

The app's own updater does this check for you before installing anything.

## Updating

The app checks for a new version about once a day and shows a banner when
there is one. Click **Update now**: it downloads the new version, checks it,
installs it and restarts. Your connections, keys and settings are kept.

You can also install a newer version over the old one by hand, the same way
you installed it the first time.

Version 0.1.0 had no updater: if you have it, install the latest version by
hand once. Updates are automatic from then on.

## Your data when you update or uninstall

Updates keep everything. Before upgrading its database, the app saves a copy
of the old one.

Uninstalling removes the program but not your data. To remove that too, see
[Where your data is kept](USER_GUIDE.md#where-your-data-is-kept).
