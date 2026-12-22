import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
import '../../domain/entities/snippet.dart';
import '../../domain/services/snippet_template.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../../shared/layout.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/responsive.dart';
import '../../shared/widgets/skeleton.dart';
import '../terminal/workspace_controller.dart';
import 'multi_run/multi_run_dialog.dart';
import 'snippet_runner.dart';

class SnippetsPage extends ConsumerStatefulWidget {
  const SnippetsPage({super.key});
  @override
  ConsumerState<SnippetsPage> createState() => _SnippetsPageState();
}

class _SnippetsPageState extends ConsumerState<SnippetsPage> {
  final _search = TextEditingController();
  String? _folder;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final async = ref.watch(snippetsProvider);
    final all = async.value ?? const <CommandSnippet>[];
    ref.watch(workspaceProvider);
    final hasTerminal = ref.read(workspaceProvider.notifier).focusedSession != null;
    final folders = {for (final s in all) s.folder}.toList()..sort();
    final q = _search.text.trim().toLowerCase();
    final list =
        all.where((s) {
          if (_folder != null && s.folder != _folder) return false;
          if (q.isEmpty) return true;
          return s.name.toLowerCase().contains(q) ||
              s.command.toLowerCase().contains(q) ||
              s.description.toLowerCase().contains(q) ||
              s.tags.any((t) => t.toLowerCase().contains(q));
        }).toList()..sort(
          (a, b) => a.folder != b.folder
              ? a.folder.compareTo(b.folder)
              : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );

    final phone = Layout.isPhone(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Snippets',
          subtitle: 'Commands you run often, with {{placeholders}} to fill in. They run in the focused terminal.',
          actions: [
            PrimaryButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.plus, size: 14),
              onPressed: () => _edit(context),
              child: const Text('New snippet'),
            ),
          ],
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!phone)
                SizedBox(
                  width: 200,
                  child: ListView(
                    padding: const EdgeInsets.all(Space.sm),
                    children: [
                      _FolderTile(
                        label: 'All snippets',
                        count: all.length,
                        selected: _folder == null,
                        onTap: () => setState(() => _folder = null),
                      ),
                      for (final f in folders)
                        _FolderTile(
                          label: f.isEmpty ? 'Unfiled' : f,
                          count: all.where((s) => s.folder == f).length,
                          selected: _folder == f,
                          onTap: () => setState(() => _folder = f),
                        ),
                    ],
                  ),
                ),
              if (!phone) Container(width: 1, color: theme.colorScheme.border),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (phone && folders.any((f) => f.isNotEmpty))
                      Padding(
                        padding: const EdgeInsets.only(top: Space.sm),
                        child: ChoiceStrip<String?>(
                          options: [null, ...folders],
                          selected: _folder,
                          label: (f) => f == null ? 'All' : (f.isEmpty ? 'Unfiled' : f),
                          onSelect: (f) => setState(() => _folder = f),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
                      child: TextField(
                        controller: _search,
                        placeholder: const Text('Search snippets'),
                        features: const [InputFeature.leading(Icon(LucideIcons.search, size: 14))],
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (!hasTerminal && all.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
                        child: const Text(
                          'Open a terminal to run or insert a snippet here. You can still copy one, or run it on '
                          'servers.',
                        ).xSmall().muted(),
                      ),
                    Expanded(
                      // Errors first: a failed read must not look like an empty
                      // library that invites the user to start again.
                      child: async.hasError
                          ? Padding(
                              padding: const EdgeInsets.all(Space.lg),
                              child: ErrorPanel(
                                message: 'Could not read your snippets.',
                                hint: AppException.from(async.error!).message,
                                onRetry: () => ref.invalidate(snippetsProvider),
                              ),
                            )
                          : async.isLoading && all.isEmpty
                          ? const SkeletonList()
                          : list.isEmpty
                          ? EmptyState(
                              icon: LucideIcons.code,
                              title: all.isEmpty ? 'No snippets yet' : 'Nothing matches',
                              message: all.isEmpty
                                  ? 'Save a command you run often, such as journalctl -u {{service}} -f, and run it '
                                        'with one click.'
                                  : 'Try another word, or look in all folders.',
                              action: all.isEmpty
                                  ? OutlineButton(onPressed: () => _edit(context), child: const Text('New snippet'))
                                  : null,
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
                              itemCount: list.length,
                              separatorBuilder: (_, _) => const Divider(),
                              itemBuilder: (context, i) => _SnippetRow(
                                snippet: list[i],
                                canRun: hasTerminal,
                                onEdit: () => _edit(context, existing: list[i]),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _edit(BuildContext context, {CommandSnippet? existing}) =>
      showAppDialog<void>(context, (_) => _SnippetDialog(existing: existing, folder: _folder), dismissible: false);
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({required this.label, required this.count, required this.selected, required this.onTap});
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      selected: selected,
      child: Container(
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.muted : null,
          borderRadius: BorderRadius.circular(theme.radiusMd),
        ),
        child: GhostButton(
          size: ButtonSize.small,
          density: ButtonDensity.compact,
          onPressed: onTap,
          child: Row(
            children: [
              Icon(
                selected ? LucideIcons.folderOpen : LucideIcons.folder,
                size: 13,
                color: theme.colorScheme.mutedForeground,
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: TypeScale.body, fontWeight: selected ? FontWeight.w500 : FontWeight.w400),
                ),
              ),
              Text('$count').xSmall().muted(),
            ],
          ),
        ),
      ),
    );
  }
}

class _SnippetRow extends ConsumerWidget {
  const _SnippetRow({required this.snippet, required this.canRun, required this.onEdit});
  final CommandSnippet snippet;
  final bool canRun;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = snippet;
    final risky = SnippetTemplate.destructiveReasons(s.command).isNotEmpty;
    final placeholders = SnippetTemplate.placeholders(s.command);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ActionRow(
            actions: [
              IconAction(
                icon: LucideIcons.copy,
                tooltip: 'Copy command',
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: s.command));
                  if (context.mounted) showSuccess(context, 'Command copied');
                },
              ),
              IconAction(icon: LucideIcons.pencil, tooltip: 'Edit', onPressed: onEdit),
              IconAction(
                icon: LucideIcons.trash2,
                tooltip: 'Delete',
                onPressed: () async {
                  final ok = await confirmDialog(
                    context,
                    title: 'Delete "${s.name}"?',
                    message: 'This snippet is removed.',
                    confirmLabel: 'Delete',
                    destructive: true,
                  );
                  if (ok && context.mounted) {
                    await guarded(context, () => ref.read(snippetRepositoryProvider).delete(s.id));
                  }
                },
              ),
              const SizedBox(width: Space.xs),
              GhostButton(
                size: ButtonSize.small,
                density: ButtonDensity.dense,
                leading: const Icon(LucideIcons.serverCog, size: 12),
                onPressed: () => unawaited(runSnippetOnServers(context, ref, s)),
                child: const Text('Run on…'),
              ),
              const SizedBox(width: Space.xs),
              GhostButton(
                size: ButtonSize.small,
                density: ButtonDensity.dense,
                onPressed: canRun ? () => runSnippetInActiveTerminal(context, ref, s, execute: false) : null,
                child: const Text('Insert'),
              ),
              const SizedBox(width: Space.xs),
              OutlineButton(
                size: ButtonSize.small,
                density: ButtonDensity.dense,
                leading: const Icon(LucideIcons.play, size: 12),
                onPressed: canRun
                    ? () async {
                        await runSnippetInActiveTerminal(context, ref, s);
                        if (context.mounted) context.go('/terminal');
                      }
                    : null,
                child: const Text('Run'),
              ),
            ],
            child: TitleWithPills(
              title: Text(s.name, overflow: TextOverflow.ellipsis).small().medium(),
              pills: [
                if (risky) const Pill(label: 'Destructive', color: StatusColors.error),
                if (placeholders.isNotEmpty)
                  Pill(label: '${placeholders.length} placeholder${placeholders.length == 1 ? '' : 's'}'),
                for (final t in s.tags.take(3)) Pill(label: t),
              ],
            ),
          ),
          if (s.description.isNotEmpty) ...[const SizedBox(height: Space.xxs), Text(s.description).xSmall().muted()],
          const SizedBox(height: Space.xs),
          Container(
            padding: const EdgeInsets.only(left: Space.sm),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: theme.colorScheme.border, width: 2)),
            ),
            child: Text(
              s.command,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: monoFont, fontSize: 12),
            ),
          ),
          if (s.useCount > 0) ...[
            const SizedBox(height: Space.xs),
            Text('Used ${s.useCount} time${s.useCount == 1 ? '' : 's'}').xSmall().muted(),
          ],
        ],
      ),
    );
  }
}

class _SnippetDialog extends ConsumerStatefulWidget {
  const _SnippetDialog({this.existing, this.folder});
  final CommandSnippet? existing;
  final String? folder;
  @override
  ConsumerState<_SnippetDialog> createState() => _SnippetDialogState();
}

class _SnippetDialogState extends ConsumerState<_SnippetDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _command = TextEditingController(text: widget.existing?.command ?? '');
  late final _description = TextEditingController(text: widget.existing?.description ?? '');
  late final _folder = TextEditingController(text: widget.existing?.folder ?? widget.folder ?? '');
  late final _tags = TextEditingController(text: widget.existing?.tags.join(', ') ?? '');
  late bool _confirm = widget.existing?.alwaysConfirm ?? false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _command, _description, _folder, _tags]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    // Control characters would act as keys (Enter, Escape) in a terminal.
    final command = withoutControlCharacters(_command.text).trimRight();
    if (_name.text.trim().isEmpty || command.trim().isEmpty) {
      return setState(() => _error = 'Enter a name and a command.');
    }
    final now = DateTime.now();
    await guarded(context, () async {
      await ref
          .read(snippetRepositoryProvider)
          .upsert(
            CommandSnippet(
              id: widget.existing?.id ?? const Uuid().v4(),
              name: _name.text.trim(),
              command: command,
              description: _description.text.trim(),
              folder: _folder.text.trim(),
              tags: _tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList(),
              alwaysConfirm: _confirm,
              createdAt: widget.existing?.createdAt ?? now,
              updatedAt: now,
              useCount: widget.existing?.useCount ?? 0,
            ),
          );
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final reasons = SnippetTemplate.destructiveReasons(_command.text);
    final placeholders = SnippetTemplate.placeholders(_command.text);
    return AppDialog(
      title: widget.existing == null ? 'New snippet' : 'Edit snippet',
      icon: LucideIcons.code,
      width: 600,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: _save, child: const Text('Save')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldRow(
            children: [
              LabeledField(
                label: 'Name',
                child: TextField(controller: _name, autofocus: true),
              ),
              LabeledField(
                label: 'Folder',
                child: TextField(controller: _folder, placeholder: const Text('e.g. docker')),
              ),
            ],
          ),
          LabeledField(
            label: 'Command',
            help: 'Use {{name}} or {{name:default}} for values to fill in when running.',
            child: TextField(
              controller: _command,
              autocorrect: false,
              enableSuggestions: false,
              maxLines: 6,
              minLines: 3,
              style: const TextStyle(fontFamily: monoFont, fontSize: 12.5),
              placeholder: const Text('docker logs -f --tail {{lines:200}} {{container}}'),
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (placeholders.isNotEmpty || reasons.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final p in placeholders)
                    Pill(label: p.defaultValue.isEmpty ? p.name : '${p.name} = ${p.defaultValue}'),
                  for (final r in reasons) Pill(label: r, color: StatusColors.error),
                ],
              ),
            ),
          LabeledField(
            label: 'Description',
            child: TextField(controller: _description),
          ),
          LabeledField(
            label: 'Tags',
            help: 'Separate tags with commas.',
            child: TextField(controller: _tags),
          ),
          Checkbox(
            state: _confirm ? CheckboxState.checked : CheckboxState.unchecked,
            onChanged: (s) => setState(() => _confirm = s == CheckboxState.checked),
            trailing: Flexible(child: const Text('Always ask for confirmation before running').small()),
          ),
          if (reasons.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            const Text('Commands detected as destructive always ask for confirmation.').xSmall().muted(),
          ],
          if (_error != null) ...[const SizedBox(height: Space.md), ErrorPanel(message: _error!)],
        ],
      ),
    );
  }
}
