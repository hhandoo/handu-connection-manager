import 'dart:io';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_link/app/app.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/connections/ui/profile_fields.dart';
import 'package:handu_link/features/sftp/ui/file_pane.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/shared/shell/app_shell.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

/// Keyboard access, contrast and large text in the shell, the file browser
/// and the group list.
void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  /// Gives keyboard focus to the control [f] (a row or a chip).
  Future<void> focusOn(WidgetTester tester, Finder f) async {
    Focus.of(tester.element(find.descendant(of: f, matching: find.byType(GestureDetector)).first)).requestFocus();
    await tester.pump();
  }

  Future<void> shiftF10(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await settle(tester);
  }

  group('contrast', () {
    for (final brightness in Brightness.values) {
      test('muted text on a selected file row reaches 4.5:1 for every accent (${brightness.name})', () {
        for (final accent in AccentColor.values) {
          final cs = AppTheme.build(AppSettings(accent: accent), brightness).colorScheme;
          for (final (name, under) in [('card', cs.card), ('page', cs.background)]) {
            final row = Color.alphaBlend(cs.primary.withValues(alpha: fileRowSelectedTint), under);
            final ratio = AppTheme.contrast(cs.mutedForeground, row);
            expect(ratio, greaterThanOrEqualTo(4.5), reason: '${accent.name} on $name: ${ratio.toStringAsFixed(2)}');
          }
        }
      });

      test('the outline star for "Add to favorites" reaches 3:1 (${brightness.name})', () {
        for (final accent in AccentColor.values) {
          final cs = AppTheme.build(AppSettings(accent: accent), brightness).colorScheme;
          for (final (name, under) in [
            ('card', cs.card),
            ('page', cs.background),
            ('muted', cs.muted),
            ('accent', cs.accent),
          ]) {
            final ratio = AppTheme.contrast(cs.mutedForeground, under);
            expect(ratio, greaterThanOrEqualTo(3), reason: '${accent.name} on $name: ${ratio.toStringAsFixed(2)}');
          }
        }
      });
    }
  });

  testApp('the favorite star is an outline when off and filled when on, both at full strength', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/sftp/servers',
      before: (env) async {
        for (final (id, fav) in [('a', false), ('b', true)]) {
          await env.sftpProfiles.upsert(
            SftpProfile(
              id: id,
              name: 'Server $id',
              host: '$id.example.com',
              username: 'u',
              favorite: fav,
              createdAt: at,
              updatedAt: at,
            ),
          );
        }
      },
    );
    final cs = Theme.of(tester.element(find.text('Server a'))).colorScheme;
    final off = tester.widget<IconAction>(
      find.byWidgetPredicate((w) => w is IconAction && w.tooltip == 'Add to favorites'),
    );
    final on = tester.widget<IconAction>(
      find.byWidgetPredicate((w) => w is IconAction && w.tooltip == 'Remove from favorites'),
    );
    expect(off.icon, LucideIcons.star);
    expect(off.color, cs.mutedForeground);
    expect(on.icon, RadixIcons.starFilled);
    expect(on.icon, isNot(off.icon));
    await finish(tester, env);
  });

  testApp('a terminal tab\'s menu opens with Shift+F10 and the Menu key', (tester) async {
    final env = await pumpApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    final workspace = container.read(workspaceProvider.notifier);
    workspace.openTarget(const SshTarget(label: 'alpha', host: 'alpha.invalid', username: 'u'));
    await settle(tester);
    final chip = find.ancestor(of: find.text('alpha').first, matching: find.byType(FocusableActionDetector)).first;

    await focusOn(tester, chip);
    await shiftF10(tester);
    expect(find.text('Rename tab'), findsOneWidget);
    expect(find.text('Close other tabs'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Rename tab'), findsNothing);

    await focusOn(tester, chip);
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await settle(tester);
    expect(find.text('Rename tab'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);

    workspace.closeAll();
    await settle(tester);
    await finish(tester, env);
  });

  testApp('a group\'s menu opens from the keyboard with Shift+F10 and the Menu key', (tester) async {
    final env = await pumpApp(tester, data: true, location: '/connections/groups');
    final row = find.ancestor(of: find.text('Production').first, matching: find.byType(PressableRow)).first;

    await focusOn(tester, row);
    await shiftF10(tester);
    expect(find.text('Group settings…'), findsOneWidget);
    expect(find.text('Delete group…'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Group settings…'), findsNothing);

    await focusOn(tester, row);
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await settle(tester);
    expect(find.text('Rename…'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('rows grow with text at 200% instead of clipping it', (tester) async {
    final env = await pumpApp(
      tester,
      data: true,
      location: '/connections/groups',
      before: (env) => env.sftpProfiles.upsert(
        SftpProfile(id: 's', name: 'Backups', host: 'nas.example.com', username: 'u', createdAt: at, updatedAt: at),
      ),
    );
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await settle(tester);
    double rowHeight(Finder text, Type row) =>
        tester.getSize(find.ancestor(of: text, matching: find.byType(row)).first).height;
    double textHeight(Finder text) => tester.getSize(text).height;

    // A sidebar tile and a group row hold a 14 px label: about 36 px at 2x.
    final sidebarLabel = find.descendant(of: find.byType(Sidebar), matching: find.text('Overview'));
    expect(sidebarLabel, findsOneWidget);
    final tile = tester.getSize(find.ancestor(of: sidebarLabel, matching: find.byType(Container)).first).height;
    expect(tile, greaterThan(30), reason: 'the 30 px tile grows');
    expect(tile, greaterThanOrEqualTo(textHeight(sidebarLabel)));
    final group = find.descendant(of: find.byType(PressableRow), matching: find.text('Production')).first;
    expect(rowHeight(group, PressableRow), greaterThan(30));
    expect(rowHeight(group, PressableRow), greaterThanOrEqualTo(textHeight(group)));

    // The command palette launcher.
    final launcher = find.text('Search or run a command…');
    final box = tester.getSize(find.ancestor(of: launcher, matching: find.byType(Container)).first).height;
    expect(box, greaterThan(28), reason: 'the 28 px launcher grows');
    expect(box, greaterThanOrEqualTo(textHeight(launcher)));

    // An SFTP connection row holds its name and address.
    rootNavigatorKey.currentContext!.go('/sftp/servers');
    await settle(tester);
    final name = tester.getRect(find.text('Backups'));
    final address = tester.getRect(find.textContaining('nas.example.com').first);
    final row = tester.getRect(
      find.ancestor(
        of: find.text('Backups'),
        matching: find.byWidgetPredicate((w) => w is Container && w.constraints?.minHeight == 48),
      ),
    );
    expect(row.height, greaterThan(48));
    expect(row.top, lessThanOrEqualTo(name.top));
    expect(row.bottom, greaterThanOrEqualTo(address.bottom));
    await finish(tester, env);
  });

  testWidgets('a long checkbox label wraps at 200% instead of running past the edge', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const label = 'Keep this connection alive with a long checkbox label that cannot fit one line';
    await tester.pumpWidget(
      ShadcnApp(
        theme: AppTheme.build(const AppSettings(), Brightness.light),
        home: Center(
          child: SizedBox(
            width: 240,
            child: ProfileCheckbox(label: label, value: false, onChanged: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final text = tester.getRect(find.text(label));
    expect(text.right, lessThanOrEqualTo(tester.getRect(find.byType(SizedBox).first).right + 0.5));
    expect(text.height, greaterThan(40), reason: 'the label wraps onto more lines');
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  group('phone', () {
    late Directory phoneFiles;
    setUp(() {
      phoneFiles = Directory.systemTemp.createTempSync('phone_files');
      PlatformInfo.debugIsAndroid = true;
      PlatformInfo.mobileFilesDirectory = phoneFiles.path;
    });
    tearDown(() {
      PlatformInfo.debugIsAndroid = null;
      PlatformInfo.mobileFilesDirectory = null;
      phoneFiles.deleteSync(recursive: true);
    });

    testWidgets('the bottom navigation is reached and used with a hardware keyboard', (tester) async {
      final env = await pumpApp(tester, size: const Size(390, 844));
      final nav = find.byType(PhoneNavBar);
      expect(nav, findsOneWidget);
      final connections = find.descendant(
        of: nav,
        matching: find.byWidgetPredicate((w) => w is PressableRow && w.label == 'Connections'),
      );
      expect(connections, findsOneWidget);
      await focusOn(tester, connections);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(GoRouter.of(rootNavigatorKey.currentContext!).state.uri.path, startsWith('/connections'));

      final files = find.descendant(
        of: nav,
        matching: find.byWidgetPredicate((w) => w is PressableRow && w.label == 'Files'),
      );
      await focusOn(tester, files);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(tester);
      expect(GoRouter.of(rootNavigatorKey.currentContext!).state.uri.path, startsWith('/sftp'));
      await finish(tester, env);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('the Local / Server switch is reached and used with a hardware keyboard', (tester) async {
      final env = await pumpApp(tester, size: const Size(390, 844), location: '/sftp');
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      Finder side(String label) => find.byWidgetPredicate((w) => w is PressableRow && w.label == label);
      expect(side('Server'), findsOneWidget);
      expect(tester.widget<PressableRow>(side('This phone')).selected, isFalse);
      await focusOn(tester, side('This phone'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(tester.widget<PressableRow>(side('This phone')).selected, isTrue);
      expect(tester.widget<PressableRow>(side('Server')).selected, isFalse);
      await focusOn(tester, side('Server'));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(tester);
      expect(tester.widget<PressableRow>(side('Server')).selected, isTrue);
      await finish(tester, env);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });
}
