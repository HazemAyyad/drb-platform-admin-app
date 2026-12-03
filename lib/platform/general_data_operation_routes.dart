/// Contacts, person pricing and stock category settings retain their screens.
class GeneralDataOperationRoutes {
  static const reads = <String>{
    'GET sales/settings',
    'GET banks',
    'GET completed/special/tasks',
    'GET ongoing/special/tasks',
    'GET canceled/special/tasks',
    'GET no-date/special/tasks',
    'POST show/special/task',
    'POST show/person',
    'GET main/page/customers',
    'GET main/page/sellers',
    'GET main/page/incomplete/persons',
    'GET all/customers',
    'GET all/sellers',
    'GET person-product-settings',
    'GET person/profile',
    'GET person/profile/product-history',
    'GET admin/categories',
    'POST admin/subcategories/by-category',
  };
  static const writes = <String>{
    'POST add/deposit',
    'PUT sales/settings',
    'POST banks',
    'POST create/special/task',
    'POST update/special/task',
    'POST cancel/special/task',
    'POST restore/special/task',
    'POST cancel/special/task/with/repitition',
    'POST change/special/task/to/completed',
    'POST change/sub/special/task/to/completed',
    'POST change/sub/special/task/to/pending',
    'POST cancel/sub/special/task',
    'POST transfer/special/task',
    'POST convert/special/task/to/employee',
    'POST banks/find-or-create',
    'POST create/person',
    'POST cancel/customer',
    'POST restore/customer',
    'POST edit/person',
    'POST delete/person',
    'POST person-product-settings',
    'POST person-product-settings/delete',
    'POST admin/category/store',
    'POST admin/category/update',
    'POST admin/category/toggle-status',
    'POST admin/subcategory/store',
    'POST admin/subcategory/update',
    'POST admin/subcategory/toggle-status',
  };
  static bool isRead(String method, String path) =>
      reads.contains('$method $path') ||
      method == 'GET' &&
          RegExp(r'^notes(?:/users|/[1-9][0-9]*)?$').hasMatch(path);
  static bool isWrite(String method, String path) =>
      writes.contains('$method $path') ||
      RegExp(r'^(?:PUT|DELETE) banks/[1-9][0-9]{0,17}$')
          .hasMatch('$method $path') ||
      RegExp(r'^(?:POST notes(?:/[1-9][0-9]*/(?:sharing|attachments))?|PUT notes/[1-9][0-9]*|DELETE notes/[1-9][0-9]*(?:/attachments/[1-9][0-9]*)?)$')
          .hasMatch('$method $path');
  static bool allows(String method, String path) =>
      isRead(method, path) || isWrite(method, path);
}
