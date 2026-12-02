/// Existing maintenance screens use only these selected-store contracts.
class MaintenanceOperationRoutes {
  static const reads = <String>{
    'GET get/new/maintenances',
    'GET get/ongoing/maintenances',
    'GET get/ready/maintenances',
    'GET get/delivered/maintenances',
    'GET get/archived/maintenances',
    'POST show/maintenance',
    'POST maintenance/activity-log',
    'POST maintenance/invoice',
    'POST maintenance/invoice/pdf',
    'GET maintenance/services',
    'GET maintenance/services/search',
    'POST maintenance/daily-box',
    'GET maintenance/daily-session/current',
    'GET maintenance/daily-sessions/open',
    'GET maintenance/daily-sessions',
    'GET maintenance/daily-closing/pending',
  };
  static const writes = <String>{
    'POST add/maintenance',
    'POST change/maintenance/to/ongoing',
    'POST change/maintenance/to/ready',
    'POST change/maintenance/to/delivered',
    'POST delete/maintenance',
    'POST change/maintenance/status',
    'POST maintenance/sync/products',
    'POST maintenance/deliver',
    'POST maintenance/payment',
    'POST maintenance/services',
    'POST maintenance/daily-session/open',
    'POST maintenance/daily-session/request-closing',
    'POST maintenance/daily-closing/direct',
    'POST maintenance/daily-closing/approve',
    'POST maintenance/daily-closing/reject',
  };

  static bool isRead(String method, String path) =>
      reads.contains('$method $path') ||
      RegExp(r'^GET maintenance/(?:services|daily-sessions)/[1-9][0-9]{0,17}$')
          .hasMatch('$method $path');
  static bool isWrite(String method, String path) =>
      writes.contains('$method $path') ||
      RegExp(r'^(?:POST|DELETE) maintenance/services/[1-9][0-9]{0,17}$')
          .hasMatch('$method $path');
  static bool allows(String method, String path) =>
      isRead(method, path) || isWrite(method, path);
}
