import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/configuration/app_identity.dart';
import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utilities/format.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../../shared/widgets/common.dart';
import 'release_notes.dart';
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
  // Asked before anything starts: once the installer runs, the app closes
  // whatever is answered.
  if (controller.installKind != InstallKind.androidApk && !await _closeForUpdate(context, ref)) return;
  if (!context.mounted) return;
  final outcome = await controller.install();
  if (!context.mounted) return;
  switch (outcome) {
    case InstallOutcome.closeApp:
      showInfo(context, 'Closing to finish the update. The new version starts by itself.');
      await Future<void>.delayed(const Duration(seconds: 2));
      await controller.closeForUpdate();
    case InstallOutcome.needsPermission:
      showInfo(context, 'Allow this app to install apps, then come back and press Install update again.');
    case InstallOutcome.handedOver:
      showInfo(context, 'Confirm the update in the Android installer.');
    case null:
      final error = ref.read(updateProvider).error;
      if (error != null) showError(context, error, title: 'Update failed');
  }
}

/// Whether the app may close for the update: asked only while connections,
/// transfers or tunnels are open, since closing ends them all.
Future<bool> _closeForUpdate(BuildContext context, WidgetRef ref) async {
  final open = [
    (ref.read(connectionManagerProvider).active.length, 'connection', 'connections'),
    (ref.read(transferQueueProvider).activeCount, 'transfer', 'transfers'),
    (ref.read(forwardingServiceProvider).activeCount, 'tunnel', 'tunnels'),
  ].where((e) => e.$1 > 0).map((e) => '${e.$1} ${e.$1 == 1 ? e.$2 : e.$3}').toList();
  if (open.isEmpty) return true;
  final what = open.length == 1 ? open.single : '${open.sublist(0, open.length - 1).join(', ')} and ${open.last}';
  return confirmDialog(
    context,
    title: 'Close ${AppIdentity.name} to update?',
    message:
        '${AppIdentity.name} downloads the update, then closes by itself to install it and starts again. '
        '$what will end, and so will any opened while it downloads.',
    confirmLabel: 'Update and restart',
    destructive: true,
  );
}

/// A strip above the page when a newer version is out, or when the last
/// update could not be installed.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(updateProvider);
    if (s.lastInstallFailed) return _FailedInstall(UpdateController.installFailure.message);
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
                Text.rich(
                  _withVersion(switch (s.phase) {
                    UpdatePhase.downloading => (
                      'Downloading version ',
                      release.version,
                      '… ${formatPercent(s.progress * 100)}',
                    ),
                    UpdatePhase.installing => ('Installing version ', release.version, '…'),
                    _ => ('Version ', release.version, ' is available.'),
                  }),
                ).small().semiBold(),
              ],
            ),
            if (!busy) ...[
              PrimaryButton(
                size: ButtonSize.small,
                onPressed: canInstall ? () => runUpdate(context, ref) : () => openReleasePage(context, release),
                child: Text(_updateLabel(canInstall: canInstall)),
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

/// The update was to be put in place after the app closed, and was not.
class _FailedInstall extends ConsumerWidget {
  const _FailedInstall(this.message);
  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Update',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
        decoration: BoxDecoration(
          color: StatusColors.staging.withValues(alpha: 0.10),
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
                const Icon(LucideIcons.triangleAlert, size: 16, color: StatusColors.staging),
                const SizedBox(width: Space.sm),
                Flexible(child: Text(message).small().semiBold()),
              ],
            ),
            PrimaryButton(
              size: ButtonSize.small,
              onPressed: () => openReleasePage(context, null),
              child: const Text('Download update'),
            ),
            GhostButton(
              size: ButtonSize.small,
              onPressed: ref.read(updateProvider.notifier).dismissFailure,
              child: const Text('Dismiss'),
            ),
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
      UpdatePhase.failed => s.error?.message ?? 'The check failed. Check the network and try again.',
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
                'About once a day, asks GitHub for the latest release. '
                'Nothing is downloaded or installed until you choose to.',
            control: Switch(
              value: settings.checkForUpdates,
              onChanged: (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(checkForUpdates: v)),
            ),
          ),
          const SizedBox(height: Space.xs),
          Semantics(liveRegion: true, child: Text(status).small().muted()),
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
                  child: Text(_updateLabel(canInstall: controller.installKind.canInstall)),
                ),
            ],
          ),
          if (!controller.installKind.canInstall) ...[
            const SizedBox(height: Space.sm),
            const Text(
              'This copy was not installed from a release package, so it cannot replace itself. '
              'Download new versions from the release page.',
            ).xSmall().muted(),
          ],
        ],
      ),
    );
  }
}

/// What the primary update button does: put the new version in place and
/// restart, or, for a copy that cannot replace itself, fetch it from the
/// release page.
String _updateLabel({required bool canInstall}) => canInstall ? 'Install update' : 'Download update';

/// [parts] as text with the version number in mono.
TextSpan _withVersion((String, Object, String) parts) => TextSpan(
  children: [
    TextSpan(text: parts.$1),
    TextSpan(
      text: '${parts.$2}',
      style: const TextStyle(fontFamily: monoFont),
    ),
    TextSpan(text: parts.$3),
  ],
);

/// The newest releases from GitHub, read when the About page opens. Only
/// the request itself is sent, as for the update check.
final releaseNotesProvider = FutureProvider.autoDispose<List<ReleaseInfo>>(
  (ref) => ref.watch(releaseSourceProvider).recent(),
);

/// What each recent release changed, from its GitHub release page, without
/// the screenshots and download tables there. With update checks turned
/// off, GitHub is asked only when the user says so.
class ReleaseNotesSection extends ConsumerStatefulWidget {
  const ReleaseNotesSection({super.key});

  @override
  ConsumerState<ReleaseNotesSection> createState() => _ReleaseNotesSectionState();
}

class _ReleaseNotesSectionState extends ConsumerState<ReleaseNotesSection> {
  bool _asked = false;

  @override
  Widget build(BuildContext context) {
    final allowed = _asked || ref.watch(settingsProvider.select((s) => s.checkForUpdates));
    if (!allowed) {
      return SectionCard(
        title: "What's new",
        child: Row(
          children: [
            Expanded(
              child: const Text('Update checks are off, so nothing is read from GitHub by itself.').small().muted(),
            ),
            const SizedBox(width: Space.sm),
            OutlineButton(
              size: ButtonSize.small,
              onPressed: () => setState(() => _asked = true),
              child: const Text('Show release notes'),
            ),
          ],
        ),
      );
    }
    final notes = ref.watch(releaseNotesProvider);
    final running = AppVersion.tryParse(ref.watch(startupInfoProvider.select((i) => i.version)));
    return SectionCard(
      title: "What's new",
      trailing: GhostButton(
        size: ButtonSize.small,
        onPressed: () => openReleasePage(context, null),
        child: const Text('All releases'),
      ),
      child: switch (notes) {
        AsyncData(:final value) when value.isEmpty => const Text('No release notes yet.').small().muted(),
        AsyncData(:final value) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, release) in value.indexed) ...[
              if (i > 0) const Divider(height: Space.xl),
              _ReleaseNotes(release: release, installed: release.version == running),
            ],
          ],
        ),
        AsyncError(:final error) => Row(
          children: [
            Expanded(
              child: Text(
                'The release notes could not be read. ${error is AppException ? '${error.message} ' : ''}'
                        'Check the network and try again.'
                    .trim(),
              ).small().muted(),
            ),
            const SizedBox(width: Space.sm),
            OutlineButton(
              size: ButtonSize.small,
              onPressed: () => ref.invalidate(releaseNotesProvider),
              child: const Text('Try again'),
            ),
          ],
        ),
        _ => const Row(
          children: [
            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(size: 16)),
            SizedBox(width: Space.sm),
            Text('Reading the release notes from GitHub…'),
          ],
        ),
      },
    );
  }
}

class _ReleaseNotes extends StatelessWidget {
  const _ReleaseNotes({required this.release, required this.installed});
  final ReleaseInfo release;
  final bool installed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lines = releaseNoteLines(release.notes);
    final date = release.publishedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('v${release.version}', style: const TextStyle(fontFamily: monoFont)).semiBold(),
            if (date != null) Text(formatDateTime(date).split(' ').first).xSmall().muted(),
            if (installed) const SecondaryBadge(child: Text('Installed')),
          ],
        ),
        const SizedBox(height: Space.xs),
        if (lines.isEmpty) const Text('No notes for this release.').small().muted(),
        for (final l in lines)
          switch (l.kind) {
            NoteKind.heading => Padding(
              padding: const EdgeInsets.only(top: Space.sm, bottom: 2),
              child: Text(l.text).small().semiBold(),
            ),
            NoteKind.bullet => Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•', style: TextStyle(color: theme.colorScheme.mutedForeground)).small(),
                  const SizedBox(width: Space.sm),
                  Expanded(child: Text(l.text).small()),
                ],
              ),
            ),
            NoteKind.text => Padding(padding: const EdgeInsets.only(top: 2), child: Text(l.text).small()),
          },
      ],
    );
  }
}
