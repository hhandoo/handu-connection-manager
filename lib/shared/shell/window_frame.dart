import 'package:flutter/gestures.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:window_manager/window_manager.dart';

import '../../app/theme/app_theme.dart';
import '../../core/platform/app_window.dart';
import '../../core/platform/platform_info.dart';

/// The app's own window frame on Windows, Linux and macOS: the top bar is
/// the title bar, and the window buttons are drawn by the app.
///
/// Wraps everything the app shows (dialogs and the lock screen included),
/// so the buttons stay usable above them. Does nothing while the system
/// frame is in use, and on Android.
class WindowFrame extends StatelessWidget {
  const WindowFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: AppWindow.customFrame,
    builder: (context, custom, _) => custom ? _Frame(child: child) : child,
  );
}

class _Frame extends StatefulWidget {
  const _Frame({required this.child});
  final Widget child;

  @override
  State<_Frame> createState() => _FrameState();
}

class _FrameState extends State<_Frame> with WindowListener {
  bool _maximized = false;
  bool _focused = true;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    AppWindow.isMaximized().then((m) {
      if (mounted) setState(() => _maximized = m);
    });
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    final m = await AppWindow.isMaximized();
    if (mounted && m != _maximized) setState(() => _maximized = m);
  }

  @override
  void onWindowMaximize() => _refresh();
  @override
  void onWindowUnmaximize() => _refresh();
  @override
  void onWindowEnterFullScreen() => _refresh();
  @override
  void onWindowLeaveFullScreen() => _refresh();
  @override
  void onWindowRestore() => _refresh();
  @override
  void onWindowFocus() => setState(() => _focused = true);
  @override
  void onWindowBlur() => setState(() => _focused = false);

  @override
  Widget build(BuildContext context) {
    final mac = PlatformInfo.isMacOS;
    Widget body = Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        Positioned(
          top: 0,
          left: mac ? 0 : null,
          right: mac ? null : 0,
          height: Chrome.topBarHeight,
          child: mac
              ? MacWindowButtons(maximized: _maximized, focused: _focused)
              : WindowButtons(maximized: _maximized),
        ),
      ],
    );
    // The tree keeps one shape, maximized or not: only the border and the
    // resize edges come and go. Changing a parent above the app instead would
    // rebuild everything in it from scratch on each maximize and restore.
    if (PlatformInfo.isLinux) {
      // Without a system frame there is no border to grab or see.
      body = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: _maximized
            ? const BoxDecoration()
            : BoxDecoration(border: Border.all(color: Theme.of(context).colorScheme.border)),
        child: body,
      );
      return DragToResizeArea(resizeEdgeSize: 6, enableResizeEdges: _maximized ? const [] : null, child: body);
    }
    if (PlatformInfo.isWindows) {
      // Windows keeps the left, right and bottom borders; the top one went
      // with the title bar.
      return DragToResizeArea(
        resizeEdgeSize: 5,
        enableResizeEdges: _maximized ? const [] : const [ResizeEdge.topLeft, ResizeEdge.top, ResizeEdge.topRight],
        child: body,
      );
    }
    return body;
  }
}

/// Room for the window buttons at one end of a title bar, so nothing is
/// drawn under them. Zero wide when the system frame is in use.
class WindowButtonsSpace extends StatelessWidget {
  const WindowButtonsSpace({super.key, required this.leading});

  /// True for the start of the bar (where macOS has its buttons).
  final bool leading;

  static const windowsWidth = WindowButtons.buttonWidth * 3;
  static const macWidth = 76.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: AppWindow.customFrame,
    builder: (context, custom, _) {
      if (!custom || leading != PlatformInfo.isMacOS) return const SizedBox.shrink();
      return SizedBox(width: leading ? macWidth : windowsWidth);
    },
  );
}

/// Empty title bar space: dragging it moves the window, a double click
/// maximizes or restores it. Place it behind the bar's content so buttons
/// keep their own clicks. Nothing while the system frame is in use.
class WindowDragArea extends StatefulWidget {
  const WindowDragArea({super.key});

  @override
  State<WindowDragArea> createState() => _WindowDragAreaState();
}

class _WindowDragAreaState extends State<WindowDragArea> {
  Duration? _lastDown;
  Offset? _lastPosition;
  Offset? _pressedAt;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: AppWindow.customFrame,
    builder: (context, custom, _) {
      if (!custom) return const SizedBox.shrink();
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (e.buttons != kPrimaryButton) return;
          // A second press soon after the first, in about the same place.
          final last = _lastDown;
          final at = _lastPosition;
          if (last != null &&
              at != null &&
              e.timeStamp - last < kDoubleTapTimeout &&
              (e.position - at).distance < kDoubleTapSlop) {
            _lastDown = _pressedAt = null;
            AppWindow.toggleMaximize();
            return;
          }
          _lastDown = e.timeStamp;
          _lastPosition = _pressedAt = e.position;
        },
        // The system takes over once the pointer moves, as with its own
        // title bar; a plain click stays a click.
        onPointerMove: (e) {
          final from = _pressedAt;
          if (from == null || (e.position - from).distance < kTouchSlop / 4) return;
          _pressedAt = null;
          AppWindow.startDragging();
        },
        onPointerUp: (_) => _pressedAt = null,
        onPointerCancel: (_) => _pressedAt = null,
      );
    },
  );
}

/// Minimize, maximize or restore, and close: Windows and Linux.
class WindowButtons extends StatelessWidget {
  const WindowButtons({super.key, required this.maximized});
  final bool maximized;

  static const buttonWidth = 46.0;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const _CaptionButton(label: 'Minimize', icon: LucideIcons.minus, onPressed: AppWindow.minimize),
      _CaptionButton(
        label: maximized ? 'Restore' : 'Maximize',
        icon: maximized ? LucideIcons.copy : LucideIcons.square,
        iconSize: maximized ? 12 : 11,
        onPressed: AppWindow.toggleMaximize,
      ),
      const _CaptionButton(label: 'Close', icon: LucideIcons.x, onPressed: AppWindow.close, close: true),
    ],
  );
}

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.iconSize = 15,
    this.close = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final double iconSize;
  final bool close;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hover = false;
  bool _down = false;

  static const _closeRed = Color(0xFFE81123);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final background = widget.close
        ? (_down ? _closeRed.withValues(alpha: 0.8) : (_hover ? _closeRed : null))
        : (_down ? cs.muted : (_hover ? cs.muted.withValues(alpha: 0.7) : null));
    final foreground = widget.close && (_hover || _down) ? const Color(0xFFFFFFFF) : cs.foreground;
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = _down = false),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTap: () {
            setState(() => _down = false);
            widget.onPressed();
          },
          child: Container(
            width: WindowButtons.buttonWidth,
            height: double.infinity,
            color: background ?? const Color(0x00000000),
            alignment: Alignment.center,
            child: Icon(widget.icon, size: widget.iconSize, color: foreground),
          ),
        ),
      ),
    );
  }
}

/// Close, minimize and full screen as macOS draws them, at the start of the
/// bar. The symbols show while the pointer is over the group.
class MacWindowButtons extends StatefulWidget {
  const MacWindowButtons({super.key, required this.maximized, required this.focused});
  final bool maximized;
  final bool focused;

  @override
  State<MacWindowButtons> createState() => _MacWindowButtonsState();
}

class _MacWindowButtonsState extends State<MacWindowButtons> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final lit = widget.focused || _hover;
    Widget dot(String label, Color color, IconData icon, VoidCallback onPressed) => Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: lit ? color : const Color(0xFF8E8E93).withValues(alpha: 0.5),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0x33000000), width: 0.5),
          ),
          alignment: Alignment.center,
          child: _hover ? Icon(icon, size: 8, color: const Color(0xB3000000)) : null,
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            dot('Close', const Color(0xFFFF5F57), LucideIcons.x, AppWindow.close),
            const SizedBox(width: 8),
            dot('Minimize', const Color(0xFFFEBC2E), LucideIcons.minus, AppWindow.minimize),
            const SizedBox(width: 8),
            dot(
              widget.maximized ? 'Leave full screen' : 'Full screen',
              const Color(0xFF28C840),
              widget.maximized ? LucideIcons.minimize2 : LucideIcons.maximize2,
              AppWindow.toggleFullScreen,
            ),
          ],
        ),
      ),
    );
  }
}
