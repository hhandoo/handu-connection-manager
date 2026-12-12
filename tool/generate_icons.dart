// Draws the application icon and writes it in every format the platform
// projects need. Run from the repository root:
//
//   flutter test tool/generate_icons.dart
//
// It is a "test" only because that is the simplest way to get dart:ui
// rendering without a window.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

const _accent = Color(0xFF3B82F6);
const _accentDark = Color(0xFF1D4ED8);

Future<Uint8List> _render(int size, {required bool macStyle}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)..scale(size / 1024);
  // macOS icons keep a transparent margin; Windows and Linux use the full tile.
  final tile = macStyle ? const Rect.fromLTWH(100, 100, 824, 824) : const Rect.fromLTWH(32, 32, 960, 960);
  canvas.drawRRect(
    RRect.fromRectAndRadius(tile, Radius.circular(tile.width * 0.225)),
    Paint()..shader = Gradient.linear(tile.topLeft, tile.bottomRight, [_accent, _accentDark]),
  );
  final stroke = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = tile.width * 0.088
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  Offset at(double x, double y) => Offset(tile.left + tile.width * x, tile.top + tile.height * y);
  final a = at(0.27, 0.32), b = at(0.46, 0.5), c = at(0.27, 0.68);
  canvas
    ..drawPath(
      Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy),
      stroke,
    )
    ..drawLine(at(0.53, 0.69), at(0.74, 0.69), stroke);
  final image = await recorder.endRecording().toImage(size, size);
  return (await image.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List();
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
      const mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
      for (final s in [16, 32, 64, 128, 256, 512, 1024]) {
        File('$mac/app_icon_$s.png').writeAsBytesSync(await _render(s, macStyle: true));
      }
      final ico = {
        for (final s in [16, 24, 32, 48, 64, 128, 256]) s: await _render(s, macStyle: false),
      };
      File('windows/runner/resources/app_icon.ico').writeAsBytesSync(_ico(ico));
      for (final s in [64, 128, 256, 512]) {
        File('packaging/linux/icon-$s.png').writeAsBytesSync(await _render(s, macStyle: false));
      }
      // Android 7 and older. Newer versions use the vector in
      // android/app/src/main/res/drawable/ic_launcher_foreground.xml.
      const densities = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
      for (final MapEntry(key: density, value: s) in densities.entries) {
        File('android/app/src/main/res/mipmap-$density/ic_launcher.png')
            .writeAsBytesSync(await _render(s, macStyle: false));
      }
    });
  });
}
