# FAQ and troubleshooting

## General

**Is it free?**
Yes. There is no paid version, no account and no subscription.

**Does it send my data anywhere?**
No. There is no server of ours to send it to. The app connects only to the
servers you tell it to, and to GitHub once a day to check for a new version
(Settings → About turns that off). [NETWORK_OPERATIONS.md](NETWORK_OPERATIONS.md)
lists every network call in the code.

**Where are my passwords stored?**
In your operating system's credential store (Windows Credential Manager, macOS
Keychain, GNOME Keyring or KWallet, Android Keystore), never in the app's
database or in a plain file. See [SECURITY.md](../SECURITY.md).

**Can I sync my servers between computers?**
Not automatically: there is no cloud. Export from one computer (Settings →
Backup & data → Export, encrypted if you include secrets) and import on the
other. Keeping the file in a folder you already sync works too.

**Can I use my existing OpenSSH setup?**
Yes. **Import → OpenSSH config** reads `~/.ssh/config` with its `Include`,
`ProxyJump` and `IdentityFile` lines, and **Known hosts → Import known_hosts**
reads your `~/.ssh/known_hosts`. On the desktop the app can also use your
running SSH agent.

**Does it support Telnet, RDP, VNC or serial?**
Not yet: the app is SSH and SFTP today. The [roadmap](project/IMPLEMENTATION_ROADMAP.md)
lists what's planned.

**Does the server monitor need an agent on the server?**
No. It reads standard Linux files (`/proc`, `df`) over your SSH connection,
only while the monitor is open, and only on servers whose command policy
allows it. It supports Linux servers.

## Connecting

**"Host key changed" / the app refuses to connect**
The server's identity key is different from the one the app remembered. This
is expected after a server is reinstalled or its keys regenerated, and is
also exactly what an attacker intercepting the connection would cause. If you
know why it changed, choose **Replace key & connect**. If you don't, stop and
ask the server's administrator.

**"Permission denied" / authentication failed**
- Check the user name.
- For a key, check that its public key is in `~/.ssh/authorized_keys` on the
  server (**SSH keys → Copy public key**).
- Some servers turn password login off; use a key.
- If the key has a passphrase you saved, try **SSH keys → Forget saved
  passphrase** and connect again.

**"Connection timed out" or "refused"**
The server didn't answer, or nothing is listening on that port. Check the
address and port, that the server is on, and any firewall or VPN in the way.
**Check reachability** in the connection's menu tests this without logging in.
If the server is only reachable through another one, set that one as the
**jump host**.

**My connection drops when idle**
Lower **Keep-alive** in the connection's editor (or Settings → SSH for all
servers) from its default of 30 seconds, for example to 15 seconds.

**Can I connect through a bastion / jump host?**
Yes: set **Jump host** in the connection's editor. Jump hosts can be chained,
and imported from `ProxyJump` lines.

## Terminal

**Ctrl+C, Ctrl+W or Ctrl+R don't do what the app does / do what the shell does**
On Windows and Linux, app shortcuts use <kbd>Ctrl</kbd>+<kbd>Shift</kbd> so that
plain <kbd>Ctrl</kbd> keys reach your programs. Copy is
<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>C</kbd> and paste
<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>V</kbd>.

**Characters look wrong, or lines wrap oddly**
Make sure the server's locale is UTF-8 (`locale` should show `UTF-8`). Inside
`tmux` or `screen`, start them after the terminal has its final size, or detach
and reattach.

**Pasting asks me to confirm**
Pasting several lines at once asks first, so a stray paste can't run a list of
commands. Settings → Terminal turns this off.

## Files

**Transfers are slower than with other tools**
The app agrees on the fastest encryption that both sides support: on Windows
AES-GCM, which Windows speeds up, and elsewhere ChaCha20-Poly1305, or AES-CTR
on servers without it (some FIPS setups). Many small files go faster with
more transfers at once: Settings → SFTP & transfers.

## Linux

**"No system keyring is available" at start-up / passwords aren't saved**
The app needs a Secret Service keyring: GNOME Keyring, KWallet or KeePassXC.
Install one, make sure it's unlocked, and restart the app. The app never falls
back to saving secrets in a plain file.

**The app doesn't start on Ubuntu 22.04 / Debian 12**
The released builds need glibc 2.38 or newer. Build the app from source on
that system ([DEVELOPMENT.md](DEVELOPMENT.md)).

**The AppImage doesn't start**
Make it executable (`chmod +x`), and install FUSE 2 if your system lacks it
(`libfuse2` on Ubuntu and Debian).

## macOS

**"handuLINK can't be opened" / "Apple could not verify…"**
The app isn't notarised by Apple yet. Open it once, then go to **System
Settings → Privacy & Security** and click **Open Anyway**.

## Windows

**"Windows protected your PC"**
Click **More info**, then **Run anyway**. The installer isn't signed with a
paid certificate yet. If there is no **Run anyway** button, **Smart App
Control** is on and blocks all unsigned programs; see
[Installing](INSTALL.md#windows).

**The SSH agent option doesn't find my keys**
The app uses the Windows OpenSSH agent. Start the **OpenSSH Authentication
Agent** service and add your keys with `ssh-add`.

## Android

**Play Protect says the app is unsafe or harmful**
Play Protect warns about apps it doesn't know that come from outside the Play
Store. Check the APK against `SHA256SUMS`, then tap **More details → Install
anyway**. See [Installing](INSTALL.md#android) for what to do when that button
is missing.

**Sessions disconnect when the screen is off**
Allow the app's notification, and in Android's battery settings set the app to
**Unrestricted**. Some phone makers stop background apps aggressively; the app
reconnects when you return to it.

**How do I press Esc, Tab or arrow keys?**
Use the row of extra keys above the keyboard. <kbd>Ctrl</kbd> and
<kbd>Alt</kbd> stay pressed for the next key you type.

## Updates

**The update banner says "Download" instead of "Update now"**
The app couldn't tell how it was installed (for example, a copy you built
yourself), so it opens the release page for you to download the right file.

**An update failed**
Nothing is installed unless the download matches the release's `SHA256SUMS`.
Try again later, or download the new version from the
[releases page](https://github.com/hhandoo/handu-link/releases/latest)
and install it over the old one. Your data is kept.

## Still stuck?

[Open an issue](https://github.com/hhandoo/handu-link/issues/new/choose).
Settings → Diagnostics has a report with secrets removed that you can paste
into it. For a security problem, follow [SECURITY.md](../SECURITY.md) instead.
