import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/core/databases/api/dio_consumer.dart';
import 'package:doctorbike/platform/employee_operation_requests.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'employee_workspace_test.dart' show EmployeeFixture;
import 'platform_session_test.dart' show FixtureAdapter;

class OperationsFixture extends EmployeeFixture {
  bool timeoutOnce = false;
  Completer<void>? operationHold;
  @override
  Future<Map<String, dynamic>> handle(RequestOptions request) async {
    if (request.uri.path == '/api/employee/add/loan/order' ||
        request.uri.path == '/api/employee/task/start') {
      if (timeoutOnce) {
        timeoutOnce = false;
        throw DioException(
            requestOptions: request, type: DioExceptionType.receiveTimeout);
      }
      await operationHold?.future;
      return {'status': 'success'};
    }
    if (request.uri.path == '/api/employee/orders' ||
        request.uri.path == '/api/employee/task/timeline') {
      return {'status': 'success', 'orders': [], 'timeline': []};
    }
    return super.handle(request);
  }

  DioConsumer client() =>
      DioConsumer(dio: Dio()..httpClientAdapter = FixtureAdapter(this));
}

void main() {
  late OperationsFixture fixture;
  setUp(() => fixture = OperationsFixture());
  tearDown(() {
    if (fixture.operationHold != null && !fixture.operationHold!.isCompleted) {
      fixture.operationHold!.complete();
    }
    fixture.dispose();
  });

  test(
      'a lost write keeps its key across rebuilt consumers; confirmed writes start a new operation',
      () async {
    await fixture.login();
    fixture.timeoutOnce = true;
    await expectLater(
        fixture
            .client()
            .post('employee/add/loan/order', data: {'loan_value': 100}),
        throwsA(anything));
    final lost = fixture.requests.last.headers['X-Operation-ID'];
    expect(lost, isA<String>());
    await fixture
        .client()
        .post('employee/add/loan/order', data: {'loan_value': 100});
    expect(fixture.requests.last.headers['X-Operation-ID'], lost);
    await fixture
        .client()
        .post('employee/add/loan/order', data: {'loan_value': 100});
    expect(fixture.requests.last.headers['X-Operation-ID'], isNot(lost));
    expect(fixture.requests.last.headers['X-Store-ID'], 'b');
  });

  test(
      'read operations have no write key and a late action cannot paint after logout',
      () async {
    await fixture.login();
    final client = fixture.client();
    await client.get('employee/orders');
    expect(
        fixture.requests.last.headers.containsKey('X-Operation-ID'), isFalse);
    await client.post('employee/task/timeline', data: {'employee_task_id': 1});
    expect(
        fixture.requests.last.headers.containsKey('X-Operation-ID'), isFalse);
    fixture.operationHold = Completer<void>();
    final pending =
        client.post('employee/task/start', data: {'employee_task_id': 1});
    final rejected = expectLater(pending, throwsA(anything));
    await Future<void>.delayed(Duration.zero);
    final oldPool = EmployeeOperationRequests.current;
    await fixture.session.logout();
    fixture.operationHold!.complete();
    await rejected;
    expect(PlatformRuntime.lease, isNull);
    expect(identical(oldPool, EmployeeOperationRequests.current), isFalse);
  });

  test(
      'caller header substitution and map insertion order cannot fork the logical write',
      () async {
    await fixture.login();
    fixture.timeoutOnce = true;
    await expectLater(
        fixture.client().post('employee/task/start',
            data: {'employee_task_id': 1, 'employee_notes': 'same'},
            options: Options(headers: {'x-operation-id': 'caller-key'})),
        throwsA(anything));
    final id = fixture.requests.last.headers['X-Operation-ID'];
    expect(id, isNot('caller-key'));
    await fixture.client().post('employee/task/start',
        data: {'employee_notes': 'same', 'employee_task_id': 1});
    expect(fixture.requests.last.headers['X-Operation-ID'], id);
  });

  test(
      'dynamic self routes admit only audited actions and positive bounded IDs',
      () {
    for (final route in [
      'GET employee/payroll/receipts/1',
      'POST employee/payroll/receipts/1/acknowledge',
      'POST employee/payroll/receipts/2/dispute',
      'PATCH employee/signatures/2',
      'DELETE employee/signatures/2',
      'POST employee/notifications/4/read'
    ]) {
      final space = route.indexOf(' ');
      expect(
          EmployeeOperationRequests.allows(
              route.substring(0, space), route.substring(space + 1)),
          isTrue);
    }
    for (final route in [
      'POST employee/payroll/receipts/1/pay',
      'PATCH employee/signatures/0',
      'DELETE employee/signatures/../2',
      'POST employee/notifications/1/read/extra',
      'POST employee/notifications/abc/read'
    ]) {
      final space = route.indexOf(' ');
      expect(
          EmployeeOperationRequests.allows(
              route.substring(0, space), route.substring(space + 1)),
          isFalse);
    }
  });

  test('management reads do not allocate operation keys and payroll writes do',
      () async {
    await fixture.login();
    final pool = EmployeeOperationRequests.current;
    expect(
        pool.prepare(
            RequestOptions(path: 'payroll/preview', method: 'POST', data: {
              'month': '2026-11',
              'employee_ids': [1]
            }),
            'payroll/preview'),
        isNull);
    final pay = RequestOptions(path: 'payroll/pay', method: 'POST', data: {
      'month': '2026-11',
      'box_id': 1,
      'items': [
        {'employee_id': 1, 'amount_paid': 60}
      ]
    });
    final id = pool.prepare(pay, 'payroll/pay');
    expect(id, isA<String>());
    expect(pool.prepare(pay, 'payroll/pay'), id);
    pool.complete(pay);
    expect(pool.prepare(pay, 'payroll/pay'), isNot(id));
    for (final route in [
      'POST employee/tasks/clear',
      'POST create/employee/as-admin',
      'POST employee/change-password/other',
      'POST employees/0/advances',
      'GET payroll/periods/../1'
    ]) {
      final split = route.indexOf(' ');
      expect(
          EmployeeOperationRequests.allows(
              route.substring(0, split), route.substring(split + 1)),
          isFalse);
    }
  });

  test('reminders and suggestions admit only bounded audited contracts',
      () async {
    await fixture.login();
    for (final route in [
      'GET employee/reminders',
      'GET employee/suggestions',
      'POST employee/suggestions',
      'POST employee/reminders/1/done',
      'POST employee/reminders/2/snooze',
      'PUT employee/suggestions/1',
      'DELETE employee/suggestions/1',
      'GET employee-reminders',
      'POST employee-reminders',
      'PUT employee-reminders/1',
      'DELETE employee-reminders/1',
      'GET employee-reminders/1/history',
      'GET admin/employee-suggestions',
      'PUT admin/employee-suggestions/1'
    ]) {
      final split = route.indexOf(' ');
      expect(
          EmployeeOperationRequests.allows(
              route.substring(0, split), route.substring(split + 1)),
          isTrue);
    }
    for (final route in [
      'PUT employee/reminders/1',
      'POST employee/reminders/0/done',
      'POST employee/reminders/1/done/extra',
      'PUT employee/suggestions/../1',
      'DELETE admin/employee-suggestions/1',
      'GET employee-reminders/0/history'
    ]) {
      final split = route.indexOf(' ');
      expect(
          EmployeeOperationRequests.allows(
              route.substring(0, split), route.substring(split + 1)),
          isFalse);
    }
    final pool = EmployeeOperationRequests.current;
    expect(
        pool.prepare(
            RequestOptions(path: 'employee-reminders/1/history', method: 'GET'),
            'employee-reminders/1/history'),
        isNull);
    final request = RequestOptions(
        path: 'employee/suggestions',
        method: 'POST',
        data: {'message': 'Idea'});
    final nonce = pool.prepare(request, 'employee/suggestions');
    expect(nonce, isA<String>());
    expect(pool.prepare(request, 'employee/suggestions'), nonce);
    pool.complete(request);
    expect(pool.prepare(request, 'employee/suggestions'), isNot(nonce));
  });
}
