import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/tenant_scope.dart';

void main() {
  test(
      'sales bootstrap reads and explicit writes pass while admin mutations stay closed',
      () {
    for (final path in [
      'all/instant/sales',
      'all/profit/sales',
      'sales/daily-session/current',
      'sales/daily-closing/pending',
      'sales/cancellation/pending',
      'suspended/instant/sales/count',
      'ongoing/project',
      'all/products',
      'offer/packages/for-sale',
      'admin/users',
    ]) {
      expect(PlatformRuntime.allowedRequest('GET', path), isTrue, reason: path);
      expect(PlatformRuntime.allowedRequest('POST', path), isFalse,
          reason: path);
    }
    for (final path in [
      'create/instant/sale',
      'cancel/profit/sale',
      'sales/daily-session/open'
    ]) {
      expect(PlatformRuntime.allowedRequest('POST', path), isTrue);
    }
    expect(PlatformRuntime.allowedRequest('GET', 'all/products/../users'),
        isFalse);
    expect(PlatformRuntime.allowedRequest('GET', 'admin/users/1/sections'),
        isFalse);
  });
}
