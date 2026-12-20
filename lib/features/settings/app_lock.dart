import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/configuration/app_identity.dart';
import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
import '../../domain/interfaces/secret_store.dart';
import '../../shared/shell/window_frame.dart';

/// Verifier for the application lock passphrase, stored in the OS
/// credential store as an Argon2id hash with a random salt.
///
/// Scope: the lock hides the UI and blocks interaction. It does not
/// encrypt the database (which holds no secrets) and running sessions
/// continue in the background.
class AppLockVault {
  AppLockVault(this._secrets);
  final SecretStore _secrets;
  static const _key = 'app.lock.verifier';

  Future<bool> hasPassphrase() async => await _secrets.read(_key) != null;

  Future<void> setPassphrase(String passphrase) async {
    if (passphrase.length < 6) throw AppException(FailureKind.validation, 'Use at least 6 characters.');
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final hash = await _hash(passphrase, salt);
    await _secrets.write(_key, jsonEncode({'v': 1, 'salt': base64.encode(salt), 'hash': base64.encode(hash)}));
  }

  Future<void> clear() => _secrets.delete(_key);

  Future<bool> verify(String passphrase) async {
    final raw = await _secrets.read(_key);
    if (raw == null) return true;
    final json = jsonDecode(raw) as Map<String, Object?>;
    final expected = base64.decode(json['hash']! as String);
    final actual = await _hash(passphrase, base64.decode(json['salt']! as String));
    if (actual.length != expected.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  static Future<List<int>> _hash(String passphrase, List<int> salt) => Isolate.run(() async {
    final key = await Argon2id(
      memory: 19456,
      iterations: 2,
      parallelism: 1,
      hashLength: 32,
    ).deriveKeyFromPassword(password: passphrase, nonce: salt);
    return key.extractBytes();
  });
}

final appLockVaultProvider = Provider<AppLockVault>((ref) => AppLockVault(ref.watch(secretStoreProvider)));

class AppLockState {
  const AppLockState({this.locked = false});
  final bool locked;
}

class AppLockController extends Notifier<AppLockState> {
  @override
  AppLockState build() {
    // Locked at startup when the lock is enabled.
    final enabled = ref.read(settingsProvider).appLockEnabled;
    return AppLockState(locked: enabled);
  }

  void lock() {
    if (ref.read(settingsProvider).appLockEnabled) state = const AppLockState(locked: true);
  }

  Future<bool> unlock(String passphrase) async {
    final ok = await ref.read(appLockVaultProvider).verify(passphrase);
    if (ok) state = const AppLockState();
    return ok;
  }
}

final appLockProvider = NotifierProvider<AppLockController, AppLockState>(AppLockController.new);

/// Wraps the app: shows the lock screen when locked and locks after the
/// configured period without keyboard or pointer input.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> {
  Timer? _idle;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _reset();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _idle?.cancel();
    super.dispose();
  }

  bool _onKey(KeyEvent _) {
    _reset();
    return false;
  }

  void _reset() {
    _idle?.cancel();
    final s = ref.read(settingsProvider);
    if (!s.appLockEnabled || s.autoLockMinutes <= 0) return;
    _idle = Timer(Duration(minutes: s.autoLockMinutes), () => ref.read(appLockProvider.notifier).lock());
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(settingsProvider.select((s) => (s.appLockEnabled, s.autoLockMinutes)), (_, _) => _reset());
    final locked = ref.watch(appLockProvider.select((s) => s.locked));
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _reset(),
      onPointerSignal: (_) => _reset(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Excluded from focus and semantics while locked.
          ExcludeFocus(
            excluding: locked,
            child: ExcludeSemantics(excluding: locked, child: widget.child),
          ),
          // The gate sits above the app's navigator, so the passphrase field
          // needs an overlay of its own (selection handles, context menu).
          if (locked) Overlay.wrap(child: const _LockScreen()),
        ],
      ),
    );
  }
}

class _LockScreen extends ConsumerStatefulWidget {
  const _LockScreen();
  @override
  ConsumerState<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<_LockScreen> {
  final _pass = TextEditingController();
  String? _error;
  bool _busy = false;
  int _failures = 0;

  @override
  void dispose() {
    _pass.clear();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_busy || _pass.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref.read(appLockProvider.notifier).unlock(_pass.text);
    if (!mounted) return;
    if (!ok) {
      _failures++;
      // Slow down guessing after repeated failures.
      if (_failures >= 3) await Future<void>.delayed(Duration(seconds: min(30, 1 << (_failures - 2))));
      _pass.clear();
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = ok ? null : 'Incorrect passphrase.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: theme.colorScheme.background,
          child: Center(
            child: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.lock, size: 28, color: theme.colorScheme.primary),
                  const SizedBox(height: Space.lg),
                  const Text('${AppIdentity.name} is locked').semiBold(),
                  const SizedBox(height: Space.xs),
                  const Text('Enter your app passphrase to continue.').small().muted(),
                  const SizedBox(height: Space.lg),
                  TextField(
                    controller: _pass,
                    autofocus: true,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    enableIMEPersonalizedLearning: false,
                    enabled: !_busy,
                    placeholder: const Text('Passphrase'),
                    onSubmitted: (_) => _unlock(),
                  ),
                  const SizedBox(height: Space.md),
                  SizedBox(
                    width: double.infinity,
                    child: PrimaryButton(
                      onPressed: _busy ? null : _unlock,
                      child: Text(_busy ? 'Checking…' : 'Unlock'),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: Space.sm),
                    Text(_error!, style: TextStyle(color: theme.colorScheme.destructive, fontSize: 12)),
                  ],
                ],
              ),
            ),
          ),
        ),
        // The lock covers the title bar; the window still moves from here.
        const Positioned(top: 0, left: 0, right: 0, height: Chrome.topBarHeight, child: WindowDragArea()),
      ],
    );
  }
}
