import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../domain/entities/connection_profile.dart';
import '../layout.dart';

/// Small filled circle used for connection state.
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.color, this.size = 8, this.pulse = false, this.semanticLabel});
  final Color color;
  final double size;
  final bool pulse;

  /// The state in words, for screen readers; the colour alone says nothing
  /// to them. Leave it out where nearby text says it already.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    // With reduced motion the dot holds still; the state is said in words.
    final dot = _dot(animate: pulse && !Motion.reduced(context));
    if (semanticLabel == null) return dot;
    return Semantics(label: semanticLabel, child: dot);
  }

  Widget _dot({required bool animate}) {
    final dot = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: size)],
      ),
    );
    if (!animate) return dot;
    return _Pulse(child: dot);
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: Tween(begin: 0.35, end: 1.0).animate(_c), child: widget.child);
}

/// Page title row with optional actions, used at the top of every screen.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const [], this.icon});
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final decoration = BoxDecoration(
      border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [Text(title).large().semiBold(), if (subtitle != null) Text(subtitle!).small().muted()],
    );
    // The title above the actions, which wrap onto as many lines as they
    // need.
    Widget stacked({Widget? leading}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (leading == null)
          text
        else
          Row(
            children: [
              leading,
              Expanded(child: text),
            ],
          ),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          Wrap(spacing: Space.sm, runSpacing: Space.sm, children: actions),
        ],
      ],
    );
    if (Layout.isPhone(context)) {
      return Container(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.md),
        decoration: decoration,
        child: stacked(),
      );
    }
    final leading = icon == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(right: Space.sm),
            child: Icon(icon, size: 18, color: theme.colorScheme.mutedForeground),
          );
    return Container(
      padding: const EdgeInsets.fromLTRB(Space.xl, Space.lg, Space.xl, Space.md),
      decoration: decoration,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Beside the title while there is room; below it in a narrow pane
          // or with large text, where one line of actions would squeeze the
          // title into a column taller than the page.
          if (actions.isNotEmpty && (constraints.maxWidth < 600 || largeText(context))) {
            return stacked(leading: leading);
          }
          return Row(
            children: [
              ?leading,
              Expanded(child: text),
              for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: Space.sm), actions[i]],
            ],
          );
        },
      ),
    );
  }
}

/// True when text is drawn at more than 1.5 times its size: where desktop
/// rows of buttons stop fitting beside their text and stack below it.
bool largeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(TypeScale.body) / TypeScale.body > 1.5;

/// Friendly empty state with an optional call to action.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        // Scrolls where there is little height: a phone held sideways.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: theme.colorScheme.muted,
                  borderRadius: BorderRadius.circular(theme.radiusLg),
                  border: Border.all(color: theme.colorScheme.border),
                ),
                child: Icon(icon, size: 22, color: theme.colorScheme.mutedForeground),
              ),
              const SizedBox(height: Space.lg),
              Text(title, textAlign: TextAlign.center).semiBold(),
              if (message != null) ...[
                const SizedBox(height: Space.xs),
                Text(message!, textAlign: TextAlign.center).small().muted(),
              ],
              if (action != null) ...[const SizedBox(height: Space.lg), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered spinner with an optional label.
class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.label});
  final String? label;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        if (label != null) ...[const SizedBox(height: Space.md), Text(label!).small().muted()],
      ],
    ),
  );
}

/// Inline error panel for failed loads.
class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.message, this.hint, this.onRetry});
  final String message;
  final String? hint;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.destructive.withValues(alpha: 0.08),
        border: Border.all(color: theme.colorScheme.destructive.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(theme.radiusMd),
      ),
      // Read out as it appears, since it replaces content without moving
      // focus. Retry stays outside, a button of its own.
      child: Semantics(
        container: true,
        liveRegion: true,
        label: hint == null ? 'Error: $message' : 'Error: ${_sentence(message)} $hint',
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(LucideIcons.circleAlert, size: 16, color: AppTheme.destructiveText(context))),
            const SizedBox(width: Space.sm),
            Expanded(
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text(message).small().medium(), if (hint != null) Text(hint!).xSmall().muted()],
                ),
              ),
            ),
            if (onRetry != null)
              Semantics(
                container: true,
                button: true,
                child: GhostButton(size: ButtonSize.small, onPressed: onRetry, child: const Text('Retry')),
              ),
          ],
        ),
      ),
    );
  }
}

/// [text] ending with a full stop, unless it already ends a sentence.
String _sentence(String text) => RegExp(r'[.!?:]$').hasMatch(text.trimRight()) ? text.trimRight() : '$text.';

enum NoticeTone { info, warning }

/// An inline notice: something the user should know that is not an error
/// (a kept copy of the database, an unencrypted protocol).
class NoticePanel extends StatelessWidget {
  const NoticePanel({super.key, required this.message, this.hint, this.tone = NoticeTone.info, this.action});
  final String message;
  final String? hint;
  final NoticeTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = tone == NoticeTone.warning ? StatusColors.warning : StatusColors.info;
    return Semantics(
      container: true,
      label: tone == NoticeTone.warning ? 'Warning' : 'Notice',
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          border: Border.all(color: color.withValues(alpha: 0.4)),
          borderRadius: BorderRadius.circular(theme.radiusMd),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(tone == NoticeTone.warning ? LucideIcons.triangleAlert : LucideIcons.info, size: 16, color: color),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(message).small().medium(), if (hint != null) Text(hint!).xSmall().muted()],
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// A heading that starts a group of fields in a form.
class FormSection extends StatelessWidget {
  const FormSection(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: Space.md, bottom: Space.sm),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Text(
              title,
              style: TextStyle(fontSize: TypeScale.caption, fontWeight: FontWeight.w600, color: cs.mutedForeground),
            ),
            const SizedBox(width: Space.sm),
            Expanded(child: Container(height: 1, color: cs.border)),
          ],
        ),
      ),
    );
  }
}

/// A form row: label above the control, then an error and help text below.
///
/// The visible label is the control's name for screen readers, and the
/// error and help are its hint, so a field is announced as "Host, edit
/// text, Error: …". Pass a problem with the value as [error], not as [help]:
/// it is drawn in the destructive text shade with an icon, so it does not
/// rely on the red border alone. Keep the red border on the field itself.
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child, this.help, this.trailing, this.error});
  final String label;
  final Widget child;
  final String? help;
  final Widget? trailing;

  /// What is wrong with the value, or null when nothing is.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    // Joined into one hint; a part that already ends a sentence gets no second period.
    final hint = [if (error != null) 'Error: $error', ?help]
        .map((s) => s.trimRight())
        .fold('', (a, b) => a.isEmpty ? b : (RegExp(r'[.!?…]$').hasMatch(a) ? '$a $b' : '$a. $b'));
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: ExcludeSemantics(child: Text(label).small().medium())),
              ?trailing,
            ],
          ),
          const SizedBox(height: Space.xs + 2),
          Semantics(label: label, hint: hint.isEmpty ? null : hint, child: child),
          // Read out as it appears (after a failed save), and again with the
          // field's hint when the field takes focus.
          if (error != null) ...[const SizedBox(height: Space.xs), FieldError(error, announce: true)],
          if (help != null) ...[
            const SizedBox(height: Space.xs),
            ExcludeSemantics(child: Text(help!).xSmall().muted()),
          ],
        ],
      ),
    );
  }
}

/// A problem with a field's value, under the field: an icon and the text in
/// the destructive text shade. [LabeledField] adds it for its `error`, read
/// out as it appears; the field's hint says it again on focus.
class FieldError extends StatelessWidget {
  const FieldError(this.message, {super.key, this.announce = false});
  final String message;

  /// Read out by itself; leave false where the field's hint carries it.
  final bool announce;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.destructiveText(context);
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(LucideIcons.circleAlert, size: TypeScale.caption, color: color),
        ),
        const SizedBox(width: Space.xs),
        Expanded(
          child: Text(
            message,
            style: TextStyle(fontSize: TypeScale.caption, color: color),
          ),
        ),
      ],
    );
    if (!announce) return ExcludeSemantics(child: row);
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Error: $message',
      child: ExcludeSemantics(child: row),
    );
  }
}

/// A settings-style row: title and description left, control right.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.title, this.description, required this.control});
  final String title;
  final String? description;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final toggle = ToggleSemantics.handles(control);
    final shown = toggle ? ToggleSemantics(child: control) : control;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm + 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(title).small().medium(), if (description != null) Text(description!).xSmall().muted()],
            ),
          ),
          const SizedBox(width: Space.lg),
          // Wide selects give way on a phone; switches keep their size.
          if (Layout.isPhone(context))
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.45),
              child: shown,
            )
          else
            shown,
        ],
      ),
    );
    // The title is the switch's name: read together, as one control.
    return toggle ? MergeSemantics(child: row) : row;
  }
}

/// Gives a shadcn [Switch] or [Checkbox] what a screen reader needs: its
/// on/off state and whether it can be changed. The library draws both
/// without any; its tap and focus are kept. Other widgets pass through.
class ToggleSemantics extends StatelessWidget {
  const ToggleSemantics({super.key, required this.child, this.label});
  final Widget child;

  /// Only for a control that no visible text names. A checkbox's own
  /// trailing text, or a [SettingRow]'s title, is read already.
  final String? label;

  static bool handles(Widget control) => control is Switch || control is Checkbox;

  @override
  Widget build(BuildContext context) => switch (child) {
    Switch(:final value, :final onChanged, :final enabled) => Semantics(
      container: true,
      toggled: value,
      enabled: (enabled ?? true) && onChanged != null,
      label: label,
      child: child,
    ),
    Checkbox(:final state, :final onChanged, :final enabled) => Semantics(
      container: true,
      checked: state == CheckboxState.checked,
      mixed: state == CheckboxState.indeterminate,
      enabled: (enabled ?? true) && onChanged != null,
      label: label,
      child: child,
    ),
    _ => child,
  };
}

/// Bordered section card used in settings, dashboard and detail panes.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.trailing, required this.child, this.padding});
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border.all(color: theme.colorScheme.border),
        borderRadius: BorderRadius.circular(theme.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.md, Space.xs),
              child: Row(
                children: [
                  Expanded(child: Text(title!).small().semiBold()),
                  ?trailing,
                ],
              ),
            ),
          Padding(padding: padding ?? const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, Space.md), child: child),
        ],
      ),
    );
  }
}

/// Small ghost icon button with tooltip. It is never smaller than
/// [Targets.minDesktop] square on a desktop, so neighbours in a toolbar do
/// not crowd each other's target; on a touch screen it is larger still.
class IconAction extends StatelessWidget {
  const IconAction({super.key, required this.icon, required this.tooltip, this.onPressed, this.size = 15, this.color});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final touch = Layout.isTouch(context);
    return Tooltip(
      tooltip: (_) => TooltipContainer(child: Text(tooltip)),
      // Screen readers announce the tooltip as the button's name.
      child: MergeSemantics(
        child: Semantics(
          button: true,
          enabled: onPressed != null,
          label: tooltip,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: Targets.minDesktop, minHeight: Targets.minDesktop),
            child: IconButton.ghost(
              icon: Icon(icon, size: touch ? size + 3 : size, color: color),
              size: touch ? ButtonSize.normal : ButtonSize.small,
              density: touch ? ButtonDensity.icon : ButtonDensity.iconDense,
              onPressed: onPressed,
            ),
          ),
        ),
      ),
    );
  }
}

/// A name followed by its [Pill]s. The name is cut short when it is too long,
/// and pills that do not fit beside it move to the next line.
class TitleWithPills extends StatelessWidget {
  const TitleWithPills({super.key, required this.title, required this.pills});
  final Widget title;
  final List<Widget> pills;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Padding(padding: const EdgeInsets.only(right: 4), child: title),
      ...pills,
    ],
  );
}

/// Compact coloured label (environment, tags).
class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, this.color, this.maxWidth = double.infinity});
  final String label;
  final Color? color;

  /// Longer labels are cut short.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.mutedForeground;
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(theme.radiusSm),
        border: Border.all(color: c.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: StatusColors.text(c, theme.brightness),
          fontSize: TypeScale.chip,
          fontWeight: FontWeight.w500,
          height: 1.4,
        ),
      ),
    );
  }
}

/// Keyboard shortcut hint ("⌘K").
class KeyHint extends StatelessWidget {
  const KeyHint(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    // Phones have no keyboard to press it on.
    if (Layout.isTouch(context)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: theme.colorScheme.muted,
        borderRadius: BorderRadius.circular(theme.radiusXs + 1),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: TypeScale.chip, color: theme.colorScheme.mutedForeground),
      ),
    );
  }
}

/// A heading over a group of rows in a list or a sidebar: sentence case,
/// small and quiet, so that it organises without shouting.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.label, {super.key, this.trailing, this.padding = EdgeInsets.zero});
  final String label;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: padding,
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: TypeScale.caption, fontWeight: FontWeight.w600, color: cs.mutedForeground),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// The environment rail: a bar in the environment's colour along the
/// leading edge of whatever belongs to that server (a row, a tab, a
/// terminal pane), so that production can be told apart at a glance.
/// Keeps its width but draws nothing for a server with no environment, so
/// that rows with and without one stay aligned.
class EnvironmentRail extends StatelessWidget {
  const EnvironmentRail({super.key, required this.environment, this.width = 3, this.height});
  final EnvironmentTag environment;
  final double width;

  /// Leave it out to fill the height the parent gives.
  final double? height;

  @override
  Widget build(BuildContext context) {
    if (environment == EnvironmentTag.none) return SizedBox(width: width, height: height);
    return Semantics(
      label: '${environment.label} environment',
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppTheme.environmentColor(environment.name),
          borderRadius: BorderRadius.circular(width),
        ),
      ),
    );
  }
}

/// A part of a page (Recent, Processes, Inventory): its title over a
/// hairline, then its content. Spacing and the line set it off, not a box;
/// use [SectionCard] only for a discrete object.
class PageSection extends StatelessWidget {
  const PageSection({super.key, required this.title, required this.child, this.trailing, this.inset = 0});
  final String title;
  final Widget child;
  final Widget? trailing;

  /// Indents the title to line up with content whose rows are padded.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Padding(
            padding: EdgeInsets.only(left: inset),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: TypeScale.body, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.xs),
        Container(height: 1, color: cs.border),
        const SizedBox(height: Space.sm),
        child,
      ],
    );
  }
}

/// What a [PressableRow] is doing, for its builder to draw.
class PressableState {
  const PressableState({required this.hovered, required this.focused, required this.pressed});
  final bool hovered;
  final bool focused;
  final bool pressed;

  /// Hovered or held down: the moment to light the row.
  bool get highlight => hovered || pressed;
}

/// A row that acts as a button: a list entry, a tile, a link to a page.
///
/// It takes keyboard focus and shows it with a [Targets.focusRingWidth]
/// ring in `colorScheme.ring`, acts on Enter, Numpad Enter and Space as
/// well as a tap, shows the click cursor, and is one button to a screen
/// reader, named by [label]. [builder] draws the row and is told whether it
/// is hovered, focused or pressed.
class PressableRow extends StatefulWidget {
  const PressableRow({
    super.key,
    required this.label,
    required this.onPressed,
    required this.builder,
    this.selected,
    this.onSecondaryTapUp,
    this.onLongPress,
    this.borderRadius,
    this.focusNode,
    this.autofocus = false,
    this.link = false,
  });

  /// The row's name for screen readers; the row's own text is not read.
  final String label;

  /// Null disables the row.
  final VoidCallback? onPressed;
  final Widget Function(BuildContext context, PressableState state) builder;

  /// Whether the row is the current choice, for screen readers.
  final bool? selected;
  final GestureTapUpCallback? onSecondaryTapUp;
  final VoidCallback? onLongPress;

  /// Rounds the focus ring; defaults to the theme's medium radius.
  final BorderRadius? borderRadius;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Read as a link rather than a button: for a row that goes to a page.
  final bool link;

  @override
  State<PressableRow> createState() => _PressableRowState();
}

class _PressableRowState extends State<PressableRow> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  static const _keys = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
  };

  void _press(bool down) {
    if (_pressed != down) setState(() => _pressed = down);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onPressed = widget.onPressed;
    final enabled = onPressed != null;
    final state = PressableState(hovered: _hovered && enabled, focused: _focused, pressed: _pressed);
    return Semantics(
      container: true,
      button: !widget.link,
      link: widget.link,
      enabled: enabled,
      selected: widget.selected,
      label: widget.label,
      child: FocusableActionDetector(
        enabled: enabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        shortcuts: _keys,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onPressed?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          onTapDown: enabled ? (_) => _press(true) : null,
          onTapUp: enabled ? (_) => _press(false) : null,
          onTapCancel: enabled ? () => _press(false) : null,
          onSecondaryTapUp: widget.onSecondaryTapUp,
          onLongPress: widget.onLongPress,
          child: ExcludeSemantics(
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: widget.borderRadius ?? BorderRadius.circular(theme.radiusMd),
                border: _focused ? Border.all(color: theme.colorScheme.ring, width: Targets.focusRingWidth) : null,
              ),
              child: widget.builder(context, state),
            ),
          ),
        ),
      ),
    );
  }
}
