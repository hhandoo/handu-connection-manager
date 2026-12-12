import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:xterm2/xterm.dart' hide CursorStyle;

import '../../domain/entities/terminal_profile.dart';

class TerminalThemeSpec {
  const TerminalThemeSpec(this.id, this.name, this.theme, {this.dark = true});
  final String id;
  final String name;
  final TerminalTheme theme;
  final bool dark;
}

TerminalTheme _t({
  required int bg,
  required int fg,
  required int cursor,
  required int selection,
  required List<int> c, // 16 ANSI colours
}) {
  Color k(int v) => Color(v);
  return TerminalTheme(
    background: k(bg),
    foreground: k(fg),
    cursor: k(cursor),
    selection: k(selection),
    black: k(c[0]),
    red: k(c[1]),
    green: k(c[2]),
    yellow: k(c[3]),
    blue: k(c[4]),
    magenta: k(c[5]),
    cyan: k(c[6]),
    white: k(c[7]),
    brightBlack: k(c[8]),
    brightRed: k(c[9]),
    brightGreen: k(c[10]),
    brightYellow: k(c[11]),
    brightBlue: k(c[12]),
    brightMagenta: k(c[13]),
    brightCyan: k(c[14]),
    brightWhite: k(c[15]),
    searchHitBackground: const Color(0xFFFFE066),
    searchHitBackgroundCurrent: const Color(0xFFFF9F1A),
    searchHitForeground: const Color(0xFF000000),
  );
}

/// Built-in terminal colour schemes. The non-"Handu" palettes are the
/// published open-source schemes (Solarized, Nord, Gruvbox, One Half).
class TerminalThemes {
  const TerminalThemes._();

  static final all = <TerminalThemeSpec>[
    TerminalThemeSpec(
      'handu-dark',
      'Handu Dark',
      _t(
        bg: 0xFF0C0C0E,
        fg: 0xFFD4D4D8,
        cursor: 0xFFE4E4E7,
        selection: 0x553B82F6,
        c: const [
          0xFF18181B,
          0xFFF87171,
          0xFF4ADE80,
          0xFFFACC15,
          0xFF60A5FA,
          0xFFC084FC,
          0xFF22D3EE,
          0xFFD4D4D8,
          0xFF52525B,
          0xFFFCA5A5,
          0xFF86EFAC,
          0xFFFDE68A,
          0xFF93C5FD,
          0xFFD8B4FE,
          0xFF67E8F9,
          0xFFFAFAFA,
        ],
      ),
    ),
    TerminalThemeSpec(
      'handu-light',
      'Handu Light',
      dark: false,
      _t(
        bg: 0xFFFFFFFF,
        fg: 0xFF27272A,
        cursor: 0xFF18181B,
        selection: 0x403B82F6,
        c: const [
          0xFF27272A,
          0xFFDC2626,
          0xFF16A34A,
          0xFFA16207,
          0xFF2563EB,
          0xFF9333EA,
          0xFF0891B2,
          0xFFA1A1AA,
          0xFF52525B,
          0xFFEF4444,
          0xFF22C55E,
          0xFFCA8A04,
          0xFF3B82F6,
          0xFFA855F7,
          0xFF06B6D4,
          0xFFE4E4E7,
        ],
      ),
    ),
    TerminalThemeSpec(
      'solarized-dark',
      'Solarized Dark',
      _t(
        bg: 0xFF002B36,
        fg: 0xFF839496,
        cursor: 0xFF93A1A1,
        selection: 0x66073642,
        c: const [
          0xFF073642,
          0xFFDC322F,
          0xFF859900,
          0xFFB58900,
          0xFF268BD2,
          0xFFD33682,
          0xFF2AA198,
          0xFFEEE8D5,
          0xFF002B36,
          0xFFCB4B16,
          0xFF586E75,
          0xFF657B83,
          0xFF839496,
          0xFF6C71C4,
          0xFF93A1A1,
          0xFFFDF6E3,
        ],
      ),
    ),
    TerminalThemeSpec(
      'solarized-light',
      'Solarized Light',
      dark: false,
      _t(
        bg: 0xFFFDF6E3,
        fg: 0xFF657B83,
        cursor: 0xFF586E75,
        selection: 0x55EEE8D5,
        c: const [
          0xFF073642,
          0xFFDC322F,
          0xFF859900,
          0xFFB58900,
          0xFF268BD2,
          0xFFD33682,
          0xFF2AA198,
          0xFFEEE8D5,
          0xFF002B36,
          0xFFCB4B16,
          0xFF586E75,
          0xFF657B83,
          0xFF839496,
          0xFF6C71C4,
          0xFF93A1A1,
          0xFFFDF6E3,
        ],
      ),
    ),
    TerminalThemeSpec(
      'nord',
      'Nord',
      _t(
        bg: 0xFF2E3440,
        fg: 0xFFD8DEE9,
        cursor: 0xFFD8DEE9,
        selection: 0x664C566A,
        c: const [
          0xFF3B4252,
          0xFFBF616A,
          0xFFA3BE8C,
          0xFFEBCB8B,
          0xFF81A1C1,
          0xFFB48EAD,
          0xFF88C0D0,
          0xFFE5E9F0,
          0xFF4C566A,
          0xFFBF616A,
          0xFFA3BE8C,
          0xFFEBCB8B,
          0xFF81A1C1,
          0xFFB48EAD,
          0xFF8FBCBB,
          0xFFECEFF4,
        ],
      ),
    ),
    TerminalThemeSpec(
      'gruvbox-dark',
      'Gruvbox Dark',
      _t(
        bg: 0xFF282828,
        fg: 0xFFEBDBB2,
        cursor: 0xFFEBDBB2,
        selection: 0x66504945,
        c: const [
          0xFF282828,
          0xFFCC241D,
          0xFF98971A,
          0xFFD79921,
          0xFF458588,
          0xFFB16286,
          0xFF689D6A,
          0xFFA89984,
          0xFF928374,
          0xFFFB4934,
          0xFFB8BB26,
          0xFFFABD2F,
          0xFF83A598,
          0xFFD3869B,
          0xFF8EC07C,
          0xFFEBDBB2,
        ],
      ),
    ),
    TerminalThemeSpec(
      'one-half-dark',
      'One Half Dark',
      _t(
        bg: 0xFF282C34,
        fg: 0xFFDCDFE4,
        cursor: 0xFFA3B3CC,
        selection: 0x66474E5D,
        c: const [
          0xFF282C34,
          0xFFE06C75,
          0xFF98C379,
          0xFFE5C07B,
          0xFF61AFEF,
          0xFFC678DD,
          0xFF56B6C2,
          0xFFDCDFE4,
          0xFF5A6374,
          0xFFE06C75,
          0xFF98C379,
          0xFFE5C07B,
          0xFF61AFEF,
          0xFFC678DD,
          0xFF56B6C2,
          0xFFDCDFE4,
        ],
      ),
    ),
  ];

  static TerminalThemeSpec byId(String id) => all.firstWhere((t) => t.id == id, orElse: () => all.first);

  /// Platform default monospace stacks; xterm falls back through them.
  static String defaultFontFamily() {
    if (Platform.isMacOS) return 'Menlo';
    if (Platform.isWindows) return 'Consolas';
    return 'DejaVu Sans Mono';
  }

  static const fallbacks = [
    'JetBrains Mono',
    'Cascadia Mono',
    'SF Mono',
    'Menlo',
    'Consolas',
    'DejaVu Sans Mono',
    'Liberation Mono',
    'Ubuntu Mono',
    'Noto Sans Mono',
    'monospace',
    'Noto Color Emoji',
    'Apple Color Emoji',
    'Segoe UI Emoji',
  ];

  static TerminalStyle style(TerminalProfile profile, {double zoom = 0}) => TerminalStyle(
    fontFamily: profile.fontFamily.trim().isEmpty ? defaultFontFamily() : profile.fontFamily.trim(),
    fontFamilyFallback: fallbacks,
    fontSize: (profile.fontSize + zoom).clamp(6, 48).toDouble(),
    height: profile.lineHeight,
  );

  static TerminalCursorType cursor(CursorStyle style) => switch (style) {
    CursorStyle.block => TerminalCursorType.block,
    CursorStyle.underline => TerminalCursorType.underline,
    CursorStyle.bar => TerminalCursorType.verticalBar,
  };
}
