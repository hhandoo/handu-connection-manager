import 'package:collection/collection.dart';

enum CursorStyle {
  block('Block'),
  underline('Underline'),
  bar('Bar');

  const CursorStyle(this.label);
  final String label;

  static CursorStyle parse(String? v) => CursorStyle.values.firstWhereOrNull((e) => e.name == v) ?? CursorStyle.block;
}

/// Visual and behavioural terminal configuration that a connection can
/// select. The built-in default profile is derived from settings.
class TerminalProfile {
  const TerminalProfile({
    required this.id,
    required this.name,
    this.fontFamily = '',
    this.fontSize = 13,
    this.lineHeight = 1.2,
    this.themeId = 'handu-dark',
    this.cursorStyle = CursorStyle.block,
    this.cursorBlink = true,
    this.scrollback = 10000,
  });

  static const defaultId = 'default';

  final String id;
  final String name;

  /// Empty means the platform's default monospace font.
  final String fontFamily;
  final double fontSize;
  final double lineHeight;
  final String themeId;
  final CursorStyle cursorStyle;
  final bool cursorBlink;

  /// Lines of scrollback kept per terminal.
  final int scrollback;

  TerminalProfile copyWith({
    String? name,
    String? fontFamily,
    double? fontSize,
    double? lineHeight,
    String? themeId,
    CursorStyle? cursorStyle,
    bool? cursorBlink,
    int? scrollback,
  }) => TerminalProfile(
    id: id,
    name: name ?? this.name,
    fontFamily: fontFamily ?? this.fontFamily,
    fontSize: fontSize ?? this.fontSize,
    lineHeight: lineHeight ?? this.lineHeight,
    themeId: themeId ?? this.themeId,
    cursorStyle: cursorStyle ?? this.cursorStyle,
    cursorBlink: cursorBlink ?? this.cursorBlink,
    scrollback: scrollback ?? this.scrollback,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'fontFamily': fontFamily,
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'themeId': themeId,
    'cursorStyle': cursorStyle.name,
    'cursorBlink': cursorBlink,
    'scrollback': scrollback,
  };

  /// Values outside what the editor allows (from an import, say) are
  /// brought within it.
  static TerminalProfile fromJson(Map<String, Object?> j) => TerminalProfile(
    id: j['id']! as String,
    name: (j['name'] as String?) ?? 'Profile',
    fontFamily: (j['fontFamily'] as String?) ?? '',
    fontSize: ((j['fontSize'] as num?)?.toDouble() ?? 13).clamp(6, 48),
    lineHeight: ((j['lineHeight'] as num?)?.toDouble() ?? 1.2).clamp(1, 2),
    themeId: (j['themeId'] as String?) ?? 'handu-dark',
    cursorStyle: CursorStyle.parse(j['cursorStyle'] as String?),
    cursorBlink: (j['cursorBlink'] as bool?) ?? true,
    scrollback: ((j['scrollback'] as num?)?.toInt() ?? 10000).clamp(100, 200000),
  );
}
