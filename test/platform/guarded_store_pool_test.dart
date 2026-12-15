import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/platform_network_guard.dart';
import 'package:doctorbike/platform/platform_session.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'platform_session_test.dart' show MemorySessionStore;

void main() {
  test('real guarded HTTP separates identity, shop A and shop B pools',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final seen = <String>[];
    final ports = <int>[];
    server.listen((r) async {
      await r.drain<void>();
      final path = r.uri.path;
      final shop = r.headers.value('X-Store-ID');
      if (shop != null) {
        seen.add('$shop:${r.headers.value('Authorization')}');
        ports.add(r.connectionInfo!.remotePort);
      }
      final body = switch (path) {
        '/api/platform/auth/login' => {
            'platform_token': 'rps_fixture.secret',
            'user': {'id': 'owner'}
          },
        '/api/platform/stores' => {
            'stores': [
              for (final s in ['a', 'b'])
                {
                  'id': s,
                  'role': 'owner',
                  'available': true,
                  'status': 'active'
                }
            ]
          },
        '/api/me' => {
            'status': 'success',
            'user': {'id': 1, 'type': 'admin'},
            'app_settings': {'status': 'success', 'settings': {}}
          },
        _ => {
            'branding': null,
            'store_token': 'rtp_${path.split('/')[4]}.secret',
            'expires_in': 3600
          }
      };
      r.response.headers.contentType = ContentType.json;
      r.response.write(jsonEncode(body));
      await r.response.close();
    });
    final prior = HttpOverrides.current;
    HttpOverrides.global = PlatformNetworkGuard();
    final session = PlatformSession(
        environment: PlatformEnvironment('http://127.0.0.1:${server.port}/',
            allowLocalHttp: true),
        storage: MemorySessionStore(),
        resetLocalState: () async {});
    try {
      await session.login('test@example.test', 'test');
      expect(session.stores, hasLength(2));
      await session.enter(session.stores.first);
      expect(session.ready, isTrue, reason: session.message);
      final old = PlatformRuntime.createTenantClient();
      await old.post('me');
      expect(ports.first, ports.last);
      await session.enter(session.stores.last);
      expect(session.ready, isTrue, reason: session.message);
      await expectLater(old.post('me'), throwsA(isA<DioException>()));
      expect(seen, [
        'a:Bearer rtp_a.secret',
        'a:Bearer rtp_a.secret',
        'b:Bearer rtp_b.secret'
      ]);
    } finally {
      session.dispose();
      PlatformRuntime.environment = null;
      HttpOverrides.global = prior;
      await server.close(force: true);
    }
  });
}
