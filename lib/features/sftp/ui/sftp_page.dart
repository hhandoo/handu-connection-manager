import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/security/path_guard.dart';
import '../../../core/utilities/batches.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../settings/app_lock.dart';
import '../../ssh/ssh_connection.dart';
import '../../terminal/workspace_controller.dart';
import '../file_source.dart';
import '../remote_fs.dart';
import '../transfer_queue.dart';
import 'file_pane.dart';
import 'sftp_editor.dart';

class SftpPage extends ConsumerStatefulWidget {
  const SftpPage({super.key, this.initialServerId, this.initialSshProfileId});

  /// A saved SFTP server to open.
  final String? initialServerId;

  /// A saved SSH connection to browse files on, without saving an SFTP
  /// server: optional reuse of the SSH settings, nothing is created.
  final String? initialSshProfileId;

  @override
  ConsumerState<SftpPage> createState() => _SftpPageState();

  /// How often the panes are read again while transfers keep finishing.
  static const refreshEvery = Duration(milliseconds: 400);
}

/// Survives navigation away from the SFTP page so the browser stays
/// connected while transfers run.
class SftpSessionState {
  SftpSessionState({this.serverId, this.sshProfileId, this.server, this.label, this.connection, this.source});

  /// The saved SFTP server on show.
  final String? serverId;

  /// Or a saved SSH connection browsed without an SFTP record.
  final String? sshProfileId;

  /// The SFTP server's settings, for start folders and transfer options.
  final SftpProfile? server;
  final String? label;
  final SshConnection? connection;
  final RemoteFileSource? source;

  /// Identifies what is chosen, for the chooser: `sftp:<id>` or `ssh:<id>`.
  String? get choice => serverId != null ? 'sftp:$serverId' : (sshProfileId != null ? 'ssh:$sshProfileId' : null);

  SftpSessionState disconnected() =>
      SftpSessionState(serverId: serverId, sshProfileId: sshProfileId, server: server, label: label);
}

final sftpSessionProvider = StateProvider<SftpSessionState>((ref) => SftpSessionState());

/// The saved SFTP server that is open and connected, if any.
final sftpOpenServerProvider = Provider<String?>((ref) {
  final s = ref.watch(sftpSessionProvider);
  return (s.connection?.isConnected ?? false) ? s.serverId : null;
});

class _SftpPageState extends ConsumerState<SftpPage> {
  final _localKey = GlobalKey<FilePaneState>();
  final _remoteKey = GlobalKey<FilePaneState>();
  static const _home = LocalFileSource();
  bool _connecting = false;

  /// Phone only: which side is visible.
  bool _showRemote = true;
  int _localRefresh = 0;
  int _remoteRefresh = 0;
  int _uploadsSeen = 0;
  int _downloadsSeen = 0;
  bool _localStale = false;
  bool _remoteStale = false;
  Timer? _refreshTimer;
  StreamSubscription<AppException?>? _closedWatch;
  late final TransferQueue _queue = ref.read(transferQueueProvider);

  /// The local side, and the server it was chosen for. Kept while the server
  /// stays the same, so the pane keeps its folder when the page rebuilds.
  LocalFileSource _local = _home;
  SftpProfile? _localServer;

  @override
  void initState() {
    super.initState();
    final initial = _initialChoice(widget);
    if (initial != null && ref.read(sftpSessionProvider).choice != initial) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _connect(initial));
    }
    _useLocalStart(ref.read(sftpSessionProvider).server);
    ref.listenManual(sftpSessionProvider, (_, next) => setState(() => _useLocalStart(next.server)));
    // Set now, not on first use: the first notification may be a completion.
    _uploadsSeen = _queue.uploadsCompleted;
    _downloadsSeen = _queue.downloadsCompleted;
    _queue.addListener(_onQueue);
  }

  @override
  void didUpdateWidget(SftpPage old) {
    super.didUpdateWidget(old);
    final choice = _initialChoice(widget);
    if (choice != null && choice != _initialChoice(old) && choice != ref.read(sftpSessionProvider).choice) {
      _connect(choice);
    }
  }

  static String? _initialChoice(SftpPage w) => w.initialServerId != null
      ? 'sftp:${w.initialServerId}'
      : (w.initialSshProfileId != null ? 'ssh:${w.initialSshProfileId}' : null);

  /// Chooses the local side for [server]: its local start folder when it has
  /// one. Nothing is read from disk here: the pane checks that the folder
  /// exists when it opens it, and falls back to the home folder.
  void _useLocalStart(SftpProfile? server) {
    if (identical(server, _localServer)) return;
    _localServer = server;
    final path = server?.localPath.trim() ?? '';
    // Never touched: on Windows, looking at a network path sends the user's
    // sign-in to that host.
    final network = PathGuard.isNetworkPath(path);
    if (network) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showInfo(context, 'The local start folder is a network path, so the home folder is shown.');
      });
    }
    _local = path.isEmpty || network ? _home : LocalFileSource(startPath: path);
  }

  @override
  void dispose() {
    _queue.removeListener(_onQueue);
    _refreshTimer?.cancel();
    unawaited(_closedWatch?.cancel());
    super.dispose();
  }

  /// A finished upload changes the remote side and a finished download the
  /// local one, so only that pane is read again. Many small files can finish
  /// many times a second: while transfers run, the panes are read at most
  /// every [SftpPage.refreshEvery], and at once when the last one ends.
  void _onQueue() {
    if (_queue.uploadsCompleted != _uploadsSeen) {
      _uploadsSeen = _queue.uploadsCompleted;
      _remoteStale = true;
    }
    if (_queue.downloadsCompleted != _downloadsSeen) {
      _downloadsSeen = _queue.downloadsCompleted;
      _localStale = true;
    }
    if (!_localStale && !_remoteStale) return;
    if (_queue.activeCount == 0) {
      _refreshPanes();
    } else {
      _refreshTimer ??= Timer(SftpPage.refreshEvery, _refreshPanes);
    }
  }

  void _refreshPanes() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    if (!mounted || (!_localStale && !_remoteStale)) return;
    setState(() {
      if (_localStale) _localRefresh++;
      if (_remoteStale) _remoteRefresh++;
      _localStale = _remoteStale = false;
    });
  }

  /// Connects to `sftp:<id>` (a saved SFTP server) or `ssh:<id>` (browsing
  /// a saved SSH connection). An SFTP server gets a connection of its own;
  /// an SSH connection shares the one its terminals use.
  Future<void> _connect(String choice) async {
    final sep = choice.indexOf(':');
    if (sep < 0) return;
    final kind = choice.substring(0, sep);
    final id = choice.substring(sep + 1);
    await _disconnect();
    if (!mounted) return;
    setState(() => _connecting = true);
    var state = SftpSessionState();
    try {
      final SshConnection conn;
      if (kind == 'sftp') {
        final server = await ref.read(sftpProfileRepositoryProvider).getById(id);
        if (server == null || !mounted) return;
        state = SftpSessionState(serverId: id, server: server, label: server.name);
        ref.read(sftpSessionProvider.notifier).state = state;
        final target = await ref.read(targetResolverProvider).resolveSftp(server, ref.read(settingsProvider));
        conn = await ref.read(connectionManagerProvider).connect(target, ref.read(sshInteractionProvider));
        await ref.read(sftpProfileRepositoryProvider).recordConnected(id, DateTime.now());
      } else {
        final profile = await ref.read(connectionRepositoryProvider).getById(id);
        if (profile == null || !mounted) return;
        state = SftpSessionState(sshProfileId: id, label: profile.name);
        ref.read(sftpSessionProvider.notifier).state = state;
        final target = await ref.read(workspaceProvider.notifier).targetFor(profile);
        conn = await ref.read(connectionManagerProvider).shared(target, ref.read(sshInteractionProvider));
      }
      conn.retain();
      final sftp = await conn.sftp();
      if (!mounted) {
        await conn.release();
        return;
      }
      final server = state.server;
      ref.read(sftpSessionProvider.notifier).state = SftpSessionState(
        serverId: state.serverId,
        sshProfileId: state.sshProfileId,
        server: server,
        label: state.label,
        connection: conn,
        source: RemoteFileSource(RemoteFs(sftp), cacheId: choice, startPath: server?.remotePath ?? ''),
      );
      _closedWatch = conn.closed.asStream().listen((err) {
        if (!mounted) return;
        ref.read(sftpSessionProvider.notifier).state = ref.read(sftpSessionProvider).disconnected();
        if (err != null) showError(context, err, title: 'SFTP disconnected');
      });
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Could not open SFTP');
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _disconnect() async {
    final s = ref.read(sftpSessionProvider);
    await _closedWatch?.cancel();
    _closedWatch = null;
    ref.read(sftpSessionProvider.notifier).state = s.disconnected();
    await s.connection?.release();
  }

  /// Applies the server's "file already exists" choice. Returns each entry
  /// with the name to write it under, or null when the user cancels.
  Future<List<(FileEntry, String)>?> _resolveConflicts(List<FileEntry> entries, FileSource dest, String dir) async {
    final policy =
        ref.read(sftpSessionProvider).server?.conflictPolicy ?? ref.read(settingsProvider).sftpConflictPolicy;
    // One round trip each, so asked together: a large selection does not
    // wait for hundreds of them in turn before anything starts.
    final exists = await inBatches(entries, (e) => dest.exists(dest.pathContext.join(dir, e.name)));
    final clashes = {
      for (var i = 0; i < entries.length; i++)
        if (exists[i]) entries[i],
    };
    if (clashes.isEmpty) return [for (final e in entries) (e, e.name)];
    switch (policy) {
      case TransferConflictPolicy.overwrite:
        return [for (final e in entries) (e, e.name)];
      case TransferConflictPolicy.skip:
        if (mounted) showInfo(context, 'Skipped ${clashes.length} existing item(s).');
        return [
          for (final e in entries)
            if (!clashes.contains(e)) (e, e.name),
        ];
      case TransferConflictPolicy.rename:
        final out = <(FileEntry, String)>[];
        for (final e in entries) {
          out.add((e, clashes.contains(e) ? await _freeName(dest, dir, e.name) : e.name));
        }
        return out;
      case TransferConflictPolicy.ask:
        if (!mounted) return null;
        final ok = await confirmDialog(
          context,
          title: 'Replace ${clashes.length} existing item(s)?',
          message:
              '${clashes.map((e) => e.name).take(8).join(', ')}${clashes.length > 8 ? '…' : ''} already exist in $dir.\n\n'
              'Files are replaced; folders are merged (files inside with the same name are replaced).',
          confirmLabel: 'Replace',
          destructive: true,
        );
        return ok ? [for (final e in entries) (e, e.name)] : null;
    }
  }

  /// `report.pdf` → `report (1).pdf`, the first name not yet taken.
  static Future<String> _freeName(FileSource dest, String dir, String name) async {
    final ctx = dest.pathContext;
    final ext = name.startsWith('.') ? '' : ctx.extension(name);
    final stem = ext.isEmpty ? name : name.substring(0, name.length - ext.length);
    for (var i = 1; i < 1000; i++) {
      final candidate = '$stem ($i)$ext';
      if (!await dest.exists(ctx.join(dir, candidate))) return candidate;
    }
    return '$stem (${DateTime.now().millisecondsSinceEpoch})$ext';
  }

  Future<void> _upload(List<FileEntry> entries) async {
    final s = ref.read(sftpSessionProvider);
    final conn = s.connection;
    final dir = _remoteKey.currentState?.currentDir;
    if (conn == null || s.source == null || dir == null) return showInfo(context, 'Connect to a server first.');
    final list = await _resolveConflicts(entries, s.source!, dir);
    if (list == null) return;
    final queue = ref.read(transferQueueProvider);
    for (final (e, name) in list) {
      queue.enqueue(
        direction: TransferDirection.upload,
        localPath: e.path,
        remotePath: posix.join(dir, name),
        isDirectory: e.isDirectory,
        connection: conn,
        preserveTimestamps: s.server?.preserveTimestamps ?? ref.read(settingsProvider).sftpPreserveTimestamps,
      );
    }
  }

  Future<void> _download(List<FileEntry> entries) async {
    final s = ref.read(sftpSessionProvider);
    final conn = s.connection;
    final dir = _localKey.currentState?.currentDir;
    if (conn == null || dir == null) return;
    final list = await _resolveConflicts(entries, _local, dir);
    if (list == null) return;
    final queue = ref.read(transferQueueProvider);
    for (final (e, name) in list) {
      final String localPath;
      try {
        localPath = PathGuard.child(dir, name);
      } on AppException catch (err) {
        if (mounted) showError(context, err);
        continue;
      }
      queue.enqueue(
        direction: TransferDirection.download,
        localPath: localPath,
        remotePath: e.path,
        isDirectory: e.isDirectory,
        connection: conn,
        preserveTimestamps: s.server?.preserveTimestamps ?? ref.read(settingsProvider).sftpPreserveTimestamps,
      );
    }
  }

  Future<void> _osDrop(List<String> paths, String remoteDir) async {
    if (ref.read(appLockProvider).locked) return;
    final entries = <FileEntry>[];
    for (final path in paths) {
      final type = await FileSystemEntity.type(path);
      if (type == FileSystemEntityType.notFound) continue;
      entries.add(FileEntry(name: p.basename(path), path: path, isDirectory: type == FileSystemEntityType.directory));
    }
    if (entries.isNotEmpty) await _upload(entries);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = ref.watch(sftpSessionProvider);
    final servers = ref.watch(sftpProfilesProvider).value ?? const <SftpProfile>[];
    final sshProfiles = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final connected = session.connection?.isConnected ?? false;
    final localPane = FilePane(
      key: _localKey,
      title: 'LOCAL',
      source: _local,
      transferLabel: 'Upload',
      refreshToken: _localRefresh,
      onTransfer: _upload,
    );
    final remotePane = FilePane(
      key: _remoteKey,
      title: 'REMOTE',
      source: connected ? session.source : null,
      transferLabel: 'Download',
      refreshToken: _remoteRefresh,
      onTransfer: _download,
      onOsDrop: PlatformInfo.isAndroid ? null : _osDrop,
      initialShowHidden: session.server?.showHiddenFiles ?? ref.watch(settingsProvider).sftpShowHiddenFiles,
    );
    // Saved SFTP servers; an SSH connection appears only while it is being
    // browsed, as it was opened from the SSH side.
    final options = [
      for (final s in servers) 'sftp:${s.id}',
      if (session.sshProfileId != null) 'ssh:${session.sshProfileId}',
    ];
    final chooser = AppSelect<String>(
      value: session.choice,
      options: options,
      placeholder: servers.isEmpty ? 'No saved SFTP servers' : 'Choose an SFTP server',
      label: (choice) {
        if (choice.startsWith('ssh:')) {
          final p = sshProfiles.where((p) => 'ssh:${p.id}' == choice).firstOrNull;
          return p == null ? (session.label ?? 'SSH connection') : '${p.name} — over SSH';
        }
        final s = servers.where((s) => 'sftp:${s.id}' == choice).firstOrNull;
        return s == null ? 'Unknown' : '${s.name} — ${s.address}';
      },
      onChanged: (choice) {
        if (choice != null) _connect(choice);
      },
    );
    final manage = IconAction(
      icon: LucideIcons.listTree,
      tooltip: 'Manage SFTP servers',
      onPressed: () => context.go('/sftp/servers'),
    );
    final add = IconAction(
      icon: LucideIcons.plus,
      tooltip: 'New SFTP connection',
      onPressed: () async {
        final created = await showSftpEditor(context, ref);
        if (created != null && mounted) unawaited(_connect('sftp:${created.id}'));
      },
    );

    if (Layout.isPhone(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.sm, Space.sm),
            child: Row(
              children: [
                Expanded(child: chooser),
                const SizedBox(width: Space.sm),
                if (_connecting)
                  const Padding(padding: EdgeInsets.all(Space.sm), child: CircularProgressIndicator(size: 18))
                else if (connected)
                  IconAction(icon: LucideIcons.unplug, tooltip: 'Disconnect', onPressed: _disconnect)
                else if (session.choice != null)
                  IconAction(
                    icon: LucideIcons.refreshCw,
                    tooltip: 'Reconnect',
                    onPressed: () => _connect(session.choice!),
                  ),
                add,
              ],
            ),
          ),
          _SideSwitch(remote: _showRemote, onChanged: (v) => setState(() => _showRemote = v)),
          Expanded(
            // Both sides stay alive: transfers need the folder of each.
            child: IndexedStack(index: _showRemote ? 1 : 0, sizing: StackFit.expand, children: [localPane, remotePane]),
          ),
          const TransferPanel(),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.hardDrive, size: 16),
              const SizedBox(width: Space.sm),
              const Text('SFTP').semiBold(),
              const SizedBox(width: Space.lg),
              SizedBox(width: 320, child: chooser),
              add,
              manage,
              const SizedBox(width: Space.sm),
              if (_connecting)
                const Row(
                  children: [
                    CircularProgressIndicator(size: 14),
                    SizedBox(width: Space.sm),
                    Text('Connecting…'),
                  ],
                )
              else if (connected) ...[
                const StatusDot(color: StatusColors.online, size: 7),
                const SizedBox(width: Space.sm),
                Flexible(
                  child: Text(
                    session.connection!.target.address,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 12),
                  ),
                ),
                const SizedBox(width: Space.sm),
                GhostButton(size: ButtonSize.small, onPressed: _disconnect, child: const Text('Disconnect')),
              ] else if (session.choice != null)
                OutlineButton(
                  size: ButtonSize.small,
                  onPressed: () => _connect(session.choice!),
                  child: const Text('Reconnect'),
                ),
              const SizedBox(width: Space.md),
              Expanded(
                child: const Text(
                  'Drag files between panes or from your file manager',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ).xSmall().muted(),
              ),
            ],
          ),
        ),
        Expanded(
          child: ResizablePanel.horizontal(
            children: [
              ResizablePane.flex(child: localPane),
              ResizablePane.flex(child: remotePane),
            ],
          ),
        ),
        const TransferPanel(),
      ],
    );
  }
}

/// "This phone | Server" for screens with room for one file list.
class _SideSwitch extends StatelessWidget {
  const _SideSwitch({required this.remote, required this.onChanged});
  final bool remote;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget side(String label, IconData icon, {required bool value}) {
      final selected = remote == value;
      final color = selected ? cs.foreground : cs.mutedForeground;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(value),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: selected ? cs.primary : cs.border, width: selected ? 2 : 1),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 15, color: color),
                  const SizedBox(width: Space.sm),
                  Text(
                    label,
                    style: TextStyle(fontSize: 13.5, color: color, fontWeight: selected ? FontWeight.w600 : null),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        side(PlatformInfo.isAndroid ? 'This phone' : 'Local', LucideIcons.smartphone, value: false),
        side('Server', LucideIcons.server, value: true),
      ],
    );
  }
}

class TransferPanel extends ConsumerStatefulWidget {
  const TransferPanel({super.key});
  @override
  ConsumerState<TransferPanel> createState() => _TransferPanelState();
}

/// Which transfers the panel lists.
enum TransferView {
  all('All'),
  running('Running'),
  queued('Queued'),
  completed('Completed'),
  failed('Failed');

  const TransferView(this.label);
  final String label;

  bool shows(TransferTask t) => switch (this) {
    all => true,
    running => t.status == TransferStatus.running,
    queued => t.status == TransferStatus.queued,
    completed => t.status == TransferStatus.completed,
    failed => t.status == TransferStatus.failed || t.status == TransferStatus.cancelled,
  };
}

class _TransferPanelState extends ConsumerState<TransferPanel> {
  bool _expanded = true;
  TransferView _view = TransferView.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final queue = ref.watch(transferQueueProvider);
    final tasks = queue.tasks;
    if (tasks.isEmpty) return const SizedBox.shrink();
    final shown = tasks.where(_view.shows).toList();
    final phone = Layout.isPhone(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              child: Row(
                children: [
                  Icon(_expanded ? LucideIcons.chevronDown : LucideIcons.chevronUp, size: 14),
                  const SizedBox(width: Space.sm),
                  const Text('Transfers').xSmall().semiBold(),
                  const SizedBox(width: Space.sm),
                  Text(
                    queue.activeCount == 0
                        ? '${tasks.length} finished'
                        : '${queue.activeCount} active · ${formatRate(queue.totalRate)}',
                  ).xSmall().muted(),
                  const Spacer(),
                  if (_expanded && !phone)
                    for (final v in TransferView.values)
                      if (v == TransferView.all || tasks.any(v.shows))
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Toggle(
                            value: _view == v,
                            style: const ButtonStyle.ghost(size: ButtonSize.small, density: ButtonDensity.dense),
                            onChanged: (_) => setState(() => _view = v),
                            child: Text(v == TransferView.all ? v.label : '${v.label} ${tasks.where(v.shows).length}')
                                .xSmall(),
                          ),
                        ),
                  if (tasks.any((t) => t.canRetry && t.status == TransferStatus.failed))
                    GhostButton(
                      size: ButtonSize.small,
                      density: ButtonDensity.dense,
                      onPressed: () {
                        for (final t in tasks.where((t) => t.canRetry && t.status == TransferStatus.failed)) {
                          queue.retry(t);
                        }
                      },
                      child: const Text('Retry failed'),
                    ),
                  if (tasks.any((t) => !t.isActive))
                    GhostButton(
                      size: ButtonSize.small,
                      density: ButtonDensity.dense,
                      onPressed: queue.clearFinished,
                      child: const Text('Clear finished'),
                    ),
                ],
              ),
            ),
          ),
          if (_expanded)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: shown.length,
                itemBuilder: (context, i) => _TransferRow(
                  task: shown[i],
                  onCancel: () => queue.cancel(shown[i]),
                  onRetry: () => queue.retry(shown[i]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TransferRow extends StatelessWidget {
  const _TransferRow({required this.task, required this.onCancel, required this.onRetry});
  final TransferTask task;
  final VoidCallback onCancel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = task;
    final color = switch (t.status) {
      TransferStatus.completed => StatusColors.online,
      TransferStatus.failed => StatusColors.error,
      TransferStatus.cancelled => StatusColors.offline,
      _ => theme.colorScheme.primary,
    };
    final detail = switch (t.status) {
      TransferStatus.queued => 'Queued',
      TransferStatus.running =>
        '${(t.progress * 100).floor()}% · ${formatBytes(t.transferredBytes)} of ${formatBytes(t.totalBytes)}'
            ' · ${formatRate(t.bytesPerSecond)}'
            '${t.remaining == null ? '' : ' · ${formatDuration(t.remaining!)} left'}'
            '${t.filesTotal > 1 ? ' · ${t.filesDone}/${t.filesTotal} files' : ''}',
      TransferStatus.completed =>
        '${formatBytes(t.totalBytes)}${t.filesTotal > 1 ? ' · ${t.filesTotal} files' : ''}'
            '${t.skippedNote == null ? '' : ' · ${t.skippedNote}'}',
      TransferStatus.failed => t.error ?? 'Failed',
      TransferStatus.cancelled => 'Cancelled',
    };
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      child: Row(
        children: [
          Icon(
            t.direction == TransferDirection.upload ? LucideIcons.upload : LucideIcons.download,
            size: 13,
            color: color,
          ),
          const SizedBox(width: Space.sm),
          SizedBox(
            width: Layout.isPhone(context) ? 120 : 220,
            child: Text(t.name, overflow: TextOverflow.ellipsis).xSmall().medium(),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (t.isActive)
                  LinearProgressIndicator(
                    value: t.status == TransferStatus.queued ? 0 : t.progress,
                    color: color,
                    minHeight: 3,
                  ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: t.status == TransferStatus.failed ? StatusColors.error : theme.colorScheme.mutedForeground,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          if (t.isActive) IconAction(icon: LucideIcons.x, tooltip: 'Cancel', size: 13, onPressed: onCancel),
          if (t.canRetry) IconAction(icon: LucideIcons.rotateCw, tooltip: 'Retry', size: 13, onPressed: onRetry),
        ],
      ),
    );
  }
}
