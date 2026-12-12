import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/platform/platform_info.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/sftp/file_source.dart';
import 'package:handu_connection_manager/features/terminal/background_sessions.dart';
import 'package:handu_connection_manager/features/terminal/terminal_session.dart';

void main() {
  test('Ctrl on the key bar turns a typed character into its control character', () {
    expect(TerminalSession.controlCharacter('c'), '\x03');
    expect(TerminalSession.controlCharacter('D'), '\x04');
    expect(TerminalSession.controlCharacter('['), '\x1b');
    expect(TerminalSession.controlCharacter(' '), '\x00');
    expect(TerminalSession.controlCharacter('/'), '\x1f');
    expect(TerminalSession.controlCharacter('5'), isNull);
    expect(TerminalSession.controlCharacter('é'), isNull);
    expect(TerminalSession.controlCharacter('😀'), isNull);
  });

  test('the notification names what is connected', () {
    expect(BackgroundSessions.describe([], []), isNull);
    expect(BackgroundSessions.describe([], ['web']), 'Connecting to web');
    expect(BackgroundSessions.describe(['web', 'web'], []), 'Connected to web');
    expect(BackgroundSessions.describe(['web', 'db'], ['web']), 'Connected to web, db');
    expect(BackgroundSessions.describe(['a', 'b', 'c', 'd'], []), 'Connected to a, b and 2 more');
  });

  test('ssh-agent is offered only where one can exist', () {
    expect(AuthMethod.available(includeAgent: true), AuthMethod.values);
    expect(AuthMethod.available(includeAgent: false), isNot(contains(AuthMethod.agent)));
  });

  test('Android shows its own folder and no permissions', () {
    const source = LocalFileSource();
    expect(source.root, isNull);
    final dir = Directory.systemTemp.createTempSync('phone');
    PlatformInfo.debugIsAndroid = true;
    PlatformInfo.mobileFilesDirectory = dir.path;
    addTearDown(() {
      PlatformInfo.debugIsAndroid = null;
      PlatformInfo.mobileFilesDirectory = null;
      dir.deleteSync();
    });
    expect(source.root, dir.path);
    expect(source.hasPermissions, isFalse);
    expect(PlatformInfo.hasSshAgent, isFalse);
    expect(PlatformInfo.localUserName, isEmpty);
  });
}
