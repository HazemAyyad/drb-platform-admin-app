import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/push_binding.dart';

void main() {
  final binding = PushBinding(
      storeId: '11111111-1111-4111-8111-111111111111',
      actorId: '7',
      actorKind: 'customer',
      authBinding: 'a' * 64,
      expiresAt: DateTime.utc(2030));
  final message = <String, dynamic>{
    ...binding.toJson(),
    'application_id': 'com.example.a',
    'environment': 'staging',
    'event_id': '22222222-2222-4222-8222-222222222222',
    'title': 'Synthetic',
    'body': 'Scoped update'
  };
  bool accepts(Map<String, dynamic> data, [DateTime? now]) =>
      binding.accepts(data,
          applicationId: 'com.example.a',
          environment: 'staging',
          now: now ?? DateTime.utc(2026));
  test('only the same app environment store actor and live session can display',
      () {
    expect(accepts(message), isTrue);
    for (final key in [
      'application_id',
      'environment',
      'store_id',
      'actor_id',
      'actor_kind',
      'auth_binding',
      'event_id'
    ]) {
      expect(accepts({...message, key: 'foreign'}), isFalse, reason: key);
    }
    expect(accepts(message, DateTime.utc(2030)), isFalse);
    expect(accepts({...message, 'title': 123}), isFalse);
    expect(accepts({...message, 'body': 'a' * 2001}), isFalse);
  });
  test('saved descriptors preserve binding and contain no bearer credentials',
      () {
    final restored = PushBinding.parse(binding.toJson());
    expect(restored.toJson(), binding.toJson());
    expect(binding.toJson().keys, isNot(contains('token')));
    expect(
        () => PushBinding.parse(
            {...binding.toJson(), 'auth_binding': 'rtp_secret'}),
        throwsFormatException);
  });
}
