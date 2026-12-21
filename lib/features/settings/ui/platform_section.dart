import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/capabilities.dart';
import '../../../shared/widgets/common.dart';

/// Settings → Platform support: what works on this computer and why the
/// rest does not.
class PlatformSupportSection extends ConsumerStatefulWidget {
  const PlatformSupportSection({super.key});

  @override
  ConsumerState<PlatformSupportSection> createState() => _PlatformSupportSectionState();
}

class _PlatformSupportSectionState extends ConsumerState<PlatformSupportSection> {
  late List<CapabilityStatus> _statuses = ref.read(capabilityRegistryProvider).all();

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(capabilityRegistryProvider);
    // A tool path saved in Settings → Integrations changes the answers.
    ref.listen(capabilityRegistryProvider, (_, next) => setState(() => _statuses = next.all()));
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Platform support').large().semiBold(),
              Text(
                'What works on ${registry.os.label}, and what a feature needs. Programs are found by '
                'looking through PATH; nothing is run or downloaded.',
              ).small().muted(),
            ],
          ),
        ),
        SectionCard(
          title: 'Features',
          trailing: OutlineButton(
            size: ButtonSize.small,
            onPressed: () => setState(
              () => _statuses = CapabilityRegistry(
                os: registry.os,
                toolPaths: ref.read(settingsProvider).toolPaths,
              ).all(),
            ),
            child: const Text('Check again'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, s) in _statuses.indexed) ...[
                if (i > 0) Divider(color: theme.colorScheme.border),
                _CapabilityRow(status: s),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CapabilityRow extends StatelessWidget {
  const _CapabilityRow({required this.status});
  final CapabilityStatus status;

  static (String, Color) look(SupportLevel level) => switch (level) {
    SupportLevel.available => ('Available', StatusColors.success),
    SupportLevel.limited => ('Limited', StatusColors.warning),
    SupportLevel.needsTool => ('Needs a program', StatusColors.warning),
    SupportLevel.unsupported => ('Not supported', StatusColors.danger),
    SupportLevel.planned => ('Not available yet', StatusColors.neutral),
  };

  @override
  Widget build(BuildContext context) {
    final (label, color) = look(status.level);
    return Semantics(
      label: '${status.capability.label}: $label. ${status.detail}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: StatusDot(color: color),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.xxs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(status.capability.label).small().semiBold(),
                      Pill(label: label, color: color),
                    ],
                  ),
                  const SizedBox(height: Space.xxs),
                  Text(status.capability.description).xSmall().muted(),
                  Text(status.detail).xSmall(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
