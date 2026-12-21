import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/features/terminal/history/command_capture.dart';
import 'package:xterm2/xterm.dart';

const _prompt = r'alice@web:~$ ';

/// A shell played by the test: what the user types goes to the capture
/// first, then the "shell" echoes it to the screen, as a real one would.
class _Session {
  _Session({Duration echoWait = const Duration(milliseconds: 20), int columns = 80})
    : terminal = Terminal(maxLines: 1000) {
    terminal.resize(columns, 24);
    capture = CommandCapture(terminal, onCommand: recorded.add, echoWait: echoWait);
  }

  final Terminal terminal;
  late final CommandCapture capture;
  final recorded = <String>[];

  /// Output from the server.
  void out(String text) => terminal.write(text);

  void prompt([String text = _prompt]) => out(text);

  /// Types [text] key by key, echoed.
  void type(String text) {
    for (final c in text.split('')) {
      capture.userInput(c);
      out(c);
    }
  }

  /// Types [text] key by key with no echo (a password).
  void typeSilently(String text) {
    for (final c in text.split('')) {
      capture.userInput(c);
    }
  }

  /// A key or sequence the shell answers with [echo].
  void key(String data, [String echo = '']) {
    capture.userInput(data);
    out(echo);
  }

  /// Enter: the shell moves to the next line.
  void enter() {
    capture.userInput('\r');
    out('\r\n');
  }

  /// Runs [command] at a fresh prompt and prints [output].
  void run(String command, {String output = ''}) {
    prompt();
    type(command);
    enter();
    if (output.isNotEmpty) out(output);
  }
}

Future<void> _wait() => Future<void>.delayed(const Duration(milliseconds: 60));

const _a = '\x1b]133;A\x07';
const _b = '\x1b]133;B\x07';
const _c = '\x1b]133;C\x07';
String _d([int code = 0]) => '\x1b]133;D;$code\x07';

void main() {
  group('screen anchor (no shell marks)', () {
    test('a typed command is read back from the screen and recorded on Enter', () {
      final s = _Session();
      s.prompt();
      expect(s.capture.hasPrompt, isTrue);
      expect(s.capture.currentInput, '');
      s.type('ls -la /var/log');
      expect(s.capture.currentInput, 'ls -la /var/log');
      expect(s.capture.usesShellMarks, isFalse);
      s.enter();
      s.out('total 0\r\n');
      expect(s.recorded, ['ls -la /var/log']);
      expect(s.capture.hasPrompt, isFalse, reason: 'output, not a prompt');
      expect(s.capture.currentInput, isNull);
      s.prompt();
      expect(s.capture.hasPrompt, isTrue);
    });

    test('common prompts are recognised; other text is not', () {
      for (final p in [r'$ ', '# ', '% ', '> ', '❯ ', r'PS C:\Users\a> ', r'[root@db ~]# ', 'user@h ~>']) {
        expect(CommandCapture.promptPattern.hasMatch(p), isTrue, reason: p);
      }
      for (final p in ['Loading...', 'Done', '100%done', '']) {
        expect(CommandCapture.promptPattern.hasMatch(p), isFalse, reason: p);
      }
      final s = _Session();
      s.out('Downloading...');
      expect(s.capture.hasPrompt, isFalse);
      s.type('x');
      s.enter();
      expect(s.recorded, isEmpty);
    });

    test('Enter in a running program is not recorded', () {
      final s = _Session();
      s.run('cat');
      s.type('typed into cat');
      s.enter();
      expect(s.recorded, ['cat']);
    });

    test('Tab completion and cursor keys: the line is what the screen shows', () {
      final s = _Session();
      s.prompt();
      s.type('ech');
      s.key('\t', 'o ');
      s.type('hello world');
      s.key('\x1b[D');
      s.key('\x1b[D', '\x1b[D');
      s.enter();
      expect(s.recorded, ['echo hello world']);
    });

    test('text inserted or deleted at the start of the input (Ctrl+A) keeps the line', () {
      final s = _Session();
      s.prompt();
      s.type('git status');
      s.key('\x01', '\x1b[10D');
      // bash inserts with ICH and deletes with DCH, at the start's column.
      s.key('\x1b[3~', '\x1b[P');
      s.key('g', '\x1b[1@g');
      s.key('\x01', '\x1b[1D');
      s.key('s', '\x1b[1@s');
      s.key('u', '\x1b[1@u');
      s.key('d', '\x1b[1@d');
      s.key('o', '\x1b[1@o');
      s.key(' ', '\x1b[1@ ');
      expect(s.capture.currentInput, 'sudo git status');
      s.enter();
      expect(s.recorded, ['sudo git status']);
    });

    test('a line from history (Up) is recorded as shown', () {
      final s = _Session();
      s.prompt();
      s.key('\x1b[A', 'git status');
      s.enter();
      expect(s.recorded, ['git status']);
    });

    test('bash redraws the line below a list of completions; the new line is read', () {
      final s = _Session();
      s.prompt();
      s.type('ls fo');
      s.key('\t', '\r\nfoo/   four/\r\n${_prompt}ls fo');
      s.type('ur/');
      expect(s.capture.currentInput, 'ls four/');
      s.enter();
      expect(s.recorded, ['ls four/']);
    });

    test('Ctrl+L clears the screen and redraws the line at the top', () {
      final s = _Session();
      s.run('date', output: 'Mon\r\n');
      s.prompt();
      s.type('upt');
      s.key('\x0c', '\x1b[H\x1b[2J${_prompt}upt');
      s.type('ime');
      s.enter();
      expect(s.recorded, ['date', 'uptime']);
    });

    test('Ctrl+C drops the line', () {
      final s = _Session();
      s.prompt();
      s.type('rm -rf build');
      s.key('\x03', '^C\r\n');
      s.prompt();
      s.type('ls');
      s.enter();
      expect(s.recorded, ['ls']);
    });

    test('a long line that wraps is read whole', () {
      final s = _Session(columns: 40);
      final long = 'echo ${'abcdefghij' * 9}';
      s.prompt();
      s.type(long);
      expect(s.terminal.buffer.lines[1].isWrapped, isTrue);
      expect(s.capture.currentInput, long);
      s.enter();
      expect(s.recorded, [long]);
    });

    test('a suggestion shown after the cursor is not part of what Enter runs', () {
      final s = _Session();
      s.prompt();
      s.type('gi');
      s.out('\x1b[2mt status\x1b[0m\x1b[8D');
      s.enter();
      expect(s.recorded, ['gi']);
    });
  });

  group('shell marks (OSC 133)', () {
    test('the input between B and C is recorded', () {
      final s = _Session();
      s.out('$_a$_prompt$_b');
      expect(s.capture.usesShellMarks, isTrue);
      expect(s.capture.hasPrompt, isTrue);
      s.type('make test');
      expect(s.capture.currentInput, 'make test');
      s.enter();
      s.out('${_c}ok\r\n${_d()}');
      expect(s.recorded, ['make test']);
      expect(s.capture.hasPrompt, isFalse);
    });

    test('output that ends like a prompt is not a prompt while marks say output', () {
      final s = _Session();
      s.out('$_a$_prompt$_b');
      s.type('./price');
      s.enter();
      s.out('${_c}Total: 5 \$ ');
      expect(s.capture.hasPrompt, isFalse);
      s.type('yes');
      s.enter();
      expect(s.recorded, ['./price']);
    });

    test('a prompt without marks after marks were seen is not trusted (a nested shell)', () {
      final s = _Session();
      s.out('$_a$_prompt$_b');
      s.type('ssh other');
      s.enter();
      s.out('${_c}Welcome\r\nbob@other:~\$ ');
      expect(s.capture.hasPrompt, isFalse);
      s.type('whoami');
      s.enter();
      expect(s.recorded, ['ssh other']);
    });

    test('a redraw sends new marks and the line is read from the new place', () {
      final s = _Session();
      s.out('$_a$_prompt$_b');
      s.type('ls fo');
      s.key('\t', '\r\nfoo/  four/\r\n$_a$_prompt${_b}ls fo');
      s.type('o');
      s.enter();
      expect(s.recorded, ['ls foo']);
    });

    test('the previous semantic prompt handler still hears the marks, and dispose puts it back', () {
      final heard = <TerminalSemanticPromptContent>[];
      final terminal = Terminal();
      void previous(TerminalSemanticPromptState state) => heard.add(state.content);
      terminal.onSemanticPrompt = previous;
      final recorded = <String>[];
      final capture = CommandCapture(terminal, onCommand: recorded.add);
      terminal.write('$_a\$ $_b');
      expect(heard, [TerminalSemanticPromptContent.prompt, TerminalSemanticPromptContent.input]);
      capture.dispose();
      expect(terminal.onSemanticPrompt, previous);
      capture.userInput('x');
      capture.userInput('\r');
      expect(recorded, isEmpty);
    });
  });

  group('never recorded', () {
    test('a password typed at a sudo prompt, with no echo', () async {
      final s = _Session();
      s.run('sudo apt update');
      s.out('[sudo] password for alice: ');
      expect(s.capture.inSecretPrompt, isTrue);
      expect(s.capture.hasPrompt, isFalse);
      expect(s.capture.currentInput, isNull);
      s.typeSilently('hunter22');
      s.enter();
      await _wait();
      s.out('Sorry, try again.\r\n');
      expect(s.recorded, ['sudo apt update']);
    });

    test('an answer to a PIN or one-time code prompt, even when it is echoed', () {
      for (final question in [
        'Enter PIN for "YubiKey": ',
        'Verification code: ',
        'OTP: ',
        "Enter passphrase for key '/home/alice/.ssh/id_ed25519': ",
        'Password: ',
        'One-time password (OATH) for `alice\': ',
      ]) {
        final s = _Session();
        s.out(question);
        expect(s.capture.inSecretPrompt, isTrue, reason: question);
        s.type('123456');
        expect(s.capture.inSecretPrompt, isTrue, reason: question);
        s.enter();
        expect(s.recorded, isEmpty, reason: question);
      }
    });

    test('a prompt that merely mentions a secret word is still a prompt', () {
      final s = _Session();
      s.prompt('alice@token-server:~/secrets\$ ');
      expect(s.capture.inSecretPrompt, isFalse);
      s.type('echo password:');
      expect(s.capture.inSecretPrompt, isFalse, reason: 'what was typed does not count');
      expect(s.capture.hasPrompt, isTrue);
    });

    test('typing that never shows up (no echo at a prompt-like line)', () async {
      final s = _Session();
      s.prompt('key> ');
      s.typeSilently('s3cr3t-value');
      s.enter();
      await _wait();
      expect(s.recorded, isEmpty);
    });

    test('lines typed in a full-screen program', () {
      final s = _Session();
      s.run('vim notes.txt');
      s.out('\x1b[?1049h~\r\n~\r\n');
      expect(s.capture.hasPrompt, isFalse);
      expect(s.capture.currentInput, isNull);
      s.type('ihello');
      s.enter();
      s.type(':wq');
      s.enter();
      s.out('\x1b[?1049l');
      s.run('ls');
      expect(s.recorded, ['vim notes.txt', 'ls']);
    });

    test('a line starting with a space', () {
      final s = _Session();
      s.run(' export SECRET_THING=1');
      s.run('\tls');
      expect(s.recorded, isEmpty);
    });

    test('a line the redaction rules would change', () {
      final s = _Session();
      s.run('export GITHUB_TOKEN=ghp_${'a' * 36}');
      s.run('mysql -u root -pS3cret db');
      s.run('curl https://bob:pw123@example.com/');
      s.run('deploy --password hunter22');
      expect(s.recorded, isEmpty);
      s.run('git push');
      expect(s.recorded, ['git push']);
    });

    test('a line over 4 KiB', () {
      final s = _Session(columns: 200);
      s.prompt();
      final long = 'echo ${'x' * 4100}';
      s.type(long);
      s.enter();
      expect(s.recorded, isEmpty);
      s.run('echo ${'é' * 2045}');
      expect(s.recorded, ['echo ${'é' * 2045}'], reason: '4095 bytes');
      s.run('echo ${'é' * 2046}');
      expect(s.recorded, hasLength(1), reason: '4097 bytes');
    });

    test('a paste with line breaks, plain or bracketed', () {
      final s = _Session();
      s.prompt();
      s.key('make\rmake install', 'make\r\n');
      expect(s.recorded, isEmpty);
      s.prompt();
      s.key('\x1b[200~for f in *; do\recho \$f; done\x1b[201~', 'for f in *; do');
      s.enter();
      expect(s.recorded, isEmpty);
      s.prompt();
      s.key('\x1b[200~uname -a\x1b[201~', 'uname -a');
      s.enter();
      expect(s.recorded, ['uname -a']);
    });
  });

  group('echo that arrives late', () {
    test('Enter before the echo: the line is recorded once it shows', () async {
      final s = _Session(echoWait: const Duration(seconds: 1));
      s.prompt();
      s.typeSilently('uptime');
      s.capture.userInput('\r');
      expect(s.recorded, isEmpty);
      s.out('uptime\r\n 10:00 up 3 days\r\n');
      expect(s.recorded, ['uptime']);
    });

    test('a partial echo at Enter waits for the rest rather than recording a part', () async {
      final s = _Session();
      s.prompt();
      s.typeSilently('ls');
      s.out('l');
      s.capture.userInput('\r');
      expect(s.recorded, isEmpty);
      s.out('s\r\n');
      expect(s.recorded, ['ls']);
    });

    test('after an editing key, an empty line at Enter waits for the screen', () async {
      final s = _Session();
      s.prompt();
      s.capture.userInput('\x1b[A');
      s.capture.userInput('\r');
      s.out('htop\r\n');
      expect(s.recorded, ['htop']);
      await _wait();
      expect(s.recorded, ['htop']);
    });

    test('after an editing key, keys whose echo is late are part of the line', () async {
      final s = _Session(echoWait: const Duration(seconds: 1));
      s.prompt();
      s.type('git status');
      // Ctrl+A: the shell moves the cursor to the start of the input.
      s.key('\x01', '\x1b[10D');
      s.typeSilently('sudo ');
      s.capture.userInput('\r');
      expect(s.recorded, isEmpty, reason: 'the screen does not show the line that runs yet');
      // The echo arrives: bash inserts the text, then takes the line.
      s.out('\x1b[5@sudo ');
      expect(s.recorded, isEmpty);
      s.out('\r\n');
      expect(s.recorded, ['sudo git status']);
    });

    test('Up twice, then Enter before the second echo: the second entry is recorded', () async {
      final s = _Session(echoWait: const Duration(seconds: 1));
      s.prompt();
      s.key('\x1b[A', 'make test');
      s.capture.userInput('\x1b[A');
      s.capture.userInput('\r');
      expect(s.recorded, isEmpty);
      s.out('\r$_prompt\x1b[Kgit pull');
      expect(s.recorded, isEmpty);
      s.out('\r\n');
      expect(s.recorded, ['git pull']);
    });

    test('after an editing key, a suggestion the shell clears on Enter is not recorded', () {
      final s = _Session();
      s.prompt();
      s.type('gi');
      s.key('\t', 't ');
      s.out('\x1b[2mstatus\x1b[0m\x1b[6D');
      s.capture.userInput('\r');
      s.out('\x1b[K\r\n');
      expect(s.recorded, ['git']);
    });

    test('after an editing key, the line is given up if the shell never takes it', () async {
      final s = _Session();
      s.prompt();
      s.type('ls');
      s.key('\x1b[D', '\x1b[D');
      s.capture.userInput('\r');
      await _wait();
      s.out('\r\n');
      expect(s.recorded, isEmpty, reason: 'too late to trust');
    });

    test('with shell marks, an edited line is read when the output mark comes', () {
      final s = _Session(echoWait: const Duration(seconds: 1));
      s.out('$_a$_prompt$_b');
      s.type('git status');
      s.key('\x01', '\x1b[10D');
      s.typeSilently('sudo ');
      s.capture.userInput('\r');
      s.out('\x1b[5@sudo ');
      expect(s.recorded, isEmpty);
      s.out('\r\n${_c}On branch dev\r\n');
      expect(s.recorded, ['sudo git status']);
    });

    test('the line is given up if the screen never shows it', () async {
      final s = _Session();
      s.prompt();
      s.typeSilently('whoami');
      s.capture.userInput('\r');
      await _wait();
      s.out('whoami\r\n');
      expect(s.recorded, isEmpty, reason: 'too late to trust');
    });
  });
}
