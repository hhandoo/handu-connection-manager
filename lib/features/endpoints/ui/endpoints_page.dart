import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/protocols/check_result.dart';
import '../../../domain/protocols/protocol.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../protocols/protocol_providers.dart';
import '../../protocols/ui/check_views.dart';
import 'endpoint_actions.dart';
import 'endpoint_editor.dart';
import '../../terminal/workspace_controller.dart';

/// Saved web services: check that they answer, and open them.
class EndpointsPage extends ConsumerWidget {
  const EndpointsPage({super.key});

  /// How many checks "Check all" runs at once.
  static const _parallelChecks = 4;

  Future<void> _checkAll(BuildContext context, WidgetRef ref, List<Endpoint> endpoints) async {
    final queue = [...endpoints.where((e) => e.descriptor?.supports(ProtocolFeature.check) ?? false)];
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        await checkEndpoint(ref, queue.removeAt(0));
      }
    }

    await guarded(context, () => Future.wait([for (var i = 0; i < _parallelChecks; i++) worker()]));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(endpointsProvider);
    final endpoints = async.value ?? const <Endpoint>[];
    final phone = Layout.isPhone(context);
    final running = ref.watch(runningChecksProvider);
    final anyRunning = endpoints.any((e) => running.contains(CheckKey.endpoint(e.id)));

    final body = switch (async) {
      AsyncError(:final error) => Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: ErrorPanel(message: 'Could not read the endpoints.', hint: '$error'),
      ),
      _ when async.isLoading && endpoints.isEmpty => const SkeletonList(),
      _ when endpoints.isEmpty => const EmptyState(
        icon: LucideIcons.globe,
        title: 'No endpoints yet',
        message:
            'Add a web service, such as an admin page, a dashboard or a health URL, to check that it '
            'answers and open it in your browser. Add a Telnet or serial connection to open an older '
            'device in a terminal.',
        action: const AddEndpointButton(),
      ),
      _ => ListView.separated(
        padding: EdgeInsets.all(phone ? Space.lg : Space.xl),
        itemCount: endpoints.length,
        separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
        itemBuilder: (context, i) => Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: _EndpointCard(endpoint: endpoints[i]),
          ),
        ),
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Endpoints',
          subtitle: 'Web services to check and open, and Telnet and serial lines to open in a terminal. Checked only when you ask.',
          actions: [
            if (endpoints.where((e) => e.descriptor?.supports(ProtocolFeature.check) ?? false).length > 1)
              OutlineButton(
                leading: const Icon(LucideIcons.refreshCw, size: 14),
                onPressed: anyRunning ? null : () => _checkAll(context, ref, endpoints),
                child: const Text('Check all'),
              ),
            if (endpoints.isNotEmpty) const AddEndpointButton(),
          ],
        ),
        Expanded(child: body),
      ],
    );
  }
}

/// "Add endpoint", with a choice of a web service, a Telnet connection or
/// a serial connection (where this device can open serial ports).
class AddEndpointButton extends ConsumerWidget {
  const AddEndpointButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final serial = ref.watch(serialDriverProvider) != null;
    return PrimaryButton(
      leading: const Icon(LucideIcons.plus, size: 14),
      trailing: const Icon(LucideIcons.chevronDown, size: 14),
      onPressed: () => showDropdown<void>(
        context: context,
        builder: (ctx) => DropdownMenu(
          children: [
            MenuButton(
              leading: const Icon(LucideIcons.globe, size: 14),
              onPressed: (_) => showEndpointEditor(context, ref),
              child: const Text('Web service (HTTP, HTTPS)'),
            ),
            MenuButton(
              leading: const Icon(LucideIcons.terminal, size: 14),
              onPressed: (_) => showEndpointEditor(context, ref, protocol: ProtocolRegistry.telnet.id),
              child: const Text('Telnet connection'),
            ),
            if (serial)
              MenuButton(
                leading: const Icon(LucideIcons.cable, size: 14),
                onPressed: (_) => showEndpointEditor(context, ref, protocol: ProtocolRegistry.serial.id),
                child: const Text('Serial connection'),
              ),
          ],
        ),
      ),
      child: const Text('Add endpoint'),
    );
  }
}

class _EndpointCard extends ConsumerWidget {
  const _EndpointCard({required this.endpoint});
  final Endpoint endpoint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = endpoint;
    final theme = Theme.of(context);
    final key = CheckKey.endpoint(e.id);
    final result = ref.watch(checkResultsProvider)[key];
    final running = ref.watch(runningChecksProvider).contains(key);
    final secure = e.descriptor?.encrypted ?? false;
    final certificate = result?.certificate;
    final refused = certificate != null && !certificate.trust.accepted;
    final serial = e.protocol == ProtocolRegistry.serial.id;
    final checkable = e.descriptor?.supports(ProtocolFeature.check) ?? false;
    final blocked = terminalBlockedReason(ref, e);

    return ContextMenu(
      items: endpointMenu(context, ref, e),
      child: SurfaceCard(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  switch (e.protocol) {
                    'telnet' => LucideIcons.terminal,
                    'serial' => LucideIcons.cable,
                    _ => secure ? LucideIcons.globeLock : LucideIcons.globe,
                  },
                  size: 18,
                  color: theme.colorScheme.mutedForeground,
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: Space.sm,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(e.name, overflow: TextOverflow.ellipsis).small().semiBold(),
                          if (e.protocol != 'http' && e.protocol != 'https')
                            Pill(label: e.descriptor?.label ?? e.protocol, color: StatusColors.info),
                          if (!secure && !serial) const Pill(label: 'Not encrypted', color: StatusColors.warning),
                          if (e.viaConnectionId != null || (e.protocol == 'telnet' && e.telnet.throughSsh))
                            const Pill(label: 'Through SSH', color: StatusColors.info),
                          if (e.http.pinnedCertificate != null)
                            const Pill(label: 'Trusted certificate', color: StatusColors.info),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        serial ? '${e.host}  ·  ${e.serial.summary}' : e.uri.toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: monoFont,
                          package: monoPackage,
                          fontSize: 11.5,
                          color: theme.colorScheme.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
                if (opensInTerminal(e))
                  IconAction(
                    icon: LucideIcons.squareTerminal,
                    tooltip: blocked ?? 'Open "${e.name}" in a terminal',
                    onPressed: blocked == null ? () => openEndpointInTerminal(context, ref, e) : null,
                  ),
                if (checkable)
                  IconAction(
                    icon: LucideIcons.radar,
                    tooltip: 'Check "${e.name}"',
                    onPressed: running ? null : () => guarded(context, () => checkEndpoint(ref, e)),
                  ),
                if (e.descriptor?.supports(ProtocolFeature.openExternally) ?? false)
                  IconAction(
                    icon: LucideIcons.externalLink,
                    tooltip: 'Open "${e.name}" in the browser',
                    onPressed: () => openEndpoint(context, ref, e),
                  ),
                MenuIconButton(items: () => endpointMenu(context, ref, e)),
              ],
            ),
            if (checkable) ...[
              const SizedBox(height: Space.sm),
              Row(
                children: [
                  Expanded(
                    child: CheckSummaryLine(result: result, running: running),
                  ),
                  if (result != null && !running)
                    GhostButton(
                      size: ButtonSize.small,
                      density: ButtonDensity.compact,
                      onPressed: () => showEndpointCheck(context, e),
                      child: const Text('Details'),
                    ),
                ],
              ),
            ],
            if (refused && !running) ...[
              const SizedBox(height: Space.sm),
              NoticePanel(
                tone: NoticeTone.warning,
                message: certificate.trust == CertificateTrust.changed
                    ? 'The certificate changed since you trusted it.'
                    : 'Its certificate is not trusted by this device.',
                action: OutlineButton(
                  size: ButtonSize.small,
                  onPressed: () => reviewCertificate(context, ref, e, certificate),
                  child: const Text('Review…'),
                ),
              ),
            ],
            if (e.description.isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              Text(e.description, maxLines: 3, overflow: TextOverflow.ellipsis).xSmall().muted(),
            ],
          ],
        ),
      ),
    );
  }
}
