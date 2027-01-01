import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';
import 'tenant_scope.dart';
import 'employee_management_routes.dart';
import 'employee_support_routes.dart';
import 'sales_operation_routes.dart';
import 'box_operation_routes.dart';
import 'inventory_operation_routes.dart';
import 'purchase_operation_routes.dart';
import 'check_operation_routes.dart';
import 'report_operation_routes.dart';
import 'maintenance_operation_routes.dart';
import 'finance_operation_routes.dart';
import 'business_operation_routes.dart';
import 'general_data_operation_routes.dart';
import 'smart_home_operation_routes.dart';
import 'social_operation_routes.dart';
import 'notification_operation_routes.dart';
import 'supermarket_routes.dart';
import 'restaurant_routes.dart';

/// Pending keys live inside the lease, survive a controller rebuild, and are
/// discarded on logout. A successful response ends the logical operation.
class EmployeeOperationRequests {
  static final _onlineStoreListingWrites = RegExp(
      r'^(?:POST online-store/listings(?:/[1-9][0-9]{0,17}/(?:transition|media/initialize))?|PATCH online-store/listings/[1-9][0-9]{0,17}|PUT online-store/(?:listings/[1-9][0-9]{0,17}/media|categories/[1-9][0-9]{0,17}/listings))$');

  static const routes = <String>{
    'PUT app/settings',
    'GET employee/reminders',
    'GET employee/suggestions',
    'POST employee/suggestions',
    'GET admin/notifications',
    'GET admin/notifications/unread-count',
    'POST admin/notifications/mark-all-read',
    'GET employee/performance',
    'GET get/attendance/details',
    'GET employee/attendance-corrections',
    'POST employee/attendance-corrections',
    'GET employee/notifications',
    'GET employee/notifications/unread-count',
    'POST employee/notifications/mark-all-read',
    'GET employee/payroll/receipts/pending',
    'GET employee/payroll/receipts',
    'GET employee/signatures',
    'POST employee/signatures',
    'POST employee/task/start',
    'POST employee/task/submit',
    'POST show/employee/task',
    'POST change/employee/task/to/completed',
    'POST employee/task/approve',
    'POST employee/task/reject',
    'POST employee/task/reopen',
    'POST employee/task/timeline',
    'POST change/sub/employee/task/to/completed',
    'POST change/sub/employee/occurrence/task/to/completed',
    'POST change/sub/employee/task/to/pending',
    'POST change/sub/employee/occurrence/task/to/pending',
    'POST change/sub/employee/task/to/rejected',
    'POST change/sub/employee/occurrence/task/to/rejected',
    'POST admin/change/sub/employee/task/to/rejected',
    'POST admin/change/sub/employee/occurrence/task/to/rejected',
    'GET employee/orders',
    'POST employee/add/loan/order',
    'POST employee/add/overtime/order',
    'POST employee/edit/employee/task/images',
    'POST employee/edit/occurrence/task/images',
    'POST employee/edit/employee/sub/task/images',
    'POST employee/edit/occurrence/sub/task/images',
    'GET employee/loan/orders',
    'GET employee/overtime/orders',
    'POST show/employee/loan/order',
    'POST show/employee/overtime/order',
    'POST approve/employee/loan/order',
    'POST approve/employee/overtime/order',
    'POST reject/employee/order',
    'POST cancel/employee/loan/order',
    'POST edit/employee/loan/order',
  };
  static const reads = {
    'POST show/employee/task',
    'POST employee/task/timeline',
    'GET employee/orders',
    'GET employee/loan/orders',
    'GET employee/overtime/orders',
    'POST show/employee/loan/order',
    'POST show/employee/overtime/order'
  };
  final Map<String, String> _pending = {};
  static bool allows(String method, String path) =>
      SupermarketRoutes.allows(method, path) ||
      RestaurantRoutes.allows(method, path) ||
      _onlineStoreListingWrites.hasMatch('$method $path') ||
      SocialOperationRoutes.allows(method, path) ||
      NotificationOperationRoutes.allows(method, path) ||
      SmartHomeOperationRoutes.allows(method, path) ||
      GeneralDataOperationRoutes.allows(method, path) ||
      BusinessOperationRoutes.allows(method, path) ||
      FinanceOperationRoutes.allows(method, path) ||
      MaintenanceOperationRoutes.allows(method, path) ||
      ReportOperationRoutes.allows(method, path) ||
      CheckOperationRoutes.allows(method, path) ||
      PurchaseOperationRoutes.allows(method, path) ||
      InventoryOperationRoutes.allows(method, path) ||
      BoxOperationRoutes.allows(method, path) ||
      SalesOperationRoutes.allows(method, path) ||
      routes.contains('$method $path') ||
      EmployeeManagementRoutes.allows(method, path) ||
      EmployeeSupportRoutes.allows(method, path) ||
      RegExp(r'^(?:POST employee/reminders/[1-9][0-9]{0,17}/(?:done|snooze)|(?:PUT|DELETE) employee/suggestions/[1-9][0-9]{0,17})$')
          .hasMatch('$method $path') ||
      RegExp(r'^(?:POST admin/notifications/[1-9][0-9]{0,17}/read|DELETE admin/notifications/[1-9][0-9]{0,17})$')
          .hasMatch('$method $path') ||
      RegExp(r'^GET employee/payroll/receipts/[1-9][0-9]{0,17}$')
          .hasMatch('$method $path') ||
      RegExp(r'^(?:POST employee/payroll/receipts/[1-9][0-9]{0,17}/(?:acknowledge|dispute)|(?:PATCH|DELETE) employee/signatures/[1-9][0-9]{0,17}|POST employee/notifications/[1-9][0-9]{0,17}/read|DELETE employee/notifications/[1-9][0-9]{0,17})$')
          .hasMatch('$method $path');
  static EmployeeOperationRequests get current => PlatformRuntime.scoped(
      'employee-operations', EmployeeOperationRequests.new);

  String? prepare(RequestOptions options, String path) {
    final route = '${options.method} $path';
    if (!allows(options.method, path) ||
        options.method == 'GET' ||
        GeneralDataOperationRoutes.isRead(options.method, path) ||
        BusinessOperationRoutes.isRead(options.method, path) ||
        FinanceOperationRoutes.isRead(options.method, path) ||
        MaintenanceOperationRoutes.isRead(options.method, path) ||
        ReportOperationRoutes.isRead(options.method, path) ||
        CheckOperationRoutes.isRead(options.method, path) ||
        PurchaseOperationRoutes.isRead(options.method, path) ||
        InventoryOperationRoutes.isRead(options.method, path) ||
        BoxOperationRoutes.isRead(options.method, path) ||
        SalesOperationRoutes.isRead(options.method, path) ||
        EmployeeManagementRoutes.isRead(options.method, path) ||
        reads.contains(route)) {
      return null;
    }
    final key = '$route:${jsonEncode(_canonical(options.data))}';
    final id = _pending.putIfAbsent(key, () => const Uuid().v4());
    options.extra['retail_operation_key'] = key;
    options.extra['retail_operation_id'] = id;
    return id;
  }

  void complete(RequestOptions options) {
    final key = options.extra['retail_operation_key'];
    if (key is String &&
        _pending[key] == options.extra['retail_operation_id']) {
      _pending.remove(key);
    }
  }

  void restore(RequestOptions options, String id) {
    final key = options.extra['retail_operation_key'];
    if (key is! String) throw StateError('operation_identity_required');
    _pending[key] = id;
    options.extra['retail_operation_id'] = id;
  }

  dynamic _canonical(dynamic value) {
    if (value is FormData) {
      final fields = value.fields
          .map((entry) => [entry.key, entry.value])
          .toList()
        ..sort((a, b) => '${a[0]}:${a[1]}'.compareTo('${b[0]}:${b[1]}'));
      return {
        'fields': fields,
        'files': [
          for (final entry in value.files)
            {
              'field': entry.key,
              'name': entry.value.filename,
              'length': entry.value.length,
              'type': entry.value.contentType?.toString()
            }
        ]
      };
    }
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }
}
