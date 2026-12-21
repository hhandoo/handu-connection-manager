import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/services/ssh_key_codec.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../credential_vault.dart';

Future<SshKeyMetadata?> showImportKeyDialog(BuildContext context, WidgetRef ref) =>
    showAppDialog<SshKeyMetadata>(context, (_) => const _ImportKeyDialog(), dismissible: false);

Future<SshKeyMetadata?> showGenerateKeyDialog(BuildContext context, WidgetRef ref) =>
    showAppDialog<SshKeyMetadata>(context, (_) => const _GenerateKeyDialog(), dismissible: false);

class _ImportKeyDialog extends ConsumerStatefulWidget {
  const _ImportKeyDialog();
  @override
  ConsumerState<_ImportKeyDialog> createState() => _ImportKeyDialogState();
}

class _ImportKeyDialogState extends ConsumerState<_ImportKeyDialog> {
  final _label = TextEditingController();
  final _pem = TextEditingController();
  final _passphrase = TextEditingController();
  bool _remember = false;
  bool _busy = false;
  String? _error;
  PrivateKeyInfo? _info;

  /// Set when the text is a FIDO2 security key (`sk-*`): its type and
  /// fingerprint. Only its public part is saved.
  (String, String)? _securityKey;
  bool _closing = false;

  @override
  void dispose() {
    _closing = true;
    _label.dispose();
    _pem.clear();
    _pem.dispose();
    _passphrase.clear();
    _passphrase.dispose();
    super.dispose();
  }

  void _inspect() {
    // Clearing the field on close reports a change too.
    if (_closing) return;
    _securityKey = null;
    final text = _pem.text.trim();
    if (text.startsWith('sk-') || text.contains('BEGIN OPENSSH PRIVATE KEY')) {
      try {
        final (blob, _) = CredentialVault.securityKeyPublic(text);
        _securityKey = (SshKeyCodec.publicKeyLine(blob).split(' ').first, SshKeyCodec.fingerprintOfBlob(blob));
        _info = null;
        _error = null;
        setState(() {});
        return;
      } on AppException {
        // Not a security key: read it as an ordinary key below.
      }
    }
    try {
      _info = _pem.text.trim().isEmpty ? null : SshKeyCodec.inspect(_pem.text);
      _error = null;
    } on AppException catch (e) {
      // Encrypted legacy PEM keys need the passphrase before inspection.
      _info = null;
      _error = e.kind == FailureKind.keyPassphrase ? null : e.message;
    }
    setState(() {});
  }

  Future<void> _pick() async {
    try {
      final picked = await withPickedFile(
        title: 'Select a private key',
        initialDirectory: PlatformInfo.defaultSshDirectory,
        read: (path) async {
          final file = File(path);
          if (await file.length() > 64 * 1024) {
            throw AppException(FailureKind.validation, 'That file is too large to be a private key.');
          }
          return (p.basename(path), await file.readAsString());
        },
      );
      if (picked == null || !mounted) return;
      final (name, text) = picked;
      if (text.contains('ssh-') && !text.contains('PRIVATE KEY') && !text.trim().startsWith('sk-')) {
        throw AppException(
          FailureKind.validation,
          'That looks like a public key. Select the private key file (without .pub).',
        );
      }
      _pem.text = text;
      if (_label.text.isEmpty) _label.text = name;
      _inspect();
    } on Object catch (e) {
      setState(() => _error = AppException.from(e).message);
    }
  }

  Future<void> _import() async {
    if (_pem.text.trim().isEmpty) return setState(() => _error = 'Paste a private key or choose a file.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_securityKey != null) {
        final key = await ref
            .read(credentialVaultProvider)
            .importSecurityKey(label: _label.text.trim(), text: _pem.text);
        if (mounted) Navigator.of(context).pop(key);
        return;
      }
      final key = await ref
          .read(credentialVaultProvider)
          .importKey(
            label: _label.text.trim().isEmpty ? 'Imported key' : _label.text.trim(),
            privatePem: _pem.text,
            passphrase: _passphrase.text.isEmpty ? null : _passphrase.text,
            rememberPassphrase: _remember,
          );
      if (mounted) Navigator.of(context).pop(key);
    } on Object catch (e) {
      setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return AppDialog(
      title: 'Import private key',
      icon: LucideIcons.key,
      width: 580,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: _busy ? null : _import, child: const Text('Import')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Label',
                  child: TextField(controller: _label, placeholder: const Text('e.g. work laptop')),
                ),
              ),
              const SizedBox(width: Space.md),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlineButton(
                  leading: const Icon(LucideIcons.folderOpen, size: 14),
                  onPressed: _pick,
                  child: const Text('Choose file…'),
                ),
              ),
            ],
          ),
          LabeledField(
            label: 'Private key',
            help:
                'OpenSSH, PKCS#1 or PKCS#8 PEM. Ed25519, ECDSA and RSA are supported. The key is stored in ${PlatformInfo.credentialStoreName}.',
            child: TextField(
              controller: _pem,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              maxLines: 6,
              minLines: 6,
              style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 11.5),
              placeholder: const Text('-----BEGIN OPENSSH PRIVATE KEY-----'),
              onChanged: (_) => _inspect(),
            ),
          ),
          if (_securityKey case (final type, final fingerprint))
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Pill(label: 'security key', color: StatusColors.staging),
                      const SizedBox(width: Space.sm),
                      Pill(label: type),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          fingerprint,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  const Text(
                    'Only the public key is saved; the key handle in this file is not. The key signs through the SSH '
                    'agent: add it there with ssh-add (ssh-add -K for a resident key), then choose it for a '
                    'connection. You touch the key when a server asks.',
                  ).xSmall().muted(),
                ],
              ),
            ),
          if (info != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Row(
                children: [
                  Pill(label: info.algorithm),
                  const SizedBox(width: Space.sm),
                  if (info.encrypted) const Pill(label: 'encrypted', color: StatusColors.staging),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(
                      info.fingerprint,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            ),
          if (_securityKey == null && (info == null || info.encrypted)) ...[
            LabeledField(
              label: 'Passphrase',
              help: 'Only needed for encrypted keys. Validated before the key is saved.',
              child: TextField(
                controller: _passphrase,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                features: const [InputFeature.passwordToggle()],
              ),
            ),
            ToggleSemantics(
              child: Checkbox(
                state: _remember ? CheckboxState.checked : CheckboxState.unchecked,
                onChanged: (s) => setState(() => _remember = s == CheckboxState.checked),
                trailing: Flexible(child: Text('Remember passphrase in ${PlatformInfo.credentialStoreName}').small()),
              ),
            ),
          ],
          if (_error != null) ...[const SizedBox(height: Space.md), ErrorPanel(message: _error!)],
        ],
      ),
    );
  }
}

class _GenerateKeyDialog extends ConsumerStatefulWidget {
  const _GenerateKeyDialog();
  @override
  ConsumerState<_GenerateKeyDialog> createState() => _GenerateKeyDialogState();
}

class _GenerateKeyDialogState extends ConsumerState<_GenerateKeyDialog> {
  final _label = TextEditingController(text: 'id_ed25519');
  late final _comment = TextEditingController(
    text: '${PlatformInfo.isAndroid ? 'android' : PlatformInfo.localUserName}@handu-link',
  );
  final _passphrase = TextEditingController();
  final _confirm = TextEditingController();
  KeyAlgorithmChoice _algorithm = KeyAlgorithmChoice.ed25519;
  bool _remember = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _comment.dispose();
    _passphrase.clear();
    _passphrase.dispose();
    _confirm.clear();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_passphrase.text != _confirm.text) return setState(() => _error = 'Passphrases do not match.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final key = await ref
          .read(credentialVaultProvider)
          .generateKey(
            label: _label.text.trim().isEmpty ? _algorithm.name : _label.text.trim(),
            algorithm: _algorithm,
            comment: _comment.text.trim(),
            passphrase: _passphrase.text.isEmpty ? null : _passphrase.text,
            rememberPassphrase: _remember,
          );
      if (mounted) Navigator.of(context).pop(key);
    } on Object catch (e) {
      setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: 'Generate SSH key',
      icon: LucideIcons.keyRound,
      width: 520,
      actions: [
        OutlineButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _busy ? null : _generate,
          leading: _busy ? const CircularProgressIndicator(size: 14) : null,
          child: Text(_busy ? 'Generating…' : 'Generate'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: 'Algorithm',
            child: AppSelect<KeyAlgorithmChoice>(
              value: _algorithm,
              options: KeyAlgorithmChoice.values,
              label: (a) => a.label,
              onChanged: (v) => setState(() {
                _algorithm = v ?? KeyAlgorithmChoice.ed25519;
                if (_label.text.startsWith('id_')) {
                  _label.text = switch (_algorithm) {
                    KeyAlgorithmChoice.ed25519 => 'id_ed25519',
                    KeyAlgorithmChoice.ecdsa256 || KeyAlgorithmChoice.ecdsa384 => 'id_ecdsa',
                    _ => 'id_rsa',
                  };
                }
              }),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Label',
                  child: TextField(controller: _label),
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: LabeledField(
                  label: 'Comment',
                  child: TextField(controller: _comment),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Passphrase',
                  child: TextField(
                    controller: _passphrase,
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
          const Text(
            'A passphrase encrypts the private key (bcrypt KDF, aes256-ctr) so a copied key file is useless without it.',
          ).xSmall().muted(),
          const SizedBox(height: Space.sm),
          ToggleSemantics(
            child: Checkbox(
              state: _remember ? CheckboxState.checked : CheckboxState.unchecked,
              onChanged: (s) => setState(() => _remember = s == CheckboxState.checked),
              trailing: Flexible(child: Text('Remember passphrase in ${PlatformInfo.credentialStoreName}').small()),
            ),
          ),
          if (_error != null) ...[const SizedBox(height: Space.md), ErrorPanel(message: _error!)],
        ],
      ),
    );
  }
}
