import 'package:doctorbike/features/admin/sales/data/datasources/sales_datasources.dart';
import 'package:doctorbike/features/admin/sales/data/models/product_model.dart';
import 'package:doctorbike/features/admin/sales/presentation/controllers/sales_controller.dart';
import 'package:doctorbike/features/admin/sales/presentation/widgets/new_instant_sale/sale_sentence_dialog.dart';
import 'package:doctorbike/translation/en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Sales extends GetxController implements SalesController {
  @override
  Future<List<ProductPasteLineSuggestion>> suggestSaleSentence(
      String text) async {
    return const [
      ProductPasteLineSuggestion(
        index: 0,
        rawLine: '2 rear brakes',
        searchText: 'rear brakes',
        quantity: 2,
        normalizedAlias: 'rear brakes',
        suggestions: [
          ProductPasteSuggestion(
            product: ProductModel(
                id: '1', nameAr: 'Logan rear brake', stock: '3', projects: []),
            score: 150,
            reason: '',
          ),
          ProductPasteSuggestion(
            product: ProductModel(
                id: '2', nameAr: 'Zup rear brake', stock: '7', projects: []),
            score: 140,
            reason: '',
          ),
        ],
      ),
    ];
  }

  @override
  double catalogUnitPriceForProduct(
    ProductModel product, {
    int quantity = 1,
    double? variantRetailPrice,
    double? variantWholesalePrice,
  }) =>
      25;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Translations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {'en_US': en};
}

void main() {
  testWidgets('a sentence suggests choices without selecting or saving a sale',
      (tester) async {
    Get.testMode = true;
    addTearDown(Get.reset);
    List<SaleSentenceSelection>? picks;
    await tester.pumpWidget(GetMaterialApp(
      locale: const Locale('en', 'US'),
      translations: _Translations(),
      home: Scaffold(body: Builder(builder: (context) {
        return TextButton(
          onPressed: () async =>
              picks = await showSaleSentenceDialog(context, _Sales()),
          child: const Text('Open'),
        );
      })),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2 rear brakes');
    await tester.tap(find.text('Suggest products'));
    await tester.pumpAndSettle();
    expect(find.text('Logan rear brake'), findsOneWidget);
    expect(find.text('Zup rear brake'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    expect(picks, isNull);

    await tester.tap(find.text('Zup rear brake'));
    await tester.pumpAndSettle();
    final alias = find.text('Remember this name for the product in this store');
    await tester.ensureVisible(alias);
    await tester.tap(alias);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to cart (1)'));
    await tester.pumpAndSettle();
    expect(picks?.single.product.id, '2');
    expect(picks?.single.quantity, 2);
    expect(picks?.single.alias, 'rear brakes');
  });
}
