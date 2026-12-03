import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/platform_network_guard.dart';
import 'package:doctorbike/platform/tenant_scope.dart';

void main() {
  TenantLease activate(String store, String session) {
    final lease = TenantLease(
        storeId: store,
        accountId: 'employee',
        token: 'rtp_$session.secret',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        epoch: PlatformRuntime.epoch);
    PlatformRuntime.lease = lease;
    return lease;
  }

  Uri media(String store, String session,
          [String path = 'EmployeeTasksImages/proof.png']) =>
      Uri.parse(
          'https://platform.example/api/platform-media/$store/$session/$path?expires=123&signature=signed');
  setUp(() => PlatformRuntime.environment =
      PlatformEnvironment('https://platform.example/'));
  tearDown(() {
    PlatformRuntime.invalidate();
    PlatformRuntime.environment = null;
  });

  test('person and note capabilities retain the selected store and session',
      () {
    activate('a', 'session-a');
    final signature = List.filled(64, 'a').join();
    for (final resource in [
      'customerImages/ID/proof.png',
      'sellerImages/License/proof.png',
      'NoteAttachments/private.pdf',
      'SpecialTasksAdminImages/private.png',
      'SpecialTasksAudio/private.mp3',
      'EmployeePointsEvidence/private.png',
      'SocialMessages/private.png',
      'MetaRemote/private.media',
      'SupSpecialTasksAdminImages/private.png'
    ]) {
      final path = 'platform-media/a/session-a/1900000000/$signature/$resource';
      expect(PlatformRuntime.ownsPrivateMediaPath(path), isTrue);
      expect(
          PlatformRuntime.ownsPrivateMediaPath(path.replaceFirst('/a/', '/b/')),
          isFalse);
      expect(
          PlatformRuntime.ownsPrivateMediaPath(
              path.replaceFirst('session-a', 'other-session')),
          isFalse);
    }
  });

  test(
      'a shared image client follows current signed media without reopening old sessions',
      () {
    final first = activate('a', 'session-a');
    final shared = PlatformNetworkGuard.connectionProxyFor(first);
    final captured = PlatformNetworkGuard.proxyFor(first);
    expect(shared(media('a', 'session-a')), 'DIRECT');
    PlatformRuntime.invalidate();
    activate('b', 'session-b');
    expect(shared(media('b', 'session-b')), 'DIRECT');
    expect(
        () => shared(media('a', 'session-a')), throwsA(isA<SocketException>()));
    expect(() => captured(media('b', 'session-b')),
        throwsA(isA<SocketException>()));
    expect(() => shared(media('b', 'old-session')),
        throwsA(isA<SocketException>()));
    expect(
        () => shared(media('b', 'session-b').replace(host: 'legacy.example')),
        throwsA(isA<SocketException>()));
    PlatformRuntime.invalidate();
    expect(
        () => shared(media('b', 'session-b')), throwsA(isA<SocketException>()));
  });

  test(
      'path capabilities survive absent query strings and retain session isolation',
      () {
    activate('a', 'session-a');
    final signature = List.filled(64, 'a').join();
    final path =
        'platform-media/a/session-a/1900000000/$signature/EmployeeTasksImages/proof.png';
    expect(PlatformRuntime.ownsPrivateMediaPath(path), isTrue);
    expect(
        PlatformRuntime.ownsPrivateMediaPath(
            path.replaceFirst('session-a', 'session-b')),
        isFalse);
    expect(
        PlatformRuntime.ownsPrivateMediaPath(
            path.replaceFirst(signature, 'bad')),
        isFalse);
    expect(
        PlatformRuntime.ownsPrivateMediaPath(
            path.replaceFirst('1900000000', 'bad')),
        isFalse);
    expect(
        PlatformRuntime.ownsPrivateMediaPath(
            path.replaceFirst('proof.png', '../proof.png')),
        isFalse);
    final shared =
        PlatformNetworkGuard.connectionProxyFor(PlatformRuntime.lease);
    expect(shared(Uri.parse('https://platform.example/api/$path')), 'DIRECT');
    PlatformRuntime.invalidate();
    activate('b', 'session-b');
    expect(() => shared(Uri.parse('https://platform.example/api/$path')),
        throwsA(isA<SocketException>()));
  });

  test(
      'legacy filenames with interior spaces remain private to their store and session',
      () {
    activate('a', 'session-a');
    final signature = List.filled(64, 'a').join();
    final path =
        'platform-media/a/session-a/1900000000/$signature/AdminEmployeeTasksImages/proof old ٢٠٢٦ copy.mp4';
    expect(PlatformRuntime.ownsPrivateMediaPath(path), isTrue);
    final shared =
        PlatformNetworkGuard.connectionProxyFor(PlatformRuntime.lease);
    expect(shared(Uri.parse('https://platform.example/api/$path')), 'DIRECT');
    for (final name in [
      ' leading.mp4',
      'trailing.mp4 ',
      '../proof.mp4',
      'proof%2fsecret.mp4',
      'bad\nname.mp4',
      'proof\u202E.mp4'
    ]) {
      expect(
          PlatformRuntime.ownsPrivateMediaPath(
              path.replaceFirst('proof old ٢٠٢٦ copy.mp4', name)),
          isFalse);
    }
    PlatformRuntime.invalidate();
    activate('b', 'session-b');
    expect(() => shared(Uri.parse('https://platform.example/api/$path')),
        throwsA(isA<SocketException>()));
  });

  test(
      'media transport rejects mutation, traversal, extra folders and token-less leases',
      () {
    activate('a', 'session-a');
    const prefix = 'platform-media/a/session-a/';
    expect(
        PlatformRuntime.allowedRequest(
            'GET', '${prefix}EmployeeSubTasks/EmployeeImages/proof.png'),
        isTrue);
    expect(
        PlatformRuntime.allowedRequest(
            'POST', '${prefix}EmployeeTasksImages/proof.png'),
        isFalse);
    for (final path in [
      'EmployeeTasksImages/../proof.png',
      'Other/proof.png',
      'EmployeeTasksImages/.',
      'EmployeeTasksImages/%2e%2e'
    ]) {
      expect(PlatformRuntime.ownsPrivateMediaPath('$prefix$path'), isFalse);
    }
    PlatformRuntime.lease = TenantLease(
        storeId: 'a',
        accountId: 'employee',
        token: '',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        epoch: PlatformRuntime.epoch);
    expect(
        PlatformRuntime.ownsPrivateMediaPath(
            '${prefix}EmployeeTasksImages/proof.png'),
        isFalse);
  });

  test('imported assets keep their current store and session boundary', () {
    activate('a', 'session-a');
    final name = '${List.filled(64, 'a').join()}.png';
    final uri = media('a', 'session-a', 'ImportedAssets/$name');
    final shared =
        PlatformNetworkGuard.connectionProxyFor(PlatformRuntime.lease);
    expect(shared(uri), 'DIRECT');
    expect(() => shared(uri.replace(host: 'dr-bike.shop')),
        throwsA(isA<SocketException>()));
    PlatformRuntime.invalidate();
    activate('b', 'session-b');
    expect(() => shared(uri), throwsA(isA<SocketException>()));
    expect(shared(media('b', 'session-b', 'ImportedAssets/$name')), 'DIRECT');
  });

  test('customer chat image capabilities stay within the current staff lease',
      () {
    activate('a', 'session-a');
    const name = '11111111-1111-4111-8111-111111111111.png';
    final uri = media('a', 'session-a', 'CustomerSupportImages/$name');
    final shared =
        PlatformNetworkGuard.connectionProxyFor(PlatformRuntime.lease);
    expect(shared(uri), 'DIRECT');
    expect(() => shared(media('b', 'session-a', 'CustomerSupportImages/$name')),
        throwsA(isA<SocketException>()));
    PlatformRuntime.invalidate();
    activate('b', 'session-b');
    expect(() => shared(uri), throwsA(isA<SocketException>()));
  });
}
