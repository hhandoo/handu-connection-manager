// The platform icons made by tool/generate_icons.dart are all there and wired
// up, so a launcher or Explorer never falls back to an old or missing one.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// Width and height from a PNG's IHDR chunk.
(int, int) _pngSize(Uint8List b) {
  int u32(int o) => (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
  return (u32(16), u32(20));
}

void main() {
  const res = 'android/app/src/main/res';
  const densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};

  test('Android has every launcher layer at every density', () {
    for (final MapEntry(key: density, value: scale) in densities.entries) {
      for (final (name, dp) in [
        ('ic_launcher', 48),
        ('ic_launcher_foreground', 108),
        ('ic_launcher_monochrome', 108),
      ]) {
        final file = File('$res/mipmap-$density/$name.png');
        expect(file.existsSync(), isTrue, reason: file.path);
        final px = (dp * scale).round();
        expect(_pngSize(file.readAsBytesSync()), (px, px), reason: file.path);
      }
    }
  });

  test('the adaptive icon has a themed-icon layer and a light background', () {
    final xml = File('$res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
    expect(xml, contains('<monochrome android:drawable="@mipmap/ic_launcher_monochrome"'));
    expect(xml, contains('@color/icon_background'));
    final colors = File('$res/values/colors.xml').readAsStringSync();
    final hex = RegExp(r'name="icon_background">#([0-9A-Fa-f]{6})<').firstMatch(colors)!.group(1)!;
    final v = int.parse(hex, radix: 16);
    final lum = (0.2126 * ((v >> 16) & 0xFF) + 0.7152 * ((v >> 8) & 0xFF) + 0.0722 * (v & 0xFF)) / 255;
    expect(lum, greaterThan(0.8), reason: 'the dark crest disappears on a dark tile');
  });

  test('the Windows installer refreshes Explorer icons and uses the app icon', () {
    final iss = File('packaging/windows/handu_link.iss').readAsStringSync();
    expect(iss, contains('ChangesAssociations=yes'));
    expect(iss, contains(r'SetupIconFile=windows\runner\resources\app_icon.ico'));
    expect(File('windows/runner/Runner.rc').readAsStringSync(), contains(r'"resources\\app_icon.ico"'));
  });
}
