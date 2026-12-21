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

/// Saved web services: check that they answer, and open them.
class EndpointsPage extends ConsumerWidget {
  const EndpointsPage({super.key});

  /// How many checks "Check all" runs at once.
  static const _parallelChecks = 4;

  Future<void> _checkAll(BuildContext context, WidgetRef ref, List<Endpoint> endpoints) async {
    final queue = [...endpoints];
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
      _ when endpoints.isEmpty => EmptyState(
        icon: LucideIcons.globe,
        title: 'No endpoints yet',
        message:
            'Add a web service, such as an admin page, a dashboard or a health URL, to check that it '
            'answers and open it in your browser.',
        action: PrimaryButton(
          leading: const Icon(LucideIcons.plus, size: 14),
          onPressed: () => showEndpointEditor(context, ref),
          child: const Text('Add endpoint'),
        ),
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
          subtitle: 'Web services you check and open from here. Checked only when you ask.',
          actions: [
            if (endpoints.length > 1)
              OutlineButton(
                leading: const Icon(LucideIcons.refreshCw, size: 14),
                onPressed: anyRunning ? null : () => _checkAll(context, ref, endpoints),
                child: const Text('Check all'),
              ),
            if (endpoints.isNotEmpty)
              PrimaryButton(
                leading: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => showEndpointEditor(context, ref),
                child: const Text('Add endpoint'),
              ),
          ],
        ),
        Expanded(child: body),
      ],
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
                  secure ? LucideIcons.globeLock : LucideIcons.globe,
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
                          if (!secure) const Pill(label: 'Not encrypted', color: StatusColors.warning),
                          if (e.http.pinnedCertificate != null)
                            const Pill(label: 'Trusted certificate', color: StatusColors.info),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        e.uri.toString(),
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
