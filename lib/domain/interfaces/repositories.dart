import '../entities/entities.dart';

/// Repository contracts. The data layer implements them with Drift; tests
/// can use the same implementations against an in-memory database.

abstract interface class ConnectionRepository {
  Stream<List<ConnectionProfile>> watchAll();
  Future<List<ConnectionProfile>> getAll();
  Future<ConnectionProfile?> getById(String id);
  Future<void> upsert(ConnectionProfile profile);
  Future<void> delete(String id);
  Future<void> setFavorite(String id, bool favorite);
  Future<void> recordConnected(String id, DateTime at);
}

abstract interface class GroupRepository {
  Stream<List<ConnectionGroup>> watchAll();
  Future<List<ConnectionGroup>> getAll();
  Future<void> upsert(ConnectionGroup group);

  /// Deletes a group. Child groups and connections move to its parent.
  Future<void> delete(String id);
}

abstract interface class CredentialRepository {
  Stream<List<CredentialMetadata>> watchAll();
  Future<List<CredentialMetadata>> getAll();
  Future<CredentialMetadata?> getById(String id);
  Future<void> upsert(CredentialMetadata credential);
  Future<void> delete(String id);
  Future<void> markUsed(String id, DateTime at);
}

abstract interface class SshKeyRepository {
  Stream<List<SshKeyMetadata>> watchAll();
  Future<List<SshKeyMetadata>> getAll();
  Future<SshKeyMetadata?> getById(String id);
  Future<void> upsert(SshKeyMetadata key);
  Future<void> delete(String id);
  Future<void> markUsed(String id, DateTime at);
}

abstract interface class KnownHostRepository {
  Stream<List<KnownHost>> watchAll();
  Future<List<KnownHost>> getAll();
  Future<void> add(KnownHost host);
  Future<void> addAll(List<KnownHost> hosts);
  Future<void> delete(String id);
  Future<void> touch(String id, DateTime at);
}

abstract interface class SessionHistoryRepository {
  Future<void> add(SessionHistoryEntry entry);
  Future<void> finish(String id, DateTime endedAt);
  Stream<List<SessionHistoryEntry>> watchRecent({int limit = 50});
  Future<List<SessionHistoryEntry>> forConnection(String connectionId, {int limit = 50});

  /// Deletes sessions that started before [cutoff]; returns how many.
  Future<int> deleteBefore(DateTime cutoff);
  Future<void> clear();
}

abstract interface class PortForwardRepository {
  Stream<List<PortForwardRule>> watchAll();
  Future<List<PortForwardRule>> getAll();
  Future<void> upsert(PortForwardRule rule);
  Future<void> delete(String id);
}

abstract interface class SnippetRepository {
  Stream<List<CommandSnippet>> watchAll();
  Future<List<CommandSnippet>> getAll();
  Future<void> upsert(CommandSnippet snippet);
  Future<void> delete(String id);
  Future<void> incrementUse(String id);
}

abstract interface class TerminalProfileRepository {
  Stream<List<TerminalProfile>> watchAll();
  Future<List<TerminalProfile>> getAll();
  Future<void> upsert(TerminalProfile profile);
  Future<void> delete(String id);
}

abstract interface class EndpointRepository {
  Stream<List<Endpoint>> watchAll();
  Future<List<Endpoint>> getAll();
  Future<Endpoint?> getById(String id);
  Future<void> upsert(Endpoint endpoint);
  Future<void> delete(String id);
  Future<void> markUsed(String id, DateTime at);
}

/// Saved SFTP servers, kept apart from SSH connections.
abstract interface class SftpProfileRepository {
  Stream<List<SftpProfile>> watchAll();
  Future<List<SftpProfile>> getAll();
  Future<SftpProfile?> getById(String id);
  Future<void> upsert(SftpProfile profile);
  Future<void> delete(String id);
  Future<void> setFavorite(String id, bool favorite);
  Future<void> recordConnected(String id, DateTime at);
}

abstract interface class SettingsRepository {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

abstract interface class ActivityRepository {
  /// Stores an event and returns its id.
  Future<int> add(ActivityEvent event);
  Stream<List<ActivityEvent>> watch(ActivityFilter filter);
  Future<List<ActivityEvent>> query(ActivityFilter filter);
  Future<int> count();

  /// Removes events older than [cutoff]; returns how many.
  Future<int> deleteBefore(DateTime cutoff);
  Future<void> clear();
}

/// Jobs saved by versions that had the job engine (0.2.0 to 0.3.0); only
/// retention prunes them now.
abstract interface class JobRepository {
  /// Removes finished jobs (and their logs) that ended before [cutoff].
  Future<int> deleteFinishedBefore(DateTime cutoff);
}

abstract interface class MetricRepository {
  Future<void> add(MetricSample sample);

  /// Samples of one server between [from] and [to], oldest first.
  Future<List<MetricSample>> range(String connectionId, DateTime from, DateTime to);
  Future<int> deleteBefore(DateTime cutoff);
}
