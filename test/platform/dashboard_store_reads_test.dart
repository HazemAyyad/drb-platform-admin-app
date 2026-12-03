import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/tenant_scope.dart';

void main() {
  test('dashboard and store reads use the scoped client contract', () {
    for (final path in [
      'admin/home/page/data',
      'online-store/dashboard',
      'online-store/listings',
      'online-store/listings/7/media',
      'online-store/categories/3',
      'online-store/accounts',
      'online-store/settings',
    ]) {
      expect(PlatformRuntime.allowedRequest('GET', path), isTrue,
          reason: path);
      expect(PlatformRuntime.allowedRequest('POST', path), isFalse,
          reason: 'A read route must not grant a write: $path');
    }
    for (final path in [
      'online-store/not-a-resource',
      'online-store/listings/0',
      'online-store/categories/../settings',
      'online-store/products/3/store-readiness/extra',
    ]) {
      expect(PlatformRuntime.allowedRequest('GET', path), isFalse,
          reason: path);
    }
  });
}
