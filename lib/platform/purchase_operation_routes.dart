/// Explicit selected-store purchasing contracts, matching the server boundary.
class PurchaseOperationRoutes {
  static const reads = <String>{
    'GET purchase/products/quick-create-options',
    'GET purchase/account/open-bills',
    'GET purchase/timeline',
    'GET purchase/price-intelligence',
    'GET purchase/amanat',
    'GET purchase/discrepancies',
    'GET unfinished/bills',
    'POST get/bill/details',
    'GET unmatched/bills',
    'GET securities/bills',
    'GET finished/bills',
    'GET archived/bills',
    'POST bill/report',
    'GET purchase/returns',
    'GET purchase/returns/returnable-bills',
    'GET purchase/returns/direct-options',
  };
  static const writes = <String>{
    'POST add/bill',
    'POST purchase/products/quick-create',
    'POST purchase/products/variants',
    'POST purchase/products/create-full',
    'POST purchase/receive',
    'POST purchase/update-draft',
    'POST purchase/delete-draft',
    'POST purchase/purge',
    'POST purchase/finalize',
    'POST purchase/payment',
    'POST purchase/account/payment',
    'POST purchase/attachments',
    'POST purchase/amanat/purchase',
    'POST purchase/amanat/return',
    'POST purchase/issue/resolve',
    'POST change/product/status',
    'POST deliver/one/product',
    'POST purchase/extra/products',
    'POST purchase/new/price',
    'POST cancel/bill',
    'POST add/quantity/bill',
    'POST purchase/returns',
  };

  static bool isRead(String method, String path) =>
      reads.contains('$method $path') ||
      RegExp(r'^GET purchase/returns/(?:bills/[1-9][0-9]{0,17}/available-items|[1-9][0-9]{0,17}(?:/print)?)$')
          .hasMatch('$method $path');
  static bool isWrite(String method, String path) =>
      writes.contains('$method $path') ||
      RegExp(r'^(?:(?:PUT|DELETE) purchase/returns/[1-9][0-9]{0,17}|POST purchase/returns/[1-9][0-9]{0,17}/(?:confirm|deliver|settle|cancel|attachments))$')
          .hasMatch('$method $path');
  static bool allows(String method, String path) =>
      isRead(method, path) || isWrite(method, path);
}
