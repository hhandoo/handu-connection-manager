import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/platform/capabilities.dart';
import '../../shared/widgets/common.dart';
import 'launch_request.dart';

/// Settings → Integrations → Launch links: whether `--open` and
/// `handulink://` links may offer to open a saved connection.
class LaunchLinksCard extends ConsumerWidget {
  const LaunchLinksCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final os = ref.watch(capabilityRegistryProvider).os;
    final theme = Theme.of(context);
    void update(bool commandLine, bool v) => ref
        .read(settingsProvider.notifier)
        .update((x) => commandLine ? x.copyWith(launchLinksCommandLine: v) : x.copyWith(launchLinksUrls: v));
    final linksWork = os == HostOs.linux || os == HostOs.windows;
    return SectionCard(
      title: 'Launch links',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Another program, a script or a shortcut can ask the app to open one of your saved connections. '
            'A request names the connection only, never a host, password or command, and the app always asks '
            'you before opening it. The app lock comes first.',
          ).xSmall().muted(),
          const SizedBox(height: Space.sm),
          if (os != HostOs.android) ...[
            SettingRow(
              title: 'Command line',
              description:
                  'Start the app with --open <id or name>, or --open-sftp <id>. "Copy command line" in a '
                  'connection\'s menu gives the whole line.',
              control: Switch(value: s.launchLinksCommandLine, onChanged: (v) => update(true, v)),
            ),
            Divider(color: theme.colorScheme.border),
          ],
          SettingRow(
            title: 'handulink:// links',
            description: linksWork
                ? 'Links such as ${LaunchRequestParser.linkFor(LaunchKind.ssh, '<id>')}. The installed packages '
                      'register the link type; a bare AppImage or the Windows zip does not.'
                : 'Not available on this system yet: macOS and Android do not pass links to the app in this '
                      'release.',
            control: Switch(value: s.launchLinksUrls, onChanged: linksWork ? (v) => update(false, v) : null),
          ),
        ],
      ),
    );
  }
}
