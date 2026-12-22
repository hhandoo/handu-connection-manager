import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../core/platform/platform_info.dart';
import 'configuration/app_identity.dart';
import 'theme/app_theme.dart';

/// The window's own background (see `AppWindow.configure`, the Linux runner
/// and Android's `app_background`), so nothing flashes between the window
/// appearing, the splash and the app.
const splashBackground = Color(0xFF0C0C0E);

/// The logo of the favicon package.
const splashLogoAsset = 'assets/branding/logo.png';

/// How big the logo is drawn, in logical pixels. Android's own splash
/// (`tool/generate_icons.dart` makes it) draws it the same size in the same
/// place, so the hand-over from it is not seen.
const splashLogoSize = 152.0;

/// Desktop windows have no Android hand-over to match, so the logo is larger.
const desktopSplashLogoSize = 340.0;

/// Shown from the first frame until the app is ready: the logo in the middle
/// of the window, the app's name under it, and a thin moving bar if starting
/// takes longer than a moment.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.slowAfter = const Duration(milliseconds: 1200)});

  /// When the "still starting" bar appears.
  final Duration slowAfter;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _bar = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  Timer? _slow;
  bool _named = false;

  @override
  void initState() {
    super.initState();
    // The name fades in, so the hand-over from Android's splash (the logo
    // alone) is smooth.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _named = true);
    });
    _slow = Timer(widget.slowAfter, () {
      if (mounted) _bar.repeat();
    });
  }

  @override
  void dispose() {
    _slow?.cancel();
    _bar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gap = 22.0;
    final logo = PlatformInfo.isAndroid ? splashLogoSize : desktopSplashLogoSize;
    return Semantics(
      label: '${AppIdentity.name} is starting',
      child: ColoredBox(
        color: splashBackground,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Exactly in the middle, where Android's splash had it.
            Image.asset(
              splashLogoAsset,
              width: logo,
              height: logo,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              gaplessPlayback: true,
            ),
            Transform.translate(
              offset: Offset(0, logo / 2 + gap + 14),
              child: AnimatedOpacity(
                opacity: _named ? 1 : 0,
                duration: Motion.duration(context, const Duration(milliseconds: 320)),
                curve: Curves.easeOut,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      AppIdentity.name,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontFamily: sansFont,
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.3,
                        color: Color(0xFFF4F4F5),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _ProgressBar(animation: _bar),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A short bar with a highlight sliding across it, shown only while the
/// animation runs.
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.animation});
  final AnimationController animation;

  static const _width = 112.0;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) => AnimatedOpacity(
      opacity: animation.isAnimating ? 1 : 0,
      duration: Motion.duration(context, const Duration(milliseconds: 300)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(1),
        child: SizedBox(
          width: _width,
          height: 2,
          child: CustomPaint(painter: _BarPainter(Curves.easeInOut.transform(animation.value))),
        ),
      ),
    ),
  );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0x22FFFFFF));
    final w = size.width * 0.35;
    final x = -w + (size.width + w) * t;
    canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), Paint()..color = const Color(0xFFD4A24C));
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.t != t;
}

/// Shows [SplashScreen] from the first frame and fades to the app once it
/// is ready.
class Splash {
  Splash._(this._root, this._shown);

  final ValueNotifier<Widget> _root;
  final Stopwatch _shown;

  /// The shortest time the splash stays up, so it does not just flash by
  /// when the app starts quickly.
  static const minimum = Duration(milliseconds: 600);

  /// How long the splash and the app cross-fade.
  static const fade = Duration(milliseconds: 280);

  /// Decodes the logo, so that it is in the very first frame. Never fails;
  /// gives up after half a second.
  static Future<void> prepare() => _precache(const AssetImage(splashLogoAsset));

  /// Starts showing the splash.
  static Splash show() {
    final root = ValueNotifier<Widget>(const SplashScreen(key: ValueKey('splash')));
    runApp(StartupRoot(root: root));
    return Splash._(root, Stopwatch()..start());
  }

  /// Replaces the splash with [app]. Returns once the app is in the tree;
  /// the cross-fade carries on after that.
  Future<void> finish(Widget app) async {
    final wait = minimum - _shown.elapsed;
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    _root.value = KeyedSubtree(key: const ValueKey('app'), child: app);
  }

  static Future<void> _precache(ImageProvider provider) async {
    final done = Completer<void>();
    final stream = provider.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (_, _) => done.isCompleted ? null : done.complete(),
      onError: (_, _) => done.isCompleted ? null : done.complete(),
    );
    stream.addListener(listener);
    try {
      // A missing or slow logo must not hold the app up.
      await done.future.timeout(const Duration(milliseconds: 500));
    } on TimeoutException {
      // Drawn when it arrives.
    } finally {
      stream.removeListener(listener);
    }
  }
}

/// The root while the app starts: the splash, then the app, cross-faded.
class StartupRoot extends StatelessWidget {
  const StartupRoot({super.key, required this.root});
  final ValueListenable<Widget> root;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: splashBackground,
      child: ValueListenableBuilder<Widget>(
        valueListenable: root,
        builder: (context, child, _) => AnimatedSwitcher(
          duration: Motion.duration(context, Splash.fade),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
          child: child,
        ),
      ),
    ),
  );
}
