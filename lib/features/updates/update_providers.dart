import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/services.dart';

import 'dart:ui' show AppExitType;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/providers.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import 'update_model.dart';
import 'update_service.dart';

final _log = Logger('updates');

final releaseSourceProvider = Provider<ReleaseSource>((ref) => GitHubReleaseSource());
final installKindProvider = Provider<InstallKind>((ref) => detectInstallKind());
final updateInstallerProvider = Provider<UpdateInstaller>(
  (ref) => UpdateInstaller(failureMarker: ref.watch(updateFailureMarkerProvider)),
);

/// The CPU name of the Linux release files for this computer; null when no
/// release is built for it.
final linuxArchProvider = Provider<String?>((ref) => linuxArch(Abi.current()));

/// The file in the data folder that the helper which replaces the closed app
/// creates when it could not (see [UpdateInstaller]). Null without a data
/// folder.
final updateFailureMarkerProvider = Provider<String?>((ref) {
  final database = ref.watch(startupInfoProvider).databasePath;
  return database.isEmpty ? null : p.join(p.dirname(database), 'update-failed');
});

/// The folder in which each download gets a new folder of its own: the
/// system's folder for temporary files, or on Android the cache's `updates`
/// folder, the only one shared with the system installer (update_paths.xml).
final updateStagingRootProvider = Provider<Future<Directory> Function()>((ref) => _stagingRoot);

Future<Directory> _stagingRoot() async =>
    Platform.isAndroid ? Directory(p.join((await getTemporaryDirectory()).path, 'updates')) : Directory.systemTemp;

enum UpdatePhase { idle, checking, upToDate, available, downloading, installing, failed }

class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.release,
    this.progress = 0,
    this.error,
    this.checkedAt,
    this.lastInstallFailed = false,
  });

  final UpdatePhase phase;

  /// The newer release, when there is one.
  final ReleaseInfo? release;

  /// 0 to 1 while downloading.
  final double progress;
  final AppException? error;
  final DateTime? checkedAt;

  /// The last update was to be put in place after the app closed, and could
  /// not be: this version started again.
  final bool lastInstallFailed;

  UpdateState copyWith({UpdatePhase? phase, double? progress, AppException? error, DateTime? checkedAt}) => UpdateState(
    phase: phase ?? this.phase,
    release: release,
    progress: progress ?? this.progress,
    error: error,
    checkedAt: checkedAt ?? this.checkedAt,
    lastInstallFailed: lastInstallFailed,
  );
}

final updateProvider = NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

/// Asks GitHub for the latest release, announces a newer one, and on the
/// user's word downloads it and replaces this version.
class UpdateController extends Notifier<UpdateState> {
  /// How often the automatic check runs, and how long after the app starts
  /// the first one waits (so starting the app opens no connection).
  static const every = Duration(hours: 24);
  static const firstDelay = Duration(minutes: 1);

  Timer? _timer;

  @override
  UpdateState build() {
    ref.onDispose(() => _timer?.cancel());
    if (!_installFailed()) return const UpdateState();
    _log.warn('The last update could not be put in place');
    return UpdateState(phase: UpdatePhase.failed, lastInstallFailed: true, error: installFailure);
  }

  /// What is reported when the last update could not be put in place.
  static final installFailure = AppException(
    FailureKind.unknown,
    'The last update could not be installed, so this version started again.',
    hint: 'Download the new version from the release page and install it yourself.',
  );

  /// Whether the helper that was to put the last update in place after the
  /// app closed left word that it could not. Reported once.
  bool _installFailed() {
    final marker = ref.read(updateFailureMarkerProvider);
    if (marker == null) return false;
    try {
      final file = File(marker);
      if (!file.existsSync()) return false;
      file.deleteSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  AppVersion? get current => AppVersion.tryParse(ref.read(startupInfoProvider).version);

  InstallKind get installKind => ref.read(installKindProvider);

  /// Starts the automatic checks, when the setting is on.
  void start() {
    _timer?.cancel();
    _timer = Timer(firstDelay, _automatic);
  }

  /// Hides the report of a failed update.
  void dismissFailure() {
    final s = state;
    if (!s.lastInstallFailed) return;
    final onlyThat = identical(s.error, installFailure);
    state = UpdateState(
      phase: onlyThat ? UpdatePhase.idle : s.phase,
      release: s.release,
      progress: s.progress,
      error: onlyThat ? null : s.error,
      checkedAt: s.checkedAt,
    );
  }

  Future<void> _automatic() async {
    _timer = Timer(const Duration(hours: 1), _automatic);
    final s = ref.read(settingsProvider);
    if (!s.checkForUpdates) return;
    final last = DateTime.fromMillisecondsSinceEpoch(s.lastUpdateCheckMs);
    if (DateTime.now().difference(last) < every) return;
    await check(manual: false);
  }

  /// Asks for the latest release. An automatic check fails quietly (it is
  /// logged) and does not announce a version the user skipped.
  Future<void> check({bool manual = true}) async {
    if (state.phase == UpdatePhase.checking ||
        state.phase == UpdatePhase.downloading ||
        state.phase == UpdatePhase.installing) {
      return;
    }
    // A failed update stays reported until dismissed, or a newer version is
    // offered in its place.
    final failed = state.lastInstallFailed;
    state = UpdateState(phase: UpdatePhase.checking, checkedAt: state.checkedAt, lastInstallFailed: failed);
    try {
      final latest = await ref.read(releaseSourceProvider).latest();
      final now = DateTime.now();
      await ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(lastUpdateCheckMs: now.millisecondsSinceEpoch));
      final mine = current;
      final newer = latest != null && mine != null && latest.version > mine;
      final skipped = !manual && newer && ref.read(settingsProvider).skippedUpdateVersion == '${latest.version}';
      state = newer && !skipped
          ? UpdateState(phase: UpdatePhase.available, release: latest, checkedAt: now)
          : UpdateState(phase: UpdatePhase.upToDate, checkedAt: now, lastInstallFailed: failed);
    } on Object catch (e) {
      final error = AppException.from(e, action: 'Checking for updates');
      _log.warn('Update check failed', error: e);
      state = manual
          ? UpdateState(phase: UpdatePhase.failed, error: error, lastInstallFailed: failed)
          : UpdateState(lastInstallFailed: failed);
    }
  }

  /// Hides the announcement until a newer version than this one comes out.
  Future<void> skip() async {
    final r = state.release;
    if (r == null) return;
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(skippedUpdateVersion: '${r.version}'));
    state = UpdateState(phase: UpdatePhase.idle, checkedAt: state.checkedAt);
  }

  /// Hides the announcement for now.
  void later() {
    if (state.phase == UpdatePhase.available) state = UpdateState(checkedAt: state.checkedAt);
  }

  /// Downloads the release file for this install, checks it, and puts it in
  /// place. Returns how it went; [InstallOutcome.closeApp] means the app
  /// should now close so that the new version can start.
  Future<InstallOutcome?> install() async {
    final release = state.release;
    if (release == null) return null;
    // Checked again: only a version newer than the running one is installed.
    final mine = current;
    if (mine == null || !(release.version > mine)) {
      state = state.copyWith(
        phase: UpdatePhase.failed,
        error: AppException(
          FailureKind.unsupported,
          'Version ${release.version} is not newer than this one, so it is not installed.',
        ),
      );
      return null;
    }
    final kind = installKind;
    final asset = assetFor(release, kind, arch: ref.read(linuxArchProvider));
    if (asset == null) {
      state = state.copyWith(
        phase: UpdatePhase.failed,
        error: AppException(
          FailureKind.unsupported,
          'This copy of the app cannot update itself.',
          hint: 'Download the new version from the release page.',
        ),
      );
      return null;
    }
    state = state.copyWith(phase: UpdatePhase.downloading, progress: 0);
    try {
      final downloader = UpdateDownloader(ref.read(releaseSourceProvider), root: ref.read(updateStagingRootProvider));
      final staged = await downloader.fetch(
        release,
        asset,
        onProgress: (f) => state = state.copyWith(phase: UpdatePhase.downloading, progress: f),
      );
      state = state.copyWith(phase: UpdatePhase.installing, progress: 1);
      _log.event('Installing update', {'version': '${release.version}', 'kind': kind.name});
      final outcome = await ref.read(updateInstallerProvider).install(kind, staged);
      state = state.copyWith(phase: UpdatePhase.available);
      return outcome;
    } on Object catch (e) {
      _log.warn('Update failed', error: e);
      state = state.copyWith(
        phase: UpdatePhase.failed,
        error: AppException.from(e, action: 'Updating'),
      );
      return null;
    }
  }

  /// Closes the app the usual way (connections closed) so
  /// that the new version can take its place.
  Future<void> closeForUpdate() async {
    await ServicesBinding.instance.exitApplication(AppExitType.cancelable);
  }
}
