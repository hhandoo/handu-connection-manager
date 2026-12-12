import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../core/errors/app_exception.dart';
import '../core/security/redaction.dart';
import 'configuration/app_identity.dart';
import 'theme/app_theme.dart';
import '../domain/entities/app_settings.dart';

/// Shown instead of the app when the database or another essential service
/// cannot be opened. No data is changed in this state.
class StartupFailureApp extends StatelessWidget {
  const StartupFailureApp({super.key, required this.error});
  final Object error;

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
                const Text(
                  'Your data has not been changed. If you recently went back to an older version of the app, install the newer version again.',
                ).small().muted(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
