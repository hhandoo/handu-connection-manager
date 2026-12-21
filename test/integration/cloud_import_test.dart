@TestOn('!windows')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/platform/capabilities.dart';
import 'package:handu_link/core/platform/external_tool.dart';
import 'package:handu_link/core/platform/local_process.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/cloud/cloud_import_plan.dart';
import 'package:handu_link/features/cloud/cloud_import_service.dart';
import 'package:handu_link/features/cloud/cloud_models.dart';

import '../support/fake_cli.dart';
import '../support/test_env.dart';

void main() {
  late FakeCli cli;
  late TestEnv env;

  CloudImportService service({Map<String, String> overrides = const {}}) => CloudImportService(
    runner: LocalProcessRunner(),
    locator: ExternalToolLocator(
      os: HostOs.linux,
      environment: {'PATH': '${cli.dir.path}:/usr/bin:/bin', 'HOME': '/nonexistent'},
      overrides: overrides,
      // Only the fake tools: a CI runner may have the real ones installed.
      fileExists: (path) => fakeOnly(cli.dir.path, path),
    ),
    connections: env.connections,
    groups: env.groups,
    activity: env.recorder,
  );

  setUp(() async {
    cli = await FakeCli.create();
    env = TestEnv();
  });
  tearDown(() async {
    await cli.dispose();
    await env.dispose();
  });

  test('AWS: identity, listing and import, with read-only commands only', () async {
    await cli.install(
      'aws',
      responses: {
        'sts get-caller-identity': FakeCliResponse(fixture: FakeCli.fixture('aws_sts_get_caller_identity.json')),
        'ec2 describe-instances': FakeCliResponse(fixture: FakeCli.fixture('aws_ec2_describe_instances.json')),
      },
    );
    final s = service();
    final account = await s.account(CloudProvider.aws, scope: 'dev', region: 'eu-west-1');
    expect(account.identity, 'arn:aws:iam::123456789012:user/example');
    final listing = await s.list(CloudProvider.aws, scope: 'dev', region: 'eu-west-1');
    expect(listing.servers.map((s) => s.name), ['web-1', 'worker-1']);
    expect(cli.calls('aws'), [
      ['sts', 'get-caller-identity', '--output', 'json', '--profile', 'dev', '--region', 'eu-west-1'],
      ['ec2', 'describe-instances', '--output', 'json', '--profile', 'dev', '--region', 'eu-west-1'],
    ]);
    // Prompts, pagers and usage reporting are off.
    final environment = cli.lastEnvironment('aws');
    expect(environment['AWS_PAGER'], '');
    expect(environment['DO_NOT_TRACK'], '1');

    final rows = CloudImportPlanner.plan(
      CloudProvider.aws,
      listing.servers,
      await env.connections.getAll(),
      addressChoice: AddressChoice.publicIp,
      source: CloudMetadata.sourceOf(CloudProvider.aws, 'dev', 'eu-west-1'),
    );
    final result = await s.apply(
      CloudProvider.aws,
      rows,
      const CloudImportOptions(groupName: 'AWS dev', login: CloudLogin.agent),
      scope: 'dev',
      region: 'eu-west-1',
    );
    expect((result.created, result.updated), (2, 0));
    final saved = await env.connections.getAll();
    final web = saved.firstWhere((c) => c.name == 'web-1');
    expect((web.host, web.username, web.authMethod), ('203.0.113.10', 'ec2-user', AuthMethod.agent));
    expect(web.metadata, {
      CloudMetadata.provider: 'aws',
      CloudMetadata.id: 'i-0a1b2c3d4e5f60001',
      CloudMetadata.region: 'eu-west-1a',
      CloudMetadata.source: 'dev@eu-west-1',
    });
    expect(saved.firstWhere((c) => c.name == 'worker-1').host, '10.0.2.20');
    final group = (await env.groups.getAll()).single;
    expect(group.name, 'AWS dev');
    expect(saved.every((c) => c.groupId == group.id), isTrue);
    // No account id or ARN is kept, nor any credential.
    final dump = (await env.db.customSelect('SELECT * FROM connections').get()).map((r) => '${r.data}').join();
    expect(dump, isNot(contains('123456789012')));
    expect(await env.credentials.getAll(), isEmpty);
    expect(env.secrets.debugValues, isEmpty);
    final events = await env.activity.query(const ActivityFilter());
    expect(events.single.summary, 'Imported 2 servers from AWS');
    expect('${events.single.details}', isNot(contains('123456789012')));

    // A second listing finds them imported, and a changed address is
    // updated only when asked.
    final again = CloudImportPlanner.plan(
      CloudProvider.aws,
      [
        for (final s in listing.servers)
          s.name == 'web-1'
              ? CloudServer(provider: CloudProvider.aws, id: s.id, name: s.name, publicIp: '203.0.113.99')
              : s,
      ],
      await env.connections.getAll(),
      addressChoice: AddressChoice.publicIp,
      source: CloudMetadata.sourceOf(CloudProvider.aws, 'dev', 'eu-west-1'),
    );
    expect(again.map((r) => r.status), [CloudRowStatus.addressChanged, CloudRowStatus.alreadyImported]);
    final second = await s.apply(
      CloudProvider.aws,
      again.where((r) => r.status == CloudRowStatus.addressChanged).toList(),
      const CloudImportOptions(groupName: 'AWS dev'),
      scope: 'dev',
      region: 'eu-west-1',
    );
    expect((second.created, second.updated), (0, 1));
    expect((await env.connections.getById(web.id))!.host, '203.0.113.99');
    expect(await env.groups.getAll(), hasLength(1));
  });

  test('a hostile listing imports only servers with a clean address', () async {
    await cli.install(
      'aws',
      responses: {
        'ec2 describe-instances': FakeCliResponse(fixture: FakeCli.fixture('aws_ec2_describe_instances_hostile.json')),
      },
    );
    final s = service();
    final listing = await s.list(CloudProvider.aws);
    final rows = CloudImportPlanner.plan(
      CloudProvider.aws,
      listing.servers,
      const [],
      addressChoice: AddressChoice.publicIp,
      source: '@',
    );
    await s.apply(
      CloudProvider.aws,
      rows,
      const CloudImportOptions(groupName: ''),
      scope: '',
      region: '',
    );
    final saved = await env.connections.getAll();
    expect(saved.map((c) => c.host), ['10.0.0.4']);
    expect(saved.single.groupId, isNull);
  });

  test('DigitalOcean and Azure listings import with their users', () async {
    await cli.install(
      'doctl',
      responses: {'compute droplet list': FakeCliResponse(fixture: FakeCli.fixture('doctl_compute_droplet_list.json'))},
    );
    await cli.install(
      'az',
      responses: {'vm list': FakeCliResponse(fixture: FakeCli.fixture('az_vm_list_details.json'))},
    );
    final s = service();
    for (final provider in [CloudProvider.digitalOcean, CloudProvider.azure]) {
      final listing = await s.list(provider, scope: provider == CloudProvider.azure ? 'Example' : '');
      final rows = CloudImportPlanner.plan(
        provider,
        listing.servers,
        await env.connections.getAll(),
        addressChoice: AddressChoice.privateIp,
        source: '@',
      );
      await s.apply(
        provider,
        rows,
        CloudImportOptions(groupName: provider.label),
        scope: '',
        region: '',
      );
    }
    final saved = {for (final c in await env.connections.getAll()) c.name: c};
    expect(saved['db-1']!.host, '10.110.0.3');
    expect(saved['db-1']!.username, 'root');
    expect(saved['app-1']!.username, 'azureuser');
    expect(saved['dev-1']!.username, 'dev');
    expect(cli.calls('az').single, ['vm', 'list', '--show-details', '--output', 'json', '--subscription', 'Example']);
    expect(cli.lastEnvironment('az')['AZURE_CORE_COLLECT_TELEMETRY'], 'false');
  });

  test('an Azure import never saves the subscription id', () async {
    const subscription = '00000000-0000-4000-8000-000000000001';
    await cli.install(
      'az',
      responses: {'vm list': FakeCliResponse(fixture: FakeCli.fixture('az_vm_list_details.json'))},
    );
    final s = service();
    final listing = await s.list(CloudProvider.azure, scope: subscription);
    final source = CloudMetadata.sourceOf(CloudProvider.azure, subscription, '');
    final rows = CloudImportPlanner.plan(
      CloudProvider.azure,
      listing.servers,
      const [],
      addressChoice: AddressChoice.privateIp,
      source: source,
    );
    await s.apply(
      CloudProvider.azure,
      rows,
      const CloudImportOptions(groupName: 'Azure'),
      scope: subscription,
      region: '',
    );
    final saved = await env.connections.getAll();
    expect(saved, hasLength(2));
    for (final c in saved) {
      final stored = [c.name, c.host, c.description, ...c.metadata.keys, ...c.metadata.values].join(' ');
      expect(stored.toLowerCase(), isNot(contains(subscription)));
      expect(stored, isNot(contains('/subscriptions/')));
    }
    final app = saved.firstWhere((c) => c.name == 'app-1');
    expect(app.description, contains('rg-prod/app-1'));
    expect(app.metadata[CloudMetadata.source], startsWith('sub-'));
    // The same listing matches what it imported.
    final again = CloudImportPlanner.plan(
      CloudProvider.azure,
      listing.servers,
      saved,
      addressChoice: AddressChoice.privateIp,
      source: source,
    );
    expect(again.map((r) => r.status).toSet(), {CloudRowStatus.alreadyImported});
  });

  test('a signed-out tool reports its error and the sign-in command, which is never run', () async {
    await cli.install(
      'aws',
      responses: {
        'sts get-caller-identity': const FakeCliResponse(
          stderr: '\u001b[31mError when retrieving token from sso: Token has expired and refresh failed\n',
          exitCode: 255,
        ),
      },
    );
    final error = await service()
        .account(CloudProvider.aws, scope: 'prod')
        .then<AppException?>((_) => null, onError: (Object e) => e as AppException);
    expect(error!.message, contains('Token has expired'));
    expect(error.message, isNot(contains('\u001b')));
    expect(error.hint, contains('aws sso login --profile prod'));
    expect(cli.calls('aws'), hasLength(1));
  });

  test('a profile that looks like an option never reaches the tool', () async {
    await cli.install('aws');
    await expectLater(
      service().list(CloudProvider.aws, scope: '--endpoint-url=http://evil'),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
    );
    expect(cli.calls('aws'), isEmpty);
  });

  test('a missing tool and a bad saved path are reported', () async {
    await expectLater(
      service().list(CloudProvider.digitalOcean),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notFound)),
    );
    await expectLater(
      service(overrides: {'az': '/no/such/az'}).account(CloudProvider.azure),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('does not exist'))),
    );
  });

  test('output that is not JSON is refused', () async {
    await cli.install('doctl', fallback: const FakeCliResponse(stdout: 'Error: not json'));
    await expectLater(service().list(CloudProvider.digitalOcean), throwsA(isA<AppException>()));
  });
}
