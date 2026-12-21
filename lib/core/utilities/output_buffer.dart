import 'dart:convert';
import 'dart:typed_data';

/// Collects bytes up to a limit, discarding the rest.
class OutputBuffer {
  OutputBuffer(this.limit);
  final int limit;
  final _builder = BytesBuilder(copy: false);
  bool truncated = false;

  /// Bytes kept so far.
  int get length => _builder.length;

  void add(List<int> chunk) {
    final room = limit - _builder.length;
    if (room <= 0) {
      if (chunk.isNotEmpty) truncated = true;
      return;
    }
    if (chunk.length > room) {
      _builder.add(Uint8List.sublistView(Uint8List.fromList(chunk), 0, room));
      truncated = true;
    } else {
      _builder.add(chunk);
    }
  }

  String text() => const Utf8Decoder(allowMalformed: true).convert(_builder.toBytes());
}
