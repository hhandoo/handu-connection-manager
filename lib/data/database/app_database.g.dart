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
  static const VerificationMeta _certificateMeta = const VerificationMeta('certificate');
  @override
  late final GeneratedColumn<String> certificate = GeneratedColumn<String>(
    'certificate',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _certificatePathMeta = const VerificationMeta('certificatePath');
  @override
  late final GeneratedColumn<String> certificatePath = GeneratedColumn<String>(
    'certificate_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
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
    certificate,
    certificatePath,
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
    if (data.containsKey('certificate')) {
      context.handle(_certificateMeta, certificate.isAcceptableOrUnknown(data['certificate']!, _certificateMeta));
    }
    if (data.containsKey('certificate_path')) {
      context.handle(
        _certificatePathMeta,
        certificatePath.isAcceptableOrUnknown(data['certificate_path']!, _certificatePathMeta),
      );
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
      certificate: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}certificate']),
      certificatePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}certificate_path'],
      ),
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

  /// An OpenSSH user certificate for the key, one line. Public. Schema v4.
  final String? certificate;

  /// A certificate file read at every connection. Schema v4.
  final String? certificatePath;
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
    this.certificate,
    this.certificatePath,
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
    if (!nullToAbsent || certificate != null) {
      map['certificate'] = Variable<String>(certificate);
    }
    if (!nullToAbsent || certificatePath != null) {
      map['certificate_path'] = Variable<String>(certificatePath);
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
      certificate: certificate == null && nullToAbsent ? const Value.absent() : Value(certificate),
      certificatePath: certificatePath == null && nullToAbsent ? const Value.absent() : Value(certificatePath),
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
      certificate: serializer.fromJson<String?>(json['certificate']),
      certificatePath: serializer.fromJson<String?>(json['certificatePath']),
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
      'certificate': serializer.toJson<String?>(certificate),
      'certificatePath': serializer.toJson<String?>(certificatePath),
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
    Value<String?> certificate = const Value.absent(),
    Value<String?> certificatePath = const Value.absent(),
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
    certificate: certificate.present ? certificate.value : this.certificate,
    certificatePath: certificatePath.present ? certificatePath.value : this.certificatePath,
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
      certificate: data.certificate.present ? data.certificate.value : this.certificate,
      certificatePath: data.certificatePath.present ? data.certificatePath.value : this.certificatePath,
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
          ..write('lastUsedAt: $lastUsedAt, ')
          ..write('certificate: $certificate, ')
          ..write('certificatePath: $certificatePath')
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
    certificate,
    certificatePath,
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
          other.lastUsedAt == this.lastUsedAt &&
          other.certificate == this.certificate &&
          other.certificatePath == this.certificatePath);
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
  final Value<String?> certificate;
  final Value<String?> certificatePath;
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
    this.certificate = const Value.absent(),
    this.certificatePath = const Value.absent(),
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
    this.certificate = const Value.absent(),
    this.certificatePath = const Value.absent(),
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
    Expression<String>? certificate,
    Expression<String>? certificatePath,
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
      if (certificate != null) 'certificate': certificate,
      if (certificatePath != null) 'certificate_path': certificatePath,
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
    Value<String?>? certificate,
    Value<String?>? certificatePath,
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
      certificate: certificate ?? this.certificate,
      certificatePath: certificatePath ?? this.certificatePath,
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
    if (certificate.present) {
      map['certificate'] = Variable<String>(certificate.value);
    }
    if (certificatePath.present) {
      map['certificate_path'] = Variable<String>(certificatePath.value);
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
          ..write('certificate: $certificate, ')
          ..write('certificatePath: $certificatePath, ')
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

class $NetworkProxiesTable extends NetworkProxies with TableInfo<$NetworkProxiesTable, NetworkProxyRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NetworkProxiesTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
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
  static const VerificationMeta _remoteDnsMeta = const VerificationMeta('remoteDns');
  @override
  late final GeneratedColumn<bool> remoteDns = GeneratedColumn<bool>(
    'remote_dns',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("remote_dns" IN (0, 1))'),
    defaultValue: const Constant(true),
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    type,
    host,
    port,
    username,
    credentialId,
    remoteDns,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'network_proxies';
  @override
  VerificationContext validateIntegrity(Insertable<NetworkProxyRow> instance, {bool isInserting = false}) {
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
    if (data.containsKey('type')) {
      context.handle(_typeMeta, type.isAcceptableOrUnknown(data['type']!, _typeMeta));
    } else if (isInserting) {
      context.missing(_typeMeta);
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
    }
    if (data.containsKey('credential_id')) {
      context.handle(_credentialIdMeta, credentialId.isAcceptableOrUnknown(data['credential_id']!, _credentialIdMeta));
    }
    if (data.containsKey('remote_dns')) {
      context.handle(_remoteDnsMeta, remoteDns.isAcceptableOrUnknown(data['remote_dns']!, _remoteDnsMeta));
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  NetworkProxyRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return NetworkProxyRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      type: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}type'])!,
      host: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}host'])!,
      port: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}port'])!,
      username: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}username'])!,
      credentialId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}credential_id']),
      remoteDns: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}remote_dns'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $NetworkProxiesTable createAlias(String alias) {
    return $NetworkProxiesTable(attachedDatabase, alias);
  }
}

class NetworkProxyRow extends DataClass implements Insertable<NetworkProxyRow> {
  final String id;
  final String name;

  /// `socks5` or `http`.
  final String type;
  final String host;
  final int port;
  final String username;
  final String? credentialId;
  final bool remoteDns;
  final DateTime createdAt;
  final DateTime updatedAt;
  const NetworkProxyRow({
    required this.id,
    required this.name,
    required this.type,
    required this.host,
    required this.port,
    required this.username,
    this.credentialId,
    required this.remoteDns,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['type'] = Variable<String>(type);
    map['host'] = Variable<String>(host);
    map['port'] = Variable<int>(port);
    map['username'] = Variable<String>(username);
    if (!nullToAbsent || credentialId != null) {
      map['credential_id'] = Variable<String>(credentialId);
    }
    map['remote_dns'] = Variable<bool>(remoteDns);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  NetworkProxiesCompanion toCompanion(bool nullToAbsent) {
    return NetworkProxiesCompanion(
      id: Value(id),
      name: Value(name),
      type: Value(type),
      host: Value(host),
      port: Value(port),
      username: Value(username),
      credentialId: credentialId == null && nullToAbsent ? const Value.absent() : Value(credentialId),
      remoteDns: Value(remoteDns),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory NetworkProxyRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NetworkProxyRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      type: serializer.fromJson<String>(json['type']),
      host: serializer.fromJson<String>(json['host']),
      port: serializer.fromJson<int>(json['port']),
      username: serializer.fromJson<String>(json['username']),
      credentialId: serializer.fromJson<String?>(json['credentialId']),
      remoteDns: serializer.fromJson<bool>(json['remoteDns']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'type': serializer.toJson<String>(type),
      'host': serializer.toJson<String>(host),
      'port': serializer.toJson<int>(port),
      'username': serializer.toJson<String>(username),
      'credentialId': serializer.toJson<String?>(credentialId),
      'remoteDns': serializer.toJson<bool>(remoteDns),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  NetworkProxyRow copyWith({
    String? id,
    String? name,
    String? type,
    String? host,
    int? port,
    String? username,
    Value<String?> credentialId = const Value.absent(),
    bool? remoteDns,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => NetworkProxyRow(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    host: host ?? this.host,
    port: port ?? this.port,
    username: username ?? this.username,
    credentialId: credentialId.present ? credentialId.value : this.credentialId,
    remoteDns: remoteDns ?? this.remoteDns,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  NetworkProxyRow copyWithCompanion(NetworkProxiesCompanion data) {
    return NetworkProxyRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      type: data.type.present ? data.type.value : this.type,
      host: data.host.present ? data.host.value : this.host,
      port: data.port.present ? data.port.value : this.port,
      username: data.username.present ? data.username.value : this.username,
      credentialId: data.credentialId.present ? data.credentialId.value : this.credentialId,
      remoteDns: data.remoteDns.present ? data.remoteDns.value : this.remoteDns,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NetworkProxyRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('username: $username, ')
          ..write('credentialId: $credentialId, ')
          ..write('remoteDns: $remoteDns, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, type, host, port, username, credentialId, remoteDns, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NetworkProxyRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.type == this.type &&
          other.host == this.host &&
          other.port == this.port &&
          other.username == this.username &&
          other.credentialId == this.credentialId &&
          other.remoteDns == this.remoteDns &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class NetworkProxiesCompanion extends UpdateCompanion<NetworkProxyRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> type;
  final Value<String> host;
  final Value<int> port;
  final Value<String> username;
  final Value<String?> credentialId;
  final Value<bool> remoteDns;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const NetworkProxiesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.type = const Value.absent(),
    this.host = const Value.absent(),
    this.port = const Value.absent(),
    this.username = const Value.absent(),
    this.credentialId = const Value.absent(),
    this.remoteDns = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  NetworkProxiesCompanion.insert({
    required String id,
    required String name,
    required String type,
    required String host,
    required int port,
    this.username = const Value.absent(),
    this.credentialId = const Value.absent(),
    this.remoteDns = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       type = Value(type),
       host = Value(host),
       port = Value(port),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<NetworkProxyRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? type,
    Expression<String>? host,
    Expression<int>? port,
    Expression<String>? username,
    Expression<String>? credentialId,
    Expression<bool>? remoteDns,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (type != null) 'type': type,
      if (host != null) 'host': host,
      if (port != null) 'port': port,
      if (username != null) 'username': username,
      if (credentialId != null) 'credential_id': credentialId,
      if (remoteDns != null) 'remote_dns': remoteDns,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  NetworkProxiesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? type,
    Value<String>? host,
    Value<int>? port,
    Value<String>? username,
    Value<String?>? credentialId,
    Value<bool>? remoteDns,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return NetworkProxiesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      credentialId: credentialId ?? this.credentialId,
      remoteDns: remoteDns ?? this.remoteDns,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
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
    if (type.present) {
      map['type'] = Variable<String>(type.value);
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
    if (credentialId.present) {
      map['credential_id'] = Variable<String>(credentialId.value);
    }
    if (remoteDns.present) {
      map['remote_dns'] = Variable<bool>(remoteDns.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NetworkProxiesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('username: $username, ')
          ..write('credentialId: $credentialId, ')
          ..write('remoteDns: $remoteDns, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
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
  static const VerificationMeta _executionPolicyMeta = const VerificationMeta('executionPolicy');
  @override
  late final GeneratedColumn<String> executionPolicy = GeneratedColumn<String>(
    'execution_policy',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('approval'),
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
  static const VerificationMeta _agentForwardingMeta = const VerificationMeta('agentForwarding');
  @override
  late final GeneratedColumn<String> agentForwarding = GeneratedColumn<String>(
    'agent_forwarding',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('off'),
  );
  static const VerificationMeta _proxyIdMeta = const VerificationMeta('proxyId');
  @override
  late final GeneratedColumn<String> proxyId = GeneratedColumn<String>(
    'proxy_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES network_proxies (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _envVarsMeta = const VerificationMeta('envVars');
  @override
  late final GeneratedColumn<String> envVars = GeneratedColumn<String>(
    'env_vars',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _agentKeyFingerprintMeta = const VerificationMeta('agentKeyFingerprint');
  @override
  late final GeneratedColumn<String> agentKeyFingerprint = GeneratedColumn<String>(
    'agent_key_fingerprint',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _inheritedFieldsMeta = const VerificationMeta('inheritedFields');
  @override
  late final GeneratedColumn<String> inheritedFields = GeneratedColumn<String>(
    'inherited_fields',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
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
    executionPolicy,
    metadata,
    favorite,
    sortOrder,
    createdAt,
    updatedAt,
    lastConnectedAt,
    connectCount,
    agentForwarding,
    proxyId,
    envVars,
    agentKeyFingerprint,
    inheritedFields,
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
    if (data.containsKey('execution_policy')) {
      context.handle(
        _executionPolicyMeta,
        executionPolicy.isAcceptableOrUnknown(data['execution_policy']!, _executionPolicyMeta),
      );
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
    if (data.containsKey('agent_forwarding')) {
      context.handle(
        _agentForwardingMeta,
        agentForwarding.isAcceptableOrUnknown(data['agent_forwarding']!, _agentForwardingMeta),
      );
    }
    if (data.containsKey('proxy_id')) {
      context.handle(_proxyIdMeta, proxyId.isAcceptableOrUnknown(data['proxy_id']!, _proxyIdMeta));
    }
    if (data.containsKey('env_vars')) {
      context.handle(_envVarsMeta, envVars.isAcceptableOrUnknown(data['env_vars']!, _envVarsMeta));
    }
    if (data.containsKey('agent_key_fingerprint')) {
      context.handle(
        _agentKeyFingerprintMeta,
        agentKeyFingerprint.isAcceptableOrUnknown(data['agent_key_fingerprint']!, _agentKeyFingerprintMeta),
      );
    }
    if (data.containsKey('inherited_fields')) {
      context.handle(
        _inheritedFieldsMeta,
        inheritedFields.isAcceptableOrUnknown(data['inherited_fields']!, _inheritedFieldsMeta),
      );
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
      executionPolicy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}execution_policy'],
      )!,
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
      agentForwarding: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_forwarding'],
      )!,
      proxyId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}proxy_id']),
      envVars: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}env_vars'])!,
      agentKeyFingerprint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_key_fingerprint'],
      ),
      inheritedFields: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}inherited_fields'],
      )!,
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

  /// `ExecutionPolicy` name: what the app may run here without a terminal.
  /// Added in schema v2.
  final String executionPolicy;

  /// JSON object of string → string.
  final String metadata;
  final bool favorite;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastConnectedAt;
  final int connectCount;

  /// `AgentForwarding` name. Schema v4; 'off' for existing rows.
  final String agentForwarding;

  /// A saved proxy to connect through. Schema v4.
  final String? proxyId;

  /// JSON array of `ConnectionEnvVar`; secret values are stored empty (they
  /// live in the credential store). Schema v4.
  final String envVars;

  /// Offer only this agent key (`SHA256:` fingerprint). Schema v4.
  final String? agentKeyFingerprint;

  /// JSON array of `InheritableField` names taken from the group. Schema v4;
  /// empty, so nothing is inherited, for existing rows.
  final String inheritedFields;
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
    required this.executionPolicy,
    required this.metadata,
    required this.favorite,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.lastConnectedAt,
    required this.connectCount,
    required this.agentForwarding,
    this.proxyId,
    required this.envVars,
    this.agentKeyFingerprint,
    required this.inheritedFields,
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
    map['execution_policy'] = Variable<String>(executionPolicy);
    map['metadata'] = Variable<String>(metadata);
    map['favorite'] = Variable<bool>(favorite);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || lastConnectedAt != null) {
      map['last_connected_at'] = Variable<DateTime>(lastConnectedAt);
    }
    map['connect_count'] = Variable<int>(connectCount);
    map['agent_forwarding'] = Variable<String>(agentForwarding);
    if (!nullToAbsent || proxyId != null) {
      map['proxy_id'] = Variable<String>(proxyId);
    }
    map['env_vars'] = Variable<String>(envVars);
    if (!nullToAbsent || agentKeyFingerprint != null) {
      map['agent_key_fingerprint'] = Variable<String>(agentKeyFingerprint);
    }
    map['inherited_fields'] = Variable<String>(inheritedFields);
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
      executionPolicy: Value(executionPolicy),
      metadata: Value(metadata),
      favorite: Value(favorite),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      lastConnectedAt: lastConnectedAt == null && nullToAbsent ? const Value.absent() : Value(lastConnectedAt),
      connectCount: Value(connectCount),
      agentForwarding: Value(agentForwarding),
      proxyId: proxyId == null && nullToAbsent ? const Value.absent() : Value(proxyId),
      envVars: Value(envVars),
      agentKeyFingerprint: agentKeyFingerprint == null && nullToAbsent
          ? const Value.absent()
          : Value(agentKeyFingerprint),
      inheritedFields: Value(inheritedFields),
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
      executionPolicy: serializer.fromJson<String>(json['executionPolicy']),
      metadata: serializer.fromJson<String>(json['metadata']),
      favorite: serializer.fromJson<bool>(json['favorite']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      lastConnectedAt: serializer.fromJson<DateTime?>(json['lastConnectedAt']),
      connectCount: serializer.fromJson<int>(json['connectCount']),
      agentForwarding: serializer.fromJson<String>(json['agentForwarding']),
      proxyId: serializer.fromJson<String?>(json['proxyId']),
      envVars: serializer.fromJson<String>(json['envVars']),
      agentKeyFingerprint: serializer.fromJson<String?>(json['agentKeyFingerprint']),
      inheritedFields: serializer.fromJson<String>(json['inheritedFields']),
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
      'executionPolicy': serializer.toJson<String>(executionPolicy),
      'metadata': serializer.toJson<String>(metadata),
      'favorite': serializer.toJson<bool>(favorite),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'lastConnectedAt': serializer.toJson<DateTime?>(lastConnectedAt),
      'connectCount': serializer.toJson<int>(connectCount),
      'agentForwarding': serializer.toJson<String>(agentForwarding),
      'proxyId': serializer.toJson<String?>(proxyId),
      'envVars': serializer.toJson<String>(envVars),
      'agentKeyFingerprint': serializer.toJson<String?>(agentKeyFingerprint),
      'inheritedFields': serializer.toJson<String>(inheritedFields),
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
    String? executionPolicy,
    String? metadata,
    bool? favorite,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> lastConnectedAt = const Value.absent(),
    int? connectCount,
    String? agentForwarding,
    Value<String?> proxyId = const Value.absent(),
    String? envVars,
    Value<String?> agentKeyFingerprint = const Value.absent(),
    String? inheritedFields,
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
    executionPolicy: executionPolicy ?? this.executionPolicy,
    metadata: metadata ?? this.metadata,
    favorite: favorite ?? this.favorite,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastConnectedAt: lastConnectedAt.present ? lastConnectedAt.value : this.lastConnectedAt,
    connectCount: connectCount ?? this.connectCount,
    agentForwarding: agentForwarding ?? this.agentForwarding,
    proxyId: proxyId.present ? proxyId.value : this.proxyId,
    envVars: envVars ?? this.envVars,
    agentKeyFingerprint: agentKeyFingerprint.present ? agentKeyFingerprint.value : this.agentKeyFingerprint,
    inheritedFields: inheritedFields ?? this.inheritedFields,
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
      executionPolicy: data.executionPolicy.present ? data.executionPolicy.value : this.executionPolicy,
      metadata: data.metadata.present ? data.metadata.value : this.metadata,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      lastConnectedAt: data.lastConnectedAt.present ? data.lastConnectedAt.value : this.lastConnectedAt,
      connectCount: data.connectCount.present ? data.connectCount.value : this.connectCount,
      agentForwarding: data.agentForwarding.present ? data.agentForwarding.value : this.agentForwarding,
      proxyId: data.proxyId.present ? data.proxyId.value : this.proxyId,
      envVars: data.envVars.present ? data.envVars.value : this.envVars,
      agentKeyFingerprint: data.agentKeyFingerprint.present ? data.agentKeyFingerprint.value : this.agentKeyFingerprint,
      inheritedFields: data.inheritedFields.present ? data.inheritedFields.value : this.inheritedFields,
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
          ..write('executionPolicy: $executionPolicy, ')
          ..write('metadata: $metadata, ')
          ..write('favorite: $favorite, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastConnectedAt: $lastConnectedAt, ')
          ..write('connectCount: $connectCount, ')
          ..write('agentForwarding: $agentForwarding, ')
          ..write('proxyId: $proxyId, ')
          ..write('envVars: $envVars, ')
          ..write('agentKeyFingerprint: $agentKeyFingerprint, ')
          ..write('inheritedFields: $inheritedFields')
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
    executionPolicy,
    metadata,
    favorite,
    sortOrder,
    createdAt,
    updatedAt,
    lastConnectedAt,
    connectCount,
    agentForwarding,
    proxyId,
    envVars,
    agentKeyFingerprint,
    inheritedFields,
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
          other.executionPolicy == this.executionPolicy &&
          other.metadata == this.metadata &&
          other.favorite == this.favorite &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.lastConnectedAt == this.lastConnectedAt &&
          other.connectCount == this.connectCount &&
          other.agentForwarding == this.agentForwarding &&
          other.proxyId == this.proxyId &&
          other.envVars == this.envVars &&
          other.agentKeyFingerprint == this.agentKeyFingerprint &&
          other.inheritedFields == this.inheritedFields);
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
  final Value<String> executionPolicy;
  final Value<String> metadata;
  final Value<bool> favorite;
  final Value<int> sortOrder;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> lastConnectedAt;
  final Value<int> connectCount;
  final Value<String> agentForwarding;
  final Value<String?> proxyId;
  final Value<String> envVars;
  final Value<String?> agentKeyFingerprint;
  final Value<String> inheritedFields;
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
    this.executionPolicy = const Value.absent(),
    this.metadata = const Value.absent(),
    this.favorite = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.lastConnectedAt = const Value.absent(),
    this.connectCount = const Value.absent(),
    this.agentForwarding = const Value.absent(),
    this.proxyId = const Value.absent(),
    this.envVars = const Value.absent(),
    this.agentKeyFingerprint = const Value.absent(),
    this.inheritedFields = const Value.absent(),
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
    this.executionPolicy = const Value.absent(),
    this.metadata = const Value.absent(),
    this.favorite = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.lastConnectedAt = const Value.absent(),
    this.connectCount = const Value.absent(),
    this.agentForwarding = const Value.absent(),
    this.proxyId = const Value.absent(),
    this.envVars = const Value.absent(),
    this.agentKeyFingerprint = const Value.absent(),
    this.inheritedFields = const Value.absent(),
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
    Expression<String>? executionPolicy,
    Expression<String>? metadata,
    Expression<bool>? favorite,
    Expression<int>? sortOrder,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? lastConnectedAt,
    Expression<int>? connectCount,
    Expression<String>? agentForwarding,
    Expression<String>? proxyId,
    Expression<String>? envVars,
    Expression<String>? agentKeyFingerprint,
    Expression<String>? inheritedFields,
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
      if (executionPolicy != null) 'execution_policy': executionPolicy,
      if (metadata != null) 'metadata': metadata,
      if (favorite != null) 'favorite': favorite,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (lastConnectedAt != null) 'last_connected_at': lastConnectedAt,
      if (connectCount != null) 'connect_count': connectCount,
      if (agentForwarding != null) 'agent_forwarding': agentForwarding,
      if (proxyId != null) 'proxy_id': proxyId,
      if (envVars != null) 'env_vars': envVars,
      if (agentKeyFingerprint != null) 'agent_key_fingerprint': agentKeyFingerprint,
      if (inheritedFields != null) 'inherited_fields': inheritedFields,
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
    Value<String>? executionPolicy,
    Value<String>? metadata,
    Value<bool>? favorite,
    Value<int>? sortOrder,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? lastConnectedAt,
    Value<int>? connectCount,
    Value<String>? agentForwarding,
    Value<String?>? proxyId,
    Value<String>? envVars,
    Value<String?>? agentKeyFingerprint,
    Value<String>? inheritedFields,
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
      executionPolicy: executionPolicy ?? this.executionPolicy,
      metadata: metadata ?? this.metadata,
      favorite: favorite ?? this.favorite,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      connectCount: connectCount ?? this.connectCount,
      agentForwarding: agentForwarding ?? this.agentForwarding,
      proxyId: proxyId ?? this.proxyId,
      envVars: envVars ?? this.envVars,
      agentKeyFingerprint: agentKeyFingerprint ?? this.agentKeyFingerprint,
      inheritedFields: inheritedFields ?? this.inheritedFields,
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
    if (executionPolicy.present) {
      map['execution_policy'] = Variable<String>(executionPolicy.value);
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
    if (agentForwarding.present) {
      map['agent_forwarding'] = Variable<String>(agentForwarding.value);
    }
    if (proxyId.present) {
      map['proxy_id'] = Variable<String>(proxyId.value);
    }
    if (envVars.present) {
      map['env_vars'] = Variable<String>(envVars.value);
    }
    if (agentKeyFingerprint.present) {
      map['agent_key_fingerprint'] = Variable<String>(agentKeyFingerprint.value);
    }
    if (inheritedFields.present) {
      map['inherited_fields'] = Variable<String>(inheritedFields.value);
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
          ..write('executionPolicy: $executionPolicy, ')
          ..write('metadata: $metadata, ')
          ..write('favorite: $favorite, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastConnectedAt: $lastConnectedAt, ')
          ..write('connectCount: $connectCount, ')
          ..write('agentForwarding: $agentForwarding, ')
          ..write('proxyId: $proxyId, ')
          ..write('envVars: $envVars, ')
          ..write('agentKeyFingerprint: $agentKeyFingerprint, ')
          ..write('inheritedFields: $inheritedFields, ')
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

class $ActivityEventsTable extends ActivityEvents with TableInfo<$ActivityEventsTable, ActivityEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ActivityEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'),
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<DateTime> at = GeneratedColumn<DateTime>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta('category');
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _actionMeta = const VerificationMeta('action');
  @override
  late final GeneratedColumn<String> action = GeneratedColumn<String>(
    'action',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
  static const VerificationMeta _targetMeta = const VerificationMeta('target');
  @override
  late final GeneratedColumn<String> target = GeneratedColumn<String>(
    'target',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta('summary');
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _detailsMeta = const VerificationMeta('details');
  @override
  late final GeneratedColumn<String> details = GeneratedColumn<String>(
    'details',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta('durationMs');
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _jobIdMeta = const VerificationMeta('jobId');
  @override
  late final GeneratedColumn<String> jobId = GeneratedColumn<String>(
    'job_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    at,
    category,
    action,
    outcome,
    connectionId,
    target,
    summary,
    details,
    durationMs,
    jobId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'activity_events';
  @override
  VerificationContext validateIntegrity(Insertable<ActivityEventRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    if (data.containsKey('category')) {
      context.handle(_categoryMeta, category.isAcceptableOrUnknown(data['category']!, _categoryMeta));
    } else if (isInserting) {
      context.missing(_categoryMeta);
    }
    if (data.containsKey('action')) {
      context.handle(_actionMeta, action.isAcceptableOrUnknown(data['action']!, _actionMeta));
    } else if (isInserting) {
      context.missing(_actionMeta);
    }
    if (data.containsKey('outcome')) {
      context.handle(_outcomeMeta, outcome.isAcceptableOrUnknown(data['outcome']!, _outcomeMeta));
    } else if (isInserting) {
      context.missing(_outcomeMeta);
    }
    if (data.containsKey('connection_id')) {
      context.handle(_connectionIdMeta, connectionId.isAcceptableOrUnknown(data['connection_id']!, _connectionIdMeta));
    }
    if (data.containsKey('target')) {
      context.handle(_targetMeta, target.isAcceptableOrUnknown(data['target']!, _targetMeta));
    }
    if (data.containsKey('summary')) {
      context.handle(_summaryMeta, summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta));
    } else if (isInserting) {
      context.missing(_summaryMeta);
    }
    if (data.containsKey('details')) {
      context.handle(_detailsMeta, details.isAcceptableOrUnknown(data['details']!, _detailsMeta));
    }
    if (data.containsKey('duration_ms')) {
      context.handle(_durationMsMeta, durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta));
    }
    if (data.containsKey('job_id')) {
      context.handle(_jobIdMeta, jobId.isAcceptableOrUnknown(data['job_id']!, _jobIdMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ActivityEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ActivityEventRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      at: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}at'])!,
      category: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}category'])!,
      action: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}action'])!,
      outcome: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}outcome'])!,
      connectionId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}connection_id']),
      target: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}target'])!,
      summary: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}summary'])!,
      details: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}details'])!,
      durationMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}duration_ms']),
      jobId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}job_id']),
    );
  }

  @override
  $ActivityEventsTable createAlias(String alias) {
    return $ActivityEventsTable(attachedDatabase, alias);
  }
}

class ActivityEventRow extends DataClass implements Insertable<ActivityEventRow> {
  final int id;
  final DateTime at;
  final String category;
  final String action;
  final String outcome;
  final String? connectionId;

  /// What the action was applied to, for display: `deploy@web-1:22`, a path.
  final String target;
  final String summary;

  /// JSON object of string → string.
  final String details;
  final int? durationMs;
  final String? jobId;
  const ActivityEventRow({
    required this.id,
    required this.at,
    required this.category,
    required this.action,
    required this.outcome,
    this.connectionId,
    required this.target,
    required this.summary,
    required this.details,
    this.durationMs,
    this.jobId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['at'] = Variable<DateTime>(at);
    map['category'] = Variable<String>(category);
    map['action'] = Variable<String>(action);
    map['outcome'] = Variable<String>(outcome);
    if (!nullToAbsent || connectionId != null) {
      map['connection_id'] = Variable<String>(connectionId);
    }
    map['target'] = Variable<String>(target);
    map['summary'] = Variable<String>(summary);
    map['details'] = Variable<String>(details);
    if (!nullToAbsent || durationMs != null) {
      map['duration_ms'] = Variable<int>(durationMs);
    }
    if (!nullToAbsent || jobId != null) {
      map['job_id'] = Variable<String>(jobId);
    }
    return map;
  }

  ActivityEventsCompanion toCompanion(bool nullToAbsent) {
    return ActivityEventsCompanion(
      id: Value(id),
      at: Value(at),
      category: Value(category),
      action: Value(action),
      outcome: Value(outcome),
      connectionId: connectionId == null && nullToAbsent ? const Value.absent() : Value(connectionId),
      target: Value(target),
      summary: Value(summary),
      details: Value(details),
      durationMs: durationMs == null && nullToAbsent ? const Value.absent() : Value(durationMs),
      jobId: jobId == null && nullToAbsent ? const Value.absent() : Value(jobId),
    );
  }

  factory ActivityEventRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ActivityEventRow(
      id: serializer.fromJson<int>(json['id']),
      at: serializer.fromJson<DateTime>(json['at']),
      category: serializer.fromJson<String>(json['category']),
      action: serializer.fromJson<String>(json['action']),
      outcome: serializer.fromJson<String>(json['outcome']),
      connectionId: serializer.fromJson<String?>(json['connectionId']),
      target: serializer.fromJson<String>(json['target']),
      summary: serializer.fromJson<String>(json['summary']),
      details: serializer.fromJson<String>(json['details']),
      durationMs: serializer.fromJson<int?>(json['durationMs']),
      jobId: serializer.fromJson<String?>(json['jobId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'at': serializer.toJson<DateTime>(at),
      'category': serializer.toJson<String>(category),
      'action': serializer.toJson<String>(action),
      'outcome': serializer.toJson<String>(outcome),
      'connectionId': serializer.toJson<String?>(connectionId),
      'target': serializer.toJson<String>(target),
      'summary': serializer.toJson<String>(summary),
      'details': serializer.toJson<String>(details),
      'durationMs': serializer.toJson<int?>(durationMs),
      'jobId': serializer.toJson<String?>(jobId),
    };
  }

  ActivityEventRow copyWith({
    int? id,
    DateTime? at,
    String? category,
    String? action,
    String? outcome,
    Value<String?> connectionId = const Value.absent(),
    String? target,
    String? summary,
    String? details,
    Value<int?> durationMs = const Value.absent(),
    Value<String?> jobId = const Value.absent(),
  }) => ActivityEventRow(
    id: id ?? this.id,
    at: at ?? this.at,
    category: category ?? this.category,
    action: action ?? this.action,
    outcome: outcome ?? this.outcome,
    connectionId: connectionId.present ? connectionId.value : this.connectionId,
    target: target ?? this.target,
    summary: summary ?? this.summary,
    details: details ?? this.details,
    durationMs: durationMs.present ? durationMs.value : this.durationMs,
    jobId: jobId.present ? jobId.value : this.jobId,
  );
  ActivityEventRow copyWithCompanion(ActivityEventsCompanion data) {
    return ActivityEventRow(
      id: data.id.present ? data.id.value : this.id,
      at: data.at.present ? data.at.value : this.at,
      category: data.category.present ? data.category.value : this.category,
      action: data.action.present ? data.action.value : this.action,
      outcome: data.outcome.present ? data.outcome.value : this.outcome,
      connectionId: data.connectionId.present ? data.connectionId.value : this.connectionId,
      target: data.target.present ? data.target.value : this.target,
      summary: data.summary.present ? data.summary.value : this.summary,
      details: data.details.present ? data.details.value : this.details,
      durationMs: data.durationMs.present ? data.durationMs.value : this.durationMs,
      jobId: data.jobId.present ? data.jobId.value : this.jobId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ActivityEventRow(')
          ..write('id: $id, ')
          ..write('at: $at, ')
          ..write('category: $category, ')
          ..write('action: $action, ')
          ..write('outcome: $outcome, ')
          ..write('connectionId: $connectionId, ')
          ..write('target: $target, ')
          ..write('summary: $summary, ')
          ..write('details: $details, ')
          ..write('durationMs: $durationMs, ')
          ..write('jobId: $jobId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, at, category, action, outcome, connectionId, target, summary, details, durationMs, jobId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ActivityEventRow &&
          other.id == this.id &&
          other.at == this.at &&
          other.category == this.category &&
          other.action == this.action &&
          other.outcome == this.outcome &&
          other.connectionId == this.connectionId &&
          other.target == this.target &&
          other.summary == this.summary &&
          other.details == this.details &&
          other.durationMs == this.durationMs &&
          other.jobId == this.jobId);
}

class ActivityEventsCompanion extends UpdateCompanion<ActivityEventRow> {
  final Value<int> id;
  final Value<DateTime> at;
  final Value<String> category;
  final Value<String> action;
  final Value<String> outcome;
  final Value<String?> connectionId;
  final Value<String> target;
  final Value<String> summary;
  final Value<String> details;
  final Value<int?> durationMs;
  final Value<String?> jobId;
  const ActivityEventsCompanion({
    this.id = const Value.absent(),
    this.at = const Value.absent(),
    this.category = const Value.absent(),
    this.action = const Value.absent(),
    this.outcome = const Value.absent(),
    this.connectionId = const Value.absent(),
    this.target = const Value.absent(),
    this.summary = const Value.absent(),
    this.details = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.jobId = const Value.absent(),
  });
  ActivityEventsCompanion.insert({
    this.id = const Value.absent(),
    required DateTime at,
    required String category,
    required String action,
    required String outcome,
    this.connectionId = const Value.absent(),
    this.target = const Value.absent(),
    required String summary,
    this.details = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.jobId = const Value.absent(),
  }) : at = Value(at),
       category = Value(category),
       action = Value(action),
       outcome = Value(outcome),
       summary = Value(summary);
  static Insertable<ActivityEventRow> custom({
    Expression<int>? id,
    Expression<DateTime>? at,
    Expression<String>? category,
    Expression<String>? action,
    Expression<String>? outcome,
    Expression<String>? connectionId,
    Expression<String>? target,
    Expression<String>? summary,
    Expression<String>? details,
    Expression<int>? durationMs,
    Expression<String>? jobId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (at != null) 'at': at,
      if (category != null) 'category': category,
      if (action != null) 'action': action,
      if (outcome != null) 'outcome': outcome,
      if (connectionId != null) 'connection_id': connectionId,
      if (target != null) 'target': target,
      if (summary != null) 'summary': summary,
      if (details != null) 'details': details,
      if (durationMs != null) 'duration_ms': durationMs,
      if (jobId != null) 'job_id': jobId,
    });
  }

  ActivityEventsCompanion copyWith({
    Value<int>? id,
    Value<DateTime>? at,
    Value<String>? category,
    Value<String>? action,
    Value<String>? outcome,
    Value<String?>? connectionId,
    Value<String>? target,
    Value<String>? summary,
    Value<String>? details,
    Value<int?>? durationMs,
    Value<String?>? jobId,
  }) {
    return ActivityEventsCompanion(
      id: id ?? this.id,
      at: at ?? this.at,
      category: category ?? this.category,
      action: action ?? this.action,
      outcome: outcome ?? this.outcome,
      connectionId: connectionId ?? this.connectionId,
      target: target ?? this.target,
      summary: summary ?? this.summary,
      details: details ?? this.details,
      durationMs: durationMs ?? this.durationMs,
      jobId: jobId ?? this.jobId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (at.present) {
      map['at'] = Variable<DateTime>(at.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (action.present) {
      map['action'] = Variable<String>(action.value);
    }
    if (outcome.present) {
      map['outcome'] = Variable<String>(outcome.value);
    }
    if (connectionId.present) {
      map['connection_id'] = Variable<String>(connectionId.value);
    }
    if (target.present) {
      map['target'] = Variable<String>(target.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (details.present) {
      map['details'] = Variable<String>(details.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (jobId.present) {
      map['job_id'] = Variable<String>(jobId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ActivityEventsCompanion(')
          ..write('id: $id, ')
          ..write('at: $at, ')
          ..write('category: $category, ')
          ..write('action: $action, ')
          ..write('outcome: $outcome, ')
          ..write('connectionId: $connectionId, ')
          ..write('target: $target, ')
          ..write('summary: $summary, ')
          ..write('details: $details, ')
          ..write('durationMs: $durationMs, ')
          ..write('jobId: $jobId')
          ..write(')'))
        .toString();
  }
}

class $JobsTable extends Jobs with TableInfo<$JobsTable, JobRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $JobsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _executionModeMeta = const VerificationMeta('executionMode');
  @override
  late final GeneratedColumn<String> executionMode = GeneratedColumn<String>(
    'execution_mode',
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
  static const VerificationMeta _paramsMeta = const VerificationMeta('params');
  @override
  late final GeneratedColumn<String> params = GeneratedColumn<String>(
    'params',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _resultMeta = const VerificationMeta('result');
  @override
  late final GeneratedColumn<String> result = GeneratedColumn<String>(
    'result',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _progressMeta = const VerificationMeta('progress');
  @override
  late final GeneratedColumn<double> progress = GeneratedColumn<double>(
    'progress',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _progressLabelMeta = const VerificationMeta('progressLabel');
  @override
  late final GeneratedColumn<String> progressLabel = GeneratedColumn<String>(
    'progress_label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _attemptsMeta = const VerificationMeta('attempts');
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _maxAttemptsMeta = const VerificationMeta('maxAttempts');
  @override
  late final GeneratedColumn<int> maxAttempts = GeneratedColumn<int>(
    'max_attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _timeoutSecondsMeta = const VerificationMeta('timeoutSeconds');
  @override
  late final GeneratedColumn<int> timeoutSeconds = GeneratedColumn<int>(
    'timeout_seconds',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _idempotentMeta = const VerificationMeta('idempotent');
  @override
  late final GeneratedColumn<bool> idempotent = GeneratedColumn<bool>(
    'idempotent',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("idempotent" IN (0, 1))'),
    defaultValue: const Constant(false),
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
  static const VerificationMeta _startedAtMeta = const VerificationMeta('startedAt');
  @override
  late final GeneratedColumn<DateTime> startedAt = GeneratedColumn<DateTime>(
    'started_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _finishedAtMeta = const VerificationMeta('finishedAt');
  @override
  late final GeneratedColumn<DateTime> finishedAt = GeneratedColumn<DateTime>(
    'finished_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    kind,
    title,
    state,
    executionMode,
    connectionId,
    params,
    result,
    progress,
    progressLabel,
    attempts,
    maxAttempts,
    timeoutSeconds,
    idempotent,
    errorMessage,
    createdAt,
    updatedAt,
    startedAt,
    finishedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'jobs';
  @override
  VerificationContext validateIntegrity(Insertable<JobRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(_kindMeta, kind.isAcceptableOrUnknown(data['kind']!, _kindMeta));
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('state')) {
      context.handle(_stateMeta, state.isAcceptableOrUnknown(data['state']!, _stateMeta));
    } else if (isInserting) {
      context.missing(_stateMeta);
    }
    if (data.containsKey('execution_mode')) {
      context.handle(
        _executionModeMeta,
        executionMode.isAcceptableOrUnknown(data['execution_mode']!, _executionModeMeta),
      );
    } else if (isInserting) {
      context.missing(_executionModeMeta);
    }
    if (data.containsKey('connection_id')) {
      context.handle(_connectionIdMeta, connectionId.isAcceptableOrUnknown(data['connection_id']!, _connectionIdMeta));
    }
    if (data.containsKey('params')) {
      context.handle(_paramsMeta, params.isAcceptableOrUnknown(data['params']!, _paramsMeta));
    }
    if (data.containsKey('result')) {
      context.handle(_resultMeta, result.isAcceptableOrUnknown(data['result']!, _resultMeta));
    }
    if (data.containsKey('progress')) {
      context.handle(_progressMeta, progress.isAcceptableOrUnknown(data['progress']!, _progressMeta));
    }
    if (data.containsKey('progress_label')) {
      context.handle(
        _progressLabelMeta,
        progressLabel.isAcceptableOrUnknown(data['progress_label']!, _progressLabelMeta),
      );
    }
    if (data.containsKey('attempts')) {
      context.handle(_attemptsMeta, attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta));
    }
    if (data.containsKey('max_attempts')) {
      context.handle(_maxAttemptsMeta, maxAttempts.isAcceptableOrUnknown(data['max_attempts']!, _maxAttemptsMeta));
    }
    if (data.containsKey('timeout_seconds')) {
      context.handle(
        _timeoutSecondsMeta,
        timeoutSeconds.isAcceptableOrUnknown(data['timeout_seconds']!, _timeoutSecondsMeta),
      );
    }
    if (data.containsKey('idempotent')) {
      context.handle(_idempotentMeta, idempotent.isAcceptableOrUnknown(data['idempotent']!, _idempotentMeta));
    }
    if (data.containsKey('error_message')) {
      context.handle(_errorMessageMeta, errorMessage.isAcceptableOrUnknown(data['error_message']!, _errorMessageMeta));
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
    if (data.containsKey('started_at')) {
      context.handle(_startedAtMeta, startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta));
    }
    if (data.containsKey('finished_at')) {
      context.handle(_finishedAtMeta, finishedAt.isAcceptableOrUnknown(data['finished_at']!, _finishedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  JobRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return JobRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      kind: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      state: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}state'])!,
      executionMode: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}execution_mode'])!,
      connectionId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}connection_id']),
      params: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}params'])!,
      result: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}result']),
      progress: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}progress']),
      progressLabel: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}progress_label'])!,
      attempts: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}attempts'])!,
      maxAttempts: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}max_attempts'])!,
      timeoutSeconds: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}timeout_seconds']),
      idempotent: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}idempotent'])!,
      errorMessage: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}error_message']),
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
      startedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}started_at']),
      finishedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}finished_at']),
    );
  }

  @override
  $JobsTable createAlias(String alias) {
    return $JobsTable(attachedDatabase, alias);
  }
}

class JobRow extends DataClass implements Insertable<JobRow> {
  final String id;
  final String kind;
  final String title;
  final String state;
  final String executionMode;
  final String? connectionId;
  final String params;
  final String? result;
  final double? progress;
  final String progressLabel;
  final int attempts;
  final int maxAttempts;
  final int? timeoutSeconds;
  final bool idempotent;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  const JobRow({
    required this.id,
    required this.kind,
    required this.title,
    required this.state,
    required this.executionMode,
    this.connectionId,
    required this.params,
    this.result,
    this.progress,
    required this.progressLabel,
    required this.attempts,
    required this.maxAttempts,
    this.timeoutSeconds,
    required this.idempotent,
    this.errorMessage,
    required this.createdAt,
    required this.updatedAt,
    this.startedAt,
    this.finishedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['kind'] = Variable<String>(kind);
    map['title'] = Variable<String>(title);
    map['state'] = Variable<String>(state);
    map['execution_mode'] = Variable<String>(executionMode);
    if (!nullToAbsent || connectionId != null) {
      map['connection_id'] = Variable<String>(connectionId);
    }
    map['params'] = Variable<String>(params);
    if (!nullToAbsent || result != null) {
      map['result'] = Variable<String>(result);
    }
    if (!nullToAbsent || progress != null) {
      map['progress'] = Variable<double>(progress);
    }
    map['progress_label'] = Variable<String>(progressLabel);
    map['attempts'] = Variable<int>(attempts);
    map['max_attempts'] = Variable<int>(maxAttempts);
    if (!nullToAbsent || timeoutSeconds != null) {
      map['timeout_seconds'] = Variable<int>(timeoutSeconds);
    }
    map['idempotent'] = Variable<bool>(idempotent);
    if (!nullToAbsent || errorMessage != null) {
      map['error_message'] = Variable<String>(errorMessage);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || startedAt != null) {
      map['started_at'] = Variable<DateTime>(startedAt);
    }
    if (!nullToAbsent || finishedAt != null) {
      map['finished_at'] = Variable<DateTime>(finishedAt);
    }
    return map;
  }

  JobsCompanion toCompanion(bool nullToAbsent) {
    return JobsCompanion(
      id: Value(id),
      kind: Value(kind),
      title: Value(title),
      state: Value(state),
      executionMode: Value(executionMode),
      connectionId: connectionId == null && nullToAbsent ? const Value.absent() : Value(connectionId),
      params: Value(params),
      result: result == null && nullToAbsent ? const Value.absent() : Value(result),
      progress: progress == null && nullToAbsent ? const Value.absent() : Value(progress),
      progressLabel: Value(progressLabel),
      attempts: Value(attempts),
      maxAttempts: Value(maxAttempts),
      timeoutSeconds: timeoutSeconds == null && nullToAbsent ? const Value.absent() : Value(timeoutSeconds),
      idempotent: Value(idempotent),
      errorMessage: errorMessage == null && nullToAbsent ? const Value.absent() : Value(errorMessage),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      startedAt: startedAt == null && nullToAbsent ? const Value.absent() : Value(startedAt),
      finishedAt: finishedAt == null && nullToAbsent ? const Value.absent() : Value(finishedAt),
    );
  }

  factory JobRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return JobRow(
      id: serializer.fromJson<String>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      title: serializer.fromJson<String>(json['title']),
      state: serializer.fromJson<String>(json['state']),
      executionMode: serializer.fromJson<String>(json['executionMode']),
      connectionId: serializer.fromJson<String?>(json['connectionId']),
      params: serializer.fromJson<String>(json['params']),
      result: serializer.fromJson<String?>(json['result']),
      progress: serializer.fromJson<double?>(json['progress']),
      progressLabel: serializer.fromJson<String>(json['progressLabel']),
      attempts: serializer.fromJson<int>(json['attempts']),
      maxAttempts: serializer.fromJson<int>(json['maxAttempts']),
      timeoutSeconds: serializer.fromJson<int?>(json['timeoutSeconds']),
      idempotent: serializer.fromJson<bool>(json['idempotent']),
      errorMessage: serializer.fromJson<String?>(json['errorMessage']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      startedAt: serializer.fromJson<DateTime?>(json['startedAt']),
      finishedAt: serializer.fromJson<DateTime?>(json['finishedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<String>(kind),
      'title': serializer.toJson<String>(title),
      'state': serializer.toJson<String>(state),
      'executionMode': serializer.toJson<String>(executionMode),
      'connectionId': serializer.toJson<String?>(connectionId),
      'params': serializer.toJson<String>(params),
      'result': serializer.toJson<String?>(result),
      'progress': serializer.toJson<double?>(progress),
      'progressLabel': serializer.toJson<String>(progressLabel),
      'attempts': serializer.toJson<int>(attempts),
      'maxAttempts': serializer.toJson<int>(maxAttempts),
      'timeoutSeconds': serializer.toJson<int?>(timeoutSeconds),
      'idempotent': serializer.toJson<bool>(idempotent),
      'errorMessage': serializer.toJson<String?>(errorMessage),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'startedAt': serializer.toJson<DateTime?>(startedAt),
      'finishedAt': serializer.toJson<DateTime?>(finishedAt),
    };
  }

  JobRow copyWith({
    String? id,
    String? kind,
    String? title,
    String? state,
    String? executionMode,
    Value<String?> connectionId = const Value.absent(),
    String? params,
    Value<String?> result = const Value.absent(),
    Value<double?> progress = const Value.absent(),
    String? progressLabel,
    int? attempts,
    int? maxAttempts,
    Value<int?> timeoutSeconds = const Value.absent(),
    bool? idempotent,
    Value<String?> errorMessage = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> startedAt = const Value.absent(),
    Value<DateTime?> finishedAt = const Value.absent(),
  }) => JobRow(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    title: title ?? this.title,
    state: state ?? this.state,
    executionMode: executionMode ?? this.executionMode,
    connectionId: connectionId.present ? connectionId.value : this.connectionId,
    params: params ?? this.params,
    result: result.present ? result.value : this.result,
    progress: progress.present ? progress.value : this.progress,
    progressLabel: progressLabel ?? this.progressLabel,
    attempts: attempts ?? this.attempts,
    maxAttempts: maxAttempts ?? this.maxAttempts,
    timeoutSeconds: timeoutSeconds.present ? timeoutSeconds.value : this.timeoutSeconds,
    idempotent: idempotent ?? this.idempotent,
    errorMessage: errorMessage.present ? errorMessage.value : this.errorMessage,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    startedAt: startedAt.present ? startedAt.value : this.startedAt,
    finishedAt: finishedAt.present ? finishedAt.value : this.finishedAt,
  );
  JobRow copyWithCompanion(JobsCompanion data) {
    return JobRow(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      title: data.title.present ? data.title.value : this.title,
      state: data.state.present ? data.state.value : this.state,
      executionMode: data.executionMode.present ? data.executionMode.value : this.executionMode,
      connectionId: data.connectionId.present ? data.connectionId.value : this.connectionId,
      params: data.params.present ? data.params.value : this.params,
      result: data.result.present ? data.result.value : this.result,
      progress: data.progress.present ? data.progress.value : this.progress,
      progressLabel: data.progressLabel.present ? data.progressLabel.value : this.progressLabel,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      maxAttempts: data.maxAttempts.present ? data.maxAttempts.value : this.maxAttempts,
      timeoutSeconds: data.timeoutSeconds.present ? data.timeoutSeconds.value : this.timeoutSeconds,
      idempotent: data.idempotent.present ? data.idempotent.value : this.idempotent,
      errorMessage: data.errorMessage.present ? data.errorMessage.value : this.errorMessage,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      finishedAt: data.finishedAt.present ? data.finishedAt.value : this.finishedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('JobRow(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('title: $title, ')
          ..write('state: $state, ')
          ..write('executionMode: $executionMode, ')
          ..write('connectionId: $connectionId, ')
          ..write('params: $params, ')
          ..write('result: $result, ')
          ..write('progress: $progress, ')
          ..write('progressLabel: $progressLabel, ')
          ..write('attempts: $attempts, ')
          ..write('maxAttempts: $maxAttempts, ')
          ..write('timeoutSeconds: $timeoutSeconds, ')
          ..write('idempotent: $idempotent, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('startedAt: $startedAt, ')
          ..write('finishedAt: $finishedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    title,
    state,
    executionMode,
    connectionId,
    params,
    result,
    progress,
    progressLabel,
    attempts,
    maxAttempts,
    timeoutSeconds,
    idempotent,
    errorMessage,
    createdAt,
    updatedAt,
    startedAt,
    finishedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is JobRow &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.title == this.title &&
          other.state == this.state &&
          other.executionMode == this.executionMode &&
          other.connectionId == this.connectionId &&
          other.params == this.params &&
          other.result == this.result &&
          other.progress == this.progress &&
          other.progressLabel == this.progressLabel &&
          other.attempts == this.attempts &&
          other.maxAttempts == this.maxAttempts &&
          other.timeoutSeconds == this.timeoutSeconds &&
          other.idempotent == this.idempotent &&
          other.errorMessage == this.errorMessage &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.startedAt == this.startedAt &&
          other.finishedAt == this.finishedAt);
}

class JobsCompanion extends UpdateCompanion<JobRow> {
  final Value<String> id;
  final Value<String> kind;
  final Value<String> title;
  final Value<String> state;
  final Value<String> executionMode;
  final Value<String?> connectionId;
  final Value<String> params;
  final Value<String?> result;
  final Value<double?> progress;
  final Value<String> progressLabel;
  final Value<int> attempts;
  final Value<int> maxAttempts;
  final Value<int?> timeoutSeconds;
  final Value<bool> idempotent;
  final Value<String?> errorMessage;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> startedAt;
  final Value<DateTime?> finishedAt;
  final Value<int> rowid;
  const JobsCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.title = const Value.absent(),
    this.state = const Value.absent(),
    this.executionMode = const Value.absent(),
    this.connectionId = const Value.absent(),
    this.params = const Value.absent(),
    this.result = const Value.absent(),
    this.progress = const Value.absent(),
    this.progressLabel = const Value.absent(),
    this.attempts = const Value.absent(),
    this.maxAttempts = const Value.absent(),
    this.timeoutSeconds = const Value.absent(),
    this.idempotent = const Value.absent(),
    this.errorMessage = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.finishedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  JobsCompanion.insert({
    required String id,
    required String kind,
    required String title,
    required String state,
    required String executionMode,
    this.connectionId = const Value.absent(),
    this.params = const Value.absent(),
    this.result = const Value.absent(),
    this.progress = const Value.absent(),
    this.progressLabel = const Value.absent(),
    this.attempts = const Value.absent(),
    this.maxAttempts = const Value.absent(),
    this.timeoutSeconds = const Value.absent(),
    this.idempotent = const Value.absent(),
    this.errorMessage = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.startedAt = const Value.absent(),
    this.finishedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       title = Value(title),
       state = Value(state),
       executionMode = Value(executionMode),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<JobRow> custom({
    Expression<String>? id,
    Expression<String>? kind,
    Expression<String>? title,
    Expression<String>? state,
    Expression<String>? executionMode,
    Expression<String>? connectionId,
    Expression<String>? params,
    Expression<String>? result,
    Expression<double>? progress,
    Expression<String>? progressLabel,
    Expression<int>? attempts,
    Expression<int>? maxAttempts,
    Expression<int>? timeoutSeconds,
    Expression<bool>? idempotent,
    Expression<String>? errorMessage,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? startedAt,
    Expression<DateTime>? finishedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (title != null) 'title': title,
      if (state != null) 'state': state,
      if (executionMode != null) 'execution_mode': executionMode,
      if (connectionId != null) 'connection_id': connectionId,
      if (params != null) 'params': params,
      if (result != null) 'result': result,
      if (progress != null) 'progress': progress,
      if (progressLabel != null) 'progress_label': progressLabel,
      if (attempts != null) 'attempts': attempts,
      if (maxAttempts != null) 'max_attempts': maxAttempts,
      if (timeoutSeconds != null) 'timeout_seconds': timeoutSeconds,
      if (idempotent != null) 'idempotent': idempotent,
      if (errorMessage != null) 'error_message': errorMessage,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (startedAt != null) 'started_at': startedAt,
      if (finishedAt != null) 'finished_at': finishedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  JobsCompanion copyWith({
    Value<String>? id,
    Value<String>? kind,
    Value<String>? title,
    Value<String>? state,
    Value<String>? executionMode,
    Value<String?>? connectionId,
    Value<String>? params,
    Value<String?>? result,
    Value<double?>? progress,
    Value<String>? progressLabel,
    Value<int>? attempts,
    Value<int>? maxAttempts,
    Value<int?>? timeoutSeconds,
    Value<bool>? idempotent,
    Value<String?>? errorMessage,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? startedAt,
    Value<DateTime?>? finishedAt,
    Value<int>? rowid,
  }) {
    return JobsCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      title: title ?? this.title,
      state: state ?? this.state,
      executionMode: executionMode ?? this.executionMode,
      connectionId: connectionId ?? this.connectionId,
      params: params ?? this.params,
      result: result ?? this.result,
      progress: progress ?? this.progress,
      progressLabel: progressLabel ?? this.progressLabel,
      attempts: attempts ?? this.attempts,
      maxAttempts: maxAttempts ?? this.maxAttempts,
      timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
      idempotent: idempotent ?? this.idempotent,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (executionMode.present) {
      map['execution_mode'] = Variable<String>(executionMode.value);
    }
    if (connectionId.present) {
      map['connection_id'] = Variable<String>(connectionId.value);
    }
    if (params.present) {
      map['params'] = Variable<String>(params.value);
    }
    if (result.present) {
      map['result'] = Variable<String>(result.value);
    }
    if (progress.present) {
      map['progress'] = Variable<double>(progress.value);
    }
    if (progressLabel.present) {
      map['progress_label'] = Variable<String>(progressLabel.value);
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (maxAttempts.present) {
      map['max_attempts'] = Variable<int>(maxAttempts.value);
    }
    if (timeoutSeconds.present) {
      map['timeout_seconds'] = Variable<int>(timeoutSeconds.value);
    }
    if (idempotent.present) {
      map['idempotent'] = Variable<bool>(idempotent.value);
    }
    if (errorMessage.present) {
      map['error_message'] = Variable<String>(errorMessage.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<DateTime>(startedAt.value);
    }
    if (finishedAt.present) {
      map['finished_at'] = Variable<DateTime>(finishedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('JobsCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('title: $title, ')
          ..write('state: $state, ')
          ..write('executionMode: $executionMode, ')
          ..write('connectionId: $connectionId, ')
          ..write('params: $params, ')
          ..write('result: $result, ')
          ..write('progress: $progress, ')
          ..write('progressLabel: $progressLabel, ')
          ..write('attempts: $attempts, ')
          ..write('maxAttempts: $maxAttempts, ')
          ..write('timeoutSeconds: $timeoutSeconds, ')
          ..write('idempotent: $idempotent, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('startedAt: $startedAt, ')
          ..write('finishedAt: $finishedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $JobLogsTable extends JobLogs with TableInfo<$JobLogsTable, JobLogRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $JobLogsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'),
  );
  static const VerificationMeta _jobIdMeta = const VerificationMeta('jobId');
  @override
  late final GeneratedColumn<String> jobId = GeneratedColumn<String>(
    'job_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES jobs (id) ON DELETE CASCADE'),
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<DateTime> at = GeneratedColumn<DateTime>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _levelMeta = const VerificationMeta('level');
  @override
  late final GeneratedColumn<String> level = GeneratedColumn<String>(
    'level',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _messageMeta = const VerificationMeta('message');
  @override
  late final GeneratedColumn<String> message = GeneratedColumn<String>(
    'message',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, jobId, at, level, message];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'job_logs';
  @override
  VerificationContext validateIntegrity(Insertable<JobLogRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('job_id')) {
      context.handle(_jobIdMeta, jobId.isAcceptableOrUnknown(data['job_id']!, _jobIdMeta));
    } else if (isInserting) {
      context.missing(_jobIdMeta);
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    if (data.containsKey('level')) {
      context.handle(_levelMeta, level.isAcceptableOrUnknown(data['level']!, _levelMeta));
    } else if (isInserting) {
      context.missing(_levelMeta);
    }
    if (data.containsKey('message')) {
      context.handle(_messageMeta, message.isAcceptableOrUnknown(data['message']!, _messageMeta));
    } else if (isInserting) {
      context.missing(_messageMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  JobLogRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return JobLogRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      jobId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}job_id'])!,
      at: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}at'])!,
      level: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}level'])!,
      message: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}message'])!,
    );
  }

  @override
  $JobLogsTable createAlias(String alias) {
    return $JobLogsTable(attachedDatabase, alias);
  }
}

class JobLogRow extends DataClass implements Insertable<JobLogRow> {
  final int id;
  final String jobId;
  final DateTime at;
  final String level;
  final String message;
  const JobLogRow({
    required this.id,
    required this.jobId,
    required this.at,
    required this.level,
    required this.message,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['job_id'] = Variable<String>(jobId);
    map['at'] = Variable<DateTime>(at);
    map['level'] = Variable<String>(level);
    map['message'] = Variable<String>(message);
    return map;
  }

  JobLogsCompanion toCompanion(bool nullToAbsent) {
    return JobLogsCompanion(
      id: Value(id),
      jobId: Value(jobId),
      at: Value(at),
      level: Value(level),
      message: Value(message),
    );
  }

  factory JobLogRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return JobLogRow(
      id: serializer.fromJson<int>(json['id']),
      jobId: serializer.fromJson<String>(json['jobId']),
      at: serializer.fromJson<DateTime>(json['at']),
      level: serializer.fromJson<String>(json['level']),
      message: serializer.fromJson<String>(json['message']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'jobId': serializer.toJson<String>(jobId),
      'at': serializer.toJson<DateTime>(at),
      'level': serializer.toJson<String>(level),
      'message': serializer.toJson<String>(message),
    };
  }

  JobLogRow copyWith({int? id, String? jobId, DateTime? at, String? level, String? message}) => JobLogRow(
    id: id ?? this.id,
    jobId: jobId ?? this.jobId,
    at: at ?? this.at,
    level: level ?? this.level,
    message: message ?? this.message,
  );
  JobLogRow copyWithCompanion(JobLogsCompanion data) {
    return JobLogRow(
      id: data.id.present ? data.id.value : this.id,
      jobId: data.jobId.present ? data.jobId.value : this.jobId,
      at: data.at.present ? data.at.value : this.at,
      level: data.level.present ? data.level.value : this.level,
      message: data.message.present ? data.message.value : this.message,
    );
  }

  @override
  String toString() {
    return (StringBuffer('JobLogRow(')
          ..write('id: $id, ')
          ..write('jobId: $jobId, ')
          ..write('at: $at, ')
          ..write('level: $level, ')
          ..write('message: $message')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, jobId, at, level, message);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is JobLogRow &&
          other.id == this.id &&
          other.jobId == this.jobId &&
          other.at == this.at &&
          other.level == this.level &&
          other.message == this.message);
}

class JobLogsCompanion extends UpdateCompanion<JobLogRow> {
  final Value<int> id;
  final Value<String> jobId;
  final Value<DateTime> at;
  final Value<String> level;
  final Value<String> message;
  const JobLogsCompanion({
    this.id = const Value.absent(),
    this.jobId = const Value.absent(),
    this.at = const Value.absent(),
    this.level = const Value.absent(),
    this.message = const Value.absent(),
  });
  JobLogsCompanion.insert({
    this.id = const Value.absent(),
    required String jobId,
    required DateTime at,
    required String level,
    required String message,
  }) : jobId = Value(jobId),
       at = Value(at),
       level = Value(level),
       message = Value(message);
  static Insertable<JobLogRow> custom({
    Expression<int>? id,
    Expression<String>? jobId,
    Expression<DateTime>? at,
    Expression<String>? level,
    Expression<String>? message,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (jobId != null) 'job_id': jobId,
      if (at != null) 'at': at,
      if (level != null) 'level': level,
      if (message != null) 'message': message,
    });
  }

  JobLogsCompanion copyWith({
    Value<int>? id,
    Value<String>? jobId,
    Value<DateTime>? at,
    Value<String>? level,
    Value<String>? message,
  }) {
    return JobLogsCompanion(
      id: id ?? this.id,
      jobId: jobId ?? this.jobId,
      at: at ?? this.at,
      level: level ?? this.level,
      message: message ?? this.message,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (jobId.present) {
      map['job_id'] = Variable<String>(jobId.value);
    }
    if (at.present) {
      map['at'] = Variable<DateTime>(at.value);
    }
    if (level.present) {
      map['level'] = Variable<String>(level.value);
    }
    if (message.present) {
      map['message'] = Variable<String>(message.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('JobLogsCompanion(')
          ..write('id: $id, ')
          ..write('jobId: $jobId, ')
          ..write('at: $at, ')
          ..write('level: $level, ')
          ..write('message: $message')
          ..write(')'))
        .toString();
  }
}

class $MetricSamplesTable extends MetricSamples with TableInfo<$MetricSamplesTable, MetricSampleRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MetricSamplesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'),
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
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<DateTime> at = GeneratedColumn<DateTime>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cpuPercentMeta = const VerificationMeta('cpuPercent');
  @override
  late final GeneratedColumn<double> cpuPercent = GeneratedColumn<double>(
    'cpu_percent',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _memoryUsedMeta = const VerificationMeta('memoryUsed');
  @override
  late final GeneratedColumn<int> memoryUsed = GeneratedColumn<int>(
    'memory_used',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _memoryTotalMeta = const VerificationMeta('memoryTotal');
  @override
  late final GeneratedColumn<int> memoryTotal = GeneratedColumn<int>(
    'memory_total',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _swapUsedMeta = const VerificationMeta('swapUsed');
  @override
  late final GeneratedColumn<int> swapUsed = GeneratedColumn<int>(
    'swap_used',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _swapTotalMeta = const VerificationMeta('swapTotal');
  @override
  late final GeneratedColumn<int> swapTotal = GeneratedColumn<int>(
    'swap_total',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _load1Meta = const VerificationMeta('load1');
  @override
  late final GeneratedColumn<double> load1 = GeneratedColumn<double>(
    'load1',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _load5Meta = const VerificationMeta('load5');
  @override
  late final GeneratedColumn<double> load5 = GeneratedColumn<double>(
    'load5',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _load15Meta = const VerificationMeta('load15');
  @override
  late final GeneratedColumn<double> load15 = GeneratedColumn<double>(
    'load15',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _networkRxMeta = const VerificationMeta('networkRx');
  @override
  late final GeneratedColumn<double> networkRx = GeneratedColumn<double>(
    'network_rx',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _networkTxMeta = const VerificationMeta('networkTx');
  @override
  late final GeneratedColumn<double> networkTx = GeneratedColumn<double>(
    'network_tx',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _extraMeta = const VerificationMeta('extra');
  @override
  late final GeneratedColumn<String> extra = GeneratedColumn<String>(
    'extra',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    connectionId,
    at,
    cpuPercent,
    memoryUsed,
    memoryTotal,
    swapUsed,
    swapTotal,
    load1,
    load5,
    load15,
    networkRx,
    networkTx,
    extra,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'metric_samples';
  @override
  VerificationContext validateIntegrity(Insertable<MetricSampleRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('connection_id')) {
      context.handle(_connectionIdMeta, connectionId.isAcceptableOrUnknown(data['connection_id']!, _connectionIdMeta));
    } else if (isInserting) {
      context.missing(_connectionIdMeta);
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    if (data.containsKey('cpu_percent')) {
      context.handle(_cpuPercentMeta, cpuPercent.isAcceptableOrUnknown(data['cpu_percent']!, _cpuPercentMeta));
    }
    if (data.containsKey('memory_used')) {
      context.handle(_memoryUsedMeta, memoryUsed.isAcceptableOrUnknown(data['memory_used']!, _memoryUsedMeta));
    }
    if (data.containsKey('memory_total')) {
      context.handle(_memoryTotalMeta, memoryTotal.isAcceptableOrUnknown(data['memory_total']!, _memoryTotalMeta));
    }
    if (data.containsKey('swap_used')) {
      context.handle(_swapUsedMeta, swapUsed.isAcceptableOrUnknown(data['swap_used']!, _swapUsedMeta));
    }
    if (data.containsKey('swap_total')) {
      context.handle(_swapTotalMeta, swapTotal.isAcceptableOrUnknown(data['swap_total']!, _swapTotalMeta));
    }
    if (data.containsKey('load1')) {
      context.handle(_load1Meta, load1.isAcceptableOrUnknown(data['load1']!, _load1Meta));
    }
    if (data.containsKey('load5')) {
      context.handle(_load5Meta, load5.isAcceptableOrUnknown(data['load5']!, _load5Meta));
    }
    if (data.containsKey('load15')) {
      context.handle(_load15Meta, load15.isAcceptableOrUnknown(data['load15']!, _load15Meta));
    }
    if (data.containsKey('network_rx')) {
      context.handle(_networkRxMeta, networkRx.isAcceptableOrUnknown(data['network_rx']!, _networkRxMeta));
    }
    if (data.containsKey('network_tx')) {
      context.handle(_networkTxMeta, networkTx.isAcceptableOrUnknown(data['network_tx']!, _networkTxMeta));
    }
    if (data.containsKey('extra')) {
      context.handle(_extraMeta, extra.isAcceptableOrUnknown(data['extra']!, _extraMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MetricSampleRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MetricSampleRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      connectionId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}connection_id'])!,
      at: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}at'])!,
      cpuPercent: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}cpu_percent']),
      memoryUsed: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}memory_used']),
      memoryTotal: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}memory_total']),
      swapUsed: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}swap_used']),
      swapTotal: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}swap_total']),
      load1: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}load1']),
      load5: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}load5']),
      load15: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}load15']),
      networkRx: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}network_rx']),
      networkTx: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}network_tx']),
      extra: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}extra'])!,
    );
  }

  @override
  $MetricSamplesTable createAlias(String alias) {
    return $MetricSamplesTable(attachedDatabase, alias);
  }
}

class MetricSampleRow extends DataClass implements Insertable<MetricSampleRow> {
  final int id;
  final String connectionId;
  final DateTime at;

  /// CPU busy time, percent of all cores.
  final double? cpuPercent;
  final int? memoryUsed;
  final int? memoryTotal;
  final int? swapUsed;
  final int? swapTotal;
  final double? load1;
  final double? load5;
  final double? load15;

  /// Bytes per second received and sent, each packet counted once: network
  /// cards only (see `ServerReadings.countsTowardsTotal`), not loopback,
  /// bridges, or container, tunnel, VPN and bond interfaces.
  final double? networkRx;
  final double? networkTx;

  /// JSON: per-filesystem use, per-interface rates, temperatures.
  final String extra;
  const MetricSampleRow({
    required this.id,
    required this.connectionId,
    required this.at,
    this.cpuPercent,
    this.memoryUsed,
    this.memoryTotal,
    this.swapUsed,
    this.swapTotal,
    this.load1,
    this.load5,
    this.load15,
    this.networkRx,
    this.networkTx,
    required this.extra,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['connection_id'] = Variable<String>(connectionId);
    map['at'] = Variable<DateTime>(at);
    if (!nullToAbsent || cpuPercent != null) {
      map['cpu_percent'] = Variable<double>(cpuPercent);
    }
    if (!nullToAbsent || memoryUsed != null) {
      map['memory_used'] = Variable<int>(memoryUsed);
    }
    if (!nullToAbsent || memoryTotal != null) {
      map['memory_total'] = Variable<int>(memoryTotal);
    }
    if (!nullToAbsent || swapUsed != null) {
      map['swap_used'] = Variable<int>(swapUsed);
    }
    if (!nullToAbsent || swapTotal != null) {
      map['swap_total'] = Variable<int>(swapTotal);
    }
    if (!nullToAbsent || load1 != null) {
      map['load1'] = Variable<double>(load1);
    }
    if (!nullToAbsent || load5 != null) {
      map['load5'] = Variable<double>(load5);
    }
    if (!nullToAbsent || load15 != null) {
      map['load15'] = Variable<double>(load15);
    }
    if (!nullToAbsent || networkRx != null) {
      map['network_rx'] = Variable<double>(networkRx);
    }
    if (!nullToAbsent || networkTx != null) {
      map['network_tx'] = Variable<double>(networkTx);
    }
    map['extra'] = Variable<String>(extra);
    return map;
  }

  MetricSamplesCompanion toCompanion(bool nullToAbsent) {
    return MetricSamplesCompanion(
      id: Value(id),
      connectionId: Value(connectionId),
      at: Value(at),
      cpuPercent: cpuPercent == null && nullToAbsent ? const Value.absent() : Value(cpuPercent),
      memoryUsed: memoryUsed == null && nullToAbsent ? const Value.absent() : Value(memoryUsed),
      memoryTotal: memoryTotal == null && nullToAbsent ? const Value.absent() : Value(memoryTotal),
      swapUsed: swapUsed == null && nullToAbsent ? const Value.absent() : Value(swapUsed),
      swapTotal: swapTotal == null && nullToAbsent ? const Value.absent() : Value(swapTotal),
      load1: load1 == null && nullToAbsent ? const Value.absent() : Value(load1),
      load5: load5 == null && nullToAbsent ? const Value.absent() : Value(load5),
      load15: load15 == null && nullToAbsent ? const Value.absent() : Value(load15),
      networkRx: networkRx == null && nullToAbsent ? const Value.absent() : Value(networkRx),
      networkTx: networkTx == null && nullToAbsent ? const Value.absent() : Value(networkTx),
      extra: Value(extra),
    );
  }

  factory MetricSampleRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MetricSampleRow(
      id: serializer.fromJson<int>(json['id']),
      connectionId: serializer.fromJson<String>(json['connectionId']),
      at: serializer.fromJson<DateTime>(json['at']),
      cpuPercent: serializer.fromJson<double?>(json['cpuPercent']),
      memoryUsed: serializer.fromJson<int?>(json['memoryUsed']),
      memoryTotal: serializer.fromJson<int?>(json['memoryTotal']),
      swapUsed: serializer.fromJson<int?>(json['swapUsed']),
      swapTotal: serializer.fromJson<int?>(json['swapTotal']),
      load1: serializer.fromJson<double?>(json['load1']),
      load5: serializer.fromJson<double?>(json['load5']),
      load15: serializer.fromJson<double?>(json['load15']),
      networkRx: serializer.fromJson<double?>(json['networkRx']),
      networkTx: serializer.fromJson<double?>(json['networkTx']),
      extra: serializer.fromJson<String>(json['extra']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'connectionId': serializer.toJson<String>(connectionId),
      'at': serializer.toJson<DateTime>(at),
      'cpuPercent': serializer.toJson<double?>(cpuPercent),
      'memoryUsed': serializer.toJson<int?>(memoryUsed),
      'memoryTotal': serializer.toJson<int?>(memoryTotal),
      'swapUsed': serializer.toJson<int?>(swapUsed),
      'swapTotal': serializer.toJson<int?>(swapTotal),
      'load1': serializer.toJson<double?>(load1),
      'load5': serializer.toJson<double?>(load5),
      'load15': serializer.toJson<double?>(load15),
      'networkRx': serializer.toJson<double?>(networkRx),
      'networkTx': serializer.toJson<double?>(networkTx),
      'extra': serializer.toJson<String>(extra),
    };
  }

  MetricSampleRow copyWith({
    int? id,
    String? connectionId,
    DateTime? at,
    Value<double?> cpuPercent = const Value.absent(),
    Value<int?> memoryUsed = const Value.absent(),
    Value<int?> memoryTotal = const Value.absent(),
    Value<int?> swapUsed = const Value.absent(),
    Value<int?> swapTotal = const Value.absent(),
    Value<double?> load1 = const Value.absent(),
    Value<double?> load5 = const Value.absent(),
    Value<double?> load15 = const Value.absent(),
    Value<double?> networkRx = const Value.absent(),
    Value<double?> networkTx = const Value.absent(),
    String? extra,
  }) => MetricSampleRow(
    id: id ?? this.id,
    connectionId: connectionId ?? this.connectionId,
    at: at ?? this.at,
    cpuPercent: cpuPercent.present ? cpuPercent.value : this.cpuPercent,
    memoryUsed: memoryUsed.present ? memoryUsed.value : this.memoryUsed,
    memoryTotal: memoryTotal.present ? memoryTotal.value : this.memoryTotal,
    swapUsed: swapUsed.present ? swapUsed.value : this.swapUsed,
    swapTotal: swapTotal.present ? swapTotal.value : this.swapTotal,
    load1: load1.present ? load1.value : this.load1,
    load5: load5.present ? load5.value : this.load5,
    load15: load15.present ? load15.value : this.load15,
    networkRx: networkRx.present ? networkRx.value : this.networkRx,
    networkTx: networkTx.present ? networkTx.value : this.networkTx,
    extra: extra ?? this.extra,
  );
  MetricSampleRow copyWithCompanion(MetricSamplesCompanion data) {
    return MetricSampleRow(
      id: data.id.present ? data.id.value : this.id,
      connectionId: data.connectionId.present ? data.connectionId.value : this.connectionId,
      at: data.at.present ? data.at.value : this.at,
      cpuPercent: data.cpuPercent.present ? data.cpuPercent.value : this.cpuPercent,
      memoryUsed: data.memoryUsed.present ? data.memoryUsed.value : this.memoryUsed,
      memoryTotal: data.memoryTotal.present ? data.memoryTotal.value : this.memoryTotal,
      swapUsed: data.swapUsed.present ? data.swapUsed.value : this.swapUsed,
      swapTotal: data.swapTotal.present ? data.swapTotal.value : this.swapTotal,
      load1: data.load1.present ? data.load1.value : this.load1,
      load5: data.load5.present ? data.load5.value : this.load5,
      load15: data.load15.present ? data.load15.value : this.load15,
      networkRx: data.networkRx.present ? data.networkRx.value : this.networkRx,
      networkTx: data.networkTx.present ? data.networkTx.value : this.networkTx,
      extra: data.extra.present ? data.extra.value : this.extra,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MetricSampleRow(')
          ..write('id: $id, ')
          ..write('connectionId: $connectionId, ')
          ..write('at: $at, ')
          ..write('cpuPercent: $cpuPercent, ')
          ..write('memoryUsed: $memoryUsed, ')
          ..write('memoryTotal: $memoryTotal, ')
          ..write('swapUsed: $swapUsed, ')
          ..write('swapTotal: $swapTotal, ')
          ..write('load1: $load1, ')
          ..write('load5: $load5, ')
          ..write('load15: $load15, ')
          ..write('networkRx: $networkRx, ')
          ..write('networkTx: $networkTx, ')
          ..write('extra: $extra')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    connectionId,
    at,
    cpuPercent,
    memoryUsed,
    memoryTotal,
    swapUsed,
    swapTotal,
    load1,
    load5,
    load15,
    networkRx,
    networkTx,
    extra,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MetricSampleRow &&
          other.id == this.id &&
          other.connectionId == this.connectionId &&
          other.at == this.at &&
          other.cpuPercent == this.cpuPercent &&
          other.memoryUsed == this.memoryUsed &&
          other.memoryTotal == this.memoryTotal &&
          other.swapUsed == this.swapUsed &&
          other.swapTotal == this.swapTotal &&
          other.load1 == this.load1 &&
          other.load5 == this.load5 &&
          other.load15 == this.load15 &&
          other.networkRx == this.networkRx &&
          other.networkTx == this.networkTx &&
          other.extra == this.extra);
}

class MetricSamplesCompanion extends UpdateCompanion<MetricSampleRow> {
  final Value<int> id;
  final Value<String> connectionId;
  final Value<DateTime> at;
  final Value<double?> cpuPercent;
  final Value<int?> memoryUsed;
  final Value<int?> memoryTotal;
  final Value<int?> swapUsed;
  final Value<int?> swapTotal;
  final Value<double?> load1;
  final Value<double?> load5;
  final Value<double?> load15;
  final Value<double?> networkRx;
  final Value<double?> networkTx;
  final Value<String> extra;
  const MetricSamplesCompanion({
    this.id = const Value.absent(),
    this.connectionId = const Value.absent(),
    this.at = const Value.absent(),
    this.cpuPercent = const Value.absent(),
    this.memoryUsed = const Value.absent(),
    this.memoryTotal = const Value.absent(),
    this.swapUsed = const Value.absent(),
    this.swapTotal = const Value.absent(),
    this.load1 = const Value.absent(),
    this.load5 = const Value.absent(),
    this.load15 = const Value.absent(),
    this.networkRx = const Value.absent(),
    this.networkTx = const Value.absent(),
    this.extra = const Value.absent(),
  });
  MetricSamplesCompanion.insert({
    this.id = const Value.absent(),
    required String connectionId,
    required DateTime at,
    this.cpuPercent = const Value.absent(),
    this.memoryUsed = const Value.absent(),
    this.memoryTotal = const Value.absent(),
    this.swapUsed = const Value.absent(),
    this.swapTotal = const Value.absent(),
    this.load1 = const Value.absent(),
    this.load5 = const Value.absent(),
    this.load15 = const Value.absent(),
    this.networkRx = const Value.absent(),
    this.networkTx = const Value.absent(),
    this.extra = const Value.absent(),
  }) : connectionId = Value(connectionId),
       at = Value(at);
  static Insertable<MetricSampleRow> custom({
    Expression<int>? id,
    Expression<String>? connectionId,
    Expression<DateTime>? at,
    Expression<double>? cpuPercent,
    Expression<int>? memoryUsed,
    Expression<int>? memoryTotal,
    Expression<int>? swapUsed,
    Expression<int>? swapTotal,
    Expression<double>? load1,
    Expression<double>? load5,
    Expression<double>? load15,
    Expression<double>? networkRx,
    Expression<double>? networkTx,
    Expression<String>? extra,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (connectionId != null) 'connection_id': connectionId,
      if (at != null) 'at': at,
      if (cpuPercent != null) 'cpu_percent': cpuPercent,
      if (memoryUsed != null) 'memory_used': memoryUsed,
      if (memoryTotal != null) 'memory_total': memoryTotal,
      if (swapUsed != null) 'swap_used': swapUsed,
      if (swapTotal != null) 'swap_total': swapTotal,
      if (load1 != null) 'load1': load1,
      if (load5 != null) 'load5': load5,
      if (load15 != null) 'load15': load15,
      if (networkRx != null) 'network_rx': networkRx,
      if (networkTx != null) 'network_tx': networkTx,
      if (extra != null) 'extra': extra,
    });
  }

  MetricSamplesCompanion copyWith({
    Value<int>? id,
    Value<String>? connectionId,
    Value<DateTime>? at,
    Value<double?>? cpuPercent,
    Value<int?>? memoryUsed,
    Value<int?>? memoryTotal,
    Value<int?>? swapUsed,
    Value<int?>? swapTotal,
    Value<double?>? load1,
    Value<double?>? load5,
    Value<double?>? load15,
    Value<double?>? networkRx,
    Value<double?>? networkTx,
    Value<String>? extra,
  }) {
    return MetricSamplesCompanion(
      id: id ?? this.id,
      connectionId: connectionId ?? this.connectionId,
      at: at ?? this.at,
      cpuPercent: cpuPercent ?? this.cpuPercent,
      memoryUsed: memoryUsed ?? this.memoryUsed,
      memoryTotal: memoryTotal ?? this.memoryTotal,
      swapUsed: swapUsed ?? this.swapUsed,
      swapTotal: swapTotal ?? this.swapTotal,
      load1: load1 ?? this.load1,
      load5: load5 ?? this.load5,
      load15: load15 ?? this.load15,
      networkRx: networkRx ?? this.networkRx,
      networkTx: networkTx ?? this.networkTx,
      extra: extra ?? this.extra,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (connectionId.present) {
      map['connection_id'] = Variable<String>(connectionId.value);
    }
    if (at.present) {
      map['at'] = Variable<DateTime>(at.value);
    }
    if (cpuPercent.present) {
      map['cpu_percent'] = Variable<double>(cpuPercent.value);
    }
    if (memoryUsed.present) {
      map['memory_used'] = Variable<int>(memoryUsed.value);
    }
    if (memoryTotal.present) {
      map['memory_total'] = Variable<int>(memoryTotal.value);
    }
    if (swapUsed.present) {
      map['swap_used'] = Variable<int>(swapUsed.value);
    }
    if (swapTotal.present) {
      map['swap_total'] = Variable<int>(swapTotal.value);
    }
    if (load1.present) {
      map['load1'] = Variable<double>(load1.value);
    }
    if (load5.present) {
      map['load5'] = Variable<double>(load5.value);
    }
    if (load15.present) {
      map['load15'] = Variable<double>(load15.value);
    }
    if (networkRx.present) {
      map['network_rx'] = Variable<double>(networkRx.value);
    }
    if (networkTx.present) {
      map['network_tx'] = Variable<double>(networkTx.value);
    }
    if (extra.present) {
      map['extra'] = Variable<String>(extra.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MetricSamplesCompanion(')
          ..write('id: $id, ')
          ..write('connectionId: $connectionId, ')
          ..write('at: $at, ')
          ..write('cpuPercent: $cpuPercent, ')
          ..write('memoryUsed: $memoryUsed, ')
          ..write('memoryTotal: $memoryTotal, ')
          ..write('swapUsed: $swapUsed, ')
          ..write('swapTotal: $swapTotal, ')
          ..write('load1: $load1, ')
          ..write('load5: $load5, ')
          ..write('load15: $load15, ')
          ..write('networkRx: $networkRx, ')
          ..write('networkTx: $networkTx, ')
          ..write('extra: $extra')
          ..write(')'))
        .toString();
  }
}

class $EndpointsTable extends Endpoints with TableInfo<$EndpointsTable, EndpointRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EndpointsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _protocolMeta = const VerificationMeta('protocol');
  @override
  late final GeneratedColumn<String> protocol = GeneratedColumn<String>(
    'protocol',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hostMeta = const VerificationMeta('host');
  @override
  late final GeneratedColumn<String> host = GeneratedColumn<String>(
    'host',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _portMeta = const VerificationMeta('port');
  @override
  late final GeneratedColumn<int> port = GeneratedColumn<int>(
    'port',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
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
  static const VerificationMeta _viaConnectionIdMeta = const VerificationMeta('viaConnectionId');
  @override
  late final GeneratedColumn<String> viaConnectionId = GeneratedColumn<String>(
    'via_connection_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES connections (id) ON DELETE SET NULL'),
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
  static const VerificationMeta _optionsMeta = const VerificationMeta('options');
  @override
  late final GeneratedColumn<String> options = GeneratedColumn<String>(
    'options',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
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
    name,
    protocol,
    host,
    port,
    username,
    credentialId,
    viaConnectionId,
    groupId,
    tags,
    options,
    description,
    favorite,
    createdAt,
    updatedAt,
    lastUsedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'endpoints';
  @override
  VerificationContext validateIntegrity(Insertable<EndpointRow> instance, {bool isInserting = false}) {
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
    if (data.containsKey('protocol')) {
      context.handle(_protocolMeta, protocol.isAcceptableOrUnknown(data['protocol']!, _protocolMeta));
    } else if (isInserting) {
      context.missing(_protocolMeta);
    }
    if (data.containsKey('host')) {
      context.handle(_hostMeta, host.isAcceptableOrUnknown(data['host']!, _hostMeta));
    }
    if (data.containsKey('port')) {
      context.handle(_portMeta, port.isAcceptableOrUnknown(data['port']!, _portMeta));
    }
    if (data.containsKey('username')) {
      context.handle(_usernameMeta, username.isAcceptableOrUnknown(data['username']!, _usernameMeta));
    }
    if (data.containsKey('credential_id')) {
      context.handle(_credentialIdMeta, credentialId.isAcceptableOrUnknown(data['credential_id']!, _credentialIdMeta));
    }
    if (data.containsKey('via_connection_id')) {
      context.handle(
        _viaConnectionIdMeta,
        viaConnectionId.isAcceptableOrUnknown(data['via_connection_id']!, _viaConnectionIdMeta),
      );
    }
    if (data.containsKey('group_id')) {
      context.handle(_groupIdMeta, groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta));
    }
    if (data.containsKey('tags')) {
      context.handle(_tagsMeta, tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta));
    }
    if (data.containsKey('options')) {
      context.handle(_optionsMeta, options.isAcceptableOrUnknown(data['options']!, _optionsMeta));
    }
    if (data.containsKey('description')) {
      context.handle(_descriptionMeta, description.isAcceptableOrUnknown(data['description']!, _descriptionMeta));
    }
    if (data.containsKey('favorite')) {
      context.handle(_favoriteMeta, favorite.isAcceptableOrUnknown(data['favorite']!, _favoriteMeta));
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
  EndpointRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EndpointRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      protocol: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}protocol'])!,
      host: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}host'])!,
      port: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}port']),
      username: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}username'])!,
      credentialId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}credential_id']),
      viaConnectionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}via_connection_id'],
      ),
      groupId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}group_id']),
      tags: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}tags'])!,
      options: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}options'])!,
      description: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}description'])!,
      favorite: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}favorite'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
      lastUsedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}last_used_at']),
    );
  }

  @override
  $EndpointsTable createAlias(String alias) {
    return $EndpointsTable(attachedDatabase, alias);
  }
}

class EndpointRow extends DataClass implements Insertable<EndpointRow> {
  final String id;
  final String name;
  final String protocol;
  final String host;
  final int? port;
  final String username;
  final String? credentialId;

  /// An SSH connection to tunnel through.
  final String? viaConnectionId;
  final String? groupId;
  final String tags;
  final String options;
  final String description;
  final bool favorite;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastUsedAt;
  const EndpointRow({
    required this.id,
    required this.name,
    required this.protocol,
    required this.host,
    this.port,
    required this.username,
    this.credentialId,
    this.viaConnectionId,
    this.groupId,
    required this.tags,
    required this.options,
    required this.description,
    required this.favorite,
    required this.createdAt,
    required this.updatedAt,
    this.lastUsedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['protocol'] = Variable<String>(protocol);
    map['host'] = Variable<String>(host);
    if (!nullToAbsent || port != null) {
      map['port'] = Variable<int>(port);
    }
    map['username'] = Variable<String>(username);
    if (!nullToAbsent || credentialId != null) {
      map['credential_id'] = Variable<String>(credentialId);
    }
    if (!nullToAbsent || viaConnectionId != null) {
      map['via_connection_id'] = Variable<String>(viaConnectionId);
    }
    if (!nullToAbsent || groupId != null) {
      map['group_id'] = Variable<String>(groupId);
    }
    map['tags'] = Variable<String>(tags);
    map['options'] = Variable<String>(options);
    map['description'] = Variable<String>(description);
    map['favorite'] = Variable<bool>(favorite);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || lastUsedAt != null) {
      map['last_used_at'] = Variable<DateTime>(lastUsedAt);
    }
    return map;
  }

  EndpointsCompanion toCompanion(bool nullToAbsent) {
    return EndpointsCompanion(
      id: Value(id),
      name: Value(name),
      protocol: Value(protocol),
      host: Value(host),
      port: port == null && nullToAbsent ? const Value.absent() : Value(port),
      username: Value(username),
      credentialId: credentialId == null && nullToAbsent ? const Value.absent() : Value(credentialId),
      viaConnectionId: viaConnectionId == null && nullToAbsent ? const Value.absent() : Value(viaConnectionId),
      groupId: groupId == null && nullToAbsent ? const Value.absent() : Value(groupId),
      tags: Value(tags),
      options: Value(options),
      description: Value(description),
      favorite: Value(favorite),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      lastUsedAt: lastUsedAt == null && nullToAbsent ? const Value.absent() : Value(lastUsedAt),
    );
  }

  factory EndpointRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EndpointRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      protocol: serializer.fromJson<String>(json['protocol']),
      host: serializer.fromJson<String>(json['host']),
      port: serializer.fromJson<int?>(json['port']),
      username: serializer.fromJson<String>(json['username']),
      credentialId: serializer.fromJson<String?>(json['credentialId']),
      viaConnectionId: serializer.fromJson<String?>(json['viaConnectionId']),
      groupId: serializer.fromJson<String?>(json['groupId']),
      tags: serializer.fromJson<String>(json['tags']),
      options: serializer.fromJson<String>(json['options']),
      description: serializer.fromJson<String>(json['description']),
      favorite: serializer.fromJson<bool>(json['favorite']),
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
      'name': serializer.toJson<String>(name),
      'protocol': serializer.toJson<String>(protocol),
      'host': serializer.toJson<String>(host),
      'port': serializer.toJson<int?>(port),
      'username': serializer.toJson<String>(username),
      'credentialId': serializer.toJson<String?>(credentialId),
      'viaConnectionId': serializer.toJson<String?>(viaConnectionId),
      'groupId': serializer.toJson<String?>(groupId),
      'tags': serializer.toJson<String>(tags),
      'options': serializer.toJson<String>(options),
      'description': serializer.toJson<String>(description),
      'favorite': serializer.toJson<bool>(favorite),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'lastUsedAt': serializer.toJson<DateTime?>(lastUsedAt),
    };
  }

  EndpointRow copyWith({
    String? id,
    String? name,
    String? protocol,
    String? host,
    Value<int?> port = const Value.absent(),
    String? username,
    Value<String?> credentialId = const Value.absent(),
    Value<String?> viaConnectionId = const Value.absent(),
    Value<String?> groupId = const Value.absent(),
    String? tags,
    String? options,
    String? description,
    bool? favorite,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> lastUsedAt = const Value.absent(),
  }) => EndpointRow(
    id: id ?? this.id,
    name: name ?? this.name,
    protocol: protocol ?? this.protocol,
    host: host ?? this.host,
    port: port.present ? port.value : this.port,
    username: username ?? this.username,
    credentialId: credentialId.present ? credentialId.value : this.credentialId,
    viaConnectionId: viaConnectionId.present ? viaConnectionId.value : this.viaConnectionId,
    groupId: groupId.present ? groupId.value : this.groupId,
    tags: tags ?? this.tags,
    options: options ?? this.options,
    description: description ?? this.description,
    favorite: favorite ?? this.favorite,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastUsedAt: lastUsedAt.present ? lastUsedAt.value : this.lastUsedAt,
  );
  EndpointRow copyWithCompanion(EndpointsCompanion data) {
    return EndpointRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      protocol: data.protocol.present ? data.protocol.value : this.protocol,
      host: data.host.present ? data.host.value : this.host,
      port: data.port.present ? data.port.value : this.port,
      username: data.username.present ? data.username.value : this.username,
      credentialId: data.credentialId.present ? data.credentialId.value : this.credentialId,
      viaConnectionId: data.viaConnectionId.present ? data.viaConnectionId.value : this.viaConnectionId,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      tags: data.tags.present ? data.tags.value : this.tags,
      options: data.options.present ? data.options.value : this.options,
      description: data.description.present ? data.description.value : this.description,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      lastUsedAt: data.lastUsedAt.present ? data.lastUsedAt.value : this.lastUsedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EndpointRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('protocol: $protocol, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('username: $username, ')
          ..write('credentialId: $credentialId, ')
          ..write('viaConnectionId: $viaConnectionId, ')
          ..write('groupId: $groupId, ')
          ..write('tags: $tags, ')
          ..write('options: $options, ')
          ..write('description: $description, ')
          ..write('favorite: $favorite, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastUsedAt: $lastUsedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    protocol,
    host,
    port,
    username,
    credentialId,
    viaConnectionId,
    groupId,
    tags,
    options,
    description,
    favorite,
    createdAt,
    updatedAt,
    lastUsedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EndpointRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.protocol == this.protocol &&
          other.host == this.host &&
          other.port == this.port &&
          other.username == this.username &&
          other.credentialId == this.credentialId &&
          other.viaConnectionId == this.viaConnectionId &&
          other.groupId == this.groupId &&
          other.tags == this.tags &&
          other.options == this.options &&
          other.description == this.description &&
          other.favorite == this.favorite &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.lastUsedAt == this.lastUsedAt);
}

class EndpointsCompanion extends UpdateCompanion<EndpointRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> protocol;
  final Value<String> host;
  final Value<int?> port;
  final Value<String> username;
  final Value<String?> credentialId;
  final Value<String?> viaConnectionId;
  final Value<String?> groupId;
  final Value<String> tags;
  final Value<String> options;
  final Value<String> description;
  final Value<bool> favorite;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> lastUsedAt;
  final Value<int> rowid;
  const EndpointsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.protocol = const Value.absent(),
    this.host = const Value.absent(),
    this.port = const Value.absent(),
    this.username = const Value.absent(),
    this.credentialId = const Value.absent(),
    this.viaConnectionId = const Value.absent(),
    this.groupId = const Value.absent(),
    this.tags = const Value.absent(),
    this.options = const Value.absent(),
    this.description = const Value.absent(),
    this.favorite = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.lastUsedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EndpointsCompanion.insert({
    required String id,
    required String name,
    required String protocol,
    this.host = const Value.absent(),
    this.port = const Value.absent(),
    this.username = const Value.absent(),
    this.credentialId = const Value.absent(),
    this.viaConnectionId = const Value.absent(),
    this.groupId = const Value.absent(),
    this.tags = const Value.absent(),
    this.options = const Value.absent(),
    this.description = const Value.absent(),
    this.favorite = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.lastUsedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       protocol = Value(protocol),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<EndpointRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? protocol,
    Expression<String>? host,
    Expression<int>? port,
    Expression<String>? username,
    Expression<String>? credentialId,
    Expression<String>? viaConnectionId,
    Expression<String>? groupId,
    Expression<String>? tags,
    Expression<String>? options,
    Expression<String>? description,
    Expression<bool>? favorite,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? lastUsedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (protocol != null) 'protocol': protocol,
      if (host != null) 'host': host,
      if (port != null) 'port': port,
      if (username != null) 'username': username,
      if (credentialId != null) 'credential_id': credentialId,
      if (viaConnectionId != null) 'via_connection_id': viaConnectionId,
      if (groupId != null) 'group_id': groupId,
      if (tags != null) 'tags': tags,
      if (options != null) 'options': options,
      if (description != null) 'description': description,
      if (favorite != null) 'favorite': favorite,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (lastUsedAt != null) 'last_used_at': lastUsedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EndpointsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? protocol,
    Value<String>? host,
    Value<int?>? port,
    Value<String>? username,
    Value<String?>? credentialId,
    Value<String?>? viaConnectionId,
    Value<String?>? groupId,
    Value<String>? tags,
    Value<String>? options,
    Value<String>? description,
    Value<bool>? favorite,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? lastUsedAt,
    Value<int>? rowid,
  }) {
    return EndpointsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      protocol: protocol ?? this.protocol,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      credentialId: credentialId ?? this.credentialId,
      viaConnectionId: viaConnectionId ?? this.viaConnectionId,
      groupId: groupId ?? this.groupId,
      tags: tags ?? this.tags,
      options: options ?? this.options,
      description: description ?? this.description,
      favorite: favorite ?? this.favorite,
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
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (protocol.present) {
      map['protocol'] = Variable<String>(protocol.value);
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
    if (credentialId.present) {
      map['credential_id'] = Variable<String>(credentialId.value);
    }
    if (viaConnectionId.present) {
      map['via_connection_id'] = Variable<String>(viaConnectionId.value);
    }
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (options.present) {
      map['options'] = Variable<String>(options.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (favorite.present) {
      map['favorite'] = Variable<bool>(favorite.value);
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
    return (StringBuffer('EndpointsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('protocol: $protocol, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('username: $username, ')
          ..write('credentialId: $credentialId, ')
          ..write('viaConnectionId: $viaConnectionId, ')
          ..write('groupId: $groupId, ')
          ..write('tags: $tags, ')
          ..write('options: $options, ')
          ..write('description: $description, ')
          ..write('favorite: $favorite, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastUsedAt: $lastUsedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SftpConnectionsTable extends SftpConnections with TableInfo<$SftpConnectionsTable, SftpConnectionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SftpConnectionsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _optionsMeta = const VerificationMeta('options');
  @override
  late final GeneratedColumn<String> options = GeneratedColumn<String>(
    'options',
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
  static const VerificationMeta _proxyIdMeta = const VerificationMeta('proxyId');
  @override
  late final GeneratedColumn<String> proxyId = GeneratedColumn<String>(
    'proxy_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES network_proxies (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _agentKeyFingerprintMeta = const VerificationMeta('agentKeyFingerprint');
  @override
  late final GeneratedColumn<String> agentKeyFingerprint = GeneratedColumn<String>(
    'agent_key_fingerprint',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
    connectTimeoutSeconds,
    keepAliveSeconds,
    jumpHostId,
    options,
    favorite,
    createdAt,
    updatedAt,
    lastConnectedAt,
    connectCount,
    proxyId,
    agentKeyFingerprint,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sftp_connections';
  @override
  VerificationContext validateIntegrity(Insertable<SftpConnectionRow> instance, {bool isInserting = false}) {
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
    if (data.containsKey('jump_host_id')) {
      context.handle(_jumpHostIdMeta, jumpHostId.isAcceptableOrUnknown(data['jump_host_id']!, _jumpHostIdMeta));
    }
    if (data.containsKey('options')) {
      context.handle(_optionsMeta, options.isAcceptableOrUnknown(data['options']!, _optionsMeta));
    }
    if (data.containsKey('favorite')) {
      context.handle(_favoriteMeta, favorite.isAcceptableOrUnknown(data['favorite']!, _favoriteMeta));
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
    if (data.containsKey('proxy_id')) {
      context.handle(_proxyIdMeta, proxyId.isAcceptableOrUnknown(data['proxy_id']!, _proxyIdMeta));
    }
    if (data.containsKey('agent_key_fingerprint')) {
      context.handle(
        _agentKeyFingerprintMeta,
        agentKeyFingerprint.isAcceptableOrUnknown(data['agent_key_fingerprint']!, _agentKeyFingerprintMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SftpConnectionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SftpConnectionRow(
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
      connectTimeoutSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}connect_timeout_seconds'],
      )!,
      keepAliveSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}keep_alive_seconds'],
      )!,
      jumpHostId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}jump_host_id']),
      options: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}options'])!,
      favorite: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}favorite'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
      lastConnectedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_connected_at'],
      ),
      connectCount: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}connect_count'])!,
      proxyId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}proxy_id']),
      agentKeyFingerprint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_key_fingerprint'],
      ),
    );
  }

  @override
  $SftpConnectionsTable createAlias(String alias) {
    return $SftpConnectionsTable(attachedDatabase, alias);
  }
}

class SftpConnectionRow extends DataClass implements Insertable<SftpConnectionRow> {
  final String id;
  final String name;
  final String host;
  final int port;
  final String username;
  final String description;
  final String? groupId;
  final String tags;
  final String authMethod;
  final String? credentialId;
  final String? keyId;
  final int connectTimeoutSeconds;
  final int keepAliveSeconds;

  /// An SSH connection to reach this server through.
  final String? jumpHostId;

  /// JSON: start folders and transfer preferences.
  final String options;
  final bool favorite;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastConnectedAt;
  final int connectCount;

  /// A saved proxy to connect through. Schema v4.
  final String? proxyId;

  /// Offer only this agent key (`SHA256:` fingerprint). Schema v4.
  final String? agentKeyFingerprint;
  const SftpConnectionRow({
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
    required this.connectTimeoutSeconds,
    required this.keepAliveSeconds,
    this.jumpHostId,
    required this.options,
    required this.favorite,
    required this.createdAt,
    required this.updatedAt,
    this.lastConnectedAt,
    required this.connectCount,
    this.proxyId,
    this.agentKeyFingerprint,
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
    map['connect_timeout_seconds'] = Variable<int>(connectTimeoutSeconds);
    map['keep_alive_seconds'] = Variable<int>(keepAliveSeconds);
    if (!nullToAbsent || jumpHostId != null) {
      map['jump_host_id'] = Variable<String>(jumpHostId);
    }
    map['options'] = Variable<String>(options);
    map['favorite'] = Variable<bool>(favorite);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || lastConnectedAt != null) {
      map['last_connected_at'] = Variable<DateTime>(lastConnectedAt);
    }
    map['connect_count'] = Variable<int>(connectCount);
    if (!nullToAbsent || proxyId != null) {
      map['proxy_id'] = Variable<String>(proxyId);
    }
    if (!nullToAbsent || agentKeyFingerprint != null) {
      map['agent_key_fingerprint'] = Variable<String>(agentKeyFingerprint);
    }
    return map;
  }

  SftpConnectionsCompanion toCompanion(bool nullToAbsent) {
    return SftpConnectionsCompanion(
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
      connectTimeoutSeconds: Value(connectTimeoutSeconds),
      keepAliveSeconds: Value(keepAliveSeconds),
      jumpHostId: jumpHostId == null && nullToAbsent ? const Value.absent() : Value(jumpHostId),
      options: Value(options),
      favorite: Value(favorite),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      lastConnectedAt: lastConnectedAt == null && nullToAbsent ? const Value.absent() : Value(lastConnectedAt),
      connectCount: Value(connectCount),
      proxyId: proxyId == null && nullToAbsent ? const Value.absent() : Value(proxyId),
      agentKeyFingerprint: agentKeyFingerprint == null && nullToAbsent
          ? const Value.absent()
          : Value(agentKeyFingerprint),
    );
  }

  factory SftpConnectionRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SftpConnectionRow(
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
      connectTimeoutSeconds: serializer.fromJson<int>(json['connectTimeoutSeconds']),
      keepAliveSeconds: serializer.fromJson<int>(json['keepAliveSeconds']),
      jumpHostId: serializer.fromJson<String?>(json['jumpHostId']),
      options: serializer.fromJson<String>(json['options']),
      favorite: serializer.fromJson<bool>(json['favorite']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      lastConnectedAt: serializer.fromJson<DateTime?>(json['lastConnectedAt']),
      connectCount: serializer.fromJson<int>(json['connectCount']),
      proxyId: serializer.fromJson<String?>(json['proxyId']),
      agentKeyFingerprint: serializer.fromJson<String?>(json['agentKeyFingerprint']),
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
      'connectTimeoutSeconds': serializer.toJson<int>(connectTimeoutSeconds),
      'keepAliveSeconds': serializer.toJson<int>(keepAliveSeconds),
      'jumpHostId': serializer.toJson<String?>(jumpHostId),
      'options': serializer.toJson<String>(options),
      'favorite': serializer.toJson<bool>(favorite),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'lastConnectedAt': serializer.toJson<DateTime?>(lastConnectedAt),
      'connectCount': serializer.toJson<int>(connectCount),
      'proxyId': serializer.toJson<String?>(proxyId),
      'agentKeyFingerprint': serializer.toJson<String?>(agentKeyFingerprint),
    };
  }

  SftpConnectionRow copyWith({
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
    int? connectTimeoutSeconds,
    int? keepAliveSeconds,
    Value<String?> jumpHostId = const Value.absent(),
    String? options,
    bool? favorite,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> lastConnectedAt = const Value.absent(),
    int? connectCount,
    Value<String?> proxyId = const Value.absent(),
    Value<String?> agentKeyFingerprint = const Value.absent(),
  }) => SftpConnectionRow(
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
    connectTimeoutSeconds: connectTimeoutSeconds ?? this.connectTimeoutSeconds,
    keepAliveSeconds: keepAliveSeconds ?? this.keepAliveSeconds,
    jumpHostId: jumpHostId.present ? jumpHostId.value : this.jumpHostId,
    options: options ?? this.options,
    favorite: favorite ?? this.favorite,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastConnectedAt: lastConnectedAt.present ? lastConnectedAt.value : this.lastConnectedAt,
    connectCount: connectCount ?? this.connectCount,
    proxyId: proxyId.present ? proxyId.value : this.proxyId,
    agentKeyFingerprint: agentKeyFingerprint.present ? agentKeyFingerprint.value : this.agentKeyFingerprint,
  );
  SftpConnectionRow copyWithCompanion(SftpConnectionsCompanion data) {
    return SftpConnectionRow(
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
      connectTimeoutSeconds: data.connectTimeoutSeconds.present
          ? data.connectTimeoutSeconds.value
          : this.connectTimeoutSeconds,
      keepAliveSeconds: data.keepAliveSeconds.present ? data.keepAliveSeconds.value : this.keepAliveSeconds,
      jumpHostId: data.jumpHostId.present ? data.jumpHostId.value : this.jumpHostId,
      options: data.options.present ? data.options.value : this.options,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      lastConnectedAt: data.lastConnectedAt.present ? data.lastConnectedAt.value : this.lastConnectedAt,
      connectCount: data.connectCount.present ? data.connectCount.value : this.connectCount,
      proxyId: data.proxyId.present ? data.proxyId.value : this.proxyId,
      agentKeyFingerprint: data.agentKeyFingerprint.present ? data.agentKeyFingerprint.value : this.agentKeyFingerprint,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SftpConnectionRow(')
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
          ..write('connectTimeoutSeconds: $connectTimeoutSeconds, ')
          ..write('keepAliveSeconds: $keepAliveSeconds, ')
          ..write('jumpHostId: $jumpHostId, ')
          ..write('options: $options, ')
          ..write('favorite: $favorite, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastConnectedAt: $lastConnectedAt, ')
          ..write('connectCount: $connectCount, ')
          ..write('proxyId: $proxyId, ')
          ..write('agentKeyFingerprint: $agentKeyFingerprint')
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
    connectTimeoutSeconds,
    keepAliveSeconds,
    jumpHostId,
    options,
    favorite,
    createdAt,
    updatedAt,
    lastConnectedAt,
    connectCount,
    proxyId,
    agentKeyFingerprint,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SftpConnectionRow &&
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
          other.connectTimeoutSeconds == this.connectTimeoutSeconds &&
          other.keepAliveSeconds == this.keepAliveSeconds &&
          other.jumpHostId == this.jumpHostId &&
          other.options == this.options &&
          other.favorite == this.favorite &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.lastConnectedAt == this.lastConnectedAt &&
          other.connectCount == this.connectCount &&
          other.proxyId == this.proxyId &&
          other.agentKeyFingerprint == this.agentKeyFingerprint);
}

class SftpConnectionsCompanion extends UpdateCompanion<SftpConnectionRow> {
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
  final Value<int> connectTimeoutSeconds;
  final Value<int> keepAliveSeconds;
  final Value<String?> jumpHostId;
  final Value<String> options;
  final Value<bool> favorite;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> lastConnectedAt;
  final Value<int> connectCount;
  final Value<String?> proxyId;
  final Value<String?> agentKeyFingerprint;
  final Value<int> rowid;
  const SftpConnectionsCompanion({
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
    this.connectTimeoutSeconds = const Value.absent(),
    this.keepAliveSeconds = const Value.absent(),
    this.jumpHostId = const Value.absent(),
    this.options = const Value.absent(),
    this.favorite = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.lastConnectedAt = const Value.absent(),
    this.connectCount = const Value.absent(),
    this.proxyId = const Value.absent(),
    this.agentKeyFingerprint = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SftpConnectionsCompanion.insert({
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
    this.connectTimeoutSeconds = const Value.absent(),
    this.keepAliveSeconds = const Value.absent(),
    this.jumpHostId = const Value.absent(),
    this.options = const Value.absent(),
    this.favorite = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.lastConnectedAt = const Value.absent(),
    this.connectCount = const Value.absent(),
    this.proxyId = const Value.absent(),
    this.agentKeyFingerprint = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       host = Value(host),
       authMethod = Value(authMethod),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<SftpConnectionRow> custom({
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
    Expression<int>? connectTimeoutSeconds,
    Expression<int>? keepAliveSeconds,
    Expression<String>? jumpHostId,
    Expression<String>? options,
    Expression<bool>? favorite,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? lastConnectedAt,
    Expression<int>? connectCount,
    Expression<String>? proxyId,
    Expression<String>? agentKeyFingerprint,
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
      if (connectTimeoutSeconds != null) 'connect_timeout_seconds': connectTimeoutSeconds,
      if (keepAliveSeconds != null) 'keep_alive_seconds': keepAliveSeconds,
      if (jumpHostId != null) 'jump_host_id': jumpHostId,
      if (options != null) 'options': options,
      if (favorite != null) 'favorite': favorite,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (lastConnectedAt != null) 'last_connected_at': lastConnectedAt,
      if (connectCount != null) 'connect_count': connectCount,
      if (proxyId != null) 'proxy_id': proxyId,
      if (agentKeyFingerprint != null) 'agent_key_fingerprint': agentKeyFingerprint,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SftpConnectionsCompanion copyWith({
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
    Value<int>? connectTimeoutSeconds,
    Value<int>? keepAliveSeconds,
    Value<String?>? jumpHostId,
    Value<String>? options,
    Value<bool>? favorite,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? lastConnectedAt,
    Value<int>? connectCount,
    Value<String?>? proxyId,
    Value<String?>? agentKeyFingerprint,
    Value<int>? rowid,
  }) {
    return SftpConnectionsCompanion(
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
      connectTimeoutSeconds: connectTimeoutSeconds ?? this.connectTimeoutSeconds,
      keepAliveSeconds: keepAliveSeconds ?? this.keepAliveSeconds,
      jumpHostId: jumpHostId ?? this.jumpHostId,
      options: options ?? this.options,
      favorite: favorite ?? this.favorite,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      connectCount: connectCount ?? this.connectCount,
      proxyId: proxyId ?? this.proxyId,
      agentKeyFingerprint: agentKeyFingerprint ?? this.agentKeyFingerprint,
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
    if (connectTimeoutSeconds.present) {
      map['connect_timeout_seconds'] = Variable<int>(connectTimeoutSeconds.value);
    }
    if (keepAliveSeconds.present) {
      map['keep_alive_seconds'] = Variable<int>(keepAliveSeconds.value);
    }
    if (jumpHostId.present) {
      map['jump_host_id'] = Variable<String>(jumpHostId.value);
    }
    if (options.present) {
      map['options'] = Variable<String>(options.value);
    }
    if (favorite.present) {
      map['favorite'] = Variable<bool>(favorite.value);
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
    if (proxyId.present) {
      map['proxy_id'] = Variable<String>(proxyId.value);
    }
    if (agentKeyFingerprint.present) {
      map['agent_key_fingerprint'] = Variable<String>(agentKeyFingerprint.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SftpConnectionsCompanion(')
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
          ..write('connectTimeoutSeconds: $connectTimeoutSeconds, ')
          ..write('keepAliveSeconds: $keepAliveSeconds, ')
          ..write('jumpHostId: $jumpHostId, ')
          ..write('options: $options, ')
          ..write('favorite: $favorite, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastConnectedAt: $lastConnectedAt, ')
          ..write('connectCount: $connectCount, ')
          ..write('proxyId: $proxyId, ')
          ..write('agentKeyFingerprint: $agentKeyFingerprint, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ConnectionGroupSettingsTable extends ConnectionGroupSettings
    with TableInfo<$ConnectionGroupSettingsTable, GroupSettingsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ConnectionGroupSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _groupIdMeta = const VerificationMeta('groupId');
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES connection_groups (id) ON DELETE CASCADE'),
  );
  static const VerificationMeta _usernameMeta = const VerificationMeta('username');
  @override
  late final GeneratedColumn<String> username = GeneratedColumn<String>(
    'username',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _portMeta = const VerificationMeta('port');
  @override
  late final GeneratedColumn<int> port = GeneratedColumn<int>(
    'port',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _authMethodMeta = const VerificationMeta('authMethod');
  @override
  late final GeneratedColumn<String> authMethod = GeneratedColumn<String>(
    'auth_method',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _proxyIdMeta = const VerificationMeta('proxyId');
  @override
  late final GeneratedColumn<String> proxyId = GeneratedColumn<String>(
    'proxy_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES network_proxies (id) ON DELETE SET NULL'),
  );
  static const VerificationMeta _connectTimeoutSecondsMeta = const VerificationMeta('connectTimeoutSeconds');
  @override
  late final GeneratedColumn<int> connectTimeoutSeconds = GeneratedColumn<int>(
    'connect_timeout_seconds',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _keepAliveSecondsMeta = const VerificationMeta('keepAliveSeconds');
  @override
  late final GeneratedColumn<int> keepAliveSeconds = GeneratedColumn<int>(
    'keep_alive_seconds',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _compressionMeta = const VerificationMeta('compression');
  @override
  late final GeneratedColumn<bool> compression = GeneratedColumn<bool>(
    'compression',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("compression" IN (0, 1))'),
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
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _executionPolicyMeta = const VerificationMeta('executionPolicy');
  @override
  late final GeneratedColumn<String> executionPolicy = GeneratedColumn<String>(
    'execution_policy',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _environmentMeta = const VerificationMeta('environment');
  @override
  late final GeneratedColumn<String> environment = GeneratedColumn<String>(
    'environment',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _agentForwardingMeta = const VerificationMeta('agentForwarding');
  @override
  late final GeneratedColumn<String> agentForwarding = GeneratedColumn<String>(
    'agent_forwarding',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _envVarsMeta = const VerificationMeta('envVars');
  @override
  late final GeneratedColumn<String> envVars = GeneratedColumn<String>(
    'env_vars',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    groupId,
    username,
    port,
    authMethod,
    credentialId,
    keyId,
    jumpHostId,
    proxyJump,
    proxyId,
    connectTimeoutSeconds,
    keepAliveSeconds,
    compression,
    terminalProfileId,
    startupCommand,
    executionPolicy,
    environment,
    agentForwarding,
    envVars,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'connection_group_settings';
  @override
  VerificationContext validateIntegrity(Insertable<GroupSettingsRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('group_id')) {
      context.handle(_groupIdMeta, groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta));
    } else if (isInserting) {
      context.missing(_groupIdMeta);
    }
    if (data.containsKey('username')) {
      context.handle(_usernameMeta, username.isAcceptableOrUnknown(data['username']!, _usernameMeta));
    }
    if (data.containsKey('port')) {
      context.handle(_portMeta, port.isAcceptableOrUnknown(data['port']!, _portMeta));
    }
    if (data.containsKey('auth_method')) {
      context.handle(_authMethodMeta, authMethod.isAcceptableOrUnknown(data['auth_method']!, _authMethodMeta));
    }
    if (data.containsKey('credential_id')) {
      context.handle(_credentialIdMeta, credentialId.isAcceptableOrUnknown(data['credential_id']!, _credentialIdMeta));
    }
    if (data.containsKey('key_id')) {
      context.handle(_keyIdMeta, keyId.isAcceptableOrUnknown(data['key_id']!, _keyIdMeta));
    }
    if (data.containsKey('jump_host_id')) {
      context.handle(_jumpHostIdMeta, jumpHostId.isAcceptableOrUnknown(data['jump_host_id']!, _jumpHostIdMeta));
    }
    if (data.containsKey('proxy_jump')) {
      context.handle(_proxyJumpMeta, proxyJump.isAcceptableOrUnknown(data['proxy_jump']!, _proxyJumpMeta));
    }
    if (data.containsKey('proxy_id')) {
      context.handle(_proxyIdMeta, proxyId.isAcceptableOrUnknown(data['proxy_id']!, _proxyIdMeta));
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
    if (data.containsKey('execution_policy')) {
      context.handle(
        _executionPolicyMeta,
        executionPolicy.isAcceptableOrUnknown(data['execution_policy']!, _executionPolicyMeta),
      );
    }
    if (data.containsKey('environment')) {
      context.handle(_environmentMeta, environment.isAcceptableOrUnknown(data['environment']!, _environmentMeta));
    }
    if (data.containsKey('agent_forwarding')) {
      context.handle(
        _agentForwardingMeta,
        agentForwarding.isAcceptableOrUnknown(data['agent_forwarding']!, _agentForwardingMeta),
      );
    }
    if (data.containsKey('env_vars')) {
      context.handle(_envVarsMeta, envVars.isAcceptableOrUnknown(data['env_vars']!, _envVarsMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {groupId};
  @override
  GroupSettingsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GroupSettingsRow(
      groupId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}group_id'])!,
      username: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}username']),
      port: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}port']),
      authMethod: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}auth_method']),
      credentialId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}credential_id']),
      keyId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key_id']),
      jumpHostId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}jump_host_id']),
      proxyJump: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}proxy_jump']),
      proxyId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}proxy_id']),
      connectTimeoutSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}connect_timeout_seconds'],
      ),
      keepAliveSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}keep_alive_seconds'],
      ),
      compression: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}compression']),
      terminalProfileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}terminal_profile_id'],
      ),
      startupCommand: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}startup_command']),
      executionPolicy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}execution_policy'],
      ),
      environment: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}environment']),
      agentForwarding: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_forwarding'],
      ),
      envVars: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}env_vars']),
    );
  }

  @override
  $ConnectionGroupSettingsTable createAlias(String alias) {
    return $ConnectionGroupSettingsTable(attachedDatabase, alias);
  }
}

class GroupSettingsRow extends DataClass implements Insertable<GroupSettingsRow> {
  final String groupId;
  final String? username;
  final int? port;
  final String? authMethod;
  final String? credentialId;
  final String? keyId;
  final String? jumpHostId;
  final String? proxyJump;
  final String? proxyId;
  final int? connectTimeoutSeconds;
  final int? keepAliveSeconds;
  final bool? compression;
  final String? terminalProfileId;
  final String? startupCommand;
  final String? executionPolicy;
  final String? environment;

  /// `AgentForwarding` name.
  final String? agentForwarding;

  /// JSON array of `ConnectionEnvVar`, secret values empty.
  final String? envVars;
  const GroupSettingsRow({
    required this.groupId,
    this.username,
    this.port,
    this.authMethod,
    this.credentialId,
    this.keyId,
    this.jumpHostId,
    this.proxyJump,
    this.proxyId,
    this.connectTimeoutSeconds,
    this.keepAliveSeconds,
    this.compression,
    this.terminalProfileId,
    this.startupCommand,
    this.executionPolicy,
    this.environment,
    this.agentForwarding,
    this.envVars,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['group_id'] = Variable<String>(groupId);
    if (!nullToAbsent || username != null) {
      map['username'] = Variable<String>(username);
    }
    if (!nullToAbsent || port != null) {
      map['port'] = Variable<int>(port);
    }
    if (!nullToAbsent || authMethod != null) {
      map['auth_method'] = Variable<String>(authMethod);
    }
    if (!nullToAbsent || credentialId != null) {
      map['credential_id'] = Variable<String>(credentialId);
    }
    if (!nullToAbsent || keyId != null) {
      map['key_id'] = Variable<String>(keyId);
    }
    if (!nullToAbsent || jumpHostId != null) {
      map['jump_host_id'] = Variable<String>(jumpHostId);
    }
    if (!nullToAbsent || proxyJump != null) {
      map['proxy_jump'] = Variable<String>(proxyJump);
    }
    if (!nullToAbsent || proxyId != null) {
      map['proxy_id'] = Variable<String>(proxyId);
    }
    if (!nullToAbsent || connectTimeoutSeconds != null) {
      map['connect_timeout_seconds'] = Variable<int>(connectTimeoutSeconds);
    }
    if (!nullToAbsent || keepAliveSeconds != null) {
      map['keep_alive_seconds'] = Variable<int>(keepAliveSeconds);
    }
    if (!nullToAbsent || compression != null) {
      map['compression'] = Variable<bool>(compression);
    }
    if (!nullToAbsent || terminalProfileId != null) {
      map['terminal_profile_id'] = Variable<String>(terminalProfileId);
    }
    if (!nullToAbsent || startupCommand != null) {
      map['startup_command'] = Variable<String>(startupCommand);
    }
    if (!nullToAbsent || executionPolicy != null) {
      map['execution_policy'] = Variable<String>(executionPolicy);
    }
    if (!nullToAbsent || environment != null) {
      map['environment'] = Variable<String>(environment);
    }
    if (!nullToAbsent || agentForwarding != null) {
      map['agent_forwarding'] = Variable<String>(agentForwarding);
    }
    if (!nullToAbsent || envVars != null) {
      map['env_vars'] = Variable<String>(envVars);
    }
    return map;
  }

  ConnectionGroupSettingsCompanion toCompanion(bool nullToAbsent) {
    return ConnectionGroupSettingsCompanion(
      groupId: Value(groupId),
      username: username == null && nullToAbsent ? const Value.absent() : Value(username),
      port: port == null && nullToAbsent ? const Value.absent() : Value(port),
      authMethod: authMethod == null && nullToAbsent ? const Value.absent() : Value(authMethod),
      credentialId: credentialId == null && nullToAbsent ? const Value.absent() : Value(credentialId),
      keyId: keyId == null && nullToAbsent ? const Value.absent() : Value(keyId),
      jumpHostId: jumpHostId == null && nullToAbsent ? const Value.absent() : Value(jumpHostId),
      proxyJump: proxyJump == null && nullToAbsent ? const Value.absent() : Value(proxyJump),
      proxyId: proxyId == null && nullToAbsent ? const Value.absent() : Value(proxyId),
      connectTimeoutSeconds: connectTimeoutSeconds == null && nullToAbsent
          ? const Value.absent()
          : Value(connectTimeoutSeconds),
      keepAliveSeconds: keepAliveSeconds == null && nullToAbsent ? const Value.absent() : Value(keepAliveSeconds),
      compression: compression == null && nullToAbsent ? const Value.absent() : Value(compression),
      terminalProfileId: terminalProfileId == null && nullToAbsent ? const Value.absent() : Value(terminalProfileId),
      startupCommand: startupCommand == null && nullToAbsent ? const Value.absent() : Value(startupCommand),
      executionPolicy: executionPolicy == null && nullToAbsent ? const Value.absent() : Value(executionPolicy),
      environment: environment == null && nullToAbsent ? const Value.absent() : Value(environment),
      agentForwarding: agentForwarding == null && nullToAbsent ? const Value.absent() : Value(agentForwarding),
      envVars: envVars == null && nullToAbsent ? const Value.absent() : Value(envVars),
    );
  }

  factory GroupSettingsRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GroupSettingsRow(
      groupId: serializer.fromJson<String>(json['groupId']),
      username: serializer.fromJson<String?>(json['username']),
      port: serializer.fromJson<int?>(json['port']),
      authMethod: serializer.fromJson<String?>(json['authMethod']),
      credentialId: serializer.fromJson<String?>(json['credentialId']),
      keyId: serializer.fromJson<String?>(json['keyId']),
      jumpHostId: serializer.fromJson<String?>(json['jumpHostId']),
      proxyJump: serializer.fromJson<String?>(json['proxyJump']),
      proxyId: serializer.fromJson<String?>(json['proxyId']),
      connectTimeoutSeconds: serializer.fromJson<int?>(json['connectTimeoutSeconds']),
      keepAliveSeconds: serializer.fromJson<int?>(json['keepAliveSeconds']),
      compression: serializer.fromJson<bool?>(json['compression']),
      terminalProfileId: serializer.fromJson<String?>(json['terminalProfileId']),
      startupCommand: serializer.fromJson<String?>(json['startupCommand']),
      executionPolicy: serializer.fromJson<String?>(json['executionPolicy']),
      environment: serializer.fromJson<String?>(json['environment']),
      agentForwarding: serializer.fromJson<String?>(json['agentForwarding']),
      envVars: serializer.fromJson<String?>(json['envVars']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'groupId': serializer.toJson<String>(groupId),
      'username': serializer.toJson<String?>(username),
      'port': serializer.toJson<int?>(port),
      'authMethod': serializer.toJson<String?>(authMethod),
      'credentialId': serializer.toJson<String?>(credentialId),
      'keyId': serializer.toJson<String?>(keyId),
      'jumpHostId': serializer.toJson<String?>(jumpHostId),
      'proxyJump': serializer.toJson<String?>(proxyJump),
      'proxyId': serializer.toJson<String?>(proxyId),
      'connectTimeoutSeconds': serializer.toJson<int?>(connectTimeoutSeconds),
      'keepAliveSeconds': serializer.toJson<int?>(keepAliveSeconds),
      'compression': serializer.toJson<bool?>(compression),
      'terminalProfileId': serializer.toJson<String?>(terminalProfileId),
      'startupCommand': serializer.toJson<String?>(startupCommand),
      'executionPolicy': serializer.toJson<String?>(executionPolicy),
      'environment': serializer.toJson<String?>(environment),
      'agentForwarding': serializer.toJson<String?>(agentForwarding),
      'envVars': serializer.toJson<String?>(envVars),
    };
  }

  GroupSettingsRow copyWith({
    String? groupId,
    Value<String?> username = const Value.absent(),
    Value<int?> port = const Value.absent(),
    Value<String?> authMethod = const Value.absent(),
    Value<String?> credentialId = const Value.absent(),
    Value<String?> keyId = const Value.absent(),
    Value<String?> jumpHostId = const Value.absent(),
    Value<String?> proxyJump = const Value.absent(),
    Value<String?> proxyId = const Value.absent(),
    Value<int?> connectTimeoutSeconds = const Value.absent(),
    Value<int?> keepAliveSeconds = const Value.absent(),
    Value<bool?> compression = const Value.absent(),
    Value<String?> terminalProfileId = const Value.absent(),
    Value<String?> startupCommand = const Value.absent(),
    Value<String?> executionPolicy = const Value.absent(),
    Value<String?> environment = const Value.absent(),
    Value<String?> agentForwarding = const Value.absent(),
    Value<String?> envVars = const Value.absent(),
  }) => GroupSettingsRow(
    groupId: groupId ?? this.groupId,
    username: username.present ? username.value : this.username,
    port: port.present ? port.value : this.port,
    authMethod: authMethod.present ? authMethod.value : this.authMethod,
    credentialId: credentialId.present ? credentialId.value : this.credentialId,
    keyId: keyId.present ? keyId.value : this.keyId,
    jumpHostId: jumpHostId.present ? jumpHostId.value : this.jumpHostId,
    proxyJump: proxyJump.present ? proxyJump.value : this.proxyJump,
    proxyId: proxyId.present ? proxyId.value : this.proxyId,
    connectTimeoutSeconds: connectTimeoutSeconds.present ? connectTimeoutSeconds.value : this.connectTimeoutSeconds,
    keepAliveSeconds: keepAliveSeconds.present ? keepAliveSeconds.value : this.keepAliveSeconds,
    compression: compression.present ? compression.value : this.compression,
    terminalProfileId: terminalProfileId.present ? terminalProfileId.value : this.terminalProfileId,
    startupCommand: startupCommand.present ? startupCommand.value : this.startupCommand,
    executionPolicy: executionPolicy.present ? executionPolicy.value : this.executionPolicy,
    environment: environment.present ? environment.value : this.environment,
    agentForwarding: agentForwarding.present ? agentForwarding.value : this.agentForwarding,
    envVars: envVars.present ? envVars.value : this.envVars,
  );
  GroupSettingsRow copyWithCompanion(ConnectionGroupSettingsCompanion data) {
    return GroupSettingsRow(
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      username: data.username.present ? data.username.value : this.username,
      port: data.port.present ? data.port.value : this.port,
      authMethod: data.authMethod.present ? data.authMethod.value : this.authMethod,
      credentialId: data.credentialId.present ? data.credentialId.value : this.credentialId,
      keyId: data.keyId.present ? data.keyId.value : this.keyId,
      jumpHostId: data.jumpHostId.present ? data.jumpHostId.value : this.jumpHostId,
      proxyJump: data.proxyJump.present ? data.proxyJump.value : this.proxyJump,
      proxyId: data.proxyId.present ? data.proxyId.value : this.proxyId,
      connectTimeoutSeconds: data.connectTimeoutSeconds.present
          ? data.connectTimeoutSeconds.value
          : this.connectTimeoutSeconds,
      keepAliveSeconds: data.keepAliveSeconds.present ? data.keepAliveSeconds.value : this.keepAliveSeconds,
      compression: data.compression.present ? data.compression.value : this.compression,
      terminalProfileId: data.terminalProfileId.present ? data.terminalProfileId.value : this.terminalProfileId,
      startupCommand: data.startupCommand.present ? data.startupCommand.value : this.startupCommand,
      executionPolicy: data.executionPolicy.present ? data.executionPolicy.value : this.executionPolicy,
      environment: data.environment.present ? data.environment.value : this.environment,
      agentForwarding: data.agentForwarding.present ? data.agentForwarding.value : this.agentForwarding,
      envVars: data.envVars.present ? data.envVars.value : this.envVars,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GroupSettingsRow(')
          ..write('groupId: $groupId, ')
          ..write('username: $username, ')
          ..write('port: $port, ')
          ..write('authMethod: $authMethod, ')
          ..write('credentialId: $credentialId, ')
          ..write('keyId: $keyId, ')
          ..write('jumpHostId: $jumpHostId, ')
          ..write('proxyJump: $proxyJump, ')
          ..write('proxyId: $proxyId, ')
          ..write('connectTimeoutSeconds: $connectTimeoutSeconds, ')
          ..write('keepAliveSeconds: $keepAliveSeconds, ')
          ..write('compression: $compression, ')
          ..write('terminalProfileId: $terminalProfileId, ')
          ..write('startupCommand: $startupCommand, ')
          ..write('executionPolicy: $executionPolicy, ')
          ..write('environment: $environment, ')
          ..write('agentForwarding: $agentForwarding, ')
          ..write('envVars: $envVars')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    groupId,
    username,
    port,
    authMethod,
    credentialId,
    keyId,
    jumpHostId,
    proxyJump,
    proxyId,
    connectTimeoutSeconds,
    keepAliveSeconds,
    compression,
    terminalProfileId,
    startupCommand,
    executionPolicy,
    environment,
    agentForwarding,
    envVars,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GroupSettingsRow &&
          other.groupId == this.groupId &&
          other.username == this.username &&
          other.port == this.port &&
          other.authMethod == this.authMethod &&
          other.credentialId == this.credentialId &&
          other.keyId == this.keyId &&
          other.jumpHostId == this.jumpHostId &&
          other.proxyJump == this.proxyJump &&
          other.proxyId == this.proxyId &&
          other.connectTimeoutSeconds == this.connectTimeoutSeconds &&
          other.keepAliveSeconds == this.keepAliveSeconds &&
          other.compression == this.compression &&
          other.terminalProfileId == this.terminalProfileId &&
          other.startupCommand == this.startupCommand &&
          other.executionPolicy == this.executionPolicy &&
          other.environment == this.environment &&
          other.agentForwarding == this.agentForwarding &&
          other.envVars == this.envVars);
}

class ConnectionGroupSettingsCompanion extends UpdateCompanion<GroupSettingsRow> {
  final Value<String> groupId;
  final Value<String?> username;
  final Value<int?> port;
  final Value<String?> authMethod;
  final Value<String?> credentialId;
  final Value<String?> keyId;
  final Value<String?> jumpHostId;
  final Value<String?> proxyJump;
  final Value<String?> proxyId;
  final Value<int?> connectTimeoutSeconds;
  final Value<int?> keepAliveSeconds;
  final Value<bool?> compression;
  final Value<String?> terminalProfileId;
  final Value<String?> startupCommand;
  final Value<String?> executionPolicy;
  final Value<String?> environment;
  final Value<String?> agentForwarding;
  final Value<String?> envVars;
  final Value<int> rowid;
  const ConnectionGroupSettingsCompanion({
    this.groupId = const Value.absent(),
    this.username = const Value.absent(),
    this.port = const Value.absent(),
    this.authMethod = const Value.absent(),
    this.credentialId = const Value.absent(),
    this.keyId = const Value.absent(),
    this.jumpHostId = const Value.absent(),
    this.proxyJump = const Value.absent(),
    this.proxyId = const Value.absent(),
    this.connectTimeoutSeconds = const Value.absent(),
    this.keepAliveSeconds = const Value.absent(),
    this.compression = const Value.absent(),
    this.terminalProfileId = const Value.absent(),
    this.startupCommand = const Value.absent(),
    this.executionPolicy = const Value.absent(),
    this.environment = const Value.absent(),
    this.agentForwarding = const Value.absent(),
    this.envVars = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ConnectionGroupSettingsCompanion.insert({
    required String groupId,
    this.username = const Value.absent(),
    this.port = const Value.absent(),
    this.authMethod = const Value.absent(),
    this.credentialId = const Value.absent(),
    this.keyId = const Value.absent(),
    this.jumpHostId = const Value.absent(),
    this.proxyJump = const Value.absent(),
    this.proxyId = const Value.absent(),
    this.connectTimeoutSeconds = const Value.absent(),
    this.keepAliveSeconds = const Value.absent(),
    this.compression = const Value.absent(),
    this.terminalProfileId = const Value.absent(),
    this.startupCommand = const Value.absent(),
    this.executionPolicy = const Value.absent(),
    this.environment = const Value.absent(),
    this.agentForwarding = const Value.absent(),
    this.envVars = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : groupId = Value(groupId);
  static Insertable<GroupSettingsRow> custom({
    Expression<String>? groupId,
    Expression<String>? username,
    Expression<int>? port,
    Expression<String>? authMethod,
    Expression<String>? credentialId,
    Expression<String>? keyId,
    Expression<String>? jumpHostId,
    Expression<String>? proxyJump,
    Expression<String>? proxyId,
    Expression<int>? connectTimeoutSeconds,
    Expression<int>? keepAliveSeconds,
    Expression<bool>? compression,
    Expression<String>? terminalProfileId,
    Expression<String>? startupCommand,
    Expression<String>? executionPolicy,
    Expression<String>? environment,
    Expression<String>? agentForwarding,
    Expression<String>? envVars,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (groupId != null) 'group_id': groupId,
      if (username != null) 'username': username,
      if (port != null) 'port': port,
      if (authMethod != null) 'auth_method': authMethod,
      if (credentialId != null) 'credential_id': credentialId,
      if (keyId != null) 'key_id': keyId,
      if (jumpHostId != null) 'jump_host_id': jumpHostId,
      if (proxyJump != null) 'proxy_jump': proxyJump,
      if (proxyId != null) 'proxy_id': proxyId,
      if (connectTimeoutSeconds != null) 'connect_timeout_seconds': connectTimeoutSeconds,
      if (keepAliveSeconds != null) 'keep_alive_seconds': keepAliveSeconds,
      if (compression != null) 'compression': compression,
      if (terminalProfileId != null) 'terminal_profile_id': terminalProfileId,
      if (startupCommand != null) 'startup_command': startupCommand,
      if (executionPolicy != null) 'execution_policy': executionPolicy,
      if (environment != null) 'environment': environment,
      if (agentForwarding != null) 'agent_forwarding': agentForwarding,
      if (envVars != null) 'env_vars': envVars,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ConnectionGroupSettingsCompanion copyWith({
    Value<String>? groupId,
    Value<String?>? username,
    Value<int?>? port,
    Value<String?>? authMethod,
    Value<String?>? credentialId,
    Value<String?>? keyId,
    Value<String?>? jumpHostId,
    Value<String?>? proxyJump,
    Value<String?>? proxyId,
    Value<int?>? connectTimeoutSeconds,
    Value<int?>? keepAliveSeconds,
    Value<bool?>? compression,
    Value<String?>? terminalProfileId,
    Value<String?>? startupCommand,
    Value<String?>? executionPolicy,
    Value<String?>? environment,
    Value<String?>? agentForwarding,
    Value<String?>? envVars,
    Value<int>? rowid,
  }) {
    return ConnectionGroupSettingsCompanion(
      groupId: groupId ?? this.groupId,
      username: username ?? this.username,
      port: port ?? this.port,
      authMethod: authMethod ?? this.authMethod,
      credentialId: credentialId ?? this.credentialId,
      keyId: keyId ?? this.keyId,
      jumpHostId: jumpHostId ?? this.jumpHostId,
      proxyJump: proxyJump ?? this.proxyJump,
      proxyId: proxyId ?? this.proxyId,
      connectTimeoutSeconds: connectTimeoutSeconds ?? this.connectTimeoutSeconds,
      keepAliveSeconds: keepAliveSeconds ?? this.keepAliveSeconds,
      compression: compression ?? this.compression,
      terminalProfileId: terminalProfileId ?? this.terminalProfileId,
      startupCommand: startupCommand ?? this.startupCommand,
      executionPolicy: executionPolicy ?? this.executionPolicy,
      environment: environment ?? this.environment,
      agentForwarding: agentForwarding ?? this.agentForwarding,
      envVars: envVars ?? this.envVars,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (username.present) {
      map['username'] = Variable<String>(username.value);
    }
    if (port.present) {
      map['port'] = Variable<int>(port.value);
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
    if (jumpHostId.present) {
      map['jump_host_id'] = Variable<String>(jumpHostId.value);
    }
    if (proxyJump.present) {
      map['proxy_jump'] = Variable<String>(proxyJump.value);
    }
    if (proxyId.present) {
      map['proxy_id'] = Variable<String>(proxyId.value);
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
    if (terminalProfileId.present) {
      map['terminal_profile_id'] = Variable<String>(terminalProfileId.value);
    }
    if (startupCommand.present) {
      map['startup_command'] = Variable<String>(startupCommand.value);
    }
    if (executionPolicy.present) {
      map['execution_policy'] = Variable<String>(executionPolicy.value);
    }
    if (environment.present) {
      map['environment'] = Variable<String>(environment.value);
    }
    if (agentForwarding.present) {
      map['agent_forwarding'] = Variable<String>(agentForwarding.value);
    }
    if (envVars.present) {
      map['env_vars'] = Variable<String>(envVars.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ConnectionGroupSettingsCompanion(')
          ..write('groupId: $groupId, ')
          ..write('username: $username, ')
          ..write('port: $port, ')
          ..write('authMethod: $authMethod, ')
          ..write('credentialId: $credentialId, ')
          ..write('keyId: $keyId, ')
          ..write('jumpHostId: $jumpHostId, ')
          ..write('proxyJump: $proxyJump, ')
          ..write('proxyId: $proxyId, ')
          ..write('connectTimeoutSeconds: $connectTimeoutSeconds, ')
          ..write('keepAliveSeconds: $keepAliveSeconds, ')
          ..write('compression: $compression, ')
          ..write('terminalProfileId: $terminalProfileId, ')
          ..write('startupCommand: $startupCommand, ')
          ..write('executionPolicy: $executionPolicy, ')
          ..write('environment: $environment, ')
          ..write('agentForwarding: $agentForwarding, ')
          ..write('envVars: $envVars, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CommandHistoryTable extends CommandHistory with TableInfo<$CommandHistoryTable, CommandHistoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CommandHistoryTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'),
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
  static const VerificationMeta _digestMeta = const VerificationMeta('digest');
  @override
  late final GeneratedColumn<String> digest = GeneratedColumn<String>(
    'digest',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sealedMeta = const VerificationMeta('sealed');
  @override
  late final GeneratedColumn<Uint8List> sealed = GeneratedColumn<Uint8List>(
    'sealed',
    aliasedName,
    false,
    type: DriftSqlType.blob,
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
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _firstUsedAtMeta = const VerificationMeta('firstUsedAt');
  @override
  late final GeneratedColumn<DateTime> firstUsedAt = GeneratedColumn<DateTime>(
    'first_used_at',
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
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, connectionId, digest, sealed, useCount, firstUsedAt, lastUsedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'command_history';
  @override
  VerificationContext validateIntegrity(Insertable<CommandHistoryRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('connection_id')) {
      context.handle(_connectionIdMeta, connectionId.isAcceptableOrUnknown(data['connection_id']!, _connectionIdMeta));
    } else if (isInserting) {
      context.missing(_connectionIdMeta);
    }
    if (data.containsKey('digest')) {
      context.handle(_digestMeta, digest.isAcceptableOrUnknown(data['digest']!, _digestMeta));
    } else if (isInserting) {
      context.missing(_digestMeta);
    }
    if (data.containsKey('sealed')) {
      context.handle(_sealedMeta, sealed.isAcceptableOrUnknown(data['sealed']!, _sealedMeta));
    } else if (isInserting) {
      context.missing(_sealedMeta);
    }
    if (data.containsKey('use_count')) {
      context.handle(_useCountMeta, useCount.isAcceptableOrUnknown(data['use_count']!, _useCountMeta));
    }
    if (data.containsKey('first_used_at')) {
      context.handle(_firstUsedAtMeta, firstUsedAt.isAcceptableOrUnknown(data['first_used_at']!, _firstUsedAtMeta));
    } else if (isInserting) {
      context.missing(_firstUsedAtMeta);
    }
    if (data.containsKey('last_used_at')) {
      context.handle(_lastUsedAtMeta, lastUsedAt.isAcceptableOrUnknown(data['last_used_at']!, _lastUsedAtMeta));
    } else if (isInserting) {
      context.missing(_lastUsedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {connectionId, digest},
  ];
  @override
  CommandHistoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CommandHistoryRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      connectionId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}connection_id'])!,
      digest: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}digest'])!,
      sealed: attachedDatabase.typeMapping.read(DriftSqlType.blob, data['${effectivePrefix}sealed'])!,
      useCount: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}use_count'])!,
      firstUsedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}first_used_at'])!,
      lastUsedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}last_used_at'])!,
    );
  }

  @override
  $CommandHistoryTable createAlias(String alias) {
    return $CommandHistoryTable(attachedDatabase, alias);
  }
}

class CommandHistoryRow extends DataClass implements Insertable<CommandHistoryRow> {
  final int id;
  final String connectionId;
  final String digest;
  final Uint8List sealed;
  final int useCount;
  final DateTime firstUsedAt;
  final DateTime lastUsedAt;
  const CommandHistoryRow({
    required this.id,
    required this.connectionId,
    required this.digest,
    required this.sealed,
    required this.useCount,
    required this.firstUsedAt,
    required this.lastUsedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['connection_id'] = Variable<String>(connectionId);
    map['digest'] = Variable<String>(digest);
    map['sealed'] = Variable<Uint8List>(sealed);
    map['use_count'] = Variable<int>(useCount);
    map['first_used_at'] = Variable<DateTime>(firstUsedAt);
    map['last_used_at'] = Variable<DateTime>(lastUsedAt);
    return map;
  }

  CommandHistoryCompanion toCompanion(bool nullToAbsent) {
    return CommandHistoryCompanion(
      id: Value(id),
      connectionId: Value(connectionId),
      digest: Value(digest),
      sealed: Value(sealed),
      useCount: Value(useCount),
      firstUsedAt: Value(firstUsedAt),
      lastUsedAt: Value(lastUsedAt),
    );
  }

  factory CommandHistoryRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CommandHistoryRow(
      id: serializer.fromJson<int>(json['id']),
      connectionId: serializer.fromJson<String>(json['connectionId']),
      digest: serializer.fromJson<String>(json['digest']),
      sealed: serializer.fromJson<Uint8List>(json['sealed']),
      useCount: serializer.fromJson<int>(json['useCount']),
      firstUsedAt: serializer.fromJson<DateTime>(json['firstUsedAt']),
      lastUsedAt: serializer.fromJson<DateTime>(json['lastUsedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'connectionId': serializer.toJson<String>(connectionId),
      'digest': serializer.toJson<String>(digest),
      'sealed': serializer.toJson<Uint8List>(sealed),
      'useCount': serializer.toJson<int>(useCount),
      'firstUsedAt': serializer.toJson<DateTime>(firstUsedAt),
      'lastUsedAt': serializer.toJson<DateTime>(lastUsedAt),
    };
  }

  CommandHistoryRow copyWith({
    int? id,
    String? connectionId,
    String? digest,
    Uint8List? sealed,
    int? useCount,
    DateTime? firstUsedAt,
    DateTime? lastUsedAt,
  }) => CommandHistoryRow(
    id: id ?? this.id,
    connectionId: connectionId ?? this.connectionId,
    digest: digest ?? this.digest,
    sealed: sealed ?? this.sealed,
    useCount: useCount ?? this.useCount,
    firstUsedAt: firstUsedAt ?? this.firstUsedAt,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
  );
  CommandHistoryRow copyWithCompanion(CommandHistoryCompanion data) {
    return CommandHistoryRow(
      id: data.id.present ? data.id.value : this.id,
      connectionId: data.connectionId.present ? data.connectionId.value : this.connectionId,
      digest: data.digest.present ? data.digest.value : this.digest,
      sealed: data.sealed.present ? data.sealed.value : this.sealed,
      useCount: data.useCount.present ? data.useCount.value : this.useCount,
      firstUsedAt: data.firstUsedAt.present ? data.firstUsedAt.value : this.firstUsedAt,
      lastUsedAt: data.lastUsedAt.present ? data.lastUsedAt.value : this.lastUsedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CommandHistoryRow(')
          ..write('id: $id, ')
          ..write('connectionId: $connectionId, ')
          ..write('digest: $digest, ')
          ..write('sealed: $sealed, ')
          ..write('useCount: $useCount, ')
          ..write('firstUsedAt: $firstUsedAt, ')
          ..write('lastUsedAt: $lastUsedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, connectionId, digest, $driftBlobEquality.hash(sealed), useCount, firstUsedAt, lastUsedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CommandHistoryRow &&
          other.id == this.id &&
          other.connectionId == this.connectionId &&
          other.digest == this.digest &&
          $driftBlobEquality.equals(other.sealed, this.sealed) &&
          other.useCount == this.useCount &&
          other.firstUsedAt == this.firstUsedAt &&
          other.lastUsedAt == this.lastUsedAt);
}

class CommandHistoryCompanion extends UpdateCompanion<CommandHistoryRow> {
  final Value<int> id;
  final Value<String> connectionId;
  final Value<String> digest;
  final Value<Uint8List> sealed;
  final Value<int> useCount;
  final Value<DateTime> firstUsedAt;
  final Value<DateTime> lastUsedAt;
  const CommandHistoryCompanion({
    this.id = const Value.absent(),
    this.connectionId = const Value.absent(),
    this.digest = const Value.absent(),
    this.sealed = const Value.absent(),
    this.useCount = const Value.absent(),
    this.firstUsedAt = const Value.absent(),
    this.lastUsedAt = const Value.absent(),
  });
  CommandHistoryCompanion.insert({
    this.id = const Value.absent(),
    required String connectionId,
    required String digest,
    required Uint8List sealed,
    this.useCount = const Value.absent(),
    required DateTime firstUsedAt,
    required DateTime lastUsedAt,
  }) : connectionId = Value(connectionId),
       digest = Value(digest),
       sealed = Value(sealed),
       firstUsedAt = Value(firstUsedAt),
       lastUsedAt = Value(lastUsedAt);
  static Insertable<CommandHistoryRow> custom({
    Expression<int>? id,
    Expression<String>? connectionId,
    Expression<String>? digest,
    Expression<Uint8List>? sealed,
    Expression<int>? useCount,
    Expression<DateTime>? firstUsedAt,
    Expression<DateTime>? lastUsedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (connectionId != null) 'connection_id': connectionId,
      if (digest != null) 'digest': digest,
      if (sealed != null) 'sealed': sealed,
      if (useCount != null) 'use_count': useCount,
      if (firstUsedAt != null) 'first_used_at': firstUsedAt,
      if (lastUsedAt != null) 'last_used_at': lastUsedAt,
    });
  }

  CommandHistoryCompanion copyWith({
    Value<int>? id,
    Value<String>? connectionId,
    Value<String>? digest,
    Value<Uint8List>? sealed,
    Value<int>? useCount,
    Value<DateTime>? firstUsedAt,
    Value<DateTime>? lastUsedAt,
  }) {
    return CommandHistoryCompanion(
      id: id ?? this.id,
      connectionId: connectionId ?? this.connectionId,
      digest: digest ?? this.digest,
      sealed: sealed ?? this.sealed,
      useCount: useCount ?? this.useCount,
      firstUsedAt: firstUsedAt ?? this.firstUsedAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (connectionId.present) {
      map['connection_id'] = Variable<String>(connectionId.value);
    }
    if (digest.present) {
      map['digest'] = Variable<String>(digest.value);
    }
    if (sealed.present) {
      map['sealed'] = Variable<Uint8List>(sealed.value);
    }
    if (useCount.present) {
      map['use_count'] = Variable<int>(useCount.value);
    }
    if (firstUsedAt.present) {
      map['first_used_at'] = Variable<DateTime>(firstUsedAt.value);
    }
    if (lastUsedAt.present) {
      map['last_used_at'] = Variable<DateTime>(lastUsedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CommandHistoryCompanion(')
          ..write('id: $id, ')
          ..write('connectionId: $connectionId, ')
          ..write('digest: $digest, ')
          ..write('sealed: $sealed, ')
          ..write('useCount: $useCount, ')
          ..write('firstUsedAt: $firstUsedAt, ')
          ..write('lastUsedAt: $lastUsedAt')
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
  late final $NetworkProxiesTable networkProxies = $NetworkProxiesTable(this);
  late final $ConnectionsTable connections = $ConnectionsTable(this);
  late final $KnownHostsTable knownHosts = $KnownHostsTable(this);
  late final $SessionHistoryTable sessionHistory = $SessionHistoryTable(this);
  late final $PortForwardsTable portForwards = $PortForwardsTable(this);
  late final $SnippetsTable snippets = $SnippetsTable(this);
  late final $AppSettingsTableTable appSettingsTable = $AppSettingsTableTable(this);
  late final $ActivityEventsTable activityEvents = $ActivityEventsTable(this);
  late final $JobsTable jobs = $JobsTable(this);
  late final $JobLogsTable jobLogs = $JobLogsTable(this);
  late final $MetricSamplesTable metricSamples = $MetricSamplesTable(this);
  late final $EndpointsTable endpoints = $EndpointsTable(this);
  late final $SftpConnectionsTable sftpConnections = $SftpConnectionsTable(this);
  late final $ConnectionGroupSettingsTable connectionGroupSettings = $ConnectionGroupSettingsTable(this);
  late final $CommandHistoryTable commandHistory = $CommandHistoryTable(this);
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
  late final Index idxActivityAt = Index('idx_activity_at', 'CREATE INDEX idx_activity_at ON activity_events (at)');
  late final Index idxActivityCategory = Index(
    'idx_activity_category',
    'CREATE INDEX idx_activity_category ON activity_events (category, at)',
  );
  late final Index idxActivityConnection = Index(
    'idx_activity_connection',
    'CREATE INDEX idx_activity_connection ON activity_events (connection_id, at)',
  );
  late final Index idxJobsState = Index('idx_jobs_state', 'CREATE INDEX idx_jobs_state ON jobs (state)');
  late final Index idxJobsCreated = Index('idx_jobs_created', 'CREATE INDEX idx_jobs_created ON jobs (created_at)');
  late final Index idxJobLogsJob = Index('idx_job_logs_job', 'CREATE INDEX idx_job_logs_job ON job_logs (job_id, id)');
  late final Index idxJobLogsAt = Index('idx_job_logs_at', 'CREATE INDEX idx_job_logs_at ON job_logs (at)');
  late final Index idxMetricsConnection = Index(
    'idx_metrics_connection',
    'CREATE INDEX idx_metrics_connection ON metric_samples (connection_id, at)',
  );
  late final Index idxMetricsAt = Index('idx_metrics_at', 'CREATE INDEX idx_metrics_at ON metric_samples (at)');
  late final Index idxEndpointsGroup = Index(
    'idx_endpoints_group',
    'CREATE INDEX idx_endpoints_group ON endpoints (group_id)',
  );
  late final Index idxSftpConnectionsGroup = Index(
    'idx_sftp_connections_group',
    'CREATE INDEX idx_sftp_connections_group ON sftp_connections (group_id)',
  );
  late final Index idxCommandHistoryConnection = Index(
    'idx_command_history_connection',
    'CREATE INDEX idx_command_history_connection ON command_history (connection_id, last_used_at)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    connectionGroups,
    credentials,
    sshKeys,
    terminalProfiles,
    networkProxies,
    connections,
    knownHosts,
    sessionHistory,
    portForwards,
    snippets,
    appSettingsTable,
    activityEvents,
    jobs,
    jobLogs,
    metricSamples,
    endpoints,
    sftpConnections,
    connectionGroupSettings,
    commandHistory,
    idxGroupsParent,
    idxConnectionsGroup,
    idxConnectionsFavorite,
    idxConnectionsLastConnected,
    idxKnownHostsPattern,
    idxHistoryConnection,
    idxHistoryStarted,
    idxForwardsConnection,
    idxSnippetsFolder,
    idxActivityAt,
    idxActivityCategory,
    idxActivityConnection,
    idxJobsState,
    idxJobsCreated,
    idxJobLogsJob,
    idxJobLogsAt,
    idxMetricsConnection,
    idxMetricsAt,
    idxEndpointsGroup,
    idxSftpConnectionsGroup,
    idxCommandHistoryConnection,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName('connection_groups', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connection_groups', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('credentials', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('network_proxies', kind: UpdateKind.update)],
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
      on: TableUpdateQuery.onTableName('network_proxies', limitUpdateKind: UpdateKind.delete),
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
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('activity_events', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('jobs', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('jobs', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('job_logs', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('metric_samples', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('credentials', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('endpoints', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('endpoints', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connection_groups', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('endpoints', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connection_groups', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('sftp_connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('credentials', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('sftp_connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('ssh_keys', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('sftp_connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('sftp_connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('network_proxies', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('sftp_connections', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connection_groups', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connection_group_settings', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('credentials', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connection_group_settings', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('ssh_keys', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connection_group_settings', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connection_group_settings', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('network_proxies', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connection_group_settings', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('terminal_profiles', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('connection_group_settings', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('connections', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('command_history', kind: UpdateKind.delete)],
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

  static MultiTypedResultKey<$EndpointsTable, List<EndpointRow>> _endpointsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.endpoints, aliasName: 'connection_groups__id__endpoints__group_id');

  $$EndpointsTableProcessedTableManager get endpointsRefs {
    final manager = $$EndpointsTableTableManager(
      $_db,
      $_db.endpoints,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_endpointsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$SftpConnectionsTable, List<SftpConnectionRow>> _sftpConnectionsRefsTable(
    _$AppDatabase db,
  ) =>
      MultiTypedResultKey.fromTable(db.sftpConnections, aliasName: 'connection_groups__id__sftp_connections__group_id');

  $$SftpConnectionsTableProcessedTableManager get sftpConnectionsRefs {
    final manager = $$SftpConnectionsTableTableManager(
      $_db,
      $_db.sftpConnections,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sftpConnectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$ConnectionGroupSettingsTable, List<GroupSettingsRow>> _connectionGroupSettingsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.connectionGroupSettings,
    aliasName: 'connection_groups__id__connection_group_settings__group_id',
  );

  $$ConnectionGroupSettingsTableProcessedTableManager get connectionGroupSettingsRefs {
    final manager = $$ConnectionGroupSettingsTableTableManager(
      $_db,
      $_db.connectionGroupSettings,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionGroupSettingsRefsTable($_db));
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

  Expression<bool> endpointsRefs(Expression<bool> Function($$EndpointsTableFilterComposer f) f) {
    final $$EndpointsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.endpoints,
      getReferencedColumn: (t) => t.groupId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$EndpointsTableFilterComposer(
            $db: $db,
            $table: $db.endpoints,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> sftpConnectionsRefs(Expression<bool> Function($$SftpConnectionsTableFilterComposer f) f) {
    final $$SftpConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.groupId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> connectionGroupSettingsRefs(
    Expression<bool> Function($$ConnectionGroupSettingsTableFilterComposer f) f,
  ) {
    final $$ConnectionGroupSettingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.groupId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableFilterComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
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

  Expression<T> endpointsRefs<T extends Object>(Expression<T> Function($$EndpointsTableAnnotationComposer a) f) {
    final $$EndpointsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.endpoints,
      getReferencedColumn: (t) => t.groupId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$EndpointsTableAnnotationComposer(
            $db: $db,
            $table: $db.endpoints,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> sftpConnectionsRefs<T extends Object>(
    Expression<T> Function($$SftpConnectionsTableAnnotationComposer a) f,
  ) {
    final $$SftpConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.groupId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> connectionGroupSettingsRefs<T extends Object>(
    Expression<T> Function($$ConnectionGroupSettingsTableAnnotationComposer a) f,
  ) {
    final $$ConnectionGroupSettingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.groupId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableAnnotationComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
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
          PrefetchHooks Function({
            bool parentId,
            bool connectionsRefs,
            bool endpointsRefs,
            bool sftpConnectionsRefs,
            bool connectionGroupSettingsRefs,
          })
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
          prefetchHooksCallback:
              ({
                parentId = false,
                connectionsRefs = false,
                endpointsRefs = false,
                sftpConnectionsRefs = false,
                connectionGroupSettingsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (connectionsRefs) db.connections,
                    if (endpointsRefs) db.endpoints,
                    if (sftpConnectionsRefs) db.sftpConnections,
                    if (connectionGroupSettingsRefs) db.connectionGroupSettings,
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
                          managerFromTypedResult: (p0) =>
                              $$ConnectionGroupsTableReferences(db, table, p0).connectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'group_id',
                          typedResults: items,
                        ),
                      if (endpointsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionGroupRow,
                          $ConnectionGroupsTable,
                          EndpointRow,
                          $EndpointsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionGroupsTableReferences._endpointsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConnectionGroupsTableReferences(db, table, p0).endpointsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'group_id',
                          typedResults: items,
                        ),
                      if (sftpConnectionsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionGroupRow,
                          $ConnectionGroupsTable,
                          SftpConnectionRow,
                          $SftpConnectionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionGroupsTableReferences._sftpConnectionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConnectionGroupsTableReferences(db, table, p0).sftpConnectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'group_id',
                          typedResults: items,
                        ),
                      if (connectionGroupSettingsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionGroupRow,
                          $ConnectionGroupsTable,
                          GroupSettingsRow,
                          $ConnectionGroupSettingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionGroupsTableReferences._connectionGroupSettingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConnectionGroupsTableReferences(db, table, p0).connectionGroupSettingsRefs,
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
      PrefetchHooks Function({
        bool parentId,
        bool connectionsRefs,
        bool endpointsRefs,
        bool sftpConnectionsRefs,
        bool connectionGroupSettingsRefs,
      })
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

  static MultiTypedResultKey<$NetworkProxiesTable, List<NetworkProxyRow>> _networkProxiesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.networkProxies, aliasName: 'credentials__id__network_proxies__credential_id');

  $$NetworkProxiesTableProcessedTableManager get networkProxiesRefs {
    final manager = $$NetworkProxiesTableTableManager(
      $_db,
      $_db.networkProxies,
    ).filter((f) => f.credentialId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_networkProxiesRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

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

  static MultiTypedResultKey<$EndpointsTable, List<EndpointRow>> _endpointsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.endpoints, aliasName: 'credentials__id__endpoints__credential_id');

  $$EndpointsTableProcessedTableManager get endpointsRefs {
    final manager = $$EndpointsTableTableManager(
      $_db,
      $_db.endpoints,
    ).filter((f) => f.credentialId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_endpointsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$SftpConnectionsTable, List<SftpConnectionRow>> _sftpConnectionsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.sftpConnections, aliasName: 'credentials__id__sftp_connections__credential_id');

  $$SftpConnectionsTableProcessedTableManager get sftpConnectionsRefs {
    final manager = $$SftpConnectionsTableTableManager(
      $_db,
      $_db.sftpConnections,
    ).filter((f) => f.credentialId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sftpConnectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$ConnectionGroupSettingsTable, List<GroupSettingsRow>> _connectionGroupSettingsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.connectionGroupSettings,
    aliasName: 'credentials__id__connection_group_settings__credential_id',
  );

  $$ConnectionGroupSettingsTableProcessedTableManager get connectionGroupSettingsRefs {
    final manager = $$ConnectionGroupSettingsTableTableManager(
      $_db,
      $_db.connectionGroupSettings,
    ).filter((f) => f.credentialId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionGroupSettingsRefsTable($_db));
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

  Expression<bool> networkProxiesRefs(Expression<bool> Function($$NetworkProxiesTableFilterComposer f) f) {
    final $$NetworkProxiesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableFilterComposer(
            $db: $db,
            $table: $db.networkProxies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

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

  Expression<bool> endpointsRefs(Expression<bool> Function($$EndpointsTableFilterComposer f) f) {
    final $$EndpointsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.endpoints,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$EndpointsTableFilterComposer(
            $db: $db,
            $table: $db.endpoints,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> sftpConnectionsRefs(Expression<bool> Function($$SftpConnectionsTableFilterComposer f) f) {
    final $$SftpConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> connectionGroupSettingsRefs(
    Expression<bool> Function($$ConnectionGroupSettingsTableFilterComposer f) f,
  ) {
    final $$ConnectionGroupSettingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableFilterComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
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

  Expression<T> networkProxiesRefs<T extends Object>(
    Expression<T> Function($$NetworkProxiesTableAnnotationComposer a) f,
  ) {
    final $$NetworkProxiesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableAnnotationComposer(
            $db: $db,
            $table: $db.networkProxies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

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

  Expression<T> endpointsRefs<T extends Object>(Expression<T> Function($$EndpointsTableAnnotationComposer a) f) {
    final $$EndpointsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.endpoints,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$EndpointsTableAnnotationComposer(
            $db: $db,
            $table: $db.endpoints,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> sftpConnectionsRefs<T extends Object>(
    Expression<T> Function($$SftpConnectionsTableAnnotationComposer a) f,
  ) {
    final $$SftpConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> connectionGroupSettingsRefs<T extends Object>(
    Expression<T> Function($$ConnectionGroupSettingsTableAnnotationComposer a) f,
  ) {
    final $$ConnectionGroupSettingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.credentialId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableAnnotationComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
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
          PrefetchHooks Function({
            bool networkProxiesRefs,
            bool connectionsRefs,
            bool endpointsRefs,
            bool sftpConnectionsRefs,
            bool connectionGroupSettingsRefs,
          })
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
          prefetchHooksCallback:
              ({
                networkProxiesRefs = false,
                connectionsRefs = false,
                endpointsRefs = false,
                sftpConnectionsRefs = false,
                connectionGroupSettingsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (networkProxiesRefs) db.networkProxies,
                    if (connectionsRefs) db.connections,
                    if (endpointsRefs) db.endpoints,
                    if (sftpConnectionsRefs) db.sftpConnections,
                    if (connectionGroupSettingsRefs) db.connectionGroupSettings,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (networkProxiesRefs)
                        await $_getPrefetchedDataByColumns<
                          CredentialRow,
                          $CredentialsTable,
                          NetworkProxyRow,
                          $NetworkProxiesTable
                        >(
                          currentTable: table,
                          referencedTable: $$CredentialsTableReferences._networkProxiesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CredentialsTableReferences(db, table, p0).networkProxiesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'credential_id',
                          typedResults: items,
                        ),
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
                      if (endpointsRefs)
                        await $_getPrefetchedDataByColumns<
                          CredentialRow,
                          $CredentialsTable,
                          EndpointRow,
                          $EndpointsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CredentialsTableReferences._endpointsRefsTable(db),
                          managerFromTypedResult: (p0) => $$CredentialsTableReferences(db, table, p0).endpointsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'credential_id',
                          typedResults: items,
                        ),
                      if (sftpConnectionsRefs)
                        await $_getPrefetchedDataByColumns<
                          CredentialRow,
                          $CredentialsTable,
                          SftpConnectionRow,
                          $SftpConnectionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CredentialsTableReferences._sftpConnectionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CredentialsTableReferences(db, table, p0).sftpConnectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'credential_id',
                          typedResults: items,
                        ),
                      if (connectionGroupSettingsRefs)
                        await $_getPrefetchedDataByColumns<
                          CredentialRow,
                          $CredentialsTable,
                          GroupSettingsRow,
                          $ConnectionGroupSettingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CredentialsTableReferences._connectionGroupSettingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CredentialsTableReferences(db, table, p0).connectionGroupSettingsRefs,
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
      PrefetchHooks Function({
        bool networkProxiesRefs,
        bool connectionsRefs,
        bool endpointsRefs,
        bool sftpConnectionsRefs,
        bool connectionGroupSettingsRefs,
      })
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
  Value<String?> certificate,
  Value<String?> certificatePath,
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
  Value<String?> certificate,
  Value<String?> certificatePath,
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

  static MultiTypedResultKey<$SftpConnectionsTable, List<SftpConnectionRow>> _sftpConnectionsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.sftpConnections, aliasName: 'ssh_keys__id__sftp_connections__key_id');

  $$SftpConnectionsTableProcessedTableManager get sftpConnectionsRefs {
    final manager = $$SftpConnectionsTableTableManager(
      $_db,
      $_db.sftpConnections,
    ).filter((f) => f.keyId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sftpConnectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$ConnectionGroupSettingsTable, List<GroupSettingsRow>> _connectionGroupSettingsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.connectionGroupSettings,
    aliasName: 'ssh_keys__id__connection_group_settings__key_id',
  );

  $$ConnectionGroupSettingsTableProcessedTableManager get connectionGroupSettingsRefs {
    final manager = $$ConnectionGroupSettingsTableTableManager(
      $_db,
      $_db.connectionGroupSettings,
    ).filter((f) => f.keyId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionGroupSettingsRefsTable($_db));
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

  ColumnFilters<String> get certificate =>
      $composableBuilder(column: $table.certificate, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get certificatePath =>
      $composableBuilder(column: $table.certificatePath, builder: (column) => ColumnFilters(column));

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

  Expression<bool> sftpConnectionsRefs(Expression<bool> Function($$SftpConnectionsTableFilterComposer f) f) {
    final $$SftpConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.keyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> connectionGroupSettingsRefs(
    Expression<bool> Function($$ConnectionGroupSettingsTableFilterComposer f) f,
  ) {
    final $$ConnectionGroupSettingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.keyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableFilterComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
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

  ColumnOrderings<String> get certificate =>
      $composableBuilder(column: $table.certificate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get certificatePath =>
      $composableBuilder(column: $table.certificatePath, builder: (column) => ColumnOrderings(column));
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

  GeneratedColumn<String> get certificate =>
      $composableBuilder(column: $table.certificate, builder: (column) => column);

  GeneratedColumn<String> get certificatePath =>
      $composableBuilder(column: $table.certificatePath, builder: (column) => column);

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

  Expression<T> sftpConnectionsRefs<T extends Object>(
    Expression<T> Function($$SftpConnectionsTableAnnotationComposer a) f,
  ) {
    final $$SftpConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.keyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> connectionGroupSettingsRefs<T extends Object>(
    Expression<T> Function($$ConnectionGroupSettingsTableAnnotationComposer a) f,
  ) {
    final $$ConnectionGroupSettingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.keyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableAnnotationComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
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
          PrefetchHooks Function({bool connectionsRefs, bool sftpConnectionsRefs, bool connectionGroupSettingsRefs})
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
                Value<String?> certificate = const Value.absent(),
                Value<String?> certificatePath = const Value.absent(),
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
                certificate: certificate,
                certificatePath: certificatePath,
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
                Value<String?> certificate = const Value.absent(),
                Value<String?> certificatePath = const Value.absent(),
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
                certificate: certificate,
                certificatePath: certificatePath,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable<$SshKeysTable, SshKeyRow>(table), $$SshKeysTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback:
              ({connectionsRefs = false, sftpConnectionsRefs = false, connectionGroupSettingsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (connectionsRefs) db.connections,
                    if (sftpConnectionsRefs) db.sftpConnections,
                    if (connectionGroupSettingsRefs) db.connectionGroupSettings,
                  ],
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
                      if (sftpConnectionsRefs)
                        await $_getPrefetchedDataByColumns<
                          SshKeyRow,
                          $SshKeysTable,
                          SftpConnectionRow,
                          $SftpConnectionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$SshKeysTableReferences._sftpConnectionsRefsTable(db),
                          managerFromTypedResult: (p0) => $$SshKeysTableReferences(db, table, p0).sftpConnectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'key_id',
                          typedResults: items,
                        ),
                      if (connectionGroupSettingsRefs)
                        await $_getPrefetchedDataByColumns<
                          SshKeyRow,
                          $SshKeysTable,
                          GroupSettingsRow,
                          $ConnectionGroupSettingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$SshKeysTableReferences._connectionGroupSettingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SshKeysTableReferences(db, table, p0).connectionGroupSettingsRefs,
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
      PrefetchHooks Function({bool connectionsRefs, bool sftpConnectionsRefs, bool connectionGroupSettingsRefs})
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

  static MultiTypedResultKey<$ConnectionGroupSettingsTable, List<GroupSettingsRow>> _connectionGroupSettingsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.connectionGroupSettings,
    aliasName: 'terminal_profiles__id__connection_group_settings__terminal_profile_id',
  );

  $$ConnectionGroupSettingsTableProcessedTableManager get connectionGroupSettingsRefs {
    final manager = $$ConnectionGroupSettingsTableTableManager(
      $_db,
      $_db.connectionGroupSettings,
    ).filter((f) => f.terminalProfileId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionGroupSettingsRefsTable($_db));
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

  Expression<bool> connectionGroupSettingsRefs(
    Expression<bool> Function($$ConnectionGroupSettingsTableFilterComposer f) f,
  ) {
    final $$ConnectionGroupSettingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.terminalProfileId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableFilterComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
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

  Expression<T> connectionGroupSettingsRefs<T extends Object>(
    Expression<T> Function($$ConnectionGroupSettingsTableAnnotationComposer a) f,
  ) {
    final $$ConnectionGroupSettingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.terminalProfileId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableAnnotationComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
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
          PrefetchHooks Function({bool connectionsRefs, bool connectionGroupSettingsRefs})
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
          prefetchHooksCallback: ({connectionsRefs = false, connectionGroupSettingsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (connectionsRefs) db.connections,
                if (connectionGroupSettingsRefs) db.connectionGroupSettings,
              ],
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
                  if (connectionGroupSettingsRefs)
                    await $_getPrefetchedDataByColumns<
                      TerminalProfileRow,
                      $TerminalProfilesTable,
                      GroupSettingsRow,
                      $ConnectionGroupSettingsTable
                    >(
                      currentTable: table,
                      referencedTable: $$TerminalProfilesTableReferences._connectionGroupSettingsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$TerminalProfilesTableReferences(db, table, p0).connectionGroupSettingsRefs,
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
      PrefetchHooks Function({bool connectionsRefs, bool connectionGroupSettingsRefs})
    >;
typedef $$NetworkProxiesTableCreateCompanionBuilder = NetworkProxiesCompanion Function({
  required String id,
  required String name,
  required String type,
  required String host,
  required int port,
  Value<String> username,
  Value<String?> credentialId,
  Value<bool> remoteDns,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$NetworkProxiesTableUpdateCompanionBuilder = NetworkProxiesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> type,
  Value<String> host,
  Value<int> port,
  Value<String> username,
  Value<String?> credentialId,
  Value<bool> remoteDns,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

final class $$NetworkProxiesTableReferences
    extends BaseReferences<_$AppDatabase, $NetworkProxiesTable, NetworkProxyRow> {
  $$NetworkProxiesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $CredentialsTable _credentialIdTable(_$AppDatabase db) =>
      db.credentials.createAlias('network_proxies__credential_id__credentials__id');

  $$CredentialsTableProcessedTableManager? get credentialId {
    final $_column = $_itemColumn<String>('credential_id');
    if ($_column == null) return null;
    final manager = $$CredentialsTableTableManager($_db, $_db.credentials).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_credentialIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$ConnectionsTable, List<ConnectionRow>> _connectionsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.connections, aliasName: 'network_proxies__id__connections__proxy_id');

  $$ConnectionsTableProcessedTableManager get connectionsRefs {
    final manager = $$ConnectionsTableTableManager(
      $_db,
      $_db.connections,
    ).filter((f) => f.proxyId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$SftpConnectionsTable, List<SftpConnectionRow>> _sftpConnectionsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.sftpConnections, aliasName: 'network_proxies__id__sftp_connections__proxy_id');

  $$SftpConnectionsTableProcessedTableManager get sftpConnectionsRefs {
    final manager = $$SftpConnectionsTableTableManager(
      $_db,
      $_db.sftpConnections,
    ).filter((f) => f.proxyId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sftpConnectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$ConnectionGroupSettingsTable, List<GroupSettingsRow>> _connectionGroupSettingsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.connectionGroupSettings,
    aliasName: 'network_proxies__id__connection_group_settings__proxy_id',
  );

  $$ConnectionGroupSettingsTableProcessedTableManager get connectionGroupSettingsRefs {
    final manager = $$ConnectionGroupSettingsTableTableManager(
      $_db,
      $_db.connectionGroupSettings,
    ).filter((f) => f.proxyId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionGroupSettingsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$NetworkProxiesTableFilterComposer extends Composer<_$AppDatabase, $NetworkProxiesTable> {
  $$NetworkProxiesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get type => $composableBuilder(column: $table.type, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get host => $composableBuilder(column: $table.host, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get port => $composableBuilder(column: $table.port, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get remoteDns =>
      $composableBuilder(column: $table.remoteDns, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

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

  Expression<bool> connectionsRefs(Expression<bool> Function($$ConnectionsTableFilterComposer f) f) {
    final $$ConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.proxyId,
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

  Expression<bool> sftpConnectionsRefs(Expression<bool> Function($$SftpConnectionsTableFilterComposer f) f) {
    final $$SftpConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.proxyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> connectionGroupSettingsRefs(
    Expression<bool> Function($$ConnectionGroupSettingsTableFilterComposer f) f,
  ) {
    final $$ConnectionGroupSettingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.proxyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableFilterComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$NetworkProxiesTableOrderingComposer extends Composer<_$AppDatabase, $NetworkProxiesTable> {
  $$NetworkProxiesTableOrderingComposer({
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

  ColumnOrderings<String> get host =>
      $composableBuilder(column: $table.host, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get port =>
      $composableBuilder(column: $table.port, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get remoteDns =>
      $composableBuilder(column: $table.remoteDns, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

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
}

class $$NetworkProxiesTableAnnotationComposer extends Composer<_$AppDatabase, $NetworkProxiesTable> {
  $$NetworkProxiesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name => $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get type => $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get host => $composableBuilder(column: $table.host, builder: (column) => column);

  GeneratedColumn<int> get port => $composableBuilder(column: $table.port, builder: (column) => column);

  GeneratedColumn<String> get username => $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumn<bool> get remoteDns => $composableBuilder(column: $table.remoteDns, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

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

  Expression<T> connectionsRefs<T extends Object>(Expression<T> Function($$ConnectionsTableAnnotationComposer a) f) {
    final $$ConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connections,
      getReferencedColumn: (t) => t.proxyId,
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

  Expression<T> sftpConnectionsRefs<T extends Object>(
    Expression<T> Function($$SftpConnectionsTableAnnotationComposer a) f,
  ) {
    final $$SftpConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.proxyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> connectionGroupSettingsRefs<T extends Object>(
    Expression<T> Function($$ConnectionGroupSettingsTableAnnotationComposer a) f,
  ) {
    final $$ConnectionGroupSettingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.proxyId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableAnnotationComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$NetworkProxiesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $NetworkProxiesTable,
          NetworkProxyRow,
          $$NetworkProxiesTableFilterComposer,
          $$NetworkProxiesTableOrderingComposer,
          $$NetworkProxiesTableAnnotationComposer,
          $$NetworkProxiesTableCreateCompanionBuilder,
          $$NetworkProxiesTableUpdateCompanionBuilder,
          (NetworkProxyRow, $$NetworkProxiesTableReferences),
          NetworkProxyRow,
          PrefetchHooks Function({
            bool credentialId,
            bool connectionsRefs,
            bool sftpConnectionsRefs,
            bool connectionGroupSettingsRefs,
          })
        > {
  $$NetworkProxiesTableTableManager(_$AppDatabase db, $NetworkProxiesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$NetworkProxiesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$NetworkProxiesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$NetworkProxiesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> host = const Value.absent(),
                Value<int> port = const Value.absent(),
                Value<String> username = const Value.absent(),
                Value<String?> credentialId = const Value.absent(),
                Value<bool> remoteDns = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NetworkProxiesCompanion(
                id: id,
                name: name,
                type: type,
                host: host,
                port: port,
                username: username,
                credentialId: credentialId,
                remoteDns: remoteDns,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String type,
                required String host,
                required int port,
                Value<String> username = const Value.absent(),
                Value<String?> credentialId = const Value.absent(),
                Value<bool> remoteDns = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => NetworkProxiesCompanion.insert(
                id: id,
                name: name,
                type: type,
                host: host,
                port: port,
                username: username,
                credentialId: credentialId,
                remoteDns: remoteDns,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$NetworkProxiesTable, NetworkProxyRow>(table),
                  $$NetworkProxiesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                credentialId = false,
                connectionsRefs = false,
                sftpConnectionsRefs = false,
                connectionGroupSettingsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (connectionsRefs) db.connections,
                    if (sftpConnectionsRefs) db.sftpConnections,
                    if (connectionGroupSettingsRefs) db.connectionGroupSettings,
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
                        if (credentialId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.credentialId,
                            referencedTable: $$NetworkProxiesTableReferences._credentialIdTable(db),
                            referencedColumn: $$NetworkProxiesTableReferences._credentialIdTable(db).id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (connectionsRefs)
                        await $_getPrefetchedDataByColumns<
                          NetworkProxyRow,
                          $NetworkProxiesTable,
                          ConnectionRow,
                          $ConnectionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$NetworkProxiesTableReferences._connectionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$NetworkProxiesTableReferences(db, table, p0).connectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'proxy_id',
                          typedResults: items,
                        ),
                      if (sftpConnectionsRefs)
                        await $_getPrefetchedDataByColumns<
                          NetworkProxyRow,
                          $NetworkProxiesTable,
                          SftpConnectionRow,
                          $SftpConnectionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$NetworkProxiesTableReferences._sftpConnectionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$NetworkProxiesTableReferences(db, table, p0).sftpConnectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'proxy_id',
                          typedResults: items,
                        ),
                      if (connectionGroupSettingsRefs)
                        await $_getPrefetchedDataByColumns<
                          NetworkProxyRow,
                          $NetworkProxiesTable,
                          GroupSettingsRow,
                          $ConnectionGroupSettingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$NetworkProxiesTableReferences._connectionGroupSettingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$NetworkProxiesTableReferences(db, table, p0).connectionGroupSettingsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'proxy_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$NetworkProxiesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $NetworkProxiesTable,
      NetworkProxyRow,
      $$NetworkProxiesTableFilterComposer,
      $$NetworkProxiesTableOrderingComposer,
      $$NetworkProxiesTableAnnotationComposer,
      $$NetworkProxiesTableCreateCompanionBuilder,
      $$NetworkProxiesTableUpdateCompanionBuilder,
      (NetworkProxyRow, $$NetworkProxiesTableReferences),
      NetworkProxyRow,
      PrefetchHooks Function({
        bool credentialId,
        bool connectionsRefs,
        bool sftpConnectionsRefs,
        bool connectionGroupSettingsRefs,
      })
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
  Value<String> executionPolicy,
  Value<String> metadata,
  Value<bool> favorite,
  Value<int> sortOrder,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> lastConnectedAt,
  Value<int> connectCount,
  Value<String> agentForwarding,
  Value<String?> proxyId,
  Value<String> envVars,
  Value<String?> agentKeyFingerprint,
  Value<String> inheritedFields,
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
  Value<String> executionPolicy,
  Value<String> metadata,
  Value<bool> favorite,
  Value<int> sortOrder,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> lastConnectedAt,
  Value<int> connectCount,
  Value<String> agentForwarding,
  Value<String?> proxyId,
  Value<String> envVars,
  Value<String?> agentKeyFingerprint,
  Value<String> inheritedFields,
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

  static $NetworkProxiesTable _proxyIdTable(_$AppDatabase db) =>
      db.networkProxies.createAlias('connections__proxy_id__network_proxies__id');

  $$NetworkProxiesTableProcessedTableManager? get proxyId {
    final $_column = $_itemColumn<String>('proxy_id');
    if ($_column == null) return null;
    final manager = $$NetworkProxiesTableTableManager(
      $_db,
      $_db.networkProxies,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_proxyIdTable($_db));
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

  static MultiTypedResultKey<$ActivityEventsTable, List<ActivityEventRow>> _activityEventsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.activityEvents, aliasName: 'connections__id__activity_events__connection_id');

  $$ActivityEventsTableProcessedTableManager get activityEventsRefs {
    final manager = $$ActivityEventsTableTableManager(
      $_db,
      $_db.activityEvents,
    ).filter((f) => f.connectionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_activityEventsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$JobsTable, List<JobRow>> _jobsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.jobs, aliasName: 'connections__id__jobs__connection_id');

  $$JobsTableProcessedTableManager get jobsRefs {
    final manager = $$JobsTableTableManager(
      $_db,
      $_db.jobs,
    ).filter((f) => f.connectionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_jobsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$MetricSamplesTable, List<MetricSampleRow>> _metricSamplesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.metricSamples, aliasName: 'connections__id__metric_samples__connection_id');

  $$MetricSamplesTableProcessedTableManager get metricSamplesRefs {
    final manager = $$MetricSamplesTableTableManager(
      $_db,
      $_db.metricSamples,
    ).filter((f) => f.connectionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_metricSamplesRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$EndpointsTable, List<EndpointRow>> _endpointsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.endpoints, aliasName: 'connections__id__endpoints__via_connection_id');

  $$EndpointsTableProcessedTableManager get endpointsRefs {
    final manager = $$EndpointsTableTableManager(
      $_db,
      $_db.endpoints,
    ).filter((f) => f.viaConnectionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_endpointsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$SftpConnectionsTable, List<SftpConnectionRow>> _sftpConnectionsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.sftpConnections, aliasName: 'connections__id__sftp_connections__jump_host_id');

  $$SftpConnectionsTableProcessedTableManager get sftpConnectionsRefs {
    final manager = $$SftpConnectionsTableTableManager(
      $_db,
      $_db.sftpConnections,
    ).filter((f) => f.jumpHostId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sftpConnectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$ConnectionGroupSettingsTable, List<GroupSettingsRow>> _connectionGroupSettingsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.connectionGroupSettings,
    aliasName: 'connections__id__connection_group_settings__jump_host_id',
  );

  $$ConnectionGroupSettingsTableProcessedTableManager get connectionGroupSettingsRefs {
    final manager = $$ConnectionGroupSettingsTableTableManager(
      $_db,
      $_db.connectionGroupSettings,
    ).filter((f) => f.jumpHostId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_connectionGroupSettingsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$CommandHistoryTable, List<CommandHistoryRow>> _commandHistoryRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.commandHistory, aliasName: 'connections__id__command_history__connection_id');

  $$CommandHistoryTableProcessedTableManager get commandHistoryRefs {
    final manager = $$CommandHistoryTableTableManager(
      $_db,
      $_db.commandHistory,
    ).filter((f) => f.connectionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_commandHistoryRefsTable($_db));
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

  ColumnFilters<String> get executionPolicy =>
      $composableBuilder(column: $table.executionPolicy, builder: (column) => ColumnFilters(column));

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

  ColumnFilters<String> get agentForwarding =>
      $composableBuilder(column: $table.agentForwarding, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get envVars =>
      $composableBuilder(column: $table.envVars, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get agentKeyFingerprint =>
      $composableBuilder(column: $table.agentKeyFingerprint, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get inheritedFields =>
      $composableBuilder(column: $table.inheritedFields, builder: (column) => ColumnFilters(column));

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

  $$NetworkProxiesTableFilterComposer get proxyId {
    final $$NetworkProxiesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.proxyId,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableFilterComposer(
            $db: $db,
            $table: $db.networkProxies,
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

  Expression<bool> activityEventsRefs(Expression<bool> Function($$ActivityEventsTableFilterComposer f) f) {
    final $$ActivityEventsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.activityEvents,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ActivityEventsTableFilterComposer(
            $db: $db,
            $table: $db.activityEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> jobsRefs(Expression<bool> Function($$JobsTableFilterComposer f) f) {
    final $$JobsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.jobs,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$JobsTableFilterComposer(
            $db: $db,
            $table: $db.jobs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> metricSamplesRefs(Expression<bool> Function($$MetricSamplesTableFilterComposer f) f) {
    final $$MetricSamplesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.metricSamples,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$MetricSamplesTableFilterComposer(
            $db: $db,
            $table: $db.metricSamples,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> endpointsRefs(Expression<bool> Function($$EndpointsTableFilterComposer f) f) {
    final $$EndpointsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.endpoints,
      getReferencedColumn: (t) => t.viaConnectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$EndpointsTableFilterComposer(
            $db: $db,
            $table: $db.endpoints,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> sftpConnectionsRefs(Expression<bool> Function($$SftpConnectionsTableFilterComposer f) f) {
    final $$SftpConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.jumpHostId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableFilterComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> connectionGroupSettingsRefs(
    Expression<bool> Function($$ConnectionGroupSettingsTableFilterComposer f) f,
  ) {
    final $$ConnectionGroupSettingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.jumpHostId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableFilterComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> commandHistoryRefs(Expression<bool> Function($$CommandHistoryTableFilterComposer f) f) {
    final $$CommandHistoryTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.commandHistory,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$CommandHistoryTableFilterComposer(
            $db: $db,
            $table: $db.commandHistory,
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

  ColumnOrderings<String> get executionPolicy =>
      $composableBuilder(column: $table.executionPolicy, builder: (column) => ColumnOrderings(column));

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

  ColumnOrderings<String> get agentForwarding =>
      $composableBuilder(column: $table.agentForwarding, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get envVars =>
      $composableBuilder(column: $table.envVars, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get agentKeyFingerprint =>
      $composableBuilder(column: $table.agentKeyFingerprint, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get inheritedFields =>
      $composableBuilder(column: $table.inheritedFields, builder: (column) => ColumnOrderings(column));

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

  $$NetworkProxiesTableOrderingComposer get proxyId {
    final $$NetworkProxiesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.proxyId,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableOrderingComposer(
            $db: $db,
            $table: $db.networkProxies,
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

  GeneratedColumn<String> get executionPolicy =>
      $composableBuilder(column: $table.executionPolicy, builder: (column) => column);

  GeneratedColumn<String> get metadata => $composableBuilder(column: $table.metadata, builder: (column) => column);

  GeneratedColumn<bool> get favorite => $composableBuilder(column: $table.favorite, builder: (column) => column);

  GeneratedColumn<int> get sortOrder => $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastConnectedAt =>
      $composableBuilder(column: $table.lastConnectedAt, builder: (column) => column);

  GeneratedColumn<int> get connectCount => $composableBuilder(column: $table.connectCount, builder: (column) => column);

  GeneratedColumn<String> get agentForwarding =>
      $composableBuilder(column: $table.agentForwarding, builder: (column) => column);

  GeneratedColumn<String> get envVars => $composableBuilder(column: $table.envVars, builder: (column) => column);

  GeneratedColumn<String> get agentKeyFingerprint =>
      $composableBuilder(column: $table.agentKeyFingerprint, builder: (column) => column);

  GeneratedColumn<String> get inheritedFields =>
      $composableBuilder(column: $table.inheritedFields, builder: (column) => column);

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

  $$NetworkProxiesTableAnnotationComposer get proxyId {
    final $$NetworkProxiesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.proxyId,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableAnnotationComposer(
            $db: $db,
            $table: $db.networkProxies,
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

  Expression<T> activityEventsRefs<T extends Object>(
    Expression<T> Function($$ActivityEventsTableAnnotationComposer a) f,
  ) {
    final $$ActivityEventsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.activityEvents,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ActivityEventsTableAnnotationComposer(
            $db: $db,
            $table: $db.activityEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> jobsRefs<T extends Object>(Expression<T> Function($$JobsTableAnnotationComposer a) f) {
    final $$JobsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.jobs,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$JobsTableAnnotationComposer(
            $db: $db,
            $table: $db.jobs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> metricSamplesRefs<T extends Object>(
    Expression<T> Function($$MetricSamplesTableAnnotationComposer a) f,
  ) {
    final $$MetricSamplesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.metricSamples,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$MetricSamplesTableAnnotationComposer(
            $db: $db,
            $table: $db.metricSamples,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> endpointsRefs<T extends Object>(Expression<T> Function($$EndpointsTableAnnotationComposer a) f) {
    final $$EndpointsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.endpoints,
      getReferencedColumn: (t) => t.viaConnectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$EndpointsTableAnnotationComposer(
            $db: $db,
            $table: $db.endpoints,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> sftpConnectionsRefs<T extends Object>(
    Expression<T> Function($$SftpConnectionsTableAnnotationComposer a) f,
  ) {
    final $$SftpConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sftpConnections,
      getReferencedColumn: (t) => t.jumpHostId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SftpConnectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.sftpConnections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> connectionGroupSettingsRefs<T extends Object>(
    Expression<T> Function($$ConnectionGroupSettingsTableAnnotationComposer a) f,
  ) {
    final $$ConnectionGroupSettingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.connectionGroupSettings,
      getReferencedColumn: (t) => t.jumpHostId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ConnectionGroupSettingsTableAnnotationComposer(
            $db: $db,
            $table: $db.connectionGroupSettings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> commandHistoryRefs<T extends Object>(
    Expression<T> Function($$CommandHistoryTableAnnotationComposer a) f,
  ) {
    final $$CommandHistoryTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.commandHistory,
      getReferencedColumn: (t) => t.connectionId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$CommandHistoryTableAnnotationComposer(
            $db: $db,
            $table: $db.commandHistory,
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
            bool proxyId,
            bool sessionHistoryRefs,
            bool portForwardsRefs,
            bool activityEventsRefs,
            bool jobsRefs,
            bool metricSamplesRefs,
            bool endpointsRefs,
            bool sftpConnectionsRefs,
            bool connectionGroupSettingsRefs,
            bool commandHistoryRefs,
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
                Value<String> executionPolicy = const Value.absent(),
                Value<String> metadata = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> lastConnectedAt = const Value.absent(),
                Value<int> connectCount = const Value.absent(),
                Value<String> agentForwarding = const Value.absent(),
                Value<String?> proxyId = const Value.absent(),
                Value<String> envVars = const Value.absent(),
                Value<String?> agentKeyFingerprint = const Value.absent(),
                Value<String> inheritedFields = const Value.absent(),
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
                executionPolicy: executionPolicy,
                metadata: metadata,
                favorite: favorite,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastConnectedAt: lastConnectedAt,
                connectCount: connectCount,
                agentForwarding: agentForwarding,
                proxyId: proxyId,
                envVars: envVars,
                agentKeyFingerprint: agentKeyFingerprint,
                inheritedFields: inheritedFields,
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
                Value<String> executionPolicy = const Value.absent(),
                Value<String> metadata = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> lastConnectedAt = const Value.absent(),
                Value<int> connectCount = const Value.absent(),
                Value<String> agentForwarding = const Value.absent(),
                Value<String?> proxyId = const Value.absent(),
                Value<String> envVars = const Value.absent(),
                Value<String?> agentKeyFingerprint = const Value.absent(),
                Value<String> inheritedFields = const Value.absent(),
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
                executionPolicy: executionPolicy,
                metadata: metadata,
                favorite: favorite,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastConnectedAt: lastConnectedAt,
                connectCount: connectCount,
                agentForwarding: agentForwarding,
                proxyId: proxyId,
                envVars: envVars,
                agentKeyFingerprint: agentKeyFingerprint,
                inheritedFields: inheritedFields,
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
                proxyId = false,
                sessionHistoryRefs = false,
                portForwardsRefs = false,
                activityEventsRefs = false,
                jobsRefs = false,
                metricSamplesRefs = false,
                endpointsRefs = false,
                sftpConnectionsRefs = false,
                connectionGroupSettingsRefs = false,
                commandHistoryRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sessionHistoryRefs) db.sessionHistory,
                    if (portForwardsRefs) db.portForwards,
                    if (activityEventsRefs) db.activityEvents,
                    if (jobsRefs) db.jobs,
                    if (metricSamplesRefs) db.metricSamples,
                    if (endpointsRefs) db.endpoints,
                    if (sftpConnectionsRefs) db.sftpConnections,
                    if (connectionGroupSettingsRefs) db.connectionGroupSettings,
                    if (commandHistoryRefs) db.commandHistory,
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
                        if (proxyId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.proxyId,
                            referencedTable: $$ConnectionsTableReferences._proxyIdTable(db),
                            referencedColumn: $$ConnectionsTableReferences._proxyIdTable(db).id,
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
                      if (activityEventsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionRow,
                          $ConnectionsTable,
                          ActivityEventRow,
                          $ActivityEventsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionsTableReferences._activityEventsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConnectionsTableReferences(db, table, p0).activityEventsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'connection_id',
                          typedResults: items,
                        ),
                      if (jobsRefs)
                        await $_getPrefetchedDataByColumns<ConnectionRow, $ConnectionsTable, JobRow, $JobsTable>(
                          currentTable: table,
                          referencedTable: $$ConnectionsTableReferences._jobsRefsTable(db),
                          managerFromTypedResult: (p0) => $$ConnectionsTableReferences(db, table, p0).jobsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'connection_id',
                          typedResults: items,
                        ),
                      if (metricSamplesRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionRow,
                          $ConnectionsTable,
                          MetricSampleRow,
                          $MetricSamplesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionsTableReferences._metricSamplesRefsTable(db),
                          managerFromTypedResult: (p0) => $$ConnectionsTableReferences(db, table, p0).metricSamplesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'connection_id',
                          typedResults: items,
                        ),
                      if (endpointsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionRow,
                          $ConnectionsTable,
                          EndpointRow,
                          $EndpointsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionsTableReferences._endpointsRefsTable(db),
                          managerFromTypedResult: (p0) => $$ConnectionsTableReferences(db, table, p0).endpointsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'via_connection_id',
                          typedResults: items,
                        ),
                      if (sftpConnectionsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionRow,
                          $ConnectionsTable,
                          SftpConnectionRow,
                          $SftpConnectionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionsTableReferences._sftpConnectionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConnectionsTableReferences(db, table, p0).sftpConnectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'jump_host_id',
                          typedResults: items,
                        ),
                      if (connectionGroupSettingsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionRow,
                          $ConnectionsTable,
                          GroupSettingsRow,
                          $ConnectionGroupSettingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionsTableReferences._connectionGroupSettingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConnectionsTableReferences(db, table, p0).connectionGroupSettingsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'jump_host_id',
                          typedResults: items,
                        ),
                      if (commandHistoryRefs)
                        await $_getPrefetchedDataByColumns<
                          ConnectionRow,
                          $ConnectionsTable,
                          CommandHistoryRow,
                          $CommandHistoryTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConnectionsTableReferences._commandHistoryRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConnectionsTableReferences(db, table, p0).commandHistoryRefs,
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
        bool proxyId,
        bool sessionHistoryRefs,
        bool portForwardsRefs,
        bool activityEventsRefs,
        bool jobsRefs,
        bool metricSamplesRefs,
        bool endpointsRefs,
        bool sftpConnectionsRefs,
        bool connectionGroupSettingsRefs,
        bool commandHistoryRefs,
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
typedef $$ActivityEventsTableCreateCompanionBuilder = ActivityEventsCompanion Function({
  Value<int> id,
  required DateTime at,
  required String category,
  required String action,
  required String outcome,
  Value<String?> connectionId,
  Value<String> target,
  required String summary,
  Value<String> details,
  Value<int?> durationMs,
  Value<String?> jobId,
});
typedef $$ActivityEventsTableUpdateCompanionBuilder = ActivityEventsCompanion Function({
  Value<int> id,
  Value<DateTime> at,
  Value<String> category,
  Value<String> action,
  Value<String> outcome,
  Value<String?> connectionId,
  Value<String> target,
  Value<String> summary,
  Value<String> details,
  Value<int?> durationMs,
  Value<String?> jobId,
});

final class $$ActivityEventsTableReferences
    extends BaseReferences<_$AppDatabase, $ActivityEventsTable, ActivityEventRow> {
  $$ActivityEventsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionsTable _connectionIdTable(_$AppDatabase db) =>
      db.connections.createAlias('activity_events__connection_id__connections__id');

  $$ConnectionsTableProcessedTableManager? get connectionId {
    final $_column = $_itemColumn<String>('connection_id');
    if ($_column == null) return null;
    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_connectionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$ActivityEventsTableFilterComposer extends Composer<_$AppDatabase, $ActivityEventsTable> {
  $$ActivityEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get at => $composableBuilder(column: $table.at, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get action =>
      $composableBuilder(column: $table.action, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get outcome =>
      $composableBuilder(column: $table.outcome, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get target =>
      $composableBuilder(column: $table.target, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get details =>
      $composableBuilder(column: $table.details, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get durationMs =>
      $composableBuilder(column: $table.durationMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get jobId =>
      $composableBuilder(column: $table.jobId, builder: (column) => ColumnFilters(column));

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

class $$ActivityEventsTableOrderingComposer extends Composer<_$AppDatabase, $ActivityEventsTable> {
  $$ActivityEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get at =>
      $composableBuilder(column: $table.at, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get action =>
      $composableBuilder(column: $table.action, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get outcome =>
      $composableBuilder(column: $table.outcome, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get target =>
      $composableBuilder(column: $table.target, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get details =>
      $composableBuilder(column: $table.details, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get durationMs =>
      $composableBuilder(column: $table.durationMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get jobId =>
      $composableBuilder(column: $table.jobId, builder: (column) => ColumnOrderings(column));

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

class $$ActivityEventsTableAnnotationComposer extends Composer<_$AppDatabase, $ActivityEventsTable> {
  $$ActivityEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get at => $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<String> get category => $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get action => $composableBuilder(column: $table.action, builder: (column) => column);

  GeneratedColumn<String> get outcome => $composableBuilder(column: $table.outcome, builder: (column) => column);

  GeneratedColumn<String> get target => $composableBuilder(column: $table.target, builder: (column) => column);

  GeneratedColumn<String> get summary => $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<String> get details => $composableBuilder(column: $table.details, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(column: $table.durationMs, builder: (column) => column);

  GeneratedColumn<String> get jobId => $composableBuilder(column: $table.jobId, builder: (column) => column);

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

class $$ActivityEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ActivityEventsTable,
          ActivityEventRow,
          $$ActivityEventsTableFilterComposer,
          $$ActivityEventsTableOrderingComposer,
          $$ActivityEventsTableAnnotationComposer,
          $$ActivityEventsTableCreateCompanionBuilder,
          $$ActivityEventsTableUpdateCompanionBuilder,
          (ActivityEventRow, $$ActivityEventsTableReferences),
          ActivityEventRow,
          PrefetchHooks Function({bool connectionId})
        > {
  $$ActivityEventsTableTableManager(_$AppDatabase db, $ActivityEventsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$ActivityEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$ActivityEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$ActivityEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<DateTime> at = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String> action = const Value.absent(),
                Value<String> outcome = const Value.absent(),
                Value<String?> connectionId = const Value.absent(),
                Value<String> target = const Value.absent(),
                Value<String> summary = const Value.absent(),
                Value<String> details = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<String?> jobId = const Value.absent(),
              }) => ActivityEventsCompanion(
                id: id,
                at: at,
                category: category,
                action: action,
                outcome: outcome,
                connectionId: connectionId,
                target: target,
                summary: summary,
                details: details,
                durationMs: durationMs,
                jobId: jobId,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required DateTime at,
                required String category,
                required String action,
                required String outcome,
                Value<String?> connectionId = const Value.absent(),
                Value<String> target = const Value.absent(),
                required String summary,
                Value<String> details = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<String?> jobId = const Value.absent(),
              }) => ActivityEventsCompanion.insert(
                id: id,
                at: at,
                category: category,
                action: action,
                outcome: outcome,
                connectionId: connectionId,
                target: target,
                summary: summary,
                details: details,
                durationMs: durationMs,
                jobId: jobId,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ActivityEventsTable, ActivityEventRow>(table),
                  $$ActivityEventsTableReferences(db, table, e),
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
                        referencedTable: $$ActivityEventsTableReferences._connectionIdTable(db),
                        referencedColumn: $$ActivityEventsTableReferences._connectionIdTable(db).id,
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

typedef $$ActivityEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ActivityEventsTable,
      ActivityEventRow,
      $$ActivityEventsTableFilterComposer,
      $$ActivityEventsTableOrderingComposer,
      $$ActivityEventsTableAnnotationComposer,
      $$ActivityEventsTableCreateCompanionBuilder,
      $$ActivityEventsTableUpdateCompanionBuilder,
      (ActivityEventRow, $$ActivityEventsTableReferences),
      ActivityEventRow,
      PrefetchHooks Function({bool connectionId})
    >;
typedef $$JobsTableCreateCompanionBuilder = JobsCompanion Function({
  required String id,
  required String kind,
  required String title,
  required String state,
  required String executionMode,
  Value<String?> connectionId,
  Value<String> params,
  Value<String?> result,
  Value<double?> progress,
  Value<String> progressLabel,
  Value<int> attempts,
  Value<int> maxAttempts,
  Value<int?> timeoutSeconds,
  Value<bool> idempotent,
  Value<String?> errorMessage,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> startedAt,
  Value<DateTime?> finishedAt,
  Value<int> rowid,
});
typedef $$JobsTableUpdateCompanionBuilder = JobsCompanion Function({
  Value<String> id,
  Value<String> kind,
  Value<String> title,
  Value<String> state,
  Value<String> executionMode,
  Value<String?> connectionId,
  Value<String> params,
  Value<String?> result,
  Value<double?> progress,
  Value<String> progressLabel,
  Value<int> attempts,
  Value<int> maxAttempts,
  Value<int?> timeoutSeconds,
  Value<bool> idempotent,
  Value<String?> errorMessage,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> startedAt,
  Value<DateTime?> finishedAt,
  Value<int> rowid,
});

final class $$JobsTableReferences extends BaseReferences<_$AppDatabase, $JobsTable, JobRow> {
  $$JobsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionsTable _connectionIdTable(_$AppDatabase db) =>
      db.connections.createAlias('jobs__connection_id__connections__id');

  $$ConnectionsTableProcessedTableManager? get connectionId {
    final $_column = $_itemColumn<String>('connection_id');
    if ($_column == null) return null;
    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_connectionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$JobLogsTable, List<JobLogRow>> _jobLogsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.jobLogs, aliasName: 'jobs__id__job_logs__job_id');

  $$JobLogsTableProcessedTableManager get jobLogsRefs {
    final manager = $$JobLogsTableTableManager(
      $_db,
      $_db.jobLogs,
    ).filter((f) => f.jobId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_jobLogsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$JobsTableFilterComposer extends Composer<_$AppDatabase, $JobsTable> {
  $$JobsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get kind => $composableBuilder(column: $table.kind, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get executionMode =>
      $composableBuilder(column: $table.executionMode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get params =>
      $composableBuilder(column: $table.params, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get result =>
      $composableBuilder(column: $table.result, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get progressLabel =>
      $composableBuilder(column: $table.progressLabel, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get maxAttempts =>
      $composableBuilder(column: $table.maxAttempts, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get timeoutSeconds =>
      $composableBuilder(column: $table.timeoutSeconds, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get idempotent =>
      $composableBuilder(column: $table.idempotent, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get errorMessage =>
      $composableBuilder(column: $table.errorMessage, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get finishedAt =>
      $composableBuilder(column: $table.finishedAt, builder: (column) => ColumnFilters(column));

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

  Expression<bool> jobLogsRefs(Expression<bool> Function($$JobLogsTableFilterComposer f) f) {
    final $$JobLogsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.jobLogs,
      getReferencedColumn: (t) => t.jobId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$JobLogsTableFilterComposer(
            $db: $db,
            $table: $db.jobLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$JobsTableOrderingComposer extends Composer<_$AppDatabase, $JobsTable> {
  $$JobsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get executionMode =>
      $composableBuilder(column: $table.executionMode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get params =>
      $composableBuilder(column: $table.params, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get result =>
      $composableBuilder(column: $table.result, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get progressLabel =>
      $composableBuilder(column: $table.progressLabel, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get maxAttempts =>
      $composableBuilder(column: $table.maxAttempts, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get timeoutSeconds =>
      $composableBuilder(column: $table.timeoutSeconds, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get idempotent =>
      $composableBuilder(column: $table.idempotent, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get errorMessage =>
      $composableBuilder(column: $table.errorMessage, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get finishedAt =>
      $composableBuilder(column: $table.finishedAt, builder: (column) => ColumnOrderings(column));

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

class $$JobsTableAnnotationComposer extends Composer<_$AppDatabase, $JobsTable> {
  $$JobsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind => $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get state => $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<String> get executionMode =>
      $composableBuilder(column: $table.executionMode, builder: (column) => column);

  GeneratedColumn<String> get params => $composableBuilder(column: $table.params, builder: (column) => column);

  GeneratedColumn<String> get result => $composableBuilder(column: $table.result, builder: (column) => column);

  GeneratedColumn<double> get progress => $composableBuilder(column: $table.progress, builder: (column) => column);

  GeneratedColumn<String> get progressLabel =>
      $composableBuilder(column: $table.progressLabel, builder: (column) => column);

  GeneratedColumn<int> get attempts => $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<int> get maxAttempts => $composableBuilder(column: $table.maxAttempts, builder: (column) => column);

  GeneratedColumn<int> get timeoutSeconds =>
      $composableBuilder(column: $table.timeoutSeconds, builder: (column) => column);

  GeneratedColumn<bool> get idempotent => $composableBuilder(column: $table.idempotent, builder: (column) => column);

  GeneratedColumn<String> get errorMessage =>
      $composableBuilder(column: $table.errorMessage, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get startedAt => $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get finishedAt =>
      $composableBuilder(column: $table.finishedAt, builder: (column) => column);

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

  Expression<T> jobLogsRefs<T extends Object>(Expression<T> Function($$JobLogsTableAnnotationComposer a) f) {
    final $$JobLogsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.jobLogs,
      getReferencedColumn: (t) => t.jobId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$JobLogsTableAnnotationComposer(
            $db: $db,
            $table: $db.jobLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$JobsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $JobsTable,
          JobRow,
          $$JobsTableFilterComposer,
          $$JobsTableOrderingComposer,
          $$JobsTableAnnotationComposer,
          $$JobsTableCreateCompanionBuilder,
          $$JobsTableUpdateCompanionBuilder,
          (JobRow, $$JobsTableReferences),
          JobRow,
          PrefetchHooks Function({bool connectionId, bool jobLogsRefs})
        > {
  $$JobsTableTableManager(_$AppDatabase db, $JobsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$JobsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$JobsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$JobsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<String> executionMode = const Value.absent(),
                Value<String?> connectionId = const Value.absent(),
                Value<String> params = const Value.absent(),
                Value<String?> result = const Value.absent(),
                Value<double?> progress = const Value.absent(),
                Value<String> progressLabel = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<int> maxAttempts = const Value.absent(),
                Value<int?> timeoutSeconds = const Value.absent(),
                Value<bool> idempotent = const Value.absent(),
                Value<String?> errorMessage = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> startedAt = const Value.absent(),
                Value<DateTime?> finishedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => JobsCompanion(
                id: id,
                kind: kind,
                title: title,
                state: state,
                executionMode: executionMode,
                connectionId: connectionId,
                params: params,
                result: result,
                progress: progress,
                progressLabel: progressLabel,
                attempts: attempts,
                maxAttempts: maxAttempts,
                timeoutSeconds: timeoutSeconds,
                idempotent: idempotent,
                errorMessage: errorMessage,
                createdAt: createdAt,
                updatedAt: updatedAt,
                startedAt: startedAt,
                finishedAt: finishedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String kind,
                required String title,
                required String state,
                required String executionMode,
                Value<String?> connectionId = const Value.absent(),
                Value<String> params = const Value.absent(),
                Value<String?> result = const Value.absent(),
                Value<double?> progress = const Value.absent(),
                Value<String> progressLabel = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<int> maxAttempts = const Value.absent(),
                Value<int?> timeoutSeconds = const Value.absent(),
                Value<bool> idempotent = const Value.absent(),
                Value<String?> errorMessage = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> startedAt = const Value.absent(),
                Value<DateTime?> finishedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => JobsCompanion.insert(
                id: id,
                kind: kind,
                title: title,
                state: state,
                executionMode: executionMode,
                connectionId: connectionId,
                params: params,
                result: result,
                progress: progress,
                progressLabel: progressLabel,
                attempts: attempts,
                maxAttempts: maxAttempts,
                timeoutSeconds: timeoutSeconds,
                idempotent: idempotent,
                errorMessage: errorMessage,
                createdAt: createdAt,
                updatedAt: updatedAt,
                startedAt: startedAt,
                finishedAt: finishedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) =>
              p0.map((e) => (e.readTable<$JobsTable, JobRow>(table), $$JobsTableReferences(db, table, e))).toList(),
          prefetchHooksCallback: ({connectionId = false, jobLogsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (jobLogsRefs) db.jobLogs],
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
                        referencedTable: $$JobsTableReferences._connectionIdTable(db),
                        referencedColumn: $$JobsTableReferences._connectionIdTable(db).id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (jobLogsRefs)
                    await $_getPrefetchedDataByColumns<JobRow, $JobsTable, JobLogRow, $JobLogsTable>(
                      currentTable: table,
                      referencedTable: $$JobsTableReferences._jobLogsRefsTable(db),
                      managerFromTypedResult: (p0) => $$JobsTableReferences(db, table, p0).jobLogsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'job_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$JobsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $JobsTable,
      JobRow,
      $$JobsTableFilterComposer,
      $$JobsTableOrderingComposer,
      $$JobsTableAnnotationComposer,
      $$JobsTableCreateCompanionBuilder,
      $$JobsTableUpdateCompanionBuilder,
      (JobRow, $$JobsTableReferences),
      JobRow,
      PrefetchHooks Function({bool connectionId, bool jobLogsRefs})
    >;
typedef $$JobLogsTableCreateCompanionBuilder = JobLogsCompanion Function({
  Value<int> id,
  required String jobId,
  required DateTime at,
  required String level,
  required String message,
});
typedef $$JobLogsTableUpdateCompanionBuilder = JobLogsCompanion Function({
  Value<int> id,
  Value<String> jobId,
  Value<DateTime> at,
  Value<String> level,
  Value<String> message,
});

final class $$JobLogsTableReferences extends BaseReferences<_$AppDatabase, $JobLogsTable, JobLogRow> {
  $$JobLogsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $JobsTable _jobIdTable(_$AppDatabase db) => db.jobs.createAlias('job_logs__job_id__jobs__id');

  $$JobsTableProcessedTableManager get jobId {
    final $_column = $_itemColumn<String>('job_id')!;

    final manager = $$JobsTableTableManager($_db, $_db.jobs).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_jobIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$JobLogsTableFilterComposer extends Composer<_$AppDatabase, $JobLogsTable> {
  $$JobLogsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get at => $composableBuilder(column: $table.at, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get level =>
      $composableBuilder(column: $table.level, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get message =>
      $composableBuilder(column: $table.message, builder: (column) => ColumnFilters(column));

  $$JobsTableFilterComposer get jobId {
    final $$JobsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.jobId,
      referencedTable: $db.jobs,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$JobsTableFilterComposer(
            $db: $db,
            $table: $db.jobs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$JobLogsTableOrderingComposer extends Composer<_$AppDatabase, $JobLogsTable> {
  $$JobLogsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get at =>
      $composableBuilder(column: $table.at, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get level =>
      $composableBuilder(column: $table.level, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get message =>
      $composableBuilder(column: $table.message, builder: (column) => ColumnOrderings(column));

  $$JobsTableOrderingComposer get jobId {
    final $$JobsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.jobId,
      referencedTable: $db.jobs,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$JobsTableOrderingComposer(
            $db: $db,
            $table: $db.jobs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$JobLogsTableAnnotationComposer extends Composer<_$AppDatabase, $JobLogsTable> {
  $$JobLogsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get at => $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<String> get level => $composableBuilder(column: $table.level, builder: (column) => column);

  GeneratedColumn<String> get message => $composableBuilder(column: $table.message, builder: (column) => column);

  $$JobsTableAnnotationComposer get jobId {
    final $$JobsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.jobId,
      referencedTable: $db.jobs,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$JobsTableAnnotationComposer(
            $db: $db,
            $table: $db.jobs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$JobLogsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $JobLogsTable,
          JobLogRow,
          $$JobLogsTableFilterComposer,
          $$JobLogsTableOrderingComposer,
          $$JobLogsTableAnnotationComposer,
          $$JobLogsTableCreateCompanionBuilder,
          $$JobLogsTableUpdateCompanionBuilder,
          (JobLogRow, $$JobLogsTableReferences),
          JobLogRow,
          PrefetchHooks Function({bool jobId})
        > {
  $$JobLogsTableTableManager(_$AppDatabase db, $JobLogsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$JobLogsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$JobLogsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$JobLogsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> jobId = const Value.absent(),
            Value<DateTime> at = const Value.absent(),
            Value<String> level = const Value.absent(),
            Value<String> message = const Value.absent(),
          }) => JobLogsCompanion(id: id, jobId: jobId, at: at, level: level, message: message),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String jobId,
            required DateTime at,
            required String level,
            required String message,
          }) => JobLogsCompanion.insert(id: id, jobId: jobId, at: at, level: level, message: message),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable<$JobLogsTable, JobLogRow>(table), $$JobLogsTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: ({jobId = false}) {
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
                    if (jobId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.jobId,
                        referencedTable: $$JobLogsTableReferences._jobIdTable(db),
                        referencedColumn: $$JobLogsTableReferences._jobIdTable(db).id,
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

typedef $$JobLogsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $JobLogsTable,
      JobLogRow,
      $$JobLogsTableFilterComposer,
      $$JobLogsTableOrderingComposer,
      $$JobLogsTableAnnotationComposer,
      $$JobLogsTableCreateCompanionBuilder,
      $$JobLogsTableUpdateCompanionBuilder,
      (JobLogRow, $$JobLogsTableReferences),
      JobLogRow,
      PrefetchHooks Function({bool jobId})
    >;
typedef $$MetricSamplesTableCreateCompanionBuilder = MetricSamplesCompanion Function({
  Value<int> id,
  required String connectionId,
  required DateTime at,
  Value<double?> cpuPercent,
  Value<int?> memoryUsed,
  Value<int?> memoryTotal,
  Value<int?> swapUsed,
  Value<int?> swapTotal,
  Value<double?> load1,
  Value<double?> load5,
  Value<double?> load15,
  Value<double?> networkRx,
  Value<double?> networkTx,
  Value<String> extra,
});
typedef $$MetricSamplesTableUpdateCompanionBuilder = MetricSamplesCompanion Function({
  Value<int> id,
  Value<String> connectionId,
  Value<DateTime> at,
  Value<double?> cpuPercent,
  Value<int?> memoryUsed,
  Value<int?> memoryTotal,
  Value<int?> swapUsed,
  Value<int?> swapTotal,
  Value<double?> load1,
  Value<double?> load5,
  Value<double?> load15,
  Value<double?> networkRx,
  Value<double?> networkTx,
  Value<String> extra,
});

final class $$MetricSamplesTableReferences extends BaseReferences<_$AppDatabase, $MetricSamplesTable, MetricSampleRow> {
  $$MetricSamplesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionsTable _connectionIdTable(_$AppDatabase db) =>
      db.connections.createAlias('metric_samples__connection_id__connections__id');

  $$ConnectionsTableProcessedTableManager get connectionId {
    final $_column = $_itemColumn<String>('connection_id')!;

    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_connectionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$MetricSamplesTableFilterComposer extends Composer<_$AppDatabase, $MetricSamplesTable> {
  $$MetricSamplesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get at => $composableBuilder(column: $table.at, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get cpuPercent =>
      $composableBuilder(column: $table.cpuPercent, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get memoryUsed =>
      $composableBuilder(column: $table.memoryUsed, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get memoryTotal =>
      $composableBuilder(column: $table.memoryTotal, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get swapUsed =>
      $composableBuilder(column: $table.swapUsed, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get swapTotal =>
      $composableBuilder(column: $table.swapTotal, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get load1 =>
      $composableBuilder(column: $table.load1, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get load5 =>
      $composableBuilder(column: $table.load5, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get load15 =>
      $composableBuilder(column: $table.load15, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get networkRx =>
      $composableBuilder(column: $table.networkRx, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get networkTx =>
      $composableBuilder(column: $table.networkTx, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get extra =>
      $composableBuilder(column: $table.extra, builder: (column) => ColumnFilters(column));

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

class $$MetricSamplesTableOrderingComposer extends Composer<_$AppDatabase, $MetricSamplesTable> {
  $$MetricSamplesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get at =>
      $composableBuilder(column: $table.at, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get cpuPercent =>
      $composableBuilder(column: $table.cpuPercent, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get memoryUsed =>
      $composableBuilder(column: $table.memoryUsed, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get memoryTotal =>
      $composableBuilder(column: $table.memoryTotal, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get swapUsed =>
      $composableBuilder(column: $table.swapUsed, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get swapTotal =>
      $composableBuilder(column: $table.swapTotal, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get load1 =>
      $composableBuilder(column: $table.load1, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get load5 =>
      $composableBuilder(column: $table.load5, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get load15 =>
      $composableBuilder(column: $table.load15, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get networkRx =>
      $composableBuilder(column: $table.networkRx, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get networkTx =>
      $composableBuilder(column: $table.networkTx, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get extra =>
      $composableBuilder(column: $table.extra, builder: (column) => ColumnOrderings(column));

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

class $$MetricSamplesTableAnnotationComposer extends Composer<_$AppDatabase, $MetricSamplesTable> {
  $$MetricSamplesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get at => $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<double> get cpuPercent => $composableBuilder(column: $table.cpuPercent, builder: (column) => column);

  GeneratedColumn<int> get memoryUsed => $composableBuilder(column: $table.memoryUsed, builder: (column) => column);

  GeneratedColumn<int> get memoryTotal => $composableBuilder(column: $table.memoryTotal, builder: (column) => column);

  GeneratedColumn<int> get swapUsed => $composableBuilder(column: $table.swapUsed, builder: (column) => column);

  GeneratedColumn<int> get swapTotal => $composableBuilder(column: $table.swapTotal, builder: (column) => column);

  GeneratedColumn<double> get load1 => $composableBuilder(column: $table.load1, builder: (column) => column);

  GeneratedColumn<double> get load5 => $composableBuilder(column: $table.load5, builder: (column) => column);

  GeneratedColumn<double> get load15 => $composableBuilder(column: $table.load15, builder: (column) => column);

  GeneratedColumn<double> get networkRx => $composableBuilder(column: $table.networkRx, builder: (column) => column);

  GeneratedColumn<double> get networkTx => $composableBuilder(column: $table.networkTx, builder: (column) => column);

  GeneratedColumn<String> get extra => $composableBuilder(column: $table.extra, builder: (column) => column);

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

class $$MetricSamplesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MetricSamplesTable,
          MetricSampleRow,
          $$MetricSamplesTableFilterComposer,
          $$MetricSamplesTableOrderingComposer,
          $$MetricSamplesTableAnnotationComposer,
          $$MetricSamplesTableCreateCompanionBuilder,
          $$MetricSamplesTableUpdateCompanionBuilder,
          (MetricSampleRow, $$MetricSamplesTableReferences),
          MetricSampleRow,
          PrefetchHooks Function({bool connectionId})
        > {
  $$MetricSamplesTableTableManager(_$AppDatabase db, $MetricSamplesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$MetricSamplesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$MetricSamplesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$MetricSamplesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> connectionId = const Value.absent(),
                Value<DateTime> at = const Value.absent(),
                Value<double?> cpuPercent = const Value.absent(),
                Value<int?> memoryUsed = const Value.absent(),
                Value<int?> memoryTotal = const Value.absent(),
                Value<int?> swapUsed = const Value.absent(),
                Value<int?> swapTotal = const Value.absent(),
                Value<double?> load1 = const Value.absent(),
                Value<double?> load5 = const Value.absent(),
                Value<double?> load15 = const Value.absent(),
                Value<double?> networkRx = const Value.absent(),
                Value<double?> networkTx = const Value.absent(),
                Value<String> extra = const Value.absent(),
              }) => MetricSamplesCompanion(
                id: id,
                connectionId: connectionId,
                at: at,
                cpuPercent: cpuPercent,
                memoryUsed: memoryUsed,
                memoryTotal: memoryTotal,
                swapUsed: swapUsed,
                swapTotal: swapTotal,
                load1: load1,
                load5: load5,
                load15: load15,
                networkRx: networkRx,
                networkTx: networkTx,
                extra: extra,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String connectionId,
                required DateTime at,
                Value<double?> cpuPercent = const Value.absent(),
                Value<int?> memoryUsed = const Value.absent(),
                Value<int?> memoryTotal = const Value.absent(),
                Value<int?> swapUsed = const Value.absent(),
                Value<int?> swapTotal = const Value.absent(),
                Value<double?> load1 = const Value.absent(),
                Value<double?> load5 = const Value.absent(),
                Value<double?> load15 = const Value.absent(),
                Value<double?> networkRx = const Value.absent(),
                Value<double?> networkTx = const Value.absent(),
                Value<String> extra = const Value.absent(),
              }) => MetricSamplesCompanion.insert(
                id: id,
                connectionId: connectionId,
                at: at,
                cpuPercent: cpuPercent,
                memoryUsed: memoryUsed,
                memoryTotal: memoryTotal,
                swapUsed: swapUsed,
                swapTotal: swapTotal,
                load1: load1,
                load5: load5,
                load15: load15,
                networkRx: networkRx,
                networkTx: networkTx,
                extra: extra,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MetricSamplesTable, MetricSampleRow>(table),
                  $$MetricSamplesTableReferences(db, table, e),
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
                        referencedTable: $$MetricSamplesTableReferences._connectionIdTable(db),
                        referencedColumn: $$MetricSamplesTableReferences._connectionIdTable(db).id,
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

typedef $$MetricSamplesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MetricSamplesTable,
      MetricSampleRow,
      $$MetricSamplesTableFilterComposer,
      $$MetricSamplesTableOrderingComposer,
      $$MetricSamplesTableAnnotationComposer,
      $$MetricSamplesTableCreateCompanionBuilder,
      $$MetricSamplesTableUpdateCompanionBuilder,
      (MetricSampleRow, $$MetricSamplesTableReferences),
      MetricSampleRow,
      PrefetchHooks Function({bool connectionId})
    >;
typedef $$EndpointsTableCreateCompanionBuilder = EndpointsCompanion Function({
  required String id,
  required String name,
  required String protocol,
  Value<String> host,
  Value<int?> port,
  Value<String> username,
  Value<String?> credentialId,
  Value<String?> viaConnectionId,
  Value<String?> groupId,
  Value<String> tags,
  Value<String> options,
  Value<String> description,
  Value<bool> favorite,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> lastUsedAt,
  Value<int> rowid,
});
typedef $$EndpointsTableUpdateCompanionBuilder = EndpointsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> protocol,
  Value<String> host,
  Value<int?> port,
  Value<String> username,
  Value<String?> credentialId,
  Value<String?> viaConnectionId,
  Value<String?> groupId,
  Value<String> tags,
  Value<String> options,
  Value<String> description,
  Value<bool> favorite,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> lastUsedAt,
  Value<int> rowid,
});

final class $$EndpointsTableReferences extends BaseReferences<_$AppDatabase, $EndpointsTable, EndpointRow> {
  $$EndpointsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $CredentialsTable _credentialIdTable(_$AppDatabase db) =>
      db.credentials.createAlias('endpoints__credential_id__credentials__id');

  $$CredentialsTableProcessedTableManager? get credentialId {
    final $_column = $_itemColumn<String>('credential_id');
    if ($_column == null) return null;
    final manager = $$CredentialsTableTableManager($_db, $_db.credentials).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_credentialIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $ConnectionsTable _viaConnectionIdTable(_$AppDatabase db) =>
      db.connections.createAlias('endpoints__via_connection_id__connections__id');

  $$ConnectionsTableProcessedTableManager? get viaConnectionId {
    final $_column = $_itemColumn<String>('via_connection_id');
    if ($_column == null) return null;
    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_viaConnectionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $ConnectionGroupsTable _groupIdTable(_$AppDatabase db) =>
      db.connectionGroups.createAlias('endpoints__group_id__connection_groups__id');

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
}

class $$EndpointsTableFilterComposer extends Composer<_$AppDatabase, $EndpointsTable> {
  $$EndpointsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get protocol =>
      $composableBuilder(column: $table.protocol, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get host => $composableBuilder(column: $table.host, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get port => $composableBuilder(column: $table.port, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tags => $composableBuilder(column: $table.tags, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get options =>
      $composableBuilder(column: $table.options, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description =>
      $composableBuilder(column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => ColumnFilters(column));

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

  $$ConnectionsTableFilterComposer get viaConnectionId {
    final $$ConnectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.viaConnectionId,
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
}

class $$EndpointsTableOrderingComposer extends Composer<_$AppDatabase, $EndpointsTable> {
  $$EndpointsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get protocol =>
      $composableBuilder(column: $table.protocol, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get host =>
      $composableBuilder(column: $table.host, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get port =>
      $composableBuilder(column: $table.port, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get options =>
      $composableBuilder(column: $table.options, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description =>
      $composableBuilder(column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => ColumnOrderings(column));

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

  $$ConnectionsTableOrderingComposer get viaConnectionId {
    final $$ConnectionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.viaConnectionId,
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
}

class $$EndpointsTableAnnotationComposer extends Composer<_$AppDatabase, $EndpointsTable> {
  $$EndpointsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name => $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get protocol => $composableBuilder(column: $table.protocol, builder: (column) => column);

  GeneratedColumn<String> get host => $composableBuilder(column: $table.host, builder: (column) => column);

  GeneratedColumn<int> get port => $composableBuilder(column: $table.port, builder: (column) => column);

  GeneratedColumn<String> get username => $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumn<String> get tags => $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<String> get options => $composableBuilder(column: $table.options, builder: (column) => column);

  GeneratedColumn<String> get description =>
      $composableBuilder(column: $table.description, builder: (column) => column);

  GeneratedColumn<bool> get favorite => $composableBuilder(column: $table.favorite, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => column);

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

  $$ConnectionsTableAnnotationComposer get viaConnectionId {
    final $$ConnectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.viaConnectionId,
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
}

class $$EndpointsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $EndpointsTable,
          EndpointRow,
          $$EndpointsTableFilterComposer,
          $$EndpointsTableOrderingComposer,
          $$EndpointsTableAnnotationComposer,
          $$EndpointsTableCreateCompanionBuilder,
          $$EndpointsTableUpdateCompanionBuilder,
          (EndpointRow, $$EndpointsTableReferences),
          EndpointRow,
          PrefetchHooks Function({bool credentialId, bool viaConnectionId, bool groupId})
        > {
  $$EndpointsTableTableManager(_$AppDatabase db, $EndpointsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$EndpointsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$EndpointsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$EndpointsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> protocol = const Value.absent(),
                Value<String> host = const Value.absent(),
                Value<int?> port = const Value.absent(),
                Value<String> username = const Value.absent(),
                Value<String?> credentialId = const Value.absent(),
                Value<String?> viaConnectionId = const Value.absent(),
                Value<String?> groupId = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<String> options = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> lastUsedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EndpointsCompanion(
                id: id,
                name: name,
                protocol: protocol,
                host: host,
                port: port,
                username: username,
                credentialId: credentialId,
                viaConnectionId: viaConnectionId,
                groupId: groupId,
                tags: tags,
                options: options,
                description: description,
                favorite: favorite,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastUsedAt: lastUsedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String protocol,
                Value<String> host = const Value.absent(),
                Value<int?> port = const Value.absent(),
                Value<String> username = const Value.absent(),
                Value<String?> credentialId = const Value.absent(),
                Value<String?> viaConnectionId = const Value.absent(),
                Value<String?> groupId = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<String> options = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> lastUsedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EndpointsCompanion.insert(
                id: id,
                name: name,
                protocol: protocol,
                host: host,
                port: port,
                username: username,
                credentialId: credentialId,
                viaConnectionId: viaConnectionId,
                groupId: groupId,
                tags: tags,
                options: options,
                description: description,
                favorite: favorite,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastUsedAt: lastUsedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable<$EndpointsTable, EndpointRow>(table), $$EndpointsTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: ({credentialId = false, viaConnectionId = false, groupId = false}) {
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
                    if (credentialId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.credentialId,
                        referencedTable: $$EndpointsTableReferences._credentialIdTable(db),
                        referencedColumn: $$EndpointsTableReferences._credentialIdTable(db).id,
                      ) as T;
                    }
                    if (viaConnectionId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.viaConnectionId,
                        referencedTable: $$EndpointsTableReferences._viaConnectionIdTable(db),
                        referencedColumn: $$EndpointsTableReferences._viaConnectionIdTable(db).id,
                      ) as T;
                    }
                    if (groupId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.groupId,
                        referencedTable: $$EndpointsTableReferences._groupIdTable(db),
                        referencedColumn: $$EndpointsTableReferences._groupIdTable(db).id,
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

typedef $$EndpointsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $EndpointsTable,
      EndpointRow,
      $$EndpointsTableFilterComposer,
      $$EndpointsTableOrderingComposer,
      $$EndpointsTableAnnotationComposer,
      $$EndpointsTableCreateCompanionBuilder,
      $$EndpointsTableUpdateCompanionBuilder,
      (EndpointRow, $$EndpointsTableReferences),
      EndpointRow,
      PrefetchHooks Function({bool credentialId, bool viaConnectionId, bool groupId})
    >;
typedef $$SftpConnectionsTableCreateCompanionBuilder = SftpConnectionsCompanion Function({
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
  Value<int> connectTimeoutSeconds,
  Value<int> keepAliveSeconds,
  Value<String?> jumpHostId,
  Value<String> options,
  Value<bool> favorite,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> lastConnectedAt,
  Value<int> connectCount,
  Value<String?> proxyId,
  Value<String?> agentKeyFingerprint,
  Value<int> rowid,
});
typedef $$SftpConnectionsTableUpdateCompanionBuilder = SftpConnectionsCompanion Function({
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
  Value<int> connectTimeoutSeconds,
  Value<int> keepAliveSeconds,
  Value<String?> jumpHostId,
  Value<String> options,
  Value<bool> favorite,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> lastConnectedAt,
  Value<int> connectCount,
  Value<String?> proxyId,
  Value<String?> agentKeyFingerprint,
  Value<int> rowid,
});

final class $$SftpConnectionsTableReferences
    extends BaseReferences<_$AppDatabase, $SftpConnectionsTable, SftpConnectionRow> {
  $$SftpConnectionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionGroupsTable _groupIdTable(_$AppDatabase db) =>
      db.connectionGroups.createAlias('sftp_connections__group_id__connection_groups__id');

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
      db.credentials.createAlias('sftp_connections__credential_id__credentials__id');

  $$CredentialsTableProcessedTableManager? get credentialId {
    final $_column = $_itemColumn<String>('credential_id');
    if ($_column == null) return null;
    final manager = $$CredentialsTableTableManager($_db, $_db.credentials).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_credentialIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $SshKeysTable _keyIdTable(_$AppDatabase db) =>
      db.sshKeys.createAlias('sftp_connections__key_id__ssh_keys__id');

  $$SshKeysTableProcessedTableManager? get keyId {
    final $_column = $_itemColumn<String>('key_id');
    if ($_column == null) return null;
    final manager = $$SshKeysTableTableManager($_db, $_db.sshKeys).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_keyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $ConnectionsTable _jumpHostIdTable(_$AppDatabase db) =>
      db.connections.createAlias('sftp_connections__jump_host_id__connections__id');

  $$ConnectionsTableProcessedTableManager? get jumpHostId {
    final $_column = $_itemColumn<String>('jump_host_id');
    if ($_column == null) return null;
    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_jumpHostIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $NetworkProxiesTable _proxyIdTable(_$AppDatabase db) =>
      db.networkProxies.createAlias('sftp_connections__proxy_id__network_proxies__id');

  $$NetworkProxiesTableProcessedTableManager? get proxyId {
    final $_column = $_itemColumn<String>('proxy_id');
    if ($_column == null) return null;
    final manager = $$NetworkProxiesTableTableManager(
      $_db,
      $_db.networkProxies,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_proxyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$SftpConnectionsTableFilterComposer extends Composer<_$AppDatabase, $SftpConnectionsTable> {
  $$SftpConnectionsTableFilterComposer({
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

  ColumnFilters<int> get connectTimeoutSeconds =>
      $composableBuilder(column: $table.connectTimeoutSeconds, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get keepAliveSeconds =>
      $composableBuilder(column: $table.keepAliveSeconds, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get options =>
      $composableBuilder(column: $table.options, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastConnectedAt =>
      $composableBuilder(column: $table.lastConnectedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get connectCount =>
      $composableBuilder(column: $table.connectCount, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get agentKeyFingerprint =>
      $composableBuilder(column: $table.agentKeyFingerprint, builder: (column) => ColumnFilters(column));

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

  $$NetworkProxiesTableFilterComposer get proxyId {
    final $$NetworkProxiesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.proxyId,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableFilterComposer(
            $db: $db,
            $table: $db.networkProxies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SftpConnectionsTableOrderingComposer extends Composer<_$AppDatabase, $SftpConnectionsTable> {
  $$SftpConnectionsTableOrderingComposer({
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

  ColumnOrderings<int> get connectTimeoutSeconds =>
      $composableBuilder(column: $table.connectTimeoutSeconds, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get keepAliveSeconds =>
      $composableBuilder(column: $table.keepAliveSeconds, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get options =>
      $composableBuilder(column: $table.options, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastConnectedAt =>
      $composableBuilder(column: $table.lastConnectedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get connectCount =>
      $composableBuilder(column: $table.connectCount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get agentKeyFingerprint =>
      $composableBuilder(column: $table.agentKeyFingerprint, builder: (column) => ColumnOrderings(column));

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

  $$NetworkProxiesTableOrderingComposer get proxyId {
    final $$NetworkProxiesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.proxyId,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableOrderingComposer(
            $db: $db,
            $table: $db.networkProxies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SftpConnectionsTableAnnotationComposer extends Composer<_$AppDatabase, $SftpConnectionsTable> {
  $$SftpConnectionsTableAnnotationComposer({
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

  GeneratedColumn<int> get connectTimeoutSeconds =>
      $composableBuilder(column: $table.connectTimeoutSeconds, builder: (column) => column);

  GeneratedColumn<int> get keepAliveSeconds =>
      $composableBuilder(column: $table.keepAliveSeconds, builder: (column) => column);

  GeneratedColumn<String> get options => $composableBuilder(column: $table.options, builder: (column) => column);

  GeneratedColumn<bool> get favorite => $composableBuilder(column: $table.favorite, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastConnectedAt =>
      $composableBuilder(column: $table.lastConnectedAt, builder: (column) => column);

  GeneratedColumn<int> get connectCount => $composableBuilder(column: $table.connectCount, builder: (column) => column);

  GeneratedColumn<String> get agentKeyFingerprint =>
      $composableBuilder(column: $table.agentKeyFingerprint, builder: (column) => column);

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

  $$NetworkProxiesTableAnnotationComposer get proxyId {
    final $$NetworkProxiesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.proxyId,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableAnnotationComposer(
            $db: $db,
            $table: $db.networkProxies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SftpConnectionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SftpConnectionsTable,
          SftpConnectionRow,
          $$SftpConnectionsTableFilterComposer,
          $$SftpConnectionsTableOrderingComposer,
          $$SftpConnectionsTableAnnotationComposer,
          $$SftpConnectionsTableCreateCompanionBuilder,
          $$SftpConnectionsTableUpdateCompanionBuilder,
          (SftpConnectionRow, $$SftpConnectionsTableReferences),
          SftpConnectionRow,
          PrefetchHooks Function({bool groupId, bool credentialId, bool keyId, bool jumpHostId, bool proxyId})
        > {
  $$SftpConnectionsTableTableManager(_$AppDatabase db, $SftpConnectionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$SftpConnectionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$SftpConnectionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$SftpConnectionsTableAnnotationComposer($db: db, $table: table),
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
                Value<int> connectTimeoutSeconds = const Value.absent(),
                Value<int> keepAliveSeconds = const Value.absent(),
                Value<String?> jumpHostId = const Value.absent(),
                Value<String> options = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> lastConnectedAt = const Value.absent(),
                Value<int> connectCount = const Value.absent(),
                Value<String?> proxyId = const Value.absent(),
                Value<String?> agentKeyFingerprint = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SftpConnectionsCompanion(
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
                connectTimeoutSeconds: connectTimeoutSeconds,
                keepAliveSeconds: keepAliveSeconds,
                jumpHostId: jumpHostId,
                options: options,
                favorite: favorite,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastConnectedAt: lastConnectedAt,
                connectCount: connectCount,
                proxyId: proxyId,
                agentKeyFingerprint: agentKeyFingerprint,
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
                Value<int> connectTimeoutSeconds = const Value.absent(),
                Value<int> keepAliveSeconds = const Value.absent(),
                Value<String?> jumpHostId = const Value.absent(),
                Value<String> options = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> lastConnectedAt = const Value.absent(),
                Value<int> connectCount = const Value.absent(),
                Value<String?> proxyId = const Value.absent(),
                Value<String?> agentKeyFingerprint = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SftpConnectionsCompanion.insert(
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
                connectTimeoutSeconds: connectTimeoutSeconds,
                keepAliveSeconds: keepAliveSeconds,
                jumpHostId: jumpHostId,
                options: options,
                favorite: favorite,
                createdAt: createdAt,
                updatedAt: updatedAt,
                lastConnectedAt: lastConnectedAt,
                connectCount: connectCount,
                proxyId: proxyId,
                agentKeyFingerprint: agentKeyFingerprint,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SftpConnectionsTable, SftpConnectionRow>(table),
                  $$SftpConnectionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({groupId = false, credentialId = false, keyId = false, jumpHostId = false, proxyId = false}) {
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
                        if (groupId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.groupId,
                            referencedTable: $$SftpConnectionsTableReferences._groupIdTable(db),
                            referencedColumn: $$SftpConnectionsTableReferences._groupIdTable(db).id,
                          ) as T;
                        }
                        if (credentialId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.credentialId,
                            referencedTable: $$SftpConnectionsTableReferences._credentialIdTable(db),
                            referencedColumn: $$SftpConnectionsTableReferences._credentialIdTable(db).id,
                          ) as T;
                        }
                        if (keyId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.keyId,
                            referencedTable: $$SftpConnectionsTableReferences._keyIdTable(db),
                            referencedColumn: $$SftpConnectionsTableReferences._keyIdTable(db).id,
                          ) as T;
                        }
                        if (jumpHostId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.jumpHostId,
                            referencedTable: $$SftpConnectionsTableReferences._jumpHostIdTable(db),
                            referencedColumn: $$SftpConnectionsTableReferences._jumpHostIdTable(db).id,
                          ) as T;
                        }
                        if (proxyId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.proxyId,
                            referencedTable: $$SftpConnectionsTableReferences._proxyIdTable(db),
                            referencedColumn: $$SftpConnectionsTableReferences._proxyIdTable(db).id,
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

typedef $$SftpConnectionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SftpConnectionsTable,
      SftpConnectionRow,
      $$SftpConnectionsTableFilterComposer,
      $$SftpConnectionsTableOrderingComposer,
      $$SftpConnectionsTableAnnotationComposer,
      $$SftpConnectionsTableCreateCompanionBuilder,
      $$SftpConnectionsTableUpdateCompanionBuilder,
      (SftpConnectionRow, $$SftpConnectionsTableReferences),
      SftpConnectionRow,
      PrefetchHooks Function({bool groupId, bool credentialId, bool keyId, bool jumpHostId, bool proxyId})
    >;
typedef $$ConnectionGroupSettingsTableCreateCompanionBuilder = ConnectionGroupSettingsCompanion Function({
  required String groupId,
  Value<String?> username,
  Value<int?> port,
  Value<String?> authMethod,
  Value<String?> credentialId,
  Value<String?> keyId,
  Value<String?> jumpHostId,
  Value<String?> proxyJump,
  Value<String?> proxyId,
  Value<int?> connectTimeoutSeconds,
  Value<int?> keepAliveSeconds,
  Value<bool?> compression,
  Value<String?> terminalProfileId,
  Value<String?> startupCommand,
  Value<String?> executionPolicy,
  Value<String?> environment,
  Value<String?> agentForwarding,
  Value<String?> envVars,
  Value<int> rowid,
});
typedef $$ConnectionGroupSettingsTableUpdateCompanionBuilder = ConnectionGroupSettingsCompanion Function({
  Value<String> groupId,
  Value<String?> username,
  Value<int?> port,
  Value<String?> authMethod,
  Value<String?> credentialId,
  Value<String?> keyId,
  Value<String?> jumpHostId,
  Value<String?> proxyJump,
  Value<String?> proxyId,
  Value<int?> connectTimeoutSeconds,
  Value<int?> keepAliveSeconds,
  Value<bool?> compression,
  Value<String?> terminalProfileId,
  Value<String?> startupCommand,
  Value<String?> executionPolicy,
  Value<String?> environment,
  Value<String?> agentForwarding,
  Value<String?> envVars,
  Value<int> rowid,
});

final class $$ConnectionGroupSettingsTableReferences
    extends BaseReferences<_$AppDatabase, $ConnectionGroupSettingsTable, GroupSettingsRow> {
  $$ConnectionGroupSettingsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionGroupsTable _groupIdTable(_$AppDatabase db) =>
      db.connectionGroups.createAlias('connection_group_settings__group_id__connection_groups__id');

  $$ConnectionGroupsTableProcessedTableManager get groupId {
    final $_column = $_itemColumn<String>('group_id')!;

    final manager = $$ConnectionGroupsTableTableManager(
      $_db,
      $_db.connectionGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_groupIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $CredentialsTable _credentialIdTable(_$AppDatabase db) =>
      db.credentials.createAlias('connection_group_settings__credential_id__credentials__id');

  $$CredentialsTableProcessedTableManager? get credentialId {
    final $_column = $_itemColumn<String>('credential_id');
    if ($_column == null) return null;
    final manager = $$CredentialsTableTableManager($_db, $_db.credentials).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_credentialIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $SshKeysTable _keyIdTable(_$AppDatabase db) =>
      db.sshKeys.createAlias('connection_group_settings__key_id__ssh_keys__id');

  $$SshKeysTableProcessedTableManager? get keyId {
    final $_column = $_itemColumn<String>('key_id');
    if ($_column == null) return null;
    final manager = $$SshKeysTableTableManager($_db, $_db.sshKeys).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_keyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $ConnectionsTable _jumpHostIdTable(_$AppDatabase db) =>
      db.connections.createAlias('connection_group_settings__jump_host_id__connections__id');

  $$ConnectionsTableProcessedTableManager? get jumpHostId {
    final $_column = $_itemColumn<String>('jump_host_id');
    if ($_column == null) return null;
    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_jumpHostIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $NetworkProxiesTable _proxyIdTable(_$AppDatabase db) =>
      db.networkProxies.createAlias('connection_group_settings__proxy_id__network_proxies__id');

  $$NetworkProxiesTableProcessedTableManager? get proxyId {
    final $_column = $_itemColumn<String>('proxy_id');
    if ($_column == null) return null;
    final manager = $$NetworkProxiesTableTableManager(
      $_db,
      $_db.networkProxies,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_proxyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $TerminalProfilesTable _terminalProfileIdTable(_$AppDatabase db) =>
      db.terminalProfiles.createAlias('connection_group_settings__terminal_profile_id__terminal_profiles__id');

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
}

class $$ConnectionGroupSettingsTableFilterComposer extends Composer<_$AppDatabase, $ConnectionGroupSettingsTable> {
  $$ConnectionGroupSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get port => $composableBuilder(column: $table.port, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get authMethod =>
      $composableBuilder(column: $table.authMethod, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get proxyJump =>
      $composableBuilder(column: $table.proxyJump, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get connectTimeoutSeconds =>
      $composableBuilder(column: $table.connectTimeoutSeconds, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get keepAliveSeconds =>
      $composableBuilder(column: $table.keepAliveSeconds, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get compression =>
      $composableBuilder(column: $table.compression, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get startupCommand =>
      $composableBuilder(column: $table.startupCommand, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get executionPolicy =>
      $composableBuilder(column: $table.executionPolicy, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get environment =>
      $composableBuilder(column: $table.environment, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get agentForwarding =>
      $composableBuilder(column: $table.agentForwarding, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get envVars =>
      $composableBuilder(column: $table.envVars, builder: (column) => ColumnFilters(column));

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

  $$NetworkProxiesTableFilterComposer get proxyId {
    final $$NetworkProxiesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.proxyId,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableFilterComposer(
            $db: $db,
            $table: $db.networkProxies,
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
}

class $$ConnectionGroupSettingsTableOrderingComposer extends Composer<_$AppDatabase, $ConnectionGroupSettingsTable> {
  $$ConnectionGroupSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get port =>
      $composableBuilder(column: $table.port, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get authMethod =>
      $composableBuilder(column: $table.authMethod, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get proxyJump =>
      $composableBuilder(column: $table.proxyJump, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get connectTimeoutSeconds =>
      $composableBuilder(column: $table.connectTimeoutSeconds, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get keepAliveSeconds =>
      $composableBuilder(column: $table.keepAliveSeconds, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get compression =>
      $composableBuilder(column: $table.compression, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get startupCommand =>
      $composableBuilder(column: $table.startupCommand, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get executionPolicy =>
      $composableBuilder(column: $table.executionPolicy, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get environment =>
      $composableBuilder(column: $table.environment, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get agentForwarding =>
      $composableBuilder(column: $table.agentForwarding, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get envVars =>
      $composableBuilder(column: $table.envVars, builder: (column) => ColumnOrderings(column));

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

  $$NetworkProxiesTableOrderingComposer get proxyId {
    final $$NetworkProxiesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.proxyId,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableOrderingComposer(
            $db: $db,
            $table: $db.networkProxies,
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
}

class $$ConnectionGroupSettingsTableAnnotationComposer extends Composer<_$AppDatabase, $ConnectionGroupSettingsTable> {
  $$ConnectionGroupSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get username => $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumn<int> get port => $composableBuilder(column: $table.port, builder: (column) => column);

  GeneratedColumn<String> get authMethod => $composableBuilder(column: $table.authMethod, builder: (column) => column);

  GeneratedColumn<String> get proxyJump => $composableBuilder(column: $table.proxyJump, builder: (column) => column);

  GeneratedColumn<int> get connectTimeoutSeconds =>
      $composableBuilder(column: $table.connectTimeoutSeconds, builder: (column) => column);

  GeneratedColumn<int> get keepAliveSeconds =>
      $composableBuilder(column: $table.keepAliveSeconds, builder: (column) => column);

  GeneratedColumn<bool> get compression => $composableBuilder(column: $table.compression, builder: (column) => column);

  GeneratedColumn<String> get startupCommand =>
      $composableBuilder(column: $table.startupCommand, builder: (column) => column);

  GeneratedColumn<String> get executionPolicy =>
      $composableBuilder(column: $table.executionPolicy, builder: (column) => column);

  GeneratedColumn<String> get environment =>
      $composableBuilder(column: $table.environment, builder: (column) => column);

  GeneratedColumn<String> get agentForwarding =>
      $composableBuilder(column: $table.agentForwarding, builder: (column) => column);

  GeneratedColumn<String> get envVars => $composableBuilder(column: $table.envVars, builder: (column) => column);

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

  $$NetworkProxiesTableAnnotationComposer get proxyId {
    final $$NetworkProxiesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.proxyId,
      referencedTable: $db.networkProxies,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$NetworkProxiesTableAnnotationComposer(
            $db: $db,
            $table: $db.networkProxies,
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
}

class $$ConnectionGroupSettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ConnectionGroupSettingsTable,
          GroupSettingsRow,
          $$ConnectionGroupSettingsTableFilterComposer,
          $$ConnectionGroupSettingsTableOrderingComposer,
          $$ConnectionGroupSettingsTableAnnotationComposer,
          $$ConnectionGroupSettingsTableCreateCompanionBuilder,
          $$ConnectionGroupSettingsTableUpdateCompanionBuilder,
          (GroupSettingsRow, $$ConnectionGroupSettingsTableReferences),
          GroupSettingsRow,
          PrefetchHooks Function({
            bool groupId,
            bool credentialId,
            bool keyId,
            bool jumpHostId,
            bool proxyId,
            bool terminalProfileId,
          })
        > {
  $$ConnectionGroupSettingsTableTableManager(_$AppDatabase db, $ConnectionGroupSettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$ConnectionGroupSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$ConnectionGroupSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$ConnectionGroupSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> groupId = const Value.absent(),
                Value<String?> username = const Value.absent(),
                Value<int?> port = const Value.absent(),
                Value<String?> authMethod = const Value.absent(),
                Value<String?> credentialId = const Value.absent(),
                Value<String?> keyId = const Value.absent(),
                Value<String?> jumpHostId = const Value.absent(),
                Value<String?> proxyJump = const Value.absent(),
                Value<String?> proxyId = const Value.absent(),
                Value<int?> connectTimeoutSeconds = const Value.absent(),
                Value<int?> keepAliveSeconds = const Value.absent(),
                Value<bool?> compression = const Value.absent(),
                Value<String?> terminalProfileId = const Value.absent(),
                Value<String?> startupCommand = const Value.absent(),
                Value<String?> executionPolicy = const Value.absent(),
                Value<String?> environment = const Value.absent(),
                Value<String?> agentForwarding = const Value.absent(),
                Value<String?> envVars = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConnectionGroupSettingsCompanion(
                groupId: groupId,
                username: username,
                port: port,
                authMethod: authMethod,
                credentialId: credentialId,
                keyId: keyId,
                jumpHostId: jumpHostId,
                proxyJump: proxyJump,
                proxyId: proxyId,
                connectTimeoutSeconds: connectTimeoutSeconds,
                keepAliveSeconds: keepAliveSeconds,
                compression: compression,
                terminalProfileId: terminalProfileId,
                startupCommand: startupCommand,
                executionPolicy: executionPolicy,
                environment: environment,
                agentForwarding: agentForwarding,
                envVars: envVars,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String groupId,
                Value<String?> username = const Value.absent(),
                Value<int?> port = const Value.absent(),
                Value<String?> authMethod = const Value.absent(),
                Value<String?> credentialId = const Value.absent(),
                Value<String?> keyId = const Value.absent(),
                Value<String?> jumpHostId = const Value.absent(),
                Value<String?> proxyJump = const Value.absent(),
                Value<String?> proxyId = const Value.absent(),
                Value<int?> connectTimeoutSeconds = const Value.absent(),
                Value<int?> keepAliveSeconds = const Value.absent(),
                Value<bool?> compression = const Value.absent(),
                Value<String?> terminalProfileId = const Value.absent(),
                Value<String?> startupCommand = const Value.absent(),
                Value<String?> executionPolicy = const Value.absent(),
                Value<String?> environment = const Value.absent(),
                Value<String?> agentForwarding = const Value.absent(),
                Value<String?> envVars = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConnectionGroupSettingsCompanion.insert(
                groupId: groupId,
                username: username,
                port: port,
                authMethod: authMethod,
                credentialId: credentialId,
                keyId: keyId,
                jumpHostId: jumpHostId,
                proxyJump: proxyJump,
                proxyId: proxyId,
                connectTimeoutSeconds: connectTimeoutSeconds,
                keepAliveSeconds: keepAliveSeconds,
                compression: compression,
                terminalProfileId: terminalProfileId,
                startupCommand: startupCommand,
                executionPolicy: executionPolicy,
                environment: environment,
                agentForwarding: agentForwarding,
                envVars: envVars,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ConnectionGroupSettingsTable, GroupSettingsRow>(table),
                  $$ConnectionGroupSettingsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                groupId = false,
                credentialId = false,
                keyId = false,
                jumpHostId = false,
                proxyId = false,
                terminalProfileId = false,
              }) {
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
                        if (groupId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.groupId,
                            referencedTable: $$ConnectionGroupSettingsTableReferences._groupIdTable(db),
                            referencedColumn: $$ConnectionGroupSettingsTableReferences._groupIdTable(db).id,
                          ) as T;
                        }
                        if (credentialId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.credentialId,
                            referencedTable: $$ConnectionGroupSettingsTableReferences._credentialIdTable(db),
                            referencedColumn: $$ConnectionGroupSettingsTableReferences._credentialIdTable(db).id,
                          ) as T;
                        }
                        if (keyId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.keyId,
                            referencedTable: $$ConnectionGroupSettingsTableReferences._keyIdTable(db),
                            referencedColumn: $$ConnectionGroupSettingsTableReferences._keyIdTable(db).id,
                          ) as T;
                        }
                        if (jumpHostId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.jumpHostId,
                            referencedTable: $$ConnectionGroupSettingsTableReferences._jumpHostIdTable(db),
                            referencedColumn: $$ConnectionGroupSettingsTableReferences._jumpHostIdTable(db).id,
                          ) as T;
                        }
                        if (proxyId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.proxyId,
                            referencedTable: $$ConnectionGroupSettingsTableReferences._proxyIdTable(db),
                            referencedColumn: $$ConnectionGroupSettingsTableReferences._proxyIdTable(db).id,
                          ) as T;
                        }
                        if (terminalProfileId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.terminalProfileId,
                            referencedTable: $$ConnectionGroupSettingsTableReferences._terminalProfileIdTable(db),
                            referencedColumn: $$ConnectionGroupSettingsTableReferences._terminalProfileIdTable(db).id,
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

typedef $$ConnectionGroupSettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ConnectionGroupSettingsTable,
      GroupSettingsRow,
      $$ConnectionGroupSettingsTableFilterComposer,
      $$ConnectionGroupSettingsTableOrderingComposer,
      $$ConnectionGroupSettingsTableAnnotationComposer,
      $$ConnectionGroupSettingsTableCreateCompanionBuilder,
      $$ConnectionGroupSettingsTableUpdateCompanionBuilder,
      (GroupSettingsRow, $$ConnectionGroupSettingsTableReferences),
      GroupSettingsRow,
      PrefetchHooks Function({
        bool groupId,
        bool credentialId,
        bool keyId,
        bool jumpHostId,
        bool proxyId,
        bool terminalProfileId,
      })
    >;
typedef $$CommandHistoryTableCreateCompanionBuilder = CommandHistoryCompanion Function({
  Value<int> id,
  required String connectionId,
  required String digest,
  required Uint8List sealed,
  Value<int> useCount,
  required DateTime firstUsedAt,
  required DateTime lastUsedAt,
});
typedef $$CommandHistoryTableUpdateCompanionBuilder = CommandHistoryCompanion Function({
  Value<int> id,
  Value<String> connectionId,
  Value<String> digest,
  Value<Uint8List> sealed,
  Value<int> useCount,
  Value<DateTime> firstUsedAt,
  Value<DateTime> lastUsedAt,
});

final class $$CommandHistoryTableReferences
    extends BaseReferences<_$AppDatabase, $CommandHistoryTable, CommandHistoryRow> {
  $$CommandHistoryTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConnectionsTable _connectionIdTable(_$AppDatabase db) =>
      db.connections.createAlias('command_history__connection_id__connections__id');

  $$ConnectionsTableProcessedTableManager get connectionId {
    final $_column = $_itemColumn<String>('connection_id')!;

    final manager = $$ConnectionsTableTableManager($_db, $_db.connections).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_connectionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$CommandHistoryTableFilterComposer extends Composer<_$AppDatabase, $CommandHistoryTable> {
  $$CommandHistoryTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get digest =>
      $composableBuilder(column: $table.digest, builder: (column) => ColumnFilters(column));

  ColumnFilters<Uint8List> get sealed =>
      $composableBuilder(column: $table.sealed, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get useCount =>
      $composableBuilder(column: $table.useCount, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get firstUsedAt =>
      $composableBuilder(column: $table.firstUsedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => ColumnFilters(column));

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

class $$CommandHistoryTableOrderingComposer extends Composer<_$AppDatabase, $CommandHistoryTable> {
  $$CommandHistoryTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get digest =>
      $composableBuilder(column: $table.digest, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<Uint8List> get sealed =>
      $composableBuilder(column: $table.sealed, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get useCount =>
      $composableBuilder(column: $table.useCount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get firstUsedAt =>
      $composableBuilder(column: $table.firstUsedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => ColumnOrderings(column));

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

class $$CommandHistoryTableAnnotationComposer extends Composer<_$AppDatabase, $CommandHistoryTable> {
  $$CommandHistoryTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get digest => $composableBuilder(column: $table.digest, builder: (column) => column);

  GeneratedColumn<Uint8List> get sealed => $composableBuilder(column: $table.sealed, builder: (column) => column);

  GeneratedColumn<int> get useCount => $composableBuilder(column: $table.useCount, builder: (column) => column);

  GeneratedColumn<DateTime> get firstUsedAt =>
      $composableBuilder(column: $table.firstUsedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastUsedAt =>
      $composableBuilder(column: $table.lastUsedAt, builder: (column) => column);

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

class $$CommandHistoryTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CommandHistoryTable,
          CommandHistoryRow,
          $$CommandHistoryTableFilterComposer,
          $$CommandHistoryTableOrderingComposer,
          $$CommandHistoryTableAnnotationComposer,
          $$CommandHistoryTableCreateCompanionBuilder,
          $$CommandHistoryTableUpdateCompanionBuilder,
          (CommandHistoryRow, $$CommandHistoryTableReferences),
          CommandHistoryRow,
          PrefetchHooks Function({bool connectionId})
        > {
  $$CommandHistoryTableTableManager(_$AppDatabase db, $CommandHistoryTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$CommandHistoryTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$CommandHistoryTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$CommandHistoryTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> connectionId = const Value.absent(),
                Value<String> digest = const Value.absent(),
                Value<Uint8List> sealed = const Value.absent(),
                Value<int> useCount = const Value.absent(),
                Value<DateTime> firstUsedAt = const Value.absent(),
                Value<DateTime> lastUsedAt = const Value.absent(),
              }) => CommandHistoryCompanion(
                id: id,
                connectionId: connectionId,
                digest: digest,
                sealed: sealed,
                useCount: useCount,
                firstUsedAt: firstUsedAt,
                lastUsedAt: lastUsedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String connectionId,
                required String digest,
                required Uint8List sealed,
                Value<int> useCount = const Value.absent(),
                required DateTime firstUsedAt,
                required DateTime lastUsedAt,
              }) => CommandHistoryCompanion.insert(
                id: id,
                connectionId: connectionId,
                digest: digest,
                sealed: sealed,
                useCount: useCount,
                firstUsedAt: firstUsedAt,
                lastUsedAt: lastUsedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CommandHistoryTable, CommandHistoryRow>(table),
                  $$CommandHistoryTableReferences(db, table, e),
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
                        referencedTable: $$CommandHistoryTableReferences._connectionIdTable(db),
                        referencedColumn: $$CommandHistoryTableReferences._connectionIdTable(db).id,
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

typedef $$CommandHistoryTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CommandHistoryTable,
      CommandHistoryRow,
      $$CommandHistoryTableFilterComposer,
      $$CommandHistoryTableOrderingComposer,
      $$CommandHistoryTableAnnotationComposer,
      $$CommandHistoryTableCreateCompanionBuilder,
      $$CommandHistoryTableUpdateCompanionBuilder,
      (CommandHistoryRow, $$CommandHistoryTableReferences),
      CommandHistoryRow,
      PrefetchHooks Function({bool connectionId})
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
  $$NetworkProxiesTableTableManager get networkProxies => $$NetworkProxiesTableTableManager(_db, _db.networkProxies);
  $$ConnectionsTableTableManager get connections => $$ConnectionsTableTableManager(_db, _db.connections);
  $$KnownHostsTableTableManager get knownHosts => $$KnownHostsTableTableManager(_db, _db.knownHosts);
  $$SessionHistoryTableTableManager get sessionHistory => $$SessionHistoryTableTableManager(_db, _db.sessionHistory);
  $$PortForwardsTableTableManager get portForwards => $$PortForwardsTableTableManager(_db, _db.portForwards);
  $$SnippetsTableTableManager get snippets => $$SnippetsTableTableManager(_db, _db.snippets);
  $$AppSettingsTableTableTableManager get appSettingsTable =>
      $$AppSettingsTableTableTableManager(_db, _db.appSettingsTable);
  $$ActivityEventsTableTableManager get activityEvents => $$ActivityEventsTableTableManager(_db, _db.activityEvents);
  $$JobsTableTableManager get jobs => $$JobsTableTableManager(_db, _db.jobs);
  $$JobLogsTableTableManager get jobLogs => $$JobLogsTableTableManager(_db, _db.jobLogs);
  $$MetricSamplesTableTableManager get metricSamples => $$MetricSamplesTableTableManager(_db, _db.metricSamples);
  $$EndpointsTableTableManager get endpoints => $$EndpointsTableTableManager(_db, _db.endpoints);
  $$SftpConnectionsTableTableManager get sftpConnections =>
      $$SftpConnectionsTableTableManager(_db, _db.sftpConnections);
  $$ConnectionGroupSettingsTableTableManager get connectionGroupSettings =>
      $$ConnectionGroupSettingsTableTableManager(_db, _db.connectionGroupSettings);
  $$CommandHistoryTableTableManager get commandHistory => $$CommandHistoryTableTableManager(_db, _db.commandHistory);
}
