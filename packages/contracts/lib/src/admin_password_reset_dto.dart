/// The wire shape of `POST /owner/password-resets/{id}` (script 439): the
/// temporary password an owner seat just set for an account. The password
/// is in this answer once and nowhere else.
final class OwnerPasswordResetDto {
  /// Creates the DTO.
  const OwnerPasswordResetDto({
    required this.email,
    required this.password,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map.
  factory OwnerPasswordResetDto.fromJson(Map<String, Object?> json) {
    return OwnerPasswordResetDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      email: json['email'] as String?,
      password: json['password']! as String,
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The address of the account, whole, or null when it has none.
  final String? email;

  /// The temporary password.
  final String password;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'email': email,
    'password': password,
  };

  @override
  bool operator ==(Object other) =>
      other is OwnerPasswordResetDto &&
      other.schemaVersion == schemaVersion &&
      other.email == email &&
      other.password == password;

  @override
  int get hashCode => Object.hash(schemaVersion, email, password);
}
