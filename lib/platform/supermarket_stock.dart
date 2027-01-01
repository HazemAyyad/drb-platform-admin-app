part of 'supermarket_workspace.dart';

extension _MarketStock on _SupermarketWorkspaceState {
  Widget _query({bool scanner = false}) => TextField(
        controller: _search,
        focusNode: scanner ? _searchFocus : null,
        maxLength: 140,
        onChanged: (_) {
          _typing?.cancel();
          _typing = Timer(
              const Duration(milliseconds: 240), () => unawaited(_catalog()));
        },
        onSubmitted: scanner ? _scan : (_) => unawaited(_catalog()),
        decoration: InputDecoration(
          labelText:
              scanner ? 'اسم الصنف أو رقم الباركود' : 'ابحث بالاسم أو الباركود',
          prefixIcon: const Icon(Icons.search),
          counterText: '',
        ),
      );

  Future<void> _scan(String input) async {
    final value = input.trim();
    if (value.isEmpty) return;
    _typing?.cancel();
    try {
      final result = await _get('products', {'search': value});
      if (!mounted ||
          _section != _Section.cashier ||
          _search.text.trim() != value) return;
      final matches = _rows(result['products']);
      final exact =
          matches.where((product) => product['barcode'] == value).firstOrNull;
      if (exact != null) {
        _add(exact);
        _search.clear();
        _searchFocus.requestFocus();
      }
      await _catalog();
    } catch (error) {
      if (mounted) _notice(_error(error));
    }
  }

  Widget _catalogStatus() => Column(children: [
        if (_searching) const LinearProgressIndicator(),
        if (_catalogFailure != null) _failureCard(_catalogFailure!, _catalog),
        if (!_searching && _catalogFailure == null && _products.isEmpty)
          _empty('ما في منتجات مطابقة. أضف أول منتج من شاشة المخزون.'),
        if (_more)
          TextButton(
              onPressed: _searching ? null : () => _catalog(next: true),
              child: const Text('عرض المزيد')),
      ]);

  Widget _stock() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _heading(
            'المنتجات والمخزون',
            'الباركود، أسعار البيع، ووحدات الشراء.',
            FilledButton.icon(
                onPressed: _editProduct,
                icon: const Icon(Icons.add),
                label: const Text('إضافة منتج'))),
        _card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _query(),
          const SizedBox(height: 12),
          for (final product in _products)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: _card(
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                          width: 205,
                          child: Row(children: [
                            _photo(product['image']),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text('${product['name']}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  Text(
                                      '${product['category']} · ${product['barcode']}'),
                                ])),
                          ])),
                      Text(_money(_int(product['price_minor']))),
                      _badge('${product['balance']} وحدة'),
                      Text('${product['units_per_pack']} في العبوة'),
                      OutlinedButton(
                          onPressed: () => _editProduct(product),
                          child: const Text('تعديل')),
                    ],
                  ),
                  padding: 9,
                )),
          _catalogStatus(),
        ])),
      ]);

  Future<void> _editProduct([_Data? product]) async {
    final name = TextEditingController(text: product?['name'] as String?);
    final barcode = TextEditingController(text: product?['barcode'] as String?);
    final category =
        TextEditingController(text: product?['category'] as String?);
    final price = TextEditingController(
        text: product == null ? '' : _decimal(_int(product['price_minor'])));
    final pack =
        TextEditingController(text: '${product?['units_per_pack'] ?? 1}');
    String? image = product?['image'] as String?;
    String? imageMessage;
    try {
      final result = await _form(
          product == null ? 'إضافة منتج' : 'تعديل المنتج',
          (change, pending) => [
                _photo(image, full: true, size: 110),
                Wrap(children: [
                  TextButton.icon(
                      onPressed: () async {
                        try {
                          final selected = await FilePicker.platform.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
                              withData: true);
                          if (selected == null || !mounted || !_dialog) return;
                          final bytes = selected.files.single.bytes;
                          change(() {
                            imageMessage =
                                bytes == null || bytes.length > 185000
                                    ? 'اختر صورة بحجم 180 كيلوبايت أو أقل.'
                                    : null;
                            if (imageMessage == null)
                              image = base64Encode(bytes!);
                          });
                        } catch (_) {
                          if (mounted && _dialog)
                            change(() => imageMessage = 'تعذّر فتح الصورة.');
                        }
                      },
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('اختيار صورة')),
                  if (image != null)
                    TextButton(
                        onPressed: () => change(() => image = null),
                        child: const Text('حذف الصورة')),
                ]),
                if (imageMessage != null) Text(imageMessage!),
                _field(name, 'اسم المنتج', max: 140),
                _field(barcode, 'الباركود', max: 40),
                _field(category, 'القسم', max: 80),
                _field(price, 'سعر بيع الوحدة', numeric: true),
                _field(pack, 'حبات في العبوة', numeric: true),
              ], () {
        final minor = _minor(price.text);
        final units = int.tryParse(pack.text);
        if ([name, barcode, category]
                .any((field) => field.text.trim().isEmpty) ||
            minor == null ||
            units == null ||
            units < 1 ||
            units > 10000) return null;
        return {
          if (product != null) 'id': product['id'],
          'name': name.text.trim(),
          'barcode': barcode.text.trim(),
          'category': category.text.trim(),
          'price_minor': minor,
          'units_per_pack': units,
          'image': image,
        };
      }, 'product', save: 'حفظ المنتج');
      if (result == null || !mounted) return;
      _notice('تم حفظ المنتج.');
      await _refresh(initial: false);
    } finally {
      _disposeFields([name, barcode, category, price, pack]);
    }
  }

  Widget _receiving() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _heading('استلام بضاعة', 'أضف الكمية المستلمة بوحدات المخزون.'),
        _split(
            _card(Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _query(),
                  for (final product in _products)
                    ListTile(
                        leading: _photo(product['image']),
                        title: Text('${product['name']}'),
                        subtitle: Text(
                            'الرصيد ${product['balance']} · ${product['units_per_pack']} في العبوة'),
                        trailing: const Icon(Icons.add_circle_outline),
                        onTap: () => _receive(product)),
                  _catalogStatus(),
                ])),
            _card(const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('كيف تنحسب الكمية؟',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  SizedBox(height: 8),
                  Text(
                      'إذا العبوة فيها 12 وحدة واستلمت عبوتين، المخزون يزيد 24 وحدة. حجم العبوة موجود في شاشة المنتجات.'),
                ]))),
      ]);

  Future<void> _receive(_Data product) async {
    final quantity = TextEditingController(text: '1');
    final cost = TextEditingController();
    var unit = 'unit';
    try {
      final result = await _form(
          'استلام بضاعة',
          (change, pending) => [
                ListTile(
                    leading: _photo(product['image']),
                    title: Text('${product['name']}')),
                DropdownButtonFormField(
                    initialValue: unit,
                    decoration:
                        const InputDecoration(labelText: 'وحدة الاستلام'),
                    items: const [
                      DropdownMenuItem(value: 'unit', child: Text('وحدة')),
                      DropdownMenuItem(
                          value: 'pack', child: Text('عبوة / كرتونة'))
                    ],
                    onChanged: (value) => change(() => unit = value ?? 'unit')),
                _field(quantity, 'الكمية المستلمة',
                    numeric: true, onChanged: (_) => change(() {})),
                _field(cost, 'تكلفة شراء الحبة · اختياري', numeric: true),
                _badge(
                    'رح ينضاف ${(int.tryParse(quantity.text) ?? 0) * (unit == 'pack' ? _int(product['units_per_pack']) : 1)} وحدة للمخزون'),
              ], () {
        final value = int.tryParse(quantity.text);
        final unitCost = _minor(cost.text);
        return value == null ||
                value < 1 ||
                (cost.text.trim().isNotEmpty && unitCost == null)
            ? null
            : {
                'product_id': product['id'],
                'quantity': value,
                'unit': unit,
                'cost_minor': unitCost
              };
      }, 'receive', save: 'تسجيل الاستلام');
      if (result == null || !mounted) return;
      _notice('تم استلام ${result['units']} وحدة.');
      await _refresh(initial: false);
    } finally {
      _disposeFields([quantity, cost]);
    }
  }

  Widget _field(TextEditingController controller, String label,
          {bool numeric = false, int? max, ValueChanged<String>? onChanged}) =>
      Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextField(
            controller: controller,
            keyboardType: numeric
                ? const TextInputType.numberWithOptions(decimal: true)
                : null,
            textDirection: numeric ? TextDirection.ltr : null,
            maxLength: max,
            onChanged: onChanged,
            decoration: InputDecoration(labelText: label, counterText: ''),
          ));

  void _disposeFields(List<TextEditingController> controllers) {
    // The outgoing dialog remains mounted during its reverse transition.
    Timer(const Duration(milliseconds: 350), () {
      for (final controller in controllers) {
        controller.dispose();
      }
    });
  }
}
