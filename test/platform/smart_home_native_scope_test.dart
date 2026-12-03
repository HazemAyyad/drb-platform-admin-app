import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/features/smart_home/data/smart_home_native_service.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/tenant_scope.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dr_bike/smart_home');
  final calls = <MethodCall>[];
  TenantLease activate(String store) {
    PlatformRuntime.invalidate();
    return PlatformRuntime.lease = TenantLease(
        storeId: store,
        accountId: 'owner',
        token: 'rtp_$store.secret',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        epoch: PlatformRuntime.epoch);
  }

  Future<SmartHomeNativeDeviceResult> command(SmartHomeNativeService service) =>
      service.publishDps(
          tuyaDeviceId: 'synthetic-device',
          dpId: '1',
          code: 'switch',
          type: 'bool',
          value: true);
  setUp(() {
    calls.clear();
    PlatformRuntime.environment =
        PlatformEnvironment('https://platform.example/');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'loginWithUid') {
        return {'success': true, 'uid': 'sdk-${call.arguments['uid']}'};
      }
      if (call.method == 'logout' || call.method == 'stopPairing') return true;
      return {'success': true};
    });
  });
  tearDown(() async {
    await SmartHomeNativeService.clearSelectedStore();
    PlatformRuntime.invalidate();
    PlatformRuntime.environment = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test('native controls require this service lease and its SDK login',
      () async {
    activate('a');
    final first = SmartHomeNativeService();
    expect((await command(first)).success, isFalse);
    expect(calls.where((call) => call.method == 'publishDps'), isEmpty);
    expect(
        (await first.loginWithUid(
                countryCode: '970', uid: 'a', password: 'synthetic'))
            .success,
        isTrue);
    expect((await command(first)).success, isTrue);
    expect(calls.last.arguments['platformExpectedSdkUid'], 'sdk-a');
    activate('b');
    final count = calls.length;
    expect((await command(first)).success, isFalse);
    expect(calls.length, count);
    final second = SmartHomeNativeService();
    expect((await command(second)).success, isFalse);
    expect(
        (await second.loginWithUid(
                countryCode: '970', uid: 'b', password: 'synthetic'))
            .success,
        isTrue);
    await SmartHomeNativeService.clearSelectedStore();
    expect(calls.last.arguments['clearWidgets'], isTrue);
    expect((await command(second)).success, isFalse);
  });
  test('a late previous-shop login cannot authorize the next shop', () async {
    final reply = Completer<Map<String, dynamic>>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'loginWithUid' && call.arguments['uid'] == 'a') {
        return reply.future;
      }
      if (call.method == 'loginWithUid') {
        return {'success': true, 'uid': 'sdk-b'};
      }
      return true;
    });
    activate('a');
    final first = SmartHomeNativeService();
    final oldLogin =
        first.loginWithUid(countryCode: '970', uid: 'a', password: 'synthetic');
    await Future<void>.delayed(Duration.zero);
    activate('b');
    final second = SmartHomeNativeService();
    final newLogin = second.loginWithUid(
        countryCode: '970', uid: 'b', password: 'synthetic');
    reply.complete({'success': true, 'uid': 'sdk-a'});
    expect((await oldLogin).success, isFalse);
    expect((await newLogin).success, isTrue);
    expect(
        calls
            .where((call) => call.method == 'loginWithUid')
            .map((call) => call.arguments['uid']),
        ['a', 'b']);
  });
}
