import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:doctorbike/platform/check_operation_routes.dart';
import 'package:doctorbike/platform/employee_operation_requests.dart';

void main() {
  test('rule updates require a positive bounded ID and audited method', () {
    expect(CheckOperationRoutes.isWrite('PUT', 'check-notification-rules/12'),
        isTrue);
    expect(
        CheckOperationRoutes.isWrite('DELETE', 'check-notification-rules/12'),
        isTrue);
    for (final id in ['0', '-1', '../12', '12/extra', '99999999999999999999']) {
      expect(CheckOperationRoutes.allows('PUT', 'check-notification-rules/$id'),
          isFalse);
    }
    expect(CheckOperationRoutes.allows('GET', 'check-notification-rules/12'),
        isFalse);
  });

  test('shared check details are a read while cash movement is a write', () {
    expect(CheckOperationRoutes.isRead('POST', 'show/check'), isTrue);
    expect(
        EmployeeOperationRequests().prepare(
            // Client transport supplies its selected-store lease separately.
            RequestOptions(
                path: 'show/check',
                method: 'POST',
                data: {'incoming_check_id': 1}),
            'show/check'),
        isNull);
    expect(CheckOperationRoutes.isWrite('POST', 'cash/incoming/check/to/box'),
        isTrue);
  });
}
