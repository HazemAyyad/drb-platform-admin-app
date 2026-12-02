import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/employee_operation_requests.dart';
import 'package:doctorbike/platform/financial_operation_journal.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'sales_operations_test.dart' show SalesFixture;

class ControlledVault extends MemoryFinancialOperationStorage {
  bool failWrite = false, failRemove = false;
  Completer<void>? readHold;
  final readStarted = Completer<void>();
  @override
  Future<String?> read(String key) async {
    if (!readStarted.isCompleted) readStarted.complete();
    await readHold?.future;
    return super.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrite) throw StateError('storage_unavailable');
    await super.write(key, value);
  }

  @override
  Future<void> remove(String key) async {
    if (failRemove) throw StateError('storage_unavailable');
    await super.remove(key);
  }
}

void main() {
  late SalesFixture fixture;
  late ControlledVault vault;
  setUp(() {
    vault = ControlledVault();
    FinancialOperationJournal.storage = vault;
    fixture = SalesFixture();
  });
  tearDown(() {
    fixture.dispose();
    FinancialOperationJournal.storage = MemoryFinancialOperationStorage();
  });

  test('purchase, return and check receipts survive a fresh store lease',
      () async {
    await fixture.login();
    for (final path in [
      'purchase/payment',
      'purchase/returns/14/settle',
      'cash/incoming/check/to/box',
      'admin/accounting/journal',
      'admin/accounting/journal/14/reverse',
      'maintenance/payment',
      'maintenance/deliver',
      'store/expense',
      'debt-ledger/transaction',
      'debt-ledger/transaction/4/delete',
      'add/combination',
      'offer/packages'
    ]) {
      final first = RequestOptions(
          path: path, method: 'POST', data: {'amount': 20, 'box_id': 1});
      final id = await FinancialOperationJournal.current
          .prepare(first, path, PlatformRuntime.lease!);
      expect(id, isNotNull);
      expect(first.extra['retail_financial_storage_key'], isNotNull);
      final lease = PlatformRuntime.lease!;
      PlatformRuntime.invalidate();
      PlatformRuntime.lease = TenantLease(
          storeId: lease.storeId,
          accountId: lease.accountId,
          token: lease.token,
          expiresAt: lease.expiresAt,
          epoch: PlatformRuntime.epoch);
      final retry = RequestOptions(
          path: path, method: 'POST', data: {'box_id': 1, 'amount': 20});
      expect(
          await FinancialOperationJournal.current
              .prepare(retry, path, PlatformRuntime.lease!),
          id);
    }
    final read = RequestOptions(
        path: 'get/bill/details', method: 'POST', data: {'bill_id': 1});
    expect(
        await FinancialOperationJournal.current
            .prepare(read, 'get/bill/details', PlatformRuntime.lease!),
        isNull);
  });

  test(
      'lost invoice reply survives a fresh process lease and stores no invoice',
      () async {
    await fixture.login();
    fixture.timeoutOnce = true;
    await expectLater(
        fixture.client().post('create/instant/sale', data: {'quantity': 2}),
        throwsA(anything));
    final original = fixture.requests.last.headers['X-Operation-ID'];
    expect(vault.values.values.single, original);
    expect(vault.values.keys.single,
        matches(r'^retail_financial_pending_[a-f0-9]{64}$'));
    PlatformRuntime.invalidate();
    await fixture.login();
    await fixture.client().post('create/instant/sale', data: {'quantity': 2});
    expect(fixture.requests.last.headers['X-Operation-ID'], original);
    expect(vault.values, isEmpty);
    await fixture.client().post('create/instant/sale', data: {'quantity': 2});
    expect(fixture.requests.last.headers['X-Operation-ID'], isNot(original));
  });

  test('store and actor identities cannot share a pending financial operation',
      () async {
    await fixture.login();
    Future<String?> prepare() => FinancialOperationJournal.current.prepare(
        RequestOptions(
            path: 'sales/order', method: 'POST', data: {'items': []}),
        'sales/order',
        PlatformRuntime.lease!);
    final first = await prepare();
    final original = PlatformRuntime.lease!;
    PlatformRuntime.invalidate();
    PlatformRuntime.lease = TenantLease(
        storeId: 'another-store',
        accountId: original.accountId,
        token: original.token,
        expiresAt: original.expiresAt,
        epoch: PlatformRuntime.epoch);
    expect(await prepare(), isNot(first));
    PlatformRuntime.invalidate();
    PlatformRuntime.lease = TenantLease(
        storeId: original.storeId,
        accountId: 'another-actor',
        token: original.token,
        expiresAt: original.expiresAt,
        epoch: PlatformRuntime.epoch);
    expect(await prepare(), isNot(first));
    expect(vault.values.length, 3);
  });

  test('unavailable durable storage blocks sending a financial write',
      () async {
    await fixture.login();
    vault.failWrite = true;
    final count = fixture.requests.length;
    await expectLater(fixture.client().post('sales/order', data: {'items': []}),
        throwsA(anything));
    expect(fixture.requests.length, count);
    expect(vault.values, isEmpty);
  });

  test('late acknowledgement cannot delete a newer operation identity',
      () async {
    await fixture.login();
    final journal = FinancialOperationJournal.current;
    final request = RequestOptions(
        path: 'sales/order', method: 'POST', data: {'items': []});
    await journal.prepare(request, 'sales/order', PlatformRuntime.lease!);
    final key = request.extra['retail_financial_storage_key'] as String;
    const next = '11111111-1111-4111-8111-111111111111';
    await vault.write(key, next);
    await journal.complete(request);
    expect(vault.values[key], next);
  });

  test(
      'logout during storage access sends nothing and cannot poison the new lease',
      () async {
    await fixture.login();
    vault.readHold = Completer<void>();
    final pending = fixture.client().post('sales/order', data: {'items': []});
    final rejected = expectLater(pending, throwsA(anything));
    await vault.readStarted.future;
    await fixture.session.logout();
    await fixture.login();
    final newPool = EmployeeOperationRequests.current;
    final newRequest = RequestOptions(
        path: 'sales/order', method: 'POST', data: {'items': []});
    final newId = newPool.prepare(newRequest, 'sales/order');
    final sent = fixture.requests.length;
    vault.readHold!.complete();
    await rejected;
    expect(fixture.requests.length, sent);
    expect(newPool.prepare(newRequest, 'sales/order'), newId);
  });

  test('failed local acknowledgement retains identity for the receipt retry',
      () async {
    await fixture.login();
    vault.failRemove = true;
    await expectLater(fixture.client().post('sales/order', data: {'items': []}),
        throwsA(anything));
    final id = fixture.requests.last.headers['X-Operation-ID'];
    expect(vault.values.values.single, id);
    vault.failRemove = false;
    await fixture.client().post('sales/order', data: {'items': []});
    expect(fixture.requests.last.headers['X-Operation-ID'], id);
    expect(vault.values, isEmpty);
  });

  test('a cash transfer retains its receipt identity across a fresh lease',
      () async {
    await fixture.login();
    final body = {'from_box_id': 1, 'to_box_id': 2, 'total': 30};
    final request = RequestOptions(
        path: 'transfer/box/balance', method: 'POST', data: body);
    final id = await FinancialOperationJournal.current
        .prepare(request, request.path, PlatformRuntime.lease!);
    expect(id, isA<String>());
    PlatformRuntime.invalidate();
    await fixture.login();
    await fixture.client().post('transfer/box/balance', data: body);
    expect(fixture.requests.last.headers['X-Operation-ID'], id);
    expect(vault.values, isEmpty);
  });
}
