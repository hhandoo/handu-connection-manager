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

abstract interface class SettingsRepository {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}
