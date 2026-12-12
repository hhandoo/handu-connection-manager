# Handu Connection Manager

A desktop SSH manager for Linux, macOS and Windows, built with Flutter. It works
offline: there is no account, cloud service or telemetry.

- **Connections**: groups, tags, favourites, search, jump hosts, history,
  import from `~/.ssh/config`
- **Terminals**: tabs, split panes, search, themes, reconnect
- **SFTP**: two panes, a transfer queue, drag and drop
- **Port forwarding**: local, remote and SOCKS5
- **Snippets** with placeholders, and a command palette (Ctrl+K or Cmd+K)
- **Security**: secrets stay in the system keychain, host keys are always
  verified, app lock, encrypted exports

## Download

Get the installer for Windows, macOS or Linux from the
[releases page](https://github.com/hhandoo/handu-connection-manager/releases).

## Run it from source

```bash
flutter pub get
flutter run -d linux   # or macos, windows
```

Linux needs some system packages first; see [DEVELOPMENT.md](DEVELOPMENT.md).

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
