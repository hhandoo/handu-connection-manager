# User guide

This guide walks through everything handuLINK does. New to the
app? Read [Your first connection](#your-first-connection), then come back to
the rest when you need it.

- [Your first connection](#your-first-connection)
- [Connections](#connections)
- [Signing in: passwords, keys and the SSH agent](#signing-in-passwords-keys-and-the-ssh-agent)
- [Host keys](#host-keys)
- [Terminals](#terminals)
- [Files (SFTP)](#files-sftp)
- [Port forwarding](#port-forwarding)
- [Snippets](#snippets)
- [The command palette](#the-command-palette)
- [Server monitor](#server-monitor)
- [Endpoints](#endpoints)
- [Activity](#activity)
- [Backups, export and moving to a new computer](#backups-export-and-moving-to-a-new-computer)
- [Settings](#settings)
- [Updates](#updates)
- [Android](#android)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Where your data is kept](#where-your-data-is-kept)

## Your first connection

1. Click **New SSH connection** on the **SSH connections** page, or press
   <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>N</kbd> (<kbd>⌘</kbd>+<kbd>N</kbd> on a Mac).
2. Fill in:
   - **Name**: anything that helps you recognise the server, such as `web-01`.
   - **Host**: its address, such as `web-01.example.com` or `192.168.1.20`.
   - **Port**: `22` unless the server uses another one.
   - **User name**: the account you log in with.
3. Choose how to sign in: a password, a key, or your SSH agent (see
   [Signing in](#signing-in-passwords-keys-and-the-ssh-agent)).
4. Click **Save**, then double-click the server.
5. The first time, the app shows the server's **host key fingerprint**. If you
   can, compare it with the one your server administrator gave you, then click
   **Trust & connect**. See [Host keys](#host-keys) for why this matters.

A terminal opens and you are in.

Just want to try a server once? **Quick connect**
(<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>O</kbd>) takes `user@host:port` and
connects without saving anything.

## Connections

<img src="screenshots/connections.png" alt="The connection list" width="800">

### Organising

- **Groups** are folders. Create one with the folder button above the group
  list, and choose a server's group in its editor. Groups can contain groups.
- **Tags** are free labels, such as `web`, `postgres` or `eu`. A server can have
  several. Filter by tag with the **All tags** menu.
- **Environment** marks a server as Production, Staging, Development or
  Testing. Production servers are shown in red, so you notice where you are.
- **Favourites** (the star) appear on the dashboard and under **Favorites**.
- **Recent** lists the servers you connected to last.

The search box matches names, addresses, user names, tags and groups. Sort by
name, last connected, most used, host or date added.

### Importing

Click **Import** on the connections page:

- **OpenSSH config** reads `~/.ssh/config` (or a file you choose), including
  `Include` files, `ProxyJump` and `IdentityFile`. You pick which hosts to
  import, and whether the keys named by `IdentityFile` are imported into the
  app's key store too.
- **handuLINK export** restores a file exported from this app,
  encrypted or plain. It first shows what the file holds. Records you already
  have are kept unless you choose to replace them, host keys in the file are
  trusted only if you tick the box, and forwarding rules come in stopped and
  listening on this machine only. A saved password or key is only linked to a
  connection if the file includes it, or the server is the same. An import
  either succeeds completely or changes nothing.

### Advanced connection options

In a connection's editor:

| Option | What it does |
| --- | --- |
| Jump host | Connect through another saved server first (like `ssh -J`). Jump hosts can be chained |
| Startup command | Runs as soon as the terminal opens, for example `cd /var/www && git status` |
| Keep-alive | How often to tell the server you're still there, so idle connections aren't dropped |
| Request compression | Saved and written to an exported ssh_config, but it has no effect yet: the SSH library the app uses does not support compression |
| Terminal profile | Font, size, colours and cursor for this server |
| Commands from the app | What the app may run on this server outside a terminal (the Server Monitor): Ask before changes (the default), Read-only, or Off |

**Check reachability** (in a connection's menu) tests whether the server
answers, and how fast, without logging in.

## Signing in: passwords, keys and the SSH agent

| Method | When to use it |
| --- | --- |
| **Password** | Simple, but a key is safer. Tick **Save this password** to keep it in your system's credential store; otherwise the app asks each time |
| **Key** | Recommended. Choose a key from **SSH keys**, import one, or click **Generate…** |
| **SSH agent** | Uses the keys already loaded in your agent: `ssh-agent` on macOS and Linux, the OpenSSH agent service on Windows. Desktop only |

### SSH keys

**SSH keys** in the sidebar lists your keys. You can:

- **Generate** an Ed25519 (recommended), ECDSA or RSA key, with or without a
  passphrase.
- **Import** an existing private key file (OpenSSH or PEM format).
- **Copy the public key** or **save it to a file**, to add it to
  `~/.ssh/authorized_keys` on a server.
- **Forget a saved passphrase**, so the app asks for it again.

Private keys and passphrases are stored only in your system's credential
store, never in the app's database or in a plain file.

### Saved passwords

**Credentials** holds named passwords that several servers can share, such as
a deployment account. Change the password once and every server that uses it
picks up the new one.

## Host keys

Every SSH server has a key that proves its identity. The app remembers each
server's key the first time you connect and checks it every time after that.

- **A new server**: the app shows the key's fingerprint and asks whether to
  trust it. Choose **Trust & connect** to remember it, or connect once without
  remembering it (**Connect once**).
- **A changed key**: the app stops and shows the old and new fingerprints.
  This happens when a server is reinstalled, but it is also what an attacker
  intercepting your connection would cause. If you know why the key changed,
  choose **Replace key & connect**; otherwise, choose **Abort connection** and ask the server's administrator.
  There is deliberately no "connect anyway".

**Known hosts** in the sidebar lists every remembered key. You can remove keys
and import your existing `~/.ssh/known_hosts`. A key marked `@revoked` in an
imported file is refused on every server.

Settings → SSH can make the app **reject unknown hosts** instead of asking,
for when every server you use is already known.

## Terminals

<img src="screenshots/terminal.png" alt="Split terminal panes" width="800">

- **Tabs**: each connection opens in a tab. <kbd>Ctrl</kbd>+<kbd>Tab</kbd> moves
  between them; <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>T</kbd> opens another tab
  on the same connection.
- **Split panes**: <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>D</kbd> splits right,
  <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>E</kbd> splits down. Panes on the same
  server share one connection, so splitting is instant and doesn't log in again.
- **Picking up where you left off**: with Settings → General → On startup set
  to **Restore previous workspace**, your tabs reopen and every server is
  reconnected at once. A passphrase or password several of them share is asked
  for once, and so is a new host key they all present.
- **Find**: <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>F</kbd> searches the output,
  with match case, whole word and regular expressions. In a long scrollback the
  search runs once you pause typing; <kbd>Enter</kbd> searches at once.
- **Copy and paste** work like a desktop terminal:
  - With text selected, <kbd>Ctrl</kbd>+<kbd>C</kbd> copies it and clears the
    selection. With nothing selected, <kbd>Ctrl</kbd>+<kbd>C</kbd> interrupts the
    running program as usual.
  - <kbd>Ctrl</kbd>+<kbd>V</kbd> pastes (turn this off in Settings → Terminal if a
    program needs the key). <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>C</kbd>/<kbd>V</kbd>,
    <kbd>Ctrl</kbd>+<kbd>Insert</kbd> and <kbd>Shift</kbd>+<kbd>Insert</kbd> work too.
    On a Mac use <kbd>⌘</kbd>+<kbd>C</kbd>, <kbd>⌘</kbd>+<kbd>V</kbd> and
    <kbd>⌘</kbd>+<kbd>A</kbd>.
  - Right-click opens a menu with only what applies: Copy (with a selection),
    Paste, Copy current command, Open link, Select all, Find, Clear, splits,
    Reconnect and Disconnect.
  - Pasting several lines asks first, so a stray paste can't run commands you
    didn't mean to. A single pasted line waits for <kbd>Enter</kbd>.
  - Settings → Terminal can copy text as soon as you select it.
- **Toolbar**: above the terminal, buttons for copy, paste, select all, find,
  clear, scroll to the bottom, new tab, reconnect, disconnect, full screen and
  terminal settings. Hover a button to see its shortcut.
- **Zoom**: <kbd>Ctrl</kbd>+<kbd>=</kbd> and <kbd>Ctrl</kbd>+<kbd>-</kbd>;
  <kbd>Ctrl</kbd>+<kbd>0</kbd> resets.
- **Reconnect**: if a connection drops, the app reconnects on its own (Settings
  → General sets how many times), or press <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>R</kbd>.
- **Profiles**: Settings → Terminal sets the font, size, colour theme, cursor,
  scrollback and bell. A server can use its own profile.

App shortcuts use <kbd>Ctrl</kbd>+<kbd>Shift</kbd> on Windows and Linux so that
plain <kbd>Ctrl</kbd> keys (<kbd>Ctrl</kbd>+<kbd>C</kbd>, <kbd>Ctrl</kbd>+<kbd>R</kbd>,
<kbd>Ctrl</kbd>+<kbd>W</kbd>…) still reach your shell and programs.

## Files (SFTP)

<img src="screenshots/sftp.png" alt="The SFTP browser" width="800">

SFTP connections are saved separately from SSH connections. Saving one never
creates the other, and deleting one never touches the other.

### SFTP connections

<img src="screenshots/sftp-connections.png" alt="Saved SFTP connections" width="800">

**SFTP connections** in the sidebar lists your file servers, with search,
favorites, recent and groups. **New SFTP connection** opens a form with:

- **General**: name, group, tags and notes.
- **Server**: host, port and user name.
- **Authentication**: a password (kept in your operating system's credential
  store, never in the database), a saved password, a key, or the SSH agent.
- **Transfer preferences**: the folder to open on the server and on your
  computer, what to do when a file already exists (ask, replace, skip, or keep
  both with a numbered name), whether copies keep their modification times,
  and whether to show hidden files.
- **Advanced**: connect timeout, keep-alive, and an SSH connection to reach the
  server through (a jump host).

**Test connection** tries the settings without saving them.
**Copy from SSH connection…** fills a new SFTP connection from an SSH one; the
two stay independent afterwards.

### Browsing and copying

Open a server from its row, or pick it at the top of **File browser**. The left
pane is your computer, the right pane the server. You can also browse over an
SSH connection without saving anything: choose **Browse files** on an SSH
connection.

- **Copy** files and folders by dragging them between the panes, or from your
  file manager onto the server pane.
- Right-click a file to **rename**, **move**, **delete**, **change its
  permissions** or **copy its path**.
- Type a path into the address bar to jump to it. The eye button shows hidden
  files.
- Each pane remembers its folder: go to another page and back, and both panes
  are where you left them. The house button goes back to the start folder.

### Transfers

The **transfer panel** at the bottom shows each transfer's percentage, speed
and time left. Filter it by running, queued, completed or failed; cancel a
transfer, retry one that failed, or clear finished ones. Settings → SFTP &
transfers sets how many run at once. While files arrive, the pane they go to
is updated a few times a second, and once more when the last one is done.

### Folder sizes

Folder sizes are **never** measured on their own: walking a large tree can take
a long time and load the server. To measure one, right-click a folder and choose
**Calculate directory size**, or use the Σ button in the pane's toolbar.

- The size is counted in the background, with the folder being read and a
  **Cancel** button.
- Symbolic links are counted but not followed, so a link loop can't run forever.
- Folders that can't be read are listed, and the total is then marked with
  "≥" as **incomplete**: it is never shown as a complete total.
- The result stays until you dismiss it, and shows the number of files and
  folders and how long it took. A size measured earlier is shown as
  **cached**, with when it was measured and a **Recalculate** button. Nothing
  is refreshed in the background.

## Port forwarding

<img src="screenshots/port-forwarding.png" alt="Saved tunnels" width="800">

**Port forwarding** in the sidebar saves tunnels for your servers:

| Type | What it does | Example |
| --- | --- | --- |
| **Local** (`-L`) | A port on your computer reaches a service behind the server | Port 5433 on your computer reaches the database on `localhost:5432` of `db-primary` |
| **Remote** (`-R`) | A port on the server reaches a service on your computer | Show a colleague the dev server running on your laptop |
| **Dynamic** (`-D`) | A SOCKS5 proxy on your computer that sends traffic through the server | Point your browser at `localhost:1080` to browse as if you were on the server's network |

Click **Start** to open a tunnel and **Stop** to close it. Tick **Start
automatically when a terminal connects to this server** to open it on its own. Tunnels listen on `127.0.0.1` by
default, so only your computer can use them.

## Snippets

<img src="screenshots/snippets.png" alt="Snippets" width="800">

Snippets are saved commands. Placeholders in double braces are filled in when
you run them:

```
journalctl -u {{service:nginx}} -f
```

asks for `service`, suggesting `nginx`.

- **Run** or **Insert** types the command into the focused terminal (Insert
  leaves it for you to press <kbd>Enter</kbd>).
- Commands that look destructive (`rm -rf`, `mkfs`, `shutdown`…) always ask
  first. Tick **Always ask for confirmation before running** to make any
  snippet ask.
- Organise snippets in folders, and with tags.

## The command palette

Press <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>K</kbd> (<kbd>⌘</kbd>+<kbd>K</kbd> on
a Mac), or click the search box at the top, and start typing: a server's name
to connect, a page's name to open it, or an action such as *split right*,
*lock application* or *new connection*. Outside a terminal, plain
<kbd>Ctrl</kbd>+<kbd>K</kbd> works too. Settings → General changes the letter.

## Server monitor

<img src="screenshots/server-monitor.png" alt="Server monitor" width="800">

The monitor shows live figures for Linux servers, read over SSH: nothing is
installed on the server, and nothing runs there while the page is closed.

1. Open **Server monitor** and click **Watch a server**. Repeat for each server.
2. Each server gets a card with CPU, memory, disk, load and network. Click one
   for the details: per-processor usage, every disk, every network interface,
   the busiest processes, and system information.
3. **Live** shows the last 15 minutes. **1 hour** to **7 days** show the saved
   history; Settings → Backup & data sets how long it is kept.
4. **Compare** puts several servers on the same charts. **Export** saves the
   figures as CSV, JSON or a Markdown summary.

Every chart has a table view (the grid button), and can be read with the
keyboard. The monitor reads every 5 seconds by default; the menu at the top
changes that. It pauses while the app is hidden.

The monitor only runs read-only commands, and only on servers whose command
policy allows it.

## Endpoints

**Endpoints** saves the web services your servers run (an admin panel, an API,
Grafana…) so you can check them and open them in your browser.

- **Check** shows whether the service answers, its status and how long it
  took. **Check all** checks every endpoint.
- For a server with a self-signed HTTPS certificate, you can trust that exact
  certificate (by its SHA-256 fingerprint) instead of turning off checks. A
  changed certificate is refused.
- Addresses that contain a password or token are refused, so secrets don't end
  up in the database.

## Activity

**Activity** is a history of what happened: connections and sign-ins, host
key decisions, file transfers, tunnels, endpoint and reachability checks,
and changes to your credentials, keys and configuration. Search it, filter
it by server or type, and export it as CSV or JSON. Settings → Backup & data sets how long it
is kept, or turns it off.

## Backups, export and moving to a new computer

Settings → **Backup & data**:

- **Export** saves your SSH and SFTP connections, groups, snippets, tunnels, known hosts,
  terminal profiles and endpoints to one JSON file. To include your passwords and keys, the
  export must be encrypted with a passphrase you choose (AES-256-GCM, with
  the key derived by Argon2id). Keep that passphrase: without it, the file
  cannot be read.
- **Import** on the new computer restores the file.
- **Back up database** saves a copy of the whole database (everything except
  secrets, which are never in it). Settings and history are included.

Before upgrading its database to a new version, the app always saves a copy
of the old one first.

## Settings

| Section | What's there |
| --- | --- |
| General | What opens at start-up, the command palette key, automatic reconnect |
| Appearance | Light, dark or system theme (also in the top bar), the title bar, accent colour, sidebar density |
| Terminal | Terminal profiles, bell, copy on select, <kbd>Ctrl</kbd>+<kbd>V</kbd>, paste confirmation |
| SSH | Default port and user, connect timeout, keep-alive, unknown host keys, OpenSSH config import |
| SFTP & transfers | Default conflict policy, modification times, hidden files, transfers at once |
| Security | Where secrets are stored, app lock with a passphrase, and auto-lock time |
| Backup & data | Where the database is, export, import, database backups, how long history is kept |
| Diagnostics | The app's log (with secrets removed), and a report you can copy into a bug report |
| Platform support | What this device supports: credential store, SSH agent, background sessions… |
| Keyboard shortcuts | Every shortcut |
| About | Version, update checks, links |

### The window

On Windows, Linux and macOS the app draws its own window frame. The top
bar is the title bar: drag it to move the window, and double-click empty
space in it to maximize or restore. The minimize, maximize and close
buttons sit at its right end (on macOS, the coloured buttons sit at its
left end, and the green one enters full screen). The window's edges still
resize it.

If you prefer your system's title bar and buttons, choose
**Settings → Appearance → Title bar → System**.

While the app starts, the window shows its logo; the app fades in as soon
as it is ready. Closing the window takes it off the screen at once: servers
are told that your connections are ending, and the app does not wait for
their answer.

## Updates

The app checks GitHub for a new version about once a day, and shows a banner
when there is one:

- **Update now** downloads the new version, checks it against the release's
  `SHA256SUMS`, and installs it. The app restarts into the new version (on
  Android, you confirm the installation).
- **What's new** opens the release notes.
- **Later** hides the banner until the next check; **Skip this version** hides
  it until a newer version comes out.

Settings → About has **Check now**, and a switch to turn update checks off.
With checks off, the app never connects to anything you didn't ask it to.

If the app can't install the update itself (for example, a copy you built
yourself), **Download** opens the release page instead.

## Android

<img src="screenshots/phone-terminal.png" alt="A terminal on Android" width="280">

- A row of extra keys above the keyboard: <kbd>Esc</kbd>, <kbd>Tab</kbd>,
  <kbd>Ctrl</kbd>, <kbd>Alt</kbd>, arrows and more. <kbd>Ctrl</kbd> and
  <kbd>Alt</kbd> stay pressed for the next key.
- Sessions stay connected in the background, with a notification you can use
  to disconnect everything. Android may still close them after a long time
  with the screen off; the app reconnects when you come back.
- Import keys and OpenSSH config files from your Downloads folder or any
  document provider. Downloaded files go to **Phone files** in the SFTP browser.
- The app is excluded from Google's cloud backup, so your servers aren't
  copied off the phone. Use the encrypted export instead.

## Keyboard shortcuts

On a Mac, read <kbd>⌘</kbd> for <kbd>Ctrl</kbd>+<kbd>Shift</kbd>.

| Action | Windows and Linux |
| --- | --- |
| Command palette | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>K</kbd> |
| Quick connect | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>O</kbd> |
| New connection | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>N</kbd> |
| New tab on the same connection | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>T</kbd> |
| Close pane | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>W</kbd> |
| Split right | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>D</kbd> |
| Split down | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>E</kbd> (Mac: <kbd>⌘</kbd>+<kbd>Shift</kbd>+<kbd>D</kbd>) |
| Next / previous tab | <kbd>Ctrl</kbd>+<kbd>Tab</kbd> / <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>Tab</kbd> (Mac: <kbd>⌃</kbd>+<kbd>Tab</kbd> / <kbd>⌃</kbd>+<kbd>⇧</kbd>+<kbd>Tab</kbd>) |
| Next / previous pane | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>]</kbd> / <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>[</kbd> |
| Find in terminal | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>F</kbd> |
| Copy / paste / select all (terminal) | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>C</kbd> / <kbd>V</kbd> / <kbd>A</kbd> |
| Clear terminal | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>L</kbd> (Mac: <kbd>⌘</kbd>+<kbd>Shift</kbd>+<kbd>K</kbd>) |
| Reconnect | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>R</kbd> |
| Zoom in / out / reset | <kbd>Ctrl</kbd>+<kbd>=</kbd> / <kbd>Ctrl</kbd>+<kbd>-</kbd> / <kbd>Ctrl</kbd>+<kbd>0</kbd> (Mac: <kbd>⌘</kbd>) |
| Toggle sidebar | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>B</kbd> |
| Full screen | <kbd>F11</kbd> (Mac: <kbd>⌃</kbd>+<kbd>⌘</kbd>+<kbd>F</kbd>) |
| Settings | <kbd>Ctrl</kbd>+<kbd>,</kbd> (Mac: <kbd>⌘</kbd>+<kbd>,</kbd>) |
| Lock the app | From the command palette |

Settings → Keyboard shortcuts shows the same list for your system.

## Where your data is kept

| What | Where |
| --- | --- |
| Connections, groups, snippets, tunnels, known hosts, history, settings | A SQLite database in the app's data folder. Settings → Backup & data shows its exact path |
| Passwords, private keys, passphrases | Your system's credential store only: Windows Credential Manager, macOS Keychain, the Secret Service on Linux (GNOME Keyring, KWallet, KeePassXC), or Android's Keystore |
| Log files | `logs/` next to the database, at most 3 files of 1 MB, with secrets removed. Settings → Diagnostics turns them off or deletes them |
| Update downloads | A folder in the app's cache, emptied before each download |

Uninstalling the app removes the program. To remove your data too, delete the
data folder shown in Settings → Backup & data, and the app's entries in your
credential store (they are named `io.github.hhandoo.handu_connection_manager`).
