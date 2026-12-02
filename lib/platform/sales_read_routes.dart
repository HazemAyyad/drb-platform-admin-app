/// Reads used when opening Sales. Tenant identity and permissions are server checked.
class SalesReadRoutes {
  static const routes = <String>{
    'GET all/instant/sales',
    'GET all/profit/sales',
    'GET sales/daily-session/current',
    'GET sales/daily-closing/pending',
    'GET sales/cancellation/pending',
    'GET suspended/instant/sales/count',
    'GET ongoing/project',
    'GET all/products',
    'GET offer/packages/for-sale',
  };

  static bool allows(String method, String path) =>
      routes.contains('$method $path');
}
