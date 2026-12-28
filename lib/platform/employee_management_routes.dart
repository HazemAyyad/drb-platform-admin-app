/// Audited admin/delegated employee contracts. Server permissions remain authoritative.
class EmployeeManagementRoutes {
  static const reads = <String>{
    'GET employee/attendance/weekly-off-import-candidates',
    'GET employee/attendance/overtime-requests',
    'GET employees/points/categories',
    'GET employee-points/employees',
    'GET employee-points/reports',
    'GET employee-reward-rules',
    'GET employee-point-categories',
    'GET employee-point-rules',
    'GET admin/users',
    'GET employee-reminders',
    'GET admin/employee-suggestions',
    'GET employees',
    'GET employees/suspended',
    'GET all/permissions',
    'POST employee/permissions',
    'GET working/times',
    'GET financial/dues',
    'POST show/employee/financial/details',
    'POST get/employee/financial/data/report',
    'GET employee/logs',
    'GET employee/attendance/history',
    'GET admin/attendance-corrections',
    'GET employee-attendance/reports',
    'GET payroll/employees',
    'GET payroll/boxes',
    'POST payroll/preview',
    'GET payroll/periods',
    'GET payroll/report',
    'GET employee/completed/tasks',
    'GET employee/ongoing/tasks',
    'GET employee/canceled/tasks',
    'GET employee/paused/tasks',
    'GET employee/task/performance',
  };
  static const writes = <String>{
    'POST employee/attendance/import-weekly-off-day',
    'POST employee-reward-rules',
    'POST employee-point-categories',
    'POST employee-point-rules',
    'POST employee-point-rules/run',
    'POST employee-reminders',
    'POST permissions/grant-policy',
    'POST create/employee',
    'POST edit/employee',
    'POST employee/change-password',
    'POST delete/employee',
    'POST suspend/employee',
    'POST restore/suspended/employee',
    'POST create/employee/task',
    'POST create/employee/task/v2',
    'POST edit/employee/task',
    'POST employee/task/pause',
    'POST cancel/employee/task',
    'POST restore/employee/task',
    'POST cancel/employee/task/with/repetition',
    'POST payroll/pay',
    'POST pay/employee/salary',
  };
  static bool isRead(String method, String path) =>
      reads.contains('$method $path') ||
      RegExp(r'^GET employees/[1-9][0-9]{0,17}/(?:points/(?:logs|monthly-summary)|point-rule-overrides)$')
          .hasMatch('$method $path') ||
      RegExp(r'^GET employee-reminders/[1-9][0-9]{0,17}/history$')
          .hasMatch('$method $path') ||
      RegExp(r'^GET (?:payroll/(?:periods|batches|receipts)/[1-9][0-9]{0,17}|employees/[1-9][0-9]{0,17}/(?:activity-logs|advances|permission-context)|payroll/verify/[a-f0-9]{64})$')
          .hasMatch('$method $path');
  static bool allows(String method, String path) =>
      isRead(method, path) ||
      writes.contains('$method $path') ||
      RegExp(r'^(?:POST admin/employees/[1-9][0-9]{0,17}/attendance/manual-checkout|PUT admin/employees/[1-9][0-9]{0,17}/attendance/day|POST admin/attendance-corrections/[1-9][0-9]{0,17}/review|POST employee/attendance/overtime-requests/[1-9][0-9]{0,17}/(?:approve|reject))$')
          .hasMatch('$method $path') ||
      RegExp(r'^(?:(?:PUT|DELETE) employee-(?:reward-rules|point-categories|point-rules)/[1-9][0-9]{0,17}|POST employee-point-rules/[1-9][0-9]{0,17}/run|POST employees/[1-9][0-9]{0,17}/(?:points/(?:add|deduct)|point-rule-overrides)|DELETE employees/[1-9][0-9]{0,17}/point-rule-overrides/[1-9][0-9]{0,17})$')
          .hasMatch('$method $path') ||
      RegExp(r'^(?:(?:PUT|DELETE) employee-reminders/[1-9][0-9]{0,17}|PUT admin/employee-suggestions/[1-9][0-9]{0,17})$')
          .hasMatch('$method $path') ||
      RegExp(r'^PATCH (?:employees/[1-9][0-9]{0,17}/permissions|admin/employees/[1-9][0-9]{0,17}/permission-delegation)$')
          .hasMatch('$method $path') ||
      RegExp(r'^POST employees/[1-9][0-9]{0,17}/advances$')
          .hasMatch('$method $path');
}
