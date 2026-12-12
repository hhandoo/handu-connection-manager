/// Product identity in one place so the app can be renamed or rebranded
/// without touching feature code.
///
/// Values can be overridden at build time with `--dart-define`, e.g.
/// `flutter build linux --dart-define=APP_NAME="Acme SSH"`.
/// Native identifiers (bundle id, executable name, window class) live in
/// platform files; see docs/BRANDING.md for the full checklist.
class AppIdentity {
  const AppIdentity._();

  static const name = String.fromEnvironment('APP_NAME', defaultValue: 'Handu SSH Manager');
  static const shortName = String.fromEnvironment('APP_SHORT_NAME', defaultValue: 'Handu SSH');
  static const applicationId = String.fromEnvironment('APP_ID', defaultValue: 'io.github.hhandoo.handu_ssh_manager');

  static const developerName = 'Harsh Handoo';
  static const developerEmail = 'handoo.harsh@gmail.com';
  static const developerUrl = 'https://github.com/hhandoo';
  static const repositoryUrl = 'https://github.com/hhandoo/handu-ssh-manager';
  static const releasesUrl = '$repositoryUrl/releases';
  static const issuesUrl = '$repositoryUrl/issues';

  /// Namespace for secure-storage entries. Changing it orphans stored secrets,
  /// so it is deliberately independent of [name].
  static const secretNamespace = String.fromEnvironment(
    'APP_SECRET_NAMESPACE',
    defaultValue: 'io.github.hhandoo.handu_ssh_manager',
  );

  static const databaseFileName = 'handu_ssh_manager.sqlite';

  /// SSH identification string sent to servers (RFC 4253 §4.2).
  static const sshIdent = 'HanduSSHManager_0.1';
}
