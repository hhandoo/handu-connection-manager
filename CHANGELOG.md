# Changelog

What changed in each release of handuLINK. The release workflow copies the
section of the version it publishes into that release's notes on GitHub,
and the app shows them in Settings → About → What's new.

Add a `## <next version>` section before merging to `main`; leave out
screenshots, the app does not show them.

## 0.3.5

- Android: the menu now opens from a hamburger button at the top left and slides in from the left. The bottom bar keeps Overview, Connections, Terminals and Files.
- Android: the Overview page is laid out for phones: one main button, two equal buttons below it, and figures in an even two-column grid whose labels are no longer cut short.
- About shows the handuLINK logo and what changed in each recent release, read from GitHub (only when update checks are on, or when you ask).
- Install guide: what to do when Google Play Protect warns about the app.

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
