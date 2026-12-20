import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../core/errors/app_exception.dart';
import '../core/security/redaction.dart';
import '../shared/shell/window_frame.dart';
import 'configuration/app_identity.dart';
import 'theme/app_theme.dart';
import '../domain/entities/app_settings.dart';

/// Shown instead of the app when the database or another essential service
/// cannot be opened. No data is changed in this state.
class StartupFailureApp extends StatelessWidget {
  const StartupFailureApp({super.key, required this.error, this.logPath});
  final Object error;

  /// The log file the failure was written to, if there is one.
  final String? logPath;

  /// The credential store, not the data, is what failed.
  bool get _keyring => error is AppException && (error as AppException).kind == FailureKind.secureStorageUnavailable;

  String get _message => switch (error) {
    final AppException e => e.message,
    final StateError e => redact(e.message),
    _ => redact('$error'),
  };

  @override
  Widget build(BuildContext context) => ShadcnApp(
    title: AppIdentity.name,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.build(const AppSettings(), Brightness.dark),
    // The window has no system title bar: keep it movable and closable.
    builder: (context, child) => WindowFrame(
      child: Stack(
        fit: StackFit.expand,
        children: [
          child ?? const SizedBox.shrink(),
          const Positioned(top: 0, left: 0, right: 0, height: Chrome.topBarHeight, child: WindowDragArea()),
        ],
      ),
    ),
    home: Scaffold(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('${AppIdentity.name} could not start').large().semiBold(),
                const SizedBox(height: Space.md),
                SelectableText(_message).small(),
                const SizedBox(height: Space.md),
                Text(
                  [
                    'Your data has not been changed.',
                    if (!_keyring)
                      'If you recently went back to an older version of the app, install the newer version again.',
                  ].join(' '),
                ).small().muted(),
                if (logPath case final path?) ...[
                  const SizedBox(height: Space.md),
                  const Text('Details are in the log file, which stays on this computer:').small().muted(),
                  SelectableText(
                    path,
                    style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
