abstract final class SupermarketRoutes {
  static const _reads = {
    'GET supermarket/overview',
    'GET supermarket/products',
    'GET supermarket/invoices',
    'GET supermarket/report',
  };

  static const _writes = {
    'POST supermarket/product',
    'POST supermarket/receive',
    'POST supermarket/open',
    'POST supermarket/close',
    'POST supermarket/hold',
    'POST supermarket/discard',
    'POST supermarket/sale',
    'POST supermarket/return',
  };

  static bool isWrite(String method, String path) =>
      _writes.contains('$method $path');

  static bool allows(String method, String path) =>
      _reads.contains('$method $path') || isWrite(method, path);
}
