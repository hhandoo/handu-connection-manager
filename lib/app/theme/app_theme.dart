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

/// The type scale, in logical pixels. Use these instead of `fontSize:`
/// literals; there is no 13 or 15.
class TypeScale {
  const TypeScale._();

  /// Chips only: pills and key hints.
  static const chip = 11.0;

  /// Captions, section labels, meta lines, chart labels.
  static const caption = 12.0;

  /// Body text and rows.
  static const body = 14.0;

  /// Emphasis: a stat's value, a dialog's lead line.
  static const emphasis = 16.0;

  /// Page titles.
  static const title = 18.0;

  /// Rare display numbers.
  static const display = 24.0;
}

/// Sizes of things a person points at or looks for.
class Targets {
  const Targets._();

  /// The smallest pointer target on a desktop (WCAG 2.5.8).
  static const minDesktop = 24.0;

  /// The smallest touch target on a phone or tablet.
  static const minTouch = 44.0;

  /// Width of every focus ring, drawn in `colorScheme.ring`.
  static const focusRingWidth = 2.0;
}

/// Motion that respects the platform's reduced-motion setting. Wrap every
/// duration a shared widget animates with in [duration].
class Motion {
  const Motion._();

  /// True when the person asked the platform for less motion.
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [d], or no time at all when motion is reduced.
  static Duration duration(BuildContext context, Duration d) => reduced(context) ? Duration.zero : d;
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

/// The shades of one accent: its [fill] for buttons and selection markers,
/// and the shades that read as text, an icon or a focus ring on the page's
/// surfaces, at least 4.5:1 on the page, a card, a popover and a muted row.
class AccentShades {
  const AccentShades({required this.fill, required this.onLight, required this.onDark});
  final Color fill;
  final Color onLight;
  final Color onDark;

  Color on(Brightness brightness) => brightness == Brightness.dark ? onDark : onLight;

  /// The stored accent is kept as it is; only how it is drawn changes.
  /// Neutral has none: it uses the zinc theme's own primary.
  static AccentShades? of(AccentColor accent) => switch (accent) {
    AccentColor.gold => const AccentShades(fill: Crest.gold, onLight: Crest.goldOnLight, onDark: Crest.goldOnDark),
    AccentColor.blue => const AccentShades(
      fill: Color(0xFF3B82F6),
      onLight: Color(0xFF0B5EE7),
      onDark: Color(0xFF4C8DF7),
    ),
    // White on #8B5CF6 is 4.23:1; the deeper violet takes white at 5.7:1.
    AccentColor.violet => const AccentShades(
      fill: Color(0xFF7C3AED),
      onLight: Color(0xFF763FF4),
      onDark: Color(0xFF9E77F7),
    ),
    AccentColor.emerald => const AccentShades(
      fill: Color(0xFF10B981),
      onLight: Color(0xFF0A7753),
      onDark: Color(0xFF10B981),
    ),
    AccentColor.amber => const AccentShades(
      fill: Color(0xFFF59E0B),
      onLight: Color(0xFF8F5C06),
      onDark: Color(0xFFF59E0B),
    ),
    AccentColor.rose => const AccentShades(
      fill: Color(0xFFF43F5E),
      onLight: Color(0xFFD00C2E),
      onDark: Color(0xFFF55570),
    ),
    AccentColor.neutral => null,
  };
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
    final shades = AccentShades.of(settings.accent);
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
      primary: shades == null ? null : () => shades.fill,
      primaryForeground: shades == null ? null : () => onAccent(shades.fill),
      // Opaque and in the accent's text shade, so a focus ring reaches 3:1
      // against every surface in both modes; neutral uses its primary.
      ring: () => shades?.on(brightness) ?? base.primary,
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

  /// Text on an [accent] fill: near-black ([Crest.ink]) or white, whichever
  /// has the higher contrast with it.
  static Color onAccent(Color accent) {
    const white = Color(0xFFFFFFFF);
    return contrast(Crest.ink, accent) >= contrast(white, accent) ? Crest.ink : white;
  }

  /// The accent as text or an icon on the page's surfaces, at least 4.5:1 in
  /// both modes. It is the same shade as the focus ring.
  static Color accentText(BuildContext context) => Theme.of(context).colorScheme.ring;

  /// The destructive red as text: the fill (`colorScheme.destructive`) is
  /// below 4.5:1 on the dark surfaces. Keep the fill for buttons, borders
  /// and icons.
  static Color destructiveText(BuildContext context) =>
      StatusColors.text(StatusColors.error, Theme.of(context).brightness);

  /// The outline of a text field or a select: at least 3:1 against the page,
  /// a card and a popover. `colorScheme.border` stays for dividers.
  static Color fieldBorder(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF6B6B74) : const Color(0xFF85858D);

  /// WCAG 2 contrast ratio of two opaque colours.
  static double contrast(Color a, Color b) {
    final (x, y) = (a.computeLuminance(), b.computeLuminance());
    return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
  }

  static Color environmentColor(String env) => switch (env) {
    'production' => StatusColors.production,
    'staging' => StatusColors.staging,
    'development' => StatusColors.development,
    'testing' => StatusColors.testing,
    _ => StatusColors.offline,
  };
}

/// The component themes the app's colour scheme alone cannot express:
///
/// * focus rings: shadcn draws its focus outline in `ring` at half opacity,
///   below 3:1 on every surface; here it is opaque and [Targets.focusRingWidth]
///   wide;
/// * text field and select outlines in [AppTheme.fieldBorder], at least 3:1.
///
/// Placed above every page (the shell and each dialog go through `MenuHost`,
/// which adds it), and best also at the app's root.
class AppComponentThemes extends StatelessWidget {
  const AppComponentThemes({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final field = AppTheme.fieldBorder(theme.brightness);
    return ComponentTheme<FocusOutlineTheme>(
      data: FocusOutlineTheme(
        border: Border.all(color: theme.colorScheme.ring, width: Targets.focusRingWidth),
      ),
      child: ComponentTheme<TextFieldTheme>(
        data: TextFieldTheme(
          border: Border.all(color: field, strokeAlign: BorderSide.strokeAlignCenter),
        ),
        child: ComponentTheme<SelectTheme>(
          data: SelectTheme(decoration: (context, states, value) => _selectOutline(states, value, field)),
          child: child,
        ),
      ),
    );
  }

  static Decoration _selectOutline(Set<WidgetState> states, Decoration value, Color field) {
    if (states.contains(WidgetState.disabled) || value is! BoxDecoration || value.border == null) return value;
    return value.copyWith(
      border: Border.all(color: field, strokeAlign: BorderSide.strokeAlignCenter),
    );
  }
}
