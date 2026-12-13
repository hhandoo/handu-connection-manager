import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/utilities/cancellation.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/common.dart';
import '../protocol_providers.dart';
import 'check_views.dart';

/// Checks that the SSH server of [profile] answers, without logging in, and
/// shows the result.
Future<void> showReachabilityCheck(BuildContext context, ConnectionProfile profile) =>
    showAppDialog<void>(context, (_) => _ReachabilityDialog(profile: profile));

class _ReachabilityDialog extends ConsumerStatefulWidget {
  const _ReachabilityDialog({required this.profile});
  final ConnectionProfile profile;

  @override
  ConsumerState<_ReachabilityDialog> createState() => _ReachabilityDialogState();
}

class _ReachabilityDialogState extends ConsumerState<_ReachabilityDialog> {
  CancellationToken? _token;

  String get _key => CheckKey.connection(widget.profile.id);

  @override
  void initState() {
    super.initState();
    // After the first frame: providers must not change while building.
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _token?.cancel();
    super.dispose();
  }

  Future<void> _run() async {
    if (!mounted || ref.read(runningChecksProvider).contains(_key)) return;
    final token = _token = CancellationToken();
    final running = ref.read(runningChecksProvider.notifier)..start(_key);
    final results = ref.read(checkResultsProvider.notifier);
    try {
      final result = await ref.read(connectionCheckerProvider).check(widget.profile, cancel: token);
      results.put(_key, result);
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Check failed');
    } finally {
      running.stop(_key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final running = ref.watch(runningChecksProvider).contains(_key);
    final result = ref.watch(checkResultsProvider)[_key];
    return AppDialog(
      title: 'Is "${p.name}" reachable?',
      subtitle: 'Connects to the SSH port and reads the server\'s greeting, without logging in.',
      icon: LucideIcons.radar,
      actions: [
        if (running)
          OutlineButton(onPressed: () => _token?.cancel(), child: const Text('Stop'))
        else
          OutlineButton(onPressed: _run, child: const Text('Check again')),
        PrimaryButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
      ],
      child: running || result == null
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: Space.xl),
              child: LoadingState(label: 'Checking…'),
            )
          : CheckResultView(result: result, host: p.host),
    );
  }
}
