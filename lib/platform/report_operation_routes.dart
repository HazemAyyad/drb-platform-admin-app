/// Selected-shop administrative reports and journal operations.
class ReportOperationRoutes {
  static const reads = <String>{
    'GET admin/home/page/data',
    'GET online-store/dashboard',
    'GET online-store/listings',
    'GET online-store/categories',
    'GET online-store/home-sections',
    'GET online-store/banners',
    'GET online-store/popup-campaigns',
    'GET online-store/promotions',
    'GET online-store/coupons',
    'GET online-store/accounts',
    'GET online-store/account-links',
    'GET online-store/settings',
    'GET online-store/audit-events',
    'GET online-store/reports',
    'GET online-store/reviews',
    'GET admin/accounting-reports/sales',
    'GET admin/accounting-reports/sales-profit',
    'GET admin/accounting-reports/account-statement/people',
    'GET admin/accounting-reports/account-statement',
    'GET admin/accounting-reports/sales-purchases-expenses',
    'GET admin/accounting-reports/expenses',
    'GET admin/accounting-reports/expenses-summary',
    'GET admin/accounting-reports/income',
    'GET get/all/report/information',
    'POST get/reprot/by/type',
    'GET admin/reports/sales',
    'GET admin/reports/analytics',
    'GET admin/reports/data',
    'GET admin/reports/people',
    'GET admin/accounting/accounts',
    'GET admin/accounting/periods',
    'GET admin/accounting/journal',
    'GET admin/accounting/trial-balance',
    'GET admin/accounting/general-ledger',
    'GET admin/accounting/income-statement',
    'GET admin/accounting/balance-sheet',
    'GET admin/accounting/cash-flow',
    'GET admin/accounting/aging',
    'GET admin/accounting/quality',
    'GET admin/accounting/reconciliation',
  };
  static const writes = <String>{
    'POST admin/accounting/accounts',
    'POST admin/accounting/periods',
    'POST admin/accounting/journal',
  };

  static bool isRead(String method, String path) =>
      reads.contains('$method $path') ||
      RegExp(r'^GET admin/accounting-reports/movement/(?:journal|expense|project|depreciation)/[1-9][0-9]{0,17}$')
          .hasMatch('$method $path') ||
      RegExp(r'^GET online-store/(?:(?:listings|categories|home-sections|banners|popup-campaigns|promotions|coupons|reviews)/[1-9][0-9]{0,17}|listings/[1-9][0-9]{0,17}/media|products/[1-9][0-9]{0,17}/store-readiness|account-links/[1-9][0-9]{0,17}/credit|coupons/[1-9][0-9]{0,17}/redemptions)$')
          .hasMatch('$method $path');
  static bool isWrite(String method, String path) =>
      writes.contains('$method $path') ||
      RegExp(r'^(?:PUT admin/accounting/accounts/[1-9][0-9]{0,17}|POST admin/accounting/(?:periods/[1-9][0-9]{0,17}/close|journal/[1-9][0-9]{0,17}/reverse))$')
          .hasMatch('$method $path');
  static bool allows(String method, String path) =>
      isRead(method, path) || isWrite(method, path);
}
