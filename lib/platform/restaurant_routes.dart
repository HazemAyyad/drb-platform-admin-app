abstract final class RestaurantRoutes {
  static const reads = {
    'GET restaurant/menu',
    'GET restaurant/tables',
    'GET restaurant/orders',
    'GET restaurant/kitchen',
    'GET restaurant/report',
  };

  static const writes = {
    'POST restaurant/menu',
    'POST restaurant/table',
    'POST restaurant/reserve',
    'POST restaurant/send',
    'POST restaurant/advance',
    'POST restaurant/transfer',
    'POST restaurant/cancel',
    'POST restaurant/pay',
    'POST restaurant/deliver',
  };

  static bool isWrite(String method, String path) =>
      writes.contains('$method $path');

  static bool allows(String method, String path) =>
      reads.contains('$method $path') || isWrite(method, path);
}
