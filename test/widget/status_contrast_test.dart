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
        for (final (name, background) in [
          ('card', scheme.card),
          ('muted', scheme.muted),
          // A Pill's fill: the colour at 12% over the card.
          ('pill', Color.alphaBlend(value.withValues(alpha: 0.12), scheme.card)),
        ]) {
          expect(contrast(text, background), greaterThanOrEqualTo(4.5), reason: '$key on $name');
        }
      }
    });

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
