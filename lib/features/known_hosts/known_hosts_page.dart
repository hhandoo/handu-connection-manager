import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/platform/platform_info.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../domain/services/known_hosts.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../../shared/files/user_files.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/responsive.dart';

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
      final useDefault = await confirmDialog(
        context,
        title: 'Import known hosts',
        message: 'Import trusted host keys from $defaultFile?\n\nChoose "Other file…" to pick a different file.',
        confirmLabel: 'Import',
      );
      path = useDefault ? defaultFile : null;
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
              Text('${result.entries.length - fresh.length} already present.').small(),
              if (result.skipped.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                Text('${result.skipped.length} line(s) skipped:').small().medium(),
                for (final s in result.skipped.take(20)) Text('• $s').xSmall().muted(),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Known hosts',
          subtitle: 'Host keys you have trusted. Policy: ${policy.label.toLowerCase()}.',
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
          padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, Space.sm),
          child: TextField(
            controller: _search,
            placeholder: const Text('Search host, fingerprint or key type'),
            features: const [InputFeature.leading(Icon(LucideIcons.search, size: 14))],
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? EmptyState(
                  icon: LucideIcons.fingerprint,
                  title: all.isEmpty ? 'No trusted hosts yet' : 'Nothing matches',
                  message: all.isEmpty
                      ? 'Host keys are added when you approve them on first connection, or imported from OpenSSH.'
                      : null,
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final h = list[i];
                    final hashed = h.hostPattern.startsWith('|1|');
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm + 2),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
                      ),
                      child: ActionRow(
                        actions: [
                          Text(
                            h.lastSeenAt == null
                                ? 'added ${formatRelative(h.createdAt)}'
                                : 'seen ${formatRelative(h.lastSeenAt!)}',
                          ).xSmall().muted(),
                          const SizedBox(width: Space.sm),
                          IconAction(
                            icon: LucideIcons.copy,
                            tooltip: 'Copy fingerprint',
                            onPressed: () => Clipboard.setData(ClipboardData(text: h.fingerprint)),
                          ),
                          IconAction(
                            icon: LucideIcons.trash2,
                            tooltip: 'Remove',
                            onPressed: () async {
                              final ok = await confirmDialog(
                                context,
                                title: 'Remove trusted key?',
                                message:
                                    'The next connection to ${hashed ? 'this host' : h.hostPattern} will ask you to verify its ${h.keyType} key again.',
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
                          children: [
                            Icon(
                              h.revoked ? LucideIcons.shieldOff : LucideIcons.shieldCheck,
                              size: 15,
                              color: h.revoked ? theme.colorScheme.destructive : StatusColors.online,
                            ),
                            const SizedBox(width: Space.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          hashed ? 'Hashed host entry' : h.hostPattern,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontFamily: monoFont,
                                            package: monoPackage,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: Space.sm),
                                      Pill(label: h.keyType),
                                      if (h.revoked) ...[
                                        const SizedBox(width: 4),
                                        Pill(label: 'revoked', color: theme.colorScheme.destructive),
                                      ],
                                      if (h.source == KnownHostSource.imported) ...[
                                        const SizedBox(width: 4),
                                        const Pill(label: 'imported'),
                                      ],
                                    ],
                                  ),
                                  SelectableText(
                                    h.fingerprint,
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
