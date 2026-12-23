# Changelog

What changed in each release of handuLINK. The release workflow copies the
section of the version it publishes into that release's notes on GitHub,
and the app shows them in Settings → About → What's new.

Add a `## <next version>` section before merging to `main`; leave out
screenshots, the app does not show them.

## 0.4.4

### A better app icon on Android and Windows

- On Android the crest now sits on a light tile, where its navy shield and
  gold eagle stand out, instead of disappearing into a black one.
- Launchers with themed icons (Android 13 and later) now tint handuLINK
  like your other apps: a shield with the eagle cut out of it.
- On Windows, installing an update now tells Explorer to refresh its icons,
  so shortcuts from an earlier version show the new logo.

## 0.4.3

### Easier to use with a keyboard, a screen reader or large text

- The focus ring on buttons, fields and switches now stands out in every
  accent color, in light and dark.
- Group actions and terminal tab actions open from the keyboard with
  Shift+F10 or the Menu key.
- Tables show when they have focus and mark the selected row with a bar.
  Selected files keep readable dates and permissions.
- The phone's bottom navigation and the Local/Server switch in the file
  browser can be used with a keyboard.
- Quick connect's fields keep their names for screen readers after you type.
  Messages about a page that could not load are read out.
- With large text, page headers, buttons and rows wrap or grow instead of
  being cut off, including the connection details, the overview, the SFTP
  connections list, the About page and checkbox labels on phones.
- Two status colors and the favorite star are easier to see in light mode.

### Fixes

- If only the SFTP connections cannot be read, the overview still shows
  your SSH connections, and the SFTP section offers Retry on its own.
- On a narrow window, the connections page shows a group chooser while a
  connection is open.

## 0.4.2

### A new logo

- A new crest: a blue shield with a gold eagle. It is the app icon on every
  system, the splash screen and the About page; the smallest Windows icon
  sizes use their own sharper drawings.

### A refined look

- A new accent, crest gold, taken from the logo. It is the default for new
  installs; if you chose an accent before, you keep it (Settings →
  Appearance lists gold first).
- New type: IBM Plex Sans for the interface and IBM Plex Mono for hosts,
  paths, commands and figures. Both are bundled with the app, so nothing
  is downloaded.
- Calmer surfaces in dark and light, with clearer contrast for quiet text
  and for every status and environment colour.
- Environments are easier to tell apart. A coloured rail along the edge
  marks a connection's environment in the connection list, on terminal
  tabs and panes, on server monitor cards and on port forwarding rules.
  A Production terminal also gets a red frame and says "Production" in
  its toolbar and the status bar.
- Section headings are in sentence case throughout, and pages share one
  way of laying out their sections.
- Connections: the address is in mono and keeps most of the width on
  narrow screens; the group shows behind a folder icon; tags read
  `#tag`. "New SSH connection" and "All environments" replace the older
  labels.
- Overview: counts that link to their pages, then quick connect, recent
  connections and favorites, with SFTP, groups and activity beside them.
- File browser: "Local" and "Remote" pane titles, mono paths and aligned
  figures.
- Server monitor: compact current figures with sparklines, and the
  monitor's state beside the server's name.
- Proxies read "name (address)" in lists.

### Easier to use with a keyboard, a screen reader or large text

- Focus is always visible: a solid ring with enough contrast in every
  accent, light and dark. Field borders, error text and the violet accent's
  buttons now have enough contrast too.
- More can be reached with the keyboard: the tab bar and its close buttons,
  the search box, the command palette's launcher, row actions in the
  connection list (they appear when the row has focus), the terminal's
  find options and the Dismiss button on messages.
- Fields are announced with their name, and a problem with a value is
  announced when it appears. Save takes you to the first field that needs
  attention.
- A failed connection shows an alert icon, and selected files are marked
  by more than a tint.
- Bars, rows and the status bar grow with large text instead of cutting it
  off, and the connections page fits small windows by hiding the group
  tree while a connection is open.
- Small buttons are at least 24 pixels, and larger on phones.
- With reduced motion turned on in your system, the app stops sliding,
  fading and pulsing.
- Error messages stay for 15 seconds (hold the pointer over one to keep
  it), and each is also written to the log in Settings → Diagnostics.

### Clearer when something goes wrong

- A page that cannot read its data says so, with Retry, instead of
  looking empty. A failed database read no longer shows the welcome screen.
- Empty lists say why: "Clear filters" when a search hides everything,
  "New connection here" in an empty group.
- Connecting, testing a connection and deleting several files show their
  progress; deleting can be stopped between files.
- In the file browser, typing Backspace or Delete in the path field edits
  the path instead of going up a folder or deleting the selection.
- Transfers count completed, failed and cancelled separately, a failed
  transfer shows its whole error, and Retry is offered again after you
  reconnect.
- Copying anything confirms it. Counts read "1 connection", not
  "connection(s)". The same action has the same name everywhere
  ("Duplicate tab", "Delete…").
- Importing known hosts: Cancel now cancels.
- The command palette lists only commands that work where you are.

### Privacy and licences

- A one-time note on the overview says the app checks GitHub for new
  versions once a day, and where to turn that off.
- The diagnostics report and the export dialog say what they still
  contain (names and paths; text you typed), so you can check before you
  share them. Saved Ansible logs are now readable only by you on Linux and
  macOS, like the app's other saved files.
- PRIVACY.md lists what the app keeps, for how long, what leaves your
  device and how to remove it.
- The app's licence page now also lists the fonts' and other components'
  licences on Android, and the AppImage's runtime is credited, with its
  source code published next to each AppImage.

## 0.4.1

### Fixes

- Linux: on KDE Plasma and other desktops that draw their own window
  frames, the window showed two title bars, the desktop's and the app's,
  with two sets of window buttons and two logos. The app's title bar is
  now the only one. With Settings → Title bar set to System, the
  window gets a GTK title bar instead.

## 0.4.0

### Connections and security

- Proxies: SSH and SFTP connections can reach their server, or its first jump host, through a saved SOCKS5 or HTTP CONNECT proxy (Settings → Network). A proxy password is kept in your system's credential store. SOCKS5 lets the proxy look up host names, as Tor needs. If the proxy fails, the connection fails: it never falls back to connecting directly.
- Deleting a proxy that connections, SFTP connections or groups use asks where they should go instead: another proxy, or "No proxy: connect directly".
- Agent forwarding per connection or group: Off (the default), Ask before each use, or On. Ask confirms each key the first time a server wants it, once or for the rest of the connection. Turning it on for a Production server asks first. Every signature a server asks for is recorded in Activity (the key's fingerprint only).
- "Agent key" pins the one agent key (and its certificates) a connection offers.
- Environment variables per connection or group. Values whose names look secret (TOKEN, PASSWORD, KEY…) are masked and kept only in the credential store. They are sent to interactive shells only, and the server must allow them (AcceptEnv); if it refuses one, the terminal says so and carries on.
- SSH certificates: SSH keys → "Attach a certificate…", pasted or from a file. A file is read again at every connection, so renewed certificates are picked up. An expired certificate is skipped and the plain key is tried.
- FIDO2 security keys (sk-ed25519, sk-ecdsa) through your SSH agent only: the app keeps the public key, the agent holds the key and signs. The app asks you to touch the key and waits up to 60 seconds. Security keys are not included in exports. Not on Android.
- Group settings: right-click a group → "Group settings…" sets the username, port, login, jump host, proxy, timeouts, terminal profile, startup command, variables, agent forwarding and command policy for its connections. Existing connections keep their own values until you choose the group's. Saving lists the connections whose behaviour would change and asks first. SFTP connections never take group settings.
- Deleting a group asks whether its connections keep the values they took from it or use the parent group's.
- When a connected server's saved settings change, the terminal shows "Reconnect to apply". The open tab keeps the settings it opened with.
- Biometric unlock of the app lock: Touch ID (macOS), Windows Hello, or fingerprint or face (Android), in Settings → Security. The app passphrase is still needed once after every start; only after that can biometrics unlock. Adding a fingerprint or face (Android, macOS) or changing the passphrase turns it off. Not available on Linux.
- Settings → Security → App passphrase → "Change…".

### Terminal

- Command history, off by default. Turn it on in Settings → Terminal, then choose "Remember commands on this server" in the terminal's history menu. Commands are encrypted on this device (AES-256-GCM, with the key in your credential store). Never kept: lines typed at password prompts, lines that start with a space, lines that look like they hold a password or token, lines matching your ignore patterns, and anything typed in a full-screen program. Telnet and serial sessions are never recorded. Up to 1,000 commands per server and 90 days by default. History is never put in backups or exports; "Clear all history…" also deletes the key.
- Command suggestions from the server's history and your snippets: Off, When I ask (Ctrl+Space, the default) or While I type. A suggestion is only typed when you choose it, never run. On phones they appear as chips above the key row.
- "Command history…" searches what a server remembers and types the chosen command without running it.

### Sessions

- Telnet connections, for switches and console servers: Endpoints → Add endpoint → Telnet connection, or `telnet host [port]` in Quick connect. They can go through a saved SSH connection (like `ssh -L`). Telnet is not encrypted, and the app says so in the editor, on the card, in the terminal and on the tab. No Telnet password is saved and the app never logs in by itself.
- Serial connections on Windows, macOS and Linux: Endpoints → Add endpoint → Serial connection, or `serial PORT [baud]` in Quick connect. Any baud rate, data bits, parity, stop bits, flow control, DTR/RTS, and Send break in the terminal toolbar. Android does not support serial adapters yet.
- Telnet and serial connections are in the command palette and open in a terminal tab.

### Automation and integrations

- Run a snippet on several servers: "Run on…" on a snippet, in the command palette or the terminal toolbar. Pick servers, groups or tags, see what each server's command policy allows, and confirm. A destructive command on 3 or more servers asks you to type the number of servers. Runs go 4 at a time with live output per server, Stop all and Re-run failed. Output stays in memory only.
- Import servers from a cloud (Windows, macOS, Linux): SSH connections → Import → From a cloud CLI. The app runs your installed and signed-in `aws`, `doctl` or `az` with read-only list commands, shows the account and a preview, and saves the servers you pick as connections. No password or key is copied and the app stores no cloud keys.
- Ansible (Linux and macOS, when `ansible-playbook` is installed): Automation → Ansible runs a playbook on saved servers, in check mode by default, with live output, Stop and Save log. There is no terminal, so only key or agent logins work; servers that use a password or a proxy are left out, with the reason. Host keys are checked against the keys you trusted in the app. Vault and sudo passwords are not supported. Not on Windows.
- Launch links: starting the app with `--open NAME` (or an id; `--open-sftp ID` for SFTP), for example `handu-link --open NAME` with the Linux packages, opens a saved connection; on by default on desktop. `handulink://open/ssh/ID` links work on Linux and Windows, off by default (Settings → Integrations → Launch links). A link names a saved connection only, never a host, user, password or command, and the app always asks before opening it. SSH and SFTP connection menus have "Copy command line" and "Copy launch link".

### Platform

- Android: the menu now opens from a hamburger button at the top left and slides in from the left. The bottom bar keeps Overview, Connections, Terminals and Files.
- Android: the Overview page is laid out for phones: one main button, two equal buttons below it, and figures in an even two-column grid whose labels are no longer cut short.
- About shows the handuLINK logo and what changed in each recent release, read from GitHub (only when update checks are on, or when you ask).
- Install guide: what to do when Google Play Protect warns about the app.
- Linux packages need glibc 2.35 or later (Ubuntu 22.04, Debian 12, Fedora 36 and newer), and the build now checks this.
- The Linux packages and the Windows installer register `handulink://` links; they do nothing until you turn links on.
- Settings → Platform support lists the new features and what each system can do.

### Fixes

- A connection is reused only when it goes the same way: same jump hosts, proxy, variables and agent key. File browsing, tunnels and the server monitor never use a connection that forwards your agent.
- The documentation said Windows keeps passwords in Credential Manager; the app keeps them in a file encrypted with Windows DPAPI for your account, as Settings → Security shows.

## 0.3.4

- SFTP: a file dragged onto the other pane is sent there; it no longer asks to replace the file with itself.
- Windows: the saved-passwords file keeps a backup and recovers from a damaged copy.
- Linux: the app opens without a keyring service, with saving passwords turned off, and runs as a single window.
- A password the server rejected is not offered again; a connection is reused only for the same host, port and user.
- Imports ask before taking startup commands or trusted host keys from a file; exports with passwords need a 12-character passphrase.
- Updates ask before closing open sessions and put the old version back if the new one fails to start.
- Bigger logo on the launch screen; the version next to the name in the title bar.
- Accessibility: keyboard access to the sidebar and connection lists, screen-reader names, better contrast.
- Licensed under Apache-2.0, with notices for every bundled package.

## 0.3.3

- Windows: closing the app is instant.
- A launch screen with the app's logo.
- Smoother scrolling and page changes.

## 0.3.2

- A window frame drawn by the app on Windows, macOS and Linux.
- Security hardening across connections, files and settings.

## 0.3.1

- New name and logo: handuLINK.
- The Jobs page was removed.
