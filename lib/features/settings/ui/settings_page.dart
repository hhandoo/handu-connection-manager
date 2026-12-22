import 'dart:io';

import 'package:flutter/foundation.dart' show LicenseEntry, LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:xterm2/xterm.dart' show TerminalView, Terminal;

import '../../../app/configuration/app_identity.dart';
import '../../../app/providers.dart';
import '../../../core/platform/app_window.dart';
import '../../../core/platform/capabilities.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/terminal_themes.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/utilities/format.dart';
import '../../../data/database/database_opener.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/shell/app_shortcuts.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../connections/ui/import_dialogs.dart';
import '../../updates/update_ui.dart';
import '../app_lock.dart';
import '../biometric_unlock.dart';
import '../../terminal/history/ui/history_settings.dart';
import 'diagnostics_section.dart';
import 'integrations_section.dart';
import 'network_section.dart';
import 'platform_section.dart';
import 'settings_heading.dart';

enum SettingsSection {
  general('General', LucideIcons.settings),
  appearance('Appearance', LucideIcons.palette),
  terminal('Terminal', LucideIcons.squareTerminal),
  ssh('SSH', LucideIcons.network),
  network('Network', LucideIcons.waypoints),
  sftp('SFTP & transfers', LucideIcons.hardDrive),
  security('Security', LucideIcons.shield),
  data('Backup & data', LucideIcons.database),
  integrations('Integrations', LucideIcons.plug),
  diagnostics('Diagnostics', LucideIcons.activity),
  platform('Platform support', LucideIcons.monitorSmartphone),
  shortcuts('Keyboard shortcuts', LucideIcons.command),
  about('About', LucideIcons.info);

  const SettingsSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key, this.section});
  final String? section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final phone = Layout.isPhone(context);
    final chosen = SettingsSection.values.where((s) => s.name == section).firstOrNull;
    final current = chosen ?? SettingsSection.general;
    // A phone shows either the list of sections or one section.
    final showList = !phone || chosen == null;
    final showSection = !phone || chosen != null;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showList)
          _fit(
            expand: phone,
            child: Container(
              width: phone ? null : 210,
              decoration: phone
                  ? null
                  : BoxDecoration(
                      border: Border(right: BorderSide(color: theme.colorScheme.border)),
                    ),
              child: ListView(
                padding: EdgeInsets.all(phone ? Space.md : Space.sm),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.sm, Space.md),
                    child: Semantics(header: true, child: const Text('Settings').semiBold()),
                  ),
                  for (final s in SettingsSection.values)
                    // Shortcuts need a keyboard.
                    if (!phone || s != SettingsSection.shortcuts)
                      _SectionLink(
                        section: s,
                        // On a phone the list is a page of its own: nothing is chosen in it.
                        selected: !phone && s == current,
                        phone: phone,
                        onOpen: () => context.go('/settings?section=${s.name}'),
                      ),
                ],
              ),
            ),
          ),
        if (showSection)
          Expanded(
            child: ListView(
              padding: EdgeInsets.all(phone ? Space.lg : Space.xl),
              children: [
                if (phone)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GhostButton(
                      size: ButtonSize.small,
                      leading: const Icon(LucideIcons.arrowLeft, size: 16),
                      onPressed: () => context.go('/settings'),
                      child: const Text('All settings'),
                    ),
                  ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: switch (current) {
                      SettingsSection.general => const _General(),
                      SettingsSection.appearance => const _Appearance(),
                      SettingsSection.terminal => const _TerminalSettings(),
                      SettingsSection.ssh => const _SshSettings(),
                      SettingsSection.network => const NetworkSection(),
                      SettingsSection.integrations => const IntegrationsSection(),
                      SettingsSection.sftp => const _SftpSettings(),
                      SettingsSection.security => const _Security(),
                      SettingsSection.data => const _Data(),
                      SettingsSection.diagnostics => const DiagnosticsSection(),
                      SettingsSection.platform => const PlatformSupportSection(),
                      SettingsSection.shortcuts => const _Shortcuts(),
                      SettingsSection.about => const _About(),
                    },
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    if (!phone) return row;
    return PopScope(
      canPop: chosen == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/settings');
      },
      child: row,
    );
  }
}

Widget _fit({required bool expand, required Widget child}) => expand ? Expanded(child: child) : child;

/// One section in the list of sections: reached by pointer or keyboard,
/// with a visible focus ring, and read as a link that is or is not the
/// section shown.
class _SectionLink extends StatefulWidget {
  const _SectionLink({required this.section, required this.selected, required this.phone, required this.onOpen});
  final SettingsSection section;
  final bool selected;
  final bool phone;
  final VoidCallback onOpen;

  @override
  State<_SectionLink> createState() => _SectionLinkState();
}

class _SectionLinkState extends State<_SectionLink> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.section.label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onOpen())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpen,
          child: Container(
            // A minimum, not a fixed height, so large text sizes do not clip the label.
            constraints: BoxConstraints(minHeight: widget.phone ? 48 : 32),
            margin: const EdgeInsets.only(bottom: Space.xxs),
            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
            decoration: BoxDecoration(
              color: selected || (_hovered && !widget.phone) ? cs.muted : null,
              borderRadius: BorderRadius.circular(theme.radiusMd),
              border: Border.all(color: _focused ? cs.ring : const Color(0x00000000), width: 2),
            ),
            child: Row(
              children: [
                Icon(
                  widget.section.icon,
                  size: widget.phone ? 16 : 14,
                  color: selected ? AppTheme.accentText(context) : cs.mutedForeground,
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    widget.section.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: selected ? FontWeight.w500 : FontWeight.w400),
                  ),
                ),
                if (widget.phone) Icon(LucideIcons.chevronRight, size: 16, color: cs.mutedForeground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

typedef _Update = Future<void> Function(AppSettings Function(AppSettings));

_Update _updater(WidgetRef ref) => ref.read(settingsProvider.notifier).update;

Widget _title(String t, [String? sub]) => SettingsHeading(t, description: sub);

/// Integer field that commits on submit or focus loss, clamped.
class _IntField extends StatefulWidget {
  const _IntField({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.width = 90,
  });
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final double width;
  @override
  State<_IntField> createState() => _IntFieldState();
}

class _IntFieldState extends State<_IntField> {
  late final _c = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_IntField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && old.value != widget.value) _c.text = '${widget.value}';
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final v = int.tryParse(_c.text.trim());
    final clamped = (v ?? widget.value).clamp(widget.min, widget.max);
    _c.text = '$clamped';
    if (clamped != widget.value) widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    child: TextField(controller: _c, focusNode: _focus, onSubmitted: (_) => _commit(), textAlign: TextAlign.right),
  );
}

class _General extends ConsumerWidget {
  const _General();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final update = _updater(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('General'),
        SectionCard(
          child: Column(
            children: [
              SettingRow(
                title: 'On startup',
                control: SizedBox(
                  width: 240,
                  child: AppSelect<StartupBehavior>(
                    value: s.startupBehavior,
                    options: StartupBehavior.values,
                    label: (v) => v.label,
                    onChanged: (v) => update((x) => x.copyWith(startupBehavior: v)),
                  ),
                ),
              ),
              if (!Layout.isTouch(context))
                SettingRow(
                  title: 'Command palette key',
                  description:
                      '${PlatformInfo.isMacOS ? '⌘' : 'Ctrl+Shift'} + this letter${PlatformInfo.isMacOS ? '' : ' (plain Ctrl + letter also works outside terminals)'}',
                  control: SizedBox(
                    width: 80,
                    child: AppSelect<String>(
                      value: s.commandPaletteShortcut,
                      options: const ['K', 'P', 'J', 'G', 'Y'],
                      label: (v) => v,
                      onChanged: (v) => update((x) => x.copyWith(commandPaletteShortcut: v)),
                    ),
                  ),
                ),
              SettingRow(
                title: 'Reconnect automatically',
                description: 'When a connection drops unexpectedly (not when the shell exits).',
                control: Switch(
                  value: s.autoReconnect,
                  onChanged: (v) => update((x) => x.copyWith(autoReconnect: v)),
                ),
              ),
              if (s.autoReconnect)
                SettingRow(
                  title: 'Reconnect attempts',
                  description: 'Waits 2 s, 4 s, 8 s… between attempts, never more than a minute.',
                  control: _IntField(
                    value: s.autoReconnectAttempts,
                    min: 1,
                    max: 10,
                    onChanged: (v) => update((x) => x.copyWith(autoReconnectAttempts: v)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Appearance extends ConsumerWidget {
  const _Appearance();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final update = _updater(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Appearance'),
        SectionCard(
          child: Column(
            children: [
              SettingRow(
                title: 'Theme',
                control: SizedBox(
                  width: 160,
                  child: AppSelect<ThemePreference>(
                    value: s.themePreference,
                    options: ThemePreference.values,
                    label: (v) => switch (v) {
                      ThemePreference.system => 'Follow system',
                      ThemePreference.dark => 'Dark',
                      ThemePreference.light => 'Light',
                    },
                    onChanged: (v) => update((x) => x.copyWith(themePreference: v)),
                  ),
                ),
              ),
              if (AppWindow.hasDesktopWindow)
                SettingRow(
                  title: 'Title bar',
                  description: 'The app\'s own title bar and window buttons, or your system\'s.',
                  control: SizedBox(
                    width: 160,
                    child: AppSelect<bool>(
                      value: s.systemTitleBar,
                      options: const [false, true],
                      label: (v) => v ? 'System' : AppIdentity.name,
                      onChanged: (v) => update((x) => x.copyWith(systemTitleBar: v)),
                    ),
                  ),
                ),
              SettingRow(
                title: 'Accent color',
                description: 'Buttons, the current selection and keyboard focus.',
                control: Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final a in AccentColor.values)
                      _AccentSwatch(
                        accent: a,
                        selected: s.accent == a,
                        onSelect: () => update((x) => x.copyWith(accent: a)),
                      ),
                  ],
                ),
              ),
              if (!Layout.isPhone(context))
                SettingRow(
                  title: 'Sidebar',
                  control: SizedBox(
                    width: 160,
                    child: AppSelect<SidebarDensity>(
                      value: s.sidebarDensity,
                      options: SidebarDensity.values,
                      label: (v) => v == SidebarDensity.compact ? 'Icons only' : 'Icons and labels',
                      onChanged: (v) => update((x) => x.copyWith(sidebarDensity: v)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One accent to choose: a round swatch that names its colour to screen
/// readers and in a tooltip. The chosen one has a ring set off by a gap
/// and a check mark, so it shows in either theme and not by colour alone.
class _AccentSwatch extends StatefulWidget {
  const _AccentSwatch({required this.accent, required this.selected, required this.onSelect});
  final AccentColor accent;
  final bool selected;
  final VoidCallback onSelect;

  @override
  State<_AccentSwatch> createState() => _AccentSwatchState();
}

class _AccentSwatchState extends State<_AccentSwatch> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = Color(widget.accent.argb);
    // Focus takes the ring while it is there; the check still marks the choice.
    final ring = _focused ? cs.ring : (widget.selected ? cs.foreground : const Color(0x00000000));
    return Semantics(
      button: true,
      selected: widget.selected,
      label: '${widget.accent.label} accent',
      excludeSemantics: true,
      child: Tooltip(
        tooltip: (_) => TooltipContainer(child: Text(widget.accent.label)),
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onSelect())},
          child: GestureDetector(
            onTap: widget.onSelect,
            child: Container(
              width: 30,
              height: 30,
              padding: const EdgeInsets.all(Space.xxs),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ring, width: 2),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  // Keeps a pale swatch from melting into a light page.
                  border: Border.all(color: cs.border),
                ),
                child: widget.selected ? Icon(LucideIcons.check, size: 14, color: AppTheme.onAccent(color)) : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TerminalSettings extends ConsumerStatefulWidget {
  const _TerminalSettings();
  @override
  ConsumerState<_TerminalSettings> createState() => _TerminalSettingsState();
}

class _TerminalSettingsState extends ConsumerState<_TerminalSettings> {
  /// The profile being edited; null is the default profile.
  String? _profileId;

  Future<void> _create(TerminalProfile from) async {
    final name = await promptText(context, title: 'New terminal profile', label: 'Name', confirmLabel: 'Create');
    if (name == null || name.trim().isEmpty || !mounted) return;
    final profile = TerminalProfile.fromJson({...from.toJson(), 'id': const Uuid().v4(), 'name': name.trim()});
    await guarded(context, () => ref.read(terminalProfileRepositoryProvider).upsert(profile));
    if (mounted) setState(() => _profileId = profile.id);
  }

  Future<void> _rename(TerminalProfile p) async {
    final name = await promptText(
      context,
      title: 'Rename profile',
      label: 'Name',
      initial: p.name,
      confirmLabel: 'Rename',
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    await guarded(context, () => ref.read(terminalProfileRepositoryProvider).upsert(p.copyWith(name: name.trim())));
  }

  Future<void> _delete(TerminalProfile p) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete "${p.name}"?',
      message: 'Connections that use this profile go back to the default one.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await guarded(context, () => ref.read(terminalProfileRepositoryProvider).delete(p.id));
    if (mounted) setState(() => _profileId = null);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final profiles = ref.watch(terminalProfilesProvider).value ?? const <TerminalProfile>[];
    final custom = profiles.where((p) => p.id == _profileId).firstOrNull;
    final t = custom ?? s.terminal;
    final update = _updater(ref);
    Future<void> setT(TerminalProfile Function(TerminalProfile) f) => custom == null
        ? update((x) => x.copyWith(terminal: f(x.terminal)))
        : ref.read(terminalProfileRepositoryProvider).upsert(f(custom));
    final phone = Layout.isPhone(context);
    final chooser = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _fit(
          expand: phone,
          child: SizedBox(
            width: phone ? null : 200,
            child: AppSelect<String?>(
              value: custom?.id,
              options: [null, ...profiles.map((p) => p.id)],
              label: (id) => id == null ? 'Default' : profiles.where((p) => p.id == id).firstOrNull?.name ?? '',
              onChanged: (v) => setState(() => _profileId = v),
            ),
          ),
        ),
        const SizedBox(width: Space.sm),
        if (custom != null) ...[
          IconAction(icon: LucideIcons.pencil, tooltip: 'Rename profile', onPressed: () => _rename(custom)),
          IconAction(icon: LucideIcons.trash2, tooltip: 'Delete profile', onPressed: () => _delete(custom)),
          const SizedBox(width: Space.sm),
        ],
        OutlineButton(
          size: ButtonSize.small,
          leading: const Icon(LucideIcons.plus, size: 14),
          onPressed: () => _create(t),
          child: const Text('New profile'),
        ),
      ],
    );
    final spec = TerminalThemes.byId(t.themeId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Terminal', 'The default profile applies to every connection that does not choose another one.'),
        SectionCard(
          title: 'Profile',
          trailing: phone ? null : chooser,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (phone) ...[chooser, const SizedBox(height: Space.sm)],
              SizedBox(
                height: 120,
                child: _TerminalPreview(key: ValueKey(custom?.id), profile: t),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          child: Column(
            // Fields must not carry unsaved text over to another profile.
            key: ValueKey('terminal-${custom?.id}'),
            children: [
              SettingRow(
                title: 'Color scheme',
                control: SizedBox(
                  width: 200,
                  child: AppSelect<String>(
                    value: spec.id,
                    options: TerminalThemes.all.map((e) => e.id).toList(),
                    label: (id) => TerminalThemes.byId(id).name,
                    icon: (id) => Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: TerminalThemes.byId(id).theme.background,
                        border: Border.all(color: TerminalThemes.byId(id).theme.foreground),
                      ),
                    ),
                    onChanged: (v) => setT((x) => x.copyWith(themeId: v)),
                  ),
                ),
              ),
              SettingRow(
                title: 'Font family',
                description:
                    'Leave empty for the platform default (${TerminalThemes.defaultFontFamily()}). Must be installed and monospaced.',
                control: SizedBox(
                  width: 200,
                  child: _CommitTextField(
                    value: t.fontFamily,
                    placeholder: TerminalThemes.defaultFontFamily(),
                    onCommit: (v) => setT((x) => x.copyWith(fontFamily: v.trim())),
                  ),
                ),
              ),
              SettingRow(
                title: 'Font size',
                control: _IntField(
                  value: t.fontSize.round(),
                  min: 6,
                  max: 48,
                  onChanged: (v) => setT((x) => x.copyWith(fontSize: v.toDouble())),
                ),
              ),
              SettingRow(
                title: 'Line height',
                control: SizedBox(
                  width: 120,
                  child: AppSelect<double>(
                    value: t.lineHeight,
                    options: const [1.0, 1.1, 1.2, 1.3, 1.4, 1.5],
                    label: (v) => v.toStringAsFixed(1),
                    onChanged: (v) => setT((x) => x.copyWith(lineHeight: v)),
                  ),
                ),
              ),
              SettingRow(
                title: 'Cursor',
                control: SizedBox(
                  width: 140,
                  child: AppSelect<CursorStyle>(
                    value: t.cursorStyle,
                    options: CursorStyle.values,
                    label: (v) => v.label,
                    onChanged: (v) => setT((x) => x.copyWith(cursorStyle: v)),
                  ),
                ),
              ),
              SettingRow(
                title: 'Blinking cursor',
                control: Switch(
                  value: t.cursorBlink,
                  onChanged: (v) => setT((x) => x.copyWith(cursorBlink: v)),
                ),
              ),
              SettingRow(
                title: 'Scrollback lines',
                description: 'Applies to new terminals.',
                control: _IntField(
                  value: t.scrollback,
                  min: 100,
                  max: 200000,
                  width: 110,
                  onChanged: (v) => setT((x) => x.copyWith(scrollback: v)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'Behavior in all terminals',
          child: Column(
            children: [
              SettingRow(
                title: 'Bell',
                control: SizedBox(
                  width: 160,
                  child: AppSelect<BellMode>(
                    value: s.bellMode,
                    options: BellMode.values,
                    label: (v) => v.label,
                    onChanged: (v) => update((x) => x.copyWith(bellMode: v)),
                  ),
                ),
              ),
              SettingRow(
                title: 'Copy on select',
                description: 'Selected text goes to the clipboard as soon as the selection stops changing.',
                control: Switch(
                  value: s.copyOnSelect,
                  onChanged: (v) => update((x) => x.copyWith(copyOnSelect: v)),
                ),
              ),
              if (!PlatformInfo.isMacOS)
                SettingRow(
                  title: 'Ctrl+V pastes',
                  description:
                      'Ctrl+C copies when text is selected and interrupts otherwise. '
                      'Turn this off to send Ctrl+V to the shell; Ctrl+Shift+V still pastes.',
                  control: Switch(
                    value: s.ctrlVPastes,
                    onChanged: (v) => update((x) => x.copyWith(ctrlVPastes: v)),
                  ),
                ),
              SettingRow(
                title: 'Right-click pastes',
                description: 'Right-click copies a selection or pastes, as in PuTTY. Off: it opens the context menu.',
                control: Switch(
                  value: s.rightClickPaste,
                  onChanged: (v) => update((x) => x.copyWith(rightClickPaste: v)),
                ),
              ),
              SettingRow(
                title: 'Confirm multi-line paste',
                description: 'Each pasted line may run as a command.',
                control: Switch(
                  value: s.confirmMultilinePaste,
                  onChanged: (v) => update((x) => x.copyWith(confirmMultilinePaste: v)),
                ),
              ),
              SettingRow(
                title: 'Hold a pasted line for Enter',
                description: 'Drop the line break at the end of a paste, so a copied command does not run at once.',
                control: Switch(
                  value: s.trimPasteTrailingNewline,
                  onChanged: (v) => update((x) => x.copyWith(trimPasteTrailingNewline: v)),
                ),
              ),
              SettingRow(
                title: 'Let programs set the clipboard',
                description: 'Lets tmux, vim and other remote programs copy to your clipboard. They can never read it.',
                control: Switch(
                  value: s.programsCanSetClipboard,
                  onChanged: (v) => update((x) => x.copyWith(programsCanSetClipboard: v)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        const TerminalProductivitySettings(),
      ],
    );
  }
}

class _CommitTextField extends StatefulWidget {
  const _CommitTextField({required this.value, required this.onCommit, this.placeholder});
  final String value;
  final String? placeholder;
  final ValueChanged<String> onCommit;
  @override
  State<_CommitTextField> createState() => _CommitTextFieldState();
}

class _CommitTextFieldState extends State<_CommitTextField> {
  late final _c = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _c.text != widget.value) widget.onCommit(_c.text);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _c,
    focusNode: _focus,
    autocorrect: false,
    enableSuggestions: false,
    placeholder: widget.placeholder == null ? null : Text(widget.placeholder!),
    onSubmitted: widget.onCommit,
  );
}

class _TerminalPreview extends StatefulWidget {
  const _TerminalPreview({super.key, required this.profile});
  final TerminalProfile profile;
  @override
  State<_TerminalPreview> createState() => _TerminalPreviewState();
}

class _TerminalPreviewState extends State<_TerminalPreview> {
  final _terminal = Terminal(maxLines: 50);

  @override
  void initState() {
    super.initState();
    _terminal.write(
      '\x1b[32muser@server\x1b[0m:\x1b[34m~/project\x1b[0m\$ ls --color\r\n'
      '\x1b[34msrc\x1b[0m  \x1b[34mtest\x1b[0m  README.md  \x1b[32mbuild.sh\x1b[0m  \x1b[31marchive.tar.gz\x1b[0m\r\n'
      '\x1b[32muser@server\x1b[0m:\x1b[34m~/project\x1b[0m\$ echo "ünïcødé → ✓ 漢字"\r\nünïcødé → ✓ 漢字\r\n'
      '\x1b[32muser@server\x1b[0m:\x1b[34m~/project\x1b[0m\$ ',
    );
  }

  @override
  Widget build(BuildContext context) {
    final spec = TerminalThemes.byId(widget.profile.themeId);
    return ClipRRect(
      borderRadius: BorderRadius.circular(Theme.of(context).radiusMd),
      child: TerminalView(
        _terminal,
        theme: spec.theme,
        textStyle: TerminalThemes.style(widget.profile),
        cursorType: TerminalThemes.cursor(widget.profile.cursorStyle),
        readOnly: true,
        padding: const EdgeInsets.all(8),
      ),
    );
  }
}

class _SftpSettings extends ConsumerWidget {
  const _SftpSettings();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final update = _updater(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(
          'SFTP & transfers',
          'Defaults for new SFTP connections and for browsing files over an SSH connection. '
              'Each SFTP connection can change them.',
        ),
        SectionCard(
          title: 'Files',
          child: Column(
            children: [
              SettingRow(
                title: 'When a file already exists',
                description: 'Asked, replaced, skipped, or kept beside the new copy under a numbered name.',
                control: SizedBox(
                  width: 220,
                  child: AppSelect<TransferConflictPolicy>(
                    value: s.sftpConflictPolicy,
                    options: TransferConflictPolicy.values,
                    label: (v) => v.label,
                    onChanged: (v) => update((x) => x.copyWith(sftpConflictPolicy: v)),
                  ),
                ),
              ),
              SettingRow(
                title: 'Keep modification times',
                description: 'Copied files get the modification time of their source.',
                control: Switch(
                  value: s.sftpPreserveTimestamps,
                  onChanged: (v) => update((x) => x.copyWith(sftpPreserveTimestamps: v)),
                ),
              ),
              SettingRow(
                title: 'Show hidden files',
                description: 'Files and folders whose names start with a dot.',
                control: Switch(
                  value: s.sftpShowHiddenFiles,
                  onChanged: (v) => update((x) => x.copyWith(sftpShowHiddenFiles: v)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'Transfers',
          child: Column(
            children: [
              SettingRow(
                title: 'Transfers at once',
                description: 'The rest wait in the queue. Folder sizes are only measured when you ask.',
                control: _IntField(
                  value: s.transferConcurrency,
                  min: 1,
                  max: 8,
                  onChanged: (v) => update((x) => x.copyWith(transferConcurrency: v)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SshSettings extends ConsumerWidget {
  const _SshSettings();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final update = _updater(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('SSH', 'Defaults for new connections.'),
        SectionCard(
          child: Column(
            children: [
              SettingRow(
                title: 'Default username',
                description: PlatformInfo.localUserName.isEmpty
                    ? 'Filled in for new connections.'
                    : 'Empty uses your local user name (${PlatformInfo.localUserName}).',
                control: SizedBox(
                  width: 200,
                  child: _CommitTextField(
                    value: s.defaultUsername,
                    onCommit: (v) => update((x) => x.copyWith(defaultUsername: v.trim())),
                  ),
                ),
              ),
              SettingRow(
                title: 'Default port',
                control: _IntField(
                  value: s.defaultPort,
                  min: 1,
                  max: 65535,
                  onChanged: (v) => update((x) => x.copyWith(defaultPort: v)),
                ),
              ),
              SettingRow(
                title: 'Connect timeout (seconds)',
                description: 'Paused while a prompt (host key, password) is waiting for you.',
                control: _IntField(
                  value: s.connectTimeoutSeconds,
                  min: 1,
                  max: 300,
                  onChanged: (v) => update((x) => x.copyWith(connectTimeoutSeconds: v)),
                ),
              ),
              SettingRow(
                title: 'Keep-alive interval (seconds)',
                description: '0 disables keep-alive messages.',
                control: _IntField(
                  value: s.keepAliveSeconds,
                  min: 0,
                  max: 3600,
                  onChanged: (v) => update((x) => x.copyWith(keepAliveSeconds: v)),
                ),
              ),
              SettingRow(
                title: 'Unknown host keys',
                description: 'A changed key always asks you first, whatever this says.',
                control: SizedBox(
                  width: 260,
                  child: AppSelect<HostKeyPolicy>(
                    value: s.hostKeyPolicy,
                    options: HostKeyPolicy.values,
                    label: (v) => v.label,
                    onChanged: (v) => update((x) => x.copyWith(hostKeyPolicy: v)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'OpenSSH config',
          child: Row(
            children: [
              Expanded(
                child: const Text(
                  'Create connections from ~/.ssh/config, following Include, ProxyJump and IdentityFile.',
                ).small().muted(),
              ),
              OutlineButton(
                size: ButtonSize.small,
                onPressed: () => showSshConfigImport(context, ref),
                child: const Text('Import connections…'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Security extends ConsumerStatefulWidget {
  const _Security();
  @override
  ConsumerState<_Security> createState() => _SecurityState();
}

class _SecurityState extends ConsumerState<_Security> {
  Future<void> _enableLock() async {
    final pass = await promptText(
      context,
      title: 'Set app passphrase',
      label: 'Passphrase (at least 6 characters)',
      obscure: true,
      confirmLabel: 'Next',
    );
    if (pass == null || !mounted) return;
    final again = await promptText(
      context,
      title: 'Confirm passphrase',
      label: 'Passphrase',
      obscure: true,
      confirmLabel: 'Enable lock',
    );
    if (again == null || !mounted) return;
    if (pass != again) return showError(context, AppException(FailureKind.validation, 'Passphrases do not match.'));
    final ok = await guarded(context, () async {
      await ref.read(appLockVaultProvider).setPassphrase(pass);
      return true;
    });
    if (ok == true) await _updater(ref)((x) => x.copyWith(appLockEnabled: true));
  }

  Future<void> _disableLock() async {
    final pass = await promptText(
      context,
      title: 'Disable app lock',
      label: 'Current passphrase',
      obscure: true,
      confirmLabel: 'Disable',
    );
    if (pass == null || !mounted) return;
    if (!await ref.read(appLockVaultProvider).verify(pass)) {
      if (mounted) showError(context, AppException(FailureKind.validation, 'Incorrect passphrase.'));
      return;
    }
    await ref.read(biometricUnlockProvider.notifier).disable();
    await ref.read(appLockVaultProvider).clear();
    await _updater(ref)((x) => x.copyWith(appLockEnabled: false));
  }

  /// A new passphrase turns biometric unlock off: its key belonged to the
  /// old one.
  Future<void> _changePassphrase() async {
    final current = await promptText(
      context,
      title: 'Change app passphrase',
      label: 'Current passphrase',
      obscure: true,
      confirmLabel: 'Next',
    );
    if (current == null || !mounted) return;
    final ok = await guarded(context, () => ref.read(appLockVaultProvider).verify(current));
    if (ok != true) {
      if (ok == false && mounted) showError(context, AppException(FailureKind.validation, 'Incorrect passphrase.'));
      return;
    }
    if (!mounted) return;
    final pass = await promptText(
      context,
      title: 'New app passphrase',
      label: 'Passphrase (at least 6 characters)',
      obscure: true,
      help: ref.read(settingsProvider).appLockBiometric
          ? 'Biometric unlock turns off; turn it on again afterwards.'
          : null,
      confirmLabel: 'Next',
    );
    if (pass == null || !mounted) return;
    final again = await promptText(
      context,
      title: 'Confirm passphrase',
      label: 'Passphrase',
      obscure: true,
      confirmLabel: 'Change',
    );
    if (again == null || !mounted) return;
    if (pass != again) return showError(context, AppException(FailureKind.validation, 'Passphrases do not match.'));
    final done = await guarded(context, () async {
      if (pass.length < 6) throw AppException(FailureKind.validation, 'Use at least 6 characters.');
      await ref.read(biometricUnlockProvider.notifier).disable();
      await ref.read(appLockVaultProvider).setPassphrase(pass);
      return true;
    });
    if (done == true && mounted) showSuccess(context, 'App passphrase changed.');
  }

  Future<void> _setBiometric(bool on) async {
    final bio = ref.read(biometricUnlockProvider.notifier);
    if (!on) return bio.disable();
    final pass = await promptText(
      context,
      title: 'Turn on ${biometricLabel(ref.read(biometricOsProvider))}',
      label: 'App passphrase',
      obscure: true,
      help:
          'Then confirm with ${biometricLabel(ref.read(biometricOsProvider))}. The passphrase is still needed once after every start.',
      confirmLabel: 'Next',
    );
    if (pass == null || pass.isEmpty || !mounted) return;
    final outcome = await guarded(context, () => bio.enable(pass));
    if (outcome == null || !mounted) return;
    if (outcome == BiometricOutcome.success) {
      showSuccess(context, 'Biometric unlock is on.');
      return;
    }
    // Closing the prompt is the user's own answer; nothing to report.
    final why = outcome == BiometricOutcome.failed
        ? 'Not recognized.'
        : outcomeText(outcome, ref.read(biometricOsProvider))?.replaceAll(' Use the passphrase.', '');
    if (why != null) {
      showError(context, AppException(FailureKind.notAllowed, why), title: 'Biometric unlock stays off');
    }
  }

  Future<void> _setDeviceCredential(bool allow) async {
    final bio = ref.read(biometricUnlockProvider.notifier);
    if (!allow) return bio.setDeviceCredential(false);
    final pass = await promptText(
      context,
      title: 'Also accept the device PIN or password',
      label: 'App passphrase',
      obscure: true,
      confirmLabel: 'Allow',
    );
    if (pass == null || pass.isEmpty || !mounted) return;
    await guarded(context, () => bio.setDeviceCredential(true, passphrase: pass));
  }

  List<Widget> _biometricRows(AppSettings s) {
    final status = ref.watch(capabilityRegistryProvider).status(Capability.biometricUnlock);
    final os = ref.watch(biometricOsProvider);
    final label = biometricLabel(os);
    if (!status.usable) {
      return [SettingRow(title: 'Biometric unlock', description: status.detail, control: const Text('Unavailable'))];
    }
    final availability = ref.watch(biometricAvailabilityProvider);
    final notice = ref.watch(biometricUnlockProvider.select((b) => b.notice));
    final usable = availability.value == BiometricAvailability.available;
    final description = [
      if (notice != null && !s.appLockBiometric)
        notice
      else if (availability.hasValue && !usable && !s.appLockBiometric)
        availabilityText(availability.value!, os)
      else
        status.detail,
    ].join(' ');
    return [
      SettingRow(
        title: 'Unlock with $label',
        description: description,
        control: Switch(
          value: s.appLockBiometric,
          // Off always works; on needs a device that can prompt.
          onChanged: s.appLockBiometric || usable ? _setBiometric : null,
        ),
      ),
      if (s.appLockBiometric && os != HostOs.windows)
        SettingRow(
          title: 'Also accept the device PIN or password',
          description: 'When off, only a fingerprint or face is accepted.',
          control: Switch(value: s.appLockBiometricDeviceCredential, onChanged: _setDeviceCredential),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final storage = ref.watch(secretStoreStatusProvider);
    final update = _updater(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Security'),
        SectionCard(
          title: 'Credential store',
          child: Row(
            children: [
              StatusDot(color: storage.isAvailable ? StatusColors.online : StatusColors.error),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      storage.isAvailable
                          ? '${PlatformInfo.credentialStoreName} is available'
                          : 'Credential store unavailable',
                    ).small().medium(),
                    Text(
                      storage.detail ?? 'Passwords, private keys and passphrases are stored only there. The application database holds references, never secret values.',
                    ).xSmall().muted(),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'App lock',
          child: Column(
            children: [
              SettingRow(
                title: 'Require a passphrase to use the app',
                description:
                    'Locks the window at startup and after inactivity. Open sessions keep running while locked.',
                control: Switch(value: s.appLockEnabled, onChanged: (v) => v ? _enableLock() : _disableLock()),
              ),
              if (s.appLockEnabled) ...[
                SettingRow(
                  title: 'Lock after inactivity (minutes)',
                  description: '0 locks only at startup or manually.',
                  control: _IntField(
                    value: s.autoLockMinutes,
                    min: 0,
                    max: 1440,
                    onChanged: (v) => update((x) => x.copyWith(autoLockMinutes: v)),
                  ),
                ),
                ..._biometricRows(s),
                SettingRow(
                  title: 'App passphrase',
                  control: OutlineButton(
                    size: ButtonSize.small,
                    onPressed: _changePassphrase,
                    child: const Text('Change passphrase…'),
                  ),
                ),
                SettingRow(
                  title: 'Lock now',
                  description: 'Open sessions keep running.',
                  control: OutlineButton(
                    size: ButtonSize.small,
                    onPressed: () => ref.read(appLockProvider.notifier).lock(),
                    child: const Text('Lock'),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'Backups',
          child: SettingRow(
            title: 'Encrypt exports by default',
            control: Switch(
              value: s.encryptBackupsByDefault,
              onChanged: (v) => update((x) => x.copyWith(encryptBackupsByDefault: v)),
            ),
          ),
        ),
      ],
    );
  }
}

/// A number of days from [choices]; a stored value outside them stays
/// selectable.
class _DaysSelect extends StatelessWidget {
  const _DaysSelect({required this.value, required this.choices, required this.onChanged});
  final int value;
  final List<int> choices;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = {...choices, value}.toList()..sort();
    return SizedBox(
      width: 140,
      child: AppSelect<int>(
        value: value,
        options: options,
        label: (d) => d % 365 == 0 ? plural(d ~/ 365, 'year') : plural(d, 'day'),
        onChanged: (d) {
          if (d != null) onChanged(d);
        },
      ),
    );
  }
}

class _Data extends ConsumerWidget {
  const _Data();

  Future<void> _backupDb(BuildContext context, WidgetRef ref) async {
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').substring(0, 19);
    final saved = await guarded(
      context,
      () => saveFileAs(
        fileName: 'handu-link-$stamp.sqlite',
        directoryTitle: 'Choose a folder for the database backup',
        write: (path) => ref.read(databaseProvider).backupTo(path),
      ),
      errorTitle: 'Backup failed',
    );
    if (saved == null) return;
    await ref
        .read(activityRecorderProvider)
        .record(
          ActivityCategory.configuration,
          'database_backup',
          outcome: ActivityOutcome.success,
          summary: 'Backed up the database',
          target: saved,
        );
    if (context.mounted) showSuccess(context, 'Database backed up to $saved');
  }

  Future<void> _restoreDb(BuildContext context, WidgetRef ref) async {
    await guarded(
      context,
      () => withPickedFile(title: 'Select a database backup', read: (path) => _scheduleRestore(context, ref, path)),
    );
  }

  Future<void> _scheduleRestore(BuildContext context, WidgetRef ref, String path) async {
    if (!context.mounted) return;
    final problem = DatabaseOpener.validateBackup(path);
    if (problem != null) return showError(context, AppException(FailureKind.validation, 'Cannot restore: $problem'));
    // Unlike an import, a restore checks nothing the backup holds, so it is
    // for the user's own backups only.
    final ok = await confirmDialog(
      context,
      title: 'Restore this backup?',
      message:
          'Restore only a backup you made. After restarting, all connections, groups, snippets, rules and '
          'known hosts are replaced by the backup, and its settings and the host keys it trusts come with it, '
          'unchecked: forwarding rules set to start automatically do so, and the app may reopen its last '
          'workspace and connect at start. '
          'The current database is kept next to it as a .before-restore file. '
          'Passwords and keys stay in ${PlatformInfo.credentialStoreName}; ones deleted since the backup will be missing.',
      confirmLabel: 'Restore on restart',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final dbPath = ref.read(startupInfoProvider).databasePath;
    await File(path).copy(DatabaseOpener.pendingRestorePath(dbPath));
    await ref
        .read(activityRecorderProvider)
        .record(
          ActivityCategory.configuration,
          'database_restore_scheduled',
          outcome: ActivityOutcome.info,
          summary: 'Chose a database backup to restore at the next start',
          target: path,
        );
    if (context.mounted) showInfo(context, 'Restart ${AppIdentity.name} to complete the restore.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(startupInfoProvider);
    final s = ref.watch(settingsProvider);
    final update = _updater(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Backup & data'),
        if (info.recoveredDatabase != null) ...[
          ErrorPanel(
            message: 'The database was damaged and has been reset.',
            hint: 'The damaged file was kept at ${info.recoveredDatabase}. Restore a backup below if you have one.',
          ),
          const SizedBox(height: Space.md),
        ],
        if (info.upgradeCopy != null) ...[
          NoticePanel(
            message: 'The database was upgraded for this version.',
            hint:
                'A copy of the previous database was kept at ${info.upgradeCopy}. '
                'To go back to an older version of the app, restore that copy below.',
          ),
          const SizedBox(height: Space.md),
        ],
        SectionCard(
          title: 'Portable export',
          child: Column(
            children: [
              SettingRow(
                title: 'Export',
                description: 'JSON, encrypted or not and with or without credentials, or an OpenSSH config.',
                control: OutlineButton(
                  size: ButtonSize.small,
                  onPressed: () => showExportDialog(context, ref),
                  child: const Text('Export…'),
                ),
              ),
              SettingRow(
                title: 'Import',
                description: 'Merge a handuLINK export into this installation.',
                control: OutlineButton(
                  size: ButtonSize.small,
                  onPressed: () => importJsonExport(context, ref),
                  child: const Text('Import…'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'Database backup',
          child: Column(
            children: [
              SettingRow(
                title: 'Back up database',
                description: 'A consistent SQLite copy. Passwords and keys are not in it.',
                control: OutlineButton(
                  size: ButtonSize.small,
                  onPressed: () => _backupDb(context, ref),
                  child: const Text('Back up…'),
                ),
              ),
              SettingRow(
                title: 'Restore database',
                description: 'Checked first, then applied the next time the app starts.',
                control: OutlineButton(
                  size: ButtonSize.small,
                  onPressed: () => _restoreDb(context, ref),
                  child: const Text('Restore…'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'History',
          child: Column(
            children: [
              SettingRow(
                title: 'Record activity',
                description:
                    'Keeps a local, redacted list of connections, transfers and changes, shown under Activity. '
                    'It stays on this computer unless you export it or back up the database.',
                control: Switch(
                  value: s.recordActivity,
                  onChanged: (v) => update((x) => x.copyWith(recordActivity: v)),
                ),
              ),
              SettingRow(
                title: 'Keep activity for',
                control: _DaysSelect(
                  value: s.activityRetentionDays,
                  choices: const [30, 90, 180, 365],
                  onChanged: (v) => update((x) => x.copyWith(activityRetentionDays: v)),
                ),
              ),
              SettingRow(
                title: 'Keep monitoring samples for',
                control: _DaysSelect(
                  value: s.metricRetentionDays,
                  choices: const [1, 7, 30, 90],
                  onChanged: (v) => update((x) => x.copyWith(metricRetentionDays: v)),
                ),
              ),
              SettingRow(
                title: 'Clear connection history',
                description: 'Removes session history and health data. Connections are kept.',
                control: DestructiveButton(
                  size: ButtonSize.small,
                  onPressed: () async {
                    final ok = await confirmDialog(
                      context,
                      title: 'Clear connection history?',
                      message: 'Every session history entry is deleted. Connections are kept. This cannot be undone.',
                      confirmLabel: 'Clear history',
                      destructive: true,
                    );
                    if (ok && context.mounted) {
                      await guarded(context, () => ref.read(historyRepositoryProvider).clear());
                    }
                  },
                  child: const Text('Clear history…'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'Database file',
          child: Row(
            children: [
              Expanded(
                child: SelectableText(info.databasePath, style: const TextStyle(fontFamily: monoFont, fontSize: 12)),
              ),
              IconAction(
                icon: LucideIcons.copy,
                tooltip: 'Copy database path',
                onPressed: () => copyText(context, info.databasePath, 'Database path copied'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Shortcuts extends ConsumerWidget {
  const _Shortcuts();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keymap = ref.watch(keymapProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(
          'Keyboard shortcuts',
          PlatformInfo.isMacOS ? null : 'Ctrl+Shift is used so plain Ctrl keys still reach the shell.',
        ),
        SectionCard(
          child: Column(
            children: [
              for (final c in AppCommand.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(child: Text(c.label).small()),
                      if (keymap.labelFor(c).isEmpty)
                        const Text('In the command palette').xSmall().muted()
                      else
                        KeyHint(keymap.labelFor(c)),
                    ],
                  ),
                ),
              const Divider(),
              for (final (label, keys) in [
                ('Copy (terminal)', PlatformInfo.isMacOS ? '⌘C' : 'Ctrl+Shift+C'),
                ('Paste (terminal)', PlatformInfo.isMacOS ? '⌘V' : 'Ctrl+Shift+V'),
                ('Select all (terminal)', PlatformInfo.isMacOS ? '⌘A' : 'Ctrl+Shift+A'),
                ('Scroll page', 'Shift+PgUp / PgDn'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(child: Text(label).small()),
                      KeyHint(keys),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _About extends ConsumerWidget {
  const _About();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(startupInfoProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Row(
            children: [
              Image.asset(
                'assets/branding/logo.png',
                width: 72,
                height: 72,
                filterQuality: FilterQuality.medium,
                semanticLabel: '${AppIdentity.name} logo',
              ),
              const SizedBox(width: Space.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, child: const Text(AppIdentity.name).large().semiBold()),
                    const SizedBox(height: Space.xxs),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Version '),
                          TextSpan(
                            text: info.buildNumber.isEmpty ? info.version : '${info.version} (${info.buildNumber})',
                            style: const TextStyle(fontFamily: monoFont),
                          ),
                        ],
                      ),
                    ).small().muted(),
                    const Text('Licensed under the ${AppIdentity.licenseName}').small().muted(),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SectionCard(
          title: 'Developed by ${AppIdentity.developerName}',
          child: Column(
            children: [
              _LinkRow(icon: LucideIcons.user, label: 'GitHub profile', url: AppIdentity.developerUrl),
              _LinkRow(
                icon: LucideIcons.mail,
                label: 'Email',
                url: 'mailto:${AppIdentity.developerEmail}',
                text: AppIdentity.developerEmail,
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        const UpdateSection(),
        const SizedBox(height: Space.md),
        const ReleaseNotesSection(),
        const SizedBox(height: Space.md),
        const SectionCard(
          title: 'Project',
          child: Column(
            children: [
              _LinkRow(icon: LucideIcons.code, label: 'Source code', url: AppIdentity.repositoryUrl),
              _LinkRow(icon: LucideIcons.scale, label: 'License', url: AppIdentity.licenseUrl),
              _LinkRow(icon: LucideIcons.download, label: 'Downloads and new versions', url: AppIdentity.releasesUrl),
              _LinkRow(icon: LucideIcons.bug, label: 'Report a problem', url: AppIdentity.issuesUrl),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'About this app',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'An offline-first SSH client. No account, no cloud sync and no telemetry. '
                'Connections, groups and settings live in a local SQLite database; passwords and keys are kept in the system\'s secure storage '
                '(Keychain, Secret Service, Keystore-protected storage, or a DPAPI-encrypted file on Windows).\n\n'
                'Built with Flutter, shadcn_flutter, dartssh2 and xterm.',
              ),
              const SizedBox(height: Space.md),
              OutlineButton(
                size: ButtonSize.small,
                leading: const Icon(LucideIcons.scale, size: 14),
                onPressed: () => showAppDialog<void>(context, (_) => const _LicensesDialog()),
                child: const Text('Open-source licenses'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A labelled link that opens in the browser or mail app.
class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.icon, required this.label, required this.url, this.text});
  final IconData icon;
  final String label;
  final String url;
  final String? text;

  Future<void> _open(BuildContext context) => guarded(context, () async {
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on PlatformException {
      // Reported below: no handler is as good as a failed launch.
    }
    if (!opened) throw AppException(FailureKind.unknown, 'Could not open $url');
  });

  @override
  Widget build(BuildContext context) {
    final link = text ?? url.replaceFirst('https://', '');
    if (Layout.isPhone(context)) {
      return _PhoneLinkRow(
        label: label,
        onOpen: () => _open(context),
        child: Row(
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(label).small(), Text(link).xSmall().muted()],
              ),
            ),
            const Icon(LucideIcons.externalLink, size: 15),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(label).small()),
          LinkButton(size: ButtonSize.small, onPressed: () => _open(context), child: Text(link)),
        ],
      ),
    );
  }
}

/// A whole-row link on phones: announced as a link that opens the browser,
/// reachable by keyboard, with a visible focus ring.
class _PhoneLinkRow extends StatefulWidget {
  const _PhoneLinkRow({required this.label, required this.onOpen, required this.child});
  final String label;
  final VoidCallback onOpen;
  final Widget child;

  @override
  State<_PhoneLinkRow> createState() => _PhoneLinkRowState();
}

class _PhoneLinkRowState extends State<_PhoneLinkRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      link: true,
      button: true,
      label: '${widget.label}, opens in browser',
      excludeSemantics: true,
      onTap: widget.onOpen,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onOpen())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpen,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: Space.sm, horizontal: Space.xs),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(theme.radiusMd),
              border: Border.all(color: _focused ? theme.colorScheme.ring : const Color(0x00000000), width: 2),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Licence notices of the bundled packages, which their licences require
/// to ship with the app.
class _LicensesDialog extends StatefulWidget {
  const _LicensesDialog();
  @override
  State<_LicensesDialog> createState() => _LicensesDialogState();
}

class _LicensesDialogState extends State<_LicensesDialog> {
  // The app's own licence first, then the bundled packages and fonts.
  late final Future<List<LicenseEntry>> _entries = LicenseRegistry.licenses.toList().then(
    (entries) => [_ownLicence, ...entries],
  );

  static const _ownLicence = LicenseEntryWithLineBreaks(
    [AppIdentity.name],
    '''
Copyright ${AppIdentity.developerName}

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.''',
  );

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: 'Open-source licenses',
      width: 680,
      actions: [OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
      child: SizedBox(
        height: 420,
        child: FutureBuilder(
          future: _entries,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Center(child: Text('The license list could not be read.'));
            final entries = snapshot.data;
            if (entries == null) return const Center(child: CircularProgressIndicator());
            return ListView.builder(
              itemCount: entries.length,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.only(bottom: Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entries[i].packages.join(', ')).semiBold(),
                    const SizedBox(height: Space.xs),
                    Text(entries[i].paragraphs.map((p) => p.text).join('\n\n')).xSmall().muted(),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
