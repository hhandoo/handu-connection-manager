/// Product identity in one place so the app can be renamed or rebranded
/// without touching feature code.
///
/// Values can be overridden at build time with `--dart-define`, e.g.
/// `flutter build linux --dart-define=APP_NAME="Acme SSH"`.
/// Native identifiers (bundle id, executable name, window class) live in
/// platform files; see docs/BRANDING.md for the full checklist.
class AppIdentity {
  const AppIdentity._();

  static const name = String.fromEnvironment('APP_NAME', defaultValue: 'handuLINK');

  static const developerName = 'Harsh Handoo';
  static const developerEmail = 'handoo.harsh@gmail.com';
  static const developerUrl = 'https://github.com/hhandoo';
  static const repositoryUrl = 'https://github.com/hhandoo/handu-link';
  static const releasesUrl = '$repositoryUrl/releases';
  static const issuesUrl = '$repositoryUrl/issues';

  /// The licence of the app itself; its text is the repository's LICENSE.
  static const licenseName = 'Apache License 2.0';
  static const licenseUrl = '$repositoryUrl/blob/main/LICENSE';

  /// Namespace for secure-storage entries. Changing it orphans stored secrets,
  /// so it is deliberately independent of [name].
  static const secretNamespace = String.fromEnvironment(
    'APP_SECRET_NAMESPACE',
    defaultValue: 'io.github.hhandoo.handu_connection_manager',
  );

  static const databaseFileName = 'handu_connection_manager.sqlite';

  /// SSH identification string sent to servers (RFC 4253 §4.2). No version:
  /// a fixed one goes stale, and servers need not learn the client release.
  /// No spaces are allowed, so it does not follow [name].
  static const sshIdent = 'handuLINK';
}
