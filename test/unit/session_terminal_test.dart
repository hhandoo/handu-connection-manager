import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/features/snippets/snippet_runner.dart';
import 'package:handu_link/features/terminal/terminal_session.dart';
import 'package:xterm2/xterm.dart' show Terminal;

String _b64(String text) => base64.encode(utf8.encode(text));

/// The requests a remote program can make to set the clipboard.
final _requests = {
  'OSC 52': '\x1b]52;c;${_b64('osc52')}\x07',
  'iTerm2 Copy': '\x1b]1337;Copy=:${_b64('iterm2')}\x07',
  'iTerm2 capture': '\x1b]1337;CopyToClipboard=c\x07captured\x1b]1337;EndCopy\x07',
  'kitty': '\x1b]5522;type=write;${_b64('kitty')}\x1b\\',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<String> clipboard;
  setUp(() {
    clipboard = [];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard.add((call.arguments as Map)['text'] as String);
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

  group('SessionTerminal clipboard', () {
    test('the requests are real: a plain terminal would act on each', () {
      final copies = <String>[];
      final plain = Terminal(onClipboardStore: (_, text) => copies.add(text));
      _requests.values.forEach(plain.write);
      expect(copies, ['osc52', 'iterm2', 'captured', 'kitty']);
    });

    test('programs cannot set the clipboard unless allowed', () async {
      final t = SessionTerminal();
      _requests.values.forEach(t.write);
      await pumpEventQueue();
      expect(clipboard, isEmpty);
    });

    test('when allowed, OSC 52 sets it and the setting is read at each request', () async {
      var allowed = true;
      final t = SessionTerminal()..canSetClipboard = () => allowed;
      _requests.values.forEach(t.write);
      await pumpEventQueue();
      expect(clipboard, ['osc52', 'iterm2'], reason: 'the iTerm2 capture and kitty protocols stay off');

      allowed = false;
      t.write(_requests['OSC 52']!);
      await pumpEventQueue();
      expect(clipboard, ['osc52', 'iterm2']);
    });

    test('the handler cannot be replaced and reads are never answered', () async {
      final t = SessionTerminal();
      final out = <String>[];
      t.onOutput = out.add;
      // What TerminalView does with a terminal that has no handler.
      t.onClipboardStore ??= (_, _) => fail('the view installed its handler');
      t.onClipboardStore = (_, _) => fail('replaced');
      t.onClipboardQuery = (_) => 'secret';
      expect(t.onClipboardQuery, isNull);
      t.write(_requests['OSC 52']!);
      t.write('\x1b]52;c;?\x07');
      await pumpEventQueue();
      expect(clipboard, isEmpty);
      expect(out, isEmpty);
    });
  });

  test('a title report is empty, so the title is never typed back', () {
    final t = SessionTerminal();
    final out = <String>[];
    String? title;
    t
      ..onOutput = out.add
      ..onTitleChange = (v) => title = v;
    t.write('\x1b]2;rm -rf ~\x07');
    expect(title, 'rm -rf ~', reason: 'the title is still shown');
    t.write('\x1b[21t');
    t.write('\x1b[20t');
    expect(out, ['\x1b]l\x1b\\']);
  });

  test('snippet text loses control characters; line endings become \\n', () {
    expect(withoutControlCharacters('ls -la\r'), 'ls -la\n');
    expect(withoutControlCharacters('a\r\nb\rc'), 'a\nb\nc');
    expect(withoutControlCharacters('echo hi\x1b[201~\x03\x04\x0f\x15\x7f\u0085'), 'echo hi[201~');
    expect(withoutControlCharacters('printf "%s"\tx\ny'), 'printf "%s"\tx\ny');
    expect(withoutControlCharacters('ünïcødé ✓ 漢字 🌍'), 'ünïcødé ✓ 漢字 🌍');
  });

  test('programs may not set the clipboard by default, and the choice is kept', () {
    expect(const AppSettings().programsCanSetClipboard, isFalse);
    expect(AppSettings.fromJson(const {}).programsCanSetClipboard, isFalse, reason: 'settings saved before it existed');
    final on = AppSettings.fromJson(const AppSettings(programsCanSetClipboard: true).toJson());
    expect(on.programsCanSetClipboard, isTrue);
  });
}
