import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../../../platform/tenant_scope.dart';
import '../../../data/datasources/sales_datasources.dart';
import '../../../data/models/product_model.dart';
import '../../controllers/sales_controller.dart';
import '../../utils/sales_amount_format.dart';

typedef SaleSentenceSelection = ({
  ProductModel product,
  int quantity,
  String? alias,
});

Future<List<SaleSentenceSelection>?> showSaleSentenceDialog(
  BuildContext context,
  SalesController sales,
) =>
    showDialog<List<SaleSentenceSelection>>(
      context: context,
      builder: (_) => _SaleSentenceDialog(sales: sales),
    );

class _SaleSentenceDialog extends StatefulWidget {
  const _SaleSentenceDialog({required this.sales});

  final SalesController sales;

  @override
  State<_SaleSentenceDialog> createState() => _SaleSentenceDialogState();
}

class _SaleSentenceDialogState extends State<_SaleSentenceDialog> {
  final _text = TextEditingController();
  final _lease = PlatformRuntime.lease;
  final _selected = <int, ProductModel>{};
  final _remember = <int>{};
  List<ProductPasteLineSuggestion> _lines = [];
  bool _loading = false;
  String? _error;

  bool get _active =>
      mounted && (!PlatformRuntime.installed || PlatformRuntime.valid(_lease));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _suggest() async {
    if (_loading || !_active) return;
    final input = _text.text.trim();
    if (input.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _lines = [];
      _selected.clear();
      _remember.clear();
      _error = null;
    });
    try {
      final lines = await widget.sales.suggestSaleSentence(input);
      if (_active) {
        setState(() {
          _lines = lines;
          if (lines.isEmpty) _error = 'instantSalePasteListEmpty'.tr;
        });
      }
    } catch (error) {
      if (_active) setState(() => _error = error.toString());
    } finally {
      if (_active) setState(() => _loading = false);
    }
  }

  void _apply() {
    if (!_active || _loading || _selected.isEmpty) return;
    Navigator.pop(context, [
      for (final line in _lines)
        if (_selected[line.index] case final product?)
          (
            product: product,
            quantity: line.quantity,
            alias: _remember.contains(line.index) ? line.searchText : null,
          ),
    ]);
  }

  String _productDetails(ProductModel product, int quantity) {
    final stock = '${'saleSentenceStock'.tr}: ${product.stock}';
    if (product.hasVariants) {
      return '${product.displayProductCode} · $stock · ${'selectSizeColor'.tr}';
    }
    final price =
        widget.sales.catalogUnitPriceForProduct(product, quantity: quantity);
    return [
      product.displayProductCode,
      stock,
      if (price > 0) SalesAmountFormat.displayShekel(price),
    ].join(' · ');
  }

  Widget _line(ProductPasteLineSuggestion line) {
    final selected = _selected[line.index];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${line.searchText} × ${line.quantity}',
                style: Theme.of(context).textTheme.titleSmall),
            if (line.suggestions.isEmpty)
              Text('saleSentenceNoMatch'.tr)
            else
              for (final suggestion in line.suggestions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(selected?.id == suggestion.product.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked),
                  title: Text(suggestion.product.nameAr),
                  subtitle:
                      Text(_productDetails(suggestion.product, line.quantity)),
                  onTap: () => setState(() {
                    if (selected?.id == suggestion.product.id) {
                      _selected.remove(line.index);
                    } else {
                      _selected[line.index] = suggestion.product;
                    }
                    _remember.remove(line.index);
                  }),
                ),
            if (selected != null && line.searchText.length <= 255)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('saleSentenceRememberAlias'.tr),
                value: _remember.contains(line.index),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _remember.add(line.index);
                  } else {
                    _remember.remove(line.index);
                  }
                }),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('saleSentenceTitle'.tr),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _text,
                  enabled: !_loading,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 10000,
                  decoration: InputDecoration(
                    hintText: 'saleSentenceHint'.tr,
                    counterText: '',
                  ),
                  onChanged: (_) => setState(() {
                    _lines = [];
                    _selected.clear();
                    _remember.clear();
                    _error = null;
                  }),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _suggest,
                  icon: const Icon(Icons.search),
                  label: Text('instantSaleSuggestProducts'.tr),
                ),
                if (_loading) const LinearProgressIndicator(),
                if (_error case final error?)
                  Text(error,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (_lines.isNotEmpty) Text('saleSentenceChoose'.tr),
                for (final line in _lines) _line(line),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('cancel'.tr),
          ),
          FilledButton(
            onPressed: _selected.isEmpty || _loading ? null : _apply,
            child: Text(
                'saleSentenceAdd'.trParams({'count': '${_selected.length}'})),
          ),
        ],
      );
}
