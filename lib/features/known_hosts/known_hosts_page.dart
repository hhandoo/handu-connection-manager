import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
import '../../core/platform/platform_info.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../domain/services/known_hosts.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../../shared/files/user_files.dart';
import '../../shared/layout.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/responsive.dart';
import '../../shared/widgets/skeleton.dart';

class KnownHostsPage extends ConsumerStatefulWidget {
  const KnownHostsPage({super.key});
  @override
  ConsumerState<KnownHostsPage> createState() => _KnownHostsPageState();
}

class _KnownHostsPageState extends ConsumerState<KnownHostsPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final defaultFile = p.join(PlatformInfo.defaultSshDirectory, 'known_hosts');
    String? path;
    if (File(defaultFile).existsSync()) {
      // Cancel, the close button and a click outside all back out; only
      // "Choose another file…" opens the file picker.
      final choice = await showAppDialog<_ImportSource>(
        context,
        (ctx) => AppDialog(
          title: 'Import known hosts',
          icon: LucideIcons.download,
          width: 480,
          actions: [
            OutlineButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            if (!Layout.isPhone(ctx)) const Spacer(),
            OutlineButton(
              onPressed: () => Navigator.of(ctx).pop(_ImportSource.other),
              child: const Text('Choose another file…'),
            ),
            PrimaryButton(onPressed: () => Navigator.of(ctx).pop(_ImportSource.standard), child: const Text('Import')),
          ],
          child: Text('Import the host keys trusted in $defaultFile?').small(),
        ),
      );
      if (choice == null) return;
      path = choice == _ImportSource.standard ? defaultFile : null;
    }
    if (!mounted) return;
    try {
      final content = path != null
          ? await File(path).readAsString()
          : await withPickedFile(
              title: 'Select a known_hosts file',
              initialDirectory: PlatformInfo.defaultSshDirectory,
              read: (picked) => File(picked).readAsString(),
            );
      if (content == null || !mounted) return;
      final result = KnownHostsParser.parse(content);
      final existing = await ref.read(knownHostRepositoryProvider).getAll();
      final seen = {for (final e in existing) '${e.hostPattern}|${e.keyType}|${e.fingerprint}'};
      final fresh = result.entries.where((e) => seen.add('${e.hostPattern}|${e.keyType}|${e.fingerprint}')).toList();
      await ref.read(knownHostRepositoryProvider).addAll(fresh);
      if (!mounted) return;
      await showAppDialog<void>(
        context,
        (ctx) => AppDialog(
          title: 'Imported ${fresh.length} host key${fresh.length == 1 ? '' : 's'}',
          icon: LucideIcons.circleCheck,
          width: 560,
          actions: [PrimaryButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Done'))],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${result.entries.length - fresh.length} were already in the list.').small(),
              if (result.skipped.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                Text(
                  '${result.skipped.length == 1 ? '1 line' : '${result.skipped.length} lines'} could not be read and '
                  '${result.skipped.length == 1 ? 'was' : 'were'} skipped:',
                ).small().medium(),
                const SizedBox(height: Space.xs),
                for (final s in result.skipped.take(20))
                  Text(
                    s,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: monoFont,
                      fontSize: TypeScale.chip,
                      color: Theme.of(ctx).colorScheme.mutedForeground,
                    ),
                  ),
              ],
            ],
          ),
        ),
      );
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Import failed');
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(knownHostsProvider);
    final all = async.value ?? const <KnownHost>[];
    final q = _search.text.trim().toLowerCase();
    final list = all.where((h) {
      if (q.isEmpty) return true;
      if (h.hostPattern.toLowerCase().contains(q) || h.fingerprint.toLowerCase().contains(q) || h.keyType.contains(q)) {
        return true;
      }
      // Hashed entries: test the query as a host name.
      return h.hostPattern.startsWith('|1|') && KnownHostsMatcher.matches(h.hostPattern, q, 22);
    }).toList()..sort((a, b) => (b.lastSeenAt ?? b.createdAt).compareTo(a.lastSeenAt ?? a.createdAt));
    final theme = Theme.of(context);
    final policy = ref.watch(settingsProvider.select((s) => s.hostKeyPolicy));
    final side = Layout.isPhone(context) ? Space.lg : Space.xl;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Known hosts',
          subtitle: 'Host keys you have trusted. ${policy.label}.',
          actions: [
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.download, size: 14),
              onPressed: _import,
              child: const Text('Import known_hosts'),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(side, Space.md, side, Space.sm),
          child: TextField(
            controller: _search,
            placeholder: const Text('Search host, fingerprint or key type'),
            features: const [InputFeature.leading(Icon(LucideIcons.search, size: 14))],
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: async.hasError
              // Not the empty state: that would say no host is trusted and
              // invite an import of keys that are already there.
              ? Padding(
                  padding: EdgeInsets.fromLTRB(side, Space.md, side, 0),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ErrorPanel(
                      message: 'Could not read the trusted host keys.',
                      hint: AppException.from(async.error!).message,
                      onRetry: () => ref.invalidate(knownHostsProvider),
                    ),
                  ),
                )
              : async.isLoading && all.isEmpty
              ? const SkeletonList()
              : list.isEmpty
              ? EmptyState(
                  icon: LucideIcons.fingerprint,
                  title: all.isEmpty ? 'No trusted hosts yet' : 'Nothing matches',
                  message: all.isEmpty
                      ? 'A host key is added when you trust it on the first connection. You can also import the keys '
                            'OpenSSH already trusts.'
                      : 'Try a host name, part of a fingerprint or a key type.',
                  action: all.isEmpty
                      ? OutlineButton(onPressed: _import, child: const Text('Import known_hosts'))
                      : null,
                )
              : ListView.builder(
                  padding: EdgeInsets.fromLTRB(side, 0, side, Space.xl),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final h = list[i];
                    final hashed = h.hostPattern.startsWith('|1|');
                    return Container(
                      padding: const EdgeInsets.symmetric(vertical: Space.md),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
                      ),
                      child: ActionRow(
                        actions: [
                          Text(
                            h.lastSeenAt == null
                                ? 'Added ${formatRelative(h.createdAt)}'
                                : 'Last seen ${formatRelative(h.lastSeenAt!)}',
                          ).xSmall().muted(),
                          const SizedBox(width: Space.sm),
                          IconAction(
                            icon: LucideIcons.copy,
                            tooltip: 'Copy fingerprint',
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: h.fingerprint));
                              if (context.mounted) showSuccess(context, 'Fingerprint copied');
                            },
                          ),
                          IconAction(
                            icon: LucideIcons.trash2,
                            tooltip: 'Remove trusted key',
                            onPressed: () async {
                              final ok = await confirmDialog(
                                context,
                                title: 'Remove this trusted key?',
                                message:
                                    'The next connection to ${hashed ? 'this host' : h.hostPattern} will ask you to verify '
                                    'its ${h.keyType} key again.',
                                confirmLabel: 'Remove',
                                destructive: true,
                              );
                              if (ok && context.mounted) {
                                await guarded(context, () => ref.read(knownHostRepositoryProvider).delete(h.id));
                              }
                            },
                          ),
                        ],
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                h.revoked ? LucideIcons.shieldOff : LucideIcons.shieldCheck,
                                size: 15,
                                color: h.revoked
                                    ? AppTheme.destructiveText(context)
                                    : theme.colorScheme.mutedForeground,
                              ),
                            ),
                            const SizedBox(width: Space.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TitleWithPills(
                                    title: Text(
                                      hashed ? 'Hashed host entry' : h.hostPattern,
                                      overflow: TextOverflow.ellipsis,
                                      style: hashed
                                          ? const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)
                                          : const TextStyle(
                                              fontFamily: monoFont,
                                              fontSize: TypeScale.body,
                                              fontWeight: FontWeight.w500,
                                            ),
                                    ),
                                    pills: [
                                      Pill(label: h.keyType),
                                      if (h.revoked) const Pill(label: 'Revoked', color: StatusColors.error),
                                      if (h.source == KnownHostSource.imported) const Pill(label: 'Imported'),
                                    ],
                                  ),
                                  const SizedBox(height: Space.xxs),
                                  SelectableText(
                                    h.fingerprint,
                                    style: TextStyle(
                                      fontFamily: monoFont,
                                      fontSize: 12,
                                      color: theme.colorScheme.mutedForeground,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// Where the known_hosts import reads from.
enum _ImportSource { standard, other }
