import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:logging/logging.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
import '../layout.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';

final _log = Logger('ui.toast');

/// Shows a modal dialog and resolves with the value passed to
/// `Navigator.pop`.
Future<T?> showAppDialog<T>(BuildContext context, WidgetBuilder builder, {bool dismissible = true}) {
  return showOverlay<T>(
    context,
    DialogConfiguration(barrierDismissible: dismissible),
    builder: (context) => MenuHost(child: Builder(builder: builder)),
  ).future;
}

/// Dialog frame with title, scrollable body and action row. Wider and
/// denser than the stock alert dialog, for forms.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.actions = const [],
    this.width = 520,
    this.icon,
    this.iconColor,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> actions;
  final double width;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final phone = Layout.isPhone(context);
    final margin = phone ? 12.0 : 24.0;
    final inner = phone ? Space.lg : Space.xl;
    // Stay clear of the on-screen keyboard, the camera cutout and the
    // gesture bar. All are zero on a desktop.
    final inset = media.viewPadding + media.viewInsets;
    final size = media.size;
    return AnimatedPadding(
      duration: Motion.duration(context, const Duration(milliseconds: 120)),
      padding: EdgeInsets.only(top: media.viewPadding.top, bottom: media.viewInsets.bottom),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: width.clamp(280, size.width - margin * 2),
            maxHeight: (size.height - inset.vertical - (phone ? 16 : 64)).clamp(120, double.infinity),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.popover,
              border: Border.all(color: theme.colorScheme.border),
              borderRadius: BorderRadius.circular(theme.radiusXl),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 32, offset: const Offset(0, 12)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(inner, Space.lg, Space.lg, Space.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (icon != null) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 2, right: Space.md),
                          child: Icon(icon, size: 18, color: iconColor ?? theme.colorScheme.foreground),
                        ),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title).semiBold(),
                            if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!).small().muted()],
                          ],
                        ),
                      ),
                      IconAction(icon: LucideIcons.x, tooltip: 'Close', onPressed: () => Navigator.of(context).pop()),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(inner, 0, inner, Space.md), child: child),
                ),
                if (actions.isNotEmpty)
                  Container(
                    padding: EdgeInsets.fromLTRB(inner, Space.md, inner, Space.md),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: theme.colorScheme.border)),
                    ),
                    child: phone
                        ? Wrap(
                            alignment: WrapAlignment.end,
                            spacing: Space.sm,
                            runSpacing: Space.sm,
                            children: actions.where((a) => a is! Spacer).toList(),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              for (var i = 0; i < actions.length; i++) ...[
                                if (i > 0) const SizedBox(width: Space.sm),
                                actions[i],
                              ],
                            ],
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showAppDialog<bool>(
    context,
    (ctx) => AppDialog(
      title: title,
      width: 440,
      icon: destructive ? LucideIcons.triangleAlert : null,
      iconColor: destructive ? Theme.of(ctx).colorScheme.destructive : null,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        destructive
            ? DestructiveButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(confirmLabel))
            : PrimaryButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(confirmLabel)),
      ],
      child: Text(message).small(),
    ),
  );
  return result ?? false;
}

Future<String?> promptText(
  BuildContext context, {
  required String title,
  String label = '',
  String initial = '',
  String confirmLabel = 'Save',
  bool obscure = false,
  String? help,
}) {
  final controller = TextEditingController(text: initial);
  return showAppDialog<String>(context, (ctx) {
    void submit() => Navigator.of(ctx).pop(controller.text);
    return AppDialog(
      title: title,
      width: 420,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: submit, child: Text(confirmLabel)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label.isNotEmpty) ...[Text(label).small().medium(), const SizedBox(height: Space.xs + 2)],
          TextField(
            controller: controller,
            autofocus: true,
            obscureText: obscure,
            // Keyboards must not learn or suggest secrets.
            autocorrect: !obscure,
            enableSuggestions: !obscure,
            enableIMEPersonalizedLearning: !obscure,
            onSubmitted: (_) => submit(),
            features: [if (obscure) const InputFeature.passwordToggle()],
          ),
          if (help != null) ...[const SizedBox(height: Space.xs), Text(help).xSmall().muted()],
        ],
      ),
    );
  }).whenComplete(controller.dispose);
}

// ------------------------------------------------------------------ toasts

/// Holds toasts back while [held] is true. The app lock sets it, since toasts
/// are drawn above the lock screen: toasts already showing are hidden, and
/// new ones wait until it is released.
class ToastHold extends InheritedWidget {
  const ToastHold({super.key, required this.held, required super.child});
  final ValueListenable<bool> held;

  @override
  bool updateShouldNotify(ToastHold oldWidget) => held != oldWidget.held;
}

void showSuccess(BuildContext context, String message) => _toast(context, message, LucideIcons.circleCheck, null);

void showInfo(BuildContext context, String message) => _toast(context, message, LucideIcons.info, null);

/// How long a toast stays when nobody points at it. A pointer over it holds
/// it open; an error is also written to the log (Settings, Diagnostics), so
/// it can be read again after it has gone.
class ToastDurations {
  const ToastDurations._();
  static const message = Duration(seconds: 4);
  // Long enough to read a sentence and its hint (WCAG 2.2.1).
  static const error = Duration(seconds: 15);
}

/// Puts [text] on the clipboard, then says [done] ("Path copied").
Future<void> copyText(BuildContext context, String text, String done) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showSuccess(context, done);
}

void showError(BuildContext context, Object error, {String? title}) {
  final e = error is AppException ? error : AppException.from(error);
  final message = title == null ? e.message : '$title: ${e.message}';
  // Already redacted (AppException), and redacted again by the log.
  _log.warning(e.hint == null ? 'Error shown: $message' : 'Error shown: $message (${e.hint})');
  _toast(context, message, LucideIcons.circleAlert, e.hint, isError: true);
}

void _toast(BuildContext context, String message, IconData icon, String? detail, {bool isError = false}) {
  if (!context.mounted) return;
  final held = context.getInheritedWidgetOfExactType<ToastHold>()?.held;
  if (held != null && held.value) {
    // Shown on release, if what asked for it is still there.
    void release() {
      if (held.value) return;
      held.removeListener(release);
      _toast(context, message, icon, detail, isError: isError);
    }

    held.addListener(release);
    return;
  }
  showToast(
    context: context,
    location: Layout.isPhone(context) ? ToastLocation.topCenter : ToastLocation.bottomRight,
    showDuration: isError ? ToastDurations.error : ToastDurations.message,
    // With reduced motion, the shortest slide the toast layer copes with:
    // at zero it closes a toast while building.
    entryDuration: Motion.reduced(context) ? const Duration(milliseconds: 1) : const Duration(milliseconds: 500),
    builder: (ctx, overlay) {
      final theme = Theme.of(ctx);
      final toast = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm + 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 16, color: isError ? theme.colorScheme.destructive : StatusColors.online),
              ),
              const SizedBox(width: Space.sm),
              Flexible(
                // Read out as it appears: a failure is often reported only
                // here, and a toast goes away by itself.
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: detail == null ? message : '$message. $detail',
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [Text(message).small(), if (detail != null) Text(detail).xSmall().muted()],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Space.xs),
              // A real button: reached with Tab, at least 24 px, named.
              IconAction(
                icon: LucideIcons.x,
                tooltip: 'Dismiss',
                size: 13,
                color: theme.colorScheme.mutedForeground,
                onPressed: overlay.close,
              ),
            ],
          ),
        ),
      );
      if (held == null) return toast;
      return ValueListenableBuilder<bool>(
        valueListenable: held,
        builder: (_, hidden, child) => hidden ? const SizedBox.shrink() : child!,
        child: toast,
      );
    },
  );
}

/// Runs [action], showing a toast on failure. Returns null on failure.
Future<T?> guarded<T>(BuildContext context, Future<T> Function() action, {String? errorTitle}) async {
  try {
    return await action();
  } on Object catch (e) {
    if (context.mounted) showError(context, e, title: errorTitle);
    return null;
  }
}
