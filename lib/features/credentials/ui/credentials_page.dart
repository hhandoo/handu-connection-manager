import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/interfaces/secret_store.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/common.dart';

class CredentialsPage extends ConsumerWidget {
  const CredentialsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(credentialsProvider);
    final creds = async.value ?? const <CredentialMetadata>[];
    final connections = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final storage = ref.watch(secretStoreStatusProvider);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Credentials',
          subtitle: 'Saved passwords, stored in ${PlatformInfo.credentialStoreName}',
          actions: [
            PrimaryButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.plus, size: 14),
              onPressed: storage.isAvailable ? () => _edit(context, ref) : null,
              child: const Text('Add password'),
            ),
          ],
        ),
        if (!storage.isAvailable)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, 0),
            child: ErrorPanel(
              message: 'The system credential store is unavailable, so passwords cannot be saved.',
              hint: storage.detail,
            ),
          ),
        Expanded(
          child: async.isLoading && creds.isEmpty
              ? const LoadingState()
              : creds.isEmpty
              ? const EmptyState(
                  icon: LucideIcons.keyRound,
                  title: 'No saved passwords',
                  message: 'Passwords you choose to save when connecting or editing a connection appear here.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(Space.xl),
                  itemCount: creds.length,
                  separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
                  itemBuilder: (context, i) {
                    final c = creds[i];
                    final users = connections.where((p) => p.credentialId == c.id).toList();
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.card,
                        border: Border.all(color: theme.colorScheme.border),
                        borderRadius: BorderRadius.circular(theme.radiusLg),
                      ),
                      child: Row(
                        children: [
                          Icon(LucideIcons.lock, size: 16, color: theme.colorScheme.mutedForeground),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(c.label).small().medium(),
                                    if (c.username.isNotEmpty) ...[
                                      const SizedBox(width: Space.sm),
                                      Pill(label: c.username),
                                    ],
                                  ],
                                ),
                                Text(
                                  [
                                    users.isEmpty
                                        ? 'Not used by any connection'
                                        : 'Used by ${users.map((u) => u.name).take(3).join(', ')}${users.length > 3 ? ' +${users.length - 3}' : ''}',
                                    'updated ${formatRelative(c.updatedAt)}',
                                    if (c.lastUsedAt != null) 'last used ${formatRelative(c.lastUsedAt!)}',
                                  ].join('  ·  '),
                                ).xSmall().muted(),
                              ],
                            ),
                          ),
                          IconAction(
                            icon: LucideIcons.pencil,
                            tooltip: 'Edit',
                            onPressed: () => _edit(context, ref, existing: c),
                          ),
                          IconAction(
                            icon: LucideIcons.trash2,
                            tooltip: 'Delete',
                            onPressed: () async {
                              final ok = await confirmDialog(
                                context,
                                title: 'Delete "${c.label}"?',
                                message: users.isEmpty
                                    ? 'The password is removed from ${PlatformInfo.credentialStoreName}.'
                                    : '${users.length} connection(s) use this password and will ask for it when connecting.',
                                confirmLabel: 'Delete',
                                destructive: true,
                              );
                              if (ok && context.mounted) {
                                await guarded(context, () => ref.read(credentialVaultProvider).deleteCredential(c.id));
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, {CredentialMetadata? existing}) =>
      showAppDialog<void>(context, (_) => _CredentialDialog(existing: existing), dismissible: false);
}

class _CredentialDialog extends ConsumerStatefulWidget {
  const _CredentialDialog({this.existing});
  final CredentialMetadata? existing;
  @override
  ConsumerState<_CredentialDialog> createState() => _CredentialDialogState();
}

class _CredentialDialogState extends ConsumerState<_CredentialDialog> {
  late final _label = TextEditingController(text: widget.existing?.label ?? '');
  late final _user = TextEditingController(text: widget.existing?.username ?? '');
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _user.dispose();
    _password.clear();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_label.text.trim().isEmpty) return setState(() => _error = 'Enter a label.');
    try {
      await ref
          .read(credentialVaultProvider)
          .savePassword(
            existingId: widget.existing?.id,
            label: _label.text.trim(),
            username: _user.text.trim(),
            password: _password.text.isEmpty ? null : _password.text,
          );
      if (mounted) Navigator.of(context).pop();
    } on Object catch (e) {
      setState(() => _error = AppException.from(e).message);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: widget.existing == null ? 'Add password' : 'Edit password',
    icon: LucideIcons.keyRound,
    width: 460,
    actions: [
      OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      PrimaryButton(onPressed: _save, child: const Text('Save')),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledField(
          label: 'Label',
          child: TextField(controller: _label, autofocus: true),
        ),
        LabeledField(
          label: 'Username (optional)',
          child: TextField(controller: _user, autocorrect: false, enableSuggestions: false),
        ),
        LabeledField(
          label: widget.existing == null ? 'Password' : 'New password',
          help: widget.existing == null ? null : 'Leave empty to keep the current password.',
          child: TextField(
            controller: _password,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            features: const [InputFeature.passwordToggle()],
            onSubmitted: (_) => _save(),
          ),
        ),
        if (_error != null) ErrorPanel(message: _error!),
      ],
    ),
  );
}

/// Shown when the credential store cannot be reached at startup.
String secretStoreAdvice(SecretStoreStatus s) => s.detail ?? 'Credential store unavailable.';
