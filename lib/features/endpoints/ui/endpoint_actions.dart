import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/providers.dart';
import '../../../core/errors/app_exception.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/protocols/check_result.dart';
import '../../../domain/protocols/protocol.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../protocols/protocol_providers.dart';
import '../../protocols/ui/check_views.dart';
import '../../terminal/workspace_controller.dart';
import 'endpoint_editor.dart';

/// Checks [endpoint] and keeps the result for the page. Returns null when
/// a check of it is already running.
Future<CheckResult?> checkEndpoint(WidgetRef ref, Endpoint endpoint) async {
  final key = CheckKey.endpoint(endpoint.id);
  if (ref.read(runningChecksProvider).contains(key)) return null;
  final running = ref.read(runningChecksProvider.notifier)..start(key);
  try {
    final result = await ref.read(endpointServiceProvider).check(endpoint);
    ref.read(checkResultsProvider.notifier).put(key, result);
    return result;
  } finally {
    running.stop(key);
  }
}

/// Shows [certificate], asks the user to trust it, saves the pin and checks
/// again.
Future<void> reviewCertificate(
  BuildContext context,
  WidgetRef ref,
  Endpoint endpoint,
  CertificateInfo certificate,
) async {
  final ok = await confirmTrustCertificate(
    context,
    name: endpoint.name,
    host: endpoint.host,
    certificate: certificate,
    previousFingerprint: certificate.trust == CertificateTrust.changed ? endpoint.http.pinnedCertificate : null,
  );
  if (!ok || !context.mounted) return;
  final updated = await guarded(context, () => ref.read(endpointServiceProvider).trust(endpoint, certificate));
  if (updated == null || !context.mounted) return;
  final result = await guarded(context, () => checkEndpoint(ref, updated));
  if (result != null && context.mounted) {
    result.failure == null
        ? showSuccess(context, 'Certificate trusted. "${endpoint.name}": ${result.summary}')
        : showError(context, result.failure!, title: 'Certificate trusted, but the check failed');
  }
}

Future<void> forgetCertificate(BuildContext context, WidgetRef ref, Endpoint endpoint) async {
  final ok = await confirmDialog(
    context,
    title: 'Stop trusting the certificate of "${endpoint.name}"?',
    message: 'Checks will refuse its certificate until you trust it again.',
    confirmLabel: 'Stop trusting',
  );
  if (!ok || !context.mounted) return;
  await guarded(context, () async {
    await ref.read(endpointServiceProvider).forgetTrust(endpoint);
    ref.read(checkResultsProvider.notifier).remove(CheckKey.endpoint(endpoint.id));
  });
}

/// Opens the endpoint in the system browser.
Future<void> openEndpoint(BuildContext context, WidgetRef ref, Endpoint endpoint) async {
  await guarded(context, () async {
    if (!(endpoint.descriptor?.supports(ProtocolFeature.openExternally) ?? false)) {
      throw AppException(FailureKind.unsupported, '${endpoint.name} cannot be opened in the browser.');
    }
    final opened = await launchUrl(endpoint.uri, mode: LaunchMode.externalApplication);
    if (!opened) throw AppException(FailureKind.unsupported, 'No application on this device opens ${endpoint.uri}.');
    await ref.read(endpointServiceProvider).markOpened(endpoint);
  });
}

/// Whether [endpoint] opens in a terminal tab (Telnet, serial).
bool opensInTerminal(Endpoint endpoint) => endpoint.descriptor?.supports(ProtocolFeature.terminal) ?? false;

/// Why [endpoint] cannot open in a terminal on this device, or null when it
/// can.
String? terminalBlockedReason(WidgetRef ref, Endpoint endpoint) {
  if (!opensInTerminal(endpoint)) return null;
  if (endpoint.protocol == ProtocolRegistry.serial.id && ref.read(serialDriverProvider) == null) {
    return 'Serial ports cannot be opened on this device.';
  }
  return null;
}

/// Opens a Telnet or serial endpoint in a new terminal tab (the shell
/// switches to the terminals) and records it.
Future<void> openEndpointInTerminal(BuildContext context, WidgetRef ref, Endpoint endpoint) async {
  await guarded(context, () async {
    final blocked = terminalBlockedReason(ref, endpoint);
    if (blocked != null) throw AppException(FailureKind.unsupported, blocked);
    ref.read(workspaceProvider.notifier).openEndpoint(endpoint);
    await ref.read(endpointServiceProvider).openedTerminal(endpoint);
  });
}

Future<void> deleteEndpoint(BuildContext context, WidgetRef ref, Endpoint endpoint) async {
  final pinned = endpoint.http.pinnedCertificate != null;
  final ok = await confirmDialog(
    context,
    title: 'Delete "${endpoint.name}"?',
    message:
        'The endpoint${pinned ? ' and the certificate you trusted for it are' : ' is'} removed from this device. '
        'Its activity history stays.',
    confirmLabel: 'Delete',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  await guarded(context, () async {
    await ref.read(endpointServiceProvider).delete(endpoint);
    ref.read(checkResultsProvider.notifier).remove(CheckKey.endpoint(endpoint.id));
  });
}

List<MenuItem> endpointMenu(BuildContext context, WidgetRef ref, Endpoint endpoint) => [
  if (opensInTerminal(endpoint))
    MenuButton(
      leading: const Icon(LucideIcons.squareTerminal, size: 14),
      enabled: terminalBlockedReason(ref, endpoint) == null,
      onPressed: (_) => openEndpointInTerminal(context, ref, endpoint),
      child: const Text('Open in terminal'),
    ),
  MenuButton(
    leading: const Icon(LucideIcons.pencil, size: 14),
    onPressed: (_) => showEndpointEditor(context, ref, existing: endpoint),
    child: const Text('Edit…'),
  ),
  MenuButton(
    leading: const Icon(LucideIcons.clipboard, size: 14),
    onPressed: (_) async {
      await Clipboard.setData(
        ClipboardData(text: endpoint.protocol == ProtocolRegistry.serial.id ? endpoint.host : endpoint.uri.toString()),
      );
      if (context.mounted) showSuccess(context, 'Address copied');
    },
    child: const Text('Copy address'),
  ),
  if (endpoint.http.pinnedCertificate != null)
    MenuButton(
      leading: const Icon(LucideIcons.shieldOff, size: 14),
      onPressed: (_) => forgetCertificate(context, ref, endpoint),
      child: const Text('Stop trusting its certificate…'),
    ),
  const MenuDivider(),
  MenuButton(
    leading: const Icon(LucideIcons.trash2, size: 14),
    onPressed: (_) => deleteEndpoint(context, ref, endpoint),
    child: const Text('Delete…'),
  ),
];

/// The latest check of [endpoint] in full, kept up to date while open.
Future<void> showEndpointCheck(BuildContext context, Endpoint endpoint) => showAppDialog<void>(
  context,
  (ctx) => Consumer(
    builder: (ctx, ref, _) {
      final key = CheckKey.endpoint(endpoint.id);
      final result = ref.watch(checkResultsProvider)[key];
      final running = ref.watch(runningChecksProvider).contains(key);
      // Re-read the endpoint: trusting a certificate changes it.
      final current =
          (ref.watch(endpointsProvider).value ?? const <Endpoint>[]).where((e) => e.id == endpoint.id).firstOrNull ??
          endpoint;
      return AppDialog(
        title: current.name,
        subtitle: current.uri.toString(),
        width: 600,
        actions: [
          OutlineButton(
            onPressed: running ? null : () => guarded(ctx, () => checkEndpoint(ref, current)),
            child: Text(running ? 'Checking…' : 'Check again'),
          ),
          PrimaryButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
        ],
        child: result == null
            ? const Text('Not checked yet.').small().muted()
            : CheckResultView(
                result: result,
                host: current.host,
                onReviewCertificate: result.certificate == null
                    ? null
                    : () => reviewCertificate(ctx, ref, current, result.certificate!),
              ),
      );
    },
  ),
);
