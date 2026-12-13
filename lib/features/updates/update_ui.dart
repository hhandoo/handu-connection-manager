import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/configuration/app_identity.dart';
import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../../shared/widgets/common.dart';
import 'update_model.dart';
import 'update_providers.dart';
import 'update_service.dart';

/// Opens the release page in the browser.
Future<void> openReleasePage(BuildContext context, ReleaseInfo? release) => guarded(context, () async {
  final url = release?.page ?? Uri.parse(AppIdentity.releasesUrl);
  if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
    throw StateError('No browser opened $url');
  }
});

/// Starts the update and, when the new version is being put in place,
/// closes this one.
Future<void> runUpdate(BuildContext context, WidgetRef ref) async {
  final controller = ref.read(updateProvider.notifier);
  final outcome = await controller.install();
  if (!context.mounted) return;
  switch (outcome) {
    case InstallOutcome.closeApp:
      showInfo(context, 'Closing to finish the update. The new version starts by itself.');
      await Future<void>.delayed(const Duration(seconds: 2));
      await controller.closeForUpdate();
    case InstallOutcome.needsPermission:
      showInfo(context, 'Allow this app to install apps, then come back and press Update again.');
    case InstallOutcome.handedOver:
      showInfo(context, 'Confirm the update in the Android installer.');
    case null:
      final error = ref.read(updateProvider).error;
      if (error != null) showError(context, error, title: 'Update failed');
  }
}

/// A strip above the page when a newer version is out.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(updateProvider);
    final release = s.release;
    final busy = s.phase == UpdatePhase.downloading || s.phase == UpdatePhase.installing;
    if (release == null || !(s.phase == UpdatePhase.available || busy)) return const SizedBox.shrink();
    final canInstall = ref.read(updateProvider.notifier).installKind.canInstall;
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Update',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
        decoration: BoxDecoration(
          color: StatusColors.info.withValues(alpha: 0.10),
          border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.md,
          runSpacing: Space.xs,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.download, size: 16, color: StatusColors.info),
                const SizedBox(width: Space.sm),
                Text(switch (s.phase) {
                  UpdatePhase.downloading =>
                    'Downloading version ${release.version}… ${formatPercent(s.progress * 100)}',
                  UpdatePhase.installing => 'Installing version ${release.version}…',
                  _ => 'Version ${release.version} is available.',
                }).small().semiBold(),
              ],
            ),
            if (!busy) ...[
              PrimaryButton(
                size: ButtonSize.small,
                onPressed: canInstall ? () => runUpdate(context, ref) : () => openReleasePage(context, release),
                child: Text(canInstall ? 'Update now' : 'Download'),
              ),
              GhostButton(
                size: ButtonSize.small,
                onPressed: () => openReleasePage(context, release),
                child: const Text("What's new"),
              ),
              GhostButton(
                size: ButtonSize.small,
                onPressed: ref.read(updateProvider.notifier).later,
                child: const Text('Later'),
              ),
              GhostButton(
                size: ButtonSize.small,
                onPressed: ref.read(updateProvider.notifier).skip,
                child: const Text('Skip this version'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Settings → About: the automatic check, and checking now.
class UpdateSection extends ConsumerWidget {
  const UpdateSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final s = ref.watch(updateProvider);
    final controller = ref.read(updateProvider.notifier);
    final release = s.release;
    final status = switch (s.phase) {
      UpdatePhase.checking => 'Checking…',
      UpdatePhase.upToDate => 'This is the latest version.',
      UpdatePhase.available => 'Version ${release?.version} is available.',
      UpdatePhase.downloading => 'Downloading… ${formatPercent(s.progress * 100)}',
      UpdatePhase.installing => 'Installing…',
      UpdatePhase.failed => s.error?.message ?? 'The check failed.',
      UpdatePhase.idle =>
        settings.lastUpdateCheckMs == 0
            ? 'Not checked yet.'
            : 'Last checked ${formatRelative(DateTime.fromMillisecondsSinceEpoch(settings.lastUpdateCheckMs))}.',
    };
    return SectionCard(
      title: 'Updates',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingRow(
            title: 'Check for new versions',
            description:
                'About once a day, asks GitHub for the latest release of this app. '
                'Nothing is downloaded or installed until you choose to update.',
            control: Switch(
              value: settings.checkForUpdates,
              onChanged: (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(checkForUpdates: v)),
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(status).small().muted(),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              OutlineButton(
                size: ButtonSize.small,
                leading: const Icon(LucideIcons.refreshCw, size: 14),
                onPressed: s.phase == UpdatePhase.checking ? null : controller.check,
                child: const Text('Check now'),
              ),
              if (s.phase == UpdatePhase.available && release != null)
                PrimaryButton(
                  size: ButtonSize.small,
                  onPressed: controller.installKind.canInstall
                      ? () => runUpdate(context, ref)
                      : () => openReleasePage(context, release),
                  child: Text(controller.installKind.canInstall ? 'Update now' : 'Download'),
                ),
            ],
          ),
          if (!controller.installKind.canInstall) ...[
            const SizedBox(height: Space.sm),
            const Text(
              'This copy was not installed from a release package, so it cannot replace itself: '
              'new versions are downloaded from the release page.',
            ).xSmall().muted(),
          ],
        ],
      ),
    );
  }
}
