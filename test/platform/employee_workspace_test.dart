import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/core/databases/api/dio_consumer.dart';
import 'package:doctorbike/features/employee/employee_dashbord/data/datasources/employee_dashbord_datasource.dart';
import 'package:doctorbike/platform/platform_session.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'platform_session_test.dart' show PlatformFixture, FixtureAdapter;

class EmployeeFixture extends PlatformFixture {
  bool wrongRole = false;
  bool wrongHome = false;
  Completer<void>? homeHold;

  @override
  Future<Map<String, dynamic>> handle(RequestOptions request) async {
    if (request.uri.path == '/api/platform/stores') {
      return {
        'stores': [
          {
            'id': 'b',
            'name': 'Doctor Bike',
            'role': 'employee',
            'status': 'active',
            'available': true
          }
        ]
      };
    }
    if (request.uri.path == '/api/employee/home/data') {
      await homeHold?.future;
      return {
        'status': 'success',
        'employee_details': {
          'id': 7,
          'user_id': wrongHome ? 99 : 1,
          'salary': 2000,
          'debts': 10,
          'points': 11,
          'user': {'id': 1, 'name': 'Existing employee'},
          'tasks': [],
          'permissions': [
            {'id': 7, 'name': 'Stock'}
          ],
          'weekly_days_off': ['friday'],
          'today_tasks_summary': {
            'total': 0,
            'completed': 0,
            'progress_percent': 0
          },
        }
      };
    }
    final data = await super.handle(request);
    if (request.uri.path == '/api/me') {
      (data['user'] as Map)['employee'] = {'id': 7, 'user_id': 1};
    }
    if (wrongRole && request.uri.path == '/api/me') {
      (data['user'] as Map)['type'] = 'admin';
    }
    return data;
  }

  EmployeeDashbordDatasource datasource() => EmployeeDashbordDatasource(
      api: DioConsumer(dio: Dio()..httpClientAdapter = FixtureAdapter(this)));
}

void main() {
  late EmployeeFixture fixture;
  setUp(() => fixture = EmployeeFixture());
  tearDown(() {
    if (fixture.homeHold != null && !fixture.homeHold!.isCompleted) {
      fixture.homeHold!.complete();
    }
    fixture.dispose();
  });

  test(
      'one-store employee opens the existing employee identity without a shop picker',
      () async {
    await fixture.login();
    expect(fixture.session.stage, PlatformStage.active);
    expect(fixture.session.selected!.role, 'employee');
    expect(fixture.session.localUser!['user']['type'], 'employee');
    expect(PlatformRuntime.canEditBranding, isFalse);
    final details = await fixture.datasource().getEmployeeData();
    expect(details.id, 7);
    expect(details.salary, '2000');
    expect(details.points, '11');
    final request = fixture.requests.last;
    expect(request.headers['X-Store-ID'], 'b');
    expect(request.headers['Authorization'], 'Bearer rtp_b.secret');
  });

  test(
      'a role mismatch closes the workspace before an admin interface can render',
      () async {
    fixture.wrongRole = true;
    await fixture.login();
    expect(fixture.session.stage, PlatformStage.unavailable);
    expect(fixture.session.localUser, isNull);
    expect(PlatformRuntime.lease, isNull);
  });

  test(
      'logout cancels a late employee home response and clears its permissions',
      () async {
    await fixture.login();
    fixture.homeHold = Completer<void>();
    final pending = fixture.datasource().getEmployeeData();
    final rejected = expectLater(pending, throwsA(anything));
    await Future<void>.delayed(Duration.zero);
    await fixture.session.logout();
    fixture.homeHold!.complete();
    await rejected;
    expect(PlatformRuntime.userPayload, isNull);
    expect(fixture.session.localUser, isNull);
  });

  test(
      'a different employee payload is rejected instead of painting into the home screen',
      () async {
    await fixture.login();
    fixture.wrongHome = true;
    await expectLater(
        fixture.datasource().getEmployeeData(), throwsA(anything));
    expect(fixture.session.localUser!['user']['id'], 1);
  });

  test(
      'the home slice does not admit unaudited employee actions or native attendance',
      () {
    expect(PlatformRuntime.allowedRequest('GET', 'employee/home/data'), isTrue);
    expect(
        PlatformRuntime.allowedRequest('GET', 'admin/ui-preferences'), isTrue);
    expect(
        PlatformRuntime.allowedRequest('PUT', 'admin/ui-preferences'), isTrue);
    for (final path in [
      'qr-scan',
      'employee/wifi-presence',
      'employee/task/submit',
      'employee/add/loan/order'
    ]) {
      expect(PlatformRuntime.allowedRequest('POST', path), isFalse);
    }
  });
}
