import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/security/path_guard.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../ssh/ssh_connection.dart';
import '../../terminal/workspace_controller.dart';
import '../file_source.dart';
import '../remote_fs.dart';
import '../transfer_queue.dart';
import 'file_pane.dart';

class SftpPage extends ConsumerStatefulWidget {
  const SftpPage({super.key, this.initialProfileId});
  final String? initialProfileId;

  @override
  ConsumerState<SftpPage> createState() => _SftpPageState();
}

/// Survives navigation away from the SFTP page so the browser stays
/// connected while transfers run.
class SftpSessionState {
  SftpSessionState({this.profileId, this.connection, this.source});
  final String? profileId;
  final SshConnection? connection;
  final RemoteFileSource? source;
}

final sftpSessionProvider = StateProvider<SftpSessionState>((ref) => SftpSessionState());

class _SftpPageState extends ConsumerState<SftpPage> {
  final _localKey = GlobalKey<FilePaneState>();
  final _remoteKey = GlobalKey<FilePaneState>();
  static const _local = LocalFileSource();
  bool _connecting = false;

  /// Phone only: which side is visible.
  bool _showRemote = true;
  int _refresh = 0;
  int _lastCompleted = 0;
  StreamSubscription<AppException?>? _closedWatch;
  late final TransferQueue _queue = ref.read(transferQueueProvider);

  @override
  void initState() {
    super.initState();
    final initial = widget.initialProfileId;
    if (initial != null && ref.read(sftpSessionProvider).profileId != initial) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _connect(initial));
    }
    _queue.addListener(_onQueue);
  }

  @override
  void didUpdateWidget(SftpPage old) {
    super.didUpdateWidget(old);
    final id = widget.initialProfileId;
    if (id != null && id != old.initialProfileId && id != ref.read(sftpSessionProvider).profileId) _connect(id);
  }

  @override
  void dispose() {
    _queue.removeListener(_onQueue);
    unawaited(_closedWatch?.cancel());
    super.dispose();
  }

  void _onQueue() {
    final done = _queue.tasks.where((t) => t.status == TransferStatus.completed).length;
    if (done != _lastCompleted && mounted) {
      _lastCompleted = done;
      setState(() => _refresh++);
    }
  }

  Future<void> _connect(String profileId) async {
    final profile = await ref.read(connectionRepositoryProvider).getById(profileId);
    if (profile == null || !mounted) return;
    await _disconnect();
    setState(() => _connecting = true);
    try {
      final target = await ref.read(workspaceProvider.notifier).targetFor(profile);
      final conn = await ref.read(connectionManagerProvider).shared(target, ref.read(sshInteractionProvider));
      conn.retain();
      final sftp = await conn.sftp();
      if (!mounted) {
        await conn.release();
        return;
      }
      ref.read(sftpSessionProvider.notifier).state = SftpSessionState(
        profileId: profileId,
        connection: conn,
        source: RemoteFileSource(RemoteFs(sftp), cacheId: 'sftp:$profileId'),
      );
      _closedWatch = conn.closed.asStream().listen((err) {
        if (!mounted) return;
        ref.read(sftpSessionProvider.notifier).state = SftpSessionState(profileId: profileId);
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
    ref.read(sftpSessionProvider.notifier).state = SftpSessionState(profileId: s.profileId);
    await s.connection?.release();
  }

  /// Checks for name clashes in the destination and asks before
  /// overwriting.
  Future<List<FileEntry>?> _confirmOverwrite(List<FileEntry> entries, FileSource dest, String dir) async {
    final clashes = <FileEntry>[];
    for (final e in entries) {
      if (await dest.exists(dest.pathContext.join(dir, e.name))) clashes.add(e);
    }
    if (clashes.isEmpty || !mounted) return entries;
    final ok = await confirmDialog(
      context,
      title: 'Replace ${clashes.length} existing item(s)?',
      message:
          '${clashes.map((e) => e.name).take(8).join(', ')}${clashes.length > 8 ? '…' : ''} already exist in $dir.\n\n'
          'Files are replaced; folders are merged (files inside with the same name are replaced).',
      confirmLabel: 'Replace',
      destructive: true,
    );
    return ok ? entries : null;
  }

  Future<void> _upload(List<FileEntry> entries) async {
    final s = ref.read(sftpSessionProvider);
    final conn = s.connection;
    final dir = _remoteKey.currentState?.currentDir;
    if (conn == null || s.source == null || dir == null) return showInfo(context, 'Connect to a server first.');
    final list = await _confirmOverwrite(entries, s.source!, dir);
    if (list == null) return;
    final queue = ref.read(transferQueueProvider);
    for (final e in list) {
      queue.enqueue(
        direction: TransferDirection.upload,
        localPath: e.path,
        remotePath: posix.join(dir, e.name),
        isDirectory: e.isDirectory,
        connection: conn,
      );
    }
  }

  Future<void> _download(List<FileEntry> entries) async {
    final s = ref.read(sftpSessionProvider);
    final conn = s.connection;
    final dir = _localKey.currentState?.currentDir;
    if (conn == null || dir == null) return;
    final list = await _confirmOverwrite(entries, _local, dir);
    if (list == null) return;
    final queue = ref.read(transferQueueProvider);
    for (final e in list) {
      final String localPath;
      try {
        localPath = PathGuard.child(dir, e.name);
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
      );
    }
  }

  Future<void> _osDrop(List<String> paths, String remoteDir) async {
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
    final profiles = [...(ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[])]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final connected = session.connection?.isConnected ?? false;
    final localPane = FilePane(
      key: _localKey,
      title: 'LOCAL',
      source: _local,
      transferLabel: 'Upload',
      refreshToken: _refresh,
      onTransfer: _upload,
    );
    final remotePane = FilePane(
      key: _remoteKey,
      title: 'REMOTE',
      source: connected ? session.source : null,
      transferLabel: 'Download',
      refreshToken: _refresh,
      onTransfer: _download,
      onOsDrop: PlatformInfo.isAndroid ? null : _osDrop,
    );
    final chooser = AppSelect<String>(
      value: session.profileId,
      options: profiles.map((p) => p.id).toList(),
      placeholder: profiles.isEmpty ? 'No saved connections' : 'Choose a connection',
      label: (id) {
        final p = profiles.where((p) => p.id == id).firstOrNull;
        return p == null ? 'Unknown' : '${p.name} — ${p.displayAddress}';
      },
      onChanged: (id) {
        if (id != null) _connect(id);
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
                else if (session.profileId != null)
                  IconAction(
                    icon: LucideIcons.refreshCw,
                    tooltip: 'Reconnect',
                    onPressed: () => _connect(session.profileId!),
                  ),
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
              ] else if (session.profileId != null)
                OutlineButton(
                  size: ButtonSize.small,
                  onPressed: () => _connect(session.profileId!),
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

class _TransferPanelState extends ConsumerState<TransferPanel> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final queue = ref.watch(transferQueueProvider);
    final tasks = queue.tasks;
    if (tasks.isEmpty) return const SizedBox.shrink();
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
                itemCount: tasks.length,
                itemBuilder: (context, i) => _TransferRow(task: tasks[i], onCancel: () => queue.cancel(tasks[i])),
              ),
            ),
        ],
      ),
    );
  }
}

class _TransferRow extends StatelessWidget {
  const _TransferRow({required this.task, required this.onCancel});
  final TransferTask task;
  final VoidCallback onCancel;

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
        '${formatBytes(t.transferredBytes)} of ${formatBytes(t.totalBytes)} · ${formatRate(t.bytesPerSecond)}'
            '${t.filesTotal > 1 ? ' · ${t.filesDone}/${t.filesTotal} files' : ''}',
      TransferStatus.completed => '${formatBytes(t.totalBytes)}${t.filesTotal > 1 ? ' · ${t.filesTotal} files' : ''}',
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
        ],
      ),
    );
  }
}
