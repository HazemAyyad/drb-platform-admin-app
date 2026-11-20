import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/platform_network_guard.dart';
import 'package:doctorbike/platform/platform_session.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'package:doctorbike/branding/store_branding.dart';
import '../platform/platform_session_test.dart' show MemorySessionStore;

void main() {
  test(
      'real Laravel branding bootstrap, owner save and cross-store visual identity',
      () async {
    final disk = <String, String>{};
    final env =
        PlatformEnvironment('http://127.0.0.1:8757/', allowLocalHttp: true);
    final cache = BrandingCache(
        environment: env.root.toString(),
        read: (key) => disk[key],
        write: (key, value) async {
          disk[key] = value;
        });
    final previous = HttpOverrides.current;
    final session = PlatformSession(
        environment: env,
        storage: MemorySessionStore(),
        brandingCache: cache,
        resetLocalState: () async {});
    HttpOverrides.global = PlatformNetworkGuard();
    try {
      await session.login('owner@example.test', 'disposable-password');
      final a = session.stores.firstWhere((store) => store.role == 'owner');
      final b = session.stores.firstWhere((store) => store.role == 'manager');
      await session.enter(a);
      expect(session.ready, isTrue, reason: session.message);
      expect(session.branding!.customized, isFalse);
      final brandA = session.branding!;
      expect(
          await session.saveBranding({
            'expected_version': brandA.version,
            'display_name': brandA.name,
            'primary_color': StoreBranding.hex(brandA.primary),
            'secondary_color': StoreBranding.hex(brandA.secondary),
            'customized': false
          }),
          isTrue,
          reason: session.message);
      await session.enter(b);
      expect(session.ready, isTrue, reason: session.message);
      expect(session.branding!.customized, isTrue);
      expect(session.branding!.primary, StoreBranding.color('#00796B'));
      expect(session.branding!.logo, isNotEmpty);
      expect(PlatformRuntime.branding!.storeId, b.id);
      expect(PlatformRuntime.canEditBranding, isFalse);
      expect(cache.forStore(a.id)!.customized, isFalse);
      expect(cache.forStore(b.id)!.customized, isTrue);
      await session.logout();
      expect(PlatformRuntime.branding, isNull);
      expect(cache.last!.storeId, b.id);
    } finally {
      session.dispose();
      PlatformRuntime.environment = null;
      HttpOverrides.global = previous;
    }
  }, skip: !const bool.fromEnvironment('RETAIL_LIVE_HTTP_TEST'));
}
