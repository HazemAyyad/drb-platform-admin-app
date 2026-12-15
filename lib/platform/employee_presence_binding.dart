import 'employee_attendance_scope.dart';
import 'tenant_scope.dart';

class EmployeePresenceBinding {
  EmployeePresenceBinding._(this.scope, Map<String, Object> values)
      : arguments = Map.unmodifiable(values);
  final EmployeeAttendanceScope scope;
  final Map<String, Object> arguments;
  bool get current => scope.current;

  static EmployeePresenceBinding? capture() {
    try {
      final scope = EmployeeAttendanceScope.capture();
      final lease = scope.lease;
      if (!scope.platform ||
          lease == null ||
          lease.support != null ||
          lease.employeeView != null) {
        return null;
      }
      return EmployeePresenceBinding._(scope, {
        'baseUrl': PlatformRuntime.environment!.api,
        'token': lease.token,
        'storeId': lease.storeId,
        'accountId': lease.accountId,
        'expiresAt': lease.expiresAt.toUtc().millisecondsSinceEpoch,
      });
    } catch (_) {
      return null;
    }
  }
}
