import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:doctorbike/platform/restaurant_workspace.dart';

class _DiningAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Map<String, dynamic>? order;
  bool failSend = true;
  final _menu = {
    'id': 1,
    'name': 'برغر دجاج',
    'category': 'وجبات',
    'station': 'grill',
    'price_minor': 2600,
    'large_minor': 500,
    'extra_minor': 300,
    'active': true,
  };

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream,
      Future<void>? cancelFuture) async {
    requests.add(options);
    final endpoint = options.uri.path.split('/').last;
    final data = options.data as Map<String, dynamic>?;
    Map<String, dynamic> response;
    switch (endpoint) {
      case 'report':
        response = {
          'currency': 'ILS',
          'open': 0,
          'ready': 0,
          'late': 0,
          'delivered': 0,
          'week': [
            for (int day = 1; day <= 7; day++)
              {'day': '2026-12-0$day', 'net_minor': day * 25}
          ]
        };
      case 'tables':
        response = {
          'currency': 'ILS',
          'tables': [
            {
              'id': 1,
              'name': 'طاولة 1',
              'capacity': 4,
              'reserved': false,
              'order': order
            },
            {
              'id': 2,
              'name': 'طاولة 2',
              'capacity': 2,
              'reserved': false,
              'order': null
            },
          ]
        };
      case 'menu':
        response = {
          'items': [_menu],
          'more': false
        };
      case 'send':
        if (failSend) {
          failSend = false;
          throw DioException(
              requestOptions: options, type: DioExceptionType.connectionError);
        }
        final item =
            Map<String, dynamic>.from((data!['items'] as List).single as Map);
        order = {
          'id': 1,
          'revision': 1,
          'channel': data['channel'],
          'table_id': data['table_id'],
          'status': 'new',
          'items': [
            {...item, 'name': _menu['name'], 'station': 'grill'}
          ],
          'paid_minor': 0,
          'total_minor': item['unit_minor'],
          'sent_epoch': 100,
          'created_at': '2026-12-31',
          'payments': <Map<String, dynamic>>[]
        };
        response = {'order': order};
      case 'kitchen':
        response = {
          'server_time': 225,
          'orders': [
            if (order != null && order!['status'] != 'delivered') order
          ]
        };
      case 'orders':
        response = options.queryParameters.containsKey('id')
            ? {'order': order}
            : {
                'orders': [if (order != null) order],
                'more': false
              };
      case 'advance':
        order!['status'] = order!['status'] == 'new' ? 'preparing' : 'ready';
        order!['revision'] = (order!['revision'] as int) + 1;
        response = {'order': order};
      case 'pay':
        final payments = order!['payments'] as List;
        payments.add(
            {'method': data!['method'], 'amount_minor': data['amount_minor']});
        order!['split_size'] = data['split_size'];
        order!['paid_minor'] =
            (order!['paid_minor'] as int) + (data['amount_minor'] as int);
        order!['revision'] = (order!['revision'] as int) + 1;
        response = {'order': order};
      case 'deliver':
        order!['status'] = 'delivered';
        response = {'order': order};
      default:
        throw StateError('Unexpected endpoint: $endpoint');
    }
    return ResponseBody.fromString(jsonEncode(response), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets(
    'restaurant accepts and retries an order, prepares, pays and delivers it',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final transport = _DiningAdapter();
      final client = Dio(BaseOptions(baseUrl: 'https://example.test/api/'))
        ..httpClientAdapter = transport;
      addTearDown(() => client.close(force: true));
      await tester.pumpWidget(MaterialApp(
          home: RestaurantWorkspace(
        storeName: 'مطعم الدار',
        role: 'مالك',
        client: client,
        onChooseStore: () {},
        onLogout: () {},
      )));
      await tester.pumpAndSettle();
      expect(find.text('حركة المبيعات · آخر 7 أيام'), findsOneWidget);
      await tester.tap(find.text('طلب جديد'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('برغر دجاج'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.widgetWithText(TextField, 'ملاحظة للمطبخ'), 'بدون بصل');
      await tester.tap(find.text('إضافة للطلب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إرسال للمطبخ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إرسال للمطبخ').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pumpAndSettle();
      expect(
          transport.requests.where((r) => r.uri.path.endsWith('/send')).length,
          2);
      expect(find.textContaining('بدون بصل'), findsOneWidget);
      for (final stage in ['بدء التحضير', 'الطلب كامل جاهز']) {
        await tester.tap(find.widgetWithText(FilledButton, stage));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, stage).last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('الدفع والتسليم'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('دفع الحساب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل الدفعة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسليم الطلب'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'تسليم الطلب'));
      await tester.pumpAndSettle();
      expect(transport.order?['status'], 'delivered');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'mobile restaurant opens the floor and selects an available table',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final client = Dio(BaseOptions(baseUrl: 'https://example.test/api/'))
        ..httpClientAdapter = _DiningAdapter();
      addTearDown(() => client.close(force: true));
      await tester.pumpWidget(MaterialApp(
          home: RestaurantWorkspace(
        storeName: 'مطعم الدار',
        role: 'مالك',
        client: client,
        onChooseStore: () {},
        onLogout: () {},
      )));
      await tester.pumpAndSettle();
      expect(find.byType(DropdownButton<dynamic>), findsNothing);
      await tester.tap(find.widgetWithText(NavigationDestination, 'الطاولات'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'floor');
      await tester.tap(find.text('طاولة 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('فتح طلب'));
      await tester.pumpAndSettle();
      expect(find.text('اختيار الطاولة'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'order form');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
