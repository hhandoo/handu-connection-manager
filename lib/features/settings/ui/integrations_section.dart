import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/capabilities.dart';
import '../../../core/platform/external_tool.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/common.dart';

/// Settings → Integrations: where the programs the app can run are, and the
/// features that use them.
class IntegrationsSection extends ConsumerWidget {
  const IntegrationsSection({super.key});

  static String describe(ToolLookup lookup) => switch (lookup) {
    ToolLookup(:final problem?) => problem,
    ToolLookup(path: _?, source: ToolSource.override) => 'Uses the saved path.',
    ToolLookup(path: final path?) => 'Found at $path.',
    _ => 'Not found on this computer.',
  };

  Future<void> _savePath(BuildContext context, WidgetRef ref, ExternalTool tool, String value) async {
    final path = value.trim();
    if (ref.read(externalToolLocatorProvider).validateOverride(path) case final problem?) {
      showError(context, AppException(FailureKind.validation, problem));
      return;
    }
    await ref.read(settingsProvider.notifier).update((s) {
      final next = {...s.toolPaths};
      if (path.isEmpty) {
        next.remove(tool.program);
      } else {
        next[tool.program] = path;
      }
      return s.copyWith(toolPaths: next);
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locator = ref.watch(externalToolLocatorProvider);
    final saved = ref.watch(settingsProvider.select((s) => s.toolPaths));
    final android = locator.os == HostOs.android;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Integrations').large().semiBold(),
              const Text(
                'Programs installed on this computer that the app can run, each with your own sign-in. '
                'The app stores no cloud keys and sends nothing anywhere itself.',
              ).small().muted(),
            ],
          ),
        ),
        SectionCard(
          title: 'Program paths',
          child: android
              ? const Text('Android cannot run these programs.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Programs are found on PATH and in the usual install folders. Enter a full path only when '
                      'one is installed somewhere else.',
                    ).xSmall().muted(),
                    const SizedBox(height: Space.sm),
                    for (final (i, tool) in ExternalTool.values.indexed) ...[
                      if (i > 0) Divider(color: theme.colorScheme.border),
                      SettingRow(
                        title: '${tool.label} (${tool.program})',
                        description: describe(locator.locate(tool)),
                        control: SizedBox(
                          width: 260,
                          child: _PathField(
                            key: ValueKey('${tool.program}:${saved[tool.program] ?? ''}'),
                            label: '${tool.label} path',
                            value: saved[tool.program] ?? '',
                            onCommit: (v) => _savePath(context, ref, tool, v),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: Space.md),
        const SectionCard(
          title: 'Cloud import',
          child: Text(
            'Listing servers through the signed-in aws, doctl or az tool is not available in this build yet.',
          ),
        ),
        const SizedBox(height: Space.md),
        const SectionCard(
          title: 'Launch links',
          child: Text(
            'Opening a saved connection with handulink --open or a handulink:// link is not available in this '
            'build yet.',
          ),
        ),
      ],
    );
  }
}

/// A path field that saves when it loses focus or Enter is pressed.
class _PathField extends StatefulWidget {
  const _PathField({super.key, required this.label, required this.value, required this.onCommit});
  final String label;
  final String value;
  final ValueChanged<String> onCommit;

  @override
  State<_PathField> createState() => _PathFieldState();
}

class _PathFieldState extends State<_PathField> {
  late final _c = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _c.text.trim() != widget.value) widget.onCommit(_c.text);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    textField: true,
    child: TextField(
      controller: _c,
      focusNode: _focus,
      autocorrect: false,
      enableSuggestions: false,
      placeholder: const Text('Found automatically'),
      style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 12),
      onSubmitted: (v) {
        if (v.trim() != widget.value) widget.onCommit(v);
      },
    ),
  );
}
