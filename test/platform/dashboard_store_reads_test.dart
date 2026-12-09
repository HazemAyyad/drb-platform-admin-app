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
      expect(PlatformRuntime.allowedRequest('GET', path), isTrue, reason: path);
      if (path != 'online-store/listings') {
        expect(PlatformRuntime.allowedRequest('POST', path), isFalse,
            reason: 'A read route must not grant a write: $path');
      }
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

  test('product preparation allows only the scoped listing operations', () {
    for (final (method, path) in [
      ('POST', 'online-store/listings'),
      ('PATCH', 'online-store/listings/7'),
      ('POST', 'online-store/listings/7/transition'),
      ('POST', 'online-store/listings/7/media/initialize'),
      ('PUT', 'online-store/listings/7/media'),
      ('PUT', 'online-store/categories/3/listings'),
    ]) {
      expect(PlatformRuntime.allowedRequest(method, path), isTrue,
          reason: '$method $path');
    }
    for (final (method, path) in [
      ('PATCH', 'online-store/listings/0'),
      ('DELETE', 'online-store/listings/7'),
      ('POST', 'online-store/listings/7/transition/extra'),
      ('PUT', 'online-store/categories/3'),
    ]) {
      expect(PlatformRuntime.allowedRequest(method, path), isFalse,
          reason: '$method $path');
    }
  });
}
