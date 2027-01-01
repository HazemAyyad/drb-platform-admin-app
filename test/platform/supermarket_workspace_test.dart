import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:printing/src/interface.dart';

import 'package:doctorbike/platform/supermarket_workspace.dart';

class _ReceiptPrinter extends PrintingPlatform {
  Future<Uint8List>? captured;
  PdfPageFormat? paper;
  bool custom = false;

  @override
  Future<bool> layoutPdf(
      Printer? printer,
      LayoutCallback onLayout,
      String name,
      PdfPageFormat format,
      bool dynamicLayout,
      bool usePrinterSettings,
      OutputType outputType,
      bool forceCustomPrintPaper) async {
    paper = format;
    custom = forceCustomPrintPaper;
    captured = Future<Uint8List>.value(onLayout(format));
    await captured;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MarketAdapter implements HttpClientAdapter {
  int attempts = 0;
  final sales = <Object?>[];
  final _returns = <Map<String, dynamic>>[];
  Map<String, dynamic> get _invoice => {
        'id': 1,
        'total_minor': 750,
        'change_minor': 0,
        'created_at': '2026-12-31',
        'payments': {'cash': 750, 'card': 0, 'credit': 0},
        'lines': [
          {'id': 1, 'name': product['name'], 'quantity': 1, 'unit_minor': 750}
        ],
        'returns': _returns,
      };

  static const product = {
    'id': 1,
    'name': 'حليب كامل الدسم',
    'barcode': '7290001000011',
    'category': 'ألبان',
    'price_minor': 750,
    'balance': 12,
    'units_per_pack': 12,
  };

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream,
      Future<void>? cancelFuture) async {
    final endpoint = options.uri.path.split('/').last;
    Map<String, dynamic> result;
    switch (endpoint) {
      case 'overview':
        result = {
          'currency': 'ILS',
          'low_stock': 0,
          'holds': [],
          'shift': {'id': 1, 'opening_minor': 10000, 'expected_minor': 10000}
        };
      case 'products':
        result = {
          'products': [product],
          'categories': ['ألبان'],
          'more': false
        };
      case 'sale':
        sales.add(options.data);
        if (attempts++ == 0) {
          throw DioException(
              requestOptions: options, type: DioExceptionType.connectionError);
        }
        result = {'invoice': _invoice};
      case 'invoices':
        result = options.queryParameters.containsKey('id')
            ? {'invoice': _invoice}
            : {
                'invoices': [_invoice],
                'more': false
              };
      case 'return':
        final payload = options.data as Map<String, dynamic>;
        _returns
          ..clear()
          ..add({
            ...payload,
            'id': 1,
            'revision': (payload['revision'] as int) + 1
          });
        result = {'invoice': _invoice, 'return_id': 1};
      default:
        throw StateError('Unexpected endpoint: $endpoint');
    }
    return ResponseBody.fromString(jsonEncode(result), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets(
      'cashier renders catalog, retries unchanged payment and shows the receipt',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final adapter = _MarketAdapter();
    final client = Dio(BaseOptions(baseUrl: 'https://test.example/api/'))
      ..httpClientAdapter = adapter;
    addTearDown(() => client.close(force: true));
    await tester.pumpWidget(MaterialApp(
        home: SupermarketWorkspace(
      storeName: 'سوبرماركت الحي',
      role: 'مالك',
      client: client,
      onChooseStore: () {},
      onLogout: () {},
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابدأ بيع').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حليب كامل الدسم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('متابعة للدفع'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد الدفع'));
    await tester.pumpAndSettle();
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.text('تم الدفع · إيصال #1'), findsOneWidget);
    expect(adapter.sales, hasLength(2));
    expect(adapter.sales[0], equals(adapter.sales[1]));
    final original = PrintingPlatform.instance;
    final printer = _ReceiptPrinter();
    PrintingPlatform.instance = printer;
    addTearDown(() => PrintingPlatform.instance = original);
    await tester.runAsync(() async {
      await tester.tap(find.text('طباعة 80 مم'));
      expect(printer.paper?.width, closeTo(80 * PdfPageFormat.mm, .001));
      expect(printer.custom, isTrue);
      final bytes = await printer.captured!;
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
      const output = String.fromEnvironment('RETAIL_RECEIPT_OUTPUT');
      if (output.isNotEmpty) await File(output).writeAsBytes(bytes);
    });
    await tester.tap(find.text('إغلاق الإيصال'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الفواتير والمرتجعات').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('فاتورة #1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء مرتجع'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'كمية الإرجاع'), '1');
    await tester.enterText(
        find.widgetWithText(TextField, 'سبب المرتجع أو التعديل'), 'إرجاع وحدة');
    await tester.tap(find.text('حفظ المرتجع'));
    await tester.pumpAndSettle();
    expect(adapter._returns.first['payments'],
        {'cash': 750, 'card': 0, 'credit': 0});
    expect(find.text('مرتجع #1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'mobile supermarket keeps the activity header and catalog within the viewport',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = Dio(BaseOptions(baseUrl: 'https://test.example/api/'))
      ..httpClientAdapter = _MarketAdapter();
    addTearDown(() => client.close(force: true));
    await tester.pumpWidget(MaterialApp(
        home: SupermarketWorkspace(
      storeName: 'سوبرماركت الحي',
      role: 'مالك',
      client: client,
      onChooseStore: () {},
      onLogout: () {},
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابدأ بيع').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حليب كامل الدسم'));
    await tester.pumpAndSettle();
    expect(find.text('مراجعة الفاتورة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
