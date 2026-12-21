import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/security/validators.dart';

void main() {
  test('cloud profile names', () {
    for (final ok in ['default', 'prod-eu', 'my.profile', 'user@example.com', 'a+b', '0']) {
      expect(Validators.cloudProfileName(ok), isNull, reason: ok);
    }
    for (final bad in ['', '-p', '--debug', 'a b', 'a\nb', r'$(id)', 'a;b', 'x' * 129]) {
      expect(Validators.cloudProfileName(bad), isNotNull, reason: bad);
    }
  });

  test('AWS regions', () {
    for (final ok in ['eu-west-1', 'us-east-2', 'ap-southeast-4', 'us-gov-west-1', 'cn-north-1', 'il-central-1']) {
      expect(Validators.awsRegion(ok), isNull, reason: ok);
    }
    for (final bad in ['', 'eu-west', 'EU-WEST-1', 'eu-west-1a', '--region', 'eu west 1']) {
      expect(Validators.awsRegion(bad), isNotNull, reason: bad);
    }
  });

  test('UUIDs', () {
    expect(Validators.uuid('3f2504e0-4f89-11d3-9a0c-0305e82c3301'), isNull);
    expect(Validators.isUuid('3F2504E0-4F89-11D3-9A0C-0305E82C3301'), isTrue);
    for (final bad in ['', '3f2504e04f8911d39a0c0305e82c3301', '3f2504e0-4f89-11d3-9a0c-0305e82c330', '../x']) {
      expect(Validators.uuid(bad), isNotNull, reason: bad);
    }
  });

  test('environment variable names', () {
    for (final ok in ['PATH', '_x', 'LC_ALL', 'a1']) {
      expect(Validators.environmentVariableName(ok), isNull, reason: ok);
    }
    for (final bad in ['', '1A', 'A-B', 'A B', 'A=B', 'x' * 65]) {
      expect(Validators.environmentVariableName(bad), isNotNull, reason: bad);
    }
  });

  test('Ansible tags', () {
    expect(Validators.ansibleTags(''), isNull);
    expect(Validators.ansibleTags('web, db,deploy.v2'), isNull);
    for (final bad in ['-x', 'a b', 'a,,b', 'a;b', r'$(id)']) {
      expect(Validators.ansibleTags(bad), isNotNull, reason: bad);
    }
  });

  test('Ansible limits', () {
    expect(Validators.ansibleLimit(''), isNull);
    for (final ok in ['web*:&prod:!db1', 'web[0:3]', '10.0.0.*', 'all', '~web.+']) {
      expect(Validators.ansibleLimit(ok), isNull, reason: ok);
    }
    for (final bad in ['-i', '@hosts.txt', 'a b', '"x"', "'x'", 'a;b', '`id`']) {
      expect(Validators.ansibleLimit(bad), isNotNull, reason: bad);
    }
  });
}
