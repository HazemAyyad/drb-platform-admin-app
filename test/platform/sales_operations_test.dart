import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/employee_operation_requests.dart';
import 'package:doctorbike/platform/sales_operation_routes.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'employee_operations_test.dart' show OperationsFixture;

class SalesFixture extends OperationsFixture {
  @override
  Future<Map<String, dynamic>> handle(RequestOptions request) async {
    if (request.uri.path == '/api/create/instant/sale' ||
        request.uri.path == '/api/sales/order') {
      if (timeoutOnce) {
        timeoutOnce = false;
        throw DioException(
            requestOptions: request, type: DioExceptionType.receiveTimeout);
      }
      return {'status': 'success'};
    }
    if (request.uri.path == '/api/get/instant/sale/invoice') {
      return {'status': 'success'};
    }
    return super.handle(request);
  }
}

void main() {
  late SalesFixture fixture;
  setUp(() => fixture = SalesFixture());
  tearDown(() => fixture.dispose());

  test(
      'lost invoice reply retains its operation identity across controller recreation',
      () async {
    await fixture.login();
    fixture.timeoutOnce = true;
    await expectLater(
        fixture.client().post('create/instant/sale',
            data: {'product_id': 1, 'quantity': 2}),
        throwsA(anything));
    final lost = fixture.requests.last.headers['X-Operation-ID'];
    expect(lost, isA<String>());
    await fixture
        .client()
        .post('create/instant/sale', data: {'quantity': 2, 'product_id': 1});
    expect(fixture.requests.last.headers['X-Operation-ID'], lost);
    await fixture
        .client()
        .post('create/instant/sale', data: {'product_id': 1, 'quantity': 2});
    expect(fixture.requests.last.headers['X-Operation-ID'], isNot(lost));
  });

  test('POST invoice reads have no write key and sales writes have one',
      () async {
    await fixture.login();
    await fixture
        .client()
        .post('get/instant/sale/invoice', data: {'instant_sale_id': 1});
    expect(
        fixture.requests.last.headers.containsKey('X-Operation-ID'), isFalse);
    await fixture.client().post('sales/order', data: {'items': []});
    expect(fixture.requests.last.headers['X-Operation-ID'], isA<String>());
    expect(fixture.requests.last.headers['X-Store-ID'],
        PlatformRuntime.lease!.storeId);
    expect(EmployeeOperationRequests.allows('POST', 'sales/orders/purge'),
        isFalse);
    expect(
        SalesOperationRoutes.allows('GET', 'sales/daily-sessions/0'), isFalse);
    expect(
        SalesOperationRoutes.allows(
            'GET', 'sales/daily-sessions/1/close-payload'),
        isTrue);
  });
}
