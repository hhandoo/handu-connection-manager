import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/common.dart';

/// The sections of the connection editor (and of the group editor, which
/// shows the same rows), in order.
enum ProfileSection {
  general('General'),
  login('Login'),
  route('Route'),
  session('Session'),
  safety('Safety'),
  advanced('Advanced');

  const ProfileSection(this.title);
  final String title;
}

/// Where a setting's value comes from, for a row that a group can set.
class Inheritance<T> {
  const Inheritance({required this.groupName, required this.value, required this.valueLabel, required this.inherited});

  /// The nearest group that sets the value.
  final String groupName;

  /// The group's value, and how to show it.
  final T value;
  final String valueLabel;

  /// Whether the connection takes the group's value now.
  final bool inherited;
}

/// One setting of a connection that a group can also set.
///
/// Without [inheritance] (no group sets it) this is an ordinary labelled
/// field around [child]. With it, the row either shows the group's value
/// with "Override", or [child] with "Use group's value", and
/// [onInheritChanged] switches between the two.
class InheritableRow<T> extends StatelessWidget {
  const InheritableRow({
    super.key,
    required this.label,
    required this.child,
    this.help,
    this.error,
    this.trailing,
    this.inheritance,
    this.onInheritChanged,
    this.inheritLabel = 'Use group\'s value',
  });

  final String label;

  /// The button that goes back to the inherited value.
  final String inheritLabel;

  /// The connection's own value editor.
  final Widget child;
  final String? help;

  /// What is wrong with the connection's own value, if anything.
  final String? error;
  final Widget? trailing;
  final Inheritance<T>? inheritance;
  final ValueChanged<bool>? onInheritChanged;

  bool get inherited => inheritance?.inherited ?? false;

  @override
  Widget build(BuildContext context) {
    final from = inheritance;
    if (from == null) return LabeledField(label: label, help: help, error: error, trailing: trailing, child: child);
    final toggle = onInheritChanged == null
        ? null
        : GhostButton(
            size: ButtonSize.small,
            onPressed: () => onInheritChanged!(!from.inherited),
            child: Text(from.inherited ? 'Override' : inheritLabel),
          );
    if (!from.inherited) {
      return LabeledField(
        label: label,
        help: help ?? 'Overrides "${from.groupName}" (${from.valueLabel}).',
        error: error,
        trailing: _trailing(toggle),
        child: child,
      );
    }
    final theme = Theme.of(context);
    return LabeledField(
      label: label,
      trailing: _trailing(toggle),
      help: help,
      child: Semantics(
        label: '$label: ${from.valueLabel}, inherited from ${from.groupName}',
        child: ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs + 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.muted,
              borderRadius: BorderRadius.circular(theme.radiusMd),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.folderDown, size: 13, color: theme.colorScheme.mutedForeground),
                const SizedBox(width: Space.sm),
                Expanded(child: Text(from.valueLabel, maxLines: 1, overflow: TextOverflow.ellipsis).small()),
                const SizedBox(width: Space.sm),
                Text('inherited from ${from.groupName}').xSmall().muted(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget? _trailing(Widget? toggle) {
    if (toggle == null) return trailing;
    if (trailing == null) return toggle;
    return Row(mainAxisSize: MainAxisSize.min, children: [trailing!, toggle]);
  }
}

/// A text field of the profile forms: no autocorrect or suggestions (host
/// names and commands must arrive exactly as typed), an error drawn in the
/// border and written under the field, above the help.
class ProfileTextField extends StatelessWidget {
  const ProfileTextField({
    super.key,
    required this.label,
    required this.controller,
    this.error,
    this.placeholder,
    this.help,
    this.mono = false,
    this.number = false,
    this.maxLines = 1,
    this.autofocus = false,
  });

  final String label;
  final TextEditingController controller;
  final String? error;
  final String? placeholder;
  final String? help;
  final bool mono;
  final bool number;
  final int? maxLines;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => LabeledField(
    label: label,
    help: help,
    error: error,
    child: TextField(
      controller: controller,
      autofocus: autofocus,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: number ? TextInputType.number : null,
      placeholder: placeholder == null ? null : Text(placeholder!),
      maxLines: maxLines,
      style: mono ? const TextStyle(fontFamily: monoFont, fontSize: 14) : null,
      border: error != null ? Border.all(color: Theme.of(context).colorScheme.destructive) : null,
    ),
  );
}

/// A checkbox with its label, read out as a toggle.
class ProfileCheckbox extends StatelessWidget {
  const ProfileCheckbox({super.key, required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => ToggleSemantics(
    child: Checkbox(
      state: value ? CheckboxState.checked : CheckboxState.unchecked,
      onChanged: (s) => onChanged(s == CheckboxState.checked),
      // Flexible, so a long label wraps instead of running past the edge.
      trailing: Flexible(child: Text(label).small()),
    ),
  );
}

/// Puts the cursor in the first text field under [context], if there is
/// one: after a failed save, the field to fix takes the keyboard.
void focusFirstTextField(BuildContext context) {
  if (context is! Element) return;
  var done = false;
  void visit(Element e) {
    if (done) return;
    final widget = e.widget;
    if (widget is EditableText) {
      widget.focusNode.requestFocus();
      done = true;
      return;
    }
    e.visitChildren(visit);
  }

  context.visitChildren(visit);
}
