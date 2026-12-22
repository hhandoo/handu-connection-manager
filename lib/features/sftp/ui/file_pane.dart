import 'dart:async';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../core/platform/android_bridge.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utilities/format.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../settings/app_lock.dart';
import '../directory_size.dart';
import '../file_source.dart';
import 'directory_size_panel.dart';

/// Payload for drags between the two panes.
class FileDragData {
  const FileDragData({required this.remote, required this.entries});
  final bool remote;
  final List<FileEntry> entries;
}

/// Where a pane was left, and what it showed there.
typedef _Visit = ({String dir, List<FileEntry> entries});

/// The last visit of each local start folder, and of each server while it
/// stays connected (a new connection starts afresh). Going to another page
/// and back opens the pane where it was, its listing shown at once while it
/// is read again.
final _localVisits = <String, _Visit>{};
final _remoteVisits = Expando<_Visit>('file pane visit');

_Visit? _lastVisit(FileSource src) => src is LocalFileSource ? _localVisits[src.startPath] : _remoteVisits[src];

void _keepVisit(FileSource src, _Visit visit) {
  if (src is LocalFileSource) {
    _localVisits[src.startPath] = visit;
  } else {
    _remoteVisits[src] = visit;
  }
}

/// A browsable file list with path bar, selection, context menu and
/// drag-and-drop. Transfers are delegated to [onTransfer].
class FilePane extends ConsumerStatefulWidget {
  const FilePane({
    super.key,
    required this.title,
    this.titleDetail,
    required this.source,
    required this.onTransfer,
    this.onReceive,
    this.onOsDrop,
    this.transferLabel,
    this.refreshToken = 0,
    this.initialShowHidden = false,
  });

  /// Whether hidden files show when a new source is opened.
  final bool initialShowHidden;

  /// "Local" or "Remote".
  final String title;

  /// What the side is, when known: the connection's name on the remote side.
  final String? titleDetail;
  final FileSource? source;

  /// Sends [entries] to the other pane. [targetDir] is null when invoked
  /// from a menu (use the other pane's current folder).
  final Future<void> Function(List<FileEntry> entries) onTransfer;

  /// Entries dragged here from the other pane. [onTransfer] moves this pane's
  /// own entries away; this one moves the other pane's entries in, so the two
  /// go in opposite directions.
  final Future<void> Function(List<FileEntry> entries)? onReceive;

  /// Files dropped from the operating system (remote pane only).
  final Future<void> Function(List<String> paths, String targetDir)? onOsDrop;
  final String? transferLabel;

  /// Bump to force a reload (after transfers complete).
  final int refreshToken;

  @override
  ConsumerState<FilePane> createState() => FilePaneState();
}

class FilePaneState extends ConsumerState<FilePane> {
  String? _dir;
  List<FileEntry> _entries = const [];
  final _selected = <String>{};
  int? _anchor;
  bool _loading = false;
  int _loads = 0;

  /// The folder the latest read is for, until it answers.
  String? _opening;
  AppException? _error;
  late bool _showHidden = widget.initialShowHidden;
  bool _dropHover = false;
  final _pathField = TextEditingController();
  final _focus = FocusNode(debugLabel: 'file-pane');

  /// The size calculation shown at the bottom of the pane: running, or a
  /// result kept until the user dismisses it.
  DirectorySizeResult? _size;
  SizeCancellation? _sizeCancel;

  /// The delete running now: how many of [total] items are gone and which
  /// one is being deleted. Null when no delete runs.
  ({int done, int total, String name})? _deleting;

  /// Set when the user asks a running delete to stop: it stops before the
  /// next item, as one folder is deleted in a single call.
  bool _stopDeleting = false;

  String? get currentDir => _dir;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    _init();
  }

  /// Redraws the keyboard cursor when the list gains or loses focus.
  void _focusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(FilePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.source != widget.source) {
      _cancelSize(dismiss: true);
      _showHidden = widget.initialShowHidden;
      _dir = null;
      _opening = null;
      _entries = const [];
      _selected.clear();
      _init();
    } else if (old.refreshToken != widget.refreshToken) {
      refresh();
    }
  }

  @override
  void dispose() {
    _sizeCancel?.cancel();
    _pathField.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Opens the folder the pane was left in, or else the start folder.
  Future<void> _init() async {
    final src = widget.source;
    if (src == null) return;
    final last = _lastVisit(src);
    if (last != null) {
      setState(() {
        _dir = last.dir;
        _pathField.text = _shown(last.dir);
        _entries = last.entries;
      });
      final load = _loads + 1;
      await _load(last.dir, keepSelection: true);
      // Gone meanwhile (or unreadable now): the start folder instead, unless
      // the user has opened another folder since.
      if (!mounted || src != widget.source || _error == null || _loads != load) return;
    }
    await _goHome();
  }

  Future<void> _goHome() async {
    final src = widget.source;
    if (src == null) return;
    try {
      await _load(await src.home());
    } on Object catch (e) {
      if (mounted) setState(() => _error = AppException.from(e));
    }
  }

  Future<void> _load(String dir, {bool keepSelection = false}) async {
    final src = widget.source;
    if (src == null) return;
    // Only the latest read is shown: a slow refresh of the old folder must
    // not replace the folder the user has since opened.
    final load = ++_loads;
    _opening = dir;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await src.list(dir);
      if (!mounted || src != widget.source || load != _loads) return;
      _keepVisit(src, (dir: dir, entries: entries));
      setState(() {
        _dir = dir;
        _pathField.text = _shown(dir);
        _entries = entries;
        if (!keepSelection) {
          _selected.clear();
          _anchor = null;
        } else {
          _selected.retainAll(entries.map((e) => e.path));
        }
      });
    } on Object catch (e) {
      if (mounted && load == _loads) setState(() => _error = AppException.from(e));
    } finally {
      if (load == _loads) _opening = null;
      if (mounted && load == _loads) setState(() => _loading = false);
    }
  }

  /// Reads the folder again; while another folder is opening, that one, so
  /// a refresh never takes the user back to the folder they were leaving.
  void refresh() {
    final dir = _opening ?? _dir;
    if (dir != null) _load(dir, keepSelection: dir == _dir);
  }

  List<FileEntry> get _visible => _showHidden ? _entries : _entries.where((e) => !e.isHidden).toList();

  List<FileEntry> get selection => _visible.where((e) => _selected.contains(e.path)).toList();

  void _up() {
    final src = widget.source;
    if (src == null || _dir == null) return;
    if (_dir == src.root) return;
    final parent = src.pathContext.dirname(_dir!);
    if (parent != _dir) _load(parent);
  }

  /// The folder as shown to the user: without the internal path on Android.
  String _shown(String dir) {
    final root = widget.source?.root;
    if (root == null) return dir;
    final relative = p.relative(dir, from: root);
    return relative == '.' ? p.basename(root) : p.join(p.basename(root), relative);
  }

  /// With a finger there is no Ctrl or double-click: a tap opens a folder
  /// and adds a file to the selection or takes it out again.
  void _touchTap(FileEntry e) {
    // The list takes the keyboard, so a connected keyboard acts on it.
    _focus.requestFocus();
    if (e.isDirectory && _selected.isEmpty) return _open(e);
    _toggle(e);
  }

  void _toggle(FileEntry e) => setState(() {
    if (!_selected.remove(e.path)) _selected.add(e.path);
  });

  /// Copies files from elsewhere on the phone into this folder.
  Future<void> _addFiles() async {
    final dir = _dir;
    if (dir == null) return;
    await guarded(context, () async {
      final count = await copyPickedFilesTo(dir);
      if (count > 0 && mounted) showSuccess(context, '${plural(count, 'file')} added');
    });
    refresh();
  }

  Future<void> _saveToPhone(List<FileEntry> entries) async {
    for (final e in entries.where((e) => !e.isDirectory)) {
      final saved = await guarded(context, () => AndroidBridge.saveToPhone(e.path), errorTitle: 'Could not save');
      if (saved != true || !mounted) return;
      showSuccess(context, 'Saved ${e.name}');
    }
  }

  void _open(FileEntry e) {
    if (e.isDirectory) _load(e.path);
  }

  void _tap(int index, FileEntry e) {
    final keyboard = HardwareKeyboard.instance;
    setState(() {
      if (keyboard.isShiftPressed && _anchor != null) {
        final visible = _visible;
        final a = _anchor!.clamp(0, visible.length - 1);
        final lo = a < index ? a : index;
        final hi = a < index ? index : a;
        _selected
          ..clear()
          ..addAll(visible.sublist(lo, hi + 1).map((e) => e.path));
      } else if (keyboard.isControlPressed || keyboard.isMetaPressed) {
        if (!_selected.remove(e.path)) _selected.add(e.path);
        _anchor = index;
      } else {
        _selected
          ..clear()
          ..add(e.path);
        _anchor = index;
      }
    });
    _focus.requestFocus();
  }

  /// Why [name], typed for one item in a folder, is not a name there, or
  /// null when it is. A path would put the item somewhere else: joined to
  /// the folder, `a/b` goes below it, `..` above it, and `/x` anywhere.
  static String? _nameError(FileSource src, String name, {required String ifPath}) {
    final ctx = src.pathContext;
    if (name == '.' || name == '..') return '"$name" is not a name.';
    if (name.contains('/') ||
        (!src.isRemote && name.contains(ctx.separator)) ||
        ctx.isAbsolute(name) ||
        ctx.rootPrefix(name).isNotEmpty) {
      return ifPath;
    }
    return null;
  }

  Future<void> _mkdir() async {
    final src = widget.source;
    if (src == null || _dir == null) return;
    final typed = await promptText(context, title: 'New folder', label: 'Name', confirmLabel: 'Create');
    final name = typed?.trim() ?? '';
    if (name.isEmpty || !mounted) return;
    final error = _nameError(src, name, ifPath: 'Folder names cannot contain path separators.');
    if (error != null) return showError(context, AppException(FailureKind.validation, error));
    await guarded(context, () => src.mkdir(src.pathContext.join(_dir!, name)));
    refresh();
  }

  Future<void> _rename(FileEntry e) async {
    final src = widget.source;
    if (src == null) return;
    final typed = await promptText(
      context,
      title: 'Rename',
      label: 'New name',
      initial: e.name,
      confirmLabel: 'Rename',
    );
    final name = typed?.trim() ?? '';
    if (name.isEmpty || name == e.name || !mounted) return;
    final error = _nameError(
      src,
      name,
      ifPath: 'Names cannot contain path separators; use Move to… to put it in another folder.',
    );
    if (error != null) return showError(context, AppException(FailureKind.validation, error));
    await guarded(context, () => src.rename(e.path, src.pathContext.join(src.pathContext.dirname(e.path), name)));
    refresh();
  }

  Future<void> _move(List<FileEntry> entries) async {
    final src = widget.source;
    if (src == null || _dir == null) return;
    final target = await promptText(
      context,
      title: 'Move ${plural(entries.length, 'item')} to',
      label: 'Destination folder',
      initial: _dir!,
      confirmLabel: 'Move',
    );
    if (target == null || target.trim().isEmpty || !mounted) return;
    for (final e in entries) {
      final ok = await guarded(context, () async {
        await src.rename(e.path, src.pathContext.join(target.trim(), e.name));
        return true;
      });
      if (ok == null) break;
    }
    refresh();
  }

  Future<void> _delete(List<FileEntry> entries) async {
    final src = widget.source;
    if (src == null || entries.isEmpty) return;
    if (_deleting != null) return showInfo(context, 'Wait for the current delete to finish, or stop it.');
    final folders = entries.where((e) => e.isDirectory && !e.isSymlink).length;
    final ok = await confirmDialog(
      context,
      title: 'Delete ${entries.length == 1 ? '"${entries.first.name}"' : plural(entries.length, 'item')}?',
      message:
          '${folders > 0 ? 'Folders are deleted with everything inside them. ' : ''}'
          '${src.isRemote ? 'Files are removed from the server permanently.' : 'Files are deleted permanently (not moved to the trash).'}',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    _stopDeleting = false;
    var done = 0;
    var failed = false;
    try {
      for (final e in entries) {
        if (_stopDeleting) break;
        if (mounted) setState(() => _deleting = (done: done, total: entries.length, name: e.name));
        final deleted = await guarded(context, () async {
          await src.delete(e);
          return true;
        });
        if (deleted == null) {
          failed = true;
          break;
        }
        done++;
      }
    } finally {
      if (mounted) setState(() => _deleting = null);
    }
    // Say what is gone and what is left when a delete of several items
    // stopped part way; the error, if any, is shown already.
    if (mounted && entries.length > 1 && done < entries.length) {
      showInfo(
        context,
        '${failed ? '' : 'Stopped. '}Deleted $done of ${plural(entries.length, 'item')}; '
        'the rest ${entries.length - done == 1 ? 'is' : 'are'} still there.',
      );
    }
    refresh();
  }

  /// The delete under way, how far it has got, and a way to stop it.
  Widget _deleteBar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = _deleting!;
    final many = d.total > 1;
    // A bar that moves on its own only when motion is welcome.
    final still = MediaQuery.disableAnimationsOf(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.xs, Space.xs, Space.xs),
      decoration: BoxDecoration(
        color: cs.card,
        border: Border(top: BorderSide(color: cs.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(value: many || still ? d.done / d.total : null, minHeight: 2),
          const SizedBox(height: Space.xs),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _stopDeleting
                        ? 'Stopping after ${d.name}…'
                        : many
                        ? 'Deleting ${d.done + 1} of ${d.total}: ${d.name}'
                        : 'Deleting ${d.name}…',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _figures,
                  ).xSmall(),
                ),
              ),
              if (many)
                IconAction(
                  icon: LucideIcons.x,
                  tooltip: 'Stop deleting after this item',
                  size: 14,
                  onPressed: _stopDeleting ? null : () => setState(() => _stopDeleting = true),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _copyPath(FileEntry e) => copyText(context, e.path, 'Path copied');

  /// What a screen reader says for a row: its kind, name and, for a file,
  /// its size.
  static String _rowLabel(FileEntry e) {
    final kind = e.isDirectory ? 'Folder' : (e.isSymlink ? 'Link' : 'File');
    final size = !e.isDirectory && e.size != null ? ', ${formatBytes(e.size!)}' : '';
    return '$kind ${e.name}$size';
  }

  /// A selected row: a stronger tint plus a bar in the accent along its
  /// leading edge, so the selection does not rest on colour alone.
  static BoxDecoration _rowDecoration(BuildContext context, {required bool selected, Color? rest}) {
    final cs = Theme.of(context).colorScheme;
    return selected
        ? BoxDecoration(
            color: cs.primary.withValues(alpha: fileRowSelectedTint),
            border: Border(
              left: BorderSide(color: AppTheme.accentText(context), width: _selectedEdge),
            ),
          )
        : BoxDecoration(color: rest);
  }

  Future<void> _chmod(FileEntry e) async {
    final src = widget.source;
    if (src == null) return;
    final value = await promptText(
      context,
      title: 'Permissions for ${e.name}',
      label: 'Octal mode',
      initial: e.mode == null ? '644' : formatOctal(e.mode!),
      help: 'For example 644 (rw-r--r--), 755 (rwxr-xr-x) or 600 (rw-------).',
      confirmLabel: 'Apply',
    );
    if (value == null || !mounted) return;
    final mode = int.tryParse(value.trim(), radix: 8);
    if (mode == null || mode < 0 || mode > 0xFFF) {
      return showError(context, AppException(FailureKind.validation, 'Enter an octal mode such as 644.'));
    }
    await guarded(context, () => src.chmod(e.path, mode));
    refresh();
  }

  /// Shows the cached size of [e] when there is one, labelled as cached;
  /// otherwise measures it. Never runs unless the user asks.
  void _showSize(FileEntry e) {
    final src = widget.source;
    if (src == null || !e.isDirectory) return;
    final cached = ref.read(directorySizeCacheProvider.notifier).lookup(src.cacheId, e.path);
    if (cached != null) {
      _sizeCancel?.cancel();
      setState(() => _size = cached);
      return;
    }
    unawaited(_calculateSize(e.path, e.name));
  }

  Future<void> _calculateSize(String path, String name) async {
    final src = widget.source;
    if (src == null) return;
    _sizeCancel?.cancel();
    final cancel = _sizeCancel = SizeCancellation();
    setState(() {
      _size = DirectorySizeResult(
        path: path,
        name: name,
        status: DirectorySizeStatus.running,
        bytes: 0,
        files: 0,
        directories: 0,
        symlinks: 0,
        unreadable: const [],
        elapsed: Duration.zero,
        startedAt: DateTime.now(),
        currentPath: path,
      );
    });
    final result = await DirectorySizeCalculator(source: src.sizeWalker).run(
      path,
      name: name,
      cancellation: cancel,
      onProgress: (progress) {
        if (mounted && identical(_sizeCancel, cancel)) setState(() => _size = progress);
      },
    );
    if (!identical(_sizeCancel, cancel)) return;
    _sizeCancel = null;
    if (src == widget.source) ref.read(directorySizeCacheProvider.notifier).store(src.cacheId, result);
    if (mounted) setState(() => _size = result);
  }

  void _cancelSize({bool dismiss = false}) {
    _sizeCancel?.cancel();
    if (dismiss) {
      _sizeCancel = null;
      _size = null;
    }
  }

  /// The folder a toolbar size request means: the one selected folder, or
  /// the folder on show.
  FileEntry? get _sizeTarget {
    final sel = selection;
    if (sel.length == 1 && sel.first.isDirectory) return sel.first;
    final dir = _dir;
    final src = widget.source;
    if (dir == null || src == null) return null;
    final name = src.pathContext.basename(dir);
    return FileEntry(name: name.isEmpty ? dir : name, path: dir, isDirectory: true);
  }

  /// [selected] is the selection when the caller has it already: the list
  /// builds a menu for each row it shows, and working the selection out
  /// again for each would cost as much as the whole folder per row.
  List<MenuItem> _menu(FileEntry? e, [List<FileEntry>? selected]) {
    final sel = selected ?? selection;
    final targets = e != null && !_selected.contains(e.path) ? [e] : sel;
    return [
      if (e != null && e.isDirectory) MenuButton(onPressed: (_) => _open(e), child: const Text('Open')),
      if (e != null && e.isDirectory)
        MenuButton(
          leading: const Icon(LucideIcons.sigma, size: 14),
          onPressed: (_) => _showSize(e),
          child: const Text('Calculate folder size'),
        ),
      if (targets.isNotEmpty)
        MenuButton(
          leading: Icon(widget.source?.isRemote == true ? LucideIcons.download : LucideIcons.upload, size: 14),
          onPressed: (_) => widget.onTransfer(targets),
          child: Text(widget.transferLabel ?? 'Transfer'),
        ),
      if (e != null) ...[
        MenuButton(
          leading: const Icon(LucideIcons.pencil, size: 14),
          onPressed: (_) => _rename(e),
          child: const Text('Rename…'),
        ),
        MenuButton(
          leading: const Icon(LucideIcons.folderInput, size: 14),
          onPressed: (_) => _move(targets),
          child: const Text('Move to…'),
        ),
        if (widget.source?.hasPermissions ?? false)
          MenuButton(
            leading: const Icon(LucideIcons.lock, size: 14),
            onPressed: (_) => _chmod(e),
            child: const Text('Permissions…'),
          ),
        if (widget.source?.root != null && !e.isDirectory)
          MenuButton(
            leading: const Icon(LucideIcons.fileDown, size: 14),
            onPressed: (_) => _saveToPhone([e]),
            child: const Text('Save to phone…'),
          ),
        MenuButton(
          leading: const Icon(LucideIcons.clipboard, size: 14),
          onPressed: (_) => _copyPath(e),
          child: const Text('Copy path'),
        ),
        const MenuDivider(),
        MenuButton(
          leading: const Icon(LucideIcons.trash2, size: 14),
          onPressed: (_) => _delete(targets),
          child: const Text('Delete…'),
        ),
        const MenuDivider(),
      ],
      MenuButton(
        leading: const Icon(LucideIcons.folderPlus, size: 14),
        onPressed: (_) => _mkdir(),
        child: const Text('New folder…'),
      ),
      MenuButton(
        leading: const Icon(LucideIcons.refreshCw, size: 14),
        onPressed: (_) => refresh(),
        child: const Text('Refresh'),
      ),
    ];
  }

  Widget _touchRow(BuildContext context, FileEntry e) {
    final cs = Theme.of(context).colorScheme;
    final selected = _selected.contains(e.path);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _touchTap(e),
      onLongPress: () => _toggle(e),
      child: Container(
        padding: EdgeInsets.only(left: selected ? Space.lg - _selectedEdge : Space.lg),
        decoration: _rowDecoration(context, selected: selected),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                container: true,
                button: true,
                selected: selected,
                label: _rowLabel(e),
                onTap: () => _touchTap(e),
                onLongPress: () => _toggle(e),
                excludeSemantics: true,
                child: Row(
                  children: [
                    Icon(
                      selected
                          ? LucideIcons.circleCheck
                          : (e.isDirectory ? LucideIcons.folder : (e.isSymlink ? LucideIcons.link : LucideIcons.file)),
                      size: 20,
                      color: selected ? AppTheme.accentText(context) : _iconColor(cs, e),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, color: e.isHidden ? cs.mutedForeground : null),
                          ),
                          Row(
                            children: [
                              if (e.size != null) Text(formatBytes(e.size!), style: _figures).xSmall().muted(),
                              if (e.size != null && e.modified != null) const SizedBox(width: Space.md),
                              if (e.modified != null)
                                Flexible(
                                  child: Text(
                                    formatDateTime(e.modified!),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _figures,
                                  ).xSmall().muted(),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            MenuIconButton(items: () => _menu(e), tooltip: 'More actions for ${e.name}'),
          ],
        ),
      ),
    );
  }

  Widget _selectionBar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sel = selection;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
      decoration: BoxDecoration(
        color: cs.card,
        border: Border(top: BorderSide(color: cs.border)),
      ),
      child: Row(
        children: [
          IconAction(icon: LucideIcons.x, tooltip: 'Clear selection', onPressed: () => setState(_selected.clear)),
          Expanded(child: Text('${sel.length} selected').small()),
          if (widget.source?.root != null && sel.every((e) => !e.isDirectory))
            IconAction(icon: LucideIcons.fileDown, tooltip: 'Save to phone…', onPressed: () => _saveToPhone(sel)),
          IconAction(icon: LucideIcons.trash2, tooltip: 'Delete…', onPressed: () => _delete(sel)),
          const SizedBox(width: Space.xs),
          PrimaryButton(
            leading: Icon(widget.source?.isRemote == true ? LucideIcons.download : LucideIcons.upload, size: 14),
            onPressed: () {
              widget.onTransfer(sel);
              setState(_selected.clear);
            },
            child: Text(widget.transferLabel ?? 'Transfer'),
          ),
        ],
      ),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // Only while the list itself has focus: in the path field, Backspace,
    // Delete, Enter, the arrows and select-all edit the text.
    if (FocusManager.instance.primaryFocus != _focus) return KeyEventResult.ignored;
    final visible = _visible;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.delete) {
      _delete(selection);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f2 && selection.length == 1) {
      _rename(selection.first);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _up();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter && selection.length == 1) {
      _open(selection.first);
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.arrowUp) && visible.isNotEmpty) {
      final current = _anchor ?? -1;
      final next = (current + (key == LogicalKeyboardKey.arrowDown ? 1 : -1)).clamp(0, visible.length - 1);
      setState(() {
        _selected
          ..clear()
          ..add(visible[next].path);
        _anchor = next;
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyA &&
        (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed)) {
      setState(() => _selected.addAll(visible.map((e) => e.path)));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// A file's size; a folder's only once measured, and then marked as cached.
  Widget _sizeCell(FileEntry e, Map<String, DirectorySizeResult> cache) {
    if (!e.isDirectory) {
      return Text(
        e.size == null ? '' : formatBytes(e.size!),
        textAlign: TextAlign.right,
        maxLines: 1,
        style: _figures,
      ).xSmall().muted();
    }
    final src = widget.source;
    final known = src == null ? null : cache[DirectorySizeCache.key(src.cacheId, e.path)];
    if (known == null) return const SizedBox.shrink();
    final incomplete = known.status == DirectorySizeStatus.incomplete;
    return Tooltip(
      tooltip: (_) => TooltipContainer(
        child: Text(
          'Cached: measured ${formatRelative(known.startedAt)}${incomplete ? ', incomplete' : ''}. '
          'Calculate again for a current figure.',
        ),
      ),
      child: Text(
        '${incomplete ? '≥ ' : ''}${formatBytes(known.bytes)}',
        textAlign: TextAlign.right,
        maxLines: 1,
        style: _figures.copyWith(fontStyle: FontStyle.italic),
      ).xSmall().muted(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final src = widget.source;
    final visible = _visible;
    final selected = [
      for (final e in visible)
        if (_selected.contains(e.path)) e,
    ];
    final remote = src?.isRemote ?? false;

    final touch = Layout.isTouch(context);
    final phone = Layout.isPhone(context);
    // Watched so a measured folder shows its cached size in the list.
    final cache = ref.watch(directorySizeCacheProvider);
    // Heights grow with the text size, so large text is not cut off; at the
    // usual size they stay as designed.
    final scaler = MediaQuery.textScalerOf(context);
    final pathHeight = math.max(touch ? 36.0 : 28.0, scaler.scale(12) * 1.5 + 10);
    final toolbar = Container(
      height: math.max(touch ? 48.0 : 38.0, pathHeight + 10),
      padding: const EdgeInsets.symmetric(horizontal: Space.xs),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cs.border)),
      ),
      child: Row(
        children: [
          if (!phone)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                child: Semantics(
                  header: true,
                  child: Text.rich(
                    TextSpan(
                      text: widget.title,
                      children: [
                        if (src != null && (widget.titleDetail ?? '').isNotEmpty)
                          TextSpan(
                            text: ': ${widget.titleDetail}',
                            style: TextStyle(color: cs.mutedForeground, fontWeight: FontWeight.w400),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ),
              ),
            ),
          IconAction(
            icon: LucideIcons.arrowUp,
            tooltip: 'Parent folder (Backspace)',
            onPressed: src == null ? null : _up,
          ),
          IconAction(icon: LucideIcons.house, tooltip: 'Home folder', onPressed: src == null ? null : _goHome),
          Expanded(
            child: SizedBox(
              height: pathHeight,
              child: Semantics(
                label: 'Folder path',
                child: TextField(
                  controller: _pathField,
                  enabled: src != null && src.root == null,
                  placeholder: const Text('Folder path'),
                  style: const TextStyle(fontFamily: monoFont, fontSize: 12),
                  onSubmitted: (v) => _load(v.trim()),
                ),
              ),
            ),
          ),
          if (src?.root != null)
            IconAction(icon: LucideIcons.filePlus, tooltip: 'Add files from this phone', onPressed: _addFiles),
          if (phone)
            MenuIconButton(
              items: () => [
                if (src != null) ..._menu(null),
                if (src != null && _dir != null)
                  MenuButton(
                    leading: const Icon(LucideIcons.sigma, size: 14),
                    onPressed: (_) {
                      final t = _sizeTarget;
                      if (t != null) _showSize(t);
                    },
                    child: const Text('Calculate folder size'),
                  ),
                MenuButton(
                  leading: Icon(_showHidden ? LucideIcons.eyeOff : LucideIcons.eye, size: 14),
                  onPressed: (_) => setState(() => _showHidden = !_showHidden),
                  child: Text(_showHidden ? 'Hide hidden files' : 'Show hidden files'),
                ),
              ],
            )
          else ...[
            IconAction(icon: LucideIcons.refreshCw, tooltip: 'Refresh', onPressed: src == null ? null : refresh),
            IconAction(icon: LucideIcons.folderPlus, tooltip: 'New folder', onPressed: src == null ? null : _mkdir),
            IconAction(
              icon: LucideIcons.sigma,
              tooltip: 'Calculate size of the selected or current folder',
              onPressed: src == null || _dir == null
                  ? null
                  : () {
                      final t = _sizeTarget;
                      if (t != null) _showSize(t);
                    },
            ),
            IconAction(
              icon: _showHidden ? LucideIcons.eye : LucideIcons.eyeOff,
              tooltip: _showHidden ? 'Hide hidden files' : 'Show hidden files',
              onPressed: () => setState(() => _showHidden = !_showHidden),
            ),
          ],
        ],
      ),
    );

    final header = Container(
      height: math.max(26, scaler.scale(12) * 1.4 + 8),
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      decoration: BoxDecoration(
        color: cs.card,
        border: Border(bottom: BorderSide(color: cs.border)),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontSize: 12, color: cs.mutedForeground),
        child: Row(
          children: [
            const Expanded(child: Text('Name')),
            const SizedBox(width: 80, child: Text('Size', textAlign: TextAlign.right)),
            const SizedBox(width: Space.md),
            const SizedBox(width: 120, child: Text('Modified')),
            const SizedBox(width: 82, child: Text('Permissions', overflow: TextOverflow.ellipsis)),
            if (remote) const SizedBox(width: 90, child: Text('Owner')),
          ],
        ),
      ),
    );

    Widget body;
    if (src == null) {
      body = const EmptyState(
        icon: LucideIcons.cloudOff,
        title: 'Not connected',
        message: 'Choose a server above to browse its files.',
      );
    } else if (_error != null && _entries.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: ErrorPanel(
          message: _error!.message,
          hint: _error!.hint,
          onRetry: () => _dir == null ? _init() : _load(_dir!),
        ),
      );
    } else if (_loading && _entries.isEmpty) {
      body = const LoadingState();
    } else if (visible.isEmpty && _entries.isNotEmpty) {
      // Only hidden files: say so, rather than look empty.
      body = EmptyState(
        icon: LucideIcons.eyeOff,
        title: 'Only hidden files here',
        action: OutlineButton(
          onPressed: () => setState(() => _showHidden = true),
          child: const Text('Show hidden files'),
        ),
      );
    } else if (visible.isEmpty) {
      body = EmptyState(
        icon: LucideIcons.folderOpen,
        title: 'Empty folder',
        message: src.root != null
            ? 'Files you download appear here. Add files from this phone to upload them.'
            : (touch ? null : 'Drag files here, or create a folder.'),
        action: src.root == null ? null : OutlineButton(onPressed: _addFiles, child: const Text('Add files…')),
      );
    } else if (touch) {
      body = ListView.builder(
        itemExtent: math.max(56, scaler.scale(14) * 1.3 + scaler.scale(12) * 1.3 + 12),
        itemCount: visible.length,
        itemBuilder: (context, i) => _touchRow(context, visible[i]),
      );
    } else {
      final focusedRow = _focus.hasPrimaryFocus ? _anchor : null;
      body = ListView.builder(
        itemExtent: math.max(26, scaler.scale(13) + 10),
        itemCount: visible.length,
        itemBuilder: (context, i) {
          final e = visible[i];
          final sel = _selected.contains(e.path);
          final row = Semantics(
            container: true,
            button: true,
            selected: sel,
            label: _rowLabel(e),
            onTap: () => _tap(i, e),
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => _tap(i, e),
              onDoubleTap: () => e.isDirectory ? _open(e) : widget.onTransfer([e]),
              child: Container(
                padding: EdgeInsets.only(left: sel ? Space.md - _selectedEdge : Space.md, right: Space.md),
                decoration: _rowDecoration(
                  context,
                  selected: sel,
                  rest: i.isOdd ? cs.muted.withValues(alpha: 0.18) : null,
                ),
                // The keyboard cursor, while the list has focus.
                foregroundDecoration: focusedRow == i ? BoxDecoration(border: Border.all(color: cs.ring)) : null,
                child: Row(
                  children: [
                    Icon(
                      e.isDirectory ? LucideIcons.folder : (e.isSymlink ? LucideIcons.link : LucideIcons.file),
                      size: 14,
                      color: _iconColor(cs, e),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        e.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: TypeScale.body, color: e.isHidden ? cs.mutedForeground : null),
                      ),
                    ),
                    SizedBox(width: 80, child: _sizeCell(e, cache)),
                    const SizedBox(width: Space.md),
                    SizedBox(
                      width: 120,
                      child: Text(
                        e.modified == null ? '' : formatDateTime(e.modified!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _figures,
                      ).xSmall().muted(),
                    ),
                    SizedBox(
                      width: 82,
                      child: Text(
                        e.mode == null ? '' : '${e.isDirectory ? 'd' : '-'}${formatPermissions(e.mode)}',
                        maxLines: 1,
                        style: TextStyle(fontFamily: monoFont, fontSize: 12, color: cs.mutedForeground),
                      ),
                    ),
                    if (remote)
                      SizedBox(
                        width: 90,
                        child: Text(
                          [e.owner, e.group].whereType<String>().join(':'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: monoFont, fontSize: 12, color: cs.mutedForeground),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
          final dragEntries = sel ? selected : [e];
          return ContextMenu(
            items: _menu(e, selected),
            child: Draggable<FileDragData>(
              data: FileDragData(remote: remote, entries: dragEntries),
              dragAnchorStrategy: pointerDragAnchorStrategy,
              feedback: Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
                decoration: BoxDecoration(
                  color: cs.popover,
                  border: Border.all(color: cs.border),
                  borderRadius: BorderRadius.circular(theme.radiusMd),
                ),
                child: Text(
                  dragEntries.length == 1 ? dragEntries.first.name : plural(dragEntries.length, 'item'),
                  style: TextStyle(fontSize: 12, color: cs.foreground),
                ),
              ),
              child: row,
            ),
          );
        },
      );
    }

    Widget pane = DragTarget<FileDragData>(
      onWillAcceptWithDetails: (d) => src != null && widget.onReceive != null && d.data.remote != remote,
      onAcceptWithDetails: (d) => widget.onReceive!(d.data.entries),
      builder: (context, candidates, _) => Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: candidates.isNotEmpty || _dropHover ? cs.primary : const Color(0x00000000),
            width: 1.5,
          ),
        ),
        child: touch ? body : ContextMenu(items: src == null ? const [] : _menu(null, selected), child: body),
      ),
    );

    if (widget.onOsDrop != null) {
      pane = DropTarget(
        // The plugin finds targets by position, so it reaches this pane
        // through the lock screen.
        enable: src != null && !ref.watch(appLockProvider.select((s) => s.locked)),
        onDragEntered: (_) => setState(() => _dropHover = true),
        onDragExited: (_) => setState(() => _dropHover = false),
        onDragDone: (d) {
          setState(() => _dropHover = false);
          if (_dir != null) widget.onOsDrop!(d.files.map((f) => f.path).toList(), _dir!);
        },
        child: pane,
      );
    }

    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toolbar,
          if (!touch) header,
          if (_loading && _entries.isNotEmpty) const LinearProgressIndicator(minHeight: 1),
          Expanded(child: pane),
          if (touch && _selected.isNotEmpty) _selectionBar(context),
          if (_deleting != null) _deleteBar(context),
          if (_size != null)
            DirectorySizePanel(
              result: _size!,
              onCancel: () => setState(_cancelSize),
              onRecalculate: () => unawaited(_calculateSize(_size!.path, _size!.name)),
              onDismiss: () => setState(() => _cancelSize(dismiss: true)),
            ),
          Container(
            height: math.max(22, scaler.scale(12) * 1.4 + 4),
            padding: const EdgeInsets.symmetric(horizontal: Space.md),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: cs.border)),
            ),
            alignment: Alignment.centerLeft,
            child: src == null
                ? null
                : Row(
                    children: [
                      Text(plural(visible.length, 'item'), style: _figures).xSmall().muted(),
                      if (_selected.isNotEmpty) ...[
                        const SizedBox(width: Space.md),
                        Flexible(
                          child: Text(
                            '${_selected.length} selected, '
                            '${formatBytes(selected.fold<int>(0, (s, e) => s + (e.size ?? 0)))}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _figures,
                          ).xSmall().muted(),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Numbers that keep their width, so sizes and dates line up in a column.
const _figures = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

/// How strongly a selected row is tinted with the accent. Light enough that
/// the row's muted text (date, permissions, owner) keeps 4.5:1 for every
/// accent in both themes; the accent bar marks the selection as well.
const fileRowSelectedTint = 0.12;

/// The width of the accent bar on a selected row.
const _selectedEdge = 2.0;

/// "1 item", "3 items".

/// Folders and files told apart by their icon, in quiet colours: the
/// accent stays for the selection.
Color _iconColor(ColorScheme cs, FileEntry e) =>
    e.isDirectory ? cs.mutedForeground : cs.mutedForeground.withValues(alpha: 0.7);
