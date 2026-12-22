import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/security/validators.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/services/ssh_certificate.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../credential_vault.dart';

/// Attach, change or remove the user certificate of [key].
Future<SshKeyMetadata?> showCertificateDialog(BuildContext context, SshKeyMetadata key) =>
    showAppDialog<SshKeyMetadata>(context, (_) => CertificateDialog(sshKey: key), dismissible: false);

/// Reads the certificate of [key] as it would be used now: the file when a
/// path is set (read again every time), else the stored text. Null when
/// there is none; throws [AppException] when it cannot be read.
Future<SshCertificate?> readKeyCertificate(SshKeyMetadata key) async {
  final path = key.certificatePath;
  String? text = key.certificate;
  if (path != null && path.isNotEmpty) {
    try {
      final file = File(path);
      if (await file.length() > SshCertificate.maxBytes * 2) {
        throw AppException(FailureKind.validation, 'The certificate file is too large.');
      }
      text = await file.readAsString();
    } on FileSystemException {
      throw AppException(FailureKind.notFound, 'The certificate file cannot be read: $path');
    }
  }
  if (text == null || text.trim().isEmpty) return null;
  return CredentialVault.checkCertificate(key, text);
}

/// Where a certificate stands at [now], as a short line and whether it is
/// usable.
(String, bool) certificateStatus(SshCertificate cert, DateTime now) {
  if (cert.isExpiredAt(now)) return ('Expired ${formatRelative(cert.validBefore!, now: now)}', false);
  if (cert.isNotYetValidAt(now)) return ('Valid from ${formatDateTime(cert.validAfter!)}', false);
  if (cert.validBefore == null) return ('Valid, never expires', true);
  final left = cert.validBefore!.difference(now);
  return ('Valid until ${formatDateTime(cert.validBefore!)} (${formatDuration(left)} left)', true);
}

class CertificateDialog extends ConsumerStatefulWidget {
  const CertificateDialog({super.key, required this.sshKey});
  final SshKeyMetadata sshKey;

  @override
  ConsumerState<CertificateDialog> createState() => _CertificateDialogState();
}

enum _Source { text, file }

class _CertificateDialogState extends ConsumerState<CertificateDialog> {
  late _Source _source = (widget.sshKey.certificatePath ?? '').isNotEmpty ? _Source.file : _Source.text;
  late final _text = TextEditingController(text: widget.sshKey.certificate ?? '');
  late final _path = TextEditingController(text: widget.sshKey.certificatePath ?? '');
  SshCertificate? _cert;
  String? _error;
  bool _busy = false;

  /// Files read again at every connection only make sense where the path
  /// stays valid: not on Android, where a picked file is a temporary copy.
  bool get _filesAllowed => !PlatformInfo.isAndroid;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    _text.dispose();
    _path.dispose();
    super.dispose();
  }

  SshKeyMetadata get _draft => widget.sshKey.copyWith(
    certificate: () => _source == _Source.text && _text.text.trim().isNotEmpty ? _text.text.trim() : null,
    certificatePath: () => _source == _Source.file && _path.text.trim().isNotEmpty ? _path.text.trim() : null,
  );

  Future<void> _check() async {
    final draft = _draft;
    String? error;
    SshCertificate? cert;
    if (_source == _Source.file && _path.text.trim().isNotEmpty) {
      error = Validators.certificatePath(_path.text.trim(), windows: PlatformInfo.isWindows);
    }
    if (error == null) {
      try {
        cert = await readKeyCertificate(draft);
      } on AppException catch (e) {
        error = e.message;
      }
    }
    if (!mounted) return;
    setState(() {
      _cert = cert;
      _error = error;
    });
  }

  Future<void> _pick() async {
    final path = await withPickedFile<String>(
      title: 'Choose the certificate (…-cert.pub)',
      initialDirectory: PlatformInfo.defaultSshDirectory,
      read: (path) => path,
    );
    if (path == null || !mounted) return;
    _path.text = path;
    await _check();
  }

  Future<void> _save({bool remove = false}) async {
    if (!remove) {
      await _check();
      if (_error != null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final vault = ref.read(credentialVaultProvider);
      final saved = remove
          ? await vault.setCertificate(widget.sshKey)
          : await vault.setCertificate(
              widget.sshKey,
              certificate: _source == _Source.text ? _text.text : null,
              certificatePath: _source == _Source.file ? _path.text : null,
            );
      if (mounted) Navigator.of(context).pop(saved);
    } on Object catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cert = _cert;
    final theme = Theme.of(context);
    return AppDialog(
      title: 'Certificate for "${widget.sshKey.label}"',
      icon: LucideIcons.badgeCheck,
      width: 600,
      actions: [
        if (widget.sshKey.hasCertificate)
          GhostButton(onPressed: _busy ? null : () => _save(remove: true), child: const Text('Remove certificate')),
        const Spacer(),
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: _busy ? null : _save, child: const Text('Save')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'A user certificate signed by a CA your servers trust (TrustedUserCAKeys) is offered before the key '
            'itself. The server checks it; the app trusts nothing by itself. An expired certificate is skipped and '
            'the key is offered on its own.',
          ).xSmall().muted(),
          const SizedBox(height: Space.md),
          if (_filesAllowed)
            LabeledField(
              label: 'Kept as',
              child: AppSelect<_Source>(
                value: _source,
                options: _Source.values,
                label: (s) =>
                    s == _Source.text ? 'Pasted text, stored with the key' : 'A file, read at every connection',
                onChanged: (v) {
                  setState(() => _source = v ?? _source);
                  _check();
                },
              ),
            ),
          if (_source == _Source.text)
            LabeledField(
              label: 'Certificate',
              help: 'The one line of the …-cert.pub file.',
              child: TextField(
                controller: _text,
                maxLines: 4,
                minLines: 3,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(fontFamily: monoFont, fontSize: 11.5),
                placeholder: const Text('ssh-ed25519-cert-v01@openssh.com AAAA…'),
                onChanged: (_) => _check(),
              ),
            )
          else
            LabeledField(
              label: 'Certificate file',
              help:
                  'For short-lived certificates renewed outside the app (step-ca, Vault): read again at every '
                  'connection. Only a file on this computer.',
              trailing: GhostButton(size: ButtonSize.small, onPressed: _pick, child: const Text('Choose file…')),
              child: TextField(
                controller: _path,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(fontFamily: monoFont, fontSize: 12),
                placeholder: Text(
                  PlatformInfo.isWindows
                      ? r'C:\Users\me\.ssh\id_ed25519-cert.pub'
                      : '/home/me/.ssh/id_ed25519-cert.pub',
                ),
                onChanged: (_) => _check(),
              ),
            ),
          if (cert != null) CertificateDetails(cert: cert),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(
                _error!,
                style: TextStyle(color: StatusColors.text(StatusColors.error, theme.brightness)),
              ).small(),
            ),
        ],
      ),
    );
  }
}

/// Principals, validity, CA and serial of a certificate; red when it cannot
/// be used now.
class CertificateDetails extends StatelessWidget {
  const CertificateDetails({super.key, required this.cert, this.now});
  final SshCertificate cert;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (status, usable) = certificateStatus(cert, now ?? DateTime.now());
    Widget kv(String k, String v, {bool mono = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 100, child: Text(k).xSmall().muted()),
          Expanded(
            child: SelectableText(v, style: TextStyle(fontSize: 12, fontFamily: mono ? monoFont : null)),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(Space.sm),
      decoration: BoxDecoration(
        border: Border.all(color: usable ? theme.colorScheme.border : theme.colorScheme.destructive),
        borderRadius: BorderRadius.circular(theme.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            status,
            style: TextStyle(color: usable ? null : StatusColors.text(StatusColors.error, theme.brightness)),
          ).small().semiBold(),
          const SizedBox(height: Space.xs),
          kv('Principals', cert.principals.isEmpty ? 'Any (rarely accepted)' : cert.principals.join(', ')),
          kv('Key ID', cert.keyId),
          kv('Serial', '${cert.serial}'),
          kv('CA', cert.caFingerprint, mono: true),
          if (cert.criticalOptions.isNotEmpty) kv('Restrictions', cert.criticalOptions.join(', ')),
        ],
      ),
    );
  }
}
