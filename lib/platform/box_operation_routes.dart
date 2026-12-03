/// Cash-box contracts audited together with their original visibility rules.
class BoxOperationRoutes {
  static const reads = {
    'POST box/logs/report',
    'GET get/shown/boxes',
    'GET get/hidden/boxes',
    'GET all/box/logs',
    'POST show/box',
    'POST box/logs/data'
  };
  static const writes = {
    'POST add/box',
    'POST edit/box',
    'POST add/box/balance',
    'POST transfer/box/balance',
    'POST delete/box'
  };
  static bool allows(String method, String path) =>
      reads.contains('$method $path') || writes.contains('$method $path');
  static bool isRead(String method, String path) =>
      reads.contains('$method $path');
}
