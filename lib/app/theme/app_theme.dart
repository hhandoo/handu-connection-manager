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
class StatusColors {
  const StatusColors._();
  static const online = Color(0xFF22C55E);
  static const connecting = Color(0xFFF59E0B);
  static const offline = Color(0xFF71717A);
  static const error = Color(0xFFEF4444);
  static const production = Color(0xFFEF4444);
  static const staging = Color(0xFFF59E0B);
  static const development = Color(0xFF3B82F6);
  static const testing = Color(0xFF8B5CF6);

  // Generic meanings for states that are not about a connection.
  static const success = online;
  static const warning = connecting;
  static const danger = error;
  static const neutral = offline;
  static const info = development;

  /// [c] for text. The bright colours suit dots, tints and borders but fall
  /// short of WCAG AA (4.5:1) as small text, most of all on white; these
  /// shades reach at least 5:1 on a card and on a pill's tint.
  static Color text(Color c, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    // Same values as several names above (production is error), so compare
    // by colour; any other colour is returned as it is.
    if (c == online) return dark ? online : const Color(0xFF166534);
    if (c == connecting) return dark ? connecting : const Color(0xFF92400E);
    if (c == offline) return dark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    if (c == error) return dark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
    if (c == development) return dark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
    if (c == testing) return dark ? const Color(0xFFA78BFA) : const Color(0xFF6D28D9);
    return c;
  }
}

/// Monospace font for UI text (fingerprints, paths, addresses), bundled with
/// shadcn_flutter. Always pass [monoPackage] too: the library's base style
/// names its package, and Flutter then resolves a merged family inside that
/// package, so a plain 'monospace' silently falls back to a default font.
const monoFont = 'GeistMono';
const monoPackage = 'shadcn_flutter';

class AppTheme {
  const AppTheme._();

  /// Dark-first, neutral (zinc) palette with a single accent colour and
  /// tight radii appropriate for a dense developer tool.
  static ThemeData build(AppSettings settings, Brightness brightness) {
    final accent = Color(settings.accent.argb);
    final dark = brightness == Brightness.dark;
    final base = dark ? ColorSchemes.darkZinc : ColorSchemes.lightZinc;
    final neutralAccent = settings.accent == AccentColor.neutral;
    final scheme = base.copyWith(
      background: () => dark ? const Color(0xFF0C0C0E) : const Color(0xFFFFFFFF),
      card: () => dark ? const Color(0xFF111114) : const Color(0xFFFFFFFF),
      popover: () => dark ? const Color(0xFF141417) : const Color(0xFFFFFFFF),
      muted: () => dark ? const Color(0xFF1C1C21) : const Color(0xFFF4F4F5),
      border: () => dark ? const Color(0xFF26262C) : const Color(0xFFE4E4E7),
      input: () => dark ? const Color(0xFF2A2A31) : const Color(0xFFE4E4E7),
      destructive: () => const Color(0xFFDC2626),
      destructiveForeground: () => const Color(0xFFFFFFFF),
      primary: neutralAccent ? null : () => accent,
      primaryForeground: neutralAccent ? null : () => const Color(0xFFFFFFFF),
      ring: () => accent,
    );
    return ThemeData(colorScheme: scheme, radius: 0.45, scaling: 1, density: Density.defaultDensity);
  }

  static Color environmentColor(String env) => switch (env) {
    'production' => StatusColors.production,
    'staging' => StatusColors.staging,
    'development' => StatusColors.development,
    'testing' => StatusColors.testing,
    _ => StatusColors.offline,
  };
}
