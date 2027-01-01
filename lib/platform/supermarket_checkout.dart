part of 'supermarket_workspace.dart';

extension _MarketCheckout on _SupermarketWorkspaceState {
  Widget _cashier() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _heading(
            'الكاشير',
            'امسح الباركود واضغط Enter، أو ابحث بالاسم.',
            OutlinedButton(
                onPressed: () => _navigate(_Section.invoices),
                child: const Text('الفواتير والمرتجعات'))),
        if (!_open) _card(_line('الوردية مغلقة', 'افتح الوردية قبل البيع.')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
              onPressed: _showHolds,
              icon: const Icon(Icons.pause_circle_outline),
              label: Text('المعلّقة (${_holds.length})')),
          OutlinedButton.icon(
              onPressed: () => showDialog<void>(
                  context: _themeContext,
                  builder: (context) => AlertDialog(
                        title: const Text('اختصارات الكاشير'),
                        content: const Text(
                            'F2  البحث أو الباركود\nF4  تعليق الفاتورة\nF6  استرجاع فاتورة\nF8  الزبون والخصم\nF9  الدفع'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('إغلاق'))
                        ],
                      )),
              icon: const Icon(Icons.keyboard_outlined),
              label: const Text('الاختصارات')),
          if (!_open)
            FilledButton(
                onPressed: () => _navigate(_Section.shift),
                child: const Text('فتح الوردية')),
        ]),
        const SizedBox(height: 12),
        _split(
            _card(Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _query(scanner: true),
                  if (_categories.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(children: [
                        for (final category in <String?>[null, ..._categories])
                          Padding(
                              padding: const EdgeInsetsDirectional.only(end: 7),
                              child: ChoiceChip(
                                label: Text(category ?? 'الكل'),
                                selected: _category == category,
                                onSelected: (_) {
                                  _update(() => _category = category);
                                  unawaited(_catalog());
                                },
                              )),
                      ]),
                    ),
                  if (_products.isNotEmpty)
                    LayoutBuilder(builder: (_, bounds) {
                      final columns = bounds.maxWidth >= 525 ? 3 : 2;
                      return GridView.builder(
                        itemCount: _products.length,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            mainAxisExtent: 194,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8),
                        itemBuilder: (context, index) {
                          final product = _products[index];
                          final enabled = _open && _int(product['balance']) > 0;
                          return Card(
                              child: InkWell(
                            onTap: enabled ? () => _add(product) : null,
                            borderRadius: BorderRadius.circular(15),
                            child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                        child: _photo(product['image'],
                                            full: true, size: 113)),
                                    const SizedBox(height: 6),
                                    Text('${product['name']}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 4),
                                    Row(children: [
                                      Expanded(
                                          child: Text(
                                              'متاح ${product['balance']}',
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall)),
                                      Text(_money(_int(product['price_minor'])),
                                          style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary)),
                                    ]),
                                  ],
                                )),
                          ));
                        },
                      );
                    }),
                  _catalogStatus(),
                ])),
            _card(Column(
                key: _basketKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    const Expanded(
                        child: Text('الفاتورة الحالية',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 18))),
                    _badge('$_count وحدة'),
                  ]),
                  Wrap(spacing: 8, children: [
                    OutlinedButton.icon(
                        onPressed: _buyer,
                        icon: const Icon(Icons.person_outline),
                        label: Text(
                            _customer.isEmpty ? 'الزبون / خصم' : _customer)),
                    OutlinedButton(
                        onPressed: _basket.isEmpty || !_open ? null : _hold,
                        child: const Text('تعليق')),
                    if (_holdId != null && _basket.isEmpty)
                      TextButton(
                          onPressed: () => _discardHold(_holdId!),
                          child: const Text('حذف المعلّقة')),
                  ]),
                  if (_basket.isEmpty)
                    _empty('الفاتورة فاضية. امسح الباركود أو اختر صنف.'),
                  for (final line in _basket.values)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          _photo(line.product['image'], size: 36),
                          const SizedBox(width: 6),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('${line.product['name']}'),
                                Text(_money(_discounted(
                                        _int(line.product['price_minor'])) *
                                    line.quantity)),
                              ])),
                          IconButton(
                              tooltip: 'إنقاص الكمية',
                              onPressed: () => _subtract(line),
                              icon: const Icon(Icons.remove)),
                          Text('${line.quantity}'),
                          IconButton(
                              tooltip: 'زيادة الكمية',
                              onPressed:
                                  _open ? () => _add(line.product) : null,
                              icon: const Icon(Icons.add)),
                        ])),
                  const Divider(),
                  if (_discount > 0) _line('خصم', '$_discount%'),
                  DecoratedBox(
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: Theme.of(_themeContext)
                            .colorScheme
                            .primaryContainer),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _line('المبلغ المطلوب', _money(_total))),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: _open && _basket.isNotEmpty ? _pay : null,
                      child: const Text('متابعة للدفع')),
                ]))),
      ]);

  void _add(_Data product) {
    if (!_open) return;
    final id = _int(product['id']);
    final line = _basket[id];
    if ((line?.quantity ?? 0) >= _int(product['balance'])) {
      _notice('الكمية المطلوبة أكبر من الرصيد المتاح.');
      return;
    }
    _update(
        () => _basket[id] = _BasketLine(product, (line?.quantity ?? 0) + 1));
  }

  void _subtract(_BasketLine line) {
    final id = _int(line.product['id']);
    _update(() {
      if (line.quantity > 1) {
        line.quantity--;
      } else {
        _basket.remove(id);
        _notice('تم حذف ${line.product['name']}.',
            action: SnackBarAction(
                label: 'تراجع',
                onPressed: () {
                  if (_section == _Section.cashier) _add(line.product);
                }));
      }
    });
  }

  Widget _bottomBasket() => Material(
      color: Theme.of(_themeContext).colorScheme.surface,
      elevation: 4,
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            Expanded(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('الفاتورة · $_count وحدة'),
                  Text(_money(_total),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold))
                ])),
            FilledButton(
                onPressed: () {
                  final anchor = _basketKey.currentContext;
                  if (anchor != null)
                    Scrollable.ensureVisible(anchor,
                        duration: MediaQuery.disableAnimationsOf(anchor)
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        alignment: .9);
                },
                child: const Text('مراجعة الفاتورة')),
          ])));

  _Data _draft() => {
        if (_holdId != null) 'hold_id': _holdId,
        'customer': _customer.isEmpty ? null : _customer,
        'discount': _discount,
        'lines': [for (final item in _basket.values) item.toJson()],
      };

  void _clearBill() => _update(() {
        _basket.clear();
        _customer = '';
        _discount = 0;
        _holdId = null;
      });

  Future<void> _buyer() async {
    if (_dialog) return;
    _dialog = true;
    final name = TextEditingController(text: _customer);
    final discount = TextEditingController(text: '$_discount');
    try {
      final ok = await showDialog<bool>(
          context: _themeContext,
          builder: (context) => StatefulBuilder(builder: (context, change) {
                final parsed = int.tryParse(discount.text);
                return AlertDialog(
                    title: const Text('الزبون والخصم'),
                    content: SizedBox(
                        width: 360,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          _field(name, 'اسم الزبون', max: 120),
                          _field(discount, 'خصم على كل وحدة (%)',
                              numeric: true, onChanged: (_) => change(() {})),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('رجوع')),
                      FilledButton(
                          onPressed: parsed == null || parsed < 0 || parsed > 99
                              ? null
                              : () => Navigator.pop(context, true),
                          child: const Text('تطبيق على الفاتورة')),
                    ]);
              }));
      if (ok == true && mounted)
        _update(() {
          _customer = name.text.trim();
          _discount = int.parse(discount.text);
        });
    } finally {
      _dialog = false;
      _disposeFields([name, discount]);
    }
  }

  Future<void> _hold() async {
    if (!_open || _basket.isEmpty) return;
    final draft = _draft();
    final result = await _form(
        'تعليق الفاتورة',
        (_, __) =>
            [_line('الكمية', '$_count'), _line('الإجمالي', _money(_total))],
        () => draft,
        'hold',
        save: 'تعليق الفاتورة');
    if (!mounted || result == null) return;
    _clearBill();
    _notice('تم تعليق الفاتورة رقم ${result['hold_id']}.');
    await _refresh(initial: false);
  }

  Future<void> _showHolds() async {
    if (_dialog) return;
    _dialog = true;
    (int, bool)? action;
    try {
      action = await showDialog<(int, bool)>(
          context: _themeContext,
          builder: (context) => AlertDialog(
                title: const Text('الفواتير المعلّقة'),
                content: SizedBox(
                    width: 380,
                    child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (_holds.isEmpty) _empty('ما في فواتير معلّقة.'),
                        if (_basket.isNotEmpty)
                          const Text(
                              'علّق الفاتورة الحالية قبل استرجاع فاتورة أخرى.'),
                        for (final hold in _holds)
                          ListTile(
                              title: Text('فاتورة #${hold['id']}'),
                              subtitle: Text(
                                  '${_map(hold['draft'])['customer'] ?? 'زبون نقدي'}'),
                              onTap: _basket.isNotEmpty || _holdId != null
                                  ? null
                                  : () => Navigator.pop(
                                      context, (_int(hold['id']), false)),
                              trailing: IconButton(
                                  tooltip: 'حذف الفاتورة المعلّقة',
                                  onPressed: _holdId == hold['id']
                                      ? null
                                      : () => Navigator.pop(
                                          context, (_int(hold['id']), true)),
                                  icon: const Icon(Icons.delete_outline))),
                      ]),
                    )),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('إغلاق'))
                ],
              ));
    } finally {
      _dialog = false;
    }
    if (!mounted || action == null) return;
    final (id, discard) = action;
    if (discard) {
      await _discardHold(id);
      return;
    }
    final hold = _holds.where((row) => row['id'] == id).firstOrNull;
    if (hold == null) return;
    final draft = _map(hold['draft']);
    _update(() {
      _holdId = id;
      _customer = draft['customer'] as String? ?? '';
      _discount = _int(draft['discount']);
      for (final row in _rows(draft['lines'])) {
        final product = _map(row['product']);
        final live =
            _products.where((item) => item['id'] == product['id']).firstOrNull;
        _basket[_int(row['product_id'])] = _BasketLine({
          ...?live,
          ...product,
          if (live?['image'] != null) 'image': live!['image'],
          'price_minor': row['price_minor'],
        }, _int(row['quantity']));
      }
    });
    _notice('تم استرجاع الفاتورة رقم $id.');
  }

  Future<void> _discardHold(int id) async {
    final result = await _form(
        'حذف الفاتورة المعلّقة',
        (_, __) => [Text('حذف الفاتورة رقم $id من المعلّقات؟')],
        () => {'hold_id': id},
        'discard',
        save: 'حذف');
    if (!mounted || result == null) return;
    if (id == _holdId) _clearBill();
    _notice('تم حذف الفاتورة المعلّقة.');
    await _refresh(initial: false);
  }

  Future<void> _pay() async {
    if (!_open || _basket.isEmpty) return;
    final due = _total;
    final shiftId = _shift!['id'];
    final customer = TextEditingController(text: _customer);
    final received = TextEditingController(text: _decimal(due));
    final card = TextEditingController(text: '0');
    final credit = TextEditingController(text: '0');
    String method = 'cash';
    int? remainingCash() {
      if (method == 'card' || method == 'credit') return 0;
      if (method == 'cash') return due;
      final cardValue = _minor(card.text), creditValue = _minor(credit.text);
      return cardValue == null || creditValue == null
          ? null
          : due - cardValue - creditValue;
    }

    try {
      final result = await _form(
          'دفع الفاتورة',
          (change, pending) => [
                _line('المبلغ المطلوب', _money(due)),
                DropdownButtonFormField(
                    initialValue: method,
                    decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                    items: const [
                      DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                      DropdownMenuItem(value: 'card', child: Text('بطاقة')),
                      DropdownMenuItem(value: 'credit', child: Text('آجل')),
                      DropdownMenuItem(value: 'mixed', child: Text('مختلط')),
                    ],
                    onChanged: (value) =>
                        change(() => method = value ?? 'cash')),
                _field(customer, 'الزبون · مطلوب للبيع الآجل', max: 120),
                if (method == 'mixed') ...[
                  _field(card, 'البطاقة',
                      numeric: true, onChanged: (_) => change(() {})),
                  _field(credit, 'الآجل',
                      numeric: true, onChanged: (_) => change(() {})),
                ],
                if (method == 'cash' || method == 'mixed') ...[
                  if (remainingCash() case final int cash when cash >= 0)
                    _line('المطلوب نقدًا', _money(cash)),
                  _field(received, 'النقد المستلم',
                      numeric: true, onChanged: (_) => change(() {})),
                  if ((remainingCash(), _minor(received.text))
                      case (final int cash, final int handed) when cash >= 0)
                    _line(handed >= cash ? 'الباقي للزبون' : 'المبلغ الناقص',
                        _money((handed - cash).abs())),
                ],
              ], () {
        final cash = remainingCash();
        final handed =
            method == 'cash' || method == 'mixed' ? _minor(received.text) : 0;
        if (cash == null || cash < 0 || handed == null || handed < cash)
          return null;
        final creditAmount = method == 'credit'
            ? due
            : method == 'mixed'
                ? _minor(credit.text)!
                : 0;
        if (creditAmount > 0 && customer.text.trim().isEmpty) return null;
        return {
          ..._draft(),
          'shift_id': shiftId,
          'cash_received_minor': handed,
          'customer': customer.text.trim(),
          'payments': {
            'cash': cash,
            'card': method == 'card'
                ? due
                : method == 'mixed'
                    ? _minor(card.text)!
                    : 0,
            'credit': creditAmount
          }
        };
      }, 'sale', save: 'تأكيد الدفع');
      if (result == null || !mounted) return;
      _clearBill();
      _notice('تم الدفع وإصدار الإيصال.');
      unawaited(_refresh(initial: false));
      await _receipt(_map(result['invoice']), paid: true);
    } finally {
      _disposeFields([customer, received, card, credit]);
    }
  }

  Widget _shiftView() {
    final shift = _shift;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _heading(
          'وردية الصندوق',
          _open
              ? 'طابق النقد الفعلي قبل الإغلاق.'
              : 'افتح وردية جديدة لبدء البيع.'),
      _split(
          _card(
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_open ? 'جرد النقد' : 'فتح الوردية',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 8),
            if (_open && (_basket.isNotEmpty || _holds.isNotEmpty))
              const Text('سوِّ الفاتورة الحالية والفواتير المعلّقة أولًا.'),
            const SizedBox(height: 8),
            FilledButton(
                onPressed: _open && (_basket.isNotEmpty || _holds.isNotEmpty)
                    ? null
                    : _changeShift,
                child: Text(_open ? 'مراجعة الإغلاق' : 'فتح الوردية')),
          ])),
          _card(
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_open ? 'حركة الوردية' : 'آخر وردية',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            if (shift == null)
              _empty('ما في ورديات سابقة.')
            else ...[
              _line('رصيد الافتتاح', _money(_int(shift['opening_minor']))),
              _line('مبيعات نقدية', _money(_int(shift['cash_sales_minor']))),
              _line('صافي المرتجعات النقدية',
                  _money(_int(shift['cash_returns_minor']))),
              _line('المتوقّع في الدرج', _money(_int(shift['expected_minor']))),
              if (!_open) ...[
                _line('النقد الفعلي', _money(_int(shift['counted_minor']))),
                _difference(_int(shift['counted_minor']) -
                    _int(shift['expected_minor'])),
              ],
            ],
          ]))),
    ]);
  }

  Widget _difference(int difference) => _line(
      difference < 0
          ? 'عجز'
          : difference > 0
              ? 'زيادة'
              : 'الصندوق مطابق',
      _money(difference.abs()));

  Future<void> _changeShift() async {
    final open = _open;
    final shiftId = _shift?['id'];
    final expected = _int(_shift?['expected_minor']);
    final amount = TextEditingController(text: open ? '' : '0.00');
    try {
      final result = await _form(
          open ? 'تأكيد إغلاق الوردية' : 'فتح الوردية',
          (change, pending) => [
                if (open) _line('المتوقّع في الدرج', _money(expected)),
                _field(amount, open ? 'النقد الفعلي في الدرج' : 'رصيد الافتتاح',
                    numeric: true, onChanged: (_) => change(() {})),
                if (open && _minor(amount.text) != null)
                  _difference(_minor(amount.text)! - expected),
              ], () {
        final value = _minor(amount.text);
        if (value == null) return null;
        return open
            ? {
                'counted_minor': value,
                'expected_minor': expected,
                'shift_id': shiftId
              }
            : {'opening_minor': value};
      }, open ? 'close' : 'open', save: open ? 'إغلاق الوردية' : 'فتح الوردية');
      if (result == null || !mounted) return;
      _notice(open ? 'تم إغلاق الوردية.' : 'تم فتح الوردية.');
      await _refresh(initial: false);
    } finally {
      _disposeFields([amount]);
    }
  }
}
