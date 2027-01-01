import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'employee_operation_requests.dart';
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
import 'social_operation_routes.dart';
import 'notification_operation_routes.dart';
import 'supermarket_routes.dart';
import 'restaurant_routes.dart';
import 'tenant_scope.dart';

abstract class FinancialOperationStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

class MemoryFinancialOperationStorage implements FinancialOperationStorage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}

class SecureFinancialOperationStorage extends MemoryFinancialOperationStorage {
  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  @override
  Future<String?> read(String key) =>
      kIsWeb ? super.read(key) : _secure.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      kIsWeb ? super.write(key, value) : _secure.write(key: key, value: value);
  @override
  Future<void> remove(String key) =>
      kIsWeb ? super.remove(key) : _secure.delete(key: key);
}

/// Persist only opaque request identities, never invoice bodies or credentials.
/// Actor/store/environment scope survives a process restart with a fresh session.
class FinancialOperationJournal {
  static FinancialOperationStorage storage = MemoryFinancialOperationStorage();
  static FinancialOperationJournal get current => PlatformRuntime.scoped(
      'financial-operation-journal', () => FinancialOperationJournal(storage));
  FinancialOperationJournal(this.vault);
  final FinancialOperationStorage vault;
  Future<void> _tail = Future<void>.value();

  Future<T> _serial<T>(Future<T> Function() work) {
    final result = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        result.complete(await work());
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  Future<String?> prepare(
      RequestOptions request, String path, TenantLease lease) async {
    final pool = EmployeeOperationRequests.current;
    final id = pool.prepare(request, path);
    if (id == null ||
        !('${request.method} $path' == 'PUT app/settings' ||
            NotificationOperationRoutes.isWrite(request.method, path) ||
            SocialOperationRoutes.isWrite(request.method, path) ||
            GeneralDataOperationRoutes.isWrite(request.method, path) ||
            BusinessOperationRoutes.isWrite(request.method, path) ||
            FinanceOperationRoutes.isWrite(request.method, path) ||
            MaintenanceOperationRoutes.isWrite(request.method, path) ||
            ReportOperationRoutes.isWrite(request.method, path) ||
            CheckOperationRoutes.isWrite(request.method, path) ||
            PurchaseOperationRoutes.isWrite(request.method, path) ||
            SalesOperationRoutes.writes.contains('${request.method} $path') ||
            SupermarketRoutes.isWrite(request.method, path) ||
            RestaurantRoutes.isWrite(request.method, path) ||
            InventoryOperationRoutes.isWrite(request.method, path) ||
            BoxOperationRoutes.writes.contains('${request.method} $path'))) {
      return id;
    }
    final fingerprint = request.extra['retail_operation_key'] as String;
    final scope =
        '${PlatformRuntime.environment!.storageKey}|${lease.accountId}|${lease.storeId}|$fingerprint';
    final key =
        'retail_financial_pending_${sha256.convert(utf8.encode(scope))}';
    return _serial(() async {
      final prior = await vault.read(key);
      if (prior != null &&
          !RegExp(r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$')
              .hasMatch(prior)) {
        throw StateError('financial_operation_identity_invalid');
      }
      final selected = prior ?? id;
      if (prior == null) await vault.write(key, selected);
      pool.restore(request, selected);
      request.extra['retail_financial_storage_key'] = key;
      return selected;
    });
  }

  Future<void> complete(RequestOptions request) async {
    final key = request.extra['retail_financial_storage_key'];
    final id = request.extra['retail_operation_id'];
    if (key is! String || id is! String) return;
    await _serial(() async {
      if (await vault.read(key) == id) await vault.remove(key);
    });
  }
}
