/// Metadata for a saved password. The password itself is held in the OS
/// credential store under [secretRef].
class CredentialMetadata {
  const CredentialMetadata({
    required this.id,
    required this.label,
    this.username = '',
    required this.secretRef,
    required this.createdAt,
    required this.updatedAt,
    this.lastUsedAt,
  });

  final String id;
  final String label;

  /// Optional default username suggested when the credential is chosen.
  final String username;
  final String secretRef;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastUsedAt;

  CredentialMetadata copyWith({
    String? label,
    String? username,
    DateTime? updatedAt,
    DateTime? Function()? lastUsedAt,
  }) => CredentialMetadata(
    id: id,
    label: label ?? this.label,
    username: username ?? this.username,
    secretRef: secretRef,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastUsedAt: lastUsedAt != null ? lastUsedAt() : this.lastUsedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'username': username,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };
}
