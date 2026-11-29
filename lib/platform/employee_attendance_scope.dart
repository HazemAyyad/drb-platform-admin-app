import '../core/errors/error_model.dart';
import '../core/errors/expentions.dart';
import 'tenant_scope.dart';

/// Capture before awaiting: attendance can only update its original employee.
class EmployeeAttendanceScope {
  EmployeeAttendanceScope.capture()
      : platform = PlatformRuntime.installed,
        lease = PlatformRuntime.lease,
        userId = '${PlatformRuntime.userPayload?['user']?['id']}',
        employeeId =
            '${PlatformRuntime.userPayload?['user']?['employee']?['id']}' {
    if (platform &&
        (!current ||
            PlatformRuntime.userPayload?['user']?['type'] != 'employee' ||
            (int.tryParse(employeeId) ?? 0) < 1 ||
            (int.tryParse(userId) ?? 0) < 1)) {
      reject();
    }
  }

  final bool platform;
  final TenantLease? lease;
  final String userId;
  final String employeeId;

  bool get current => !platform || PlatformRuntime.valid(lease);

  Never reject() => throw ServerException(ErrorModel(
      errorMessage: 'تعذر مطابقة سجل الدوام مع الحساب الحالي.',
      status: 403,
      data: const {}));

  void validateHistory(dynamic data) {
    if (!platform) return;
    if (!current ||
        data is! Map ||
        data['status'] != 'success' ||
        data['employee'] is! Map ||
        '${data['employee']['id']}' != employeeId ||
        data['days'] is! List) {
      reject();
    }
  }

  void validateScan(dynamic data, String requestId) {
    if (!platform) return;
    if (!current ||
        data is! Map ||
        !const ['success', 'error'].contains(data['status'])) {
      reject();
    }
    if (data['status'] == 'success' &&
        ('${data['request_id']}' != requestId ||
            '${data['user_id']}' != userId ||
            '${data['employee_id']}' != employeeId ||
            !const ['in', 'out'].contains(data['scan']))) {
      reject();
    }
  }
}
