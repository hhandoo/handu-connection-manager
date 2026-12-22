import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart' show Level;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/configuration/app_identity.dart';
import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/logging/log_file.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/security/private_files.dart';
import '../../../core/security/redaction.dart';
import '../../../core/utilities/format.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/widgets/common.dart';
import 'settings_heading.dart';

/// What a report still holds after redaction; shown on its actions.
const _reportNote =
    'Secrets are removed, but the report still contains host names, user names, connection names and file '
    'paths. Review it before posting it publicly.';

/// [path] with the user's home folder written as `~`.
String _home(String path) =>
    homeShortened(path, Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'], windows: Platform.isWindows);

/// Settings → Diagnostics: health checks, the log of this session and of
/// earlier ones, and a report the user can copy or save. Nothing here sends
/// anything anywhere.
class DiagnosticsSection extends ConsumerStatefulWidget {
  const DiagnosticsSection({super.key});

  @override
  ConsumerState<DiagnosticsSection> createState() => _DiagnosticsSectionState();
}

class _DiagnosticsSectionState extends ConsumerState<DiagnosticsSection> {
  /// How much of the log file is read for the screen; the report reads more.
  static const _shownBytes = 256 * 1024;

  /// Earlier records listed on the screen, newest first.
  static const _shownEarlier = 300;

  String? _integrity;
  String? _storage;
  bool _checking = false;

  // The log file, as last read.
  int? _fileBytes;
  int _fileCount = 0;
  LogTail _earlier = LogTail.empty;
  String? _readProblem;
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_readFile());
  }

  Future<void> _run() async {
    setState(() => _checking = true);
    final problem = await ref.read(databaseProvider).integrityCheck();
    final status = await ref.read(secretStoreProvider).probe();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _integrity = problem ?? 'ok';
      _storage = status.isAvailable ? 'ok' : (status.detail ?? 'unavailable');
    });
  }

  /// Records in the log file from before this session; this session's are
  /// shown from memory.
  static LogTail _beforeThisSession(LogTail tail) => LogTail(
    [
      for (final e in tail.entries)
        if (e.time.isBefore(AppLogging.sessionStart)) e,
    ],
    unreadable: tail.unreadable,
    truncated: tail.truncated,
  );

  Future<void> _readFile() async {
    final file = ref.read(logFileProvider);
    if (file == null) return;
    setState(() => _reading = true);
    try {
      await file.flush();
      final files = await file.existingFiles();
      final bytes = await file.totalBytes();
      final tail = await file.readTail(maxBytes: _shownBytes);
      if (!mounted) return;
      setState(() {
        _fileCount = files.length;
        _fileBytes = bytes;
        _earlier = _beforeThisSession(tail);
        _readProblem = null;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _readProblem = redact('$e'));
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _setKeep(bool keep) async {
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(keepLogFile: keep));
    await AppLogging.useFile(ref.read(logFileProvider), enabled: keep);
    await _readFile();
  }

  Future<void> _delete(LogFile file) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete the log files?',
      message:
          'The log files in the data folder are deleted. This cannot be undone. '
          'The log of this session stays in memory until ${AppIdentity.name} is closed.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await guarded(context, file.deleteFiles, errorTitle: 'The log files could not be deleted');
    await _readFile();
  }

  Future<String> _report() async {
    final info = ref.read(startupInfoProvider);
    final active = ref.read(activeConnectionsProvider).value?.length ?? 0;
    final file = ref.read(logFileProvider);
    final keep = ref.read(settingsProvider).keepLogFile;
    var earlier = LogTail.empty;
    String? problem;
    if (file != null) {
      try {
        await file.flush();
        earlier = _beforeThisSession(await file.readTail());
      } on Object catch (e) {
        problem = redact('$e');
      }
    }
    return [
      '${AppIdentity.name} ${info.version}+${info.buildNumber}',
      'OS: ${PlatformInfo.operatingSystemLabel}',
      'Dart: ${Platform.version.split(' ').first}',
      'Database: ${_home(info.databasePath)}',
      'Integrity: ${_integrity ?? 'not checked'}',
      'Credential store: ${_storage ?? 'not checked'}',
      'Active connections: $active',
      'Log file: ${file == null ? 'none' : '${keep ? 'on' : 'off'}, ${_home(file.path)}'}',
      if (file?.failure case final failure?) 'Log file problem: $failure',
      '',
      if (file != null) ...[
        '--- earlier sessions, from the log file (secrets redacted) ---',
        if (problem != null) 'The log file could not be read: $problem',
        if (earlier.truncated) '(older records left out)',
        // Redacted again: the rules may have improved since it was written.
        for (final e in earlier.entries) redact(e.toText()),
        if (earlier.unreadable > 0) '(${earlier.unreadable} damaged lines left out)',
        '',
      ],
      '--- this session (secrets redacted) ---',
      AppLogging.exportText(),
    ].join('\n');
  }

  Future<void> _copyReport() async {
    final report = await _report();
    if (mounted) await copyText(context, report, 'Diagnostic report copied. Review it before posting it publicly.');
  }

  Future<void> _saveReport() async {
    final report = await _report();
    final saved = await saveTextAs(fileName: 'handu-link-diagnostics.txt', content: report);
    await PrivateFiles.restrictSaved(saved);
    if (saved != null && mounted) showSuccess(context, 'Saved $saved. Review it before posting it publicly.');
  }

  @override
  Widget build(BuildContext context) {
    final file = ref.watch(logFileProvider);
    final keep = ref.watch(settingsProvider.select((s) => s.keepLogFile));
    final session = AppLogging.entries.reversed.take(200).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsHeading(
          'Diagnostics',
          description:
              'Logs pass through a redaction filter and stay on this computer. '
              'A report leaves it only when you copy or save one. Secrets are removed, but the report still '
              'contains host names, user names, connection names and file paths: review it before posting it publicly.',
        ),
        SectionCard(
          title: 'Health checks',
          trailing: OutlineButton(
            size: ButtonSize.small,
            onPressed: _checking ? null : _run,
            child: Text(_checking ? 'Checking…' : 'Run checks'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CheckRow(label: 'Database integrity', result: _integrity),
              _CheckRow(label: 'Credential store round trip', result: _storage),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'Log file',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingRow(
                title: 'Keep a log file',
                description: [
                  'Also writes the log to the data folder, so problems can be looked at after a restart.',
                  if (file != null)
                    'At most ${file.keptFiles} files of ${formatBytes(file.maxFileBytes, decimals: 0)}; '
                        'the oldest is deleted first.',
                ].join(' '),
                control: Switch(value: keep, onChanged: _setKeep),
              ),
              if (file != null) ...[
                if (file.failure case final failure?) ...[
                  ErrorPanel(
                    message: 'The log file stopped working.',
                    hint: '$failure. Turn the log file off and on again to retry.',
                  ),
                  const SizedBox(height: Space.sm),
                ],
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(file.path, style: const TextStyle(fontFamily: monoFont, fontSize: 12)),
                    ),
                    IconAction(
                      icon: LucideIcons.copy,
                      tooltip: 'Copy log file path',
                      onPressed: () => copyText(context, file.path, 'Log file path copied'),
                    ),
                  ],
                ),
                Text(switch ((_fileBytes, _fileCount)) {
                  (null, _) => 'Reading…',
                  (_, 0) => 'No log files.',
                  (final bytes?, final count) => '${formatBytes(bytes)} in ${plural(count, 'file')}',
                }).xSmall().muted(),
                // A disabled destructive button is drawn as a blank box, so
                // the row only appears when there is something to delete.
                if (_fileCount > 0)
                  SettingRow(
                    title: 'Delete log files',
                    description: 'Removes them from this computer. The log of this session stays in memory.',
                    control: DestructiveButton(
                      size: ButtonSize.small,
                      onPressed: () => _delete(file),
                      child: const Text('Delete…'),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'This session',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                tooltip: (_) => const TooltipContainer(child: Text(_reportNote)),
                child: GhostButton(size: ButtonSize.small, onPressed: _copyReport, child: const Text('Copy report')),
              ),
              Tooltip(
                tooltip: (_) => const TooltipContainer(child: Text(_reportNote)),
                child: GhostButton(size: ButtonSize.small, onPressed: _saveReport, child: const Text('Save report…')),
              ),
            ],
          ),
          child: _LogList(entries: session, height: 360, emptyLabel: 'No log entries'),
        ),
        if (file != null) ...[
          const SizedBox(height: Space.md),
          SectionCard(
            title: 'Earlier sessions',
            trailing: IconAction(
              icon: LucideIcons.refreshCw,
              tooltip: 'Read the log file again',
              onPressed: _reading ? null : _readFile,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_readProblem case final problem?) ...[
                  ErrorPanel(message: 'The log file could not be read.', hint: problem),
                  const SizedBox(height: Space.sm),
                ],
                _LogList(
                  entries: _earlier.entries.reversed.take(_shownEarlier).toList(),
                  height: 240,
                  emptyLabel: keep || _fileCount > 0
                      ? 'Nothing from earlier sessions.'
                      : 'The log file is off, so nothing is kept between sessions.',
                  redactAgain: true,
                ),
                if (_earlier.unreadable > 0 || _earlier.truncated)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: Text(
                      [
                        if (_earlier.truncated) 'Older records are in the report.',
                        if (_earlier.unreadable > 0)
                          '${_earlier.unreadable} damaged ${_earlier.unreadable == 1 ? 'line was' : 'lines were'} '
                              'left out.',
                      ].join(' '),
                    ).xSmall().muted(),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// One health check: its name, and its result in words beside a mark.
class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, required this.result});
  final String label;

  /// 'ok', a problem in words, or null before the checks have run.
  final String? result;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final (text, color, icon) = switch (result) {
      null => ('Not checked', null, null),
      'ok' => ('Passed', StatusColors.text(StatusColors.success, brightness), LucideIcons.circleCheck),
      final problem => (problem, StatusColors.text(StatusColors.danger, brightness), LucideIcons.circleAlert),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label).small()),
          const SizedBox(width: Space.md),
          if (icon != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 14, color: color),
            ),
            const SizedBox(width: Space.xs),
          ],
          Flexible(
            child: color == null
                ? Text(text, textAlign: TextAlign.end).small().muted()
                : Text(
                    text,
                    textAlign: TextAlign.end,
                    style: TextStyle(color: color),
                  ).small(),
          ),
        ],
      ),
    );
  }
}

/// Log records in a small monospaced list, newest first.
class _LogList extends StatelessWidget {
  const _LogList({required this.entries, required this.height, required this.emptyLabel, this.redactAgain = false});

  final List<LogEntry> entries;
  final double height;
  final String emptyLabel;

  /// For records read back from the file, written under older rules.
  final bool redactAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: height,
      decoration: BoxDecoration(color: theme.colorScheme.muted, borderRadius: BorderRadius.circular(theme.radiusMd)),
      child: entries.isEmpty
          ? Center(child: Text(emptyLabel).small().muted())
          : ListView.builder(
              padding: const EdgeInsets.all(Space.sm),
              itemCount: entries.length,
              itemBuilder: (context, i) {
                final e = entries[i];
                return Text(
                  redactAgain ? redact('$e') : '$e',
                  style: TextStyle(
                    fontFamily: monoFont,
                    fontSize: TypeScale.chip,
                    // Shades that stay legible as small text in both themes.
                    color: e.level >= Level.SEVERE
                        ? StatusColors.text(StatusColors.danger, theme.brightness)
                        : (e.level >= Level.WARNING
                              ? StatusColors.text(StatusColors.staging, theme.brightness)
                              : theme.colorScheme.mutedForeground),
                  ),
                );
              },
            ),
    );
  }
}
