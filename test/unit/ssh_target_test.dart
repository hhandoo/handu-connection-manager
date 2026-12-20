import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

void main() {
  const saved = SshTarget(profileId: 'p', label: 'web', host: 'prod-1.example.com', username: 'deploy');

  SshTarget edited({String? host, String? username, int? port, String? profileId, String? sftpProfileId}) => SshTarget(
    profileId: sftpProfileId == null ? (profileId ?? saved.profileId) : null,
    sftpProfileId: sftpProfileId,
    label: saved.label,
    host: host ?? saved.host,
    port: port ?? saved.port,
    username: username ?? saved.username,
  );

  test('a password typed for a saved connection is not offered once it points elsewhere', () {
    // The session cache is keyed by this: an edited address asks again.
    expect(edited(host: 'staging-1.example.com').cacheKey, isNot(saved.cacheKey));
    expect(edited(username: 'root').cacheKey, isNot(saved.cacheKey));
    expect(edited(port: 2222).cacheKey, isNot(saved.cacheKey));
    expect(edited().cacheKey, saved.cacheKey);
    expect(edited(host: 'PROD-1.example.com').cacheKey, saved.cacheKey, reason: 'host names ignore case');
  });

  test('saved connections, SFTP servers and quick connects never share a cached password', () {
    final keys = {
      saved.cacheKey,
      edited(profileId: 'other').cacheKey,
      edited(sftpProfileId: 'p').cacheKey,
      saved.withoutProfile().cacheKey,
    };
    expect(keys, hasLength(4));
    expect(edited(sftpProfileId: 's1').cacheKey, startsWith('sftp:s1|'));
  });
}
