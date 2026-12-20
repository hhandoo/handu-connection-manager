import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/configuration/app_identity.dart';
import 'package:handu_link/app/splash.dart';

void main() {
  Widget host(Widget child) => Directionality(textDirection: TextDirection.ltr, child: child);

  double opacityOf(WidgetTester tester, Finder child) =>
      tester.widget<AnimatedOpacity>(find.ancestor(of: child, matching: find.byType(AnimatedOpacity)).first).opacity;

  testWidgets('the logo is in the middle and the name fades in under it', (tester) async {
    await tester.pumpWidget(host(const SplashScreen()));
    final logo = find.byWidgetPredicate((w) => w is Image && w.image is AssetImage);
    expect(logo, findsOneWidget);
    expect((tester.widget<Image>(logo).image as AssetImage).assetName, splashLogoAsset);
    final screen = tester.getRect(find.byType(SplashScreen));
    final box = tester.getRect(logo);
    expect(box.center, screen.center, reason: "where Android's own splash has it");
    expect(box.size, const Size.square(desktopSplashLogoSize));

    final name = find.text(AppIdentity.name);
    expect(opacityOf(tester, name), 0);
    await tester.pump();
    expect(opacityOf(tester, name), 1);
    expect(tester.getRect(name).top, greaterThan(box.bottom), reason: 'under the logo');
  });

  testWidgets('the moving bar shows only when starting takes a while', (tester) async {
    await tester.pumpWidget(host(const SplashScreen(slowAfter: Duration(seconds: 1))));
    await tester.pump();
    final bar = find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null);
    expect(opacityOf(tester, bar), 0);
    await tester.pump(const Duration(milliseconds: 900));
    expect(opacityOf(tester, bar), 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(opacityOf(tester, bar), 1);
    // Taken down with the splash, timers and animation included.
    await tester.pumpWidget(host(const SizedBox()));
  });

  testWidgets('the splash cross-fades to the app and is then gone', (tester) async {
    final root = ValueNotifier<Widget>(const SplashScreen(key: ValueKey('splash')));
    addTearDown(root.dispose);
    await tester.pumpWidget(StartupRoot(root: root));
    expect(find.byType(SplashScreen), findsOneWidget);

    root.value = const KeyedSubtree(key: ValueKey('app'), child: Text('the app'));
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget, reason: 'both, while they cross-fade');
    expect(find.text('the app'), findsOneWidget);
    await tester.pump(Splash.fade ~/ 2);
    double fadeOf(Finder layer) => tester
        .widget<FadeTransition>(find.ancestor(of: layer, matching: find.byType(FadeTransition)).last)
        .opacity
        .value;
    final splash = fadeOf(find.byType(SplashScreen));
    final app = fadeOf(find.text('the app'));
    expect(splash, inExclusiveRange(0, 1));
    expect(app, inExclusiveRange(0, 1));

    await tester.pump(Splash.fade);
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('the app'), findsOneWidget);
  });

  test('the logo is bundled', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final data = await rootBundle.load(splashLogoAsset);
    expect(data.lengthInBytes, greaterThan(1000));
  });

  group("Android's splash matches the app's", () {
    const res = 'android/app/src/main/res';

    int pngWidth(String path) {
      final bytes = File(path).readAsBytesSync();
      return ByteData.sublistView(bytes, 16, 20).getUint32(0);
    }

    test('the logo images are the size the app draws it (run tool/generate_icons.dart after changing it)', () {
      const densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
      for (final MapEntry(key: density, value: scale) in densities.entries) {
        expect(pngWidth('$res/drawable-$density/splash_logo.png'), (splashLogoSize * scale).round(), reason: density);
      }
    });

    test("Android 12's 288 dp icon centres it, inside the 192 dp circle the system shows", () {
      final xml = File('$res/drawable/splash_icon.xml').readAsStringSync();
      final inset = double.parse(RegExp(r'android:inset="(\d+)dp"').firstMatch(xml)!.group(1)!);
      expect(splashLogoSize + 2 * inset, 288);
      // The logo's furthest drawn pixel is 0.542 of its width from the middle.
      expect(splashLogoSize * 0.55, lessThan(96));
    });

    test('both splash themes use the logo on the app background', () {
      final old = File('$res/values/styles.xml').readAsStringSync();
      expect(old, contains('@drawable/launch_background'));
      final v31 = File('$res/values-v31/styles.xml').readAsStringSync();
      expect(v31, contains('android:windowSplashScreenAnimatedIcon">@drawable/splash_icon'));
      expect(v31, contains('android:windowSplashScreenBackground">@color/app_background'));
      final colors = File('$res/values/colors.xml').readAsStringSync();
      final hex = splashBackground.toARGB32().toRadixString(16).substring(2).toUpperCase();
      expect(colors, contains('<color name="app_background">#$hex</color>'));
    });
  });
}
