import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/domain/entities/snippet.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/backends/terminal_backend.dart';
import 'package:handu_link/features/terminal/autocomplete/completion_controller.dart';
import 'package:handu_link/features/terminal/autocomplete/completion_engine.dart';
import 'package:handu_link/features/terminal/history/command_history_repository.dart';
import 'package:handu_link/features/terminal/session_origin.dart';
import 'package:handu_link/features/terminal/terminal_session.dart';

import '../support/fake_terminal.dart';

final _now = DateTime(2026, 6, 1, 12);

HistoryEntry _h(String command, {int uses = 1, Duration ago = Duration.zero}) =>
    HistoryEntry(command: command, useCount: uses, firstUsedAt: _now.subtract(ago), lastUsedAt: _now.subtract(ago));

CommandSnippet _s(String name, String command, {int uses = 0}) =>
    CommandSnippet(id: name, name: name, command: command, createdAt: _now, updatedAt: _now, useCount: uses);

/// A shell that echoes what is typed, as a real one does at a prompt.
class _EchoBackend extends FakeBackend {
  _EchoBackend() : super(encrypted: true);

  @override
  void write(String data) {
    super.write(data);
    if (data == '\r') {
      super.print('\r\n');
    } else if (data == '\x7f') {
      super.print('\b \b');
    } else if (!data.startsWith('\x1b')) {
      super.print(data);
    }
  }
}

void main() {
  group('CompletionEngine', () {
    test('history first, by frecency, prefix matches only; then snippets', () {
      final out = CompletionEngine.suggest(
        input: 'git',
        history: [
          _h('git status', uses: 2, ago: const Duration(days: 20)),
          _h('git pull', uses: 2, ago: const Duration(minutes: 5)),
          _h('ls git'),
          _h('git'),
        ],
        snippets: [_s('Git log graph', 'git log --graph'), _s('Disk', 'df -h')],
        now: _now,
      );
      expect(out.map((c) => c.text), ['git pull', 'git status', 'git log --graph']);
      expect(out.map((c) => c.kind), [CompletionKind.history, CompletionKind.history, CompletionKind.snippet]);
    });

    test('snippets match loosely on name and command; multi-line ones are never offered', () {
      final out = CompletionEngine.suggest(
        input: 'dsk',
        history: const [],
        snippets: [_s('Disk usage', 'df -h'), _s('Deploy', 'a\nb'), _s('Other', 'uptime')],
        now: _now,
      );
      expect(out.map((c) => c.label), ['Disk usage']);
    });

    test('a command already in history is not repeated as a snippet, and the limit holds', () {
      final out = CompletionEngine.suggest(
        input: 'u',
        history: [for (var i = 0; i < 20; i++) _h('uptime $i')],
        snippets: [_s('Up', 'uptime 1')],
        now: _now,
      );
      expect(out, hasLength(CompletionEngine.defaultLimit));
      expect(out.where((c) => c.text == 'uptime 1'), hasLength(1));
    });

    test('suffixAfter: only for a continuation, never for a snippet with placeholders', () {
      expect(Completion.history(_h('git status')).suffixAfter('git s'), 'tatus');
      expect(Completion.history(_h('git status')).suffixAfter('ls'), isNull);
      expect(Completion.snippet(_s('x', 'echo {{name}}')).suffixAfter('echo'), isNull);
    });
  });

  group('CompletionController', () {
    late _EchoBackend backend;
    late TerminalSession session;
    late AutocompleteMode mode;
    late bool locked;
    late List<HistoryEntry> history;
    late CompletionController c;
    String? askedFor;

    setUp(() async {
      backend = _EchoBackend();
      mode = AutocompleteMode.onDemand;
      locked = false;
      history = [_h('git status', uses: 3), _h('git pull')];
      askedFor = null;
      session = TerminalSession.withBackend(
        id: 's',
        origin: const SshOrigin(SshTarget(profileId: 'web', label: 'web', host: 'web.lan', username: 'u')),
        newBackend: (_) => backend,
      );
      await session.start();
      backend.print(r'u@web:~$ ');
      await pumpEventQueue();
      c = CompletionController(
        session,
        CompletionSources(
          mode: () => mode,
          locked: () => locked,
          history: (id) async {
            askedFor = id;
            return history;
          },
          snippets: () async => [_s('Disk', 'df -h')],
          clock: () => _now,
        ),
      );
    });

    tearDown(() {
      c.dispose();
      session.dispose();
    });

    Future<void> type(String text) async {
      for (final ch in text.split('')) {
        session.terminal.textInput(ch);
        await pumpEventQueue();
      }
      // The list follows after the echo.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await pumpEventQueue();
    }

    String sent() => backend.sent.toString();

    test('on request it opens at the prompt with the server\'s history and snippets', () async {
      await type('git');
      expect(c.visible, isFalse, reason: 'onDemand does not follow typing');
      expect(await c.open(), isTrue);
      expect(askedFor, 'web');
      expect(c.items.map((i) => i.text), ['git status', 'git pull']);
      expect(c.active, isTrue);
    });

    test('accepting types the rest of the line and never Enter', () async {
      await type('git');
      await c.open();
      final before = sent();
      c.move(1);
      expect(await c.accept(), isTrue);
      await pumpEventQueue();
      expect(sent().substring(before.length), ' pull');
      expect(sent(), isNot(contains('\r')));
      expect(session.capture.currentInput, 'git pull');
    });

    test('a suggestion that does not continue the line replaces it with Backspace', () async {
      await type('xy');
      history = [_h('xyz')];
      await c.open();
      final before = sent();
      expect(await c.accept(chosen: Completion.snippet(_s('Disk', 'df -h'))), isTrue);
      expect(sent().substring(before.length), '\x7f\x7fdf -h');
    });

    test('nothing is sent until a suggestion is accepted', () async {
      mode = AutocompleteMode.whileTyping;
      await type('git');
      expect(c.visible, isTrue);
      expect(sent(), 'git');
      c.close();
      expect(sent(), 'git');
    });

    test('while typing: Right inserts the rest of the first suggestion', () async {
      mode = AutocompleteMode.whileTyping;
      await type('git s');
      expect(c.pendingSuffix, 'tatus');
      expect(c.acceptSuffix(), isTrue);
      expect(sent(), 'git status');
      expect(c.visible, isFalse);
    });

    test('a snippet with placeholders is filled in first; cancelling sends nothing', () async {
      final snippet = Completion.snippet(_s('Echo', 'echo {{word}}'));
      expect(await c.accept(chosen: snippet, fill: (_) async => null), isFalse);
      expect(sent(), isEmpty);
      expect(await c.accept(chosen: snippet, fill: (_) async => 'echo hi'), isTrue);
      expect(sent(), 'echo hi');
    });

    test('a suggestion with a line break or control characters never runs anything', () async {
      expect(await c.accept(chosen: Completion.snippet(_s('Two', 'a\nb')), fill: (_) async => 'a\nb'), isFalse);
      expect(sent(), isEmpty);
    });

    group('never shown', () {
      test('when off', () async {
        mode = AutocompleteMode.off;
        expect(await c.open(), isFalse);
        expect(c.blocked, 'Autocomplete is off');
      });

      test('while locked', () async {
        locked = true;
        expect(await c.open(), isFalse);
        expect(askedFor, isNull, reason: 'history is not even read');
      });

      test('in a full-screen program (vim)', () async {
        backend.print('\x1b[?1049h');
        await pumpEventQueue();
        expect(await c.open(), isFalse);
        expect(c.blocked, contains('full-screen'));
      });

      test('when the program uses the mouse', () async {
        backend.print('\x1b[?1000h');
        await pumpEventQueue();
        expect(await c.open(), isFalse);
      });

      test('at a password prompt', () async {
        backend.print('\r\n[sudo] password for u: ');
        await pumpEventQueue();
        expect(await c.open(), isFalse);
      });

      test('when not connected', () async {
        backend.end(const Exited(code: 0));
        await pumpEventQueue();
        expect(await c.open(), isFalse);
      });
    });

    test('Enter or Ctrl+C closes the list', () async {
      mode = AutocompleteMode.whileTyping;
      await type('git');
      expect(c.visible, isTrue);
      session.terminal.textInput('\r');
      await pumpEventQueue();
      expect(c.visible, isFalse);
    });
  });

  test('history is asked for nothing on a session that is not a saved connection', () async {
    final backend = _EchoBackend();
    final s = TerminalSession.withBackend(
      id: 'q',
      origin: const SshOrigin(SshTarget(label: 'quick', host: 'h', username: 'u')),
      newBackend: (_) => backend,
    );
    addTearDown(s.dispose);
    await s.start();
    backend.print(r'$ ');
    await pumpEventQueue();
    String? id = 'unset';
    final c = CompletionController(
      s,
      CompletionSources(
        mode: () => AutocompleteMode.onDemand,
        locked: () => false,
        history: (i) async {
          id = i;
          return const [];
        },
        snippets: () async => [_s('Disk', 'df -h')],
      ),
    );
    addTearDown(c.dispose);
    await c.open();
    expect(id, isNull);
    expect(c.items.single.text, 'df -h');
  });
}
