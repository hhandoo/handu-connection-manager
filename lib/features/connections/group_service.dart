import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/services/connection_settings_resolver.dart';
import '../activity/activity_recorder.dart';
import '../credentials/credential_vault.dart';

/// One way a change to a group's settings widens what its connections do.
class GroupImpact {
  const GroupImpact(this.field, this.message, this.connections);
  final InheritableField field;
  final String message;

  /// Names of the connections that take the field from the group.
  final List<String> connections;
}

/// Group settings: saving them with an impact check, applying them to
/// existing connections, and deleting a group without silently changing
/// how its connections behave.
class GroupService {
  GroupService({
    required this.groups,
    required this.settings,
    required this.connections,
    required this.vault,
    this.activity,
  });

  final GroupRepository groups;
  final GroupSettingsRepository settings;
  final ConnectionRepository connections;
  final CredentialVault vault;
  final ActivityRecorder? activity;

  /// The connections in [groupId] and its subgroups.
  Future<List<ConnectionProfile>> members(String groupId) async {
    final tree = GroupTree(await groups.getAll());
    final ids = {groupId, ...tree.descendants(groupId)};
    return [
      for (final c in await connections.getAll())
        if (c.groupId != null && ids.contains(c.groupId)) c,
    ];
  }

  /// The risky changes [after] makes against [before] for the connections
  /// that take each field from this group now: a password or key newly
  /// offered, a looser command policy, agent forwarding turned on, a
  /// changed startup command, a changed jump.
  Future<List<GroupImpact>> previewImpact(GroupDefaults? before, GroupDefaults after, AppSettings app) async {
    final all = await connections.getAll();
    final groupList = await groups.getAll();
    final byId = {for (final g in groupList) g.id: g};
    final current = {for (final d in await settings.getAll()) d.groupId: d};
    final next = {...current, after.groupId: after};
    const resolver = ConnectionSettingsResolver();
    final out = <GroupImpact>[];
    final changed = <InheritableField, List<String>>{};
    for (final c in all) {
      if (c.inheritedFields.isEmpty || c.groupId == null) continue;
      if (!ConnectionSettingsResolver.ancestry(c.groupId!, byId).contains(after.groupId)) continue;
      final was = resolver.resolve(c, groups: byId, defaults: current, appDefaults: app);
      final now = resolver.resolve(c, groups: byId, defaults: next, appDefaults: app);
      void note(InheritableField f, bool risky) {
        if (risky && c.inheritedFields.contains(f)) changed.putIfAbsent(f, () => []).add(c.name);
      }

      note(
        InheritableField.login,
        now.authMethod != was.authMethod || now.keyId != was.keyId || now.credentialId != was.credentialId,
      );
      note(InheritableField.executionPolicy, _looser(now.executionPolicy, was.executionPolicy));
      note(InheritableField.agentForwarding, now.agentForwarding.allowsMoreThan(was.agentForwarding));
      note(InheritableField.startupCommand, now.startupCommand != was.startupCommand);
      note(InheritableField.jump, now.jumpHostId != was.jumpHostId || now.proxyJump != was.proxyJump);
    }
    for (final MapEntry(key: f, value: names) in changed.entries) {
      out.add(
        GroupImpact(f, switch (f) {
          InheritableField.login => 'A different password or key is offered to their servers.',
          InheritableField.executionPolicy => 'Commands from the app are allowed more freely.',
          InheritableField.agentForwarding => 'Their servers may use the keys in your SSH agent.',
          InheritableField.startupCommand => 'A different command runs when a terminal opens.',
          InheritableField.jump => 'They are reached through a different jump host.',
          _ => f.label,
        }, names),
      );
    }
    return out;
  }

  static bool _looser(ExecutionPolicy now, ExecutionPolicy was) {
    int rank(ExecutionPolicy p) => switch (p) {
      ExecutionPolicy.off => 0,
      ExecutionPolicy.readOnly => 1,
      ExecutionPolicy.approval => 2,
    };
    return rank(now) > rank(was);
  }

  /// Why [after] cannot be saved, or null: a jump host chain that loops once
  /// the group's jump applies.
  Future<String?> jumpLoop(GroupDefaults after, AppSettings app) async {
    final all = await connections.getAll();
    final byId = {for (final g in await groups.getAll()) g.id: g};
    final next = {for (final d in await settings.getAll()) d.groupId: d, after.groupId: after};
    const resolver = ConnectionSettingsResolver();
    final jumps = {
      for (final c in all) c.id: resolver.resolve(c, groups: byId, defaults: next, appDefaults: app).jumpHostId,
    };
    final names = {for (final c in all) c.id: c.name};
    for (final start in jumps.keys) {
      final seen = <String>{start};
      var cur = jumps[start];
      while (cur != null) {
        if (!seen.add(cur)) {
          return 'With this jump host, "${names[start]}" would reach its server through a loop '
              '(${seen.map((id) => names[id] ?? id).join(' → ')}).';
        }
        cur = jumps[cur];
      }
    }
    return null;
  }

  /// Saves [defaults] for its group, with secret variable values in the
  /// credential store under the group. Refuses a jump loop.
  Future<GroupDefaults> save(GroupDefaults defaults, AppSettings app, {GroupDefaults? previous}) async {
    if (await jumpLoop(defaults, app) case final loop?) throw AppException(FailureKind.validation, loop);
    var d = defaults;
    if (d.envVars case final vars?) {
      final stored = await vault.saveEnvVars(
        SecretScope.group(d.groupId),
        vars,
        previous: previous?.envVars ?? const [],
      );
      d = d.copyWith(envVars: () => stored);
    } else if (previous?.envVars case final old? when old.isNotEmpty) {
      await vault.saveEnvVars(SecretScope.group(d.groupId), const [], previous: old);
    }
    await settings.save(d);
    final group = (await groups.getAll()).where((g) => g.id == d.groupId).firstOrNull;
    await activity?.record(
      ActivityCategory.configuration,
      'group_settings_updated',
      outcome: ActivityOutcome.success,
      summary: 'Changed the settings of the group "${group?.name ?? d.groupId}"',
      details: {
        'fields': [
          for (final f in InheritableField.values)
            if (d.sets(f)) f.name,
        ].join(','),
      },
    );
    return d;
  }

  /// Makes [connectionIds] take [fields] from their groups. Their own values
  /// stay stored, for when they stop.
  Future<int> applyToExisting(Iterable<String> connectionIds, Set<InheritableField> fields) async {
    var n = 0;
    for (final id in connectionIds) {
      final c = await connections.getById(id);
      if (c == null) continue;
      final next = {...c.inheritedFields, ...fields};
      if (next.length == c.inheritedFields.length) continue;
      await connections.upsert(c.copyWith(inheritedFields: next, updatedAt: DateTime.now()));
      n++;
    }
    await activity?.record(
      ActivityCategory.configuration,
      'group_settings_applied',
      outcome: ActivityOutcome.success,
      summary: 'Made ${plural(n, 'connection')} use their group\'s settings',
      details: {'fields': fields.map((f) => f.name).join(',')},
    );
    return n;
  }

  /// Deletes the group [groupId]: its subgroups and connections move to its
  /// parent. With [keepValues] (the default choice) each connection keeps
  /// the values it got from this group: they are copied into the
  /// connection, secret variables too, and it stops inheriting those
  /// fields. Without it, connections take their new parent's settings.
  Future<void> deleteGroup(String groupId, {required bool keepValues, required AppSettings app}) async {
    if (keepValues) {
      final mine = await settings.get(groupId);
      if (mine != null && !mine.isEmpty) {
        final byId = {for (final g in await groups.getAll()) g.id: g};
        final all = {for (final d in await settings.getAll()) d.groupId: d};
        for (final c in await members(groupId)) {
          if (c.inheritedFields.isEmpty) continue;
          // Fields whose value comes from this group now.
          final from = <InheritableField>{
            for (final f in c.inheritedFields)
              if (_nearest(f, c.groupId!, byId, all)?.groupId == groupId) f,
          };
          if (from.isEmpty) continue;
          await _keep(c, from, mine, byId, all, app);
        }
      }
    }
    await vault.deleteGroup(groupId);
  }

  static GroupDefaults? _nearest(
    InheritableField f,
    String groupId,
    Map<String, ConnectionGroup> byId,
    Map<String, GroupDefaults> all,
  ) {
    for (final id in ConnectionSettingsResolver.ancestry(groupId, byId)) {
      final d = all[id];
      if (d != null && d.sets(f)) return d;
    }
    return null;
  }

  Future<void> _keep(
    ConnectionProfile c,
    Set<InheritableField> fields,
    GroupDefaults group,
    Map<String, ConnectionGroup> byId,
    Map<String, GroupDefaults> all,
    AppSettings app,
  ) async {
    const resolver = ConnectionSettingsResolver();
    // The values as used now, for the fields this group gives; everything
    // else as the connection stores it.
    final now = resolver.resolve(
      c.copyWith(inheritedFields: fields.difference({InheritableField.envVars})),
      groups: byId,
      defaults: all,
      appDefaults: app,
    );
    var kept = now.copyWith(inheritedFields: c.inheritedFields.difference(fields), envVars: c.envVars);
    if (fields.contains(InheritableField.envVars)) {
      // The group's variables become the connection's own, secret values
      // copied into its scope; its own of the same name still win.
      final own = {for (final v in c.envVars) v.name};
      final added = <ConnectionEnvVar>[];
      for (final v in group.envVars ?? const <ConnectionEnvVar>[]) {
        if (own.contains(v.name)) continue;
        if (!v.secret) {
          added.add(ConnectionEnvVar(id: const Uuid().v4(), name: v.name, value: v.value));
          continue;
        }
        final value = await vault.readEnvSecret(SecretScope.group(group.groupId), v.id);
        if (value == null || !SecretScope.isUsableId(c.id)) continue;
        added.add(ConnectionEnvVar(id: const Uuid().v4(), name: v.name, value: value, secret: true));
      }
      final merged = [...c.envVars, ...added].take(ConnectionEnvVar.maxCount).toList();
      final stored = SecretScope.isUsableId(c.id)
          ? await vault.saveEnvVars(SecretScope.connection(c.id), merged, previous: c.envVars)
          : merged;
      kept = kept.copyWith(envVars: stored);
    }
    await connections.upsert(kept.copyWith(updatedAt: DateTime.now()));
  }
}
