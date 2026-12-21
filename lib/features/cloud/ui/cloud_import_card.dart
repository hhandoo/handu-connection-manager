import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/capabilities.dart';
import '../../../shared/widgets/common.dart';
import '../cloud_models.dart';
import '../cloud_providers.dart';
import 'cloud_import_dialog.dart';

/// Settings → Integrations → Cloud import: which cloud tools were found,
/// and the way into the import.
class CloudImportCard extends ConsumerWidget {
  const CloudImportCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final android = ref.watch(capabilityRegistryProvider).os == HostOs.android;
    final service = ref.watch(cloudImportServiceProvider);
    final theme = Theme.of(context);
    if (android) {
      return const SectionCard(
        title: 'Cloud import',
        child: Text('The cloud command-line tools do not run on Android. Import on a desktop computer instead.'),
      );
    }
    final found = [
      for (final p in CloudProvider.values)
        if (service.locate(p).found) p,
    ];
    return SectionCard(
      title: 'Cloud import',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Lists your servers through the aws, doctl or az tool you have signed in to, and saves the ones you choose '
            'as connections. The app runs read-only commands only when you ask, stores no cloud keys and keeps no '
            'account id.',
          ).xSmall().muted(),
          const SizedBox(height: Space.sm),
          for (final (i, p) in CloudProvider.values.indexed) ...[
            if (i > 0) Divider(color: theme.colorScheme.border),
            SettingRow(
              title: p.label,
              description: service.locate(p).found
                  ? '${p.tool.program} is installed. Sign in with: ${p.loginCommand('')}'
                  : '${p.tool.program} was not found.',
              control: OutlineButton(
                size: ButtonSize.small,
                onPressed: service.locate(p).found ? () => showCloudImport(context, provider: p) : null,
                child: const Text('Import servers…'),
              ),
            ),
          ],
          if (found.isEmpty) ...[
            const SizedBox(height: Space.xs),
            const Text('Install the AWS CLI, doctl or the Azure CLI and sign in to it, or set its path above.')
                .xSmall()
                .muted(),
          ],
        ],
      ),
    );
  }
}
