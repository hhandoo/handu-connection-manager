import 'dart:convert';

import '../../../domain/entities/endpoint.dart';

/// Turns text typed in the terminal into what a Telnet or serial line
/// expects, and the line's bytes back into text.
///
/// xterm sends a carriage return for the Enter key; the line gets what
/// [enterKey] says instead. [encoding] is `utf-8`, `iso-8859-1` or
/// `us-ascii`; characters it cannot hold are sent as `?`.
class LineText {
  LineText({required this.enterKey, this.encoding = 'utf-8'});

  final EnterKey enterKey;
  final String encoding;

  String get _enter => switch (enterKey) {
    EnterKey.cr => '\r',
    EnterKey.lf => '\n',
    EnterKey.crlf => '\r\n',
  };

  /// The bytes for [typed].
  List<int> encode(String typed) {
    final text = typed.contains('\r') ? typed.replaceAll('\r', _enter) : typed;
    return switch (encoding) {
      'iso-8859-1' => [for (final c in text.runes) c <= 0xff ? c : 0x3f],
      'us-ascii' => [for (final c in text.runes) c <= 0x7f ? c : 0x3f],
      _ => utf8.encode(text),
    };
  }

  /// A decoder for the line's bytes that keeps a character split across
  /// reads whole.
  Converter<List<int>, String> decoder() => switch (encoding) {
    'iso-8859-1' => const Latin1Decoder(allowInvalid: true),
    'us-ascii' => const AsciiDecoder(allowInvalid: true),
    _ => const Utf8Decoder(allowMalformed: true),
  };

  /// What the screen shows for [typed] when the app echoes it itself: the
  /// Enter key moves to the start of the next line.
  static String echo(String typed) => typed.replaceAll('\r', '\r\n');
}
