import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/sales_policy_screen.dart';
import 'package:doctorbike/platform/tenant_scope.dart';

const shop = '11111111-1111-4111-8111-111111111111';

class PolicyAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Completer<void>? hold;
  bool conflict = false, wrongShop = false;
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream,
      Future<void>? cancelFuture) async {
    requests.add(options);
    await hold?.future;
    final data = options.method == 'GET'
        ? {
            'settings': {'sales_mode': 'both', 'version': 'a' * 64},
            'page': 1,
            'has_more': false,
            'listings': [
              {
                'id': 1,
                'product_name': 'Synthetic product',
                'product_code': 'TEST1',
                'version': 'b' * 64,
                'minimum_sale_quantity': 1,
                'retail_enabled': true,
                'wholesale_enabled': true,
                'wholesale_min_quantity': null,
                'wholesale_eligibility': 'approved_accounts'
              }
            ],
          }
        : {
            ...Map<String, dynamic>.from(
                options.data['listing'] ?? options.data['settings']),
            'version': 'c' * 64
          };
    return ResponseBody.fromString(
        jsonEncode({'store_id': wrongShop ? 'other-shop' : shop, 'data': data}),
        conflict && options.method == 'PUT' ? 409 : 200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
          'x-store-id': [wrongShop ? 'other-shop' : shop]
        });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late PolicyAdapter fixture;
  late Dio client;
  setUp(() {
    Get.testMode = true;
    PlatformRuntime.invalidate();
    PlatformRuntime.environment =
        PlatformEnvironment('https://platform.example/');
    PlatformRuntime.lease = TenantLease(
        storeId: shop,
        accountId: 'owner',
        token: 'synthetic-owner-token',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        epoch: PlatformRuntime.epoch);
    fixture = PolicyAdapter();
    client = PlatformRuntime.createTenantClient()..httpClientAdapter = fixture;
  });
  tearDown(() {
    client.close(force: true);
    PlatformRuntime.invalidate();
    PlatformRuntime.environment = null;
    Get.reset();
  });
  Future<void> open(WidgetTester tester,
      {String language = 'ar', bool dark = false}) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(GetMaterialApp(
        locale: Locale(language),
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!),
        home: SalesPolicyScreen(client: client)));
    await tester.pumpAndSettle();
  }

  Future<void> saveProduct(WidgetTester tester) async {
    final button = find.byKey(const Key('policy-save-product'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'owner saves 5 minimum and 10 threshold without any financial price or stock field',
      (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('policy-minimum')), '5');
    await tester.enterText(find.byKey(const Key('policy-threshold')), '10');
    await saveProduct(tester);
    final request = fixture.requests.singleWhere((r) => r.method == 'PUT');
    expect(request.headers['X-Store-ID'], shop);
    expect(request.data['listing']['minimum_sale_quantity'], 5);
    expect(request.data['listing']['wholesale_min_quantity'], 10);
    expect(
        request.data['listing']['wholesale_eligibility'], 'approved_accounts');
    expect((request.data['listing'] as Map).keys.toSet(), {
      'id',
      'minimum_sale_quantity',
      'retail_enabled',
      'wholesale_enabled',
      'wholesale_min_quantity',
      'wholesale_eligibility'
    });
    expect(find.byKey(const Key('policy-saved')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'invalid minimum never sends and unknown save receipt requires reload',
      (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('policy-minimum')), '0');
    await saveProduct(tester);
    expect(fixture.requests.where((r) => r.method == 'PUT'), isEmpty);
    await tester.enterText(find.byKey(const Key('policy-minimum')), '5');
    fixture.conflict = true;
    await saveProduct(tester);
    expect(find.byKey(const Key('policy-error')), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('policy-save-product')))
            .onPressed,
        isNull);
  });
  testWidgets(
      'cross-shop response is refused before presenting editable fields',
      (tester) async {
    fixture.wrongShop = true;
    await open(tester);
    expect(find.byKey(const Key('policy-minimum')), findsNothing);
    expect(find.byKey(const Key('policy-error')), findsOneWidget);
  });
  test('new allowlist admits only GET and PUT for the exact policy path',
      () async {
    for (final method in ['POST', 'DELETE', 'PATCH']) {
      await expectLater(
          client.request('online-store/sales-policy',
              options: Options(method: method)),
          throwsA(isA<DioException>()));
    }
    await expectLater(client.get('online-store/sales-policy/extra'),
        throwsA(isA<DioException>()));
    expect(fixture.requests, isEmpty);
  });
  for (final language in ['ar', 'en', 'he']) {
    for (final dark in [false, true]) {
      testWidgets(
          'owner policy form remains usable $language dark=$dark large text',
          (tester) async {
        await open(tester, language: language, dark: dark);
        await tester
            .ensureVisible(find.byKey(const Key('policy-save-product')));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
