import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:doctorbike/core/databases/api/api_consumer.dart';
import 'package:doctorbike/features/admin/accounting_reports/data/financial_accounting_api_service.dart';
import 'package:doctorbike/features/admin/accounting_reports/presentation/controllers/financial_accounting_controller.dart';
import 'package:doctorbike/features/admin/accounting_reports/presentation/views/accounting_report_chart.dart';
import 'package:doctorbike/features/admin/accounting_reports/presentation/views/financial_accounting_export.dart';
import 'package:doctorbike/features/admin/accounting_reports/presentation/views/financial_accounting_screen.dart';
import 'package:doctorbike/routes/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;

import 'helpers/accounting_printing_stub.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('ReportAlmarai')
          ..addFont(
              rootBundle.load('assets/fonts/Almarai/Almarai-Regular.ttf')))
        .load();
  });
  setUpAll(() async {
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    installAccountingPrintingStub();
    Get.testMode = true;
    Get.reset();
  });
  tearDown(Get.reset);

  FinancialAccountingController controller(_SummaryApi api) =>
      FinancialAccountingController(
        service: FinancialAccountingApiService(api: api),
        type: 'expenses-summary',
        savedFilters: {..._filters, 'box_id': '1', 'include_opening': 1},
      );

  test(
      'summary exports and drilldown use applied filters and real account links',
      () async {
    final api = _SummaryApi();
    final c = controller(api)..onInit();
    await Future<void>.delayed(Duration.zero);
    expect(api.request!['include_opening'], 0);
    expect(c.openingVisible, isFalse);
    expect(c.summaryCards['صافي مصروف الفترة'], '100.00');
    expect(c.cells(c.rows.first), contains('160.00%'));
    expect(c.cells(c.rows.last), contains('-60.00%'));
    expect(c.cells(c.rows.last), contains('غير مرتبط'));
    c.changed(() {
      c.currency = 'دولار';
      c.boxId = '2';
    });
    final link = c.expenseDrilldown(c.rows.first);
    expect(link['box_id'], '1');
    expect(link['currency'], 'شيكل');
    expect(link['category_key'], 'electricity');
    final document = FinancialAccountingExport.document(c);
    expect(document.currency, 'شيكل');
    expect(document.rows.last.last, '100.00%');
    expect(document.charts.first.entries.single.values, [160.0]);
    final csv = FinancialAccountingExport.buildCsv(c);
    expect(csv, contains('-60.00%'));
    expect(csv, contains('6000'));
    final pdf = await FinancialAccountingExport.buildPdf(c);
    expect(pdf.take(4), [37, 80, 68, 70]);
  });

  test(
      'zero and negative totals export undefined percentages and no positive top',
      () async {
    for (final total in [0, -10]) {
      final c = controller(_SummaryApi()..total = total)..onInit();
      await Future<void>.delayed(Duration.zero);
      expect(c.totalCells.last, '—');
      expect(c.cells(c.rows.single).last, '—');
      expect(
          FinancialAccountingExport.document(c).charts.first.entries, isEmpty);
      expect(await FinancialAccountingExport.buildPdf(c), isNotEmpty);
    }
  });

  for (final width in [320.0, 1280.0]) {
    testWidgets('summary fits $width and opens the selected expense statement',
        (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = Get.put(controller(_SummaryApi()), tag: 'expenses-summary');
      Map? arguments;
      final boundary = GlobalKey();
      await tester.pumpWidget(GetMaterialApp(
        locale: const Locale('ar'),
        theme: ThemeData(fontFamily: 'ReportAlmarai'),
        home: RepaintBoundary(
          key: boundary,
          child: const FinancialAccountingScreen(type: 'expenses-summary'),
        ),
        getPages: [
          GetPage(
            name: AppRoutes.EXPENSEACCOUNTINGSCREEN,
            page: () {
              arguments = Get.arguments as Map;
              return const Scaffold(body: Text('حركات البند المختار'));
            },
          ),
        ],
      ));
      await settleAccountingPreview(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('احتساب الرصيد المدور'), findsNothing);
      expect(find.textContaining('غير متوفر حاليًا:'), findsOneWidget);
      if (width > 1000) {
        expect(tester.widget<Text>(find.text('-60.00%')).textDirection,
            TextDirection.ltr);
      }
      final evidence = Platform.environment['ACCOUNTING_REPORT_EVIDENCE_DIR'];
      if (evidence != null) {
        await tester.runAsync(() async {
          await Directory(evidence).create(recursive: true);
          final render = boundary.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$evidence/expense-summary-${width.toInt()}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
          await File('$evidence/expense-summary.pdf')
              .writeAsBytes(await FinancialAccountingExport.buildPdf(c));
          await File('$evidence/expense-summary.csv')
              .writeAsString(FinancialAccountingExport.buildCsv(c));
        });
      }
      await revealAccountingDetail(tester, find.text('تفصيل المصروفات'));
      await revealAccountingDetail(tester, find.text('الكهرباء').first);
      await tester.tap(find.text('الكهرباء').first);
      await tester.pumpAndSettle();
      expect(find.text('حركات البند المختار'), findsOneWidget);
      expect(arguments!['category_key'], 'electricity');
      expect(arguments!['box_id'], '1');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty summary shows zero totals without invented chart values',
      (tester) async {
    Get.put(controller(_SummaryApi()..empty = true), tag: 'expenses-summary');
    await tester.pumpWidget(const GetMaterialApp(
        home: FinancialAccountingScreen(type: 'expenses-summary')));
    await settleAccountingPreview(tester);
    await revealAccountingDetail(tester, find.text('تفصيل المصروفات'));
    await revealAccountingDetail(
        tester, find.text('لا توجد حركات ضمن الفترة المختارة'));
    expect(find.text('لا توجد حركات ضمن الفترة المختارة'), findsOneWidget);
    await revealAccountingDetail(
        tester, find.byType(AccountingReportChartView).last);
    expect(tester.takeException(), isNull);
  });
}

const _filters = {
  'from_date': '2026-11-01',
  'to_date': '2026-11-30',
  'currency': 'شيكل',
};

class _SummaryApi extends Fake implements ApiConsumer {
  Map<String, dynamic>? request;
  int total = 100;
  bool empty = false;

  @override
  Future<dynamic> get(String path,
      {Object? data,
      Options? options,
      Map<String, dynamic>? queryParameters}) async {
    request = queryParameters;
    final positive = total > 0;
    final rows = empty
        ? <Map<String, dynamic>>[]
        : [
            {
              'key': 'electricity',
              'section': 'expense',
              'label': 'الكهرباء',
              'account_codes': ['6000'],
              'unlinked_movement_count': 0,
              'movement_count': 3,
              'debit': positive ? 200 : 50,
              'credit': positive ? 40 : 50 - total,
              'balance': positive ? 160 : total,
              'percent': positive ? 160 : null,
            },
            if (positive)
              {
                'key': 'rent',
                'section': 'expense',
                'label': 'الإيجار',
                'account_codes': [],
                'unlinked_movement_count': 1,
                'movement_count': 1,
                'debit': 0,
                'credit': 60,
                'balance': -60,
                'percent': -60,
              },
          ];
    return Response<dynamic>(requestOptions: RequestOptions(path: path), data: {
      'status': 'success',
      'data': {
        'filters': {...queryParameters!, 'include_opening': false},
        'currency': queryParameters['currency'],
        'rows': rows,
        'top_expenses': empty || !positive ? [] : [rows.first],
        'summary': {
          'period_total': empty ? 0 : total,
          'debit': empty ? 0 : (positive ? 200 : 50),
          'credit': empty ? 0 : (positive ? 100 : 50 - total),
          'movement_count': empty ? 0 : (positive ? 4 : 3),
          'category_count': rows.length,
        },
        'categories': [
          {'key': 'electricity', 'name': 'الكهرباء'}
        ],
        'boxes': [
          {'key': '1', 'name': 'الصندوق الرئيسي'}
        ],
        'unavailable_fields': [
          'مراكز التكلفة',
          'تفصيل طرق الدفع',
          'الميزانية المعتمدة ونسبة الصرف منها'
        ],
        'notes': [
          'بيانات توضيحية للاختبار وليست بيانات المحل.',
          'النسبة من صافي الفترة وقد تتجاوز 100% بسبب التسويات. لا تحسب عند صافي صفري أو سالب.',
          'غير متوفر حاليًا: مراكز التكلفة وطرق الدفع والميزانية.',
        ],
      },
    });
  }
}
