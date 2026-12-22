// Writes the application icon, made from assets/branding/logo.png, in every
// format the platform projects need. Run from the repository root:
//
//   flutter test tool/generate_icons.dart
//
// It is a "test" only because that is the simplest way to get dart:ui
// rendering without a window.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/splash.dart' show splashLogoSize;

/// The logo every icon is made from: the 512 px PNG of the favicon package
/// in `assets/branding`.
const _source = 'assets/branding/logo.png';

/// The package's own small favicons. At 16 and 32 px a dedicated image
/// stays sharper than the 512 px logo scaled down, so the Windows icon uses
/// them for those sizes.
const _small = {16: 'assets/branding/favicon-16x16.png', 32: 'assets/branding/favicon-32x32.png'};

/// Draws [logo] into a square of [size] pixels. [inset] is the share of
/// each side left transparent around it (macOS icons keep a margin, Android
/// adaptive foregrounds keep the logo inside the launcher's safe zone).
Future<Uint8List> _render(Image logo, int size, {double inset = 0}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final margin = size * inset;
  canvas.drawImageRect(
    logo,
    Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
    Rect.fromLTWH(margin, margin, size - 2 * margin, size - 2 * margin),
    Paint()
      ..filterQuality = FilterQuality.high
      ..isAntiAlias = true,
  );
  final image = await recorder.endRecording().toImage(size, size);
  return (await image.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List();
}

Future<Image> _load(String path) async {
  final codec = await instantiateImageCodec(File(path).readAsBytesSync());
  return (await codec.getNextFrame()).image;
}

/// ICO container with PNG-compressed entries (supported since Vista).
Uint8List _ico(Map<int, Uint8List> images) {
  final header = BytesBuilder();
  final body = BytesBuilder();
  void u16(int v) => header.add([v & 0xFF, v >> 8]);
  void u32(int v) => header.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, v >> 24]);
  u16(0);
  u16(1);
  u16(images.length);
  var offset = 6 + 16 * images.length;
  for (final MapEntry(key: size, value: png) in images.entries) {
    header.add([size & 0xFF, size & 0xFF, 0, 0]); // 256 is stored as 0
    u16(1);
    u16(32);
    u32(png.length);
    u32(offset);
    offset += png.length;
    body.add(png);
  }
  return (header..add(body.takeBytes())).takeBytes();
}

void main() {
  testWidgets('generate icons', (tester) async {
    await tester.runAsync(() async {
      final logo = await _load(_source);
      const mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
      for (final s in [16, 32, 64, 128, 256, 512, 1024]) {
        File('$mac/app_icon_$s.png').writeAsBytesSync(await _render(logo, s, inset: 0.08));
      }
      final ico = {
        for (final s in [16, 24, 32, 48, 64, 128, 256])
          s: _small[s] != null ? File(_small[s]!).readAsBytesSync() : await _render(logo, s),
      };
      File('windows/runner/resources/app_icon.ico').writeAsBytesSync(_ico(ico));
      for (final s in [64, 128, 256, 512]) {
        File('packaging/linux/icon-$s.png').writeAsBytesSync(await _render(logo, s));
      }
      // Android 7 and older use ic_launcher; newer versions put
      // ic_launcher_foreground (108 dp, logo inside the 66 dp safe zone) on
      // the icon_background colour.
      const densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
      for (final MapEntry(key: density, value: scale) in densities.entries) {
        final dir = 'android/app/src/main/res/mipmap-$density';
        File('$dir/ic_launcher.png').writeAsBytesSync(await _render(logo, (48 * scale).round()));
        File('$dir/ic_launcher_foreground.png')
            .writeAsBytesSync(await _render(logo, (108 * scale).round(), inset: 0.2));
        // The splash screen's logo, as big as lib/app/splash.dart draws it.
        final splash = Directory('android/app/src/main/res/drawable-$density')..createSync();
        File('${splash.path}/splash_logo.png').writeAsBytesSync(await _render(logo, (splashLogoSize * scale).round()));
      }
    });
  });
}
