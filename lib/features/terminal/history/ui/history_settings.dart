import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../../app/providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/platform/platform_info.dart';
import '../../../../domain/entities/entities.dart';
import '../../../../shared/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/app_select.dart';
import '../../../../shared/widgets/common.dart';
import '../../../../shared/widgets/responsive.dart';
import '../../../settings/confirm_owner.dart';
import '../history_providers.dart';

/// How many commands are remembered, per server and in all. Refreshed
/// whenever the history changes.
final commandHistoryCountsProvider = StreamProvider<Map<String?, int>>((ref) async* {
  final repo = ref.watch(commandHistoryProvider);
  // Every connection with commands, also one that no longer remembers: it
  // stays listed so its history can be cleared on its own.
  Future<Map<String?, int>> read() async => {null: await repo.count(), ...await repo.countsByConnection()};

  yield await read();
  await for (final _ in repo.changes) {
    yield await read();
  }
});

/// What "Clear all" says it does, so the wording is tested.
const clearAllHistoryMessage =
    'Every remembered command on every server is deleted from the app database, and the key that encrypted '
    'them is deleted from the system credential store. Deleted rows are overwritten in the database file; '
    'copies outside the app (system backups, file system snapshots, the history file the shell keeps on '
    'each server) are not touched, but without the key nothing the app wrote can be decrypted. '
    'This cannot be undone.';

/// Turns command history on everywhere after saying what that means, or
/// off at once. Turning it off keeps what was remembered until cleared.
Future<void> setHistoryEnabled(BuildContext context, WidgetRef ref, {required bool on}) async {
  if (on) {
    final ok = await confirmDialog(
      context,
      title: 'Turn on command history?',
      message:
          'Then, on each server where you choose "Remember commands on this server", the commands you run at '
          'the shell prompt are kept on this device, encrypted with a key held in '
          '${PlatformInfo.credentialStoreName}, for history search and suggestions.\n\n'
          'Never kept: lines typed at password prompts, lines that start with a space, lines that look like '
          'they hold a password or token, lines that match your ignore patterns, and anything typed in a '
          'full-screen program. Nothing is sent anywhere and history is never put in backups or exports.',
      confirmLabel: 'Turn on',
    );
    if (!ok) return;
  }
  await ref.read(settingsProvider.notifier).update((s) => s.copyWith(commandHistoryEnabled: on));
}

/// Clears every server's history and the key, after the owner check.
Future<bool> clearAllHistory(BuildContext context, WidgetRef ref) async {
  final ok = await confirmDialog(
    context,
    title: 'Clear all command history?',
    message: clearAllHistoryMessage,
    confirmLabel: 'Clear all',
    destructive: true,
  );
  if (!ok || !context.mounted) return false;
  if (!await confirmOwner(context, ref, reason: 'Clear all command history')) return false;
  if (!context.mounted) return false;
  final n = await guarded(context, () => ref.read(commandHistoryProvider).clearAll());
  if (n == null) return false;
  if (context.mounted) showSuccess(context, n == 1 ? '1 command cleared' : '$n commands cleared');
  return true;
}

/// Clears one server's history after confirmation.
Future<bool> clearServerHistory(BuildContext context, WidgetRef ref, String connectionId, String label) async {
  final ok = await confirmDialog(
    context,
    title: "Clear $label's command history?",
    message:
        'Every command remembered for $label is deleted from the app database and overwritten in the file. '
        'Other servers keep theirs. This cannot be undone.',
    confirmLabel: 'Clear',
    destructive: true,
  );
  if (!ok || !context.mounted) return false;
  final n = await guarded(context, () => ref.read(commandHistoryProvider).clearConnection(connectionId));
  return n != null;
}

/// Stops remembering commands on [connectionId]. When it already holds
/// some, asks whether to delete them too; kept ones stay listed in
/// Settings → Terminal, where they can be cleared later.
Future<void> stopRemembering(BuildContext context, WidgetRef ref, String connectionId, String label, int count) async {
  if (count == 0) return setServerHistory(ref, connectionId, on: false);
  final choice = await showAppDialog<bool>(
    context,
    (ctx) => AppDialog(
      title: 'Stop remembering commands on $label?',
      icon: LucideIcons.history,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
        OutlineButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep them')),
        DestructiveButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Delete them')),
      ],
      child: Text(
        'New commands will not be remembered. $count command${count == 1 ? ' is' : 's are'} already remembered '
        'for $label: delete ${count == 1 ? 'it' : 'them'} now, or keep ${count == 1 ? 'it' : 'them'} to search '
        'until the day limit removes ${count == 1 ? 'it' : 'them'}. Kept commands stay listed here.',
      ).small(),
    ),
  );
  if (choice == null || !context.mounted) return;
  await setServerHistory(ref, connectionId, on: false);
  if (choice && context.mounted) {
    await guarded(context, () => ref.read(commandHistoryProvider).clearConnection(connectionId));
  }
}

/// Settings → Terminal: command history and suggestions.
class TerminalProductivitySettings extends ConsumerStatefulWidget {
  const TerminalProductivitySettings({super.key});

  @override
  ConsumerState<TerminalProductivitySettings> createState() => _TerminalProductivitySettingsState();
}

class _TerminalProductivitySettingsState extends ConsumerState<TerminalProductivitySettings> {
  final _pattern = TextEditingController();

  @override
  void dispose() {
    _pattern.dispose();
    super.dispose();
  }

  Future<void> _addPattern() async {
    final p = _pattern.text.trim();
    if (p.isEmpty) return;
    final s = ref.read(settingsProvider);
    if (s.commandHistoryIgnorePatterns.length >= AppSettings.maxIgnorePatterns) {
      showInfo(context, 'At most ${AppSettings.maxIgnorePatterns} ignore patterns.');
      return;
    }
    if (!s.commandHistoryIgnorePatterns.contains(p)) {
      await ref
          .read(settingsProvider.notifier)
          .update((x) => x.copyWith(commandHistoryIgnorePatterns: [...x.commandHistoryIgnorePatterns, p]));
    }
    _pattern.clear();
  }

  Future<void> _removePattern(String p) => ref
      .read(settingsProvider.notifier)
      .update((x) => x.copyWith(commandHistoryIgnorePatterns: [...x.commandHistoryIgnorePatterns]..remove(p)));

  Future<void> _retention({int? perServer, int? days}) async {
    await ref
        .read(settingsProvider.notifier)
        .update((x) => x.copyWith(commandHistoryMaxPerServer: perServer, commandHistoryMaxDays: days));
    // The new limits apply to what is stored now, not only to new commands.
    final ids = [for (final c in await ref.read(connectionRepositoryProvider).getAll()) c.id];
    await ref.read(commandHistoryProvider).prune(connectionIds: ids);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final store = ref.watch(secretStoreStatusProvider);
    final counts = ref.watch(commandHistoryCountsProvider).value ?? const <String?, int>{};
    final connections = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final byId = {for (final c in connections) c.id: c};
    // Servers that remember commands, and those that stopped but still
    // hold some: those stay reachable one server at a time.
    final serverIds = {
      ...s.commandHistoryServers,
      for (final e in counts.entries)
        if (e.key != null && e.value > 0) e.key!,
    };
    final servers = [for (final id in serverIds) ?byId[id]]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final update = ref.read(settingsProvider.notifier).update;
    final total = counts[null] ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'Command history',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingRow(
                title: 'Remember typed commands',
                description: store.isAvailable
                    ? 'Off by default. When on, only servers where you choose "Remember commands on this '
                          'server" (in the terminal\'s history menu) keep a history, encrypted on this device.'
                    : 'Needs ${PlatformInfo.credentialStoreName} to keep the encryption key, and it is not '
                          'available${store.detail == null ? '' : ': ${store.detail}'}.',
                control: Switch(
                  value: s.commandHistoryEnabled && store.isAvailable,
                  onChanged: store.isAvailable ? (v) => unawaited(setHistoryEnabled(context, ref, on: v)) : null,
                ),
              ),
              SettingRow(
                title: 'Commands kept per server',
                description:
                    'The least recently used go first '
                    '(${AppSettings.commandHistoryMinPerServer}–${AppSettings.commandHistoryMaxPerServerLimit}).',
                control: _NumberField(
                  key: const ValueKey('history-per-server'),
                  value: s.commandHistoryMaxPerServer,
                  min: AppSettings.commandHistoryMinPerServer,
                  max: AppSettings.commandHistoryMaxPerServerLimit,
                  onChanged: (v) => unawaited(_retention(perServer: v)),
                ),
              ),
              SettingRow(
                title: 'Forget commands after (days)',
                description: 'A command not used for this long is deleted.',
                control: _NumberField(
                  key: const ValueKey('history-days'),
                  value: s.commandHistoryMaxDays,
                  min: 1,
                  max: 3650,
                  onChanged: (v) => unawaited(_retention(days: v)),
                ),
              ),
              const SizedBox(height: Space.sm),
              const Text('Never remember').small().medium(),
              const Text(
                'Commands matching a pattern are not kept. * matches anything and ? one character; a word '
                'without wildcards also matches the command with any arguments (mysql ignores mysql -u root). '
                'Lines that start with a space, and lines that look like they hold a password, token or key, '
                'are never kept anyway.',
              ).xSmall().muted(),
              const SizedBox(height: Space.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('history-pattern'),
                      controller: _pattern,
                      placeholder: const Text('e.g. mysql or vault * read*'),
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (_) => unawaited(_addPattern()),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  OutlineButton(onPressed: () => unawaited(_addPattern()), child: const Text('Add')),
                ],
              ),
              if (s.commandHistoryIgnorePatterns.isNotEmpty) ...[
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final p in s.commandHistoryIgnorePatterns)
                      Container(
                        padding: const EdgeInsets.only(left: Space.sm),
                        decoration: BoxDecoration(
                          border: Border.all(color: Theme.of(context).colorScheme.border),
                          borderRadius: BorderRadius.circular(Theme.of(context).radiusMd),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              p,
                              style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 12),
                            ),
                            IconAction(
                              icon: LucideIcons.x,
                              size: 12,
                              tooltip: 'Remove $p',
                              onPressed: () => unawaited(_removePattern(p)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: Space.md),
              const Text('Servers that remember commands').small().medium(),
              if (servers.isEmpty)
                const Text(
                  'None yet. Open a terminal on a saved server and choose "Remember commands on this server" '
                  'in its history menu.',
                ).xSmall().muted()
              else
                for (final c in servers)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: ActionRow(
                      actions: [
                        GhostButton(
                          size: ButtonSize.small,
                          onPressed: (counts[c.id] ?? 0) == 0
                              ? null
                              : () => unawaited(clearServerHistory(context, ref, c.id, c.name)),
                          child: const Text('Clear'),
                        ),
                        if (s.commandHistoryServers.contains(c.id)) ...[
                          const SizedBox(width: Space.xs),
                          OutlineButton(
                            size: ButtonSize.small,
                            onPressed: () => unawaited(stopRemembering(context, ref, c.id, c.name, counts[c.id] ?? 0)),
                            child: const Text('Stop remembering'),
                          ),
                        ],
                      ],
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.name).small().medium(),
                          Text(
                            s.commandHistoryServers.contains(c.id)
                                ? '${counts[c.id] ?? 0} remembered'
                                : '${counts[c.id] ?? 0} remembered earlier · no longer remembering',
                          ).xSmall().muted(),
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      total == 0
                          ? 'Nothing is remembered.'
                          : '$total command${total == 1 ? '' : 's'} remembered. Deleted history is overwritten in '
                                'the database file (SQLite secure delete); it is never in backups.',
                    ).xSmall().muted(),
                  ),
                  const SizedBox(width: Space.sm),
                  DestructiveButton(
                    onPressed: () => unawaited(clearAllHistory(context, ref)),
                    child: const Text('Clear all history…'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'Suggestions',
          child: SettingRow(
            title: 'Command suggestions',
            description:
                'From this server\'s history (when it remembers commands) and your snippets. A suggestion is only '
                'typed when you choose it, and never run: you press Enter. Not shown in full-screen programs or at '
                'password prompts.',
            control: SizedBox(
              width: 220,
              child: AppSelect<AutocompleteMode>(
                value: s.autocompleteMode,
                options: AutocompleteMode.values,
                label: (m) => m.label,
                onChanged: (m) => update((x) => x.copyWith(autocompleteMode: m)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A whole number that commits on submit or when the field loses focus.
class _NumberField extends StatefulWidget {
  const _NumberField({super.key, required this.value, required this.min, required this.max, required this.onChanged});
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final _c = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_NumberField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && old.value != widget.value) _c.text = '${widget.value}';
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final v = int.tryParse(_c.text.trim());
    final clamped = (v ?? widget.value).clamp(widget.min, widget.max);
    _c.text = '$clamped';
    if (clamped != widget.value) widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 100,
    child: TextField(controller: _c, focusNode: _focus, onSubmitted: (_) => _commit(), textAlign: TextAlign.right),
  );
}
