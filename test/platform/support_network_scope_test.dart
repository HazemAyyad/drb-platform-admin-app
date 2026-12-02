import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/platform_network_guard.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'package:doctorbike/core/services/scoped_support_realtime.dart';

void main() {
  tearDown(() {
    PlatformRuntime.invalidate();
    PlatformRuntime.environment = null;
  });

  test(
      'support transport admits only audited methods and private socket of the active lease',
      () {
    PlatformRuntime.environment =
        PlatformEnvironment('https://platform.example/');
    final lease = TenantLease(
        storeId: 'shop-a',
        accountId: 'owner',
        token: 'unused',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        epoch: PlatformRuntime.epoch);
    PlatformRuntime.lease = lease;
    final proxy = PlatformNetworkGuard.proxyFor(lease);
    expect(
        proxy(Uri.parse(
            'https://platform.example/api/platform-support/conversations/5')),
        'DIRECT');
    expect(
        PlatformRuntime.allowedRequest(
            'POST', 'platform-support/conversations/5/messages'),
        isTrue);
    for (final path in [
      'support/conversations',
      'platform-support/conversations/../5',
      'platform-support/conversations/5/images'
    ]) {
      expect(PlatformRuntime.allowedRequest('POST', path), isFalse);
    }
    for (final suffix in ['typing', 'presence', 'messages/3/reaction']) {
      expect(
          PlatformRuntime.allowedRequest(
              'POST', 'platform-support/conversations/5/$suffix'),
          isTrue);
    }
    final socket = ScopedSupportRealtime.socketUri({
      'key': 'approvedkey',
      'cluster': 'ap2',
      'channel':
          'private-rp-v1-staging-shop-a-admin-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    }, 'shop-a', 'admin');
    expect(socket.port, 443);
    expect(() => proxy(socket), throwsA(isA<SocketException>()));
    PlatformRuntime.approveRealtimeSocket(lease, socket);
    expect(proxy(socket), 'DIRECT');
    // Dart's WebSocket implementation forwards this HTTPS URI to HttpClient.
    expect(proxy(socket.replace(scheme: 'https', port: socket.port)), 'DIRECT');
    expect(() => proxy(Uri.parse('https://ws-ap2.pusher.com/app/otherkey')),
        throwsA(isA<SocketException>()));
    PlatformRuntime.invalidate();
    expect(() => proxy(socket), throwsA(isA<SocketException>()));
  });
}
