import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_connection_manager/app/app.dart';
import 'package:handu_connection_manager/app/bootstrap.dart';
import 'package:handu_connection_manager/app/configuration/app_identity.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/core/platform/app_window.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/terminal/terminal_session.dart';
import 'package:handu_connection_manager/features/terminal/workspace_controller.dart';
import 'package:window_manager/window_manager.dart';

import '../test/support/test_sshd.dart';

/// Runs the real native application: real startup code, window plugin,
/// database file and OS credential store. It opens a window, so it needs a
/// desktop session with an unlocked keyring:
///
///   flutter test integration_test -d linux
///
/// Data goes to a temporary folder, and every secret it stores is deleted.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('connect with a key from the OS credential store, restart, connect again', (tester) async {
    final data = await Directory.systemTemp.createTemp('sw-native-');
    addTearDown(() => data.delete(recursive: true));
    final sshd = await TestSshd.start();
    addTearDown(sshd.dispose);
    final testErrorHandler = FlutterError.onError;

    Future<void> until(bool Function() condition, String what) async {
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (!condition()) {
        if (DateTime.now().isAfter(deadline)) fail('Timed out waiting for $what');
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 200));
    }

    Future<ProviderContainer> launch() async {
      await bootstrap(dataDirectory: data);
      FlutterError.onError = testErrorHandler;
      await until(() => find.byType(HanduConnectionManagerApp).evaluate().isNotEmpty, 'the app');
      return ProviderScope.containerOf(tester.element(find.byType(HanduConnectionManagerApp)));
    }

    Future<void> quit(ProviderContainer container) async {
      final db = container.read(databaseProvider);
      container.read(workspaceProvider.notifier).closeAll();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
      await db.close();
    }

    /// Opens the saved connection from the list and runs a command in it.
    Future<void> connectAndRun(ProviderContainer container, {required bool expectHostKeyPrompt}) async {
      rootNavigatorKey.currentContext!.go('/connections');
      await until(() => find.text('Native test').evaluate().isNotEmpty, 'the saved connection');
      await tester.tap(find.text('Native test').first);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('Native test').first);
      if (expectHostKeyPrompt) {
        await until(() => find.text('Trust & connect').evaluate().isNotEmpty, 'the host key dialog');
        await tester.tap(find.text('Trust & connect'));
      }
      final workspace = container.read(workspaceProvider.notifier);
      await until(() => workspace.focusedSession?.status == TerminalStatus.connected, 'the session');
      expect(find.text('Trust & connect'), findsNothing);
      final session = workspace.focusedSession!;
      session.sendText('echo native\$((20+22))ok\n');
      await until(() => session.terminal.buffer.getText().contains('native42ok'), 'command output');
    }

    // First run.
    var container = await launch();
    final status = container.read(secretStoreStatusProvider);
    expect(status.isAvailable, isTrue, reason: 'OS credential store: ${status.detail}');
    expect(await windowManager.getTitle(), AppIdentity.name);

    var vault = container.read(credentialVaultProvider);
    final key = await vault.importKey(label: 'native test', privatePem: await sshd.createClientKey('native'));
    final password = await vault.savePassword(label: 'native test', password: 'pässword with "quotes"');
    final secrets = container.read(secretStoreProvider);
    addTearDown(() async {
      // Also clean up after a failure half way through.
      for (final ref in {key.privateKeyRef, password.secretRef}) {
        await secrets.delete(ref);
      }
    });
    final now = DateTime.now();
    await container
        .read(connectionRepositoryProvider)
        .upsert(
          ConnectionProfile(
            id: 'native',
            name: 'Native test',
            host: '127.0.0.1',
            port: sshd.port,
            username: sshd.user,
            authMethod: AuthMethod.publicKey,
            keyId: key.id,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await connectAndRun(container, expectHostKeyPrompt: true);

    await AppWindow.toggleFullScreen();
    await tester.pump(const Duration(seconds: 1));
    expect(await windowManager.isFullScreen(), isTrue);
    await AppWindow.toggleFullScreen();
    await tester.pump(const Duration(seconds: 1));
    expect(await windowManager.isFullScreen(), isFalse);
    await quit(container);

    // Second run: everything comes back from disk and the credential store.
    container = await launch();
    await connectAndRun(container, expectHostKeyPrompt: false);
    vault = container.read(credentialVaultProvider);
    expect(await vault.readPassword(password.id), 'pässword with "quotes"');

    await vault.deleteCredential(password.id);
    await vault.deleteKey(key.id);
    expect(await secrets.read(key.privateKeyRef), isNull);
    expect(await secrets.read(password.secretRef), isNull);
    expect(tester.takeException(), isNull);
    await quit(container);
  });
}
