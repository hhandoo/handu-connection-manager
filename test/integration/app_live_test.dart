@Tags(['integration'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_connection_manager/app/app.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/ssh/ui/dialog_ssh_interaction.dart';
import 'package:handu_connection_manager/features/terminal/terminal_session.dart';
import 'package:handu_connection_manager/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_connection_manager/features/terminal/workspace_controller.dart';
import 'package:handu_connection_manager/features/terminal/workspace_model.dart';
import 'package:xterm2/xterm.dart' show TerminalView;

import '../support/fonts.dart';
import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Drives the whole application (widgets, dialogs, terminal, SFTP) against
/// a real sshd in real time. Set SHOTS_DIR to save screenshots.
void main() {
  if (!TestSshd.available) {
    test('live app test', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }
  LiveTestWidgetsFlutterBinding();
  final shotsDir = Platform.environment['SHOTS_DIR'];

  testWidgets(
    'connect, type, split, search, browse files, disconnect',
    (tester) async {
      await loadAppFonts();
      final mono = File('/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf');
      if (mono.existsSync()) {
        for (final family in ['monospace', 'DejaVu Sans Mono']) {
          final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(mono.readAsBytesSync())));
          await loader.load();
        }
      }
      await tester.binding.setSurfaceSize(const Size(1360, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final sshd = await TestSshd.start();
      addTearDown(sshd.dispose);
      final env = TestEnv();
      final key = await env.vault.importKey(label: 'live', privatePem: await sshd.createClientKey('live'));
      final now = DateTime.now();
      final profile = ConnectionProfile(
        id: 'live',
        name: 'Live server',
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: key.id,
        createdAt: now,
        updatedAt: now,
      );
      await env.connections.upsert(profile);

      final boundary = GlobalKey();
      Future<void> shot(String name) async {
        if (shotsDir == null) return;
        final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await render.toImage();
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(p.join(shotsDir, '$name.png')).writeAsBytesSync(png!.buffer.asUint8List());
      }

      Future<void> until(bool Function() condition, String what) async {
        final deadline = DateTime.now().add(const Duration(seconds: 15));
        while (!condition()) {
          if (DateTime.now().isAfter(deadline)) fail('Timed out waiting for $what');
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(env.db),
              secretStoreProvider.overrideWithValue(env.secrets),
              sshInteractionProvider.overrideWithValue(DialogSshInteraction(rootNavigatorKey)),
            ],
            child: const HanduConnectionManagerApp(initialLocation: '/connections'),
          ),
        ),
      );
      final container = ProviderScope.containerOf(tester.element(find.byType(HanduConnectionManagerApp)));
      final workspace = container.read(workspaceProvider.notifier);
      await until(() => find.text('Live server').evaluate().isNotEmpty, 'the connection list');

      // Double-click connects; the first connection asks about the host key.
      await tester.tap(find.text('Live server').first);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('Live server').first);
      await until(() => find.text('Trust & connect').evaluate().isNotEmpty, 'the host key dialog');
      await tester.pump(const Duration(milliseconds: 300));
      await shot('1-hostkey');
      await tester.tap(find.text('Trust & connect'));
      await until(() => workspace.focusedSession?.status == TerminalStatus.connected, 'the session');
      final session = workspace.focusedSession!;
      expect(GoRouter.of(rootNavigatorKey.currentContext!).state.uri.path, '/terminal');

      String screen(TerminalSession s) => s.terminal.buffer.getText();
      // `$`, or `#` when the tests run as root.
      await until(() => screen(session).contains(r'$') || screen(session).contains('#'), 'a prompt');
      await until(() => session.terminal.viewWidth > 100, 'terminal resize');

      // Keyboard input goes through the real text input path.
      await tester.tap(find.byType(TerminalView).first);
      await tester.pump(const Duration(milliseconds: 100));
      session.sendText(
        'PS1="demo\\\$ "; clear; stty size; printf "\\033[32mgreen\\033[0m café\\n"; echo need\$((1+1))le\n',
      );
      await until(() => screen(session).contains('need2le'), 'command output');
      expect(
        screen(session),
        contains('${session.terminal.viewHeight} ${session.terminal.viewWidth}'),
        reason: 'remote PTY has the size of the view',
      );
      expect(screen(session), contains('café'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await shot('2-terminal');

      // Split shares the connection; both panes are live.
      workspace.splitFocused(SplitAxis.horizontal);
      await until(
        () => workspace.focusedSession != session && workspace.focusedSession?.status == TerminalStatus.connected,
        'the split session',
      );
      final second = workspace.focusedSession!;
      expect(second.connection, same(session.connection));
      expect(find.byType(TerminalPane), findsNWidgets(2));
      second.sendText('echo second\$((2+2))pane\n');
      await until(() => screen(second).contains('second4pane'), 'output in the second pane');
      await until(() => second.terminal.viewWidth < 110, 'narrower panes');

      // Find in terminal.
      workspace.focus(session.id);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await until(
        () => find.descendant(of: find.byType(TerminalPane), matching: find.byType(TextField)).evaluate().isNotEmpty,
        'the find bar',
      );
      await tester.enterText(
        find.descendant(of: find.byType(TerminalPane), matching: find.byType(TextField)).first,
        'need2le',
      );
      await tester.pump(const Duration(milliseconds: 500));
      await shot('3-split-find');

      // Closing the first pane must not disturb the second.
      final connection = session.connection!;
      workspace.closeSession(session.id);
      await tester.pump(const Duration(milliseconds: 500));
      expect(connection.isConnected, isTrue);
      second.sendText('echo still\$((3+3))alive\n');
      await until(() => screen(second).contains('still6alive'), 'the second pane after closing the first');

      // SFTP reuses the live connection.
      File(p.join(sshd.dir.path, 'visible-file.txt')).writeAsStringSync('x');
      rootNavigatorKey.currentContext!.go('/sftp?profile=live');
      await until(() => connection.users >= 2, 'SFTP to share the connection');
      await tester.pump(const Duration(seconds: 1));
      await shot('4-sftp');

      // Server exit is shown in the pane.
      rootNavigatorKey.currentContext!.go('/terminal');
      await tester.pump(const Duration(milliseconds: 200));
      second.sendText('exit 3\n');
      await until(() => second.status == TerminalStatus.exited, 'exit');
      expect(second.statusMessage, contains('3'));
      await shot('5-exited');

      workspace.closeAll();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 300));
      await until(() => !connection.isConnected, 'the connection to close with its last user');
      await env.dispose();
    },
    timeout: const Timeout(Duration(minutes: 2)),
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
}
