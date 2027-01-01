import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/restaurant_workspace.dart';
import 'package:doctorbike/platform/supermarket_workspace.dart';

class DesignAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream,
      Future<void>? cancelFuture) async {
    final action = options.uri.path.split('/').last;
    final data = switch (action) {
      'overview' => {
          'currency': 'ILS',
          'shift': {'id': 1},
          'holds': []
        },
      'tables' => {'currency': 'ILS', 'tables': []},
      'report' => {
          'currency': 'ILS',
          'open': 8,
          'ready': 3,
          'late': 2,
          'held': 3,
          'low_stock': 5,
          'profit_minor': 32000,
          'week': [
            for (var i = 0; i < 7; i++)
              {
                'day': '2027-01-0${i + 1}',
                'net_minor': [
                  52000,
                  68000,
                  59000,
                  76000,
                  69000,
                  98000,
                  128000
                ][i]
              }
          ]
        },
      _ => <String, dynamic>{},
    };
    return ResponseBody.fromString(jsonEncode(data), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Almarai')
      ..addFont(rootBundle.load('assets/fonts/Almarai/Almarai-Regular.ttf'));
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  for (final restaurant in [true, false]) {
    for (final desktop in [false, true]) {
      testWidgets(
          '${restaurant ? 'restaurant' : 'market'} ${desktop ? 'desktop' : 'mobile'} dashboard and account',
          (tester) async {
        await tester.binding.setSurfaceSize(
            desktop ? const Size(1440, 900) : const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final client = Dio()..httpClientAdapter = DesignAdapter();
        final screen = restaurant
            ? RestaurantWorkspace(
                client: client,
                storeName: 'ماريو توست',
                role: 'مالك',
                userName: 'حازم',
                onProfile: () {},
                onChooseStore: () {},
                onLogout: () {})
            : SupermarketWorkspace(
                client: client,
                storeName: 'Nesto',
                role: 'مالك',
                userName: 'حازم',
                onProfile: () {},
                onChooseStore: () {},
                onLogout: () {});
        await tester.pumpWidget(MaterialApp(
            home: RepaintBoundary(
                key: const ValueKey('capture'), child: screen)));
        await tester.runAsync(() async {
          await precacheImage(
              const AssetImage('assets/images/activity_toast.png'),
              tester.element(find.byType(MaterialApp)));
          await precacheImage(
              const AssetImage('assets/images/activity_groceries.png'),
              tester.element(find.byType(MaterialApp)));
        });
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('ملخص اليوم'), findsOneWidget);
        expect(find.text('التنبيهات'), findsOneWidget);
        await expectLater(
            find.byKey(const ValueKey('capture')),
            matchesGoldenFile(
                'activity_goldens/${restaurant ? 'restaurant' : 'market'}-${desktop ? 'desktop' : 'mobile'}.png'));
        await tester.tap(find.text('حازم'));
        await tester.pumpAndSettle();
        expect(find.text('الملف الشخصي'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
