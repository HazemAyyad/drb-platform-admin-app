import 'dart:async';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:doctorbike/core/errors/failure.dart';
import 'package:doctorbike/core/databases/api/dio_consumer.dart';
import 'package:doctorbike/features/employee/scan_qrcode/data/datasources/scan_qrcode_datasource.dart';
import 'package:doctorbike/features/employee/scan_qrcode/data/models/qr_scan_result.dart';
import 'package:doctorbike/features/employee/scan_qrcode/domain/usecases/qr_scan_usecase.dart';
import 'package:doctorbike/features/employee/scan_qrcode/presentation/controllers/qrcode_controller.dart';
import 'package:doctorbike/features/employee/employee_dashbord/presentation/controllers/employee_dashbord_controller.dart';
import 'package:doctorbike/features/employee/employee_dashbord/domain/repositories/employee_dashbord_repository.dart';
import 'package:doctorbike/features/employee/employee_dashbord/domain/usecases/get_my_attendance_history_usecase.dart';
import 'package:doctorbike/features/employee/employee_dashbord/presentation/controllers/my_attendance_history_controller.dart';
import 'package:doctorbike/features/admin/employee_section/data/models/employee_attendance_history_model.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'employee_workspace_test.dart' show EmployeeFixture;
import 'platform_session_test.dart' show FixtureAdapter;

class AttendanceFixture extends EmployeeFixture {
  bool wrongEmployee = false;
  bool wrongRequest = false;
  bool timeoutOnce = false;
  bool invalidQr = false;
  Completer<void>? attendanceHold;

  @override
  Future<Map<String, dynamic>> handle(RequestOptions request) async {
    if (request.uri.path == '/api/employee/my/attendance/history') {
      await attendanceHold?.future;
      return {
        'status': 'success',
        'employee': {'id': wrongEmployee ? 99 : 7, 'name': 'My attendance'},
        'days': [],
        'monthly_summary': <String, dynamic>{},
      };
    }
    if (request.uri.path == '/api/qr-scan') {
      if (timeoutOnce) {
        timeoutOnce = false;
        throw DioException(
            requestOptions: request, type: DioExceptionType.receiveTimeout);
      }
      await attendanceHold?.future;
      if (invalidQr) return {'status': 'error', 'message': 'رمز غير صالح'};
      return {
        'status': 'success',
        'message': 'تم تسجيل الدوام',
        'scan': 'in',
        'employee_id': wrongEmployee ? 99 : 7,
        'user_id': 1,
        'request_id': wrongRequest
            ? 'unrelated-request'
            : (request.data as Map)['request_id'],
      };
    }
    return super.handle(request);
  }

  ScanQrCodeDatasource scanner() => ScanQrCodeDatasource(
      api: DioConsumer(dio: Dio()..httpClientAdapter = FixtureAdapter(this)));
}

class HeldHistoryRepository extends Fake implements EmployeeDashbordRepository {
  final pending = <Completer<EmployeeAttendanceHistoryResult>>[];

  @override
  Future<EmployeeAttendanceHistoryResult> getMyAttendanceHistory(
      {DateTime? fromDate, DateTime? toDate}) {
    final result = Completer<EmployeeAttendanceHistoryResult>();
    pending.add(result);
    return result.future;
  }
}

class SuccessfulScan extends Fake implements QrScanUsecase {
  @override
  Future<Either<Failure, QrScanResult>> call({required String qrData}) async =>
      Right(QrScanResult.fromJson(
          {'status': 'success', 'message': 'تم تسجيل الدوام', 'scan': 'in'}));
}

class AttendanceDashboardStub extends GetxController
    implements EmployeeDashbordController {
  @override
  Future<void> refreshTodayAttendance({bool silent = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

EmployeeAttendanceHistoryResult historyNamed(String name) =>
    EmployeeAttendanceHistoryResult.fromJson({
      'status': 'success',
      'employee': {'id': 7, 'name': name},
      'days': []
    });

void main() {
  late AttendanceFixture fixture;
  setUp(() => fixture = AttendanceFixture());
  tearDown(() {
    if (fixture.attendanceHold != null &&
        !fixture.attendanceHold!.isCompleted) {
      fixture.attendanceHold!.complete();
    }
    fixture.dispose();
  });

  test(
      'QR sends the active store and replay key, retaining it after a lost response only',
      () async {
    await fixture.login();
    final scanner = fixture.scanner();
    fixture.timeoutOnce = true;
    await expectLater(
        scanner.qrScan(qrData: 'same-shop-code'), throwsA(anything));
    final lost = fixture.requests.last.data as Map;
    expect(lost['request_id'], matches(RegExp(r'^[a-f0-9-]{36}$')));
    final retried = await scanner.qrScan(qrData: 'same-shop-code');
    expect(retried.scan, 'in');
    expect(
        (fixture.requests.last.data as Map)['request_id'], lost['request_id']);
    expect(fixture.requests.last.headers['X-Store-ID'], 'b');
    expect(
        fixture.requests.last.headers['Authorization'], 'Bearer rtp_b.secret');
    expect((fixture.requests.last.data as Map).containsKey('employee_id'),
        isFalse);
    await scanner.qrScan(qrData: 'same-shop-code');
    expect((fixture.requests.last.data as Map)['request_id'],
        isNot(lost['request_id']));
  });

  test(
      'QR rejects another employee or replay key and preserves the original invalid-QR result',
      () async {
    await fixture.login();
    final scanner = fixture.scanner();
    fixture.wrongEmployee = true;
    await expectLater(scanner.qrScan(qrData: 'code'), throwsA(anything));
    fixture.wrongEmployee = false;
    fixture.wrongRequest = true;
    await expectLater(scanner.qrScan(qrData: 'code'), throwsA(anything));
    fixture.wrongRequest = false;
    fixture.invalidQr = true;
    final result = await scanner.qrScan(qrData: 'code');
    expect(result.status, 'error');
    expect(result.message, 'رمز غير صالح');
  });

  test(
      'history validates the employee and sends the original date filter contract',
      () async {
    await fixture.login();
    final datasource = fixture.datasource();
    final result = await datasource.getMyAttendanceHistory(
        fromDate: DateTime(2026, 11, 1), toDate: DateTime(2026, 11, 29));
    expect(result.employee.id, '7');
    expect(fixture.requests.last.queryParameters,
        {'from_date': '2026-11-01', 'to_date': '2026-11-29'});
    fixture.wrongEmployee = true;
    await expectLater(datasource.getMyAttendanceHistory(), throwsA(anything));
  });

  for (final scan in [false, true]) {
    test('logout rejects a late ${scan ? 'QR' : 'history'} response', () async {
      await fixture.login();
      fixture.attendanceHold = Completer<void>();
      final pending = scan
          ? fixture.scanner().qrScan(qrData: 'code')
          : fixture.datasource().getMyAttendanceHistory();
      final rejected = expectLater(pending, throwsA(anything));
      await Future<void>.delayed(Duration.zero);
      await fixture.session.logout();
      fixture.attendanceHold!.complete();
      await rejected;
      expect(PlatformRuntime.lease, isNull);
    });
  }

  test(
      'a slow old range cannot overwrite a newer history selection or a logged-out screen',
      () async {
    await fixture.login();
    final repository = HeldHistoryRepository();
    final controller = MyAttendanceHistoryController(
        getMyAttendanceHistoryUsecase: GetMyAttendanceHistoryUsecase(
            employeeDashbordRepository: repository));
    final old = controller.load();
    final current = controller.load();
    repository.pending[1].complete(historyNamed('new range'));
    await current;
    repository.pending[0].complete(historyNamed('old range'));
    await old;
    expect(controller.result.value!.employee.name, 'new range');
    final stale = controller.load();
    await fixture.session.logout();
    repository.pending[2].complete(historyNamed('late after logout'));
    await stale;
    expect(controller.result.value!.employee.name, 'new range');
    controller.onDelete();
  });

  test(
      'only employee scan and own history are opened; Wi-Fi and administration stay closed',
      () {
    expect(PlatformRuntime.allowedRequest('POST', 'qr-scan'), isTrue);
    expect(
        PlatformRuntime.allowedRequest('GET', 'employee/my/attendance/history'),
        isTrue);
    for (final path in [
      'employee/wifi-presence',
      'employee/attendance/import-weekly-off-day',
      'admin/employees/1/attendance/manual-checkout'
    ]) {
      expect(PlatformRuntime.allowedRequest('POST', path), isFalse);
    }
  });

  testWidgets(
      'QR success remains visible after the scanner controller closes on return home',
      (tester) async {
    Get.testMode = true;
    addTearDown(() => Get.reset());
    await tester.runAsync(() => fixture.login());
    late QrCodeController scanner;
    await tester.pumpWidget(ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, child) => GetMaterialApp(
        home: const Scaffold(body: Text('Employee home')),
        getPages: [
          GetPage(
              name: '/scanner',
              page: () => const Scaffold(body: Text('Scanner')),
              binding: BindingsBuilder(() {
                scanner =
                    Get.put(QrCodeController(qrScanUsecase: SuccessfulScan()));
              }))
        ],
      ),
    ));
    Get.put<EmployeeDashbordController>(AttendanceDashboardStub(),
        permanent: true);
    Get.toNamed('/scanner');
    await tester.pumpAndSettle();
    scanner.scannedData.value =
        Barcode('synthetic-shop-code', BarcodeFormat.qrcode, null);
    final pending = scanner.qrScan();
    await tester.pump();
    // Dispose during the route transition, before delayed home feedback.
    Get.delete<QrCodeController>(force: true);
    await tester.pump(const Duration(milliseconds: 400));
    await pending;
    await tester.pump(const Duration(milliseconds: 150));
    expect(scanner.isClosed, isTrue);
    expect(find.text('Employee home'), findsOneWidget);
    expect(find.text('تم تسجيل الدوام'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    Get.reset();
  });
}
