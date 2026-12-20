import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../app/configuration/app_identity.dart';
import '../../core/errors/app_exception.dart';
import '../../core/platform/android_bridge.dart';
import 'update_model.dart';

/// The most the release's description or its `SHA256SUMS` may be.
const maxReleaseTextBytes = 1 << 20;

/// The most a release file may be, and what a download stops at when the
/// release does not give the file's size.
const maxReleaseFileBytes = 1 << 30;

/// Where the latest release comes from. Tests replace it.
abstract interface class ReleaseSource {
  /// The latest published release, or null when there is none.
  Future<ReleaseInfo?> latest();

  /// Downloads [url] into [file], reporting the bytes received so far. Stops
  /// with an error as soon as more than [limit] bytes arrive.
  Future<void> download(Uri url, File file, {required int limit, void Function(int received)? onProgress});

  /// A small text file of the release, such as `SHA256SUMS`, of at most
  /// [maxReleaseTextBytes].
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

  static const userAgent = 'handuLINK-Update';

  /// The only hosts updates come from: the API, the release pages, and the
  /// storage that GitHub redirects release downloads to.
  static const hosts = {
    'api.github.com',
    'github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
  };

  /// The most redirects one request follows.
  static const maxRedirects = 5;

  /// The only place that opens an HTTP connection for updates.
  static HttpClient _client() => HttpClient()
    ..userAgent = userAgent
    ..connectionTimeout = const Duration(seconds: 20)
    // Downloads come from github.com; a proxy set in the environment is not
    // used, as for the app's other requests.
    ..findProxy = (_) => 'DIRECT';

  /// [url], when it is HTTPS to one of [hosts]; anything else is refused.
  @visibleForTesting
  static Uri checkUrl(Uri url) {
    if (url.scheme != 'https') throw AppException(FailureKind.unsupported, 'Updates are downloaded over HTTPS only.');
    if (!hosts.contains(url.host.toLowerCase()) || url.port != 443 || url.userInfo.isNotEmpty) {
      throw AppException(FailureKind.unsupported, 'Updates are downloaded from GitHub only, not from ${url.host}.');
    }
    return url;
  }

  /// Where a redirect from [from] to [location] leads, checked like the
  /// first address. [followed] redirects led to [from].
  @visibleForTesting
  static Uri redirect(Uri from, String? location, int followed) {
    if (followed >= maxRedirects) {
      throw AppException(FailureKind.network, 'GitHub redirected the request more than $maxRedirects times.');
    }
    final text = location?.trim() ?? '';
    final to = text.isEmpty ? null : Uri.tryParse(text);
    if (to == null) {
      throw AppException(FailureKind.network, 'GitHub sent a redirect without an address.');
    }
    return checkUrl(from.resolveUri(to));
  }

  /// Follows redirects itself, so that each one is checked.
  Future<HttpClientResponse> _get(HttpClient client, Uri url, {String accept = '*/*'}) async {
    var at = checkUrl(url);
    for (var followed = 0; ; followed++) {
      final request = await client.getUrl(at).timeout(const Duration(seconds: 30));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, accept);
      final response = await request.close().timeout(const Duration(seconds: 60));
      if (response.isRedirect) {
        await response.drain<void>();
        at = redirect(at, response.headers.value(HttpHeaders.locationHeader), followed);
        continue;
      }
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw AppException(FailureKind.network, 'GitHub answered ${response.statusCode} ${response.reasonPhrase}.');
      }
      return response;
    }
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
      final body = await readLimited(response).timeout(const Duration(seconds: 30));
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
      return await readLimited(response).timeout(const Duration(seconds: 30));
    } on AppException {
      rethrow;
    } on Object catch (e) {
      throw AppException.from(e, action: 'Downloading the update');
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> download(Uri url, File file, {required int limit, void Function(int received)? onProgress}) async {
    final client = _client();
    final sink = file.openWrite();
    try {
      final response = await _get(client, url);
      if (response.contentLength > limit) throw _tooLarge();
      await copyLimited(response.timeout(const Duration(seconds: 60)), sink, limit: limit, onProgress: onProgress);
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

AppException _tooLarge() => AppException(
  FailureKind.unsupported,
  'GitHub sent more than the release said it would, so the update was stopped.',
  hint: 'Try again later, or download it from the release page.',
);

/// [bytes] as UTF-8 text; refused once there are more than [limit] of them.
@visibleForTesting
Future<String> readLimited(Stream<List<int>> bytes, {int limit = maxReleaseTextBytes}) async {
  final buffer = BytesBuilder(copy: false);
  await for (final chunk in bytes) {
    buffer.add(chunk);
    if (buffer.length > limit) throw _tooLarge();
  }
  return utf8.decode(buffer.takeBytes());
}

/// Writes [bytes] to [sink], stopping with an error as soon as more than
/// [limit] of them arrive.
@visibleForTesting
Future<void> copyLimited(
  Stream<List<int>> bytes,
  IOSink sink, {
  required int limit,
  void Function(int received)? onProgress,
}) async {
  var received = 0;
  await for (final chunk in bytes) {
    received += chunk.length;
    if (received > limit) throw _tooLarge();
    sink.add(chunk);
    onProgress?.call(received);
  }
}

/// Downloads the file for this install and checks it against the release's
/// `SHA256SUMS` before anything runs it.
///
/// Every download gets a new folder of its own, made like `mkdtemp` with a
/// random name that only this user can open, so that no one else can put a
/// file or a link where the update is expected, or swap it once checked.
class UpdateDownloader {
  UpdateDownloader(this.source, {required this.root});

  final ReleaseSource source;

  /// The folder the download folders are made in. On Linux it is shared
  /// (`/tmp`), but no one can rename or delete another user's folder there.
  final Future<Directory> Function() root;

  /// How the name of each download folder starts.
  static const folderPrefix = 'handu-link-update-';

  Future<StagedUpdate> fetch(
    ReleaseInfo release,
    ReleaseAsset asset, {
    void Function(double fraction)? onProgress,
  }) async {
    final sums = release.named('SHA256SUMS');
    if (sums == null) {
      throw AppException(
        FailureKind.unsupported,
        'This release has no checksums, so its files cannot be checked.',
        hint: 'Download it from the release page instead.',
      );
    }
    if (asset.size > maxReleaseFileBytes) {
      throw AppException(
        FailureKind.unsupported,
        '${asset.name} is larger than an update can be.',
        hint: 'Download it from the release page instead.',
      );
    }
    final expected = parseSha256Sums(await source.text(sums.url))[asset.name];
    if (expected == null) {
      throw AppException(FailureKind.unsupported, 'The release checksums do not list ${asset.name}.');
    }

    final parent = await root();
    await parent.create(recursive: true);
    await _removeEarlier(parent);
    final dir = await parent.createTemp(folderPrefix);
    try {
      await _keepPrivate(dir);
      // The name comes from the release; only its last part is used. The
      // file is made new here, so it is never one that was there before.
      final file = File(p.join(dir.path, p.basename(asset.name)));
      await file.create(exclusive: true);
      final size = asset.size > 0 ? asset.size : null;
      await source.download(
        asset.url,
        file,
        limit: size ?? maxReleaseFileBytes,
        onProgress: (n) => onProgress?.call(size == null ? 0 : (n / size).clamp(0, 1)),
      );
      final staged = StagedUpdate(file: file, sha256: expected, size: size);
      await staged.verify();
      return staged;
    } on Object {
      await dir.delete(recursive: true).catchError((_) => dir);
      rethrow;
    }
  }

  /// Earlier downloads are not kept. Links are left alone, and other users'
  /// folders cannot be removed anyway.
  static Future<void> _removeEarlier(Directory parent) async {
    try {
      await for (final old in parent.list(followLinks: false)) {
        if (old is Directory && p.basename(old.path).startsWith(folderPrefix)) {
          await old.delete(recursive: true).catchError((_) => old);
        }
      }
    } on FileSystemException {
      // Cleaning up is not worth failing the update for.
    }
  }

  /// `mkdtemp` already gives the folder mode 0700; anything else is put
  /// right, or refused.
  static Future<void> _keepPrivate(Directory dir) async {
    if (Platform.isWindows) return;
    Future<bool> private() async => ((await dir.stat()).mode & 0x1ff) == 0x1c0; // 0777, 0700
    if (await private()) return;
    await UpdateInstaller._run('chmod', ['700', dir.path]);
    if (!await private()) {
      throw AppException(FailureKind.storage, 'The folder for the download could not be made private: ${dir.path}');
    }
  }
}

/// A downloaded release file that matched the release's checksum, alone in
/// a folder that only this user can open.
class StagedUpdate {
  const StagedUpdate({required this.file, required this.sha256, this.size});

  final File file;

  /// Its digest in `SHA256SUMS`, lower-case hex.
  final String sha256;

  /// Its size as the release gives it; null when the release does not say.
  final int? size;

  Directory get folder => file.parent;

  /// Checks the file once more: still a plain file (not a link) in its own
  /// folder, with the size and checksum the release gives. Run after the
  /// download and again just before the file is handed to an installer. A
  /// file that fails is deleted.
  Future<void> verify() async {
    final plain =
        await FileSystemEntity.type(folder.path, followLinks: false) == FileSystemEntityType.directory &&
        await FileSystemEntity.type(file.path, followLinks: false) == FileSystemEntityType.file;
    if (plain && (size == null || await file.length() == size) && await sha256OfFile(file) == sha256) return;
    await discard();
    throw AppException(
      FailureKind.unknown,
      'The downloaded file does not match the release checksum, so it was deleted.',
      hint: 'Try again later, or download it from the release page.',
    );
  }

  /// Deletes the file with its folder. A folder that has been replaced by a
  /// link is left alone.
  Future<void> discard() async {
    if (await FileSystemEntity.type(folder.path, followLinks: false) != FileSystemEntityType.directory) return;
    await folder.delete(recursive: true).catchError((_) => folder);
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
InstallKind linuxInstallKind(
  Map<String, String> env,
  String exe,
  bool Function(String path) has, {
  bool Function(String path) isFile = isPlainFile,
}) {
  if (runningAppImage(env, exe, isFile: isFile) != null) return InstallKind.appImage;
  if (exe.startsWith('/opt/handu-link/')) {
    if (has('/var/lib/dpkg/info/handu-link.list')) return InstallKind.deb;
    if (has('/usr/bin/rpm')) return InstallKind.rpm;
    return InstallKind.manual;
  }
  // Unpacked from the archive: the bundle has its data folder next to it.
  if (has(p.join(p.dirname(exe), 'data', 'flutter_assets'))) return InstallKind.tarball;
  return InstallKind.manual;
}

/// The AppImage this app runs from, or null. An AppImage passes `APPIMAGE`
/// and `APPDIR` on to every program it starts, so they count only when
/// `APPIMAGE` is a file and this app's own program is inside `APPDIR`.
@visibleForTesting
String? runningAppImage(Map<String, String> env, String exe, {bool Function(String path) isFile = isPlainFile}) {
  final image = env['APPIMAGE'] ?? '';
  final dir = env['APPDIR'] ?? '';
  if (image.isEmpty || dir.isEmpty || !p.isAbsolute(image) || !isFile(image)) return null;
  if (p.isWithin(dir, exe)) return image;
  try {
    // [exe] has its links resolved; the mount point may not.
    return p.isWithin(Directory(dir).resolveSymbolicLinksSync(), exe) ? image : null;
  } on FileSystemException {
    return null;
  }
}

/// Whether [path] is a regular file, and not a link or a folder.
bool isPlainFile(String path) => FileSystemEntity.typeSync(path, followLinks: false) == FileSystemEntityType.file;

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

  Future<InstallOutcome> install(InstallKind kind, StagedUpdate update) async {
    // Checked again just before it is handed on.
    await update.verify();
    final file = update.file;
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
        final target = runningAppImage(Platform.environment, Platform.resolvedExecutable);
        if (target == null) {
          throw AppException(FailureKind.unsupported, 'This copy of the app does not run from an AppImage.');
        }
        final staged = File('$target.new');
        await file.copy(staged.path);
        await update.discard();
        await _run('chmod', ['755', staged.path]);
        // Renaming over a running AppImage is safe: the open file lives on
        // until this process ends.
        await staged.rename(target);
        await _helper(_relaunch(target));
        return InstallOutcome.closeApp;
      case InstallKind.deb:
      case InstallKind.rpm:
        // pkexec asks for the administrator's password in its own window.
        // An older version is never installed over a newer one.
        final args = kind == InstallKind.deb
            ? ['apt-get', 'install', '-y', file.path]
            : [if (File('/usr/bin/dnf').existsSync()) 'dnf' else 'zypper', 'install', '-y', file.path];
        final result = await _run('pkexec', args).whenComplete(update.discard);
        if (result.exitCode != 0) {
          throw AppException(
            FailureKind.unknown,
            result.exitCode == 126 || result.exitCode == 127
                ? 'Installing was cancelled.'
                : 'The package could not be installed (${args.first} exited with ${result.exitCode}).',
            hint: '${result.stderr}'.trim().isEmpty ? null : '${result.stderr}'.trim(),
          );
        }
        await _helper(_relaunch('/usr/bin/handu-link'));
        return InstallOutcome.closeApp;
      case InstallKind.tarball:
        final folder = p.dirname(Platform.resolvedExecutable);
        await _helper('''
tmp=\$(mktemp -d)
tar -xzf ${_q(file.path)} -C "\$tmp"
rm -rf ${_q(update.folder.path)}
new=\$(find "\$tmp" -mindepth 1 -maxdepth 1 -type d | head -n 1)
[ -x "\$new/handu_link" ] || exit 1
rm -rf ${_q('$folder.old')}
mv ${_q(folder)} ${_q('$folder.old')} && mv "\$new" ${_q(folder)} && rm -rf ${_q('$folder.old')} "\$tmp"
${_relaunch(p.join(folder, 'handu_link'))}''');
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
rm -rf ${_q(update.folder.path)}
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
