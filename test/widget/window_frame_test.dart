import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/core/platform/app_window.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/shared/shell/app_shell.dart';
import 'package:handu_link/shared/shell/window_frame.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:window_manager/window_manager.dart' show DragToResizeArea;

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
    AppWindow.customFrame.value = true;
    // Windows and Linux buttons unless a test asks for macOS, whatever system
    // the tests run on.
    PlatformInfo.debugIsMacOS = false;
    addTearDown(() {
      AppWindow.customFrame.value = false;
      PlatformInfo.debugIsMacOS = null;
    });
    await body(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  /// Whether a tap at the middle of [finder] reaches it, and not something
  /// drawn over it.
  bool reachable(WidgetTester tester, Finder finder) {
    final box = tester.renderObject<RenderBox>(finder);
    final result = HitTestResult();
    tester.binding.hitTestInView(result, tester.getCenter(finder), tester.view.viewId);
    return result.path.any((e) => e.target == box);
  }

  Finder button(String label) => find.bySemanticsLabel(label);

  testApp('the top bar is the title bar, with the app\'s own window buttons', (tester) async {
    final env = await pumpApp(tester, data: true);
    for (final b in ['Minimize', 'Maximize', 'Close']) {
      expect(button(b), findsOneWidget, reason: b);
      expect(reachable(tester, button(b)), isTrue, reason: b);
    }
    // They sit in the top right corner, inside the top bar.
    final close = tester.getRect(button('Close'));
    expect(close.right, tester.view.physicalSize.width);
    expect(close.top, 0);
    // Nothing of the bar is drawn under them.
    final settings = tester.getRect(
      find.descendant(of: find.byType(TopBar), matching: find.byIcon(LucideIcons.settings)),
    );
    expect(settings.right, lessThanOrEqualTo(tester.getRect(button('Minimize')).left));
    expect(find.byType(WindowDragArea), findsWidgets);
    // The bar's content is centred on the same line as the buttons.
    expect(
      tester.getCenter(find.text('Search or run a command…')).dy,
      closeTo(tester.getCenter(button('Close')).dy, 1),
    );
    expectNoOverflow(tester);

    // A button that fails (no window in a test) never breaks the app.
    await tester.tap(button('Minimize'));
    await tester.tap(button('Maximize'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await finish(tester, env);
  });

  testApp('the window buttons stay usable above dialogs and the lock screen', (tester) async {
    final env = await pumpApp(tester, data: true);
    final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
    await tester.tap(find.text('Search or run a command…'));
    await settle(tester);
    expect(reachable(tester, button('Close')), isTrue, reason: 'above the command palette');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);

    await container.read(settingsProvider.notifier).update((s) => s.copyWith(appLockEnabled: true));
    container.read(appLockProvider.notifier).lock();
    await settle(tester);
    expect(find.textContaining('is locked'), findsOneWidget);
    expect(reachable(tester, button('Close')), isTrue, reason: 'above the lock screen');
    expect(find.byType(WindowDragArea), findsWidgets, reason: 'the locked window still moves');
    await finish(tester, env);
  });

  testApp('macOS has its three buttons at the start of the bar', (tester) async {
    PlatformInfo.debugIsMacOS = true;
    final env = await pumpApp(tester);
    expect(find.byType(MacWindowButtons), findsOneWidget);
    expect(find.byType(WindowButtons), findsNothing);
    final zoom = tester.getRect(button('Full screen'));
    expect(zoom.right, lessThan(WindowButtonsSpace.macWidth));
    // The logo starts after them.
    final logo = tester.getRect(find.descendant(of: find.byType(TopBar), matching: find.byType(Image)).first);
    expect(logo.left, greaterThanOrEqualTo(WindowButtonsSpace.macWidth));
    expectNoOverflow(tester);
    await finish(tester, env);
  });

  testApp('with the system title bar, the app draws none of it', (tester) async {
    AppWindow.customFrame.value = false;
    final env = await pumpApp(tester, settings: const AppSettings(systemTitleBar: true));
    expect(button('Close'), findsNothing);
    expect(find.byType(WindowButtons), findsNothing);
    expect(tester.getSize(find.byType(WindowButtonsSpace).first).width, 0);
    await finish(tester, env);
  });

  testApp('maximizing and restoring the window keep everything it shows', (tester) async {
    var maximized = false;
    const channel = MethodChannel('window_manager');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => call.method == 'isMaximized' ? maximized : false);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<void> windowEvent(String name) async {
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall('onEvent', {'eventName': name})),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      ShadcnApp(
        theme: const ThemeData(colorScheme: ColorSchemes.darkZinc),
        builder: (context, child) => WindowFrame(child: child!),
        home: const _Typed(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'half-typed command');
    final state = tester.state(find.byType(_Typed));
    Rect edge() => tester.getRect(find.byType(DragToResizeArea));

    maximized = true;
    await windowEvent('maximize');
    expect(find.byType(DragToResizeArea), findsOneWidget);
    expect(tester.state(find.byType(_Typed)), same(state), reason: 'nothing is rebuilt from scratch');
    expect(find.text('half-typed command'), findsOneWidget);
    // No resize edges and no border while maximized.
    final hits = HitTestResult();
    tester.binding.hitTestInView(hits, edge().topCenter + const Offset(0, 2), tester.view.viewId);
    expect(
      hits.path.any(
        (e) => e.target is RenderMouseRegion && (e.target as RenderMouseRegion).cursor == SystemMouseCursors.resizeUp,
      ),
      isFalse,
    );

    maximized = false;
    await windowEvent('unmaximize');
    expect(tester.state(find.byType(_Typed)), same(state));
    expect(find.text('half-typed command'), findsOneWidget);
    final restored = HitTestResult();
    tester.binding.hitTestInView(restored, edge().topCenter + const Offset(0, 2), tester.view.viewId);
    expect(
      restored.path.any(
        (e) => e.target is RenderMouseRegion && (e.target as RenderMouseRegion).cursor == SystemMouseCursors.resizeUp,
      ),
      isTrue,
      reason: 'the edges are back',
    );
  });

  test('the title bar choice is saved with the settings', () {
    expect(const AppSettings().systemTitleBar, isFalse);
    expect(AppSettings.fromJson(const AppSettings(systemTitleBar: true).toJson()).systemTitleBar, isTrue);
    expect(AppSettings.fromJson(const {}).systemTitleBar, isFalse, reason: 'settings saved before it existed');
  });
}

class _Typed extends StatefulWidget {
  const _Typed();
  @override
  State<_Typed> createState() => _TypedState();
}

class _TypedState extends State<_Typed> {
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(80),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: 300, child: TextField(controller: _field)),
    ),
  );
}
