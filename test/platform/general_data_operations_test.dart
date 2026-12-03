import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/employee_operation_requests.dart';
import 'package:doctorbike/platform/general_data_operation_routes.dart';

void main() {
  test('special task detail reads never create pending mutations', () {
    final journal = EmployeeOperationRequests();
    final request =
        RequestOptions(method: 'POST', data: {'special_task_id': 7});
    expect(journal.prepare(request, 'show/special/task'), isNull);
    expect(request.extra, isEmpty);
    expect(
        journal.prepare(RequestOptions(method: 'POST', data: {'box_id': 7}),
            'box/logs/report'),
        isNull);
  });

  test('bank, task and preference writes keep one identity until completion',
      () {
    for (final route in [
      ('POST', 'banks'),
      ('PUT', 'banks/7'),
      ('DELETE', 'banks/7'),
      ('POST', 'restore/special/task'),
      ('PUT', 'sales/settings'),
      ('POST', 'employees/7/points/add'),
      ('POST', 'employees/7/points/deduct'),
      ('PUT', 'employee-reward-rules/7'),
      ('PUT', 'admin/employees/7/attendance/day'),
      ('POST', 'employee/attendance/overtime-requests/7/approve'),
      ('POST', 'add/deposit'),
      ('POST', 'smart-home/devices/7/control-log'),
      ('PUT', 'smart-home/devices/7/permissions'),
    ]) {
      final journal = EmployeeOperationRequests();
      final first = RequestOptions(method: route.$1, data: {'value': 7});
      final retry = RequestOptions(method: route.$1, data: {'value': 7});
      final id = journal.prepare(first, route.$2);
      expect(id, isNotNull);
      expect(journal.prepare(retry, route.$2), id);
      journal.complete(first);
      expect(
          journal.prepare(
              RequestOptions(method: route.$1, data: {'value': 7}), route.$2),
          isNot(id));
    }
    for (final id in ['0', '-1', '../7', '7/extra', '99999999999999999999']) {
      expect(GeneralDataOperationRoutes.allows('PUT', 'banks/$id'), isFalse);
    }
  });
}
