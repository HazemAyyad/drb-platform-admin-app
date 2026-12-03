import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'tenant_scope.dart';

class SocialMediaScope {
  static TenantLease? _blocked;
  static void blockCurrent() => _blocked = PlatformRuntime.lease;
  static void assertCurrent(TenantLease? captured) {
    if (PlatformRuntime.installed &&
        (!PlatformRuntime.valid(captured) || identical(captured, _blocked))) {
      throw StateError('store_context_changed');
    }
  }

  static String cacheKey(TenantLease? captured, String channel, int id) {
    assertCurrent(captured);
    if (!PlatformRuntime.installed) return '$channel-$id';
    final material =
        '${captured!.storeId}|${captured.accountId}|${captured.token}|${captured.epoch}|$channel|$id';
    return 'retail-social-${sha256.convert(utf8.encode(material))}';
  }
}
