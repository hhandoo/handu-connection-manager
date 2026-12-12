// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $ConnectionGroupsTable extends ConnectionGroups with TableInfo<$ConnectionGroupsTable, ConnectionGroupRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ConnectionGroupsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(minTextLength: 1, maxTextLength: 200),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta('parentId');
  @override
  late final GeneratedColumn<String> parentId = GeneratedColumn<String>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES connection_groups (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta('sortOrder');
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<int> color = GeneratedColumn<int>(
    'color',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, parentId, sortOrder, color];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'connection_groups';
  @override
  VerificationContext validateIntegrity(Insertable<ConnectionGroupRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(_nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('parent_id')) {
      context.handle(_parentIdMeta, parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta));
    }
    if (data.containsKey('sort_order')) {
      context.handle(_sortOrderMeta, sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta));
    }
    if (data.containsKey('color')) {
      context.handle(_colorMeta, color.isAcceptableOrUnknown(data['color']!, _colorMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ConnectionGroupRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ConnectionGroupRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      parentId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}parent_id']),
      sortOrder: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}sort_order'])!,
      color: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}color']),
    );
  }

  @override
  $ConnectionGroupsTable createAlias(String alias) {
    return $ConnectionGroupsTable(attachedDatabase, alias);
  }
}

class ConnectionGroupRow extends DataClass implements Insertable<ConnectionGroupRow> {
  final String id;
  final String name;
  final String? parentId;
  final int sortOrder;
  final int? color;
  const ConnectionGroupRow({required this.id, required this.name, this.parentId, required this.sortOrder, this.color});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<String>(parentId);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    if (!nullToAbsent || color != null) {
      map['color'] = Variable<int>(color);
    }
    return map;
  }

  ConnectionGroupsCompanion toCompanion(bool nullToAbsent) {
    return ConnectionGroupsCompanion(
      id: Value(id),
      name: Value(name),
      parentId: parentId == null && nullToAbsent ? const Value.absent() : Value(parentId),
      sortOrder: Value(sortOrder),
      color: color == null && nullToAbsent ? const Value.absent() : Value(color),
    );
  }

  factory ConnectionGroupRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ConnectionGroupRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      parentId: serializer.fromJson<String?>(json['parentId']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      color: serializer.fromJson<int?>(json['color']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'parentId': serializer.toJson<String?>(parentId),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'color': serializer.toJson<int?>(color),
    };
  }

  ConnectionGroupRow copyWith({
    String? id,
    String? name,
    Value<String?> parentId = const Value.absent(),
    int? sortOrder,
    Value<int?> color = const Value.absent(),
  }) => ConnectionGroupRow(
    id: id ?? this.id,
    name: name ?? this.name,
    parentId: parentId.present ? parentId.value : this.parentId,
    sortOrder: sortOrder ?? this.sortOrder,
    color: color.present ? color.value : this.color,
  );
  ConnectionGroupRow copyWithCompanion(ConnectionGroupsCompanion data) {
    return ConnectionGroupRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      color: data.color.present ? data.color.value : this.color,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ConnectionGroupRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('parentId: $parentId, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('color: $color')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, parentId, sortOrder, color);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ConnectionGroupRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.parentId == this.parentId &&
          other.sortOrder == this.sortOrder &&
          other.color == this.color);
}

class ConnectionGroupsCompanion extends UpdateCompanion<ConnectionGroupRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String?> parentId;
  final Value<int> sortOrder;
  final Value<int?> color;
  final Value<int> rowid;
  const ConnectionGroupsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.parentId = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.color = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ConnectionGroupsCompanion.insert({
    required String id,
    required String name,
    this.parentId = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.color = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name);
  static Insertable<ConnectionGroupRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? parentId,
    Expression<int>? sortOrder,
    Expression<int>? color,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (parentId != null) 'parent_id': parentId,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (color != null) 'color': color,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ConnectionGroupsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String?>? parentId,
    Value<int>? sortOrder,
    Value<int?>? color,
    Value<int>? rowid,
  }) {
    return ConnectionGroupsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      parentId: parentId ?? this.parentId,
      sortOrder: sortOrder ?? this.sortOrder,
      color: color ?? this.color,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<String>(parentId.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (color.present) {
      map['color'] = Variable<int>(color.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ConnectionGroupsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('parentId: $parentId, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('color: $color, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CredentialsTable extends Credentials with TableInfo<$CredentialsTable, CredentialRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CredentialsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _labelMeta = const VerificationMeta('label');
  @override
  late final GeneratedColumn<String> label = GeneratedColumn<String>(
    'label',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(minTextLength: 1, maxTextLength: 200),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _usernameMeta = const VerificationMeta('username');
  @override
  late final GeneratedColumn<String> username = GeneratedColumn<String>(
    'username',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _secretRefMeta = const VerificationMeta('secretRef');
  @override
  late final GeneratedColumn<String> secretRef = GeneratedColumn<String>(
    'secret_ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastUsedAtMeta = const VerificationMeta('lastUsedAt');
  @override
  late final GeneratedColumn<DateTime> lastUsedAt = GeneratedColumn<DateTime>(
    'last_used_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, label, username, secretRef, createdAt, updatedAt, lastUsedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'credentials';
  @override
  VerificationContext validateIntegrity(Insertable<CredentialRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('label')) {
      context.handle(_labelMeta, label.isAcceptableOrUnknown(data['label']!, _labelMeta));
    } else if (isInserting) {
      context.missing(_labelMeta);
    }
    if (data.containsKey('username')) {
      context.handle(_usernameMeta, username.isAcceptableOrUnknown(data['username']!, _usernameMeta));
    }
    if (data.containsKey('secret_ref')) {
      context.handle(_secretRefMeta, secretRef.isAcceptableOrUnknown(data['secret_ref']!, _secretRefMeta));
    } else if (isInserting) {
      context.missing(_secretRefMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta, updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('last_used_at')) {
      context.handle(_lastUsedAtMeta, lastUsedAt.isAcceptableOrUnknown(data['last_used_at']!, _lastUsedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CredentialRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CredentialRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      label: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}label'])!,
      username: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}username'])!,
      secretRef: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}secret_ref'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
      lastUsedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}last_used_at']),
    );
  }

  @override
  $CredentialsTable createAlias(String alias) {
    return $CredentialsTable(attachedDatabase, alias);
  }
}

class CredentialRow extends DataClass implements Insertable<CredentialRow> {
  final String id;
  final String label;
  final String username;
  final String secretRef;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastUsedAt;
  const CredentialRow({
    required this.id,
    required this.label,
    required this.username,
    required this.secretRef,
    required this.createdAt,
    required this.updatedAt,
    this.lastUsedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['label'] = Variable<String>(label);
    map['username'] = Variable<String>(username);
    map['secret_ref'] = Variable<String>(secretRef);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || lastUsedAt != null) {
      map['last_used_at'] = Variable<DateTime>(lastUsedAt);
    }
    return map;
  }

  CredentialsCompanion toCompanion(bool nullToAbsent) {
    return CredentialsCompanion(
      id: Value(id),
      label: Value(label),
      username: Value(username),
      secretRef: Value(secretRef),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      lastUsedAt: lastUsedAt == null && nullToAbsent ? const Value.absent() : Value(lastUsedAt),
    );
  }

  factory CredentialRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CredentialRow(
      id: serializer.fromJson<String>(json['id']),
      label: serializer.fromJson<String>(json['label']),
      username: serializer.fromJson<String>(json['username']),
      secretRef: serializer.fromJson<String>(json['secretRef']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      lastUsedAt: serializer.fromJson<DateTime?>(json['lastUsedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'label': serializer.toJson<String>(label),
      'username': serializer.toJson<String>(username),
      'secretRef': serializer.toJson<String>(secretRef),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'lastUsedAt': serializer.toJson<DateTime?>(lastUsedAt),
    };
  }

  CredentialRow copyWith({
    String? id,
    String? label,
    String? username,
    String? secretRef,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> lastUsedAt = const Value.absent(),
  }) => CredentialRow(
    id: id ?? this.id,
    label: label ?? this.label,
    username: username ?? this.username,
    secretRef: secretRef ?? this.secretRef,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastUsedAt: lastUsedAt.present ? lastUsedAt.value : this.lastUsedAt,
  );
  CredentialRow copyWithCompanion(CredentialsCompanion data) {
    return CredentialRow(
      id: data.id.present ? data.id.value : this.id,
      label: data.label.present ? data.label.value : this.label,
      username: data.username.present ? data.username.value : this.username,
      secretRef: data.secretRef.present ? data.secretRef.value : this.secretRef,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      lastUsedAt: data.lastUsedAt.present ? data.lastUsedAt.value : this.lastUsedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CredentialRow(')
          ..write('id: $id, ')
          ..write('label: $label, ')
          ..write('username: $username, ')
          ..write('secretRef: $secretRef, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastUsedAt: $lastUsedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, label, username, secretRef, createdAt, updatedAt, lastUsedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CredentialRow &&
          other.id == this.id &&
          other.label == this.label &&
          other.username == this.username &&
          other.secretRef == this.secretRef &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.lastUsedAt == this.lastUsedAt);
}

class CredentialsCompanion extends UpdateCompanion<CredentialRow> {
  final Value<String> id;
  final Value<String> label;
  final Value<String> username;
  final Value<String> secretRef;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> lastUsedAt;
  final Value<int> rowid;
  const CredentialsCompanion({
    this.id = const Value.absent(),
    this.label = const Value.absent(),
    this.username = const Value.absent(),
    this.secretRef = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.lastUsedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CredentialsCompanion.insert({
    required String id,
    required String label,
    this.username = const Value.absent(),
    required String secretRef,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.lastUsedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       label = Value(label),
       secretRef = Value(secretRef),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<CredentialRow> custom({
    Expression<String>? id,
    Expression<String>? label,
    Expression<String>? username,
    Expression<String>? secretRef,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? lastUsedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (label != null) 'label': label,
      if (username != null) 'username': username,
      if (secretRef != null) 'secret_ref': secretRef,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (lastUsedAt != null) 'last_used_at': lastUsedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CredentialsCompanion copyWith({
    Value<String>? id,
    Value<String>? label,
    Value<String>? username,
    Value<String>? secretRef,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? lastUsedAt,
    Value<int>? rowid,
  }) {
    return CredentialsCompanion(
      id: id ?? this.id,
      label: label ?? this.label,
      username: username ?? this.username,
      secretRef: secretRef ?? this.secretRef,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (label.present) {
      map['label'] = Variable<String>(label.value);
    }
    if (username.present) {
      map['username'] = Variable<String>(username.value);
    }
    if (secretRef.present) {
      map['secret_ref'] = Variable<String>(secretRef.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (lastUsedAt.present) {
      map['last_used_at'] = Variable<DateTime>(lastUsedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CredentialsCompanion(')
          ..write('id: $id, ')
          ..write('label: $label, ')
          ..write('username: $username, ')
          ..write('secretRef: $secretRef, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastUsedAt: $lastUsedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SshKeysTable extends SshKeys with TableInfo<$SshKeysTable, SshKeyRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SshKeysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _labelMeta = const VerificationMeta('label');
  @override
  late final GeneratedColumn<String> label = GeneratedColumn<String>(
    'label',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(minTextLength: 1, maxTextLength: 200),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _algorithmMeta = const VerificationMeta('algorithm');
  @override
  late final GeneratedColumn<String> algorithm = GeneratedColumn<String>(
    'algorithm',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _publicKeyMeta = const VerificationMeta('publicKey');
  @override
  late final GeneratedColumn<String> publicKey = GeneratedColumn<String>(
    'public_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fingerprintMeta = const VerificationMeta('fingerprint');
  @override
  late final GeneratedColumn<String> fingerprint = GeneratedColumn<String>(
    'fingerprint',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _commentMeta = const VerificationMeta('comment');
  @override
  late final GeneratedColumn<String> comment = GeneratedColumn<String>(
    'comment',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _encryptedMeta = const VerificationMeta('encrypted');
  @override
  late final GeneratedColumn<bool> encrypted = GeneratedColumn<bool>(
    'encrypted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("encrypted" IN (0, 1))'),
  );
  static const VerificationMeta _privateKeyRefMeta = const VerificationMeta('privateKeyRef');
  @override
  late final GeneratedColumn<String> privateKeyRef = GeneratedColumn<String>(
    'private_key_ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _passphraseRefMeta = const VerificationMeta('passphraseRef');
  @override
  late final GeneratedColumn<String> passphraseRef = GeneratedColumn<String>(
    'passphrase_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('imported'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastUsedAtMeta = const VerificationMeta('lastUsedAt');
  @override
  late final GeneratedColumn<DateTime> lastUsedAt = GeneratedColumn<DateTime>(
    'last_used_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    label,
    algorithm,
    publicKey,
    fingerprint,
    comment,
    encrypted,
    privateKeyRef,
    passphraseRef,
    source,
    createdAt,
    updatedAt,
    lastUsedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ssh_keys';
  @override
  VerificationContext validateIntegrity(Insertable<SshKeyRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('label')) {
      context.handle(_labelMeta, label.isAcceptableOrUnknown(data['label']!, _labelMeta));
    } else if (isInserting) {
      context.missing(_labelMeta);
    }
    if (data.containsKey('algorithm')) {
      context.handle(_algorithmMeta, algorithm.isAcceptableOrUnknown(data['algorithm']!, _algorithmMeta));
    } else if (isInserting) {
      context.missing(_algorithmMeta);
    }
    if (data.containsKey('public_key')) {
      context.handle(_publicKeyMeta, publicKey.isAcceptableOrUnknown(data['public_key']!, _publicKeyMeta));
    } else if (isInserting) {
      context.missing(_publicKeyMeta);
    }
    if (data.containsKey('fingerprint')) {
      context.handle(_fingerprintMeta, fingerprint.isAcceptableOrUnknown(data['fingerprint']!, _fingerprintMeta));
    } else if (isInserting) {
      context.missing(_fingerprintMeta);
    }
    if (data.containsKey('comment')) {
      context.handle(_commentMeta, comment.isAcceptableOrUnknown(data['comment']!, _commentMeta));
    }
    if (data.containsKey('encrypted')) {
      context.handle(_encryptedMeta, encrypted.isAcceptableOrUnknown(data['encrypted']!, _encryptedMeta));
    } else if (isInserting) {
      context.missing(_encryptedMeta);
    }
    if (data.containsKey('private_key_ref')) {
      context.handle(
        _privateKeyRefMeta,
        privateKeyRef.isAcceptableOrUnknown(data['private_key_ref']!, _privateKeyRefMeta),
      );
    } else if (isInserting) {
      context.missing(_privateKeyRefMeta);
    }
    if (data.containsKey('passphrase_ref')) {
      context.handle(
        _passphraseRefMeta,
        passphraseRef.isAcceptableOrUnknown(data['passphrase_ref']!, _passphraseRefMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(_sourceMeta, source.isAcceptableOrUnknown(data['source']!, _sourceMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta, updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('last_used_at')) {
      context.handle(_lastUsedAtMeta, lastUsedAt.isAcceptableOrUnknown(data['last_used_at']!, _lastUsedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SshKeyRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SshKeyRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      label: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}label'])!,
      algorithm: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}algorithm'])!,
      publicKey: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}public_key'])!,
      fingerprint: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}fingerprint'])!,
      comment: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}comment'])!,
      encrypted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}encrypted'])!,
      privateKeyRef: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}private_key_ref'])!,
      passphraseRef: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}passphrase_ref']),
      source: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}source'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
      lastUsedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}last_used_at']),
    );
  }

  @override
  $SshKeysTable createAlias(String alias) {
    return $SshKeysTable(attachedDatabase, alias);
  }
}

class SshKeyRow extends DataClass implements Insertable<SshKeyRow> {
  final String id;
  final String label;
  final String algorithm;
  final String publicKey;
  final String fingerprint;
  final String comment;
  final bool encrypted;
  final String privateKeyRef;
  final String? passphraseRef;
  final String source;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastUsedAt;
  const SshKeyRow({
    required this.id,
    required this.label,
    required this.algorithm,
    required this.publicKey,
    required this.fingerprint,
    required this.comment,
    required this.encrypted,
    required this.privateKeyRef,
    this.passphraseRef,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
    this.lastUsedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['label'] = Variable<String>(label);
    map['algorithm'] = Variable<String>(algorithm);
    map['public_key'] = Variable<String>(publicKey);
    map['fingerprint'] = Variable<String>(fingerprint);
    map['comment'] = Variable<String>(comment);
    map['encrypted'] = Variable<bool>(encrypted);
    map['private_key_ref'] = Variable<String>(privateKeyRef);
    if (!nullToAbsent || passphraseRef != null) {
      map['passphrase_ref'] = Variable<String>(passphraseRef);
    }
    map['source'] = Variable<String>(source);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || lastUsedAt != null) {
      map['last_used_at'] = Variable<DateTime>(lastUsedAt);
    }
    return map;
  }

  SshKeysCompanion toCompanion(bool nullToAbsent) {
    return SshKeysCompanion(
      id: Value(id),
      label: Value(label),
      algorithm: Value(algorithm),
      publicKey: Value(publicKey),
      fingerprint: Value(fingerprint),
      comment: Value(comment),
      encrypted: Value(encrypted),
      privateKeyRef: Value(privateKeyRef),
      passphraseRef: passphraseRef == null && nullToAbsent ? const Value.absent() : Value(passphraseRef),
      source: Value(source),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      lastUsedAt: lastUsedAt == null && nullToAbsent ? const Value.absent() : Value(lastUsedAt),
    );
  }

  factory SshKeyRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SshKeyRow(
      id: serializer.fromJson<String>(json['id']),
      label: serializer.fromJson<String>(json['label']),
      algorithm: serializer.fromJson<String>(json['algorithm']),
      publicKey: serializer.fromJson<String>(json['publicKey']),
      fingerprint: serializer.fromJson<String>(json['fingerprint']),
      comment: serializer.fromJson<String>(json['comment']),
      encrypted: serializer.fromJson<bool>(json['encrypted']),
      privateKeyRef: serializer.fromJson<String>(json['privateKeyRef']),
      passphraseRef: serializer.fromJson<String?>(json['passphraseRef']),
      source: serializer.fromJson<String>(json['source']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      lastUsedAt: serializer.fromJson<DateTime?>(json['lastUsedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'label': serializer.toJson<String>(label),
      'algorithm': serializer.toJson<String>(algorithm),
      'publicKey': serializer.toJson<String>(publicKey),
      'fingerprint': serializer.toJson<String>(fingerprint),
      'comment': serializer.toJson<String>(comment),
      'encrypted': serializer.toJson<bool>(encrypted),
      'privateKeyRef': serializer.toJson<String>(privateKeyRef),
      'passphraseRef': serializer.toJson<String?>(passphraseRef),
      'source': serializer.toJson<String>(source),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'lastUsedAt': serializer.toJson<DateTime?>(lastUsedAt),
    };
  }

  SshKeyRow copyWith({
    String? id,
    String? label,
    String? algorithm,
    String? publicKey,
    String? fingerprint,
    String? comment,
    bool? encrypted,
    String? privateKeyRef,
    Value<String?> passphraseRef = const Value.absent(),
    String? source,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> lastUsedAt = const Value.absent(),
  }) => SshKeyRow(
    id: id ?? this.id,
    label: label ?? this.label,
    algorithm: algorithm ?? this.algorithm,
    publicKey: publicKey ?? this.publicKey,
    fingerprint: fingerprint ?? this.fingerprint,
    comment: comment ?? this.comment,
    encrypted: encrypted ?? this.encrypted,
    privateKeyRef: privateKeyRef ?? this.privateKeyRef,
    passphraseRef: passphraseRef.present ? passphraseRef.value : this.passphraseRef,
    source: source ?? this.source,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastUsedAt: lastUsedAt.present ? lastUsedAt.value : this.lastUsedAt,
  );
  SshKeyRow copyWithCompanion(SshKeysCompanion data) {
    return SshKeyRow(
      id: data.id.present ? data.id.value : this.id,
      label: data.label.present ? data.label.value : this.label,
      algorithm: data.algorithm.present ? data.algorithm.value : this.algorithm,
      publicKey: data.publicKey.present ? data.publicKey.value : this.publicKey,
      fingerprint: data.fingerprint.present ? data.fingerprint.value : this.fingerprint,
      comment: data.comment.present ? data.comment.value : this.comment,
      encrypted: data.encrypted.present ? data.encrypted.value : this.encrypted,
      privateKeyRef: data.privateKeyRef.present ? data.privateKeyRef.value : this.privateKeyRef,
      passphraseRef: data.passphraseRef.present ? data.passphraseRef.value : this.passphraseRef,
      source: data.source.present ? data.source.value : this.source,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      lastUsedAt: data.lastUsedAt.present ? data.lastUsedAt.value : this.lastUsedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SshKeyRow(')
          ..write('id: $id, ')
          ..write('label: $label, ')
          ..write('algorithm: $algorithm, ')
          ..write('publicKey: $publicKey, ')
          ..write('fingerprint: $fingerprint, ')
          ..write('comment: $comment, ')
          ..write('encrypted: $encrypted, ')
          ..write('privateKeyRef: $privateKeyRef, ')
          ..write('passphraseRef: $passphraseRef, ')
          ..write('source: $source, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastUsedAt: $lastUsedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    label,
    algorithm,
    publicKey,
    fingerprint,
    comment,
    encrypted,
    privateKeyRef,
    passphraseRef,
    source,
    createdAt,
    updatedAt,
    lastUsedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SshKeyRow &&
          other.id == this.id &&
          other.label == this.label &&
          other.algorithm == this.algorithm &&
          other.publicKey == this.publicKey &&
          other.fingerprint == this.fingerprint &&
          other.comment == this.comment &&
          other.encrypted == this.encrypted &&
          other.privateKeyRef == this.privateKeyRef &&
          other.passphraseRef == this.passphraseRef &&
          other.source == this.source &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.lastUsedAt == this.lastUsedAt);
}

class SshKeysCompanion extends UpdateCompanion<SshKeyRow> {
  final Value<String> id;
  final Value<String> label;
  final Value<String> algorithm;
  final Value<String> publicKey;
  final Value<String> fingerprint;
  final Value<String> comment;
  final Value<bool> encrypted;
  final Value<String> privateKeyRef;
  final Value<String?> passphraseRef;
  final Value<String> source;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> lastUsedAt;
  final Value<int> rowid;
  const SshKeysCompanion({
    this.id = const Value.absent(),
    this.label = const Value.absent(),
    this.algorithm = const Value.absent(),
    this.publicKey = const Value.absent(),
    this.fingerprint = const Value.absent(),
    this.comment = const Value.absent(),
    this.encrypted = const Value.absent(),
    this.privateKeyRef = const Value.absent(),
    this.passphraseRef = const Value.absent(),
    this.source = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.lastUsedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SshKeysCompanion.insert({
    required String id,
    required String label,
    required String algorithm,
    required String publicKey,
    required String fingerprint,
    this.comment = const Value.absent(),
    required bool encrypted,
    required String privateKeyRef,
    this.passphraseRef = const Value.absent(),
    this.source = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.lastUsedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       label = Value(label),
       algorithm = Value(algorithm),
       publicKey = Value(publicKey),
       fingerprint = Value(fingerprint),
       encrypted = Value(encrypted),
       privateKeyRef = Value(privateKeyRef),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<SshKeyRow> custom({
    Expression<String>? id,
    Expression<String>? label,
    Expression<String>? algorithm,
    Expression<String>? publicKey,
    Expression<String>? fingerprint,
    Expression<String>? comment,
    Expression<bool>? encrypted,
    Expression<String>? privateKeyRef,
    Expression<String>? passphraseRef,
    Expression<String>? source,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? lastUsedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (label != null) 'label': label,
      if (algorithm != null) 'algorithm': algorithm,
      if (publicKey != null) 'public_key': publicKey,
      if (fingerprint != null) 'fingerprint': fingerprint,
      if (comment != null) 'comment': comment,
      if (encrypted != null) 'encrypted': encrypted,
      if (privateKeyRef != null) 'private_key_ref': privateKeyRef,
      if (passphraseRef != null) 'passphrase_ref': passphraseRef,
      if (source != null) 'source': source,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (lastUsedAt != null) 'last_used_at': lastUsedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SshKeysCompanion copyWith({
    Value<String>? id,
    Value<String>? label,
    Value<String>? algorithm,
    Value<String>? publicKey,
    Value<String>? fingerprint,
    Value<String>? comment,
    Value<bool>? encrypted,
    Value<String>? privateKeyRef,
    Value<String?>? passphraseRef,
    Value<String>? source,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? lastUsedAt,
    Value<int>? rowid,
  }) {
    return SshKeysCompanion(
      id: id ?? this.id,
      label: label ?? this.label,
      algorithm: algorithm ?? this.algorithm,
      publicKey: publicKey ?? this.publicKey,
      fingerprint: fingerprint ?? this.fingerprint,
      comment: comment ?? this.comment,
      encrypted: encrypted ?? this.encrypted,
      privateKeyRef: privateKeyRef ?? this.privateKeyRef,
      passphraseRef: passphraseRef ?? this.passphraseRef,
      source: source ?? this.source,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (label.present) {
      map['label'] = Variable<String>(label.value);
    }
    if (algorithm.present) {
      map['algorithm'] = Variable<String>(algorithm.value);
    }
    if (publicKey.present) {
      map['public_key'] = Variable<String>(publicKey.value);
    }
    if (fingerprint.present) {
      map['fingerprint'] = Variable<String>(fingerprint.value);
    }
    if (comment.present) {
      map['comment'] = Variable<String>(comment.value);
    }
    if (encrypted.present) {
      map['encrypted'] = Variable<bool>(encrypted.value);
    }
    if (privateKeyRef.present) {
      map['private_key_ref'] = Variable<String>(privateKeyRef.value);
    }
    if (passphraseRef.present) {
      map['passphrase_ref'] = Variable<String>(passphraseRef.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (lastUsedAt.present) {
      map['last_used_at'] = Variable<DateTime>(lastUsedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SshKeysCompanion(')
          ..write('id: $id, ')
          ..write('label: $label, ')
          ..write('algorithm: $algorithm, ')
          ..write('publicKey: $publicKey, ')
          ..write('fingerprint: $fingerprint, ')
          ..write('comment: $comment, ')
          ..write('encrypted: $encrypted, ')
          ..write('privateKeyRef: $privateKeyRef, ')
          ..write('passphraseRef: $passphraseRef, ')
          ..write('source: $source, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastUsedAt: $lastUsedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TerminalProfilesTable extends TerminalProfiles with TableInfo<$TerminalProfilesTable, TerminalProfileRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TerminalProfilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _configMeta = const VerificationMeta('config');
  @override
  late final GeneratedColumn<String> config = GeneratedColumn<String>(
    'config',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, config];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'terminal_profiles';
  @override
  VerificationContext validateIntegrity(Insertable<TerminalProfileRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(_nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('config')) {
      context.handle(_configMeta, config.isAcceptableOrUnknown(data['config']!, _configMeta));
    } else if (isInserting) {
      context.missing(_configMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TerminalProfileRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TerminalProfileRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      config: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}config'])!,
    );
  }

  @override
  $TerminalProfilesTable createAlias(String alias) {
    return $TerminalProfilesTable(attachedDatabase, alias);
  }
}

class TerminalProfileRow extends DataClass implements Insertable<TerminalProfileRow> {
  final String id;
  final String name;

  /// JSON-encoded profile options.
  final String config;
  const TerminalProfileRow({required this.id, required this.name, required this.config});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['config'] = Variable<String>(config);
    return map;
  }

  TerminalProfilesCompanion toCompanion(bool nullToAbsent) {
    return TerminalProfilesCompanion(id: Value(id), name: Value(name), config: Value(config));
  }

  factory TerminalProfileRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TerminalProfileRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      config: serializer.fromJson<String>(json['config']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'config': serializer.toJson<String>(config),
    };
  }

  TerminalProfileRow copyWith({String? id, String? name, String? config}) =>
      TerminalProfileRow(id: id ?? this.id, name: name ?? this.name, config: config ?? this.config);
  TerminalProfileRow copyWithCompanion(TerminalProfilesCompanion data) {
    return TerminalProfileRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      config: data.config.present ? data.config.value : this.config,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TerminalProfileRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('config: $config')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, config);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TerminalProfileRow && other.id == this.id && other.name == this.name && other.config == this.config);
}

class TerminalProfilesCompanion extends UpdateCompanion<TerminalProfileRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> config;
  final Value<int> rowid;
  const TerminalProfilesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.config = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TerminalProfilesCompanion.insert({
    required String id,
    required String name,
    required String config,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       config = Value(config);
  static Insertable<TerminalProfileRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? config,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (config != null) 'config': config,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TerminalProfilesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? config,
    Value<int>? rowid,
  }) {
    return TerminalProfilesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      config: config ?? this.config,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (config.present) {
      map['config'] = Variable<String>(config.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TerminalProfilesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('config: $config, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ConnectionsTable extends Connections with TableInfo<$ConnectionsTable, ConnectionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ConnectionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(minTextLength: 1, maxTextLength: 200),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hostMeta = const VerificationMeta('host');
  @override
  late final GeneratedColumn<String> host = GeneratedColumn<String>(
    'host',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(minTextLength: 1, maxTextLength: 255),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _portMeta = const VerificationMeta('port');
  @override
  late final GeneratedColumn<int> port = GeneratedColumn<int>(
    'port',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(22),
  );
  static const VerificationMeta _usernameMeta = const VerificationMeta('username');
  @override
  late final GeneratedColumn<String> username = GeneratedColumn<String>(
    'username',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta('description');
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _groupIdMeta = const VerificationMeta('groupId');
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES connection_groups (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _authMethodMeta = const VerificationMeta('authMethod');
  @override
  late final GeneratedColumn<String> authMethod = GeneratedColumn<String>(
    'auth_method',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _credentialIdMeta = const VerificationMeta('credentialId');
  @override
  late final GeneratedColumn<String> credentialId = GeneratedColumn<String>(
    'credential_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES credentials (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _keyIdMeta = const VerificationMeta('keyId');
  @override
  late final GeneratedColumn<String> keyId = GeneratedColumn<String>(
    'key_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES ssh_keys (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _terminalProfileIdMeta = const VerificationMeta('terminalProfileId');
  @override
  late final GeneratedColumn<String> terminalProfileId = GeneratedColumn<String>(
    'terminal_profile_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES terminal_profiles (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _startupCommandMeta = const VerificationMeta('startupCommand');
  @override
  late final GeneratedColumn<String> startupCommand = GeneratedColumn<String>(
    'startup_command',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _connectTimeoutSecondsMeta = const VerificationMeta('connectTimeoutSeconds');
  @override
  late final GeneratedColumn<int> connectTimeoutSeconds = GeneratedColumn<int>(
    'connect_timeout_seconds',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(15),
  );
  static const VerificationMeta _keepAliveSecondsMeta = const VerificationMeta('keepAliveSeconds');
  @override
  late final GeneratedColumn<int> keepAliveSeconds = GeneratedColumn<int>(
    'keep_alive_seconds',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(30),
  );
  static const VerificationMeta _compressionMeta = const VerificationMeta('compression');
  @override
  late final GeneratedColumn<bool> compression = GeneratedColumn<bool>(
    'compression',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("compression" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _jumpHostIdMeta = const VerificationMeta('jumpHostId');
  @override
  late final GeneratedColumn<String> jumpHostId = GeneratedColumn<String>(
    'jump_host_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES connections (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _proxyJumpMeta = const VerificationMeta('proxyJump');
  @override
  late final GeneratedColumn<String> proxyJump = GeneratedColumn<String>(
    'proxy_jump',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _environmentMeta = const VerificationMeta('environment');
  @override
  late final GeneratedColumn<String> environment = GeneratedColumn<String>(
    'environment',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('none'),
  );
  static const VerificationMeta _metadataMeta = const VerificationMeta('metadata');
  @override
  late final GeneratedColumn<String> metadata = GeneratedColumn<String>(
    'metadata',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _favoriteMeta = const VerificationMeta('favorite');
  @override
  late final GeneratedColumn<bool> favorite = GeneratedColumn<bool>(
    'favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("favorite" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta('sortOrder');
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastConnectedAtMeta = const VerificationMeta('lastConnectedAt');
  @override
  late final GeneratedColumn<DateTime> lastConnectedAt = GeneratedColumn<DateTime>(
    'last_connected_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _connectCountMeta = const VerificationMeta('connectCount');
  @override
  late final GeneratedColumn<int> connectCount = GeneratedColumn<int>(
    'connect_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    host,
    port,
    username,
    description,
    groupId,
    tags,
    authMethod,
    credentialId,
    keyId,
    terminalProfileId,
    startupCommand,
    connectTimeoutSeconds,
    keepAliveSeconds,
    compression,
    jumpHostId,
    proxyJump,
    environment,
    metadata,
    favorite,
    sortOrder,
    createdAt,
    updatedAt,
    lastConnectedAt,
    connectCount,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'connections';
  @override
  VerificationContext validateIntegrity(Insertable<ConnectionRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(_nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('host')) {
      context.handle(_hostMeta, host.isAcceptableOrUnknown(data['host']!, _hostMeta));
    } else if (isInserting) {
      context.missing(_hostMeta);
    }
    if (data.containsKey('port')) {
      context.handle(_portMeta, port.isAcceptableOrUnknown(data['port']!, _portMeta));
    }
    if (data.containsKey('username')) {
      context.handle(_usernameMeta, username.isAcceptableOrUnknown(data['username']!, _usernameMeta));
    }
    if (data.containsKey('description')) {
      context.handle(_descriptionMeta, description.isAcceptableOrUnknown(data['description']!, _descriptionMeta));
    }
    if (data.containsKey('group_id')) {
      context.handle(_groupIdMeta, groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta));
    }
    if (data.containsKey('tags')) {
      context.handle(_tagsMeta, tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta));
    }
    if (data.containsKey('auth_method')) {
      context.handle(_authMethodMeta, authMethod.isAcceptableOrUnknown(data['auth_method']!, _authMethodMeta));
    } else if (isInserting) {
      context.missing(_authMethodMeta);
    }
    if (data.containsKey('credential_id')) {
      context.handle(_credentialIdMeta, credentialId.isAcceptableOrUnknown(data['credential_id']!, _credentialIdMeta));
    }
    if (data.containsKey('key_id')) {
      context.handle(_keyIdMeta, keyId.isAcceptableOrUnknown(data['key_id']!, _keyIdMeta));
    }
    if (data.containsKey('terminal_profile_id')) {
      context.handle(
        _terminalProfileIdMeta,
        terminalProfileId.isAcceptableOrUnknown(data['terminal_profile_id']!, _terminalProfileIdMeta),
      );
    }
    if (data.containsKey('startup_command')) {
      context.handle(
        _startupCommandMeta,
        startupCommand.isAcceptableOrUnknown(data['startup_command']!, _startupCommandMeta),
      );
    }
    if (data.containsKey('connect_timeout_seconds')) {
      context.handle(
        _connectTimeoutSecondsMeta,
        connectTimeoutSeconds.isAcceptableOrUnknown(data['connect_timeout_seconds']!, _connectTimeoutSecondsMeta),
      );
    }
    if (data.containsKey('keep_alive_seconds')) {
      context.handle(
        _keepAliveSecondsMeta,
        keepAliveSeconds.isAcceptableOrUnknown(data['keep_alive_seconds']!, _keepAliveSecondsMeta),
      );
    }
    if (data.containsKey('compression')) {
      context.handle(_compressionMeta, compression.isAcceptableOrUnknown(data['compression']!, _compressionMeta));
    }
    if (data.containsKey('jump_host_id')) {
      context.handle(_jumpHostIdMeta, jumpHostId.isAcceptableOrUnknown(data['jump_host_id']!, _jumpHostIdMeta));
    }
    if (data.containsKey('proxy_jump')) {
      context.handle(_proxyJumpMeta, proxyJump.isAcceptableOrUnknown(data['proxy_jump']!, _proxyJumpMeta));
    }
    if (data.containsKey('environment')) {
      context.handle(_environmentMeta, environment.isAcceptableOrUnknown(data['environment']!, _environmentMeta));
    }
    if (data.containsKey('metadata')) {
      context.handle(_metadataMeta, metadata.isAcceptableOrUnknown(data['metadata']!, _metadataMeta));
    }
    if (data.containsKey('favorite')) {
      context.handle(_favoriteMeta, favorite.isAcceptableOrUnknown(data['favorite']!, _favoriteMeta));
    }
    if (data.containsKey('sort_order')) {
      context.handle(_sortOrderMeta, sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta, updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('last_connected_at')) {
      context.handle(
        _lastConnectedAtMeta,
        lastConnectedAt.isAcceptableOrUnknown(data['last_connected_at']!, _lastConnectedAtMeta),
      );
    }
    if (data.containsKey('connect_count')) {
      context.handle(_connectCountMeta, connectCount.isAcceptableOrUnknown(data['connect_count']!, _connectCountMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ConnectionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ConnectionRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      host: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}host'])!,
      port: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}port'])!,
      username: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}username'])!,
      description: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}description'])!,
      groupId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}group_id']),
      tags: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}tags'])!,
      authMethod: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}auth_method'])!,
      credentialId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}credential_id']),
      keyId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key_id']),
      terminalProfileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}terminal_profile_id'],
      ),
      startupCommand: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}startup_command'],
      )!,
      connectTimeoutSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}connect_timeout_seconds'],
      )!,
      keepAliveSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}keep_alive_seconds'],
      )!,
      compression: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}compression'])!,
      jumpHostId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}jump_host_id']),
      proxyJump: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}proxy_jump'])!,
      environment: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}environment'])!,
      metadata: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}metadata'])!,
      favorite: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}favorite'])!,
      sortOrder: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}sort_order'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
      lastConnectedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_connected_at'],
      ),
      connectCount: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}connect_count'])!,
    );
  }

  @override
  $ConnectionsTable createAlias(String alias) {
    return $ConnectionsTable(attachedDatabase, alias);
  }
}

class ConnectionRow extends DataClass implements Insertable<ConnectionRow> {
  final String id;
  final String name;
  final String host;
  final int port;
  final String username;
  final String description;
  final String? groupId;

  /// JSON array of strings.
  final String tags;
  final String authMethod;
  final String? credentialId;
  final String? keyId;
  final String? terminalProfileId;
  final String startupCommand;
  final int connectTimeoutSeconds;
  final int keepAliveSeconds;
  final bool compression;
  final String? jumpHostId;
  final String proxyJump;
  final String environment;

  /// JSON object of string → string.
  final String metadata;
  final bool favorite;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastConnectedAt;
  final int connectCount;
  const ConnectionRow({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    required this.username,
    required this.description,
    this.groupId,
    required this.tags,
    required this.authMethod,
    this.credentialId,
    this.keyId,
    this.terminalProfileId,
    required this.startupCommand,
    required this.connectTimeoutSeconds,
    required this.keepAliveSeconds,
    required this.compression,
    this.jumpHostId,
    required this.proxyJump,
    required this.environment,
    required this.metadata,
    required this.favorite,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.lastConnectedAt,
    required this.connectCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['host'] = Variable<String>(host);
    map['port'] = Variable<int>(port);
    map['username'] = Variable<String>(username);
    map['description'] = Variable<String>(description);
    if (!nullToAbsent || groupId != null) {
      map['group_id'] = Variable<String>(groupId);
    }
    map['tags'] = Variable<String>(tags);
    map['auth_method'] = Variable<String>(authMethod);
    if (!nullToAbsent || credentialId != null) {
      map['credential_id'] = Variable<String>(credentialId);
    }
    if (!nullToAbsent || keyId != null) {
      map['key_id'] = Variable<String>(keyId);
    }
    if (!nullToAbsent || terminalProfileId != null) {
      map['terminal_profile_id'] = Variable<String>(terminalProfileId);
    }
    map['startup_command'] = Variable<String>(startupCommand);
    map['connect_timeout_seconds'] = Variable<int>(connectTimeoutSeconds);
    map['keep_alive_seconds'] = Variable<int>(keepAliveSeconds);
    map['compression'] = Variable<bool>(compression);
    if (!nullToAbsent || jumpHostId != null) {
      map['jump_host_id'] = Variable<String>(jumpHostId);
    }
    map['proxy_jump'] = Variable<String>(proxyJump);
    map['environment'] = Variable<String>(environment);
    map['metadata'] = Variable<String>(metadata);
    map['favorite'] = Variable<bool>(favorite);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || lastConnectedAt != null) {
      map['last_connected_at'] = Variable<DateTime>(lastConnectedAt);
    }
    map['connect_count'] = Variable<int>(connectCount);
    return map;
  }

  ConnectionsCompanion toCompanion(bool nullToAbsent) {
    return ConnectionsCompanion(
      id: Value(id),
      name: Value(name),
      host: Value(host),
      port: Value(port),
      username: Value(username),
      description: Value(description),
      groupId: groupId == null && nullToAbsent ? const Value.absent() : Value(groupId),
      tags: Value(tags),
      authMethod: Value(authMethod),
      credentialId: credentialId == null && nullToAbsent ? const Value.absent() : Value(credentialId),
      keyId: keyId == null && nullToAbsent ? const Value.absent() : Value(keyId),
      terminalProfileId: terminalProfileId == null && nullToAbsent ? const Value.absent() : Value(terminalProfileId),
      startupCommand: Value(startupCommand),
      connectTimeoutSeconds: Value(connectTimeoutSeconds),
      keepAliveSeconds: Value(keepAliveSeconds),
      compression: Value(compression),
      jumpHostId: jumpHostId == null && nullToAbsent ? const Value.absent() : Value(jumpHostId),
      proxyJump: Value(proxyJump),
      environment: Value(environment),
      metadata: Value(metadata),
      favorite: Value(favorite),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      lastConnectedAt: lastConnectedAt == null && nullToAbsent ? const Value.absent() : Value(lastConnectedAt),
      connectCount: Value(connectCount),
    );
  }

  factory ConnectionRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ConnectionRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      host: serializer.fromJson<String>(json['host']),
      port: serializer.fromJson<int>(json['port']),
      username: serializer.fromJson<String>(json['username']),
      description: serializer.fromJson<String>(json['description']),
      groupId: serializer.fromJson<String?>(json['groupId']),
      tags: serializer.fromJson<String>(json['tags']),
      authMethod: serializer.fromJson<String>(json['authMethod']),
      credentialId: serializer.fromJson<String?>(json['credentialId']),
      keyId: serializer.fromJson<String?>(json['keyId']),
      terminalProfileId: serializer.fromJson<String?>(json['terminalProfileId']),
      startupCommand: serializer.fromJson<String>(json['startupCommand']),
      connectTimeoutSeconds: serializer.fromJson<int>(json['connectTimeoutSeconds']),
      keepAliveSeconds: serializer.fromJson<int>(json['keepAliveSeconds']),
      compression: serializer.fromJson<bool>(json['compression']),
      jumpHostId: serializer.fromJson<String?>(json['jumpHostId']),
      proxyJump: serializer.fromJson<String>(json['proxyJump']),
      environment: serializer.fromJson<String>(json['environment']),
      metadata: serializer.fromJson<String>(json['metadata']),
      favorite: serializer.fromJson<bool>(json['favorite']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      lastConnectedAt: serializer.fromJson<DateTime?>(json['lastConnectedAt']),
      connectCount: serializer.fromJson<int>(json['connectCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'host': serializer.toJson<String>(host),
      'port': serializer.toJson<int>(port),
      'username': serializer.toJson<String>(username),
      'description': serializer.toJson<String>(description),
      'groupId': serializer.toJson<String?>(groupId),
      'tags': serializer.toJson<String>(tags),
      'authMethod': serializer.toJson<String>(authMethod),
      'credentialId': serializer.toJson<String?>(credentialId),
      'keyId': serializer.toJson<String?>(keyId),
      'terminalProfileId': serializer.toJson<String?>(terminalProfileId),
      'startupCommand': serializer.toJson<String>(startupCommand),
      'connectTimeoutSeconds': serializer.toJson<int>(connectTimeoutSeconds),
      'keepAliveSeconds': serializer.toJson<int>(keepAliveSeconds),
      'compression': serializer.toJson<bool>(compression),
      'jumpHostId': serializer.toJson<String?>(jumpHostId),
      'proxyJump': serializer.toJson<String>(proxyJump),
      'environment': serializer.toJson<String>(environment),
      'metadata': serializer.toJson<String>(metadata),
      'favorite': serializer.toJson<bool>(favorite),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'lastConnectedAt': serializer.toJson<DateTime?>(lastConnectedAt),
      'connectCount': serializer.toJson<int>(connectCount),
    };
  }

  ConnectionRow copyWith({
    String? id,
    String? name,
    String? host,
    int? port,
    String? username,
    String? description,
    Value<String?> groupId = const Value.absent(),
    String? tags,
    String? authMethod,
    Value<String?> credentialId = const Value.absent(),
    Value<String?> keyId = const Value.absent(),
    Value<String?> terminalProfileId = const Value.absent(),
    String? startupCommand,
    int? connectTimeoutSeconds,
    int? keepAliveSeconds,
    bool? compression,
    Value<String?> jumpHostId = const Value.absent(),
    String? proxyJump,
    String? environment,
    String? metadata,
    bool? favorite,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> lastConnectedAt = const Value.absent(),
    int? connectCount,
  }) => ConnectionRow(
    id: id ?? this.id,
    name: name ?? this.name,
    host: host ?? this.host,
    port: port ?? this.port,
    username: username ?? this.username,
    description: description ?? this.description,
    groupId: groupId.present ? groupId.value : this.groupId,
    tags: tags ?? this.tags,
    authMethod: authMethod ?? this.authMethod,
    credentialId: credentialId.present ? credentialId.value : this.credentialId,
    keyId: keyId.present ? keyId.value : this.keyId,
    terminalProfileId: terminalProfileId.present ? terminalProfileId.value : this.terminalProfileId,
    startupCommand: startupCommand ?? this.startupCommand,
    connectTimeoutSeconds: connectTimeoutSeconds ?? this.connectTimeoutSeconds,
    keepAliveSeconds: keepAliveSeconds ?? this.keepAliveSeconds,
    compression: compression ?? this.compression,
    jumpHostId: jumpHostId.present ? jumpHostId.value : this.jumpHostId,
    proxyJump: proxyJump ?? this.proxyJump,
    environment: environment ?? this.environment,
    metadata: metadata ?? this.metadata,
    favorite: favorite ?? this.favorite,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastConnectedAt: lastConnectedAt.present ? lastConnectedAt.value : this.lastConnectedAt,
    connectCount: connectCount ?? this.connectCount,
  );
  ConnectionRow copyWithCompanion(ConnectionsCompanion data) {
    return ConnectionRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      host: data.host.present ? data.host.value : this.host,
      port: data.port.present ? data.port.value : this.port,
      username: data.username.present ? data.username.value : this.username,
      description: data.description.present ? data.description.value : this.description,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      tags: data.tags.present ? data.tags.value : this.tags,
      authMethod: data.authMethod.present ? data.authMethod.value : this.authMethod,
      credentialId: data.credentialId.present ? data.credentialId.value : this.credentialId,
      keyId: data.keyId.present ? data.keyId.value : this.keyId,
      terminalProfileId: data.terminalProfileId.present ? data.terminalProfileId.value : this.terminalProfileId,
      startupCommand: data.startupCommand.present ? data.startupCommand.value : this.startupCommand,
      connectTimeoutSeconds: data.connectTimeoutSeconds.present
          ? data.connectTimeoutSeconds.value
          : this.connectTimeoutSeconds,
      keepAliveSeconds: data.keepAliveSeconds.present ? data.keepAliveSeconds.value : this.keepAliveSeconds,
      compression: data.compression.present ? data.compression.value : this.compression,
      jumpHostId: data.jumpHostId.present ? data.jumpHostId.value : this.jumpHostId,
      proxyJump: data.proxyJump.present ? data.proxyJump.value : this.proxyJump,
      environment: data.environment.present ? data.environment.value : this.environment,
      metadata: data.metadata.present ? data.metadata.value : this.metadata,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      lastConnectedAt: data.lastConnectedAt.present ? data.lastConnectedAt.value : this.lastConnectedAt,
      connectCount: data.connectCount.present ? data.connectCount.value : this.connectCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ConnectionRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('username: $username, ')
          ..write('description: $description, ')
          ..write('groupId: $groupId, ')
          ..write('tags: $tags, ')
          ..write('authMethod: $authMethod, ')
          ..write('credentialId: $credentialId, ')
          ..write('keyId: $keyId, ')
          ..write('terminalProfileId: $terminalProfileId, ')
          ..write('startupCommand: $startupCommand, ')
          ..write('connectTimeoutSeconds: $connectTimeoutSeconds, ')
          ..write('keepAliveSeconds: $keepAliveSeconds, ')
          ..write('compression: $compression, ')
          ..write('jumpHostId: $jumpHostId, ')
          ..write('proxyJump: $proxyJump, ')
          ..write('environment: $environment, ')
          ..write('metadata: $metadata, ')
          ..write('favorite: $favorite, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastConnectedAt: $lastConnectedAt, ')
          ..write('connectCount: $connectCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    name,
    host,
    port,
    username,
    description,
    groupId,
    tags,
    authMethod,
    credentialId,
    keyId,
    terminalProfileId,
    startupCommand,
    connectTimeoutSeconds,
    keepAliveSeconds,
    compression,
    jumpHostId,
    proxyJump,
    environment,
    metadata,
    favorite,
    sortOrder,
    createdAt,
    updatedAt,
    lastConnectedAt,
    connectCount,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ConnectionRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.host == this.host &&
          other.port == this.port &&
          other.username == this.username &&
          other.description == this.description &&
          other.groupId == this.groupId &&
          other.tags == this.tags &&
          other.authMethod == this.authMethod &&
          other.credentialId == this.credentialId &&
          other.keyId == this.keyId &&
          other.terminalProfileId == this.terminalProfileId &&
          other.startupCommand == this.startupCommand &&
          other.connectTimeoutSeconds == this.connectTimeoutSeconds &&
          other.keepAliveSeconds == this.keepAliveSeconds &&
          other.compression == this.compression &&
          other.jumpHostId == this.jumpHostId &&
          other.proxyJump == this.proxyJump &&
          other.environment == this.environment &&
          other.metadata == this.metadata &&
          other.favorite == this.favorite &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.lastConnectedAt == this.lastConnectedAt &&
          other.connectCount == this.connectCount);
}

class ConnectionsCompanion extends UpdateCompanion<ConnectionRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> host;
  final Value<int> port;
  final Value<String> username;
  final Value<String> description;
  final Value<String?> groupId;
  final Value<String> tags;
  final Value<String> authMethod;
  final Value<String?> credentialId;
  final Value<String?> keyId;
  final Value<String?> terminalProfileId;
  final Value<String> startupCommand;
  final Value<int> connectTimeoutSeconds;
  final Value<int> keepAliveSeconds;
  final Value<bool> compression;
  final Value<String?> jumpHostId;
  final Value<String> proxyJump;
  final Value<String> environment;
  final Value<String> metadata;
  final Value<bool> favorite;
  final Value<int> sortOrder;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> lastConnectedAt;
  final Value<int> connectCount;
  final Value<int> rowid;
  const ConnectionsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.host = const Value.absent(),
    this.port = const Value.absent(),
    this.username = const Value.absent(),
    this.description = const Value.absent(),
    this.groupId = const Value.absent(),
    this.tags = const Value.absent(),
    this.authMethod = const Value.absent(),
    this.credentialId = const Value.absent(),
    this.keyId = const Value.absent(),
    this.terminalProfileId = const Value.absent(),
    this.startupCommand = const Value.absent(),
    this.connectTimeoutSeconds = const Value.absent(),
    this.keepAliveSeconds = const Value.absent(),
    this.compression = const Value.absent(),
    this.jumpHostId = const Value.absent(),
    this.proxyJump = const Value.absent(),
    this.environment = const Value.absent(),
    this.metadata = const Value.absent(),
    this.favorite = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.lastConnectedAt = const Value.absent(),
    this.connectCount = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ConnectionsCompanion.insert({
    required String id,
    required String name,
    required String host,
    this.port = const Value.absent(),
    this.username = const Value.absent(),
    this.description = const Value.absent(),
    this.groupId = const Value.absent(),
    this.tags = const Value.absent(),
    required String authMethod,
    this.credentialId = const Value.absent(),
    this.keyId = const Value.absent(),
    this.terminalProfileId = const Value.absent(),
    this.startupCommand = const Value.absent(),
    this.connectTimeoutSeconds = const Value.absent(),
    this.keepAliveSeconds = const Value.absent(),
    this.compression = const Value.absent(),
    this.jumpHostId = const Value.absent(),
    this.proxyJump = const Value.absent(),
    this.environment = const Value.absent(),
    this.metadata = const Value.absent(),
    this.favorite = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.lastConnectedAt = const Value.absent(),
    this.connectCount = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       host = Value(host),
       authMethod = Value(authMethod),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ConnectionRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? host,
    Expression<int>? port,
    Expression<String>? username,
    Expression<String>? description,
    Expression<String>? groupId,
    Expression<String>? tags,
    Expression<String>? authMethod,
    Expression<String>? credentialId,
    Expression<String>? keyId,
    Expression<String>? terminalProfileId,
    Expression<String>? startupCommand,
    Expression<int>? connectTimeoutSeconds,
    Expression<int>? keepAliveSeconds,
    Expression<bool>? compression,
    Expression<String>? jumpHostId,
    Expression<String>? proxyJump,
    Expression<String>? environment,
    Expression<String>? metadata,
    Expression<bool>? favorite,
    Expression<int>? sortOrder,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? lastConnectedAt,
    Expression<int>? connectCount,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (host != null) 'host': host,
      if (port != null) 'port': port,
      if (username != null) 'username': username,
      if (description != null) 'description': description,
      if (groupId != null) 'group_id': groupId,
      if (tags != null) 'tags': tags,
      if (authMethod != null) 'auth_method': authMethod,
      if (credentialId != null) 'credential_id': credentialId,
      if (keyId != null) 'key_id': keyId,
      if (terminalProfileId != null) 'terminal_profile_id': terminalProfileId,
      if (startupCommand != null) 'startup_command': startupCommand,
      if (connectTimeoutSeconds != null) 'connect_timeout_seconds': connectTimeoutSeconds,
      if (keepAliveSeconds != null) 'keep_alive_seconds': keepAliveSeconds,
      if (compression != null) 'compression': compression,
      if (jumpHostId != null) 'jump_host_id': jumpHostId,
      if (proxyJump != null) 'proxy_jump': proxyJump,
      if (environment != null) 'environment': environment,
      if (metadata != null) 'metadata': metadata,
      if (favorite != null) 'favorite': favorite,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (lastConnectedAt != null) 'last_connected_at': lastConnectedAt,
      if (connectCount != null) 'connect_count': connectCount,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ConnectionsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? host,
    Value<int>? port,
    Value<String>? username,
    Value<String>? description,
    Value<String?>? groupId,
    Value<String>? tags,
    Value<String>? authMethod,
    Value<String?>? credentialId,
    Value<String?>? keyId,
    Value<String?>? terminalProfileId,
    Value<String>? startupCommand,
    Value<int>? connectTimeoutSeconds,
    Value<int>? keepAliveSeconds,
    Value<bool>? compression,
    Value<String?>? jumpHostId,
    Value<String>? proxyJump,
    Value<String>? environment,
    Value<String>? metadata,
    Value<bool>? favorite,
    Value<int>? sortOrder,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? lastConnectedAt,
    Value<int>? connectCount,
    Value<int>? rowid,
  }) {
    return ConnectionsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      description: description ?? this.description,
      groupId: groupId ?? this.groupId,
      tags: tags ?? this.tags,
      authMethod: authMethod ?? this.authMethod,
      credentialId: credentialId ?? this.credentialId,
      keyId: keyId ?? this.keyId,
      terminalProfileId: terminalProfileId ?? this.terminalProfileId,
      startupCommand: startupCommand ?? this.startupCommand,
      connectTimeoutSeconds: connectTimeoutSeconds ?? this.connectTimeoutSeconds,
      keepAliveSeconds: keepAliveSeconds ?? this.keepAliveSeconds,
      compression: compression ?? this.compression,
      jumpHostId: jumpHostId ?? this.jumpHostId,
      proxyJump: proxyJump ?? this.proxyJump,
      environment: environment ?? this.environment,
      metadata: metadata ?? this.metadata,
      favorite: favorite ?? this.favorite,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      connectCount: connectCount ?? this.connectCount,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (host.present) {
      map['host'] = Variable<String>(host.value);
    }
    if (port.present) {
      map['port'] = Variable<int>(port.value);
    }
    if (username.present) {
      map['username'] = Variable<String>(username.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (authMethod.present) {
      map['auth_method'] = Variable<String>(authMethod.value);
    }
    if (credentialId.present) {
      map['credential_id'] = Variable<String>(credentialId.value);
    }
    if (keyId.present) {
      map['key_id'] = Variable<String>(keyId.value);
    }
    if (terminalProfileId.present) {
      map['terminal_profile_id'] = Variable<String>(terminalProfileId.value);
    }
    if (startupCommand.present) {
      map['startup_command'] = Variable<String>(startupCommand.value);
    }
    if (connectTimeoutSeconds.present) {
      map['connect_timeout_seconds'] = Variable<int>(connectTimeoutSeconds.value);
    }
    if (keepAliveSeconds.present) {
      map['keep_alive_seconds'] = Variable<int>(keepAliveSeconds.value);
    }
    if (compression.present) {
      map['compression'] = Variable<bool>(compression.value);
    }
    if (jumpHostId.present) {
      map['jump_host_id'] = Variable<String>(jumpHostId.value);
    }
    if (proxyJump.present) {
      map['proxy_jump'] = Variable<String>(proxyJump.value);
    }
    if (environment.present) {
      map['environment'] = Variable<String>(environment.value);
    }
    if (metadata.present) {
      map['metadata'] = Variable<String>(metadata.value);
    }
    if (favorite.present) {
      map['favorite'] = Variable<bool>(favorite.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (lastConnectedAt.present) {
      map['last_connected_at'] = Variable<DateTime>(lastConnectedAt.value);
    }
    if (connectCount.present) {
      map['connect_count'] = Variable<int>(connectCount.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ConnectionsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('username: $username, ')
          ..write('description: $description, ')
          ..write('groupId: $groupId, ')
          ..write('tags: $tags, ')
          ..write('authMethod: $authMethod, ')
          ..write('credentialId: $credentialId, ')
          ..write('keyId: $keyId, ')
          ..write('terminalProfileId: $terminalProfileId, ')
          ..write('startupCommand: $startupCommand, ')
          ..write('connectTimeoutSeconds: $connectTimeoutSeconds, ')
          ..write('keepAliveSeconds: $keepAliveSeconds, ')
          ..write('compression: $compression, ')
          ..write('jumpHostId: $jumpHostId, ')
          ..write('proxyJump: $proxyJump, ')
          ..write('environment: $environment, ')
          ..write('metadata: $metadata, ')
          ..write('favorite: $favorite, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastConnectedAt: $lastConnectedAt, ')
          ..write('connectCount: $connectCount, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $KnownHostsTable extends KnownHosts with TableInfo<$KnownHostsTable, KnownHostRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $KnownHostsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hostPatternMeta = const VerificationMeta('hostPattern');
  @override
  late final GeneratedColumn<String> hostPattern = GeneratedColumn<String>(
    'host_pattern',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _keyTypeMeta = const VerificationMeta('keyType');
  @override
  late final GeneratedColumn<String> keyType = GeneratedColumn<String>(
    'key_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fingerprintMeta = const VerificationMeta('fingerprint');
  @override
  late final GeneratedColumn<String> fingerprint = GeneratedColumn<String>(
    'fingerprint',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _publicKeyBase64Meta = const VerificationMeta('publicKeyBase64');
  @override
  late final GeneratedColumn<String> publicKeyBase64 = GeneratedColumn<String>(
    'public_key_base64',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _commentMeta = const VerificationMeta('comment');
  @override
  late final GeneratedColumn<String> comment = GeneratedColumn<String>(
    'comment',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('user'),
  );
  static const VerificationMeta _revokedMeta = const VerificationMeta('revoked');
  @override
  late final GeneratedColumn<bool> revoked = GeneratedColumn<bool>(
    'revoked',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("revoked" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastSeenAtMeta = const VerificationMeta('lastSeenAt');
  @override
  late final GeneratedColumn<DateTime> lastSeenAt = GeneratedColumn<DateTime>(
    'last_seen_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hostPattern,
    keyType,
    fingerprint,
    publicKeyBase64,
    comment,
    source,
    revoked,
    createdAt,
    lastSeenAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'known_hosts';
  @override
  VerificationContext validateIntegrity(Insertable<KnownHostRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('host_pattern')) {
      context.handle(_hostPatternMeta, hostPattern.isAcceptableOrUnknown(data['host_pattern']!, _hostPatternMeta));
    } else if (isInserting) {
      context.missing(_hostPatternMeta);
    }
    if (data.containsKey('key_type')) {
      context.handle(_keyTypeMeta, keyType.isAcceptableOrUnknown(data['key_type']!, _keyTypeMeta));
    } else if (isInserting) {
      context.missing(_keyTypeMeta);
    }
    if (data.containsKey('fingerprint')) {
      context.handle(_fingerprintMeta, fingerprint.isAcceptableOrUnknown(data['fingerprint']!, _fingerprintMeta));
    } else if (isInserting) {
      context.missing(_fingerprintMeta);
    }
    if (data.containsKey('public_key_base64')) {
      context.handle(
        _publicKeyBase64Meta,
        publicKeyBase64.isAcceptableOrUnknown(data['public_key_base64']!, _publicKeyBase64Meta),
      );
    }
    if (data.containsKey('comment')) {
      context.handle(_commentMeta, comment.isAcceptableOrUnknown(data['comment']!, _commentMeta));
    }
    if (data.containsKey('source')) {
      context.handle(_sourceMeta, source.isAcceptableOrUnknown(data['source']!, _sourceMeta));
    }
    if (data.containsKey('revoked')) {
      context.handle(_revokedMeta, revoked.isAcceptableOrUnknown(data['revoked']!, _revokedMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('last_seen_at')) {
      context.handle(_lastSeenAtMeta, lastSeenAt.isAcceptableOrUnknown(data['last_seen_at']!, _lastSeenAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  KnownHostRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return KnownHostRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hostPattern: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}host_pattern'])!,
      keyType: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key_type'])!,
      fingerprint: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}fingerprint'])!,
      publicKeyBase64: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}public_key_base64'],
      ),
      comment: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}comment'])!,
      source: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}source'])!,
      revoked: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}revoked'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      lastSeenAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}last_seen_at']),
    );
  }

  @override
  $KnownHostsTable createAlias(String alias) {
    return $KnownHostsTable(attachedDatabase, alias);
  }
}

class KnownHostRow extends DataClass implements Insertable<KnownHostRow> {
  final String id;
  final String hostPattern;
  final String keyType;
  final String fingerprint;
  final String? publicKeyBase64;
  final String comment;
  final String source;
  final bool revoked;
  final DateTime createdAt;
  final DateTime? lastSeenAt;
  const KnownHostRow({
    required this.id,
    required this.hostPattern,
    required this.keyType,
    required this.fingerprint,
    this.publicKeyBase64,
    required this.comment,
    required this.source,
    required this.revoked,
    required this.createdAt,
    this.lastSeenAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['host_pattern'] = Variable<String>(hostPattern);
    map['key_type'] = Variable<String>(keyType);
    map['fingerprint'] = Variable<String>(fingerprint);
    if (!nullToAbsent || publicKeyBase64 != null) {
      map['public_key_base64'] = Variable<String>(publicKeyBase64);
    }
    map['comment'] = Variable<String>(comment);
    map['source'] = Variable<String>(source);
    map['revoked'] = Variable<bool>(revoked);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || lastSeenAt != null) {
      map['last_seen_at'] = Variable<DateTime>(lastSeenAt);
    }
    return map;
  }

  KnownHostsCompanion toCompanion(bool nullToAbsent) {
    return KnownHostsCompanion(
      id: Value(id),
      hostPattern: Value(hostPattern),
      keyType: Value(keyType),
      fingerprint: Value(fingerprint),
      publicKeyBase64: publicKeyBase64 == null && nullToAbsent ? const Value.absent() : Value(publicKeyBase64),
      comment: Value(comment),
      source: Value(source),
      revoked: Value(revoked),
      createdAt: Value(createdAt),
      lastSeenAt: lastSeenAt == null && nullToAbsent ? const Value.absent() : Value(lastSeenAt),
    );
  }

  factory KnownHostRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return KnownHostRow(
      id: serializer.fromJson<String>(json['id']),
      hostPattern: serializer.fromJson<String>(json['hostPattern']),
      keyType: serializer.fromJson<String>(json['keyType']),
      fingerprint: serializer.fromJson<String>(json['fingerprint']),
      publicKeyBase64: serializer.fromJson<String?>(json['publicKeyBase64']),
      comment: serializer.fromJson<String>(json['comment']),
      source: serializer.fromJson<String>(json['source']),
      revoked: serializer.fromJson<bool>(json['revoked']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      lastSeenAt: serializer.fromJson<DateTime?>(json['lastSeenAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hostPattern': serializer.toJson<String>(hostPattern),
      'keyType': serializer.toJson<String>(keyType),
      'fingerprint': serializer.toJson<String>(fingerprint),
      'publicKeyBase64': serializer.toJson<String?>(publicKeyBase64),
      'comment': serializer.toJson<String>(comment),
      'source': serializer.toJson<String>(source),
      'revoked': serializer.toJson<bool>(revoked),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'lastSeenAt': serializer.toJson<DateTime?>(lastSeenAt),
    };
  }

  KnownHostRow copyWith({
    String? id,
    String? hostPattern,
    String? keyType,
    String? fingerprint,
    Value<String?> publicKeyBase64 = const Value.absent(),
    String? comment,
    String? source,
    bool? revoked,
    DateTime? createdAt,
    Value<DateTime?> lastSeenAt = const Value.absent(),
  }) => KnownHostRow(
    id: id ?? this.id,
    hostPattern: hostPattern ?? this.hostPattern,
    keyType: keyType ?? this.keyType,
    fingerprint: fingerprint ?? this.fingerprint,
    publicKeyBase64: publicKeyBase64.present ? publicKeyBase64.value : this.publicKeyBase64,
    comment: comment ?? this.comment,
    source: source ?? this.source,
    revoked: revoked ?? this.revoked,
    createdAt: createdAt ?? this.createdAt,
    lastSeenAt: lastSeenAt.present ? lastSeenAt.value : this.lastSeenAt,
  );
  KnownHostRow copyWithCompanion(KnownHostsCompanion data) {
    return KnownHostRow(
      id: data.id.present ? data.id.value : this.id,
      hostPattern: data.hostPattern.present ? data.hostPattern.value : this.hostPattern,
      keyType: data.keyType.present ? data.keyType.value : this.keyType,
      fingerprint: data.fingerprint.present ? data.fingerprint.value : this.fingerprint,
      publicKeyBase64: data.publicKeyBase64.present ? data.publicKeyBase64.value : this.publicKeyBase64,
      comment: data.comment.present ? data.comment.value : this.comment,
      source: data.source.present ? data.source.value : this.source,
      revoked: data.revoked.present ? data.revoked.value : this.revoked,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      lastSeenAt: data.lastSeenAt.present ? data.lastSeenAt.value : this.lastSeenAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('KnownHostRow(')
          ..write('id: $id, ')
          ..write('hostPattern: $hostPattern, ')
          ..write('keyType: $keyType, ')
          ..write('fingerprint: $fingerprint, ')
          ..write('publicKeyBase64: $publicKeyBase64, ')
          ..write('comment: $comment, ')
          ..write('source: $source, ')
          ..write('revoked: $revoked, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastSeenAt: $lastSeenAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    hostPattern,
    keyType,
    fingerprint,
    publicKeyBase64,
    comment,
    source,
    revoked,
    createdAt,
    lastSeenAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is KnownHostRow &&
          other.id == this.id &&
          other.hostPattern == this.hostPattern &&
          other.keyType == this.keyType &&
          other.fingerprint == this.fingerprint &&
          other.publicKeyBase64 == this.publicKeyBase64 &&
          other.comment == this.comment &&
          other.source == this.source &&
          other.revoked == this.revoked &&
          other.createdAt == this.createdAt &&
          other.lastSeenAt == this.lastSeenAt);
}

class KnownHostsCompanion extends UpdateCompanion<KnownHostRow> {
  final Value<String> id;
  final Value<String> hostPattern;
  final Value<String> keyType;
  final Value<String> fingerprint;
  final Value<String?> publicKeyBase64;
  final Value<String> comment;
  final Value<String> source;
  final Value<bool> revoked;
  final Value<DateTime> createdAt;
  final Value<DateTime?> lastSeenAt;
  final Value<int> rowid;
  const KnownHostsCompanion({
    this.id = const Value.absent(),
    this.hostPattern = const Value.absent(),
    this.keyType = const Value.absent(),
    this.fingerprint = const Value.absent(),
    this.publicKeyBase64 = const Value.absent(),
    this.comment = const Value.absent(),
    this.source = const Value.absent(),
    this.revoked = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.lastSeenAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  KnownHostsCompanion.insert({
    required String id,
    required String hostPattern,
    required String keyType,
    required String fingerprint,
    this.publicKeyBase64 = const Value.absent(),
    this.comment = const Value.absent(),
    this.source = const Value.absent(),
    this.revoked = const Value.absent(),
    required DateTime createdAt,
    this.lastSeenAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       hostPattern = Value(hostPattern),
       keyType = Value(keyType),
       fingerprint = Value(fingerprint),
       createdAt = Value(createdAt);
  static Insertable<KnownHostRow> custom({
    Expression<String>? id,
    Expression<String>? hostPattern,
    Expression<String>? keyType,
    Expression<String>? fingerprint,
    Expression<String>? publicKeyBase64,
    Expression<String>? comment,
    Expression<String>? source,
    Expression<bool>? revoked,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? lastSeenAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hostPattern != null) 'host_pattern': hostPattern,
      if (keyType != null) 'key_type': keyType,
      if (fingerprint != null) 'fingerprint': fingerprint,
      if (publicKeyBase64 != null) 'public_key_base64': publicKeyBase64,
      if (comment != null) 'comment': comment,
      if (source != null) 'source': source,
      if (revoked != null) 'revoked': revoked,
      if (createdAt != null) 'created_at': createdAt,
      if (lastSeenAt != null) 'last_seen_at': lastSeenAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  KnownHostsCompanion copyWith({
    Value<String>? id,
    Value<String>? hostPattern,
    Value<String>? keyType,
    Value<String>? fingerprint,
    Value<String?>? publicKeyBase64,
    Value<String>? comment,
    Value<String>? source,
    Value<bool>? revoked,
    Value<DateTime>? createdAt,
    Value<DateTime?>? lastSeenAt,
    Value<int>? rowid,
  }) {
    return KnownHostsCompanion(
      id: id ?? this.id,
      hostPattern: hostPattern ?? this.hostPattern,
      keyType: keyType ?? this.keyType,
      fingerprint: fingerprint ?? this.fingerprint,
      publicKeyBase64: publicKeyBase64 ?? this.publicKeyBase64,
      comment: comment ?? this.comment,
      source: source ?? this.source,
      revoked: revoked ?? this.revoked,
      createdAt: createdAt ?? this.createdAt,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hostPattern.present) {
      map['host_pattern'] = Variable<String>(hostPattern.value);
    }
    if (keyType.present) {
      map['key_type'] = Variable<String>(keyType.value);
    }
    if (fingerprint.present) {
      map['fingerprint'] = Variable<String>(fingerprint.value);
    }
    if (publicKeyBase64.present) {
      map['public_key_base64'] = Variable<String>(publicKeyBase64.value);
    }
    if (comment.present) {
      map['comment'] = Variable<String>(comment.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (revoked.present) {
      map['revoked'] = Variable<bool>(revoked.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (lastSeenAt.present) {
      map['last_seen_at'] = Variable<DateTime>(lastSeenAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('KnownHostsCompanion(')
          ..write('id: $id, ')
          ..write('hostPattern: $hostPattern, ')
          ..write('keyType: $keyType, ')
          ..write('fingerprint: $fingerprint, ')
          ..write('publicKeyBase64: $publicKeyBase64, ')
          ..write('comment: $comment, ')
          ..write('source: $source, ')
          ..write('revoked: $revoked, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastSeenAt: $lastSeenAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SessionHistoryTable extends SessionHistory with TableInfo<$SessionHistoryTable, SessionHistoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SessionHistoryTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _connectionIdMeta = const VerificationMeta('connectionId');
  @override
  late final GeneratedColumn<String> connectionId = GeneratedColumn<String>(
    'connection_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES connections (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _hostMeta = const VerificationMeta('host');
  @override
  late final GeneratedColumn<String> host = GeneratedColumn<String>(
    'host',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _portMeta = const VerificationMeta('port');
  @override
  late final GeneratedColumn<int> port = GeneratedColumn<int>(
    'port',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _usernameMeta = const VerificationMeta('username');
  @override
  late final GeneratedColumn<String> username = GeneratedColumn<String>(
    'username',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta('startedAt');
  @override
  late final GeneratedColumn<DateTime> startedAt = GeneratedColumn<DateTime>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endedAtMeta = const VerificationMeta('endedAt');
  @override
  late final GeneratedColumn<DateTime> endedAt = GeneratedColumn<DateTime>(
    'ended_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _outcomeMeta = const VerificationMeta('outcome');
  @override
  late final GeneratedColumn<String> outcome = GeneratedColumn<String>(
    'outcome',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _errorMessageMeta = const VerificationMeta('errorMessage');
  @override
  late final GeneratedColumn<String> errorMessage = GeneratedColumn<String>(
    'error_message',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _latencyMsMeta = const VerificationMeta('latencyMs');
  @override
  late final GeneratedColumn<int> latencyMs = GeneratedColumn<int>(
    'latency_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    connectionId,
    host,
    port,
    username,
    startedAt,
    endedAt,
    outcome,
    errorMessage,
    latencyMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'session_history';
  @override
  VerificationContext validateIntegrity(Insertable<SessionHistoryRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('connection_id')) {
      context.handle(_connectionIdMeta, connectionId.isAcceptableOrUnknown(data['connection_id']!, _connectionIdMeta));
    }
    if (data.containsKey('host')) {
      context.handle(_hostMeta, host.isAcceptableOrUnknown(data['host']!, _hostMeta));
    } else if (isInserting) {
      context.missing(_hostMeta);
    }
    if (data.containsKey('port')) {
      context.handle(_portMeta, port.isAcceptableOrUnknown(data['port']!, _portMeta));
    } else if (isInserting) {
      context.missing(_portMeta);
    }
    if (data.containsKey('username')) {
      context.handle(_usernameMeta, username.isAcceptableOrUnknown(data['username']!, _usernameMeta));
    } else if (isInserting) {
      context.missing(_usernameMeta);
    }
    if (data.containsKey('started_at')) {
      context.handle(_startedAtMeta, startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta));
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('ended_at')) {
      context.handle(_endedAtMeta, endedAt.isAcceptableOrUnknown(data['ended_at']!, _endedAtMeta));
    }
    if (data.containsKey('outcome')) {
      context.handle(_outcomeMeta, outcome.isAcceptableOrUnknown(data['outcome']!, _outcomeMeta));
    } else if (isInserting) {
      context.missing(_outcomeMeta);
    }
    if (data.containsKey('error_message')) {
      context.handle(_errorMessageMeta, errorMessage.isAcceptableOrUnknown(data['error_message']!, _errorMessageMeta));
    }
    if (data.containsKey('latency_ms')) {
      context.handle(_latencyMsMeta, latencyMs.isAcceptableOrUnknown(data['latency_ms']!, _latencyMsMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SessionHistoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SessionHistoryRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      connectionId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}connection_id']),
      host: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}host'])!,
      port: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}port'])!,
      username: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}username'])!,
      startedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}started_at'])!,
      endedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}ended_at']),
      outcome: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}outcome'])!,
      errorMessage: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}error_message']),
      latencyMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}latency_ms']),
    );
  }

  @override
  $SessionHistoryTable createAlias(String alias) {
    return $SessionHistoryTable(attachedDatabase, alias);
  }
}

class SessionHistoryRow extends DataClass implements Insertable<SessionHistoryRow> {
  final String id;
  final String? connectionId;
  final String host;
  final int port;
  final String username;
  final DateTime startedAt;
  final DateTime? endedAt;
  final String outcome;
  final String? errorMessage;
  final int? latencyMs;
  const SessionHistoryRow({
    required this.id,
    this.connectionId,
    required this.host,
    required this.port,
    required this.username,
    required this.startedAt,
    this.endedAt,
    required this.outcome,
    this.errorMessage,
    this.latencyMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || connectionId != null) {
      map['connection_id'] = Variable<String>(connectionId);
    }
    map['host'] = Variable<String>(host);
    map['port'] = Variable<int>(port);
    map['username'] = Variable<String>(username);
    map['started_at'] = Variable<DateTime>(startedAt);
    if (!nullToAbsent || endedAt != null) {
      map['ended_at'] = Variable<DateTime>(endedAt);
    }
    map['outcome'] = Variable<String>(outcome);
    if (!nullToAbsent || errorMessage != null) {
      map['error_message'] = Variable<String>(errorMessage);
    }
    if (!nullToAbsent || latencyMs != null) {
      map['latency_ms'] = Variable<int>(latencyMs);
    }
    return map;
  }

  SessionHistoryCompanion toCompanion(bool nullToAbsent) {
    return SessionHistoryCompanion(
      id: Value(id),
      connectionId: connectionId == null && nullToAbsent ? const Value.absent() : Value(connectionId),
      host: Value(host),
      port: Value(port),
      username: Value(username),
      startedAt: Value(startedAt),
      endedAt: endedAt == null && nullToAbsent ? const Value.absent() : Value(endedAt),
      outcome: Value(outcome),
      errorMessage: errorMessage == null && nullToAbsent ? const Value.absent() : Value(errorMessage),
      latencyMs: latencyMs == null && nullToAbsent ? const Value.absent() : Value(latencyMs),
    );
  }

  factory SessionHistoryRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SessionHistoryRow(
      id: serializer.fromJson<String>(json['id']),
      connectionId: serializer.fromJson<String?>(json['connectionId']),
      host: serializer.fromJson<String>(json['host']),
      port: serializer.fromJson<int>(json['port']),
      username: serializer.fromJson<String>(json['username']),
      startedAt: serializer.fromJson<DateTime>(json['startedAt']),
      endedAt: serializer.fromJson<DateTime?>(json['endedAt']),
      outcome: serializer.fromJson<String>(json['outcome']),
      errorMessage: serializer.fromJson<String?>(json['errorMessage']),
      latencyMs: serializer.fromJson<int?>(json['latencyMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'connectionId': serializer.toJson<String?>(connectionId),
      'host': serializer.toJson<String>(host),
      'port': serializer.toJson<int>(port),
      'username': serializer.toJson<String>(username),
      'startedAt': serializer.toJson<DateTime>(startedAt),
      'endedAt': serializer.toJson<DateTime?>(endedAt),
      'outcome': serializer.toJson<String>(outcome),
      'errorMessage': serializer.toJson<String?>(errorMessage),
      'latencyMs': serializer.toJson<int?>(latencyMs),
    };
  }

  SessionHistoryRow copyWith({
    String? id,
    Value<String?> connectionId = const Value.absent(),
    String? host,
    int? port,
    String? username,
    DateTime? startedAt,
    Value<DateTime?> endedAt = const Value.absent(),
    String? outcome,
    Value<String?> errorMessage = const Value.absent(),
    Value<int?> latencyMs = const Value.absent(),
  }) => SessionHistoryRow(
    id: id ?? this.id,
    connectionId: connectionId.present ? connectionId.value : this.connectionId,
    host: host ?? this.host,
    port: port ?? this.port,
    username: username ?? this.username,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt.present ? endedAt.value : this.endedAt,
    outcome: outcome ?? this.outcome,
    errorMessage: errorMessage.present ? errorMessage.value : this.errorMessage,
    latencyMs: latencyMs.present ? latencyMs.value : this.latencyMs,
  );
  SessionHistoryRow copyWithCompanion(SessionHistoryCompanion data) {
    return SessionHistoryRow(
      id: data.id.present ? data.id.value : this.id,
      connectionId: data.connectionId.present ? data.connectionId.value : this.connectionId,
      host: data.host.present ? data.host.value : this.host,
      port: data.port.present ? data.port.value : this.port,
      username: data.username.present ? data.username.value : this.username,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      endedAt: data.endedAt.present ? data.endedAt.value : this.endedAt,
      outcome: data.outcome.present ? data.outcome.value : this.outcome,
      errorMessage: data.errorMessage.present ? data.errorMessage.value : this.errorMessage,
      latencyMs: data.latencyMs.present ? data.latencyMs.value : this.latencyMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SessionHistoryRow(')
          ..write('id: $id, ')
          ..write('connectionId: $connectionId, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('username: $username, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('outcome: $outcome, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('latencyMs: $latencyMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, connectionId, host, port, username, startedAt, endedAt, outcome, errorMessage, latencyMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SessionHistoryRow &&
          other.id == this.id &&
          other.connectionId == this.connectionId &&
          other.host == this.host &&
          other.port == this.port &&
          other.username == this.username &&
          other.startedAt == this.startedAt &&
          other.endedAt == this.endedAt &&
          other.outcome == this.outcome &&
          other.errorMessage == this.errorMessage &&
          other.latencyMs == this.latencyMs);
}

class SessionHistoryCompanion extends UpdateCompanion<SessionHistoryRow> {
  final Value<String> id;
  final Value<String?> connectionId;
  final Value<String> host;
  final Value<int> port;
  final Value<String> username;
  final Value<DateTime> startedAt;
  final Value<DateTime?> endedAt;
  final Value<String> outcome;
  final Value<String?> errorMessage;
  final Value<int?> latencyMs;
  final Value<int> rowid;
  const SessionHistoryCompanion({
    this.id = const Value.absent(),
    this.connectionId = const Value.absent(),
    this.host = const Value.absent(),
    this.port = const Value.absent(),
    this.username = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.endedAt = const Value.absent(),
    this.outcome = const Value.absent(),
    this.errorMessage = const Value.absent(),
    this.latencyMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SessionHistoryCompanion.insert({
    required String id,
    this.connectionId = const Value.absent(),
    required String host,
    required int port,
    required String username,
    required DateTime startedAt,
    this.endedAt = const Value.absent(),
    required String outcome,
    this.errorMessage = const Value.absent(),
    this.latencyMs = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       host = Value(host),
       port = Value(port),
       username = Value(username),
       startedAt = Value(startedAt),
       outcome = Value(outcome);
  static Insertable<SessionHistoryRow> custom({
    Expression<String>? id,
    Expression<String>? connectionId,
    Expression<String>? host,
    Expression<int>? port,
    Expression<String>? username,
    Expression<DateTime>? startedAt,
    Expression<DateTime>? endedAt,
    Expression<String>? outcome,
    Expression<String>? errorMessage,
    Expression<int>? latencyMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (connectionId != null) 'connection_id': connectionId,
      if (host != null) 'host': host,
      if (port != null) 'port': port,
      if (username != null) 'username': username,
      if (startedAt != null) 'started_at': startedAt,
      if (endedAt != null) 'ended_at': endedAt,
      if (outcome != null) 'outcome': outcome,
      if (errorMessage != null) 'error_message': errorMessage,
      if (latencyMs != null) 'latency_ms': latencyMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SessionHistoryCompanion copyWith({
    Value<String>? id,
    Value<String?>? connectionId,
    Value<String>? host,
    Value<int>? port,
    Value<String>? username,
    Value<DateTime>? startedAt,
    Value<DateTime?>? endedAt,
    Value<String>? outcome,
    Value<String?>? errorMessage,
    Value<int?>? latencyMs,
    Value<int>? rowid,
  }) {
    return SessionHistoryCompanion(
      id: id ?? this.id,
      connectionId: connectionId ?? this.connectionId,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      outcome: outcome ?? this.outcome,
      errorMessage: errorMessage ?? this.errorMessage,
      latencyMs: latencyMs ?? this.latencyMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (connectionId.present) {
      map['connection_id'] = Variable<String>(connectionId.value);
    }
    if (host.present) {
      map['host'] = Variable<String>(host.value);
    }
    if (port.present) {
      map['port'] = Variable<int>(port.value);
    }
    if (username.present) {
      map['username'] = Variable<String>(username.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<DateTime>(startedAt.value);
    }
    if (endedAt.present) {
      map['ended_at'] = Variable<DateTime>(endedAt.value);
    }
    if (outcome.present) {
      map['outcome'] = Variable<String>(outcome.value);
    }
    if (errorMessage.present) {
      map['error_message'] = Variable<String>(errorMessage.value);
    }
    if (latencyMs.present) {
      map['latency_ms'] = Variable<int>(latencyMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SessionHistoryCompanion(')
          ..write('id: $id, ')
          ..write('connectionId: $connectionId, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('username: $username, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('outcome: $outcome, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('latencyMs: $latencyMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PortForwardsTable extends PortForwards with TableInfo<$PortForwardsTable, PortForwardRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PortForwardsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _connectionIdMeta = const VerificationMeta('connectionId');
  @override
  late final GeneratedColumn<String> connectionId = GeneratedColumn<String>(
    'connection_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES connections (id) ON DELETE CASCADE'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bindHostMeta = const VerificationMeta('bindHost');
  @override
  late final GeneratedColumn<String> bindHost = GeneratedColumn<String>(
    'bind_host',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bindPortMeta = const VerificationMeta('bindPort');
  @override
  late final GeneratedColumn<int> bindPort = GeneratedColumn<int>(
    'bind_port',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetHostMeta = const VerificationMeta('targetHost');
  @override
  late final GeneratedColumn<String> targetHost = GeneratedColumn<String>(
    'target_host',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _targetPortMeta = const VerificationMeta('targetPort');
  @override
  late final GeneratedColumn<int> targetPort = GeneratedColumn<int>(
    'target_port',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _autoStartMeta = const VerificationMeta('autoStart');
  @override
  late final GeneratedColumn<bool> autoStart = GeneratedColumn<bool>(
    'auto_start',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("auto_start" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    connectionId,
    name,
    type,
    bindHost,
    bindPort,
    targetHost,
    targetPort,
    autoStart,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'port_forwards';
  @override
  VerificationContext validateIntegrity(Insertable<PortForwardRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('connection_id')) {
      context.handle(_connectionIdMeta, connectionId.isAcceptableOrUnknown(data['connection_id']!, _connectionIdMeta));
    } else if (isInserting) {
      context.missing(_connectionIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(_nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    }
    if (data.containsKey('type')) {
      context.handle(_typeMeta, type.isAcceptableOrUnknown(data['type']!, _typeMeta));
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('bind_host')) {
      context.handle(_bindHostMeta, bindHost.isAcceptableOrUnknown(data['bind_host']!, _bindHostMeta));
    } else if (isInserting) {
      context.missing(_bindHostMeta);
    }
    if (data.containsKey('bind_port')) {
      context.handle(_bindPortMeta, bindPort.isAcceptableOrUnknown(data['bind_port']!, _bindPortMeta));
    } else if (isInserting) {
      context.missing(_bindPortMeta);
    }
    if (data.containsKey('target_host')) {
      context.handle(_targetHostMeta, targetHost.isAcceptableOrUnknown(data['target_host']!, _targetHostMeta));
    }
    if (data.containsKey('target_port')) {
      context.handle(_targetPortMeta, targetPort.isAcceptableOrUnknown(data['target_port']!, _targetPortMeta));
    }
    if (data.containsKey('auto_start')) {
      context.handle(_autoStartMeta, autoStart.isAcceptableOrUnknown(data['auto_start']!, _autoStartMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PortForwardRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PortForwardRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      connectionId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}connection_id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      type: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}type'])!,
      bindHost: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}bind_host'])!,
      bindPort: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}bind_port'])!,
      targetHost: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}target_host'])!,
      targetPort: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}target_port'])!,
      autoStart: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}auto_start'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $PortForwardsTable createAlias(String alias) {
    return $PortForwardsTable(attachedDatabase, alias);
  }
}

class PortForwardRow extends DataClass implements Insertable<PortForwardRow> {
  final String id;
  final String connectionId;
  final String name;
  final String type;
  final String bindHost;
  final int bindPort;
  final String targetHost;
  final int targetPort;
  final bool autoStart;
  final DateTime createdAt;
  const PortForwardRow({
    required this.id,
    required this.connectionId,
    required this.name,
    required this.type,
    required this.bindHost,
    required this.bindPort,
    required this.targetHost,
    required this.targetPort,
    required this.autoStart,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['connection_id'] = Variable<String>(connectionId);
    map['name'] = Variable<String>(name);
    map['type'] = Variable<String>(type);
    map['bind_host'] = Variable<String>(bindHost);
    map['bind_port'] = Variable<int>(bindPort);
    map['target_host'] = Variable<String>(targetHost);
    map['target_port'] = Variable<int>(targetPort);
    map['auto_start'] = Variable<bool>(autoStart);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  PortForwardsCompanion toCompanion(bool nullToAbsent) {
    return PortForwardsCompanion(
      id: Value(id),
      connectionId: Value(connectionId),
      name: Value(name),
      type: Value(type),
      bindHost: Value(bindHost),
      bindPort: Value(bindPort),
      targetHost: Value(targetHost),
      targetPort: Value(targetPort),
      autoStart: Value(autoStart),
      createdAt: Value(createdAt),
    );
  }

  factory PortForwardRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PortForwardRow(
      id: serializer.fromJson<String>(json['id']),
      connectionId: serializer.fromJson<String>(json['connectionId']),
      name: serializer.fromJson<String>(json['name']),
      type: serializer.fromJson<String>(json['type']),
      bindHost: serializer.fromJson<String>(json['bindHost']),
      bindPort: serializer.fromJson<int>(json['bindPort']),
      targetHost: serializer.fromJson<String>(json['targetHost']),
      targetPort: serializer.fromJson<int>(json['targetPort']),
      autoStart: serializer.fromJson<bool>(json['autoStart']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'connectionId': serializer.toJson<String>(connectionId),
      'name': serializer.toJson<String>(name),
      'type': serializer.toJson<String>(type),
      'bindHost': serializer.toJson<String>(bindHost),
      'bindPort': serializer.toJson<int>(bindPort),
      'targetHost': serializer.toJson<String>(targetHost),
      'targetPort': serializer.toJson<int>(targetPort),
      'autoStart': serializer.toJson<bool>(autoStart),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  PortForwardRow copyWith({
    String? id,
    String? connectionId,
    String? name,
    String? type,
    String? bindHost,
    int? bindPort,
    String? targetHost,
    int? targetPort,
    bool? autoStart,
    DateTime? createdAt,
  }) => PortForwardRow(
    id: id ?? this.id,
    connectionId: connectionId ?? this.connectionId,
    name: name ?? this.name,
    type: type ?? this.type,
    bindHost: bindHost ?? this.bindHost,
    bindPort: bindPort ?? this.bindPort,
    targetHost: targetHost ?? this.targetHost,
    targetPort: targetPort ?? this.targetPort,
    autoStart: autoStart ?? this.autoStart,
    createdAt: createdAt ?? this.createdAt,
  );
  PortForwardRow copyWithCompanion(PortForwardsCompanion data) {
    return PortForwardRow(
      id: data.id.present ? data.id.value : this.id,
      connectionId: data.connectionId.present ? data.connectionId.value : this.connectionId,
      name: data.name.present ? data.name.value : this.name,
      type: data.type.present ? data.type.value : this.type,
      bindHost: data.bindHost.present ? data.bindHost.value : this.bindHost,
      bindPort: data.bindPort.present ? data.bindPort.value : this.bindPort,
      targetHost: data.targetHost.present ? data.targetHost.value : this.targetHost,
      targetPort: data.targetPort.present ? data.targetPort.value : this.targetPort,
      autoStart: data.autoStart.present ? data.autoStart.value : this.autoStart,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PortForwardRow(')
          ..write('id: $id, ')
          ..write('connectionId: $connectionId, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('bindHost: $bindHost, ')
          ..write('bindPort: $bindPort, ')
          ..write('targetHost: $targetHost, ')
          ..write('targetPort: $targetPort, ')
          ..write('autoStart: $autoStart, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, connectionId, name, type, bindHost, bindPort, targetHost, targetPort, autoStart, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PortForwardRow &&
          other.id == this.id &&
          other.connectionId == this.connectionId &&
          other.name == this.name &&
          other.type == this.type &&
          other.bindHost == this.bindHost &&
          other.bindPort == this.bindPort &&
          other.targetHost == this.targetHost &&
          other.targetPort == this.targetPort &&
          other.autoStart == this.autoStart &&
          other.createdAt == this.createdAt);
}

class PortForwardsCompanion extends UpdateCompanion<PortForwardRow> {
  final Value<String> id;
  final Value<String> connectionId;
  final Value<String> name;
  final Value<String> type;
  final Value<String> bindHost;
  final Value<int> bindPort;
  final Value<String> targetHost;
  final Value<int> targetPort;
  final Value<bool> autoStart;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const PortForwardsCompanion({
    this.id = const Value.absent(),
    this.connectionId = const Value.absent(),
    this.name = const Value.absent(),
    this.type = const Value.absent(),
    this.bindHost = const Value.absent(),
    this.bindPort = const Value.absent(),
    this.targetHost = const Value.absent(),
    this.targetPort = const Value.absent(),
    this.autoStart = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PortForwardsCompanion.insert({
    required String id,
    required String connectionId,
    this.name = const Value.absent(),
    required String type,
    required String bindHost,
    required int bindPort,
    this.targetHost = const Value.absent(),
    this.targetPort = const Value.absent(),
    this.autoStart = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       connectionId = Value(connectionId),
       type = Value(type),
       bindHost = Value(bindHost),
       bindPort = Value(bindPort),
       createdAt = Value(createdAt);
  static Insertable<PortForwardRow> custom({
    Expression<String>? id,
    Expression<String>? connectionId,
    Expression<String>? name,
    Expression<String>? type,
    Expression<String>? bindHost,
    Expression<int>? bindPort,
    Expression<String>? targetHost,
    Expression<int>? targetPort,
    Expression<bool>? autoStart,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (connectionId != null) 'connection_id': connectionId,
      if (name != null) 'name': name,
      if (type != null) 'type': type,
      if (bindHost != null) 'bind_host': bindHost,
      if (bindPort != null) 'bind_port': bindPort,
      if (targetHost != null) 'target_host': targetHost,
      if (targetPort != null) 'target_port': targetPort,
      if (autoStart != null) 'auto_start': autoStart,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PortForwardsCompanion copyWith({
    Value<String>? id,
    Value<String>? connectionId,
    Value<String>? name,
    Value<String>? type,
    Value<String>? bindHost,
    Value<int>? bindPort,
    Value<String>? targetHost,
    Value<int>? targetPort,
    Value<bool>? autoStart,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return PortForwardsCompanion(
      id: id ?? this.id,
      connectionId: connectionId ?? this.connectionId,
      name: name ?? this.name,
      type: type ?? this.type,
      bindHost: bindHost ?? this.bindHost,
      bindPort: bindPort ?? this.bindPort,
      targetHost: targetHost ?? this.targetHost,
      targetPort: targetPort ?? this.targetPort,
      autoStart: autoStart ?? this.autoStart,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (connectionId.present) {
      map['connection_id'] = Variable<String>(connectionId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (bindHost.present) {
      map['bind_host'] = Variable<String>(bindHost.value);
    }
    if (bindPort.present) {
      map['bind_port'] = Variable<int>(bindPort.value);
    }
    if (targetHost.present) {
      map['target_host'] = Variable<String>(targetHost.value);
    }
    if (targetPort.present) {
      map['target_port'] = Variable<int>(targetPort.value);
    }
    if (autoStart.present) {
      map['auto_start'] = Variable<bool>(autoStart.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PortForwardsCompanion(')
          ..write('id: $id, ')
          ..write('connectionId: $connectionId, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('bindHost: $bindHost, ')
          ..write('bindPort: $bindPort, ')
          ..write('targetHost: $targetHost, ')
          ..write('targetPort: $targetPort, ')
          ..write('autoStart: $autoStart, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SnippetsTable extends Snippets with TableInfo<$SnippetsTable, SnippetRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SnippetsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(minTextLength: 1, maxTextLength: 200),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _commandMeta = const VerificationMeta('command');
  @override
  late final GeneratedColumn<String> command = GeneratedColumn<String>(
    'command',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta('description');
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _folderMeta = const VerificationMeta('folder');
  @override
  late final GeneratedColumn<String> folder = GeneratedColumn<String>(
    'folder',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _alwaysConfirmMeta = const VerificationMeta('alwaysConfirm');
  @override
  late final GeneratedColumn<bool> alwaysConfirm = GeneratedColumn<bool>(
    'always_confirm',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("always_confirm" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _useCountMeta = const VerificationMeta('useCount');
  @override
  late final GeneratedColumn<int> useCount = GeneratedColumn<int>(
    'use_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    command,
    description,
    folder,
    tags,
    alwaysConfirm,
    createdAt,
    updatedAt,
    useCount,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'snippets';
  @override
  VerificationContext validateIntegrity(Insertable<SnippetRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(_nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('command')) {
      context.handle(_commandMeta, command.isAcceptableOrUnknown(data['command']!, _commandMeta));
    } else if (isInserting) {
      context.missing(_commandMeta);
    }
    if (data.containsKey('description')) {
      context.handle(_descriptionMeta, description.isAcceptableOrUnknown(data['description']!, _descriptionMeta));
    }
    if (data.containsKey('folder')) {
      context.handle(_folderMeta, folder.isAcceptableOrUnknown(data['folder']!, _folderMeta));
    }
    if (data.containsKey('tags')) {
      context.handle(_tagsMeta, tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta));
    }
    if (data.containsKey('always_confirm')) {
      context.handle(
        _alwaysConfirmMeta,
        alwaysConfirm.isAcceptableOrUnknown(data['always_confirm']!, _alwaysConfirmMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta, updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('use_count')) {
      context.handle(_useCountMeta, useCount.isAcceptableOrUnknown(data['use_count']!, _useCountMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SnippetRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SnippetRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      command: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}command'])!,
      description: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}description'])!,
      folder: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}folder'])!,
      tags: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}tags'])!,
      alwaysConfirm: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}always_confirm'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
      useCount: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}use_count'])!,
    );
  }

  @override
  $SnippetsTable createAlias(String alias) {
    return $SnippetsTable(attachedDatabase, alias);
  }
}

class SnippetRow extends DataClass implements Insertable<SnippetRow> {
  final String id;
  final String name;
  final String command;
  final String description;
  final String folder;
  final String tags;
  final bool alwaysConfirm;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int useCount;
  const SnippetRow({
    required this.id,
    required this.name,
    required this.command,
    required this.description,
    required this.folder,
    required this.tags,
    required this.alwaysConfirm,
    required this.createdAt,
    required this.updatedAt,
    required this.useCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['command'] = Variable<String>(command);
    map['description'] = Variable<String>(description);
    map['folder'] = Variable<String>(folder);
    map['tags'] = Variable<String>(tags);
    map['always_confirm'] = Variable<bool>(alwaysConfirm);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    map['use_count'] = Variable<int>(useCount);
    return map;
  }

  SnippetsCompanion toCompanion(bool nullToAbsent) {
    return SnippetsCompanion(
      id: Value(id),
      name: Value(name),
      command: Value(command),
      description: Value(description),
      folder: Value(folder),
      tags: Value(tags),
      alwaysConfirm: Value(alwaysConfirm),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      useCount: Value(useCount),
    );
  }

  factory SnippetRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SnippetRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      command: serializer.fromJson<String>(json['command']),
      description: serializer.fromJson<String>(json['description']),
      folder: serializer.fromJson<String>(json['folder']),
      tags: serializer.fromJson<String>(json['tags']),
      alwaysConfirm: serializer.fromJson<bool>(json['alwaysConfirm']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      useCount: serializer.fromJson<int>(json['useCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'command': serializer.toJson<String>(command),
      'description': serializer.toJson<String>(description),
      'folder': serializer.toJson<String>(folder),
      'tags': serializer.toJson<String>(tags),
      'alwaysConfirm': serializer.toJson<bool>(alwaysConfirm),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'useCount': serializer.toJson<int>(useCount),
    };
  }

  SnippetRow copyWith({
    String? id,
    String? name,
    String? command,
    String? description,
    String? folder,
    String? tags,
    bool? alwaysConfirm,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? useCount,
  }) => SnippetRow(
    id: id ?? this.id,
    name: name ?? this.name,
    command: command ?? this.command,
    description: description ?? this.description,
    folder: folder ?? this.folder,
    tags: tags ?? this.tags,
    alwaysConfirm: alwaysConfirm ?? this.alwaysConfirm,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    useCount: useCount ?? this.useCount,
  );
  SnippetRow copyWithCompanion(SnippetsCompanion data) {
    return SnippetRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      command: data.command.present ? data.command.value : this.command,
      description: data.description.present ? data.description.value : this.description,
      folder: data.folder.present ? data.folder.value : this.folder,
      tags: data.tags.present ? data.tags.value : this.tags,
      alwaysConfirm: data.alwaysConfirm.present ? data.alwaysConfirm.value : this.alwaysConfirm,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      useCount: data.useCount.present ? data.useCount.value : this.useCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SnippetRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('command: $command, ')
          ..write('description: $description, ')
          ..write('folder: $folder, ')
          ..write('tags: $tags, ')
          ..write('alwaysConfirm: $alwaysConfirm, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('useCount: $useCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, command, description, folder, tags, alwaysConfirm, createdAt, updatedAt, useCount);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SnippetRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.command == this.command &&
          other.description == this.description &&
          other.folder == this.folder &&
          other.tags == this.tags &&
          other.alwaysConfirm == this.alwaysConfirm &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.useCount == this.useCount);
}

class SnippetsCompanion extends UpdateCompanion<SnippetRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> command;
  final Value<String> description;
  final Value<String> folder;
  final Value<String> tags;
  final Value<bool> alwaysConfirm;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> useCount;
  final Value<int> rowid;
  const SnippetsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.command = const Value.absent(),
    this.description = const Value.absent(),
    this.folder = const Value.absent(),
    this.tags = const Value.absent(),
    this.alwaysConfirm = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.useCount = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SnippetsCompanion.insert({
    required String id,
    required String name,
    required String command,
    this.description = const Value.absent(),
    this.folder = const Value.absent(),
    this.tags = const Value.absent(),
    this.alwaysConfirm = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.useCount = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       command = Value(command),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<SnippetRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? command,
    Expression<String>? description,
    Expression<String>? folder,
    Expression<String>? tags,
    Expression<bool>? alwaysConfirm,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? useCount,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (command != null) 'command': command,
      if (description != null) 'description': description,
      if (folder != null) 'folder': folder,
      if (tags != null) 'tags': tags,
      if (alwaysConfirm != null) 'always_confirm': alwaysConfirm,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (useCount != null) 'use_count': useCount,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SnippetsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? command,
    Value<String>? description,
    Value<String>? folder,
    Value<String>? tags,
    Value<bool>? alwaysConfirm,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? useCount,
    Value<int>? rowid,
  }) {
    return SnippetsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      command: command ?? this.command,
      description: description ?? this.description,
      folder: folder ?? this.folder,
      tags: tags ?? this.tags,
      alwaysConfirm: alwaysConfirm ?? this.alwaysConfirm,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      useCount: useCount ?? this.useCount,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (command.present) {
      map['command'] = Variable<String>(command.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (folder.present) {
      map['folder'] = Variable<String>(folder.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (alwaysConfirm.present) {
      map['always_confirm'] = Variable<bool>(alwaysConfirm.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (useCount.present) {
      map['use_count'] = Variable<int>(useCount.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SnippetsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('command: $command, ')
          ..write('description: $description, ')
          ..write('folder: $folder, ')
          ..write('tags: $tags, ')
          ..write('alwaysConfirm: $alwaysConfirm, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('useCount: $useCount, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppSettingsTableTable extends AppSettingsTable with TableInfo<$AppSettingsTableTable, SettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppSettingsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_settings';
  @override
  VerificationContext validateIntegrity(Insertable<SettingRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(_keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(_valueMeta, value.isAcceptableOrUnknown(data['value']!, _valueMeta));
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingRow(
      key: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      value: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}value'])!,
    );
  }

  @override
  $AppSettingsTableTable createAlias(String alias) {
    return $AppSettingsTableTable(attachedDatabase, alias);
  }
}

class SettingRow extends DataClass implements Insertable<SettingRow> {
  final String key;
  final String value;
  const SettingRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  AppSettingsTableCompanion toCompanion(bool nullToAbsent) {
    return AppSettingsTableCompanion(key: Value(key), value: Value(value));
  }

  factory SettingRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingRow(key: serializer.fromJson<String>(json['key']), value: serializer.fromJson<String>(json['value']));
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{'key': serializer.toJson<String>(key), 'value': serializer.toJson<String>(value)};
  }

  SettingRow copyWith({String? key, String? value}) => SettingRow(key: key ?? this.key, value: value ?? this.value);
  SettingRow copyWithCompanion(AppSettingsTableCompanion data) {
    return SettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is SettingRow && other.key == this.key && other.value == this.value);
}

class AppSettingsTableCompanion extends UpdateCompanion<SettingRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const AppSettingsTableCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppSettingsTableCompanion.insert({required String key, required String value, this.rowid = const Value.absent()})
    : key = Value(key),
      value = Value(value);
  static Insertable<SettingRow> custom({Expression<String>? key, Expression<String>? value, Expression<int>? rowid}) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppSettingsTableCompanion copyWith({Value<String>? key, Value<String>? value, Value<int>? rowid}) {
    return AppSettingsTableCompanion(key: key ?? this.key, value: value ?? this.value, rowid: rowid ?? this.rowid);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingsTableCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ConnectionGroupsTable connectionGroups = $ConnectionGroupsTable(this);
  late final $CredentialsTable credentials = $CredentialsTable(this);
  late final $SshKeysTable sshKeys = $SshKeysTable(this);
  late final $TerminalProfilesTable terminalProfiles = $TerminalProfilesTable(this);
  late final $ConnectionsTable connections = $ConnectionsTable(this);
  late final $KnownHostsTable knownHosts = $KnownHostsTable(this);
  late final $SessionHistoryTable sessionHistory = $SessionHistoryTable(this);
  late final $PortForwardsTable portForwards = $PortForwardsTable(this);
  late final $SnippetsTable snippets = $SnippetsTable(this);
  late final $AppSettingsTableTable appSettingsTable = $AppSettingsTableTable(this);
  late final Index idxGroupsParent = Index(
    'idx_groups_parent',
    'CREATE INDEX idx_groups_parent ON connection_groups (parent_id)',
  );
  late final Index idxConnectionsGroup = Index(
    'idx_connections_group',
    'CREATE INDEX idx_connections_group ON connections (group_id)',
  );
  late final Index idxConnectionsFavorite = Index(
    'idx_connections_favorite',
    'CREATE INDEX idx_connections_favorite ON connections (favorite)',
  );
  late final Index idxConnectionsLastConnected = Index(
    'idx_connections_last_connected',
    'CREATE INDEX idx_connections_last_connected ON connections (last_connected_at)',
  );
  late final Index idxKnownHostsPattern = Index(
    'idx_known_hosts_pattern',
    'CREATE INDEX idx_known_hosts_pattern ON known_hosts (host_pattern)',
  );
  late final Index idxHistoryConnection = Index(
    'idx_history_connection',
    'CREATE INDEX idx_history_connection ON session_history (connection_id, started_at)',
  );
  late final Index idxHistoryStarted = Index(
    'idx_history_started',
    'CREATE INDEX idx_history_started ON session_history (started_at)',
  );
  late final Index idxForwardsConnection = Index(
    'idx_forwards_connection',
    'CREATE INDEX idx_forwards_connection ON port_forwards (connection_id)',
  );
  late final Index idxSnippetsFolder = Index(
    'idx_snippets_folder',
    'CREATE INDEX idx_snippets_folder ON snippets (folder)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    connectionGroups,
    credentials,
    sshKeys,
    terminalProfiles,
    connections,
    knownHosts,
    sessionHistory,
    portForwards,
    snippets,
    appSettingsTable,
    idxGroupsParent,
    idxConnectionsGroup,
    idxConnectionsFavorite,
    idxConnectionsLastConnected,
    idxKnownHostsPattern,
    idxHistoryConnection,
    idxHistoryStarted,
    idxForwardsConnection,
    idxSnippetsFolder,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName('connection_groups', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connection_groups', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connection_groups', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('credentials', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('ssh_keys', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('terminal_profiles', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('session_history', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('port_forwards', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$ConnectionGroupsTableCreateCompanionBuilder = ConnectionGroupsCompanion Function({
  required String id,
  required String name,
  Value<String?> parentId,
  Value<int> sortOrder,
  Value<int?> color,
  Value<int> rowid,
});
typedef $$ConnectionGroupsTableUpdateCompanionBuilder = ConnectionGroupsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String?> parentId,
  Value<int> sortOrder,
  Value<int?> color,
  Value<int> rowid,
});

final class $$ConnectionGroupsTableReferences
    extends BaseReferences<_$AppDatabase, $ConnectionGroupsTable, ConnectionGroupRow> {
  $$ConnectionGroupsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionGroupsTable _parentIdTable(_$AppDatabase db) =>
      db.connectionGroups.createAlias('connection_groups__parent_id__connection_groups__id');

  $$ConnectionGroupsTableProcessedTableManager? get parentId {
    final $_column = $_itemColumn<String>('parent_id');
    if ($_column == null) return null;
    final manager = $$ConnectionGroupsTableTableManager(
      $_db,
      $_db.connectionGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_parentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$ConnectionsTable, List<ConnectionRow>> _connectionsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.connections, aliasName: 'connection_groups__id__connections__group_id');

  $$ConnectionsTableProcessedTableManager get connectionsRefs {
    final manager = $$ConnectionsTableTableManager(
      $_db,
      $_db.connections,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$ConnectionGroupsTableFilterComposer extends Composer<_$AppDatabase, $ConnectionGroupsTable> {
  $$ConnectionGroupsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get color => $composableBuilder(column: $table.color, builder: (column) => ColumnFilters(column));

  $$ConnectionGroupsTableFilterComposer get parentId {
    final $$ConnectionGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.connectionGroups,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupsTableFilterComposer(
            $db: $db,
            $table: $db.connectionGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> connectionsRefs(Expression<bool> Function($$ConnectionsTableFilterComposer f) f) {
    final $$ConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.groupId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ConnectionGroupsTableOrderingComposer extends Composer<_$AppDatabase, $ConnectionGroupsTable> {
  $$ConnectionGroupsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get color =>
      $composableBuilder(column: $table.color, builder: (column) => ColumnOrderings(column));

  $$ConnectionGroupsTableOrderingComposer get parentId {
    final $$ConnectionGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.connectionGroups,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.connectionGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ConnectionGroupsTableAnnotationComposer extends Composer<_$AppDatabase, $ConnectionGroupsTable> {
  $$ConnectionGroupsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name => $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get sortOrder => $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get color => $composableBuilder(column: $table.color, builder: (column) => column);

  $$ConnectionGroupsTableAnnotationComposer get parentId {
    final $$ConnectionGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.connectionGroups,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.connectionGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> connectionsRefs<T extends Object>(Expression<T> Function($$ConnectionsTableAnnotationComposer a) f) {
    final $$ConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.groupId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ConnectionGroupsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ConnectionGroupsTable,
          ConnectionGroupRow,
          $$ConnectionGroupsTableFilterComposer,
          $$ConnectionGroupsTableOrderingComposer,
          $$ConnectionGroupsTableAnnotationComposer,
          $$ConnectionGroupsTableCreateCompanionBuilder,
          $$ConnectionGroupsTableUpdateCompanionBuilder,
          (ConnectionGroupRow, $$ConnectionGroupsTableReferences),
          ConnectionGroupRow,
          PrefetchHooks Function({bool parentId, bool connectionsRefs})
        > {
  $$ConnectionGroupsTableTableManager(_$AppDatabase db, $ConnectionGroupsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$ConnectionGroupsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$ConnectionGroupsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$ConnectionGroupsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> parentId = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int?> color = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConnectionGroupsCompanion(
                id: id,
                name: name,
                parentId: parentId,
                sortOrder: sortOrder,
                color: color,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String?> parentId = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int?> color = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConnectionGroupsCompanion.insert(
                id: id,
                name: name,
                parentId: parentId,
                sortOrder: sortOrder,
                color: color,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ConnectionGroupsTable, ConnectionGroupRow>(table),
                  $$ConnectionGroupsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({parentId = false, connectionsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (connectionsRefs) db.connections],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (parentId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.parentId,
                        referencedTable: $$ConnectionGroupsTableReferences._parentIdTable(db),
                        referencedColumn: $$ConnectionGroupsTableReferences._parentIdTable(db).id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (connectionsRefs)
                    await $_getPrefetchedDataByColumns<
                      ConnectionGroupRow,
                      $ConnectionGroupsTable,
                      ConnectionRow,
                      $ConnectionsTable
                    >(
                      currentTable: table,
                      referencedTable: $$ConnectionGroupsTableReferences._connectionsRefsTable(db),
                      managerFromTypedResult: (p0) => $$ConnectionGroupsTableReferences(db, table, p0).connectionsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'group_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$ConnectionGroupsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ConnectionGroupsTable,
      ConnectionGroupRow,
      $$ConnectionGroupsTableFilterComposer,
      $$ConnectionGroupsTableOrderingComposer,
      $$ConnectionGroupsTableAnnotationComposer,
      $$ConnectionGroupsTableCreateCompanionBuilder,
      $$ConnectionGroupsTableUpdateCompanionBuilder,
      (ConnectionGroupRow, $$ConnectionGroupsTableReferences),
      ConnectionGroupRow,
      PrefetchHooks Function({bool parentId, bool connectionsRefs})
    >;
typedef $$CredentialsTableCreateCompanionBuilder = CredentialsCompanion Function({
  required String id,
  required String label,
  Value<String> username,
  required String secretRef,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> lastUsedAt,
  Value<int> rowid,
});
typedef $$CredentialsTableUpdateCompanionBuilder = CredentialsCompanion Function({
  Value<String> id,
  Value<String> label,
  Value<String> username,
  Value<String> secretRef,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> lastUsedAt,
  Value<int> rowid,
});

final class $$CredentialsTableReferences extends BaseReferences<_$AppDatabase, $CredentialsTable, CredentialRow> {
  $$CredentialsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ConnectionsTable, List<ConnectionRow>> _connectionsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.connections, aliasName: 'credentials__id__connections__credential_id');

  $$ConnectionsTableProcessedTableManager get connectionsRefs {
    final manager = $$ConnectionsTableTableManager(
      $_db,
      $_db.connections,
    ).filter((f) => f.credentialId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$CredentialsTableFilterComposer extends Composer<_$AppDatabase, $CredentialsTable> {
  $$CredentialsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get secretRef =>
      $composableBuilder(column: $table.secretRef, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => ColumnFilters(column));

  Expression<bool> connectionsRefs(Expression<bool> Function($$ConnectionsTableFilterComposer f) f) {
    final $$ConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CredentialsTableOrderingComposer extends Composer<_$AppDatabase, $CredentialsTable> {
  $$CredentialsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get secretRef =>
      $composableBuilder(column: $table.secretRef, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => ColumnOrderings(column));
}

class $$CredentialsTableAnnotationComposer extends Composer<_$AppDatabase, $CredentialsTable> {
  $$CredentialsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get label => $composableBuilder(column: $table.label, builder: (column) => column);

  GeneratedColumn<String> get username => $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumn<String> get secretRef => $composableBuilder(column: $table.secretRef, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => column);

  Expression<T> connectionsRefs<T extends Object>(Expression<T> Function($$ConnectionsTableAnnotationComposer a) f) {
    final $$ConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CredentialsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CredentialsTable,
          CredentialRow,
          $$CredentialsTableFilterComposer,
          $$CredentialsTableOrderingComposer,
          $$CredentialsTableAnnotationComposer,
          $$CredentialsTableCreateCompanionBuilder,
          $$CredentialsTableUpdateCompanionBuilder,
          (CredentialRow, $$CredentialsTableReferences),
          CredentialRow,
          PrefetchHooks Function({bool connectionsRefs})
        > {
  $$CredentialsTableTableManager(_$AppDatabase db, $CredentialsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$CredentialsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$CredentialsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$CredentialsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> label = const Value.absent(),
                Value<String> username = const Value.absent(),
                Value<String> secretRef = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> lastUsedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CredentialsCompanion(
                id: id,
                label: label,
                username: username,
                secretRef: secretRef,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastUsedAt: lastUsedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String label,
                Value<String> username = const Value.absent(),
                required String secretRef,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> lastUsedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CredentialsCompanion.insert(
                id: id,
                label: label,
                username: username,
                secretRef: secretRef,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastUsedAt: lastUsedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable<$CredentialsTable, CredentialRow>(table), $$CredentialsTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback: ({connectionsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (connectionsRefs) db.connections],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (connectionsRefs)
                    await $_getPrefetchedDataByColumns<
                      CredentialRow,
                      $CredentialsTable,
                      ConnectionRow,
                      $ConnectionsTable
                    >(
                      currentTable: table,
                      referencedTable: $$CredentialsTableReferences._connectionsRefsTable(db),
                      managerFromTypedResult: (p0) => $$CredentialsTableReferences(db, table, p0).connectionsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'credential_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$CredentialsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CredentialsTable,
      CredentialRow,
      $$CredentialsTableFilterComposer,
      $$CredentialsTableOrderingComposer,
      $$CredentialsTableAnnotationComposer,
      $$CredentialsTableCreateCompanionBuilder,
      $$CredentialsTableUpdateCompanionBuilder,
      (CredentialRow, $$CredentialsTableReferences),
      CredentialRow,
      PrefetchHooks Function({bool connectionsRefs})
    >;
typedef $$SshKeysTableCreateCompanionBuilder = SshKeysCompanion Function({
  required String id,
  required String label,
  required String algorithm,
  required String publicKey,
  required String fingerprint,
  Value<String> comment,
  required bool encrypted,
  required String privateKeyRef,
  Value<String?> passphraseRef,
  Value<String> source,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> lastUsedAt,
  Value<int> rowid,
});
typedef $$SshKeysTableUpdateCompanionBuilder = SshKeysCompanion Function({
  Value<String> id,
  Value<String> label,
  Value<String> algorithm,
  Value<String> publicKey,
  Value<String> fingerprint,
  Value<String> comment,
  Value<bool> encrypted,
  Value<String> privateKeyRef,
  Value<String?> passphraseRef,
  Value<String> source,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> lastUsedAt,
  Value<int> rowid,
});

final class $$SshKeysTableReferences extends BaseReferences<_$AppDatabase, $SshKeysTable, SshKeyRow> {
  $$SshKeysTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ConnectionsTable, List<ConnectionRow>> _connectionsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.connections, aliasName: 'ssh_keys__id__connections__key_id');

  $$ConnectionsTableProcessedTableManager get connectionsRefs {
    final manager = $$ConnectionsTableTableManager(
      $_db,
      $_db.connections,
    ).filter((f) => f.keyId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$SshKeysTableFilterComposer extends Composer<_$AppDatabase, $SshKeysTable> {
  $$SshKeysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get algorithm =>
      $composableBuilder(column: $table.algorithm, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get publicKey =>
      $composableBuilder(column: $table.publicKey, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get fingerprint =>
      $composableBuilder(column: $table.fingerprint, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get comment =>
      $composableBuilder(column: $table.comment, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get encrypted =>
      $composableBuilder(column: $table.encrypted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get privateKeyRef =>
      $composableBuilder(column: $table.privateKeyRef, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get passphraseRef =>
      $composableBuilder(column: $table.passphraseRef, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => ColumnFilters(column));

  Expression<bool> connectionsRefs(Expression<bool> Function($$ConnectionsTableFilterComposer f) f) {
    final $$ConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.keyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SshKeysTableOrderingComposer extends Composer<_$AppDatabase, $SshKeysTable> {
  $$SshKeysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get algorithm =>
      $composableBuilder(column: $table.algorithm, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get publicKey =>
      $composableBuilder(column: $table.publicKey, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get fingerprint =>
      $composableBuilder(column: $table.fingerprint, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get comment =>
      $composableBuilder(column: $table.comment, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get encrypted =>
      $composableBuilder(column: $table.encrypted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get privateKeyRef =>
      $composableBuilder(column: $table.privateKeyRef, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get passphraseRef =>
      $composableBuilder(column: $table.passphraseRef, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => ColumnOrderings(column));
}

class $$SshKeysTableAnnotationComposer extends Composer<_$AppDatabase, $SshKeysTable> {
  $$SshKeysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get label => $composableBuilder(column: $table.label, builder: (column) => column);

  GeneratedColumn<String> get algorithm => $composableBuilder(column: $table.algorithm, builder: (column) => column);

  GeneratedColumn<String> get publicKey => $composableBuilder(column: $table.publicKey, builder: (column) => column);

  GeneratedColumn<String> get fingerprint =>
      $composableBuilder(column: $table.fingerprint, builder: (column) => column);

  GeneratedColumn<String> get comment => $composableBuilder(column: $table.comment, builder: (column) => column);

  GeneratedColumn<bool> get encrypted => $composableBuilder(column: $table.encrypted, builder: (column) => column);

  GeneratedColumn<String> get privateKeyRef =>
      $composableBuilder(column: $table.privateKeyRef, builder: (column) => column);

  GeneratedColumn<String> get passphraseRef =>
      $composableBuilder(column: $table.passphraseRef, builder: (column) => column);

  GeneratedColumn<String> get source => $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => column);

  Expression<T> connectionsRefs<T extends Object>(Expression<T> Function($$ConnectionsTableAnnotationComposer a) f) {
    final $$ConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.keyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SshKeysTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SshKeysTable,
          SshKeyRow,
          $$SshKeysTableFilterComposer,
          $$SshKeysTableOrderingComposer,
          $$SshKeysTableAnnotationComposer,
          $$SshKeysTableCreateCompanionBuilder,
          $$SshKeysTableUpdateCompanionBuilder,
          (SshKeyRow, $$SshKeysTableReferences),
          SshKeyRow,
          PrefetchHooks Function({bool connectionsRefs})
        > {
  $$SshKeysTableTableManager(_$AppDatabase db, $SshKeysTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$SshKeysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$SshKeysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$SshKeysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> label = const Value.absent(),
                Value<String> algorithm = const Value.absent(),
                Value<String> publicKey = const Value.absent(),
                Value<String> fingerprint = const Value.absent(),
                Value<String> comment = const Value.absent(),
                Value<bool> encrypted = const Value.absent(),
                Value<String> privateKeyRef = const Value.absent(),
                Value<String?> passphraseRef = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> lastUsedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SshKeysCompanion(
                id: id,
                label: label,
                algorithm: algorithm,
                publicKey: publicKey,
                fingerprint: fingerprint,
                comment: comment,
                encrypted: encrypted,
                privateKeyRef: privateKeyRef,
                passphraseRef: passphraseRef,
                source: source,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastUsedAt: lastUsedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String label,
                required String algorithm,
                required String publicKey,
                required String fingerprint,
                Value<String> comment = const Value.absent(),
                required bool encrypted,
                required String privateKeyRef,
                Value<String?> passphraseRef = const Value.absent(),
                Value<String> source = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> lastUsedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SshKeysCompanion.insert(
                id: id,
                label: label,
                algorithm: algorithm,
                publicKey: publicKey,
                fingerprint: fingerprint,
                comment: comment,
                encrypted: encrypted,
                privateKeyRef: privateKeyRef,
                passphraseRef: passphraseRef,
                source: source,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastUsedAt: lastUsedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable<$SshKeysTable, SshKeyRow>(table), $$SshKeysTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: ({connectionsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (connectionsRefs) db.connections],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (connectionsRefs)
                    await $_getPrefetchedDataByColumns<SshKeyRow, $SshKeysTable, ConnectionRow, $ConnectionsTable>(
                      currentTable: table,
                      referencedTable: $$SshKeysTableReferences._connectionsRefsTable(db),
                      managerFromTypedResult: (p0) => $$SshKeysTableReferences(db, table, p0).connectionsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'key_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$SshKeysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SshKeysTable,
      SshKeyRow,
      $$SshKeysTableFilterComposer,
      $$SshKeysTableOrderingComposer,
      $$SshKeysTableAnnotationComposer,
      $$SshKeysTableCreateCompanionBuilder,
      $$SshKeysTableUpdateCompanionBuilder,
      (SshKeyRow, $$SshKeysTableReferences),
      SshKeyRow,
      PrefetchHooks Function({bool connectionsRefs})
    >;
typedef $$TerminalProfilesTableCreateCompanionBuilder = TerminalProfilesCompanion Function({
  required String id,
  required String name,
  required String config,
  Value<int> rowid,
});
typedef $$TerminalProfilesTableUpdateCompanionBuilder = TerminalProfilesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> config,
  Value<int> rowid,
});

final class $$TerminalProfilesTableReferences
    extends BaseReferences<_$AppDatabase, $TerminalProfilesTable, TerminalProfileRow> {
  $$TerminalProfilesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ConnectionsTable, List<ConnectionRow>> _connectionsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.connections,
        aliasName: 'terminal_profiles__id__connections__terminal_profile_id',
      );

  $$ConnectionsTableProcessedTableManager get connectionsRefs {
    final manager = $$ConnectionsTableTableManager(
      $_db,
      $_db.connections,
    ).filter((f) => f.terminalProfileId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$TerminalProfilesTableFilterComposer extends Composer<_$AppDatabase, $TerminalProfilesTable> {
  $$TerminalProfilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get config =>
      $composableBuilder(column: $table.config, builder: (column) => ColumnFilters(column));

  Expression<bool> connectionsRefs(Expression<bool> Function($$ConnectionsTableFilterComposer f) f) {
    final $$ConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.terminalProfileId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TerminalProfilesTableOrderingComposer extends Composer<_$AppDatabase, $TerminalProfilesTable> {
  $$TerminalProfilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get config =>
      $composableBuilder(column: $table.config, builder: (column) => ColumnOrderings(column));
}

class $$TerminalProfilesTableAnnotationComposer extends Composer<_$AppDatabase, $TerminalProfilesTable> {
  $$TerminalProfilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name => $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get config => $composableBuilder(column: $table.config, builder: (column) => column);

  Expression<T> connectionsRefs<T extends Object>(Expression<T> Function($$ConnectionsTableAnnotationComposer a) f) {
    final $$ConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.terminalProfileId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TerminalProfilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TerminalProfilesTable,
          TerminalProfileRow,
          $$TerminalProfilesTableFilterComposer,
          $$TerminalProfilesTableOrderingComposer,
          $$TerminalProfilesTableAnnotationComposer,
          $$TerminalProfilesTableCreateCompanionBuilder,
          $$TerminalProfilesTableUpdateCompanionBuilder,
          (TerminalProfileRow, $$TerminalProfilesTableReferences),
          TerminalProfileRow,
          PrefetchHooks Function({bool connectionsRefs})
        > {
  $$TerminalProfilesTableTableManager(_$AppDatabase db, $TerminalProfilesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$TerminalProfilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$TerminalProfilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$TerminalProfilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<String> config = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => TerminalProfilesCompanion(id: id, name: name, config: config, rowid: rowid),
          createCompanionCallback: ({
            required String id,
            required String name,
            required String config,
            Value<int> rowid = const Value.absent(),
          }) => TerminalProfilesCompanion.insert(id: id, name: name, config: config, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TerminalProfilesTable, TerminalProfileRow>(table),
                  $$TerminalProfilesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({connectionsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (connectionsRefs) db.connections],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (connectionsRefs)
                    await $_getPrefetchedDataByColumns<
                      TerminalProfileRow,
                      $TerminalProfilesTable,
                      ConnectionRow,
                      $ConnectionsTable
                    >(
                      currentTable: table,
                      referencedTable: $$TerminalProfilesTableReferences._connectionsRefsTable(db),
                      managerFromTypedResult: (p0) => $$TerminalProfilesTableReferences(db, table, p0).connectionsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'terminal_profile_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$TerminalProfilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TerminalProfilesTable,
      TerminalProfileRow,
      $$TerminalProfilesTableFilterComposer,
      $$TerminalProfilesTableOrderingComposer,
      $$TerminalProfilesTableAnnotationComposer,
      $$TerminalProfilesTableCreateCompanionBuilder,
      $$TerminalProfilesTableUpdateCompanionBuilder,
      (TerminalProfileRow, $$TerminalProfilesTableReferences),
      TerminalProfileRow,
      PrefetchHooks Function({bool connectionsRefs})
    >;
typedef $$ConnectionsTableCreateCompanionBuilder = ConnectionsCompanion Function({
  required String id,
  required String name,
  required String host,
  Value<int> port,
  Value<String> username,
  Value<String> description,
  Value<String?> groupId,
  Value<String> tags,
  required String authMethod,
  Value<String?> credentialId,
  Value<String?> keyId,
  Value<String?> terminalProfileId,
  Value<String> startupCommand,
  Value<int> connectTimeoutSeconds,
  Value<int> keepAliveSeconds,
  Value<bool> compression,
  Value<String?> jumpHostId,
  Value<String> proxyJump,
  Value<String> environment,
  Value<String> metadata,
  Value<bool> favorite,
  Value<int> sortOrder,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> lastConnectedAt,
  Value<int> connectCount,
  Value<int> rowid,
});
typedef $$ConnectionsTableUpdateCompanionBuilder = ConnectionsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> host,
  Value<int> port,
  Value<String> username,
  Value<String> description,
  Value<String?> groupId,
  Value<String> tags,
  Value<String> authMethod,
  Value<String?> credentialId,
  Value<String?> keyId,
  Value<String?> terminalProfileId,
  Value<String> startupCommand,
  Value<int> connectTimeoutSeconds,
  Value<int> keepAliveSeconds,
  Value<bool> compression,
  Value<String?> jumpHostId,
  Value<String> proxyJump,
  Value<String> environment,
  Value<String> metadata,
  Value<bool> favorite,
  Value<int> sortOrder,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> lastConnectedAt,
  Value<int> connectCount,
  Value<int> rowid,
});

final class $$ConnectionsTableReferences extends BaseReferences<_$AppDatabase, $ConnectionsTable, ConnectionRow> {
  $$ConnectionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionGroupsTable _groupIdTable(_$AppDatabase db) =>
      db.connectionGroups.createAlias('connections__group_id__connection_groups__id');

  $$ConnectionGroupsTableProcessedTableManager? get groupId {
    final $_column = $_itemColumn<String>('group_id');
    if ($_column == null) return null;
    final manager = $$ConnectionGroupsTableTableManager(
      $_db,
      $_db.connectionGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_groupIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $CredentialsTable _credentialIdTable(_$AppDatabase db) =>
      db.credentials.createAlias('connections__credential_id__credentials__id');

  $$CredentialsTableProcessedTableManager? get credentialId {
    final $_column = $_itemColumn<String>('credential_id');
    if ($_column == null) return null;
    final manager = $$CredentialsTableTableManager($_db, $_db.credentials).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_credentialIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $SshKeysTable _keyIdTable(_$AppDatabase db) => db.sshKeys.createAlias('connections__key_id__ssh_keys__id');

  $$SshKeysTableProcessedTableManager? get keyId {
    final $_column = $_itemColumn<String>('key_id');
    if ($_column == null) return null;
    final manager = $$SshKeysTableTableManager($_db, $_db.sshKeys).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_keyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $TerminalProfilesTable _terminalProfileIdTable(_$AppDatabase db) =>
      db.terminalProfiles.createAlias('connections__terminal_profile_id__terminal_profiles__id');

  $$TerminalProfilesTableProcessedTableManager? get terminalProfileId {
    final $_column = $_itemColumn<String>('terminal_profile_id');
    if ($_column == null) return null;
    final manager = $$TerminalProfilesTableTableManager(
      $_db,
      $_db.terminalProfiles,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_terminalProfileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $ConnectionsTable _jumpHostIdTable(_$AppDatabase db) =>
      db.connections.createAlias('connections__jump_host_id__connections__id');

  $$ConnectionsTableProcessedTableManager? get jumpHostId {
    final $_column = $_itemColumn<String>('jump_host_id');
    if ($_column == null) return null;
    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_jumpHostIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$SessionHistoryTable, List<SessionHistoryRow>> _sessionHistoryRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.sessionHistory, aliasName: 'connections__id__session_history__connection_id');

  $$SessionHistoryTableProcessedTableManager get sessionHistoryRefs {
    final manager = $$SessionHistoryTableTableManager(
      $_db,
      $_db.sessionHistory,
    ).filter((f) => f.connectionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sessionHistoryRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$PortForwardsTable, List<PortForwardRow>> _portForwardsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.portForwards, aliasName: 'connections__id__port_forwards__connection_id');

  $$PortForwardsTableProcessedTableManager get portForwardsRefs {
    final manager = $$PortForwardsTableTableManager(
      $_db,
      $_db.portForwards,
    ).filter((f) => f.connectionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_portForwardsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$ConnectionsTableFilterComposer extends Composer<_$AppDatabase, $ConnectionsTable> {
  $$ConnectionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get host => $composableBuilder(column: $table.host, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get port => $composableBuilder(column: $table.port, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description =>
      $composableBuilder(column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tags => $composableBuilder(column: $table.tags, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get authMethod =>
      $composableBuilder(column: $table.authMethod, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get startupCommand =>
      $composableBuilder(column: $table.startupCommand, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get connectTimeoutSeconds =>
      $composableBuilder(column: $table.connectTimeoutSeconds, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get keepAliveSeconds =>
      $composableBuilder(column: $table.keepAliveSeconds, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get compression =>
      $composableBuilder(column: $table.compression, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get proxyJump =>
      $composableBuilder(column: $table.proxyJump, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get environment =>
      $composableBuilder(column: $table.environment, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get metadata =>
      $composableBuilder(column: $table.metadata, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastConnectedAt =>
      $composableBuilder(column: $table.lastConnectedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get connectCount =>
      $composableBuilder(column: $table.connectCount, builder: (column) => ColumnFilters(column));

  $$ConnectionGroupsTableFilterComposer get groupId {
    final $$ConnectionGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.connectionGroups,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupsTableFilterComposer(
            $db: $db,
            $table: $db.connectionGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CredentialsTableFilterComposer get credentialId {
    final $$CredentialsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.credentialId,
      referencedTable: $db.credentials,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$CredentialsTableFilterComposer(
            $db: $db,
            $table: $db.credentials,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$SshKeysTableFilterComposer get keyId {
    final $$SshKeysTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.keyId,
      referencedTable: $db.sshKeys,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SshKeysTableFilterComposer(
            $db: $db,
            $table: $db.sshKeys,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$TerminalProfilesTableFilterComposer get terminalProfileId {
    final $$TerminalProfilesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.terminalProfileId,
      referencedTable: $db.terminalProfiles,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$TerminalProfilesTableFilterComposer(
            $db: $db,
            $table: $db.terminalProfiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ConnectionsTableFilterComposer get jumpHostId {
    final $$ConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.jumpHostId,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> sessionHistoryRefs(Expression<bool> Function($$SessionHistoryTableFilterComposer f) f) {
    final $$SessionHistoryTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sessionHistory,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SessionHistoryTableFilterComposer(
            $db: $db,
            $table: $db.sessionHistory,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> portForwardsRefs(Expression<bool> Function($$PortForwardsTableFilterComposer f) f) {
    final $$PortForwardsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.portForwards,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$PortForwardsTableFilterComposer(
            $db: $db,
            $table: $db.portForwards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ConnectionsTableOrderingComposer extends Composer<_$AppDatabase, $ConnectionsTable> {
  $$ConnectionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get host =>
      $composableBuilder(column: $table.host, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get port =>
      $composableBuilder(column: $table.port, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description =>
      $composableBuilder(column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get authMethod =>
      $composableBuilder(column: $table.authMethod, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get startupCommand =>
      $composableBuilder(column: $table.startupCommand, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get connectTimeoutSeconds =>
      $composableBuilder(column: $table.connectTimeoutSeconds, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get keepAliveSeconds =>
      $composableBuilder(column: $table.keepAliveSeconds, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get compression =>
      $composableBuilder(column: $table.compression, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get proxyJump =>
      $composableBuilder(column: $table.proxyJump, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get environment =>
      $composableBuilder(column: $table.environment, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get metadata =>
      $composableBuilder(column: $table.metadata, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastConnectedAt =>
      $composableBuilder(column: $table.lastConnectedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get connectCount =>
      $composableBuilder(column: $table.connectCount, builder: (column) => ColumnOrderings(column));

  $$ConnectionGroupsTableOrderingComposer get groupId {
    final $$ConnectionGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.connectionGroups,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.connectionGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CredentialsTableOrderingComposer get credentialId {
    final $$CredentialsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.credentialId,
      referencedTable: $db.credentials,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$CredentialsTableOrderingComposer(
            $db: $db,
            $table: $db.credentials,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$SshKeysTableOrderingComposer get keyId {
    final $$SshKeysTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.keyId,
      referencedTable: $db.sshKeys,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SshKeysTableOrderingComposer(
            $db: $db,
            $table: $db.sshKeys,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$TerminalProfilesTableOrderingComposer get terminalProfileId {
    final $$TerminalProfilesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.terminalProfileId,
      referencedTable: $db.terminalProfiles,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$TerminalProfilesTableOrderingComposer(
            $db: $db,
            $table: $db.terminalProfiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ConnectionsTableOrderingComposer get jumpHostId {
    final $$ConnectionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.jumpHostId,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableOrderingComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ConnectionsTableAnnotationComposer extends Composer<_$AppDatabase, $ConnectionsTable> {
  $$ConnectionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name => $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get host => $composableBuilder(column: $table.host, builder: (column) => column);

  GeneratedColumn<int> get port => $composableBuilder(column: $table.port, builder: (column) => column);

  GeneratedColumn<String> get username => $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumn<String> get description =>
      $composableBuilder(column: $table.description, builder: (column) => column);

  GeneratedColumn<String> get tags => $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<String> get authMethod => $composableBuilder(column: $table.authMethod, builder: (column) => column);

  GeneratedColumn<String> get startupCommand =>
      $composableBuilder(column: $table.startupCommand, builder: (column) => column);

  GeneratedColumn<int> get connectTimeoutSeconds =>
      $composableBuilder(column: $table.connectTimeoutSeconds, builder: (column) => column);

  GeneratedColumn<int> get keepAliveSeconds =>
      $composableBuilder(column: $table.keepAliveSeconds, builder: (column) => column);

  GeneratedColumn<bool> get compression => $composableBuilder(column: $table.compression, builder: (column) => column);

  GeneratedColumn<String> get proxyJump => $composableBuilder(column: $table.proxyJump, builder: (column) => column);

  GeneratedColumn<String> get environment =>
      $composableBuilder(column: $table.environment, builder: (column) => column);

  GeneratedColumn<String> get metadata => $composableBuilder(column: $table.metadata, builder: (column) => column);

  GeneratedColumn<bool> get favorite => $composableBuilder(column: $table.favorite, builder: (column) => column);

  GeneratedColumn<int> get sortOrder => $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastConnectedAt =>
      $composableBuilder(column: $table.lastConnectedAt, builder: (column) => column);

  GeneratedColumn<int> get connectCount => $composableBuilder(column: $table.connectCount, builder: (column) => column);

  $$ConnectionGroupsTableAnnotationComposer get groupId {
    final $$ConnectionGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.connectionGroups,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.connectionGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CredentialsTableAnnotationComposer get credentialId {
    final $$CredentialsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.credentialId,
      referencedTable: $db.credentials,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$CredentialsTableAnnotationComposer(
            $db: $db,
            $table: $db.credentials,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$SshKeysTableAnnotationComposer get keyId {
    final $$SshKeysTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.keyId,
      referencedTable: $db.sshKeys,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SshKeysTableAnnotationComposer(
            $db: $db,
            $table: $db.sshKeys,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$TerminalProfilesTableAnnotationComposer get terminalProfileId {
    final $$TerminalProfilesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.terminalProfileId,
      referencedTable: $db.terminalProfiles,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$TerminalProfilesTableAnnotationComposer(
            $db: $db,
            $table: $db.terminalProfiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ConnectionsTableAnnotationComposer get jumpHostId {
    final $$ConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.jumpHostId,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> sessionHistoryRefs<T extends Object>(
    Expression<T> Function($$SessionHistoryTableAnnotationComposer a) f,
  ) {
    final $$SessionHistoryTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sessionHistory,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SessionHistoryTableAnnotationComposer(
            $db: $db,
            $table: $db.sessionHistory,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> portForwardsRefs<T extends Object>(Expression<T> Function($$PortForwardsTableAnnotationComposer a) f) {
    final $$PortForwardsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.portForwards,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$PortForwardsTableAnnotationComposer(
            $db: $db,
            $table: $db.portForwards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ConnectionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ConnectionsTable,
          ConnectionRow,
          $$ConnectionsTableFilterComposer,
          $$ConnectionsTableOrderingComposer,
          $$ConnectionsTableAnnotationComposer,
          $$ConnectionsTableCreateCompanionBuilder,
          $$ConnectionsTableUpdateCompanionBuilder,
          (ConnectionRow, $$ConnectionsTableReferences),
          ConnectionRow,
          PrefetchHooks Function({
            bool groupId,
            bool credentialId,
            bool keyId,
            bool terminalProfileId,
            bool jumpHostId,
            bool sessionHistoryRefs,
            bool portForwardsRefs,
          })
        > {
  $$ConnectionsTableTableManager(_$AppDatabase db, $ConnectionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$ConnectionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$ConnectionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$ConnectionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> host = const Value.absent(),
                Value<int> port = const Value.absent(),
                Value<String> username = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String?> groupId = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<String> authMethod = const Value.absent(),
                Value<String?> credentialId = const Value.absent(),
                Value<String?> keyId = const Value.absent(),
                Value<String?> terminalProfileId = const Value.absent(),
                Value<String> startupCommand = const Value.absent(),
                Value<int> connectTimeoutSeconds = const Value.absent(),
                Value<int> keepAliveSeconds = const Value.absent(),
                Value<bool> compression = const Value.absent(),
                Value<String?> jumpHostId = const Value.absent(),
                Value<String> proxyJump = const Value.absent(),
                Value<String> environment = const Value.absent(),
                Value<String> metadata = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> lastConnectedAt = const Value.absent(),
                Value<int> connectCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConnectionsCompanion(
                id: id,
                name: name,
                host: host,
                port: port,
                username: username,
                description: description,
                groupId: groupId,
                tags: tags,
                authMethod: authMethod,
                credentialId: credentialId,
                keyId: keyId,
                terminalProfileId: terminalProfileId,
                startupCommand: startupCommand,
                connectTimeoutSeconds: connectTimeoutSeconds,
                keepAliveSeconds: keepAliveSeconds,
                compression: compression,
                jumpHostId: jumpHostId,
                proxyJump: proxyJump,
                environment: environment,
                metadata: metadata,
                favorite: favorite,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastConnectedAt: lastConnectedAt,
                connectCount: connectCount,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String host,
                Value<int> port = const Value.absent(),
                Value<String> username = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String?> groupId = const Value.absent(),
                Value<String> tags = const Value.absent(),
                required String authMethod,
                Value<String?> credentialId = const Value.absent(),
                Value<String?> keyId = const Value.absent(),
                Value<String?> terminalProfileId = const Value.absent(),
                Value<String> startupCommand = const Value.absent(),
                Value<int> connectTimeoutSeconds = const Value.absent(),
                Value<int> keepAliveSeconds = const Value.absent(),
                Value<bool> compression = const Value.absent(),
                Value<String?> jumpHostId = const Value.absent(),
                Value<String> proxyJump = const Value.absent(),
                Value<String> environment = const Value.absent(),
                Value<String> metadata = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> lastConnectedAt = const Value.absent(),
                Value<int> connectCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConnectionsCompanion.insert(
                id: id,
                name: name,
                host: host,
                port: port,
                username: username,
                description: description,
                groupId: groupId,
                tags: tags,
                authMethod: authMethod,
                credentialId: credentialId,
                keyId: keyId,
                terminalProfileId: terminalProfileId,
                startupCommand: startupCommand,
                connectTimeoutSeconds: connectTimeoutSeconds,
                keepAliveSeconds: keepAliveSeconds,
                compression: compression,
                jumpHostId: jumpHostId,
                proxyJump: proxyJump,
                environment: environment,
                metadata: metadata,
                favorite: favorite,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastConnectedAt: lastConnectedAt,
                connectCount: connectCount,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable<$ConnectionsTable, ConnectionRow>(table), $$ConnectionsTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                groupId = false,
                credentialId = false,
                keyId = false,
                terminalProfileId = false,
                jumpHostId = false,
                sessionHistoryRefs = false,
                portForwardsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sessionHistoryRefs) db.sessionHistory,
                    if (portForwardsRefs) db.portForwards,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (groupId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.groupId,
                            referencedTable: $$ConnectionsTableReferences._groupIdTable(db),
                            referencedColumn: $$ConnectionsTableReferences._groupIdTable(db).id,
                          ) as T;
                        }
                        if (credentialId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.credentialId,
                            referencedTable: $$ConnectionsTableReferences._credentialIdTable(db),
                            referencedColumn: $$ConnectionsTableReferences._credentialIdTable(db).id,
                          ) as T;
                        }
                        if (keyId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.keyId,
                            referencedTable: $$ConnectionsTableReferences._keyIdTable(db),
                            referencedColumn: $$ConnectionsTableReferences._keyIdTable(db).id,
                          ) as T;
                        }
                        if (terminalProfileId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.terminalProfileId,
                            referencedTable: $$ConnectionsTableReferences._terminalProfileIdTable(db),
                            referencedColumn: $$ConnectionsTableReferences._terminalProfileIdTable(db).id,
                          ) as T;
                        }
                        if (jumpHostId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.jumpHostId,
                            referencedTable: $$ConnectionsTableReferences._jumpHostIdTable(db),
                            referencedColumn: $$ConnectionsTableReferences._jumpHostIdTable(db).id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (sessionHistoryRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionRow,
                          $ConnectionsTable,
                          SessionHistoryRow,
                          $SessionHistoryTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionsTableReferences._sessionHistoryRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConnectionsTableReferences(db, table, p0).sessionHistoryRefs,
                          currentColumn: 'id',
                          referencedColumn: 'connection_id',
                          typedResults: items,
                        ),
                      if (portForwardsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionRow,
                          $ConnectionsTable,
                          PortForwardRow,
                          $PortForwardsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionsTableReferences._portForwardsRefsTable(db),
                          managerFromTypedResult: (p0) => $$ConnectionsTableReferences(db, table, p0).portForwardsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'connection_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ConnectionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ConnectionsTable,
      ConnectionRow,
      $$ConnectionsTableFilterComposer,
      $$ConnectionsTableOrderingComposer,
      $$ConnectionsTableAnnotationComposer,
      $$ConnectionsTableCreateCompanionBuilder,
      $$ConnectionsTableUpdateCompanionBuilder,
      (ConnectionRow, $$ConnectionsTableReferences),
      ConnectionRow,
      PrefetchHooks Function({
        bool groupId,
        bool credentialId,
        bool keyId,
        bool terminalProfileId,
        bool jumpHostId,
        bool sessionHistoryRefs,
        bool portForwardsRefs,
      })
    >;
typedef $$KnownHostsTableCreateCompanionBuilder = KnownHostsCompanion Function({
  required String id,
  required String hostPattern,
  required String keyType,
  required String fingerprint,
  Value<String?> publicKeyBase64,
  Value<String> comment,
  Value<String> source,
  Value<bool> revoked,
  required DateTime createdAt,
  Value<DateTime?> lastSeenAt,
  Value<int> rowid,
});
typedef $$KnownHostsTableUpdateCompanionBuilder = KnownHostsCompanion Function({
  Value<String> id,
  Value<String> hostPattern,
  Value<String> keyType,
  Value<String> fingerprint,
  Value<String?> publicKeyBase64,
  Value<String> comment,
  Value<String> source,
  Value<bool> revoked,
  Value<DateTime> createdAt,
  Value<DateTime?> lastSeenAt,
  Value<int> rowid,
});

class $$KnownHostsTableFilterComposer extends Composer<_$AppDatabase, $KnownHostsTable> {
  $$KnownHostsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hostPattern =>
      $composableBuilder(column: $table.hostPattern, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get keyType =>
      $composableBuilder(column: $table.keyType, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get fingerprint =>
      $composableBuilder(column: $table.fingerprint, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get publicKeyBase64 =>
      $composableBuilder(column: $table.publicKeyBase64, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get comment =>
      $composableBuilder(column: $table.comment, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get revoked =>
      $composableBuilder(column: $table.revoked, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastSeenAt =>
      $composableBuilder(column: $table.lastSeenAt, builder: (column) => ColumnFilters(column));
}

class $$KnownHostsTableOrderingComposer extends Composer<_$AppDatabase, $KnownHostsTable> {
  $$KnownHostsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hostPattern =>
      $composableBuilder(column: $table.hostPattern, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get keyType =>
      $composableBuilder(column: $table.keyType, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get fingerprint =>
      $composableBuilder(column: $table.fingerprint, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get publicKeyBase64 =>
      $composableBuilder(column: $table.publicKeyBase64, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get comment =>
      $composableBuilder(column: $table.comment, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get revoked =>
      $composableBuilder(column: $table.revoked, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastSeenAt =>
      $composableBuilder(column: $table.lastSeenAt, builder: (column) => ColumnOrderings(column));
}

class $$KnownHostsTableAnnotationComposer extends Composer<_$AppDatabase, $KnownHostsTable> {
  $$KnownHostsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hostPattern =>
      $composableBuilder(column: $table.hostPattern, builder: (column) => column);

  GeneratedColumn<String> get keyType => $composableBuilder(column: $table.keyType, builder: (column) => column);

  GeneratedColumn<String> get fingerprint =>
      $composableBuilder(column: $table.fingerprint, builder: (column) => column);

  GeneratedColumn<String> get publicKeyBase64 =>
      $composableBuilder(column: $table.publicKeyBase64, builder: (column) => column);

  GeneratedColumn<String> get comment => $composableBuilder(column: $table.comment, builder: (column) => column);

  GeneratedColumn<String> get source => $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<bool> get revoked => $composableBuilder(column: $table.revoked, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastSeenAt =>
      $composableBuilder(column: $table.lastSeenAt, builder: (column) => column);
}

class $$KnownHostsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $KnownHostsTable,
          KnownHostRow,
          $$KnownHostsTableFilterComposer,
          $$KnownHostsTableOrderingComposer,
          $$KnownHostsTableAnnotationComposer,
          $$KnownHostsTableCreateCompanionBuilder,
          $$KnownHostsTableUpdateCompanionBuilder,
          (KnownHostRow, BaseReferences<_$AppDatabase, $KnownHostsTable, KnownHostRow>),
          KnownHostRow,
          PrefetchHooks Function()
        > {
  $$KnownHostsTableTableManager(_$AppDatabase db, $KnownHostsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$KnownHostsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$KnownHostsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$KnownHostsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hostPattern = const Value.absent(),
                Value<String> keyType = const Value.absent(),
                Value<String> fingerprint = const Value.absent(),
                Value<String?> publicKeyBase64 = const Value.absent(),
                Value<String> comment = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<bool> revoked = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime?> lastSeenAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => KnownHostsCompanion(
                id: id,
                hostPattern: hostPattern,
                keyType: keyType,
                fingerprint: fingerprint,
                publicKeyBase64: publicKeyBase64,
                comment: comment,
                source: source,
                revoked: revoked,
                createdAt: createdAt,
                lastSeenAt: lastSeenAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String hostPattern,
                required String keyType,
                required String fingerprint,
                Value<String?> publicKeyBase64 = const Value.absent(),
                Value<String> comment = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<bool> revoked = const Value.absent(),
                required DateTime createdAt,
                Value<DateTime?> lastSeenAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => KnownHostsCompanion.insert(
                id: id,
                hostPattern: hostPattern,
                keyType: keyType,
                fingerprint: fingerprint,
                publicKeyBase64: publicKeyBase64,
                comment: comment,
                source: source,
                revoked: revoked,
                createdAt: createdAt,
                lastSeenAt: lastSeenAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$KnownHostsTable, KnownHostRow>(table),
                  BaseReferences<_$AppDatabase, $KnownHostsTable, KnownHostRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$KnownHostsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $KnownHostsTable,
      KnownHostRow,
      $$KnownHostsTableFilterComposer,
      $$KnownHostsTableOrderingComposer,
      $$KnownHostsTableAnnotationComposer,
      $$KnownHostsTableCreateCompanionBuilder,
      $$KnownHostsTableUpdateCompanionBuilder,
      (KnownHostRow, BaseReferences<_$AppDatabase, $KnownHostsTable, KnownHostRow>),
      KnownHostRow,
      PrefetchHooks Function()
    >;
typedef $$SessionHistoryTableCreateCompanionBuilder = SessionHistoryCompanion Function({
  required String id,
  Value<String?> connectionId,
  required String host,
  required int port,
  required String username,
  required DateTime startedAt,
  Value<DateTime?> endedAt,
  required String outcome,
  Value<String?> errorMessage,
  Value<int?> latencyMs,
  Value<int> rowid,
});
typedef $$SessionHistoryTableUpdateCompanionBuilder = SessionHistoryCompanion Function({
  Value<String> id,
  Value<String?> connectionId,
  Value<String> host,
  Value<int> port,
  Value<String> username,
  Value<DateTime> startedAt,
  Value<DateTime?> endedAt,
  Value<String> outcome,
  Value<String?> errorMessage,
  Value<int?> latencyMs,
  Value<int> rowid,
});

final class $$SessionHistoryTableReferences
    extends BaseReferences<_$AppDatabase, $SessionHistoryTable, SessionHistoryRow> {
  $$SessionHistoryTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionsTable _connectionIdTable(_$AppDatabase db) =>
      db.connections.createAlias('session_history__connection_id__connections__id');

  $$ConnectionsTableProcessedTableManager? get connectionId {
    final $_column = $_itemColumn<String>('connection_id');
    if ($_column == null) return null;
    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_connectionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$SessionHistoryTableFilterComposer extends Composer<_$AppDatabase, $SessionHistoryTable> {
  $$SessionHistoryTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get host => $composableBuilder(column: $table.host, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get port => $composableBuilder(column: $table.port, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get endedAt =>
      $composableBuilder(column: $table.endedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get outcome =>
      $composableBuilder(column: $table.outcome, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get errorMessage =>
      $composableBuilder(column: $table.errorMessage, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get latencyMs =>
      $composableBuilder(column: $table.latencyMs, builder: (column) => ColumnFilters(column));

  $$ConnectionsTableFilterComposer get connectionId {
    final $$ConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.connectionId,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SessionHistoryTableOrderingComposer extends Composer<_$AppDatabase, $SessionHistoryTable> {
  $$SessionHistoryTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get host =>
      $composableBuilder(column: $table.host, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get port =>
      $composableBuilder(column: $table.port, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get endedAt =>
      $composableBuilder(column: $table.endedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get outcome =>
      $composableBuilder(column: $table.outcome, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get errorMessage =>
      $composableBuilder(column: $table.errorMessage, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get latencyMs =>
      $composableBuilder(column: $table.latencyMs, builder: (column) => ColumnOrderings(column));

  $$ConnectionsTableOrderingComposer get connectionId {
    final $$ConnectionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.connectionId,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableOrderingComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SessionHistoryTableAnnotationComposer extends Composer<_$AppDatabase, $SessionHistoryTable> {
  $$SessionHistoryTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get host => $composableBuilder(column: $table.host, builder: (column) => column);

  GeneratedColumn<int> get port => $composableBuilder(column: $table.port, builder: (column) => column);

  GeneratedColumn<String> get username => $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumn<DateTime> get startedAt => $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get endedAt => $composableBuilder(column: $table.endedAt, builder: (column) => column);

  GeneratedColumn<String> get outcome => $composableBuilder(column: $table.outcome, builder: (column) => column);

  GeneratedColumn<String> get errorMessage =>
      $composableBuilder(column: $table.errorMessage, builder: (column) => column);

  GeneratedColumn<int> get latencyMs => $composableBuilder(column: $table.latencyMs, builder: (column) => column);

  $$ConnectionsTableAnnotationComposer get connectionId {
    final $$ConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.connectionId,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SessionHistoryTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SessionHistoryTable,
          SessionHistoryRow,
          $$SessionHistoryTableFilterComposer,
          $$SessionHistoryTableOrderingComposer,
          $$SessionHistoryTableAnnotationComposer,
          $$SessionHistoryTableCreateCompanionBuilder,
          $$SessionHistoryTableUpdateCompanionBuilder,
          (SessionHistoryRow, $$SessionHistoryTableReferences),
          SessionHistoryRow,
          PrefetchHooks Function({bool connectionId})
        > {
  $$SessionHistoryTableTableManager(_$AppDatabase db, $SessionHistoryTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$SessionHistoryTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$SessionHistoryTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$SessionHistoryTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> connectionId = const Value.absent(),
                Value<String> host = const Value.absent(),
                Value<int> port = const Value.absent(),
                Value<String> username = const Value.absent(),
                Value<DateTime> startedAt = const Value.absent(),
                Value<DateTime?> endedAt = const Value.absent(),
                Value<String> outcome = const Value.absent(),
                Value<String?> errorMessage = const Value.absent(),
                Value<int?> latencyMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SessionHistoryCompanion(
                id: id,
                connectionId: connectionId,
                host: host,
                port: port,
                username: username,
                startedAt: startedAt,
                endedAt: endedAt,
                outcome: outcome,
                errorMessage: errorMessage,
                latencyMs: latencyMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> connectionId = const Value.absent(),
                required String host,
                required int port,
                required String username,
                required DateTime startedAt,
                Value<DateTime?> endedAt = const Value.absent(),
                required String outcome,
                Value<String?> errorMessage = const Value.absent(),
                Value<int?> latencyMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SessionHistoryCompanion.insert(
                id: id,
                connectionId: connectionId,
                host: host,
                port: port,
                username: username,
                startedAt: startedAt,
                endedAt: endedAt,
                outcome: outcome,
                errorMessage: errorMessage,
                latencyMs: latencyMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SessionHistoryTable, SessionHistoryRow>(table),
                  $$SessionHistoryTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({connectionId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (connectionId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.connectionId,
                        referencedTable: $$SessionHistoryTableReferences._connectionIdTable(db),
                        referencedColumn: $$SessionHistoryTableReferences._connectionIdTable(db).id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$SessionHistoryTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SessionHistoryTable,
      SessionHistoryRow,
      $$SessionHistoryTableFilterComposer,
      $$SessionHistoryTableOrderingComposer,
      $$SessionHistoryTableAnnotationComposer,
      $$SessionHistoryTableCreateCompanionBuilder,
      $$SessionHistoryTableUpdateCompanionBuilder,
      (SessionHistoryRow, $$SessionHistoryTableReferences),
      SessionHistoryRow,
      PrefetchHooks Function({bool connectionId})
    >;
typedef $$PortForwardsTableCreateCompanionBuilder = PortForwardsCompanion Function({
  required String id,
  required String connectionId,
  Value<String> name,
  required String type,
  required String bindHost,
  required int bindPort,
  Value<String> targetHost,
  Value<int> targetPort,
  Value<bool> autoStart,
  required DateTime createdAt,
  Value<int> rowid,
});
typedef $$PortForwardsTableUpdateCompanionBuilder = PortForwardsCompanion Function({
  Value<String> id,
  Value<String> connectionId,
  Value<String> name,
  Value<String> type,
  Value<String> bindHost,
  Value<int> bindPort,
  Value<String> targetHost,
  Value<int> targetPort,
  Value<bool> autoStart,
  Value<DateTime> createdAt,
  Value<int> rowid,
});

final class $$PortForwardsTableReferences extends BaseReferences<_$AppDatabase, $PortForwardsTable, PortForwardRow> {
  $$PortForwardsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionsTable _connectionIdTable(_$AppDatabase db) =>
      db.connections.createAlias('port_forwards__connection_id__connections__id');

  $$ConnectionsTableProcessedTableManager get connectionId {
    final $_column = $_itemColumn<String>('connection_id')!;

    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_connectionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$PortForwardsTableFilterComposer extends Composer<_$AppDatabase, $PortForwardsTable> {
  $$PortForwardsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get type => $composableBuilder(column: $table.type, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get bindHost =>
      $composableBuilder(column: $table.bindHost, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get bindPort =>
      $composableBuilder(column: $table.bindPort, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get targetHost =>
      $composableBuilder(column: $table.targetHost, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get targetPort =>
      $composableBuilder(column: $table.targetPort, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get autoStart =>
      $composableBuilder(column: $table.autoStart, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  $$ConnectionsTableFilterComposer get connectionId {
    final $$ConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.connectionId,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PortForwardsTableOrderingComposer extends Composer<_$AppDatabase, $PortForwardsTable> {
  $$PortForwardsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get bindHost =>
      $composableBuilder(column: $table.bindHost, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get bindPort =>
      $composableBuilder(column: $table.bindPort, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get targetHost =>
      $composableBuilder(column: $table.targetHost, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get targetPort =>
      $composableBuilder(column: $table.targetPort, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get autoStart =>
      $composableBuilder(column: $table.autoStart, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  $$ConnectionsTableOrderingComposer get connectionId {
    final $$ConnectionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.connectionId,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableOrderingComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PortForwardsTableAnnotationComposer extends Composer<_$AppDatabase, $PortForwardsTable> {
  $$PortForwardsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name => $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get type => $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get bindHost => $composableBuilder(column: $table.bindHost, builder: (column) => column);

  GeneratedColumn<int> get bindPort => $composableBuilder(column: $table.bindPort, builder: (column) => column);

  GeneratedColumn<String> get targetHost => $composableBuilder(column: $table.targetHost, builder: (column) => column);

  GeneratedColumn<int> get targetPort => $composableBuilder(column: $table.targetPort, builder: (column) => column);

  GeneratedColumn<bool> get autoStart => $composableBuilder(column: $table.autoStart, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$ConnectionsTableAnnotationComposer get connectionId {
    final $$ConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.connectionId,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.connections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PortForwardsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PortForwardsTable,
          PortForwardRow,
          $$PortForwardsTableFilterComposer,
          $$PortForwardsTableOrderingComposer,
          $$PortForwardsTableAnnotationComposer,
          $$PortForwardsTableCreateCompanionBuilder,
          $$PortForwardsTableUpdateCompanionBuilder,
          (PortForwardRow, $$PortForwardsTableReferences),
          PortForwardRow,
          PrefetchHooks Function({bool connectionId})
        > {
  $$PortForwardsTableTableManager(_$AppDatabase db, $PortForwardsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$PortForwardsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$PortForwardsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$PortForwardsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> connectionId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> bindHost = const Value.absent(),
                Value<int> bindPort = const Value.absent(),
                Value<String> targetHost = const Value.absent(),
                Value<int> targetPort = const Value.absent(),
                Value<bool> autoStart = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PortForwardsCompanion(
                id: id,
                connectionId: connectionId,
                name: name,
                type: type,
                bindHost: bindHost,
                bindPort: bindPort,
                targetHost: targetHost,
                targetPort: targetPort,
                autoStart: autoStart,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String connectionId,
                Value<String> name = const Value.absent(),
                required String type,
                required String bindHost,
                required int bindPort,
                Value<String> targetHost = const Value.absent(),
                Value<int> targetPort = const Value.absent(),
                Value<bool> autoStart = const Value.absent(),
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => PortForwardsCompanion.insert(
                id: id,
                connectionId: connectionId,
                name: name,
                type: type,
                bindHost: bindHost,
                bindPort: bindPort,
                targetHost: targetHost,
                targetPort: targetPort,
                autoStart: autoStart,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PortForwardsTable, PortForwardRow>(table),
                  $$PortForwardsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({connectionId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (connectionId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.connectionId,
                        referencedTable: $$PortForwardsTableReferences._connectionIdTable(db),
                        referencedColumn: $$PortForwardsTableReferences._connectionIdTable(db).id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PortForwardsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PortForwardsTable,
      PortForwardRow,
      $$PortForwardsTableFilterComposer,
      $$PortForwardsTableOrderingComposer,
      $$PortForwardsTableAnnotationComposer,
      $$PortForwardsTableCreateCompanionBuilder,
      $$PortForwardsTableUpdateCompanionBuilder,
      (PortForwardRow, $$PortForwardsTableReferences),
      PortForwardRow,
      PrefetchHooks Function({bool connectionId})
    >;
typedef $$SnippetsTableCreateCompanionBuilder = SnippetsCompanion Function({
  required String id,
  required String name,
  required String command,
  Value<String> description,
  Value<String> folder,
  Value<String> tags,
  Value<bool> alwaysConfirm,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> useCount,
  Value<int> rowid,
});
typedef $$SnippetsTableUpdateCompanionBuilder = SnippetsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> command,
  Value<String> description,
  Value<String> folder,
  Value<String> tags,
  Value<bool> alwaysConfirm,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int> useCount,
  Value<int> rowid,
});

class $$SnippetsTableFilterComposer extends Composer<_$AppDatabase, $SnippetsTable> {
  $$SnippetsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get command =>
      $composableBuilder(column: $table.command, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description =>
      $composableBuilder(column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get folder =>
      $composableBuilder(column: $table.folder, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tags => $composableBuilder(column: $table.tags, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get alwaysConfirm =>
      $composableBuilder(column: $table.alwaysConfirm, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get useCount =>
      $composableBuilder(column: $table.useCount, builder: (column) => ColumnFilters(column));
}

class $$SnippetsTableOrderingComposer extends Composer<_$AppDatabase, $SnippetsTable> {
  $$SnippetsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get command =>
      $composableBuilder(column: $table.command, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description =>
      $composableBuilder(column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get folder =>
      $composableBuilder(column: $table.folder, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get alwaysConfirm =>
      $composableBuilder(column: $table.alwaysConfirm, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get useCount =>
      $composableBuilder(column: $table.useCount, builder: (column) => ColumnOrderings(column));
}

class $$SnippetsTableAnnotationComposer extends Composer<_$AppDatabase, $SnippetsTable> {
  $$SnippetsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name => $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get command => $composableBuilder(column: $table.command, builder: (column) => column);

  GeneratedColumn<String> get description =>
      $composableBuilder(column: $table.description, builder: (column) => column);

  GeneratedColumn<String> get folder => $composableBuilder(column: $table.folder, builder: (column) => column);

  GeneratedColumn<String> get tags => $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<bool> get alwaysConfirm =>
      $composableBuilder(column: $table.alwaysConfirm, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get useCount => $composableBuilder(column: $table.useCount, builder: (column) => column);
}

class $$SnippetsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SnippetsTable,
          SnippetRow,
          $$SnippetsTableFilterComposer,
          $$SnippetsTableOrderingComposer,
          $$SnippetsTableAnnotationComposer,
          $$SnippetsTableCreateCompanionBuilder,
          $$SnippetsTableUpdateCompanionBuilder,
          (SnippetRow, BaseReferences<_$AppDatabase, $SnippetsTable, SnippetRow>),
          SnippetRow,
          PrefetchHooks Function()
        > {
  $$SnippetsTableTableManager(_$AppDatabase db, $SnippetsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$SnippetsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$SnippetsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$SnippetsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> command = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String> folder = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<bool> alwaysConfirm = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> useCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SnippetsCompanion(
                id: id,
                name: name,
                command: command,
                description: description,
                folder: folder,
                tags: tags,
                alwaysConfirm: alwaysConfirm,
                createdAt: createdAt,
                updatedAt: updatedAt,
                useCount: useCount,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String command,
                Value<String> description = const Value.absent(),
                Value<String> folder = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<bool> alwaysConfirm = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> useCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SnippetsCompanion.insert(
                id: id,
                name: name,
                command: command,
                description: description,
                folder: folder,
                tags: tags,
                alwaysConfirm: alwaysConfirm,
                createdAt: createdAt,
                updatedAt: updatedAt,
                useCount: useCount,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SnippetsTable, SnippetRow>(table),
                  BaseReferences<_$AppDatabase, $SnippetsTable, SnippetRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SnippetsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SnippetsTable,
      SnippetRow,
      $$SnippetsTableFilterComposer,
      $$SnippetsTableOrderingComposer,
      $$SnippetsTableAnnotationComposer,
      $$SnippetsTableCreateCompanionBuilder,
      $$SnippetsTableUpdateCompanionBuilder,
      (SnippetRow, BaseReferences<_$AppDatabase, $SnippetsTable, SnippetRow>),
      SnippetRow,
      PrefetchHooks Function()
    >;
typedef $$AppSettingsTableTableCreateCompanionBuilder = AppSettingsTableCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$AppSettingsTableTableUpdateCompanionBuilder = AppSettingsTableCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$AppSettingsTableTableFilterComposer extends Composer<_$AppDatabase, $AppSettingsTableTable> {
  $$AppSettingsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnFilters(column));
}

class $$AppSettingsTableTableOrderingComposer extends Composer<_$AppDatabase, $AppSettingsTableTable> {
  $$AppSettingsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnOrderings(column));
}

class $$AppSettingsTableTableAnnotationComposer extends Composer<_$AppDatabase, $AppSettingsTableTable> {
  $$AppSettingsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key => $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value => $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$AppSettingsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppSettingsTableTable,
          SettingRow,
          $$AppSettingsTableTableFilterComposer,
          $$AppSettingsTableTableOrderingComposer,
          $$AppSettingsTableTableAnnotationComposer,
          $$AppSettingsTableTableCreateCompanionBuilder,
          $$AppSettingsTableTableUpdateCompanionBuilder,
          (SettingRow, BaseReferences<_$AppDatabase, $AppSettingsTableTable, SettingRow>),
          SettingRow,
          PrefetchHooks Function()
        > {
  $$AppSettingsTableTableTableManager(_$AppDatabase db, $AppSettingsTableTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$AppSettingsTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$AppSettingsTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$AppSettingsTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => AppSettingsTableCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => AppSettingsTableCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppSettingsTableTable, SettingRow>(table),
                  BaseReferences<_$AppDatabase, $AppSettingsTableTable, SettingRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppSettingsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppSettingsTableTable,
      SettingRow,
      $$AppSettingsTableTableFilterComposer,
      $$AppSettingsTableTableOrderingComposer,
      $$AppSettingsTableTableAnnotationComposer,
      $$AppSettingsTableTableCreateCompanionBuilder,
      $$AppSettingsTableTableUpdateCompanionBuilder,
      (SettingRow, BaseReferences<_$AppDatabase, $AppSettingsTableTable, SettingRow>),
      SettingRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ConnectionGroupsTableTableManager get connectionGroups =>
      $$ConnectionGroupsTableTableManager(_db, _db.connectionGroups);
  $$CredentialsTableTableManager get credentials => $$CredentialsTableTableManager(_db, _db.credentials);
  $$SshKeysTableTableManager get sshKeys => $$SshKeysTableTableManager(_db, _db.sshKeys);
  $$TerminalProfilesTableTableManager get terminalProfiles =>
      $$TerminalProfilesTableTableManager(_db, _db.terminalProfiles);
  $$ConnectionsTableTableManager get connections => $$ConnectionsTableTableManager(_db, _db.connections);
  $$KnownHostsTableTableManager get knownHosts => $$KnownHostsTableTableManager(_db, _db.knownHosts);
  $$SessionHistoryTableTableManager get sessionHistory => $$SessionHistoryTableTableManager(_db, _db.sessionHistory);
  $$PortForwardsTableTableManager get portForwards => $$PortForwardsTableTableManager(_db, _db.portForwards);
  $$SnippetsTableTableManager get snippets => $$SnippetsTableTableManager(_db, _db.snippets);
  $$AppSettingsTableTableTableManager get appSettingsTable =>
      $$AppSettingsTableTableTableManager(_db, _db.appSettingsTable);
}
