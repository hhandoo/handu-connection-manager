import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../../shared/widgets/skeleton.dart';

class CredentialsPage extends ConsumerWidget {
  const CredentialsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(credentialsProvider);
    final creds = async.value ?? const <CredentialMetadata>[];
    final connections = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final storage = ref.watch(secretStoreStatusProvider);
    final theme = Theme.of(context);
    final phone = Layout.isPhone(context);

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
              message: 'The system credential store is not available, so passwords cannot be saved.',
              hint: storage.detail,
            ),
          ),
        Expanded(
          // Errors first: while a failed read is retried it is also
          // "loading". The empty state would wrongly say nothing is saved.
          child: async.hasError
              ? Padding(
                  padding: EdgeInsets.fromLTRB(phone ? Space.lg : Space.xl, Space.md, phone ? Space.lg : Space.xl, 0),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ErrorPanel(
                      message: 'Could not read the saved passwords.',
                      hint: AppException.from(async.error!).message,
                      onRetry: () => ref.invalidate(credentialsProvider),
                    ),
                  ),
                )
              : async.isLoading && creds.isEmpty
              ? const SkeletonList()
              : creds.isEmpty
              ? EmptyState(
                  icon: LucideIcons.keyRound,
                  title: 'No saved passwords',
                  message:
                      'Passwords you save when you connect or edit a connection appear here. You can also add one now.',
                  action: storage.isAvailable
                      ? OutlineButton(onPressed: () => _edit(context, ref), child: const Text('Add password'))
                      : null,
                )
              : ListView.separated(
                  padding: EdgeInsets.symmetric(vertical: Space.sm, horizontal: phone ? Space.lg : Space.xl),
                  itemCount: creds.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, i) {
                    final c = creds[i];
                    final users = connections.where((p) => p.credentialId == c.id).toList();
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.md),
                      child: ActionRow(
                        actions: [
                          IconAction(
                            icon: LucideIcons.pencil,
                            tooltip: 'Edit "${c.label}"',
                            onPressed: () => _edit(context, ref, existing: c),
                          ),
                          IconAction(
                            icon: LucideIcons.trash2,
                            tooltip: 'Delete "${c.label}"',
                            onPressed: () async {
                              final ok = await confirmDialog(
                                context,
                                title: 'Delete "${c.label}"?',
                                message: users.isEmpty
                                    ? 'The password is removed from ${PlatformInfo.credentialStoreName}.'
                                    : users.length == 1
                                    ? '1 connection uses this password and will ask for it when connecting.'
                                    : '${users.length} connections use this password and will ask for it when connecting.',
                                confirmLabel: 'Delete',
                                destructive: true,
                              );
                              if (ok && context.mounted) {
                                await guarded(context, () => ref.read(credentialVaultProvider).deleteCredential(c.id));
                              }
                            },
                          ),
                        ],
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(LucideIcons.lock, size: 16, color: theme.colorScheme.mutedForeground),
                            ),
                            const SizedBox(width: Space.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: Space.sm,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(c.label, overflow: TextOverflow.ellipsis).small().medium(),
                                      if (c.username.isNotEmpty)
                                        Text(
                                          c.username,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: monoFont,
                                            fontSize: 12,
                                            color: theme.colorScheme.mutedForeground,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: Space.xxs),
                                  Wrap(
                                    spacing: Space.md,
                                    runSpacing: Space.xxs,
                                    children: [
                                      Text(
                                        users.isEmpty
                                            ? 'Not used by any connection'
                                            : 'Used by ${users.map((u) => u.name).take(3).join(', ')}${users.length > 3 ? ' and ${users.length - 3} more' : ''}',
                                      ).xSmall().muted(),
                                      Text(
                                        c.lastUsedAt != null
                                            ? 'Last used ${formatRelative(c.lastUsedAt!)}'
                                            : 'Updated ${formatRelative(c.updatedAt)}',
                                      ).xSmall().muted(),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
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
    if (_label.text.trim().isEmpty) return setState(() => _error = 'Enter a label to tell this password apart.');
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
