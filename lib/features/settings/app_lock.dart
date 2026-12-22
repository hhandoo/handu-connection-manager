import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/configuration/app_identity.dart';
import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/app_window.dart';
import '../../core/platform/platform_info.dart';
import '../../domain/interfaces/secret_store.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../../shared/shell/window_frame.dart';
import '../credentials/credential_vault.dart';
import '../terminal/workspace_controller.dart';
import 'biometric_unlock.dart';

final _log = Logger('app_lock');

/// Verifier for the application lock passphrase, stored in the OS
/// credential store as an Argon2id hash with a random salt.
///
/// The verifier is read once, at startup or when the passphrase is set, and
/// then kept in memory: removing or replacing the stored copy while the app
/// runs changes nothing. Without a verifier no passphrase opens the lock.
///
/// Scope: the lock hides the UI and blocks interaction. It does not
/// encrypt the database (which holds no secrets) and running sessions
/// continue in the background.
class AppLockVault {
  AppLockVault(this._secrets);
  final SecretStore _secrets;
  static const _key = 'app.lock.verifier';

  _Verifier? _verifier;
  bool _loaded = false;

  /// Reads the verifier into memory unless that was done already, and tells
  /// whether there is a usable one. Throws when the credential store cannot
  /// be read; the next call tries again.
  Future<bool> load() async {
    if (!_loaded) {
      final raw = await _secrets.read(_key);
      // A passphrase set meanwhile wins over what was read before it.
      if (!_loaded) {
        _verifier = _Verifier.parse(raw);
        _loaded = true;
      }
    }
    return _verifier != null;
  }

  /// Sets a new passphrase. The wrapped key of biometric unlock is deleted
  /// first, as it belongs to the old one; when that fails nothing changes.
  Future<void> setPassphrase(String passphrase) async {
    if (passphrase.length < 6) throw AppException(FailureKind.validation, 'Use at least 6 characters.');
    await _secrets.delete(CredentialVault.appLockBiometricRef);
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final hash = await _hash(passphrase, salt);
    await _secrets.write(_key, jsonEncode({'v': 1, 'salt': base64.encode(salt), 'hash': base64.encode(hash)}));
    _verifier = _Verifier(salt, hash);
    _loaded = true;
  }

  /// Removes the passphrase and the wrapped key of biometric unlock.
  Future<void> clear() async {
    await _secrets.delete(CredentialVault.appLockBiometricRef);
    await _secrets.delete(_key);
    _verifier = null;
    _loaded = true;
  }

  /// Fails closed: false when there is no verifier.
  Future<bool> verify(String passphrase) async {
    if (!await load()) return false;
    final v = _verifier!;
    final actual = await _hash(passphrase, v.salt);
    if (actual.length != v.hash.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ v.hash[i];
    }
    return diff == 0;
  }

  /// A 32-byte key derived from [passphrase] and [salt] with the same
  /// Argon2id settings as the verifier. Biometric unlock wraps its key
  /// with it, under a salt of its own.
  static Future<List<int>> deriveKey(String passphrase, List<int> salt) => _hash(passphrase, salt);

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

class _Verifier {
  const _Verifier(this.salt, this.hash);
  final List<int> salt;
  final List<int> hash;

  /// Null when [raw] is missing or damaged.
  static _Verifier? parse(String? raw) {
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      final salt = base64.decode(json['salt']! as String);
      final hash = base64.decode(json['hash']! as String);
      return salt.isEmpty || hash.isEmpty ? null : _Verifier(salt, hash);
    } on Object {
      return null;
    }
  }
}

final appLockVaultProvider = Provider<AppLockVault>((ref) => AppLockVault(ref.watch(secretStoreProvider)));

class AppLockState {
  const AppLockState({this.locked = false, this.passphraseMissing = false});
  final bool locked;

  /// The lock is on but its passphrase is not in the credential store.
  /// Nothing unlocks the app then; the lock screen offers to quit or to turn
  /// the lock off.
  final bool passphraseMissing;
}

class AppLockController extends Notifier<AppLockState> {
  /// Counts locks, so that an unlock that was checking while the app locked
  /// again (sent to the background) does not open it.
  int _locks = 0;

  @override
  AppLockState build() {
    // Locked at startup when the lock is enabled.
    final enabled = ref.read(settingsProvider).appLockEnabled;
    if (enabled) unawaited(_loadPassphrase());
    // Lines the biometric setting up with its stored record.
    ref.read(biometricUnlockProvider);
    return AppLockState(locked: enabled);
  }

  Future<void> _loadPassphrase() async {
    try {
      if (!await ref.read(appLockVaultProvider).load()) _missing();
    } on Object catch (e) {
      // Reported on the lock screen at the first unlock attempt.
      _log.warn('Could not read the app passphrase', error: e);
    }
  }

  void _missing() {
    if (ref.read(settingsProvider).appLockEnabled) state = const AppLockState(locked: true, passphraseMissing: true);
  }

  void lock() {
    if (!ref.read(settingsProvider).appLockEnabled) return;
    // Passwords typed with "don't remember" are asked for again.
    ref.read(sessionSecretStoreProvider).clear();
    _locks++;
    state = AppLockState(locked: true, passphraseMissing: state.passphraseMissing);
  }

  /// Throws when the credential store cannot be read.
  Future<bool> unlock(String passphrase) async {
    final locks = _locks;
    final vault = ref.read(appLockVaultProvider);
    if (!await vault.load()) {
      _missing();
      return false;
    }
    final ok = await vault.verify(passphrase);
    if (ok) {
      // From now until the app quits, biometrics may open later locks.
      unawaited(ref.read(biometricUnlockProvider.notifier).arm(passphrase));
      if (locks == _locks) state = const AppLockState();
    }
    return ok;
  }

  /// Opens the lock with a fingerprint, face or Windows Hello. Only after
  /// the passphrase was typed once since the app started; a lock that comes
  /// while the prompt is open keeps the app locked.
  Future<BiometricOutcome> unlockWithBiometrics() async {
    if (!state.locked || state.passphraseMissing) return BiometricOutcome.notReady;
    final locks = _locks;
    final outcome = await ref.read(biometricUnlockProvider.notifier).authenticate('Unlock ${AppIdentity.name}');
    if (outcome == BiometricOutcome.success && locks == _locks && !state.passphraseMissing) {
      state = const AppLockState();
    }
    return outcome;
  }

  /// Whether anything is open that only the passphrase may show again:
  /// connections (terminals, SFTP, forwards) or terminal tabs.
  bool get sessionsOpen =>
      ref.read(connectionManagerProvider).active.isNotEmpty || ref.read(workspaceProvider).tabs.isNotEmpty;

  /// Turns the lock off when its passphrase is missing. Never while
  /// sessions are open: those stay behind the real passphrase.
  Future<void> turnOffWithoutPassphrase() async {
    if (!state.passphraseMissing) return;
    if (sessionsOpen) throw AppException(FailureKind.notAllowed, 'Sessions are open. Quit the app first.');
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(appLockEnabled: false, appLockBiometric: false));
    try {
      await ref.read(appLockVaultProvider).clear();
    } on Object catch (e) {
      _log.warn('Could not remove the app passphrase', error: e);
    }
    state = const AppLockState();
  }
}

final appLockProvider = NotifierProvider<AppLockController, AppLockState>(AppLockController.new);

/// Wraps the app: shows the lock screen when locked and locks after the
/// configured period without keyboard or pointer input, and on phones as
/// soon as the app leaves the screen.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> {
  Timer? _idle;
  late final AppLifecycleListener _lifecycle;

  /// Toasts are drawn above this gate, so they are held back while locked.
  late final _toastsHeld = ValueNotifier<bool>(ref.read(appLockProvider).locked);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    ref.listenManual(appLockProvider.select((s) => s.locked), (_, locked) => _toastsHeld.value = locked);
    _reset();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _lifecycle.dispose();
    _idle?.cancel();
    _toastsHeld.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent _) {
    _reset();
    return false;
  }

  /// Phones lock when the app goes to the background. Desktops do not lock
  /// on minimize; the inactivity timer covers them.
  void _onLifecycle(AppLifecycleState state) {
    if (!(PlatformInfo.isAndroid || Platform.isIOS)) return;
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      ref.read(appLockProvider.notifier).lock();
    }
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
          // While locked, out of focus and semantics, and not drawn or
          // animated: the lock screen covers it all anyway. The wrappers stay
          // in place either way, so nothing below loses its state.
          TickerMode(
            enabled: !locked,
            child: Offstage(
              offstage: locked,
              child: ExcludeFocus(
                excluding: locked,
                child: ExcludeSemantics(
                  excluding: locked,
                  child: ToastHold(held: _toastsHeld, child: widget.child),
                ),
              ),
            ),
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

  /// Asking whether to turn the lock off (passphrase missing).
  bool _confirmOff = false;

  /// The biometric prompt opens by itself once per lock screen, and only
  /// while the app is in front (on desktops: the window has focus).
  bool _autoPrompted = false;
  late final AppLifecycleListener _lifecycle;

  /// Kept for [dispose], where ref may no longer be used.
  late final BiometricUnlockController _biometric;

  @override
  void initState() {
    super.initState();
    _biometric = ref.read(biometricUnlockProvider.notifier);
    _lifecycle = AppLifecycleListener(onResume: _autoPrompt);
    // Arming finishes a moment after the passphrase opened the lock; a lock
    // that came meanwhile prompts once it is ready.
    ref.listenManual(biometricUnlockProvider.select((s) => s.armed), (_, armed) {
      if (armed) _autoPrompt();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoPrompt());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    // Unlocked another way, or the app is closing.
    unawaited(_biometric.cancelPrompt());
    _pass.clear();
    _pass.dispose();
    super.dispose();
  }

  bool get _biometricReady =>
      ref.read(biometricUnlockProvider).armed &&
      ref.read(settingsProvider).appLockBiometric &&
      !ref.read(appLockProvider).passphraseMissing;

  void _autoPrompt() {
    if (!mounted || _autoPrompted || _busy || !_biometricReady) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    _autoPrompted = true;
    unawaited(_unlockWithBiometrics());
  }

  Future<void> _unlockWithBiometrics() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      error = outcomeText(
        await ref.read(appLockProvider.notifier).unlockWithBiometrics(),
        ref.read(biometricOsProvider),
      );
    } on Object catch (e) {
      _log.warn('Biometric unlock failed', error: e);
      error = outcomeText(BiometricOutcome.error, ref.read(biometricOsProvider));
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Future<void> _unlock() async {
    if (_busy || _pass.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      final ok = await ref.read(appLockProvider.notifier).unlock(_pass.text);
      // A missing passphrase has a screen of its own.
      if (!ok && mounted && !ref.read(appLockProvider).passphraseMissing) {
        _failures++;
        error = 'Incorrect passphrase.';
        // Slow down guessing after repeated failures.
        if (_failures >= 3) await Future<void>.delayed(Duration(seconds: min(30, 1 << (_failures - 2))));
        if (mounted) _pass.clear();
      }
    } on Object catch (e) {
      _log.warn('App unlock failed', error: e);
      error = 'Could not read the credential store. Try again.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Future<void> _quit() => PlatformInfo.isAndroid ? SystemNavigator.pop() : AppWindow.close();

  Future<void> _turnOff() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await ref.read(appLockProvider.notifier).turnOffWithoutPassphrase();
    } on Object catch (e) {
      _log.warn('Turning the app lock off failed', error: e);
      error = e is AppException ? e.message : 'Could not turn the lock off.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _confirmOff = false;
        _error = error;
      });
    }
  }

  List<Widget> _passphraseForm() {
    final biometricOn = ref.watch(settingsProvider.select((s) => s.appLockBiometric));
    final armed = ref.watch(biometricUnlockProvider.select((s) => s.armed));
    return [
      const Text('Enter your app passphrase to continue.').small().muted(),
      const SizedBox(height: Space.lg),
      if (biometricOn && armed) ...[
        SizedBox(
          width: double.infinity,
          child: OutlineButton(
            onPressed: _busy ? null : _unlockWithBiometrics,
            leading: const Icon(LucideIcons.fingerprint, size: 16),
            child: Text('Unlock with ${biometricLabel(ref.read(biometricOsProvider))}'),
          ),
        ),
        const SizedBox(height: Space.md),
      ] else if (biometricOn) ...[
        Text(
          'Type the passphrase once after every start; then ${biometricLabel(ref.read(biometricOsProvider))} can unlock.',
          textAlign: TextAlign.center,
        ).xSmall().muted(),
        const SizedBox(height: Space.md),
      ],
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
        child: PrimaryButton(onPressed: _busy ? null : _unlock, child: Text(_busy ? 'Checking…' : 'Unlock')),
      ),
    ];
  }

  /// No passphrase can open the lock: quit, or turn the lock off when no
  /// sessions are open.
  List<Widget> _missingPassphrase() {
    ref.watch(activeConnectionsProvider);
    ref.watch(workspaceProvider.select((s) => s.tabs.length));
    final canTurnOff = !ref.read(appLockProvider.notifier).sessionsOpen;
    Widget actions(List<Widget> buttons) =>
        Row(mainAxisAlignment: MainAxisAlignment.center, spacing: Space.sm, children: buttons);
    if (_confirmOff) {
      return [
        const Text(
          'Turn the app lock off? Anyone using this device can then open the app.',
          textAlign: TextAlign.center,
        ).small().muted(),
        const SizedBox(height: Space.lg),
        actions([
          OutlineButton(
            onPressed: _busy ? null : () => setState(() => _confirmOff = false),
            child: const Text('Cancel'),
          ),
          DestructiveButton(onPressed: _busy ? null : _turnOff, child: const Text('Turn off')),
        ]),
      ];
    }
    return [
      Text(
        canTurnOff
            ? 'The app passphrase is missing from the credential store. Quit, or turn the app lock off.'
            : 'The app passphrase is missing from the credential store. Quit to close the open sessions.',
        textAlign: TextAlign.center,
      ).small().muted(),
      const SizedBox(height: Space.lg),
      actions([
        OutlineButton(onPressed: _quit, child: const Text('Quit')),
        if (canTurnOff)
          OutlineButton(
            onPressed: _busy ? null : () => setState(() => _confirmOff = true),
            child: const Text('Turn off lock'),
          ),
      ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missing = ref.watch(appLockProvider.select((s) => s.passphraseMissing));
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
                  // The crest, with a small lock: what this screen is, calmly.
                  SizedBox(
                    width: 64,
                    height: 64,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Image.asset(
                          'assets/branding/logo.png',
                          width: 64,
                          height: 64,
                          filterQuality: FilterQuality.medium,
                          excludeFromSemantics: true,
                        ),
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Container(
                            padding: const EdgeInsets.all(Space.xs),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.card,
                              shape: BoxShape.circle,
                              border: Border.all(color: theme.colorScheme.border),
                            ),
                            child: Icon(LucideIcons.lock, size: 12, color: AppTheme.accentText(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.lg),
                  Semantics(header: true, child: const Text('${AppIdentity.name} is locked').large().semiBold()),
                  const SizedBox(height: Space.xs),
                  ...missing ? _missingPassphrase() : _passphraseForm(),
                  if (_error != null) ...[
                    const SizedBox(height: Space.sm),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: StatusColors.text(StatusColors.error, theme.brightness)),
                      ).small(),
                    ),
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
