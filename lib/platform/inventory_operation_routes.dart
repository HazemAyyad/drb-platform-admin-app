/// Inventory mutations use the same durable journal as cash/sales operations.
class InventoryOperationRoutes {
  static const reads = {
    'GET get/products/list',
    'GET get/deleted/products',
    'GET get/product/size-options',
    'POST get/product/details',
    'POST product/stock/movements',
    'POST product/inventory/summary',
    'GET product/stock/negative',
    'GET product/assembly/recipes',
    'GET product/assembly/operations',
    'GET product/assembly/products',
    'GET products/quick-edit',
    'GET stock/size-option-presets',
    'GET store/sections',
    'GET products/by/location',
    'GET product/tags',
    'GET products/by/tag',
    'GET get/unarchived/closeouts',
    'GET get/archived/closeouts',
    'GET get/all/combinations',
    'POST search/products/by/name',
    'GET product/inventory/missing-sales-cost',
    'GET get/all/categories',
    'GET get/all/subcategories',
    'GET get/all/projects',
    'GET offer/packages',
    'GET offer/packages/show'
  };
  static const writes = {
    'POST create/product',
    'POST update/product/full',
    'POST edit/product',
    'POST delete/products',
    'POST product/sale-status',
    'POST product/stock/adjust',
    'POST product/inventory/revalue',
    'POST product/inventory/initialize-cost',
    'POST product/inventory/initialize-sales-cost',
    'POST product/cost-price',
    'POST product/assembly/execute',
    'POST product/assembly/disassemble',
    'POST products/quick-edit/update',
    'POST products/quick-edit/price',
    'POST products/quick-edit/mark',
    'PUT stock/size-option-presets',
    'POST store/sections',
    'POST store/sections/update',
    'POST store/sections/deactivate',
    'POST store/sections/delete',
    'POST products/location/move',
    'POST products/location/swap',
    'POST product/tags',
    'POST product/tags/update',
    'POST product/tags/deactivate',
    'POST product/tags/attach',
    'POST product/tags/detach'
  };
  static bool allows(String method, String path) =>
      reads.contains('$method $path') || writes.contains('$method $path');
  static bool isRead(String method, String path) =>
      reads.contains('$method $path');
}
