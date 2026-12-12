/// A saved command. [command] may contain `{{name}}` or `{{name:default}}`
/// placeholders that are filled in before execution.
class CommandSnippet {
  const CommandSnippet({
    required this.id,
    required this.name,
    required this.command,
    this.description = '',
    this.folder = '',
    this.tags = const [],
    this.alwaysConfirm = false,
    required this.createdAt,
    required this.updatedAt,
    this.useCount = 0,
  });

  final String id;
  final String name;
  final String command;
  final String description;

  /// Slash-separated folder path, e.g. `ops/docker`. Empty = root.
  final String folder;
  final List<String> tags;

  /// Require confirmation even when the command does not look destructive.
  final bool alwaysConfirm;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int useCount;

  CommandSnippet copyWith({
    String? name,
    String? command,
    String? description,
    String? folder,
    List<String>? tags,
    bool? alwaysConfirm,
    DateTime? updatedAt,
    int? useCount,
  }) => CommandSnippet(
    id: id,
    name: name ?? this.name,
    command: command ?? this.command,
    description: description ?? this.description,
    folder: folder ?? this.folder,
    tags: tags ?? this.tags,
    alwaysConfirm: alwaysConfirm ?? this.alwaysConfirm,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    useCount: useCount ?? this.useCount,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'command': command,
    'description': description,
    'folder': folder,
    'tags': tags,
    'alwaysConfirm': alwaysConfirm,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static CommandSnippet fromJson(Map<String, Object?> j) => CommandSnippet(
    id: j['id']! as String,
    name: j['name']! as String,
    command: j['command']! as String,
    description: (j['description'] as String?) ?? '',
    folder: (j['folder'] as String?) ?? '',
    tags: ((j['tags'] as List<Object?>?) ?? const []).whereType<String>().toList(),
    alwaysConfirm: (j['alwaysConfirm'] as bool?) ?? false,
    createdAt: DateTime.tryParse((j['createdAt'] as String?) ?? '') ?? DateTime.now(),
    updatedAt: DateTime.tryParse((j['updatedAt'] as String?) ?? '') ?? DateTime.now(),
  );
}
