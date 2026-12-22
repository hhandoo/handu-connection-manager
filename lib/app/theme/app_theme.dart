import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../domain/entities/app_settings.dart';

/// Spacing scale (4-pt grid). Use these instead of ad-hoc numbers.
class Space {
  const Space._();
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
}

/// Fixed chrome dimensions.
class Chrome {
  const Chrome._();
  static const topBarHeight = 44.0;
  static const statusBarHeight = 26.0;
  static const sidebarWidth = 232.0;
  static const sidebarCompactWidth = 56.0;
}

/// Semantic status colours shared by indicators and badges.
///
/// The environment colours are the loudest thing in the app on purpose:
/// they say which kind of server a terminal is typing into. Staging is
/// orange, not amber, so that it never reads as the gold accent.
class StatusColors {
  const StatusColors._();
  static const online = Color(0xFF30A46C);
  static const connecting = Color(0xFFF0A92E);
  static const offline = Color(0xFF7C7C85);
  static const error = Color(0xFFE5484D);
  static const production = error;
  static const staging = Color(0xFFF07D2E);
  static const development = Color(0xFF3E9BFF);
  static const testing = Color(0xFF9B7BFF);

  // Generic meanings for states that are not about a connection.
  static const success = online;
  static const warning = connecting;
  static const danger = error;
  static const neutral = offline;
  static const info = development;

  /// [c] for text. The bright colours suit dots, tints and borders but fall
  /// short of WCAG AA (4.5:1) as small text, most of all on white; these
  /// shades reach at least 4.5:1 on a card and on a pill's tint.
  static Color text(Color c, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    // Same values as several names above (production is error), so compare
    // by colour; any other colour is returned as it is.
    if (c == online) return dark ? const Color(0xFF4CC38A) : const Color(0xFF18794E);
    if (c == connecting) return dark ? connecting : const Color(0xFF8F5300);
    if (c == offline) return dark ? const Color(0xFFA1A1AA) : const Color(0xFF55555E);
    if (c == error) return dark ? const Color(0xFFFF6369) : const Color(0xFFB42318);
    if (c == staging) return dark ? staging : const Color(0xFFB54708);
    if (c == development) return dark ? const Color(0xFF70B8FF) : const Color(0xFF1D5FC2);
    if (c == testing) return dark ? const Color(0xFFB9A4FF) : const Color(0xFF6941C6);
    return c;
  }
}

/// The gold of the crest, in the shades the interface needs.
class Crest {
  const Crest._();

  /// Fills: the primary button, the selection marker, focus rings.
  static const gold = Color(0xFFC9962B);

  /// Gold as text or an icon on the dark surfaces (9:1).
  static const goldOnDark = Color(0xFFE0B354);

  /// Gold as text or an icon on the light surfaces (5:1).
  static const goldOnLight = Color(0xFF8A6412);

  /// Text on a gold fill (6.9:1).
  static const ink = Color(0xFF1A1405);
}

/// Monospace font for UI text (fingerprints, paths, addresses, host names):
/// IBM Plex Mono, bundled by the app (pubspec.yaml). The terminal uses the
/// font chosen in Settings instead.
const monoFont = 'IBMPlexMono';

/// The interface font: IBM Plex Sans, bundled by the app.
const sansFont = 'IBMPlexSans';

class AppTheme {
  const AppTheme._();

  /// Graphite surfaces with one accent: the crest's gold by default.
  /// Radii stay tight, as suits a dense tool for engineers.
  static ThemeData build(AppSettings settings, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final base = dark ? ColorSchemes.darkZinc : ColorSchemes.lightZinc;
    final neutralAccent = settings.accent == AccentColor.neutral;
    final accent = Color(settings.accent.argb);
    final scheme = base.copyWith(
      background: () => dark ? const Color(0xFF121214) : const Color(0xFFF7F7F8),
      foreground: () => dark ? const Color(0xFFECECEE) : const Color(0xFF18181B),
      card: () => dark ? const Color(0xFF17171A) : const Color(0xFFFFFFFF),
      cardForeground: () => dark ? const Color(0xFFECECEE) : const Color(0xFF18181B),
      popover: () => dark ? const Color(0xFF1C1C20) : const Color(0xFFFFFFFF),
      popoverForeground: () => dark ? const Color(0xFFECECEE) : const Color(0xFF18181B),
      muted: () => dark ? const Color(0xFF212126) : const Color(0xFFEFEFF1),
      mutedForeground: () => dark ? const Color(0xFF9A9AA3) : const Color(0xFF5F5F68),
      accent: () => dark ? const Color(0xFF26262B) : const Color(0xFFEAEAED),
      border: () => dark ? const Color(0xFF2C2C32) : const Color(0xFFDEDEE2),
      input: () => dark ? const Color(0xFF33333A) : const Color(0xFFD4D4D9),
      destructive: () => const Color(0xFFD92D20),
      destructiveForeground: () => const Color(0xFFFFFFFF),
      primary: neutralAccent ? null : () => accent,
      primaryForeground: neutralAccent ? null : () => onAccent(accent),
      ring: () => accent,
    );
    return ThemeData(
      colorScheme: scheme,
      radius: 0.4,
      scaling: 1,
      density: Density.defaultDensity,
      typography: const Typography.geist(
        sans: TextStyle(fontFamily: sansFont),
        mono: TextStyle(fontFamily: monoFont),
        inlineCode: TextStyle(fontFamily: monoFont, fontSize: 14, fontWeight: FontWeight.w500),
      ),
    );
  }

  /// Text on an [accent] fill: near-black on the light accents (gold, amber,
  /// emerald), white on the dark ones, whichever is the more legible.
  static Color onAccent(Color accent) => accent.computeLuminance() > 0.2 ? Crest.ink : const Color(0xFFFFFFFF);

  /// The accent as text or an icon on the page's surfaces, legible in both
  /// modes: the gold's own shades, or the accent itself.
  static Color accentText(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    if (primary == Crest.gold) return theme.brightness == Brightness.dark ? Crest.goldOnDark : Crest.goldOnLight;
    return primary;
  }

  static Color environmentColor(String env) => switch (env) {
    'production' => StatusColors.production,
    'staging' => StatusColors.staging,
    'development' => StatusColors.development,
    'testing' => StatusColors.testing,
    _ => StatusColors.offline,
  };
}
