# FAQ and troubleshooting

## General

**Is it free?**
Yes. There is no paid version, no account and no subscription.

**Does it send my data anywhere?**
No. There is no server of ours to send it to. The app connects only to the
servers you tell it to, and to GitHub once a day to check for a new version
(Settings → About turns that off). That check sends nothing about you, though
GitHub sees your IP address, as with any web request. [PRIVACY.md](../PRIVACY.md)
says what the app stores and for how long. [NETWORK_OPERATIONS.md](NETWORK_OPERATIONS.md)
lists every network call in the code.

**Where are my passwords stored?**
In your operating system's credential store: the macOS Keychain, the Secret
Service on Linux (GNOME Keyring, KWallet, KeePassXC), Android storage
encrypted with a key in the Android Keystore, and on Windows a file encrypted
with DPAPI for your Windows account. Never in the app's database or in a
plain file. See [SECURITY.md](../SECURITY.md).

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
Telnet and serial, yes, since 0.4.0 (serial on Windows, macOS and Linux, not
Android yet): see [Telnet and serial connections](USER_GUIDE.md#telnet-and-serial-connections).
RDP, VNC, Mosh and a local terminal are not built yet. The
[roadmap](project/IMPLEMENTATION_ROADMAP.md) lists what's planned.

**Why is Telnet marked as not encrypted?**
Because it isn't: everything typed on a Telnet line, passwords included,
crosses the network as plain text. Use it only for devices that offer
nothing else, on a network you trust, or set the Telnet connection to go
through an SSH server close to the device so that only the last hop is
unencrypted.

**Does it remember the commands I type?**
Not unless you ask. Command history is off by default; when you turn it on
for a server, commands are kept encrypted on this device, never in the
backups or exports you make, and never from password prompts, full-screen programs, Telnet or serial
lines. See [Command history](USER_GUIDE.md#command-history).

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

**Can I connect through a SOCKS or HTTP proxy, or Tor?**
Yes: add the proxy in Settings → Network and choose it under **Proxy** in the
connection's editor. If the proxy is down, the connection fails instead of
going direct.

**My proxy only allows port 443**
Many HTTP proxies only connect to port 443. The proxy decides this, not the
app: make the SSH server (or a jump host) listen on 443 too, or use a SOCKS5
proxy.

**An environment variable isn't set on the server**
The server must allow it: OpenSSH only accepts the names listed in
`AcceptEnv` in `/etc/ssh/sshd_config`. The terminal shows a notice when the
server refuses one. Variables are sent to terminals only, not to the
commands the app runs by itself.

**My security key is never asked to be touched**
The app signs with a FIDO2 key through your SSH agent only. Check that an
agent is running and that the key is loaded (`ssh-add -l` lists it; add it
with `ssh-add` or `ssh-add -K`), that the agent supports FIDO keys (on macOS
the built-in one does not), and that the connection signs in with **SSH
agent**. The app waits 60 seconds for the touch.

**Is agent forwarding safe?**
Only with servers you trust: while you are connected, the server's root user
can use your keys. Choose **Ask before each use** so that each key needs your
OK, and check Activity, which records every signature.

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

**The app doesn't start on an older distribution**
The released builds need glibc 2.35 or newer (Ubuntu 22.04, Debian 12, Fedora
36 and later). On anything older, build the app from source on that system
([DEVELOPMENT.md](DEVELOPMENT.md)).

**Opening a serial port says "permission denied"**
Add your user to the group that owns the port, usually `dialout` (`uucp` on
Arch): `sudo usermod -aG dialout $USER`, then log out and in again.

**Why is there no fingerprint unlock on Linux?**
Linux has no standard fingerprint prompt that apps can use, so biometric
unlock is offered on macOS (Touch ID), Windows (Windows Hello) and Android
only. The passphrase works everywhere.

**handulink:// links don't open the app**
Turn links on in Settings → Integrations → Launch links. They need the
`.deb` or `.rpm` package, which registers the link type; an AppImage or the
`.tar.gz` do not.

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

**Can I use Ansible on Windows?**
No: Ansible itself does not run on Windows. Use it from WSL or a Linux server.

**Windows Hello accepts my PIN, not only my face or fingerprint**
That is how Windows Hello works for apps: it always accepts the Hello PIN.
The app passphrase is still needed once after every start.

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
into it. It still contains host names, user names, connection names and file
paths, so read it first and replace anything you don't want to be public. For a security problem, follow [SECURITY.md](../SECURITY.md) instead.
