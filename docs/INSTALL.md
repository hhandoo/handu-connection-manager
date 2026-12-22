# Installing handuLINK

Download the file for your system from the
[latest release](https://github.com/hhandoo/handu-link/releases/latest).
Every release has the same files; only the version number in their names
changes.

| Your system | File |
| --- | --- |
| Windows 10 or 11, 64-bit | `handu-link-<version>-windows-x64-setup.exe` |
| macOS 12 or later, Intel or Apple Silicon | `handu-link-<version>-macos.dmg` |
| Android 7 or later | `handu-link-<version>-android.apk` |
| Ubuntu 22.04 or later, Debian 12 or later | `handu-link-<version>-linux-x64.deb` |
| Fedora | `handu-link-<version>-linux-x64.rpm` |
| Any other 64-bit Linux | `handu-link-<version>-linux-x64.AppImage` or `.tar.gz` |

The app is free and doesn't come from an app store, so each system asks you to
confirm it the first time. The steps below show what to click.

## Windows

1. Run the `…-windows-x64-setup.exe` file.
2. If **Windows protected your PC** appears, click **More info**, then
   **Run anyway**. (The installer isn't signed with a paid certificate yet.)
3. Follow the installer. It adds a Start menu entry, and optionally a desktop
   icon. It also registers `handulink://` links for your account; they do
   nothing until you turn them on in Settings → Integrations → Launch links,
   and uninstalling removes the registration.

**Smart App Control.** On a new Windows 11 PC with **Smart App Control** turned
on, Windows refuses every program that isn't signed with a trusted
certificate, and offers no "Run anyway". handuLINK's installer isn't signed
yet, so on such a PC it is blocked. Until it is signed, the only way to
install it is to turn Smart App Control off under **Windows Security → App & browser control → Smart App
Control settings** (Windows lets you turn it back on only by resetting or
reinstalling Windows). Signed releases are planned; see
[docs/RELEASING.md](RELEASING.md#code-signing).

To uninstall: **Settings → Apps → Installed apps → handuLINK →
Uninstall**.

## macOS

1. Open the `.dmg` file and drag **handuLINK** into
   **Applications**.
2. Open it from Applications. macOS says it can't check the app for malicious
   software: click **Done** (or **OK**).
3. Open **System Settings → Privacy & Security**, scroll down, and click
   **Open Anyway** next to handuLINK. Confirm with your password.

You only do this once. The app runs natively on both Intel and Apple Silicon
Macs. It stores secrets in your login keychain; macOS may ask whether the app
may use it.

- **Touch ID** can unlock the app lock on Macs that have it.
- **Security keys (FIDO2)** need an OpenSSH agent with FIDO support, such as
  Homebrew's `openssh`: the agent that comes with macOS has none.
- **Serial ports** are the `/dev/cu.*` devices; no driver or program is needed
  beyond the adapter's own driver.
- `handulink://` links are not passed to the app on macOS in this release;
  `--open` on the command line works.

To uninstall: drag the app from Applications to the Bin.

## Linux

### Ubuntu and Debian (`.deb`)

```bash
sudo apt install ./handu-link-*-linux-x64.deb
```

### Fedora (`.rpm`)

```bash
sudo dnf install ./handu-link-*-linux-x64.rpm
```

### Any distribution (AppImage)

```bash
chmod +x handu-link-*-linux-x64.AppImage
./handu-link-*-linux-x64.AppImage
```

If it doesn't start, your system may be missing FUSE 2 (`libfuse2` on Ubuntu and
Debian, `fuse-libs` on Fedora).

### Any distribution (`.tar.gz`)

```bash
mkdir -p ~/.local/opt
tar -xzf handu-link-*-linux-x64.tar.gz -C ~/.local/opt
```

Then run `handu_link` from the extracted folder.

### What Linux needs

- **A keyring** for saving passwords and keys: GNOME Keyring, KWallet or
  KeePassXC (any Secret Service provider). Most desktops have one. Without
  one the app still opens, but it cannot save passwords, keys or passphrases
  (you type them when asked, or use the SSH agent), and command history stays
  off. It never falls back to keeping them in a plain file.
- **glibc 2.35 or newer** (Ubuntu 22.04, Debian 12, Fedora 36 and later).
  The packages are built on Ubuntu 22.04, and the build stops if anything
  would need a newer glibc. They are install-tested on Ubuntu 22.04 and
  24.04, Debian 12 and 13, and recent Fedora. On older systems the app won't
  start; build it from source on that system instead (see
  [DEVELOPMENT.md](DEVELOPMENT.md)).
- **Command history** keeps its encryption key in the same keyring; without
  one, its switch is turned off and says why.

### Serial ports on Linux

Serial devices such as `/dev/ttyUSB0` usually belong to the `dialout` group
(`uucp` on Arch). If opening one fails with "permission denied", add your
user to that group, then log out and in again:

```bash
sudo usermod -aG dialout $USER
```

Baud rates other than the standard ones need Linux 2.6.36 or later.

### handulink:// links on Linux

The `.deb` and `.rpm` packages install a launcher that registers the
`handulink` link type (`x-scheme-handler/handulink`, run as
`handu-link %u`). A bare AppImage or the `.tar.gz` register nothing. Links
do nothing until you turn them on in Settings → Integrations → Launch links.

## Android

1. Download the `.apk` file on your phone.
2. Open it from your notifications or your **Downloads** folder.
3. If Android asks, allow your browser (or file manager) to **install unknown
   apps**, then go back and tap **Install**.

The first time the app installs an update, Android asks you to allow it to
install apps too: that permission is only used for the app's own updates.

**Google Play Protect.** Play Protect checks every app installed from outside
the Play Store. An app it has not seen before, from a developer Google has
not verified, can get a warning such as "Unsafe app blocked" or "This app may
be harmful", even though nothing in it is harmful. handuLINK is not on the Play
Store yet, so this can happen. To install it anyway:

1. Check the file first: its SHA-256 must match the line for it in the
   release's `SHA256SUMS` (see [Checking a download](#checking-a-download)).
2. On the warning, tap **More details**, then **Install anyway**.
3. If there is no such button, open the **Play Store → your profile picture →
   Play Protect → ⚙ Settings**, turn off **Scan apps with Play Protect** for
   the install, and turn it back on right after.

Every release of the app is signed with the same key, so Android refuses an
APK that someone else built and signed as an update. Ending these warnings for
good means Google itself has to recognise the app: through the Play Store, or
by registering the developer and the app with Android's developer verification.
That is planned; see [docs/RELEASING.md](RELEASING.md#code-signing).

To keep sessions alive while the screen is off, allow notifications when
asked; the app shows one while connections are open.

On Android 7 or later the app lock can be unlocked with a fingerprint or face
(the app asks for the biometric permission). Serial adapters, cloud import,
Ansible, launch links, agent forwarding and security keys are not available
on Android.

## Programs the app can use

Some features run a program you install yourself. Nothing is bundled, and
the app finds them on `PATH` and in their usual install folders; Settings →
Integrations → Program paths takes a full path otherwise.

| Feature | Needs | Systems |
| --- | --- | --- |
| Cloud import | The AWS CLI (`aws`), `doctl` or the Azure CLI (`az`), signed in | Windows, macOS, Linux |
| Ansible | `ansible-playbook` (ansible-core) and OpenSSH 8.5 or later, with `ssh-keygen` | macOS, Linux |
| SSH agent, agent forwarding | `ssh-agent` (macOS, Linux) or the OpenSSH Authentication Agent service (Windows) | Windows, macOS, Linux |
| Security keys (FIDO2) | An agent with FIDO support: OpenSSH 8.2 or later on Linux, the Windows OpenSSH agent 8.9 or later, Homebrew's OpenSSH on macOS | Windows, macOS, Linux |

On Windows, **Windows Hello** (face, fingerprint or PIN) can unlock the app
lock once it is set up in Windows; it is not offered in a Remote Desktop
session.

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
Get-FileHash .\handu-link-*-windows-x64-setup.exe -Algorithm SHA256
```

and compare the result with the line for that file in `SHA256SUMS`.

The app's own updater does this check for you before installing anything.

## Updating

The app checks for a new version about once a day and shows a banner when
there is one. Click **Update now**: it downloads the new version, checks it,
installs it and restarts. Your connections, keys and settings are kept.

You can also install a newer version over the old one by hand, the same way
you installed it the first time.

Copies of 0.3.1 or earlier cannot update themselves to the current releases
(0.1.0 had no updater, and the file names changed after 0.3.1): install the
latest version by hand once, over your copy. Updates are automatic from
0.3.2 on.

## Your data when you update or uninstall

Updates keep everything. Before upgrading its database, the app saves a copy
of the old one.

Uninstalling removes the program but not your data. To remove that too, see
[Where your data is kept](USER_GUIDE.md#where-your-data-is-kept).
