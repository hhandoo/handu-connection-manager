import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/services/ssh_certificate.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../../shared/widgets/skeleton.dart';
import 'certificate_dialog.dart';
import 'key_dialogs.dart';

class KeysPage extends ConsumerWidget {
  const KeysPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sshKeysProvider);
    final keys = async.value ?? const <SshKeyMetadata>[];
    final connections = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final storage = ref.watch(secretStoreStatusProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'SSH keys',
          subtitle:
              'Private keys stay in ${PlatformInfo.credentialStoreName}. Only public keys and fingerprints are kept in the database.',
          actions: [
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.download, size: 14),
              onPressed: storage.isAvailable ? () => showImportKeyDialog(context, ref) : null,
              child: const Text('Import key'),
            ),
            PrimaryButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.plus, size: 14),
              onPressed: storage.isAvailable ? () => showGenerateKeyDialog(context, ref) : null,
              child: const Text('Generate key'),
            ),
          ],
        ),
        if (!storage.isAvailable)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, 0),
            child: ErrorPanel(
              message: 'The system credential store is not available, so keys cannot be stored.',
              hint: storage.detail,
            ),
          ),
        Expanded(
          // Errors first: while a failed read is retried it is also
          // "loading". The empty state would wrongly say there are no keys.
          child: async.hasError
              ? Padding(
                  padding: EdgeInsets.fromLTRB(
                    Layout.isPhone(context) ? Space.lg : Space.xl,
                    Space.md,
                    Layout.isPhone(context) ? Space.lg : Space.xl,
                    0,
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ErrorPanel(
                      message: 'Could not read the SSH keys.',
                      hint: AppException.from(async.error!).message,
                      onRetry: () => ref.invalidate(sshKeysProvider),
                    ),
                  ),
                )
              : async.isLoading && keys.isEmpty
              ? const SkeletonList()
              : keys.isEmpty
              ? EmptyState(
                  icon: LucideIcons.key,
                  title: 'No SSH keys',
                  message: 'Import a private key you already have, such as id_ed25519, or generate a new one.',
                  action: storage.isAvailable
                      ? OutlineButton(
                          onPressed: () => showGenerateKeyDialog(context, ref),
                          child: const Text('Generate key'),
                        )
                      : null,
                )
              : ListView.separated(
                  padding: EdgeInsets.symmetric(
                    vertical: Space.sm,
                    horizontal: Layout.isPhone(context) ? Space.lg : Space.xl,
                  ),
                  itemCount: keys.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, i) =>
                      _KeyRow(sshKey: keys[i], usedBy: connections.where((c) => c.keyId == keys[i].id).toList()),
                ),
        ),
      ],
    );
  }
}

class _KeyRow extends ConsumerWidget {
  const _KeyRow({required this.sshKey, required this.usedBy});
  final SshKeyMetadata sshKey;
  final List<ConnectionProfile> usedBy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = sshKey;
    final theme = Theme.of(context);
    final vault = ref.read(credentialVaultProvider);
    final quietMono = TextStyle(fontFamily: monoFont, fontSize: 12, color: theme.colorScheme.mutedForeground);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ActionRow(
            actions: [
              IconAction(
                icon: LucideIcons.copy,
                tooltip: 'Copy public key',
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: k.publicKey));
                  if (context.mounted) showSuccess(context, 'Public key copied');
                },
              ),
              IconAction(
                icon: LucideIcons.fileDown,
                tooltip: 'Save public key…',
                onPressed: () async {
                  final name = k.label.endsWith('.pub') ? k.label : '${k.label}.pub';
                  final saved = await saveTextAs(fileName: name, content: '${k.publicKey}\n');
                  if (saved != null && context.mounted) showSuccess(context, 'Saved $saved');
                },
              ),
              if (k.source != SshKeySource.securityKey)
                IconAction(
                  icon: LucideIcons.badgeCheck,
                  tooltip: k.hasCertificate ? 'Certificate…' : 'Attach a certificate…',
                  onPressed: () => showCertificateDialog(context, k),
                ),
              IconAction(
                icon: LucideIcons.pencil,
                tooltip: 'Rename',
                onPressed: () async {
                  final name = await promptText(
                    context,
                    title: 'Rename key',
                    label: 'Label',
                    initial: k.label,
                    confirmLabel: 'Rename',
                  );
                  if (name != null && name.trim().isNotEmpty && context.mounted) {
                    await guarded(context, () => vault.renameKey(k, name.trim()));
                  }
                },
              ),
              if (k.passphraseRef != null)
                IconAction(
                  icon: LucideIcons.lockOpen,
                  tooltip: 'Forget saved passphrase',
                  onPressed: () async {
                    // The saved copy may be the only one the user has.
                    final ok = await confirmDialog(
                      context,
                      title: 'Forget the saved passphrase?',
                      message:
                          'It is removed from ${PlatformInfo.credentialStoreName} and asked for the next time this key '
                          'is used. If you no longer know it, the key cannot be used.',
                      confirmLabel: 'Forget',
                      destructive: true,
                    );
                    if (!ok || !context.mounted) return;
                    final done = await guarded(context, () => vault.forgetPassphrase(k));
                    if (done != null && context.mounted) showSuccess(context, 'Passphrase forgotten');
                  },
                ),
              IconAction(
                icon: LucideIcons.trash2,
                tooltip: 'Delete',
                onPressed: () async {
                  final ok = await confirmDialog(
                    context,
                    title: 'Delete key "${k.label}"?',
                    message:
                        '${switch (usedBy.length) {
                          0 => 'No connection uses this key.',
                          1 => '1 connection uses this key and will need another key.',
                          final n => '$n connections use this key and will need another key.',
                        }} '
                        '${k.source == SshKeySource.securityKey ? 'Only the reference is removed: the key stays on the device and in the agent.' : 'The private key is removed from ${PlatformInfo.credentialStoreName}. Make sure you have another copy if you still need it — this cannot be undone.'}',
                    confirmLabel: 'Delete key',
                    destructive: true,
                  );
                  if (ok && context.mounted) await guarded(context, () => vault.deleteKey(k.id));
                },
              ),
            ],
            child: Row(
              children: [
                Icon(LucideIcons.key, size: 16, color: theme.colorScheme.mutedForeground),
                const SizedBox(width: Space.md),
                Expanded(
                  child: TitleWithPills(
                    title: Text(k.label, overflow: TextOverflow.ellipsis).small().medium(),
                    pills: [
                      Pill(label: k.algorithm),
                      if (k.encrypted) Pill(label: k.passphraseRef != null ? 'Passphrase saved' : 'Passphrase'),
                      Pill(label: k.source.label),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 16 + Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: Space.xs),
                SelectableText(k.fingerprint, style: const TextStyle(fontFamily: monoFont, fontSize: 12)),
                const SizedBox(height: Space.xxs),
                SelectableText(k.publicKey, maxLines: 1, style: quietMono.copyWith(fontSize: 11)),
                if (k.hasCertificate) _CertificateLine(sshKey: k),
                if (k.source == SshKeySource.securityKey)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: const Text(
                      'A FIDO2 security key: only its public part is saved. It signs through the SSH agent (add it with '
                      'ssh-add), and you touch the key when a server asks.',
                    ).xSmall().muted(),
                  ),
                const SizedBox(height: Space.xs),
                Wrap(
                  spacing: Space.md,
                  runSpacing: Space.xxs,
                  children: [
                    if (k.comment.isNotEmpty) Text(k.comment, style: quietMono.copyWith(fontSize: 11)),
                    Text(
                      usedBy.isEmpty
                          ? 'Not used by any connection'
                          : 'Used by ${usedBy.map((u) => u.name).take(4).join(', ')}${usedBy.length > 4 ? ' and ${usedBy.length - 4} more' : ''}',
                    ).xSmall().muted(),
                    Text('Added ${formatRelative(k.createdAt)}').xSmall().muted(),
                    if (k.lastUsedAt != null) Text('Last used ${formatRelative(k.lastUsedAt!)}').xSmall().muted(),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The certificate of a key: its state now, read as a connection would
/// (a file is read again), red when it cannot be used.
class _CertificateLine extends StatefulWidget {
  const _CertificateLine({required this.sshKey});
  final SshKeyMetadata sshKey;

  @override
  State<_CertificateLine> createState() => _CertificateLineState();
}

class _CertificateLineState extends State<_CertificateLine> {
  late Future<SshCertificate?> _cert = readKeyCertificate(widget.sshKey);

  @override
  void didUpdateWidget(_CertificateLine old) {
    super.didUpdateWidget(old);
    if (old.sshKey.certificate != widget.sshKey.certificate ||
        old.sshKey.certificatePath != widget.sshKey.certificatePath) {
      _cert = readKeyCertificate(widget.sshKey);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<SshCertificate?>(
    future: _cert,
    builder: (context, snap) {
      final destructive = Theme.of(context).colorScheme.destructive;
      final theme = Theme.of(context);
      final String text;
      String? principals;
      var ok = true;
      if (snap.hasError) {
        text = 'Certificate: ${AppException.from(snap.error!).message}';
        ok = false;
      } else if (snap.data case final cert?) {
        final (status, usable) = certificateStatus(cert, DateTime.now());
        text = 'Certificate: $status';
        principals = cert.principals.isEmpty ? 'For any principal' : 'For ${cert.principals.join(', ')}';
        ok = usable;
      } else {
        text = 'Certificate: reading…';
      }
      final path = widget.sshKey.certificatePath;
      return Padding(
        padding: const EdgeInsets.only(top: Space.xs),
        child: Wrap(
          spacing: Space.md,
          runSpacing: Space.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  ok ? LucideIcons.badgeCheck : LucideIcons.circleAlert,
                  size: 12,
                  color: ok ? theme.colorScheme.mutedForeground : destructive,
                ),
                const SizedBox(width: Space.xs),
                Text(
                  text,
                  style: TextStyle(
                    color: ok ? theme.colorScheme.foreground : StatusColors.text(StatusColors.error, theme.brightness),
                  ),
                ).xSmall(),
              ],
            ),
            if (principals != null) Text(principals).xSmall().muted(),
            if (path != null)
              Text(
                path,
                style: TextStyle(fontFamily: monoFont, fontSize: 11, color: theme.colorScheme.mutedForeground),
              ),
          ],
        ),
      );
    },
  );
}
