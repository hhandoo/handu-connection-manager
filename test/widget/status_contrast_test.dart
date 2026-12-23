import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/shared/widgets/common.dart';

import '../support/fonts.dart';

/// Status colours are bright enough for dots and tints, but as small text
/// they must still reach WCAG AA (4.5:1), on a card and on a pill's tint.
void main() {
  setUpAll(loadAppFonts);

  const colours = {
    'online': StatusColors.online,
    'connecting': StatusColors.connecting,
    'offline': StatusColors.offline,
    'error': StatusColors.error,
    'staging': StatusColors.staging,
    'development': StatusColors.development,
    'testing': StatusColors.testing,
  };

  // WCAG 2 contrast ratio.
  double contrast(Color a, Color b) {
    final (x, y) = (a.computeLuminance(), b.computeLuminance());
    return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
  }

  for (final brightness in Brightness.values) {
    test('status text reaches 4.5:1 in the ${brightness.name} theme', () {
      final scheme = AppTheme.build(const AppSettings(), brightness).colorScheme;
      for (final MapEntry(:key, :value) in colours.entries) {
        final text = StatusColors.text(value, brightness);
        // Bare, and under a Pill's fill (the colour at 12%), on every surface
        // a pill sits on: a selected row is muted, a hovered one the accent.
        for (final (name, surface) in [
          ('page', scheme.background),
          ('card', scheme.card),
          ('popover', scheme.popover),
          ('muted', scheme.muted),
          ('hover', scheme.accent),
        ]) {
          expect(contrast(text, surface), greaterThanOrEqualTo(4.5), reason: '$key on $name');
          final pill = Color.alphaBlend(value.withValues(alpha: 0.12), surface);
          expect(contrast(text, pill), greaterThanOrEqualTo(4.5), reason: '$key pill on $name');
        }
      }
    });

    if (brightness == Brightness.light) {
      test('staging and online pills reach 4.5:1 on a selected or hovered row', () {
        final scheme = AppTheme.build(const AppSettings(), brightness).colorScheme;
        double worst(Color c) => [scheme.background, scheme.muted, scheme.accent]
            .map((s) => contrast(StatusColors.text(c, brightness), Color.alphaBlend(c.withValues(alpha: 0.12), s)))
            .reduce((a, b) => a < b ? a : b);
        // Were 4.09 (staging, #B54708) and 4.04 (online, #18794E).
        expect(StatusColors.text(StatusColors.staging, brightness), const Color(0xFF9C3D06));
        expect(StatusColors.text(StatusColors.online, brightness), const Color(0xFF146C44));
        expect(worst(StatusColors.staging), closeTo(5.13, 0.02));
        expect(worst(StatusColors.online), closeTo(4.81, 0.02));
      });
    }

    testWidgets('a pill draws its text in the readable shade (${brightness.name})', (tester) async {
      await tester.pumpWidget(
        ShadcnApp(
          theme: AppTheme.build(const AppSettings(), brightness),
          home: const Center(
            child: Pill(label: 'production', color: StatusColors.production),
          ),
        ),
      );
      final style = tester.widget<Text>(find.text('production')).style!;
      expect(style.color, StatusColors.text(StatusColors.production, brightness));
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  }
}
