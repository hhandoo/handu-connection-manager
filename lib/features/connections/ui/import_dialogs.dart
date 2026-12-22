import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/configuration/app_identity.dart';
import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/security/private_files.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/services/ssh_config_parser.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../settings/backup_service.dart';
import '../../settings/confirm_owner.dart';
import '../ssh_config_exporter.dart';
import '../ssh_config_importer.dart';

// ------------------------------------------------------------ ssh_config

Future<void> showSshConfigImport(
  BuildContext context,
  WidgetRef ref, {
  bool choose = false,
  VoidCallback? onLoaded,
}) async {
  final importer = ref.read(sshConfigImporterProvider);
  var file = p.join(PlatformInfo.defaultSshDirectory, 'config');
  final SshConfigParseResult parsed;
  try {
    if (choose || !File(file).existsSync()) {
      final result = await withPickedFile(
        title: 'Select an OpenSSH config file',
        initialDirectory: PlatformInfo.defaultSshDirectory,
        read: (path) => importer.parseFile(file = path),
      );
      if (result == null) return;
      parsed = result;
    } else {
      parsed = importer.parseFile(file);
    }
  } on Object catch (e) {
    if (context.mounted) showError(context, e, title: 'Could not read $file');
    return;
  }
  final candidates = await importer.candidates(parsed);
  if (!context.mounted) return;
  onLoaded?.call();
  await showAppDialog<void>(
    context,
    (_) => SshConfigImportDialog(
      path: PlatformInfo.isAndroid ? p.basename(file) : file,
      parsed: parsed,
      candidates: candidates,
    ),
    dismissible: false,
  );
}

class SshConfigImportDialog extends ConsumerStatefulWidget {
  const SshConfigImportDialog({super.key, required this.path, required this.parsed, required this.candidates});
  final String path;
  final SshConfigParseResult parsed;
  final List<ImportCandidate> candidates;

  @override
  ConsumerState<SshConfigImportDialog> createState() => _SshConfigImportDialogState();
}

class _SshConfigImportDialogState extends ConsumerState<SshConfigImportDialog> {
  bool _identityFiles = true;
  String? _groupId;
  bool _busy = false;
  SshConfigImportResult? _result;

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(sshConfigImporterProvider)
          .import(
            widget.candidates,
            settings: ref.read(settingsProvider),
            importIdentityFiles: _identityFiles,
            groupId: _groupId,
          );
      setState(() => _result = r);
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Import failed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose() async {
    // The new dialog replaces this one, but only once a file was read.
    final navigator = Navigator.of(context);
    await showSshConfigImport(navigator.context, ref, choose: true, onLoaded: navigator.pop);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = ref.watch(groupsProvider).value ?? const <ConnectionGroup>[];
    final tree = GroupTree(groups);
    final r = _result;
    if (r != null) {
      return AppDialog(
        title: 'Import complete',
        icon: LucideIcons.circleCheck,
        width: 620,
        actions: [PrimaryButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${r.created} connections, ${r.keysImported} keys and ${r.forwardsCreated} forwarding rules created.')
                .small(),
            if (r.warnings.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              const Text('These settings were not applied. Check them in each connection:').small().medium(),
              const SizedBox(height: Space.xs),
              for (final w in r.warnings)
                Padding(padding: const EdgeInsets.only(bottom: 2), child: Text('• $w').xSmall().muted()),
            ],
          ],
        ),
      );
    }
    final selected = widget.candidates.where((c) => c.selected).length;
    return AppDialog(
      title: 'Import from OpenSSH config',
      subtitle: widget.path,
      icon: LucideIcons.fileCode,
      width: 760,
      actions: [
        GhostButton(onPressed: _choose, child: const Text('Choose another file…')),
        const Spacer(),
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _busy || selected == 0 ? null : _import,
          child: Text('Import ${plural(selected, 'host')}'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.parsed.warnings.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: NoticePanel(
                tone: NoticeTone.warning,
                message: 'Notes on the file',
                hint: [
                  for (final w in widget.parsed.warnings.take(12)) '• $w',
                  if (widget.parsed.warnings.length > 12) '…and ${widget.parsed.warnings.length - 12} more',
                ].join('\n'),
              ),
            ),
          if (widget.candidates.isEmpty)
            const Text(
              'No host to import. Only named Host entries are imported; patterns such as "Host *" apply as '
              'defaults to the others.',
            ).small()
          else
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.border),
                borderRadius: BorderRadius.circular(theme.radiusMd),
              ),
              child: Column(
                children: [
                  for (final c in widget.candidates)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ToggleSemantics(
                            label: 'Import ${c.host.alias}',
                            child: Checkbox(
                              state: c.selected ? CheckboxState.checked : CheckboxState.unchecked,
                              onChanged: (s) => setState(() => c.selected = s == CheckboxState.checked),
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                TitleWithPills(
                                  title: Text(c.host.alias, overflow: TextOverflow.ellipsis).small().medium(),
                                  pills: [
                                    if (c.duplicateOf != null)
                                      Pill(label: 'Matches "${c.duplicateOf}"', color: StatusColors.warning),
                                  ],
                                ),
                                const SizedBox(height: Space.xxs),
                                Text(
                                  '${c.host.user ?? '(default user)'}@${c.host.effectiveHost}${c.host.port != null && c.host.port != 22 ? ':${c.host.port}' : ''}',
                                  style: TextStyle(
                                    fontFamily: monoFont,
                                    fontSize: 12,
                                    color: theme.colorScheme.mutedForeground,
                                  ),
                                ),
                                if (c.host.proxyJump != null ||
                                    c.host.identityFiles.isNotEmpty ||
                                    c.host.forwards.isNotEmpty)
                                  Wrap(
                                    spacing: Space.md,
                                    children: [
                                      if (c.host.proxyJump != null)
                                        _Fact(label: 'Through', value: c.host.proxyJump!, mono: true),
                                      if (c.host.identityFiles.isNotEmpty)
                                        _Fact(label: 'Key', value: p.basename(c.host.identityFiles.first), mono: true),
                                      if (c.host.forwards.isNotEmpty)
                                        _Fact(label: 'Forwarding', value: plural(c.host.forwards.length, 'rule')),
                                    ],
                                  ),
                                for (final w in c.host.warnings)
                                  Padding(
                                    padding: const EdgeInsets.only(top: Space.xxs),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Icon(
                                            LucideIcons.triangleAlert,
                                            size: 12,
                                            color: StatusColors.text(StatusColors.warning, theme.brightness),
                                          ),
                                        ),
                                        const SizedBox(width: Space.xs),
                                        Expanded(
                                          child: Text(
                                            w,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: StatusColors.text(StatusColors.warning, theme.brightness),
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
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: Space.md),
          FieldRow(
            children: [
              LabeledField(
                label: 'Group',
                child: AppSelect<String?>(
                  value: _groupId,
                  options: [null, ...groups.map((g) => g.id)],
                  label: (id) => id == null ? 'No group' : tree.path(id),
                  onChanged: (v) => setState(() => _groupId = v),
                ),
              ),
              const SizedBox.shrink(),
            ],
          ),
          ToggleSemantics(
            child: Checkbox(
              state: _identityFiles ? CheckboxState.checked : CheckboxState.unchecked,
              onChanged: (s) => setState(() => _identityFiles = s == CheckboxState.checked),
              trailing: Flexible(
                child: Text('Import IdentityFile keys into ${PlatformInfo.credentialStoreName}').small(),
              ),
            ),
          ),
          const SizedBox(height: Space.xs),
          const Text(
            'Encrypted identity files are imported without their passphrase; you will be asked for it on first use.',
          ).xSmall().muted(),
        ],
      ),
    );
  }
}

// ------------------------------------------------------- JSON export / import

Future<void> showExportDialog(BuildContext context, WidgetRef ref) =>
    showAppDialog<void>(context, (_) => const _ExportDialog(), dismissible: false);

enum _ExportFormat { json, sshConfig }

class _ExportDialog extends ConsumerStatefulWidget {
  const _ExportDialog();
  @override
  ConsumerState<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends ConsumerState<_ExportDialog> {
  _ExportFormat _format = _ExportFormat.json;
  late bool _encrypt = ref.read(settingsProvider).encryptBackupsByDefault;
  bool _secrets = false;
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pass.clear();
    _pass.dispose();
    _confirm.clear();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    setState(() => _error = null);
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    try {
      String content;
      String fileName;
      var proxied = const <String>[];
      if (_format == _ExportFormat.sshConfig) {
        // Flattened: each host with the values it is used with, its group's
        // included, as ssh_config has no groups.
        final profiles = resolveConnections(
          await ref.read(connectionRepositoryProvider).getAll(),
          groups: await ref.read(groupRepositoryProvider).getAll(),
          defaults: await ref.read(groupSettingsRepositoryProvider).getAll(),
          settings: ref.read(settingsProvider),
        );
        final keys = await ref.read(sshKeyRepositoryProvider).getAll();
        final proxies = await ref.read(networkProxyRepositoryProvider).getAll();
        content = SshConfigExporter.export(profiles, keys, proxies: proxies);
        proxied = SshConfigExporter.proxiedNames(profiles);
        fileName = 'ssh_config-$stamp';
      } else {
        if (_encrypt || _secrets) {
          // A file with every password and key in it must resist guessing.
          final min = _secrets ? BackupService.minSecretsPassphraseLength : 8;
          if (_pass.text.length < min) return setState(() => _error = 'Use a passphrase of at least $min characters.');
          if (_pass.text != _confirm.text) return setState(() => _error = 'Passphrases do not match.');
        }
        if (_secrets &&
            !await confirmOwner(
              context,
              ref,
              reason: 'Exporting saved passwords and keys needs your app passphrase.',
            )) {
          return;
        }
        if (!mounted) return;
        setState(() => _busy = true);
        content = await ref
            .read(backupServiceProvider)
            .export(ExportOptions(includeSecrets: _secrets, passphrase: _encrypt || _secrets ? _pass.text : null));
        fileName = 'handu-link-$stamp${_encrypt || _secrets ? '.encrypted' : ''}.json';
      }
      final saved = await saveTextAs(fileName: fileName, content: content, title: 'Save export');
      if (saved == null) return;
      if (p.isAbsolute(saved)) await PrivateFiles.restrict([saved]);
      if (!mounted) return;
      Navigator.of(context).pop();
      if (proxied.isEmpty) {
        showSuccess(context, 'Exported to $saved');
      } else {
        final shown = proxied.length <= 5
            ? proxied.join(', ')
            : '${proxied.take(5).join(', ')} and ${proxied.length - 5} more';
        showInfo(
          context,
          'Exported to $saved. Proxies are not exported: ${proxied.length == 1 ? 'this host refuses' : 'these hosts refuse'} '
          'to connect until you set up the proxy in the file yourself: $shown.',
        );
      }
    } on Object catch (e) {
      setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final needsPass = _format == _ExportFormat.json && (_encrypt || _secrets);
    return AppDialog(
      title: 'Export connections',
      icon: LucideIcons.upload,
      width: 520,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: _busy ? null : _export, child: Text(_busy ? 'Encrypting…' : 'Export…')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: 'Format',
            child: AppSelect<_ExportFormat>(
              value: _format,
              options: _ExportFormat.values,
              label: (f) => f == _ExportFormat.json
                  ? '${AppIdentity.name} JSON, for importing again'
                  : 'OpenSSH config, hosts only',
              onChanged: (v) => setState(() => _format = v ?? _ExportFormat.json),
            ),
          ),
          if (_format == _ExportFormat.sshConfig)
            const Text(
              'Writes Host blocks for every connection. Keys stored in the credential store are not written to disk; '
              'IdentityFile lines are left as comments for you to point at your own key files. '
              'Proxies are not exported: a host that uses one gets a line that stops ssh from connecting directly.',
            ).xSmall().muted()
          else ...[
            const Text(
              'Includes connections, groups, snippets, port-forwarding rules, known hosts, terminal profiles, and the names '
              'of saved passwords and keys.',
            ).xSmall().muted(),
            if (!_secrets) ...[
              const SizedBox(height: Space.xs),
              const Text(
                'A plain export contains no saved passwords, keys or secret variables, but text you typed '
                '(snippets, startup commands, other variable values) is exported as written.',
              ).xSmall().muted(),
            ],
            const SizedBox(height: Space.md),
            ToggleSemantics(
              child: Checkbox(
                state: _encrypt || _secrets ? CheckboxState.checked : CheckboxState.unchecked,
                onChanged: _secrets ? null : (s) => setState(() => _encrypt = s == CheckboxState.checked),
                trailing: Flexible(child: const Text('Encrypt with a passphrase (AES-256-GCM, Argon2id)').small()),
              ),
            ),
            const SizedBox(height: Space.sm),
            ToggleSemantics(
              child: Checkbox(
                state: _secrets ? CheckboxState.checked : CheckboxState.unchecked,
                onChanged: (s) => setState(() => _secrets = s == CheckboxState.checked),
                trailing: Flexible(child: const Text('Include saved passwords and private keys').small()),
              ),
            ),
            if (_secrets)
              const Padding(
                padding: EdgeInsets.only(top: Space.xs, left: 28),
                child: Text('Anyone with the file and the passphrase can use these credentials. Keep both safe.'),
              ),
            if (needsPass) ...[
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: LabeledField(
                      label: 'Passphrase',
                      child: TextField(
                        controller: _pass,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        features: const [InputFeature.passwordToggle()],
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: LabeledField(
                      label: 'Confirm',
                      child: TextField(
                        controller: _confirm,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                '${_secrets ? 'Use at least ${BackupService.minSecretsPassphraseLength} characters. ' : ''}'
                'The passphrase cannot be recovered. Without it the export cannot be opened.',
              ).xSmall().muted(),
            ],
          ],
          if (_error != null) ...[const SizedBox(height: Space.md), ErrorPanel(message: _error!)],
        ],
      ),
    );
  }
}

Future<void> importJsonExport(BuildContext context, WidgetRef ref) async {
  String? name;
  final content = await guarded(
    context,
    () => withPickedFile(
      title: 'Select a ${AppIdentity.name} export',
      extensions: const ['json'],
      read: (path) async {
        final f = File(path);
        if (await f.length() > 50 * 1024 * 1024) {
          throw AppException(FailureKind.validation, 'The file is too large to be an export.');
        }
        name = p.basename(path);
        return f.readAsString();
      },
    ),
  );
  if (content == null || !context.mounted) return;
  String? passphrase;
  if (BackupService.isEncrypted(content)) {
    if (!context.mounted) return;
    passphrase = await promptText(
      context,
      title: 'Open an encrypted export',
      label: 'Passphrase',
      obscure: true,
      confirmLabel: 'Decrypt',
    );
    if (passphrase == null) return;
  }
  if (!context.mounted) return;
  // Nothing is written until the user has seen what the file holds.
  final preview = await guarded(
    context,
    () => ref.read(backupServiceProvider).preview(content, passphrase: passphrase),
    errorTitle: 'Import failed',
  );
  if (preview == null || !context.mounted) return;
  await showAppDialog<void>(context, (_) => JsonImportDialog(preview: preview, fileName: name), dismissible: false);
}

/// Shows what an export holds and imports it once the user agrees: records
/// already saved here are kept unless the user chooses to replace them, and
/// known hosts only come in when asked for.
class JsonImportDialog extends ConsumerStatefulWidget {
  const JsonImportDialog({super.key, required this.preview, this.fileName});
  final ImportPreview preview;
  final String? fileName;

  @override
  ConsumerState<JsonImportDialog> createState() => _JsonImportDialogState();
}

class _JsonImportDialogState extends ConsumerState<JsonImportDialog> {
  bool _replace = false;
  bool _knownHosts = false;
  bool _startupCommands = false;
  bool _busy = false;
  ImportSummary? _result;

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(backupServiceProvider)
          .apply(
            widget.preview,
            replaceExisting: _replace,
            importKnownHosts: _knownHosts,
            keepStartupCommands: _startupCommands,
          );
      if (mounted) setState(() => _result = r);
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Import failed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    if (r != null) {
      return AppDialog(
        title: 'Import complete',
        icon: LucideIcons.circleCheck,
        width: 560,
        actions: [PrimaryButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Imported $r.').small(),
            if (r.kept > 0) Text('Kept ${r.kept} you already had.').small(),
            if (r.replaced > 0) Text('Replaced ${r.replaced}.').small(),
            if (r.warnings.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              for (final w in r.warnings.take(30)) Text('• $w').xSmall().muted(),
              if (r.warnings.length > 30) Text('…and ${r.warnings.length - 30} more').xSmall().muted(),
            ],
          ],
        ),
      );
    }
    final preview = widget.preview;
    final existing = preview.existingTotal;
    final hosts = preview.knownHosts;
    final pins = preview.pinnedCertificates;
    final commands = preview.startupCommands;
    return AppDialog(
      title: 'Import from an export',
      subtitle: widget.fileName,
      icon: LucideIcons.download,
      width: 560,
      actions: [
        OutlineButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
        if (_replace && existing > 0)
          DestructiveButton(onPressed: _busy ? null : _import, child: Text('Replace $existing and import'))
        else
          PrimaryButton(onPressed: _busy || preview.isEmpty ? null : _import, child: const Text('Import')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (preview.isEmpty)
            const Text('This file holds nothing to import.').small()
          else ...[
            const Text('This file holds:').small().medium(),
            const SizedBox(height: Space.xs),
            for (final kind in ImportKind.values)
              if (preview.counts[kind]! > 0)
                Text(
                  '• ${preview.counts[kind]} ${kind.label}'
                  '${preview.existing[kind]! > 0 ? ' (${preview.existing[kind]} already here)' : ''}',
                ).small(),
            if (hosts > 0) Text('• $hosts known hosts').small(),
          ],
          if (existing > 0) ...[
            const SizedBox(height: Space.md),
            LabeledField(
              label: '$existing already here',
              child: AppSelect<bool>(
                value: _replace,
                options: const [false, true],
                label: (v) => v ? 'Replace them with the file\'s' : 'Keep mine',
                onChanged: (v) => setState(() => _replace = v ?? false),
              ),
            ),
            const SizedBox(height: Space.xs),
            Text(
              _replace
                  ? 'Your $existing records with the same ids are overwritten.'
                  : 'Records with the same ids are skipped; yours stay as they are.',
            ).xSmall().muted(),
          ],
          if (hosts > 0 || pins > 0) ...[
            const SizedBox(height: Space.md),
            ToggleSemantics(
              child: Checkbox(
                state: _knownHosts ? CheckboxState.checked : CheckboxState.unchecked,
                onChanged: (s) => setState(() => _knownHosts = s == CheckboxState.checked),
                trailing: Flexible(
                  child: Text(
                    'Trust the ${[if (hosts > 0) '$hosts host keys', if (pins > 0) '$pins endpoint certificates'].join(' and ')} in the file',
                  ).small(),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: Space.xs, left: 28),
              child: Text(
                [
                  'Only if the file is yours. Keys you already have are never changed.',
                  if (preview.unsafeKnownHosts > 0)
                    '${preview.unsafeKnownHosts} with wildcards, lists or "!" will be skipped.',
                ].join(' '),
              ).xSmall().muted(),
            ),
          ],
          if (commands.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Text(
              '${commands.length} new ${commands.length == 1 ? 'connection runs a command' : 'connections run commands'} '
              'as soon as a terminal to ${commands.length == 1 ? 'it' : 'them'} opens:',
            ).small(),
            const SizedBox(height: Space.xs),
            for (final c in commands.take(20))
              Padding(
                padding: const EdgeInsets.only(left: Space.sm, bottom: Space.xs),
                child: Text('${c.name}: ${c.command}', style: const TextStyle(fontFamily: monoFont, fontSize: 12)),
              ),
            if (commands.length > 20) Text('…and ${commands.length - 20} more').xSmall().muted(),
            ToggleSemantics(
              child: Checkbox(
                state: _startupCommands ? CheckboxState.checked : CheckboxState.unchecked,
                onChanged: (s) => setState(() => _startupCommands = s == CheckboxState.checked),
                trailing: Flexible(child: const Text('Keep startup commands from this file').small()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: Space.xs, left: 28),
              child: const Text('Only if you trust the file. Otherwise these connections come in without them.')
                  .xSmall()
                  .muted(),
            ),
          ],
          if (preview.counts[ImportKind.forwards]! > 0) ...[
            const SizedBox(height: Space.md),
            const Text('Forwarding rules come in stopped and listening on this machine only.').xSmall().muted(),
          ],
        ],
      ),
    );
  }
}

/// One fact about a host to import: a quiet label and its value.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.mono = false});
  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.mutedForeground;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: TextStyle(color: muted),
          ),
          TextSpan(
            text: value,
            style: TextStyle(fontFamily: mono ? monoFont : null),
          ),
        ],
      ),
      style: const TextStyle(fontSize: 12),
    );
  }
}
