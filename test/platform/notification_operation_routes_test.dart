import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/employee_operation_requests.dart';
import 'package:doctorbike/platform/notification_operation_routes.dart';

void main() {
  test('app settings writes receive an operation identity', () {
    final operations = EmployeeOperationRequests();
    final first = operations.prepare(
        RequestOptions(
            method: 'PUT',
            data: {'inventory_costing_method': 'moving_average'}),
        'app/settings');
    final retry = operations.prepare(
        RequestOptions(
            method: 'PUT',
            data: {'inventory_costing_method': 'moving_average'}),
        'app/settings');
    expect(first, isNotNull);
    expect(retry, first);
  });
  test(
      'sound downloads remain reads and policy writes retain operation identity',
      () {
    final operations = EmployeeOperationRequests();
    expect(
        NotificationOperationRoutes.allows(
            'GET', 'admin/notification-sounds/2/file'),
        isTrue);
    expect(
        operations.prepare(
            RequestOptions(method: 'GET'), 'admin/notification-sounds/2/file'),
        isNull);
    final first = operations.prepare(
        RequestOptions(method: 'PUT', data: {'priority': 'low'}),
        'admin/notification-policies/support_message');
    final retry = operations.prepare(
        RequestOptions(method: 'PUT', data: {'priority': 'low'}),
        'admin/notification-policies/support_message');
    expect(first, isNotNull);
    expect(retry, first);
    for (final path in [
      'admin/notification-sounds/../2/file',
      'admin/notification-sounds/0/file',
      'admin/notification-policies/../../other',
      'admin/device-token'
    ]) {
      expect(NotificationOperationRoutes.allows('PUT', path), isFalse);
      expect(NotificationOperationRoutes.allows('GET', path), isFalse);
    }
  });
}
