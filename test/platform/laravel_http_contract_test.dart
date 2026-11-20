import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/platform_network_guard.dart';
import 'package:doctorbike/platform/platform_session.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'package:doctorbike/core/services/user_data.dart';
import 'platform_session_test.dart' show MemorySessionStore;

void main() {
  test(
      'real local Laravel: colliding IDs, role switch, token revocation and support',
      () async {
    final previous = HttpOverrides.current;
    final environment =
        PlatformEnvironment('http://127.0.0.1:8757/', allowLocalHttp: true);
    var resets = 0;
    final session = PlatformSession(
        environment: environment,
        storage: MemorySessionStore(),
        resetLocalState: () async {
          resets++;
        });
    HttpOverrides.global = PlatformNetworkGuard();
    try {
      await session.login('owner@example.test', 'disposable-password');
      expect(session.stage, PlatformStage.stores, reason: session.message);
      expect(session.stores.length, 2);
      final a = session.stores.firstWhere((s) => s.role == 'owner');
      final b = session.stores.firstWhere((s) => s.role == 'manager');
      await session.enter(a);
      expect(session.ready, isTrue, reason: session.message);
      expect(session.localUser!['user']['id'], 1);
      expect(session.localUser!['user']['name'], 'Owner a');
      expect((await UserData.getSavedUser())!.user.name, 'Owner a');
      final old = session.tenant!;
      final oldToken = PlatformRuntime.lease!.token;
      await session.enter(b);
      expect(session.ready, isTrue, reason: session.message);
      expect(session.localUser!['user']['id'], 1);
      expect(session.localUser!['user']['name'], 'Owner b');
      expect((await UserData.getSavedUser())!.user.name, 'Owner b');
      await expectLater(old.post('me'), throwsA(isA<DioException>()));
      final probe = Dio(BaseOptions(baseUrl: environment.api));
      await expectLater(
          probe.post('me',
              options: Options(headers: {'Authorization': 'Bearer $oldToken'})),
          throwsA(isA<DioException>().having((e) => e.response?.statusCode,
              'old token revoked by Laravel', 401)));
      probe.close(force: true);
      await session.logout();
      expect(PlatformRuntime.lease, isNull);
      await session.login('support@example.test', 'disposable-password');
      await session.startSupport(a.id, 'Local fixture support verification');
      expect(session.ready, isTrue, reason: session.message);
      expect(session.readOnly, isTrue);
      expect(session.localUser!['_support']['read_only'], isTrue);
      await expectLater(
          session.tenant!
              .post('update/profile', data: {'name': 'Must not write'}),
          throwsA(isA<DioException>()));
      expect(session.ready, isTrue);
      await session.chooseAnother();
      expect(PlatformRuntime.lease, isNull);
      await session.logout();
      expect(resets, greaterThanOrEqualTo(5));
    } finally {
      session.dispose();
      PlatformRuntime.environment = null;
      HttpOverrides.global = previous;
    }
  }, skip: !const bool.fromEnvironment('RETAIL_LIVE_HTTP_TEST'));
}
