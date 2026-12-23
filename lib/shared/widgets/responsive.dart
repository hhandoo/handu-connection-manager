import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../core/platform/platform_info.dart';
import '../layout.dart';
import 'common.dart';

/// Form fields side by side on a desktop, below each other on a phone.
class FieldRow extends StatelessWidget {
  const FieldRow({super.key, required this.children, this.flex = const []});
  final List<Widget> children;

  /// Width shares on a desktop; missing entries count as 1.
  final List<int> flex;

  @override
  Widget build(BuildContext context) {
    if (Layout.isPhone(context)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: Space.md),
          Expanded(flex: i < flex.length ? flex[i] : 1, child: children[i]),
        ],
      ],
    );
  }
}

/// A list entry with buttons: at the right on a desktop, in a row of their
/// own below the text on a phone, and on a desktop with large text where
/// they do not fit.
class ActionRow extends StatelessWidget {
  const ActionRow({super.key, required this.child, required this.actions});
  final Widget child;
  final List<Widget> actions;

  /// Below this window width, with large text, a desktop row stacks its
  /// buttons: at the minimum window (960 px) a list's rows are about 680 px
  /// wide, too narrow for three buttons at twice the text size.
  static const _stackBelowWindowWidth = 1100.0;

  @override
  Widget build(BuildContext context) {
    if (Layout.isPhone(context)) {
      // Spacers are for the desktop row; a phone lays the buttons out itself.
      final buttons = actions.where((a) => a is! SizedBox && a is! Gap).toList();
      if (buttons.length <= 1 || buttons.every((b) => b is IconAction)) {
        // Icons are small enough to stay beside the title.
        return Row(
          children: [
            Expanded(child: child),
            ...buttons,
          ],
        );
      }
      if (buttons.any((b) => b is IconAction)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            child,
            const SizedBox(height: Space.sm),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.xs,
              runSpacing: Space.xs,
              children: buttons,
            ),
          ],
        );
      }
      // Two equal buttons a row, the last (the main one) full width when
      // the count is odd: aligned edges, nothing left hanging at one side.
      Widget cell(Widget b) => SizedBox(width: double.infinity, child: b);
      final rows = <Widget>[if (buttons.length.isOdd) cell(buttons.removeLast())];
      for (var i = 0; i < buttons.length; i += 2) {
        rows.add(
          Row(
            children: [
              Expanded(child: cell(buttons[i])),
              const SizedBox(width: Space.sm),
              Expanded(child: cell(buttons[i + 1])),
            ],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          child,
          const SizedBox(height: Space.md),
          for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: Space.sm), rows[i]],
        ],
      );
    }
    // With large text in a window too narrow for the buttons beside the
    // text, they go below it, right-aligned, wrapping as they need. Decided
    // by the window rather than a LayoutBuilder, because some lists measure
    // their rows' intrinsic height, which a LayoutBuilder cannot report.
    if (largeText(context) && MediaQuery.sizeOf(context).width < _stackBelowWindowWidth) {
      final buttons = actions.where((a) => a is! SizedBox && a is! Gap).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          child,
          if (buttons.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: buttons,
            ),
          ],
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: child),
        ...actions,
      ],
    );
  }
}

/// Horizontally scrolling choices that replace a side list on a phone.
class ChoiceStrip<T> extends StatelessWidget {
  const ChoiceStrip({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelect,
  });
  final List<T> options;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 2),
      itemCount: options.length,
      separatorBuilder: (_, _) => const SizedBox(width: Space.xs),
      itemBuilder: (context, i) {
        final o = options[i];
        return o == selected
            ? SecondaryButton(size: ButtonSize.small, onPressed: () => onSelect(o), child: Text(label(o)))
            : GhostButton(size: ButtonSize.small, onPressed: () => onSelect(o), child: Text(label(o)));
      },
    ),
  );
}

/// Opens [items] as a menu. The touch replacement for a right-click.
class MenuIconButton extends StatelessWidget {
  const MenuIconButton({
    super.key,
    required this.items,
    this.icon = LucideIcons.ellipsisVertical,
    this.size = 18,
    this.tooltip = 'More actions',
  });
  final List<MenuItem> Function() items;
  final IconData icon;
  final double size;

  /// Shown on hover, and the button's name for screen readers.
  final String tooltip;

  @override
  Widget build(BuildContext context) => Tooltip(
    tooltip: (_) => TooltipContainer(child: Text(tooltip)),
    child: MergeSemantics(
      child: Semantics(
        button: true,
        label: tooltip,
        child: Builder(
          builder: (context) => IconButton.ghost(
            icon: Icon(icon, size: size),
            density: ButtonDensity.icon,
            onPressed: () => showDropdown<void>(
              context: context,
              builder: (_) => DropdownMenu(children: items()),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Where menus and drop-downs open on Android, as sheets at the bottom.
/// Every route needs its own, so that Back closes the menu and not the route.
class MenuHost extends StatefulWidget {
  const MenuHost({super.key, required this.child});
  final Widget child;

  @override
  State<MenuHost> createState() => MenuHostState();
}

class MenuHostState extends State<MenuHost> {
  final _overlay = GlobalKey<DrawerOverlayState>();

  /// True while a menu covers this route.
  bool get isOpen {
    var found = false;
    // An open menu wraps the page behind it.
    _overlay.currentState?.backdropKey.currentContext?.visitAncestorElements((e) {
      found = e.widget is DrawerEntryWidget;
      return !found && e.widget is! DrawerOverlay;
    });
    return found;
  }

  // Every page and dialog passes through a host, so this is also where the
  // app's component themes (opaque focus rings, field outlines) are added.
  @override
  Widget build(BuildContext context) => AppComponentThemes(
    child: PlatformInfo.isAndroid
        // Menus go to the outermost host they can see. Without the boundary,
        // those of a dialog would open behind it, on the page.
        ? Data<DrawerLayerData>.boundary(
            child: DrawerOverlay(key: _overlay, child: widget.child),
          )
        : widget.child,
  );
}
