import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme/app_theme.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/protocols/protocol.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../protocols/protocol_providers.dart';
import '../../terminal/backends/serial/serial_port.dart';
import '../../terminal/workspace_controller.dart';

/// The serial ports on this computer now; empty where there is no serial
/// driver. Read again with `ref.invalidate`.
final serialPortsProvider = FutureProvider.autoDispose<List<SerialPortInfo>>((ref) async {
  final driver = ref.watch(serialDriverProvider);
  if (driver == null) return const [];
  return driver.list();
});

/// Adds a serial endpoint, or edits [existing]. Returns the saved endpoint.
Future<Endpoint?> showSerialEditor(BuildContext context, {Endpoint? existing}) =>
    showAppDialog<Endpoint>(context, (_) => SerialEditor(existing: existing));

class SerialEditor extends ConsumerStatefulWidget {
  const SerialEditor({super.key, this.existing});
  final Endpoint? existing;

  @override
  ConsumerState<SerialEditor> createState() => _SerialEditorState();
}

class _SerialEditorState extends ConsumerState<SerialEditor> {
  late final Endpoint? _existing = widget.existing;
  late final SerialEndpointOptions _initial = _existing?.serial ?? const SerialEndpointOptions();
  late final _name = TextEditingController(text: _existing?.name ?? '');
  late final _port = TextEditingController(text: _existing?.host ?? '');
  late final _baud = TextEditingController(text: '${_initial.baudRate}');
  late final _notes = TextEditingController(text: _existing?.description ?? '');
  late int _dataBits = _initial.dataBits;
  late SerialParity _parity = _initial.parity;
  late SerialStopBits _stopBits = _initial.stopBits;
  late SerialFlowControl _flow = _initial.flowControl;
  late bool _dtr = _initial.dtr;
  late bool _rts = _initial.rts;
  late EnterKey _enterKey = _initial.enterKey;
  late bool _echo = _initial.localEcho == LocalEcho.on;
  String? _portError;
  String? _baudError;
  bool _saving = false;

  static final bool _windows = Platform.isWindows;
  static final bool _macos = Platform.isMacOS;

  @override
  void dispose() {
    _name.dispose();
    _port.dispose();
    _baud.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final driver = ref.read(serialDriverProvider);
    final port = _port.text.trim();
    final baud = int.tryParse(_baud.text.trim());
    setState(() {
      _portError = port.isEmpty
          ? 'Choose or type the port.'
          : (driver != null && !driver.isPortName(port))
          ? (_windows ? 'Enter a COM port, such as COM3.' : 'Enter a device under /dev, such as /dev/ttyUSB0.')
          : null;
      _baudError = baud == null || baud < SerialEndpointOptions.minBaudRate || baud > SerialEndpointOptions.maxBaudRate
          ? 'Enter a rate between ${SerialEndpointOptions.minBaudRate} and ${SerialEndpointOptions.maxBaudRate}.'
          : null;
    });
    if (_portError != null || _baudError != null) return;
    final now = DateTime.now();
    final ports = ref.read(serialPortsProvider).value ?? const <SerialPortInfo>[];
    final known = ports.where((p) => p.path == port).firstOrNull;
    final fallbackName = known == null ? port.split('/').last : (known.description.isEmpty ? port : known.description);
    final name = _name.text.trim().isEmpty ? fallbackName : _name.text.trim();
    final options = SerialEndpointOptions(
      baudRate: baud!,
      dataBits: _dataBits,
      parity: _parity,
      stopBits: _stopBits,
      flowControl: _flow,
      dtr: _dtr,
      rts: _rts,
      enterKey: _enterKey,
      localEcho: _echo ? LocalEcho.on : LocalEcho.off,
    );
    final endpoint =
        (_existing ??
                Endpoint(
                  id: const Uuid().v4(),
                  name: name,
                  protocol: ProtocolRegistry.serial.id,
                  createdAt: now,
                  updatedAt: now,
                ))
            .copyWith(
              name: name,
              host: port,
              port: () => null,
              options: {...?_existing?.options, ...options.toJson()},
              description: _notes.text.trim(),
            );
    setState(() => _saving = true);
    final saved = await guarded(context, () => ref.read(endpointServiceProvider).save(endpoint));
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved != null) Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final driver = ref.watch(serialDriverProvider);
    final ports = ref.watch(serialPortsProvider);
    final found = ports.value ?? const <SerialPortInfo>[];
    final current = _port.text.trim();
    final destructive = Theme.of(context).colorScheme.destructive;
    Border? errorBorder(String? error) => error == null ? null : Border.all(color: destructive);
    final stopOptions = [
      SerialStopBits.one,
      if (_windows || _stopBits == SerialStopBits.onePointFive) SerialStopBits.onePointFive,
      SerialStopBits.two,
    ];
    final parityOptions = [
      for (final p in SerialParity.values)
        if (!_macos || p == _parity || (p != SerialParity.mark && p != SerialParity.space)) p,
    ];
    return AppDialog(
      title: _existing == null ? 'Add serial connection' : 'Edit "${_existing.name}"',
      subtitle: 'A terminal on a device plugged into this computer: a router console, a board, a modem.',
      icon: LucideIcons.cable,
      width: 600,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _saving ? null : _save,
          leading: _saving ? const CircularProgressIndicator(size: 14) : null,
          child: Text(_existing == null ? 'Add' : 'Save'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (driver == null) ...[
            const NoticePanel(
              tone: NoticeTone.warning,
              message: 'Serial ports cannot be opened on this device.',
              hint: 'They work on Windows, macOS and Linux. The connection is saved and can be used there.',
            ),
            const SizedBox(height: Space.md),
          ],
          LabeledField(
            label: 'Port',
            help:
                _portError ??
                (Platform.isLinux
                    ? 'Adapters are listed by a stable name, so the same adapter is found in any USB socket. '
                          'If opening fails with "permission denied", add your user to the "dialout" group '
                          '("uucp" on Arch) and log in again.'
                    : null),
            trailing: GhostButton(
              size: ButtonSize.small,
              density: ButtonDensity.compact,
              leading: const Icon(LucideIcons.refreshCw, size: 12),
              onPressed: driver == null ? null : () => ref.invalidate(serialPortsProvider),
              child: const Text('Refresh'),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (found.isNotEmpty) ...[
                  AppSelect<String>(
                    value: found.any((p) => p.path == current) ? current : null,
                    options: [for (final p in found) p.path],
                    placeholder: 'Choose a port (${found.length} found)',
                    label: (path) => found.firstWhere((p) => p.path == path).label,
                    onChanged: (v) => setState(() {
                      if (v != null) _port.text = v;
                      _portError = null;
                    }),
                  ),
                  const SizedBox(height: Space.sm),
                ] else if (driver != null && !ports.isLoading) ...[
                  const Text('No serial ports found. Plug the adapter in and press Refresh, or type the port.')
                      .xSmall()
                      .muted(),
                  const SizedBox(height: Space.sm),
                ],
                TextField(
                  key: const Key('serial-port'),
                  controller: _port,
                  autocorrect: false,
                  enableSuggestions: false,
                  placeholder: Text(_windows ? 'COM3' : (_macos ? '/dev/cu.usbserial-1410' : '/dev/ttyUSB0')),
                  style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 13),
                  border: errorBorder(_portError),
                  onChanged: (_) => setState(() => _portError = null),
                ),
              ],
            ),
          ),
          LabeledField(
            label: 'Name',
            child: TextField(controller: _name, placeholder: const Text('The port if empty')),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Baud rate',
                  help: _baudError,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppSelect<int>(
                        value: SerialEndpointOptions.commonBaudRates.contains(int.tryParse(_baud.text.trim()))
                            ? int.parse(_baud.text.trim())
                            : null,
                        options: SerialEndpointOptions.commonBaudRates,
                        placeholder: 'Other',
                        label: (b) => '$b',
                        onChanged: (v) => setState(() {
                          if (v != null) _baud.text = '$v';
                          _baudError = null;
                        }),
                      ),
                      const SizedBox(height: Space.xs),
                      TextField(
                        key: const Key('serial-baud'),
                        controller: _baud,
                        keyboardType: TextInputType.number,
                        border: errorBorder(_baudError),
                        onChanged: (_) => setState(() => _baudError = null),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: LabeledField(
                  label: 'Data bits',
                  child: AppSelect<int>(
                    value: _dataBits,
                    options: const [5, 6, 7, 8],
                    label: (b) => '$b',
                    onChanged: (v) => setState(() => _dataBits = v ?? 8),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: LabeledField(
                  label: 'Parity',
                  child: AppSelect<SerialParity>(
                    value: _parity,
                    options: parityOptions,
                    label: (p) => '${p.name[0].toUpperCase()}${p.name.substring(1)}',
                    onChanged: (v) => setState(() => _parity = v ?? SerialParity.none),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: LabeledField(
                  label: 'Stop bits',
                  child: AppSelect<SerialStopBits>(
                    value: _stopBits,
                    options: stopOptions,
                    label: (s) => s.label,
                    onChanged: (v) => setState(() => _stopBits = v ?? SerialStopBits.one),
                  ),
                ),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Flow control',
                  child: AppSelect<SerialFlowControl>(
                    value: _flow,
                    options: SerialFlowControl.values,
                    label: (f) => f.label,
                    onChanged: (v) => setState(() => _flow = v ?? SerialFlowControl.none),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: LabeledField(
                  label: 'Enter key sends',
                  child: AppSelect<EnterKey>(
                    value: _enterKey,
                    options: EnterKey.values,
                    label: (k) => k.label,
                    onChanged: (v) => setState(() => _enterKey = v ?? EnterKey.cr),
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: Space.lg,
            runSpacing: Space.sm,
            children: [
              _check('Raise DTR when opening', _dtr, (v) => setState(() => _dtr = v)),
              if (_flow != SerialFlowControl.rtsCts)
                _check('Raise RTS when opening', _rts, (v) => setState(() => _rts = v)),
              _check('Show what I type (local echo)', _echo, (v) => setState(() => _echo = v)),
            ],
          ),
          const SizedBox(height: Space.md),
          LabeledField(
            label: 'Notes',
            child: TextField(controller: _notes, minLines: 2, maxLines: 4),
          ),
          const Text(
            'Some boards reset when DTR is raised. A serial line is not encrypted: anyone with the cable can read it.',
          ).xSmall().muted(),
        ],
      ),
    );
  }

  Widget _check(String label, bool value, ValueChanged<bool> onChanged) => ToggleSemantics(
    child: Checkbox(
      state: value ? CheckboxState.checked : CheckboxState.unchecked,
      onChanged: (s) => onChanged(s == CheckboxState.checked),
      trailing: Text(label).small(),
    ),
  );
}
