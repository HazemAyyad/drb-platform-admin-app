import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/employee_presence_binding.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'package:doctorbike/platform/attendance_qr_preview.dart';
import 'employee_workspace_test.dart' show EmployeeFixture;

void main() {
  late EmployeeFixture fixture;
  setUp(() => fixture = EmployeeFixture());
  tearDown(() => fixture.dispose());

  test('native presence uses only the captured employee lease and its deadline',
      () async {
    expect(EmployeePresenceBinding.capture(), isNull);
    await fixture.login();
    final binding = EmployeePresenceBinding.capture()!;
    expect(binding.arguments['token'], PlatformRuntime.lease!.token);
    expect(binding.arguments['storeId'], PlatformRuntime.lease!.storeId);
    expect(binding.arguments['accountId'], PlatformRuntime.lease!.accountId);
    expect(binding.arguments['expiresAt'],
        PlatformRuntime.lease!.expiresAt.millisecondsSinceEpoch);
    expect(binding.arguments['baseUrl'], fixture.session.environment.api);
    expect(
        () => binding.arguments['storeId'] = 'another', throwsUnsupportedError);
    await fixture.session.logout();
    expect(binding.current, isFalse);
    expect(EmployeePresenceBinding.capture(), isNull);
  });

  test('support or a non-employee profile never starts native presence',
      () async {
    await fixture.login();
    (PlatformRuntime.userPayload!['user'] as Map)['type'] = 'admin';
    expect(EmployeePresenceBinding.capture(), isNull);
    (PlatformRuntime.userPayload!['user'] as Map)['type'] = 'employee';
    PlatformRuntime.lease!.support = {'id': 'support'};
    expect(EmployeePresenceBinding.capture(), isNull);
  });

  test('QR preview produces a local printable PNG with a white quiet zone',
      () async {
    final bytes = await attendanceQrPng(
        'rp:11111111-1111-4111-8111-111111111111:synthetic-code');
    expect(bytes.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, 1024);
    expect(frame.image.height, 1024);
    final rgba =
        await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    expect(rgba!.buffer.asUint8List().take(4), [255, 255, 255, 255]);
    frame.image.dispose();
    codec.dispose();
  });
}
