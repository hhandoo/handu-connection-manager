// Writes the application icon, made from assets/branding/logo.png, in every
// format the platform projects need. Run from the repository root:
//
//   flutter test tool/generate_icons.dart
//
// It is a "test" only because that is the simplest way to get dart:ui
// rendering without a window.
import 'dart:io';
import 'dart:math';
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

/// The crest as one flat shape for Android 13's themed icons, which the
/// launcher tints to match the wallpaper: the shield's own outline, with the
/// eagle (the crest's gold and white areas) cut out of it. It is made from
/// the logo, not drawn: the icon package has no monochrome variant
/// (docs/BRANDING.md). It is worked out once at [_shapeSize] and then scaled
/// to each density like the other layers, so it is equally clean at all of
/// them. Only gold/white well inside the shield counts (the gold rim does
/// not), the edge is smoothed lightly, and only the largest area is kept, so
/// the small folder badge and circuit dots drop out.
Future<Image> _monochromeShape(Image logo) async {
  const size = _shapeSize, n = size * size;
  final recorder = PictureRecorder();
  Canvas(recorder).drawImageRect(
    logo,
    Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
    const Rect.fromLTWH(0, 0, size + 0.0, size + 0.0),
    Paint()..filterQuality = FilterQuality.high,
  );
  final rgba = (await (await recorder.endRecording().toImage(size, size)).toByteData())!.buffer.asUint8List();
  final shield = Float64List(n);
  for (var i = 0; i < n; i++) {
    if (rgba[4 * i + 3] >= 128) shield[i] = 1;
  }
  // A pixel is well inside when the whole square around it is shield.
  final inner = _boxBlur(shield, size, (size * 0.045).round());
  var eagle = Float64List(n);
  for (var i = 0; i < n; i++) {
    if (inner[i] < 0.9999) continue;
    final r = rgba[4 * i], g = rgba[4 * i + 1], b = rgba[4 * i + 2];
    final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    final hi = max(r, max(g, b)), lo = min(r, min(g, b));
    final sat = hi == 0 ? 0.0 : (hi - lo) / hi;
    // Gold feathers and beak are warm; the head is light and unsaturated.
    if ((r > b + 31 && lum > 89) || (lum > 191 && sat < 0.25)) eagle[i] = 1;
  }
  // Smooth lightly and keep what is at least 40% eagle; stronger smoothing
  // erases the feathers.
  for (var pass = 0; pass < 2; pass++) {
    eagle = _boxBlur(eagle, size, 5);
  }
  const threshold = 0.4;
  final label = Int32List(n);
  var best = 0, bestCount = 0, next = 0;
  final stack = <int>[];
  for (var i = 0; i < n; i++) {
    if (eagle[i] < threshold || label[i] != 0) continue;
    next++;
    var count = 0;
    stack.add(i);
    label[i] = next;
    while (stack.isNotEmpty) {
      final p = stack.removeLast();
      count++;
      final x = p % size, y = p ~/ size;
      for (final q in [if (x > 0) p - 1, if (x < size - 1) p + 1, if (y > 0) p - size, if (y < size - 1) p + size]) {
        if (label[q] == 0 && eagle[q] >= threshold) {
          label[q] = next;
          stack.add(q);
        }
      }
    }
    if (count > bestCount) (best, bestCount) = (next, count);
  }
  final out = Uint8List(4 * n);
  for (var i = 0; i < n; i++) {
    final x = i % size, y = i ~/ size;
    // A soft edge around the threshold, inside the kept area and the ring of
    // pixels just outside it.
    final near =
        label[i] == best ||
        (x > 0 && label[i - 1] == best) ||
        (x < size - 1 && label[i + 1] == best) ||
        (y > 0 && label[i - size] == best) ||
        (y < size - 1 && label[i + size] == best);
    final cut = near ? ((eagle[i] - (threshold - 0.15)) / 0.3).clamp(0.0, 1.0) : 0.0;
    out[4 * i + 3] = (rgba[4 * i + 3] * (1 - cut)).round();
  }
  final buffer = await ImmutableBuffer.fromUint8List(out);
  final descriptor = ImageDescriptor.raw(buffer, width: size, height: size, pixelFormat: PixelFormat.rgba8888);
  return (await (await descriptor.instantiateCodec()).getNextFrame()).image;
}

const _shapeSize = 1024;

/// The mean over the (2r+1)² square around each pixel, edges repeated.
Float64List _boxBlur(Float64List src, int size, int r) {
  final k = 2 * r + 1;
  final tmp = Float64List(src.length), dst = Float64List(src.length);
  for (var y = 0; y < size; y++) {
    var sum = 0.0;
    for (var j = -r; j <= r; j++) {
      sum += src[y * size + j.clamp(0, size - 1)];
    }
    for (var x = 0; x < size; x++) {
      tmp[y * size + x] = sum / k;
      sum += src[y * size + (x + r + 1).clamp(0, size - 1)] - src[y * size + (x - r).clamp(0, size - 1)];
    }
  }
  for (var x = 0; x < size; x++) {
    var sum = 0.0;
    for (var j = -r; j <= r; j++) {
      sum += tmp[j.clamp(0, size - 1) * size + x];
    }
    for (var y = 0; y < size; y++) {
      dst[y * size + x] = sum / k;
      sum += tmp[(y + r + 1).clamp(0, size - 1) * size + x] - tmp[(y - r).clamp(0, size - 1) * size + x];
    }
  }
  return dst;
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
      final monochrome = await _monochromeShape(logo);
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
      // the icon_background colour, and launchers with themed icons
      // (Android 13 and later) tint ic_launcher_monochrome instead.
      const densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
      for (final MapEntry(key: density, value: scale) in densities.entries) {
        final dir = 'android/app/src/main/res/mipmap-$density';
        File('$dir/ic_launcher.png').writeAsBytesSync(await _render(logo, (48 * scale).round()));
        File('$dir/ic_launcher_foreground.png')
            .writeAsBytesSync(await _render(logo, (108 * scale).round(), inset: 0.2));
        File('$dir/ic_launcher_monochrome.png')
            .writeAsBytesSync(await _render(monochrome, (108 * scale).round(), inset: 0.2));
        // The splash screen's logo, as big as lib/app/splash.dart draws it.
        final splash = Directory('android/app/src/main/res/drawable-$density')..createSync();
        File('${splash.path}/splash_logo.png').writeAsBytesSync(await _render(logo, (splashLogoSize * scale).round()));
      }
    });
  });
}
