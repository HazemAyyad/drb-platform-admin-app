/// Original projects, goals and followups inside the selected shop.
class BusinessOperationRoutes {
  static const reads = <String>{
    'POST show/project',
    'GET ongoing/project',
    'GET completed/project',
    'POST project/sales',
    'GET all/partners',
    'POST get/project/expenses',
    'GET get/initial/followups',
    'GET get/inform/person/followups',
    'GET get/finish/and/agreement/followups',
    'GET get/archived/followups',
    'GET get/delivered/followups',
    'GET get/deleted/followups',
    'GET canceled/followup',
    'POST show/followup',
    'POST show/goal',
    'GET get/all/goals',
  };
  static const writes = <String>{
    'POST create/project',
    'POST edit/project',
    'POST complete/a/project',
    'POST add/product/to/project',
    'POST add/project/expense',
    'POST add/followup',
    'POST cancel/followup',
    'POST delete/followup',
    'POST update/followup',
    'POST update/followup/step/three',
    'POST followup/store/customer',
    'POST add/goal',
    'POST cancel/goal',
    'POST transfer/goal',
    'POST edit/goal',
    'POST share/goal',
    'POST recalculate/goal',
    'POST delete/goal',
  };
  static bool isRead(String method, String path) =>
      reads.contains('$method $path');
  static bool isWrite(String method, String path) =>
      writes.contains('$method $path');
  static bool allows(String method, String path) =>
      isRead(method, path) || isWrite(method, path);
}
