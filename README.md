# Handu Connection Manager

An SSH manager for Linux, macOS, Windows and Android, built with Flutter. It works
offline: there is no account, cloud service or telemetry.

- **Connections**: groups, tags, favourites, search, jump hosts, history,
  import from `~/.ssh/config`
- **Terminals**: tabs, split panes, search, themes, reconnect
- **SFTP**: two panes, a transfer queue, drag and drop
- **Port forwarding**: local, remote and SOCKS5
- **Snippets** with placeholders, and a command palette (Ctrl+K or Cmd+K)
- **Android**: a phone layout, an extra row of terminal keys (Esc, Tab, Ctrl,
  Alt, arrows), and sessions that stay connected in the background
- **Security**: secrets stay in the system keychain, host keys are always
  verified, app lock, encrypted exports

In development for the next version, not released yet: saved HTTP and HTTPS
endpoints, background jobs, an activity history, and a Server Monitor for
Linux servers. [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) says what works
so far.

## Download

Get the app for Windows, macOS, Linux or Android from the
[releases page](https://github.com/hhandoo/handu-connection-manager/releases).

## Run it from source

```bash
flutter pub get
flutter run -d linux   # or macos, windows, or a connected Android device
```

Linux and Android need some tools first; see [DEVELOPMENT.md](DEVELOPMENT.md).

## Documentation

| | |
| --- | --- |
| [DEVELOPMENT.md](DEVELOPMENT.md) | Setup, tests, database migrations |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Structure, key decisions, security model |
| [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) | What is done, what is verified, known limits |
| [docs/PACKAGING.md](docs/PACKAGING.md) | Installers and signing |
| [docs/RELEASING.md](docs/RELEASING.md) | Publishing a new version |
| [docs/BRANDING.md](docs/BRANDING.md) | Renaming the app |

## Author

Developed by **Harsh Handoo**.

- GitHub: [@hhandoo](https://github.com/hhandoo)
- Email: [handoo.harsh@gmail.com](mailto:handoo.harsh@gmail.com)
