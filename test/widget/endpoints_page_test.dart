import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/core/utilities/cancellation.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/domain/protocols/check_result.dart';
import 'package:handu_connection_manager/features/protocols/connection_check.dart';
import 'package:handu_connection_manager/features/protocols/http_check.dart';
import 'package:handu_connection_manager/features/protocols/protocol_providers.dart';
import 'package:handu_connection_manager/features/protocols/ssh_check.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';
import 'package:handu_connection_manager/shared/dialogs/app_dialogs.dart';
import 'package:handu_connection_manager/shared/widgets/responsive.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

final _fingerprint = 'c0ffee'.padRight(64, '0');

/// A server with a self-signed certificate: refused until it is pinned.
class _SelfSignedServer extends HttpCheck {
  final calls = <(Uri, String?)>[];

  @override
  Future<CheckResult> run(Uri uri, {String? pinned, CancellationToken? cancel}) async {
    calls.add((uri, pinned));
    final now = DateTime.now();
    final accepted = pinned == _fingerprint;
    final certificate = CertificateInfo(
      subject: '/CN=nas.example.com',
      issuer: '/CN=nas.example.com',
      notBefore: now.subtract(const Duration(days: 10)),
      notAfter: now.add(const Duration(days: 300)),
      sha256: _fingerprint,
      trust: accepted ? CertificateTrust.pinned : CertificateTrust.untrusted,
    );
    return accepted
        ? CheckResult(
            at: now,
            target: uri.toString(),
            outcome: CheckOutcome.ok,
            summary: '200 OK',
            statusCode: 200,
            latency: const Duration(milliseconds: 23),
            server: 'nginx',
            certificate: certificate,
          )
        : CheckResult(
            at: now,
            target: uri.toString(),
            outcome: CheckOutcome.failed,
            summary: 'Certificate not trusted',
            certificate: certificate,
            failure: AppException(FailureKind.certificate, 'The server\'s certificate is not trusted.'),
          );
  }
}

class _FakeSsh extends SshCheck {
  _FakeSsh({required this.onRun});
  final void Function(String host, int port) onRun;

  @override
  Future<CheckResult> run(String host, int port, {CancellationToken? cancel, List<String> notes = const []}) async {
    onRun(host, port);
    return CheckResult(
      at: DateTime.now(),
      target: '$host:$port',
      outcome: CheckOutcome.ok,
      summary: 'SSH-2.0-OpenSSH_9.9',
      banner: 'SSH-2.0-OpenSSH_9.9',
      latency: const Duration(milliseconds: 4),
      notes: notes,
    );
  }
}

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Finder inDialog(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);

  testApp('an endpoint is added, checked, its certificate trusted, and deleted', (tester) async {
    final server = _SelfSignedServer();
    final env = await pumpApp(tester, location: '/endpoints', overrides: [httpCheckProvider.overrideWithValue(server)]);
    expect(find.text('No endpoints yet'), findsOneWidget);
    expect(server.calls, isEmpty, reason: 'nothing is checked unless asked');

    await tester.tap(find.text('Add endpoint'));
    await settle(tester);
    final fields = inDialog(find.byType(TextField));
    await tester.enterText(fields.at(0), 'https://admin:hunter2@nas.example.com');
    await tester.tap(inDialog(find.text('Add')));
    await settle(tester);
    expect(find.textContaining('Remove the user name and password'), findsOneWidget);
    expect(await tester.runAsync(env.endpoints.getAll), isEmpty);

    await tester.enterText(fields.at(0), 'http://nas.example.com');
    await settle(tester);
    expect(find.textContaining('HTTP is not encrypted'), findsOneWidget);

    await tester.enterText(fields.at(0), 'nas.example.com:5001/');
    await tester.enterText(fields.at(1), 'NAS');
    await settle(tester);
    expect(find.textContaining('HTTP is not encrypted'), findsNothing);
    await tester.tap(inDialog(find.text('Add')));
    await settle(tester);
    expect(find.byType(AppDialog), findsNothing);
    expect(find.text('NAS'), findsOneWidget);
    expect(find.text('https://nas.example.com:5001/'), findsOneWidget);
    expect(find.text('Not checked yet'), findsOneWidget);
    final saved = (await tester.runAsync(env.endpoints.getAll))!.single;

    // The first check refuses the self-signed certificate.
    await tester.tap(find.bySemanticsLabel('Check "NAS"'));
    await settle(tester);
    expect(server.calls.single, (Uri.parse('https://nas.example.com:5001/'), null));
    expect(find.textContaining('Certificate not trusted'), findsOneWidget);
    expect(find.text('Its certificate is not trusted by this device.'), findsOneWidget);

    // Reviewing shows the fingerprint before anything is trusted.
    await tester.tap(find.text('Review…'));
    await settle(tester);
    expect(find.text('Trust the certificate of "NAS"?'), findsOneWidget);
    expect(find.text(CertificateInfo.formatFingerprint(_fingerprint)), findsOneWidget);
    expect(find.textContaining('self-signed'), findsOneWidget);
    expectNoOverflow(tester);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect((await tester.runAsync(() => env.endpoints.getById(saved.id)))!.http.pinnedCertificate, isNull);

    await tester.tap(find.text('Review…'));
    await settle(tester);
    await tester.tap(find.text('Trust this certificate'));
    await settle(tester);
    expect((await tester.runAsync(() => env.endpoints.getById(saved.id)))!.http.pinnedCertificate, _fingerprint);
    expect(server.calls.last.$2, _fingerprint, reason: 'trusting checks again with the pin');
    expect(find.textContaining('200 OK'), findsWidgets);
    expect(find.text('Trusted certificate'), findsOneWidget);

    await tester.tap(find.text('Details'));
    await settle(tester);
    expect(inDialog(find.text('Trusted by you')), findsOneWidget);
    expect(inDialog(find.text('nginx')), findsOneWidget);
    expect(inDialog(find.text('23 ms')), findsOneWidget);
    await tester.tap(inDialog(find.text('Close')));
    await settle(tester);

    final events = (await tester.runAsync(() => env.activity.query(const ActivityFilter())))!;
    expect(events.map((e) => e.action), containsAll(['endpoint_added', 'endpoint_check', 'certificate_trusted']));

    // Delete asks first.
    await tester.tap(find.byType(MenuIconButton).last);
    await settle(tester);
    await tester.tap(find.text('Delete').last);
    await settle(tester);
    expect(find.text('Delete "NAS"?'), findsOneWidget);
    expect(find.textContaining('the certificate you trusted for it'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await settle(tester);
    expect(await tester.runAsync(env.endpoints.getAll), isEmpty);
    expect(find.text('No endpoints yet'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('a saved connection is checked for reachability from its menu', (tester) async {
    final checked = <(String, int)>[];
    final env = await pumpApp(
      tester,
      data: true,
      size: const Size(400, 820),
      location: '/connections',
      overrides: [
        connectionCheckerProvider.overrideWith(
          (ref) => ConnectionChecker(
            resolveTarget: (p) async => SshTarget(label: p.name, host: p.host, port: p.port, username: p.username),
            activity: ref.watch(activityRecorderProvider),
            sshCheck: (_) => _FakeSsh(onRun: (host, port) => checked.add((host, port))),
          ),
        ),
      ],
    );
    final profile = (await tester.runAsync(env.connections.getAll))!
        .firstWhere((c) => c.jumpHostId == null && c.proxyJump.isEmpty);
    rootNavigatorKey.currentContext!.go('/connections?id=${profile.id}');
    await settle(tester);
    await tester.tap(find.byType(MenuIconButton).last);
    await settle(tester);
    await tester.tap(find.text('Check reachability'));
    await settle(tester);
    expect(find.text('Is "${profile.name}" reachable?'), findsOneWidget);
    expect(checked, [(profile.host, profile.port)]);
    expect(inDialog(find.text('SSH-2.0-OpenSSH_9.9')), findsOneWidget);
    expect(inDialog(find.text('4 ms')), findsOneWidget);
    expectNoOverflow(tester);

    await tester.tap(inDialog(find.text('Check again')));
    await settle(tester);
    expect(checked, hasLength(2));
    await tester.tap(inDialog(find.text('Close')));
    await settle(tester);

    final events = (await tester.runAsync(() => env.activity.query(ActivityFilter(connectionId: profile.id))))!;
    expect(events.where((e) => e.action == 'reachability_check'), hasLength(2));
    await finish(tester, env);
  });
}
