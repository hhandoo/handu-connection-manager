import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/security/private_files.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/widgets/app_select.dart';
import '../monitor_export.dart';

/// Saves a server's figures to a file the user chooses: the [live] readings
/// when given, otherwise the saved samples of the last [range].
Future<void> showMonitorExport(
  BuildContext context,
  WidgetRef ref, {
  required ConnectionProfile server,
  required List<ServerReading>? live,
  required Duration range,
}) async {
  final List<MetricSample> samples;
  if (live != null) {
    samples = MonitorExport.fromReadings(server.id, live);
  } else {
    final to = DateTime.now();
    final read = await guarded(
      context,
      () => ref.read(metricRepositoryProvider).range(server.id, to.subtract(range), to),
      errorTitle: 'Could not read the saved figures',
    );
    if (read == null) return;
    samples = read;
  }
  if (!context.mounted) return;
  final where = await showAppDialog<String>(
    context,
    (ctx) => _ExportDialog(server: server, samples: samples, live: live != null),
  );
  if (where != null && context.mounted) showSuccess(context, 'Saved to $where');
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.server, required this.samples, required this.live});
  final ConnectionProfile server;
  final List<MetricSample> samples;
  final bool live;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  MonitorExportFormat _format = MonitorExportFormat.csv;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final samples = widget.samples;
    final what = widget.live ? 'live reading' : 'saved sample';
    final summary = samples.isEmpty
        ? 'There are no figures to export for this period.'
        : '${samples.length} $what${samples.length == 1 ? '' : 's'} from '
              '${formatDateTime(samples.first.at)} to ${formatDateTime(samples.last.at)}.';
    return AppDialog(
      title: 'Export figures',
      subtitle: widget.server.name,
      icon: LucideIcons.download,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: samples.isEmpty || _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save…')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(summary).small(),
          const SizedBox(height: Space.md),
          const Text('Format').small().medium(),
          const SizedBox(height: Space.xs),
          AppSelect<MonitorExportFormat>(
            value: _format,
            options: MonitorExportFormat.values,
            label: (f) => f.label,
            onChanged: (f) => setState(() => _format = f ?? _format),
          ),
          const SizedBox(height: Space.sm),
          const Text(
            'The file holds the figures and the server\'s name only: no address, user name or process list. '
            'It is saved where you choose and sent nowhere.',
          ).xSmall().muted(),
        ],
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final content = MonitorExport.render(
      _format,
      server: widget.server.name,
      samples: widget.samples,
      live: widget.live,
    );
    final where = await guarded(context, () async {
      final saved = await saveTextAs(
        fileName: MonitorExport.fileName(widget.server.name, widget.samples.last.at, _format),
        content: content,
        title: 'Save figures',
      );
      await PrivateFiles.restrictSaved(saved);
      return saved;
    }, errorTitle: 'Could not save the figures');
    if (!mounted) return;
    setState(() => _saving = false);
    if (where != null) Navigator.of(context).pop(where);
  }
}
