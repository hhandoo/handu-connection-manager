import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/features/remote/marker_filter.dart';

void main() {
  const pid = 'handu-pid-1f2e:';
  const prompt = 'handu-sudo-9a8b:';

  /// Feeds [text] in pieces of [size] bytes and returns the kept text and
  /// the number of prompts seen.
  (String, int, int?) feedInPieces(String text, int size, {bool withPrompt = true}) {
    final filter = MarkerFilter(pid, withPrompt ? prompt : null);
    final bytes = utf8.encode(text);
    final kept = <int>[];
    var prompts = 0;
    for (var i = 0; i < bytes.length; i += size) {
      final (clean, found) = filter.feed(bytes.sublist(i, i + size > bytes.length ? bytes.length : i + size));
      kept.addAll(clean);
      prompts += found;
    }
    kept.addAll(filter.flush());
    return (utf8.decode(kept), prompts, filter.pid);
  }

  test('removes the process id line and reads the id, however the bytes are split', () {
    const text = '${pid}4242\nreal error output\n';
    for (final size in [1, 2, 3, 7, 16, 1000]) {
      final (kept, prompts, id) = feedInPieces(text, size);
      expect(kept, 'real error output\n', reason: 'chunks of $size');
      expect(prompts, 0);
      expect(id, 4242);
    }
  });

  test('counts and removes sudo prompts, however the bytes are split', () {
    const text = '${pid}77\n${prompt}Sorry, try again.\n${prompt}warning: ü\n';
    for (final size in [1, 2, 5, 13, 1000]) {
      final (kept, prompts, id) = feedInPieces(text, size);
      expect(kept, 'Sorry, try again.\nwarning: ü\n', reason: 'chunks of $size');
      expect(prompts, 2, reason: 'chunks of $size');
      expect(id, 77);
    }
  });

  test('keeps output that only looks like the start of a marker', () {
    const text = 'handu-pid-\nhandu-sudo-zz\n${pid}5\nhandu-';
    final (kept, prompts, id) = feedInPieces(text, 3);
    expect(kept, 'handu-pid-\nhandu-sudo-zz\nhandu-');
    expect(prompts, 0);
    expect(id, 5);
  });

  test('keeps output printed before the marker, such as from a login script', () {
    final (kept, _, id) = feedInPieces('motd line\n${pid}9\nafter\n', 4, withPrompt: false);
    expect(kept, 'motd line\nafter\n');
    expect(id, 9);
  });

  test('reads only the first process id line', () {
    final (kept, _, id) = feedInPieces('${pid}10\n${pid}11\n', 1000, withPrompt: false);
    expect(id, 10);
    expect(kept, '${pid}11\n');
  });

  test('passes large output through once the id is known', () {
    final filter = MarkerFilter(pid, null);
    filter.feed(utf8.encode('${pid}3\n'));
    final chunk = List<int>.filled(1 << 20, 0x61);
    final (clean, found) = filter.feed(chunk);
    expect(identical(clean, chunk), isTrue);
    expect(found, 0);
  });
}
