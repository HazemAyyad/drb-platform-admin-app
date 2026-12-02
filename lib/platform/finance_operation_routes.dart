/// Granular financial modules retain their existing screens and server permissions.
class FinanceOperationRoutes {
  static const reads = <String>{
    'GET get/all/assets',
    'GET assets/depreciation/preview',
    'POST show/asset',
    'GET get/all/asset/logs',
    'POST get/asset/logs',
    'GET get/all/asset/logs/report',
    'GET expenses/available-boxes',
    'GET expenses/report',
    'GET expenses/report/export/{format}',
    'GET get/all/expenses',
    'POST show/expense',
    'GET destructions/cost-layers',
    'GET get/all/destructions',
    'POST show/destruction',
    'GET get/all/treasuries',
    'GET all/file-boxes',
    'POST file-box/details',
    'GET get/all/files',
    'POST file/papers',
    'GET get/all/pictures',
    'POST show/picture',
    'GET get/all/papers',
    'POST get/paper/details',
    'POST show/debt',
    'GET total/debts/owed/to/us',
    'GET total/debts/we/owe',
    'GET get/debts/we/owe',
    'GET get/debts/owed/to/us',
    'POST person/debts',
    'POST get/debts/reports',
    'GET debt-ledger/summary',
    'GET debt-ledger/people',
    'GET debt-ledger/people-picker',
    'GET debt-ledger/categories',
    'GET debt-ledger/person',
    'GET debt-ledger/person/archive',
    'GET debt-ledger/person/deleted',
    'GET debt-ledger/transaction/{id}',
    'GET debt-ledger/transaction/{id}/activity',
    'GET debt-ledger/person/activity',
    'POST debt-ledger/person/report',
  };
  static const writes = <String>{
    'POST add/asset',
    'POST depreciate/all/assets',
    'POST edit/asset',
    'POST delete/asset',
    'POST depreciate/one/asset',
    'POST store/expense',
    'POST edit/expense',
    'POST store/destruction',
    'POST store/destructions/batch',
    'POST edit/destruction',
    'POST store/treasury',
    'POST cancel/treasury',
    'POST store/file-box',
    'POST cancel/file-box',
    'POST store/file',
    'POST delete/file',
    'POST store/picture',
    'POST edit/picture',
    'POST delete/picture',
    'POST store/paper',
    'POST cancel/paper',
    'POST edit/paper',
    'POST debt-ledger/categories',
    'POST debt-ledger/categories/{id}/update',
    'POST debt-ledger/categories/{id}/delete',
    'POST debt-ledger/person/meta',
    'POST debt-ledger/person/share-link',
    'POST debt-ledger/transactions/archive',
    'POST debt-ledger/transactions/restore',
    'POST debt-ledger/transaction',
    'POST debt-ledger/transaction/{id}/update',
    'POST debt-ledger/transaction/{id}/archive',
    'POST debt-ledger/transaction/{id}/delete',
  };

  static bool _matches(Set<String> routes, String route) =>
      routes.any((pattern) => RegExp(r'^' +
              RegExp.escape(pattern)
                  .replaceAll(r'\{id\}', r'[1-9][0-9]{0,17}')
                  .replaceAll(r'\{format\}', r'(?:pdf|xlsx|csv|data)') +
              r'$')
          .hasMatch(route));
  static bool isRead(String method, String path) =>
      _matches(reads, '$method $path');
  static bool isWrite(String method, String path) =>
      _matches(writes, '$method $path');
  static bool allows(String method, String path) =>
      isRead(method, path) || isWrite(method, path);
}
