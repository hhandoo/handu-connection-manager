import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/protocols/check_result.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/common.dart';

Color checkColor(CheckOutcome outcome) => switch (outcome) {
  CheckOutcome.ok => StatusColors.success,
  CheckOutcome.warning => StatusColors.warning,
  CheckOutcome.failed => StatusColors.danger,
};

Color certificateColor(CertificateTrust trust) => switch (trust) {
  CertificateTrust.system => StatusColors.success,
  CertificateTrust.pinned => StatusColors.info,
  CertificateTrust.untrusted => StatusColors.warning,
  CertificateTrust.changed => StatusColors.danger,
};

const _mono = TextStyle(fontFamily: monoFont, fontSize: 12);

/// A dot, the summary, the time it took and when: one line for lists.
class CheckSummaryLine extends StatelessWidget {
  const CheckSummaryLine({super.key, this.result, this.running = false});
  final CheckResult? result;
  final bool running;

  @override
  Widget build(BuildContext context) {
    final r = result;
    if (running) {
      return Row(
        children: [
          const SizedBox(width: 10, height: 10, child: CircularProgressIndicator(size: 10)),
          const SizedBox(width: Space.sm),
          const Text('Checking…').xSmall().muted(),
        ],
      );
    }
    if (r == null) return const Text('Not checked yet').xSmall().muted();
    return Row(
      children: [
        StatusDot(color: checkColor(r.outcome), size: 7, semanticLabel: r.outcome.label),
        const SizedBox(width: Space.sm),
        Flexible(child: Text(r.summary, maxLines: 1, overflow: TextOverflow.ellipsis).xSmall().muted()),
        if (r.latency != null) ...[const SizedBox(width: Space.md), Text(formatLatency(r.latency!)).xSmall().muted()],
        const SizedBox(width: Space.md),
        Text(formatRelative(r.at)).xSmall().muted(),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.mono = false, this.trailing});
  final String label;
  final String value;
  final bool mono;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.xs + 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 110, child: Text(label).xSmall().muted()),
        Expanded(
          child: SelectableText(value, style: mono ? _mono : const TextStyle(fontSize: TypeScale.body)),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Everything a check found out.
class CheckResultView extends StatelessWidget {
  const CheckResultView({super.key, required this.result, required this.host, this.onReviewCertificate});
  final CheckResult result;

  /// The host that was checked, to explain certificate problems.
  final String host;

  /// Shown for a certificate that was not accepted.
  final VoidCallback? onReviewCertificate;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final cert = r.certificate;
    final failure = r.failure;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            StatusDot(color: checkColor(r.outcome)),
            const SizedBox(width: Space.sm),
            Text(r.outcome.label).small().semiBold(),
          ],
        ),
        const SizedBox(height: Space.sm),
        _Field('Checked', r.target, mono: true),
        _Field(r.banner != null ? 'SSH server' : 'Result', r.summary),
        if (r.latency != null) _Field(r.banner != null ? 'Connect time' : 'Response time', formatLatency(r.latency!)),
        if (r.server != null) _Field('Server', r.server!),
        if (r.location != null) _Field('Redirects to', r.location!, mono: true),
        _Field('When', formatDateTime(r.at)),
        if (failure?.hint != null) ...[const SizedBox(height: Space.xs), Text(failure!.hint!).xSmall().muted()],
        for (final note in r.notes) ...[const SizedBox(height: Space.xs), Text(note).xSmall()],
        if (cert != null) ...[
          const SizedBox(height: Space.md),
          CertificateView(certificate: cert, host: host),
          if (!cert.trust.accepted && onReviewCertificate != null) ...[
            const SizedBox(height: Space.sm),
            NoticePanel(
              tone: NoticeTone.warning,
              message: cert.trust == CertificateTrust.changed
                  ? 'This is not the certificate you trusted.'
                  : 'Checks refuse this certificate until you trust it.',
              hint: 'Trust it only after comparing its fingerprint with the one the service shows.',
              action: OutlineButton(
                size: ButtonSize.small,
                onPressed: onReviewCertificate,
                child: const Text('Review and trust…'),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// A TLS certificate: who it is for, who issued it, when it is valid and
/// its SHA-256 fingerprint.
class CertificateView extends StatelessWidget {
  const CertificateView({super.key, required this.certificate, required this.host});
  final CertificateInfo certificate;
  final String host;

  @override
  Widget build(BuildContext context) {
    final c = certificate;
    final now = DateTime.now();
    return SectionCard(
      title: 'Certificate',
      trailing: Pill(label: c.trust.label, color: certificateColor(c.trust)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Field('Issued to', c.subject),
          _Field('Issued by', c.issuer),
          _Field('Valid', '${formatDateTime(c.notBefore)} to ${formatDateTime(c.notAfter)}'),
          _Field(
            'SHA-256',
            c.fingerprint,
            mono: true,
            trailing: IconAction(
              icon: LucideIcons.copy,
              tooltip: 'Copy the fingerprint',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: c.fingerprint));
                showInfo(context, 'Fingerprint copied');
              },
            ),
          ),
          if (!c.trust.accepted)
            for (final problem in c.problems(now, host)) ...[
              const SizedBox(height: Space.xs),
              Text(problem).xSmall().muted(),
            ],
        ],
      ),
    );
  }
}

/// Asks before a certificate that no trusted authority vouches for is
/// trusted for one endpoint. True when the user confirmed.
Future<bool> confirmTrustCertificate(
  BuildContext context, {
  required String name,
  required String host,
  required CertificateInfo certificate,
  String? previousFingerprint,
}) async {
  final changed = previousFingerprint != null;
  final result = await showAppDialog<bool>(
    context,
    (ctx) => AppDialog(
      title: changed ? 'Trust the new certificate of "$name"?' : 'Trust the certificate of "$name"?',
      icon: LucideIcons.shieldAlert,
      iconColor: changed ? AppTheme.destructiveText(ctx) : StatusColors.warning,
      width: 560,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        if (changed)
          DestructiveButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Trust the new certificate'),
          )
        else
          PrimaryButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Trust this certificate')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Checks of this endpoint will accept this exact certificate from now on, although no authority '
            'this device trusts vouches for it. Other certificates are still refused.',
          ).small(),
          const SizedBox(height: Space.sm),
          const Text(
            'Trust it only if you know the service uses it: compare the fingerprint below with the one the '
            'service shows, for example in its settings, or with "openssl x509 -noout -fingerprint -sha256" '
            'on the server.',
          ).small().muted(),
          if (changed) ...[
            const SizedBox(height: Space.md),
            NoticePanel(
              tone: NoticeTone.warning,
              message:
                  'The certificate changed since you trusted it. Renewing a certificate changes it; '
                  'an unexpected change can mean someone is intercepting the connection.',
              hint: 'Trusted before: ${CertificateInfo.formatFingerprint(previousFingerprint)}',
            ),
          ],
          const SizedBox(height: Space.md),
          CertificateView(certificate: certificate, host: host),
        ],
      ),
    ),
  );
  return result ?? false;
}
