import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../app/configuration/app_identity.dart';
import '../../core/errors/app_exception.dart';
import '../../core/platform/android_bridge.dart';
import 'update_model.dart';

/// Where the latest release comes from. Tests replace it.
abstract interface class ReleaseSource {
  /// The latest published release, or null when there is none.
  Future<ReleaseInfo?> latest();

  /// Downloads [url] into [file], reporting the bytes received so far.
  Future<void> download(Uri url, File file, {void Function(int received)? onProgress});

  /// A small text file of the release, such as `SHA256SUMS`.
  Future<String> text(Uri url);
}

/// The GitHub releases API of this app's repository, over HTTPS with the
/// system's certificate checks. Nothing is sent but the request itself: no
/// identifier of the user, the computer or the installation.
class GitHubReleaseSource implements ReleaseSource {
  GitHubReleaseSource({String? repository}) : repository = repository ?? _repository;

  /// `owner/name`.
  final String repository;
  static final _repository = Uri.parse(AppIdentity.repositoryUrl).path.replaceAll(RegExp(r'^/|/$'), '');

  static const userAgent = 'HanduConnectionManager-Update';

  /// The only place that opens an HTTP connection for updates.
  static HttpClient _client() => HttpClient()
    ..userAgent = userAgent
    ..connectionTimeout = const Duration(seconds: 20)
    // Downloads come from github.com; a proxy set in the environment is not
    // used, as for the app's other requests.
    ..findProxy = (_) => 'DIRECT';

  Future<HttpClientResponse> _get(HttpClient client, Uri url, {String accept = '*/*'}) async {
    if (url.scheme != 'https') throw AppException(FailureKind.unsupported, 'Updates are downloaded over HTTPS only.');
    final request = await client.getUrl(url).timeout(const Duration(seconds: 30));
    request.headers.set(HttpHeaders.acceptHeader, accept);
    final response = await request.close().timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) {
      await response.drain<void>();
      throw AppException(FailureKind.network, 'GitHub answered ${response.statusCode} ${response.reasonPhrase}.');
    }
    return response;
  }

  @override
  Future<ReleaseInfo?> latest() async {
    final client = _client();
    try {
      final url = Uri.https('api.github.com', '/repos/$repository/releases/latest');
      final response = await _get(
        client,
        url,
        accept: 'application/vnd.github+json',
      ).catchError((Object e) => throw e is AppException && e.message.contains(' 404 ') ? _NoRelease() : e);
      final body = await utf8.decodeStream(response).timeout(const Duration(seconds: 30));
      return ReleaseInfo.fromJson(jsonDecode(body));
    } on _NoRelease {
      return null;
    } on AppException {
      rethrow;
    } on Object catch (e) {
      throw AppException.from(e, action: 'Checking for updates');
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<String> text(Uri url) async {
    final client = _client();
    try {
      final response = await _get(client, url);
      return await utf8.decodeStream(response).timeout(const Duration(seconds: 30));
    } on AppException {
      rethrow;
    } on Object catch (e) {
      throw AppException.from(e, action: 'Downloading the update');
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> download(Uri url, File file, {void Function(int received)? onProgress}) async {
    final client = _client();
    final sink = file.openWrite();
    try {
      final response = await _get(client, url);
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 60))) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received);
      }
    } on AppException {
      rethrow;
    } on Object catch (e) {
      throw AppException.from(e, action: 'Downloading the update');
    } finally {
      await sink.close();
      client.close(force: true);
    }
  }
}

class _NoRelease implements Exception {}

/// Downloads the file for this install and checks it against the release's
/// `SHA256SUMS` before anything runs it.
class UpdateDownloader {
  UpdateDownloader(this.source, {required this.directory});

  final ReleaseSource source;
  final Future<Directory> Function() directory;

  Future<File> fetch(ReleaseInfo release, ReleaseAsset asset, {void Function(double fraction)? onProgress}) async {
    final sums = release.named('SHA256SUMS');
    if (sums == null) {
      throw AppException(
        FailureKind.unsupported,
        'This release has no checksums, so its files cannot be checked.',
        hint: 'Download it from the release page instead.',
      );
    }
    final expected = parseSha256Sums(await source.text(sums.url))[asset.name];
    if (expected == null) {
      throw AppException(FailureKind.unsupported, 'The release checksums do not list ${asset.name}.');
    }

    final dir = await directory();
    await dir.create(recursive: true);
    // Earlier downloads are not kept.
    await for (final old in dir.list()) {
      await old.delete(recursive: true).catchError((_) => old);
    }
    // The name comes from the release; only its last part is used.
    final file = File(p.join(dir.path, p.basename(asset.name)));
    await source.download(
      asset.url,
      file,
      onProgress: (n) => onProgress?.call(asset.size <= 0 ? 0 : (n / asset.size).clamp(0, 1)),
    );
    final actual = await sha256OfFile(file);
    if (actual != expected) {
      await file.delete().catchError((_) => file);
      throw AppException(
        FailureKind.unknown,
        'The downloaded file does not match the release checksum, so it was deleted.',
        hint: 'Try again later, or download it from the release page.',
      );
    }
    return file;
  }
}

Future<String> sha256OfFile(File file) async {
  final sink = Sha256().newHashSink();
  await for (final chunk in file.openRead()) {
    sink.add(chunk);
  }
  sink.close();
  final hash = await sink.hash();
  return hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// How the running app was installed.
InstallKind detectInstallKind({
  Map<String, String>? environment,
  String? executable,
  bool Function(String path)? exists,
}) {
  if (kDebugMode && environment == null) return InstallKind.manual;
  final env = environment ?? Platform.environment;
  final exe = executable ?? Platform.resolvedExecutable;
  final has = exists ?? (path) => FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;
  if (Platform.isAndroid) return InstallKind.androidApk;
  if (Platform.isWindows) {
    // The installer writes an uninstaller next to the app.
    return has(p.join(p.dirname(exe), 'unins000.exe')) ? InstallKind.windowsSetup : InstallKind.manual;
  }
  if (Platform.isMacOS) {
    return exe.contains('.app/Contents/MacOS/') ? InstallKind.macDmg : InstallKind.manual;
  }
  if (Platform.isLinux) return linuxInstallKind(env, exe, has);
  return InstallKind.manual;
}

@visibleForTesting
InstallKind linuxInstallKind(Map<String, String> env, String exe, bool Function(String path) has) {
  if ((env['APPIMAGE'] ?? '').isNotEmpty) return InstallKind.appImage;
  if (exe.startsWith('/opt/handu-connection-manager/')) {
    if (has('/var/lib/dpkg/info/handu-connection-manager.list')) return InstallKind.deb;
    if (has('/usr/bin/rpm')) return InstallKind.rpm;
    return InstallKind.manual;
  }
  // Unpacked from the archive: the bundle has its data folder next to it.
  if (has(p.join(p.dirname(exe), 'data', 'flutter_assets'))) return InstallKind.tarball;
  return InstallKind.manual;
}

/// What happened when an update was started.
enum InstallOutcome {
  /// The new version is being put in place; the app should now close.
  closeApp,

  /// The system installer took over (Android); the app stays open.
  handedOver,

  /// Android first needs permission to install apps from this one; the
  /// settings page for it was opened.
  needsPermission,
}

/// Replaces the running version with a downloaded one.
class UpdateInstaller {
  const UpdateInstaller();

  Future<InstallOutcome> install(InstallKind kind, File file) async {
    switch (kind) {
      case InstallKind.androidApk:
        final answer = await AndroidBridge.installApk(file.path);
        return answer == 'needsPermission' ? InstallOutcome.needsPermission : InstallOutcome.handedOver;
      case InstallKind.windowsSetup:
        // The installer finds the earlier installation by its AppId, closes
        // this app if it is still open, and starts the new version.
        await Process.start(file.path, [
          '/SILENT',
          '/SUPPRESSMSGBOXES',
          '/NORESTART',
          '/CLOSEAPPLICATIONS',
        ], mode: ProcessStartMode.detached);
        return InstallOutcome.closeApp;
      case InstallKind.appImage:
        final target = Platform.environment['APPIMAGE']!;
        final staged = File('$target.new');
        await file.copy(staged.path);
        await _run('chmod', ['755', staged.path]);
        // Renaming over a running AppImage is safe: the open file lives on
        // until this process ends.
        await staged.rename(target);
        await _helper(_relaunch(target));
        return InstallOutcome.closeApp;
      case InstallKind.deb:
      case InstallKind.rpm:
        // pkexec asks for the administrator's password in its own window.
        final args = kind == InstallKind.deb
            ? ['apt-get', 'install', '-y', '--allow-downgrades', file.path]
            : [if (File('/usr/bin/dnf').existsSync()) 'dnf' else 'zypper', 'install', '-y', file.path];
        final result = await _run('pkexec', args);
        if (result.exitCode != 0) {
          throw AppException(
            FailureKind.unknown,
            result.exitCode == 126 || result.exitCode == 127
                ? 'Installing was cancelled.'
                : 'The package could not be installed (${args.first} exited with ${result.exitCode}).',
            hint: '${result.stderr}'.trim().isEmpty ? null : '${result.stderr}'.trim(),
          );
        }
        await _helper(_relaunch('/usr/bin/handu-connection-manager'));
        return InstallOutcome.closeApp;
      case InstallKind.tarball:
        final folder = p.dirname(Platform.resolvedExecutable);
        await _helper('''
tmp=\$(mktemp -d)
tar -xzf ${_q(file.path)} -C "\$tmp"
new=\$(find "\$tmp" -mindepth 1 -maxdepth 1 -type d | head -n 1)
[ -x "\$new/handu_connection_manager" ] || exit 1
rm -rf ${_q('$folder.old')}
mv ${_q(folder)} ${_q('$folder.old')} && mv "\$new" ${_q(folder)} && rm -rf ${_q('$folder.old')} "\$tmp"
${_relaunch(p.join(folder, 'handu_connection_manager'))}''');
        return InstallOutcome.closeApp;
      case InstallKind.macDmg:
        final exe = Platform.resolvedExecutable;
        final bundle = exe.substring(0, exe.indexOf('.app/Contents/MacOS/') + 4);
        await _helper('''
mnt=\$(mktemp -d)
hdiutil attach -nobrowse -readonly -mountpoint "\$mnt" ${_q(file.path)} >/dev/null || exit 1
app=\$(find "\$mnt" -maxdepth 1 -name '*.app' | head -n 1)
if [ -n "\$app" ]; then
  rm -rf ${_q('$bundle.old')}
  mv ${_q(bundle)} ${_q('$bundle.old')} && ditto "\$app" ${_q(bundle)} && rm -rf ${_q('$bundle.old')}
fi
hdiutil detach "\$mnt" >/dev/null
open ${_q(bundle)}''');
        return InstallOutcome.closeApp;
      case InstallKind.manual:
        throw StateError('Nothing to install for a manual installation');
    }
  }

  static String _relaunch(String path) => 'nohup ${_q(path)} >/dev/null 2>&1 &';

  /// Runs [script] once this app has ended, so it can replace the app's own
  /// files and start the new version.
  static Future<void> _helper(String script) async {
    final waitForUs = 'while kill -0 $pid 2>/dev/null; do sleep 0.3; done';
    await Process.start('/bin/sh', ['-c', '$waitForUs\n$script'], mode: ProcessStartMode.detached);
  }

  static Future<ProcessResult> _run(String exe, List<String> args) => Process.run(exe, args);

  static String _q(String s) => "'${s.replaceAll("'", r"'\''")}'";
}
