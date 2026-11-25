/// A push is shown only to the exact authenticated session and app it targets.
/// No bearer tokens or provider secrets are stored in this descriptor.
class PushBinding {
  const PushBinding({
    required this.storeId,
    required this.actorId,
    required this.actorKind,
    required this.authBinding,
    required this.expiresAt,
  });
  final String storeId, actorId, actorKind, authBinding;
  final DateTime expiresAt;

  Map<String, dynamic> toJson() => {
        'store_id': storeId,
        'actor_id': actorId,
        'actor_kind': actorKind,
        'auth_binding': authBinding,
        'expires_at': expiresAt.toUtc().toIso8601String(),
      };

  static PushBinding parse(Map value) {
    final expiry = DateTime.tryParse(value['expires_at']?.toString() ?? '');
    if (expiry == null ||
        !RegExp(
          r'^[0-9a-f-]{36}$',
        ).hasMatch(value['store_id']?.toString() ?? '') ||
        !{'customer', 'admin'}.contains(value['actor_kind']) ||
        (value['actor_id']?.toString() ?? '').isEmpty ||
        !RegExp(
          r'^(?:[a-f0-9]{64}|[a-f0-9-]{36})$',
        ).hasMatch(value['auth_binding']?.toString() ?? '')) {
      throw const FormatException('invalid_push_binding');
    }
    return PushBinding(
      storeId: value['store_id'],
      actorId: value['actor_id'].toString(),
      actorKind: value['actor_kind'],
      authBinding: value['auth_binding'],
      expiresAt: expiry,
    );
  }

  bool accepts(
    Map<String, dynamic> data, {
    required String applicationId,
    required String environment,
    DateTime? now,
  }) =>
      expiresAt.isAfter((now ?? DateTime.now()).toUtc()) &&
      data['application_id'] == applicationId &&
      data['environment'] == environment &&
      data['store_id'] == storeId &&
      data['actor_id'] == actorId &&
      data['actor_kind'] == actorKind &&
      data['auth_binding'] == authBinding &&
      RegExp(r'^[0-9a-f-]{36}$').hasMatch(data['event_id']?.toString() ?? '') &&
      data['title'] is String &&
      (data['title'] as String).length <= 300 &&
      data['body'] is String &&
      (data['body'] as String).length <= 2000;
}
