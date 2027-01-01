part of 'supermarket_workspace.dart';

class MarketInvoices extends StatefulWidget {
  const MarketInvoices({super.key, required this.workspace, this.initialId});
  final _SupermarketWorkspaceState workspace;
  final int? initialId;

  @override
  State<MarketInvoices> createState() => _MarketInvoicesState();
}

class _MarketInvoicesState extends State<MarketInvoices> {
  final _number = TextEditingController();
  List<_Data> _invoices = [];
  _Data? _invoice;
  int _page = 1;
  bool _more = false;
  bool _loading = false;
  String? _failure;

  _SupermarketWorkspaceState get _w => widget.workspace;

  @override
  void initState() {
    super.initState();
    final id = widget.initialId;
    if (id == null) {
      unawaited(_list());
    } else {
      _number.text = '$id';
      unawaited(_find(_number.text));
    }
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _read(
      Future<_Data> Function() request, void Function(_Data) apply) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final result = await request();
      if (mounted) setState(() => apply(result));
    } catch (error) {
      if (mounted)
        setState(() => _failure =
            error is DioException && error.response?.statusCode == 404
                ? 'ما لقينا فاتورة بهذا الرقم.'
                : _error(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _list({bool next = false}) =>
      _read(() => _w._get('invoices', {'page': next ? _page + 1 : 1}),
          (result) {
        _invoices = [if (next) ..._invoices, ..._rows(result['invoices'])];
        _more = result['more'] == true;
        _page = next ? _page + 1 : 1;
        _invoice = null;
      });

  Future<void> _select(int id) async {
    final book = await _w._get('invoices', {'id': id});
    if (mounted) setState(() => _invoice = _map(book['invoice']));
  }

  Future<void> _find(String input) async {
    final id = int.tryParse(input.trim());
    if (id == null || id < 1) {
      setState(() => _failure = 'أدخل رقم فاتورة صحيح.');
      return;
    }
    await _read(() => _w._get('invoices', {'id': id}),
        (data) => _invoice = _map(data['invoice']));
  }

  @override
  Widget build(BuildContext context) {
    final invoice = _invoice;
    final returns = _rows(invoice?['returns']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _w._heading(
          'الفواتير والمرتجعات',
          'استرجع الفاتورة برقمها واختر البنود اللي بدك ترجعها.',
          OutlinedButton(
              onPressed: () => _w._navigate(_Section.cashier),
              child: const Text('فتح الكاشير'))),
      _w._card(
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _w._field(_number, 'رقم الفاتورة', numeric: true),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          FilledButton(
              onPressed: _loading ? null : () => _find(_number.text),
              child: const Text('بحث عن فاتورة')),
          OutlinedButton(
              onPressed: _loading
                  ? null
                  : () {
                      _number.clear();
                      unawaited(_list());
                    },
              child: const Text('كل الفواتير')),
        ]),
        if (_loading) const LinearProgressIndicator(),
        if (_failure != null)
          Padding(
              padding: const EdgeInsets.all(8),
              child: Semantics(
                  liveRegion: true,
                  child: Text(_failure!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)))),
        if (invoice == null && _invoices.isEmpty && !_loading)
          _w._empty('الفواتير بتظهر بعد أول دفعة.'),
        if (invoice == null) ...[
          for (final item in _invoices)
            ListTile(
              title: Text('فاتورة #${item['id']}'),
              subtitle: Text(_w._money(_int(item['total_minor']))),
              trailing: const Icon(Icons.open_in_new_outlined),
              onTap: _loading
                  ? null
                  : () {
                      _number.text = '${item['id']}';
                      unawaited(_find(_number.text));
                    },
            ),
          if (_more)
            TextButton(
                onPressed: _loading ? null : () => _list(next: true),
                child: const Text('عرض المزيد')),
        ],
      ])),
      if (invoice != null) ...[
        const SizedBox(height: 14),
        _w._card(
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _w._heading('الفاتورة #${invoice['id']}',
              '${invoice['customer'] ?? 'زبون نقدي'} · ${_w._money(_int(invoice['total_minor']))}'),
          Wrap(spacing: 8, children: [
            FilledButton(
                onPressed: !_w._open ? null : () => _return(invoice),
                child: const Text('إنشاء مرتجع')),
            OutlinedButton(
                onPressed: () => _w._receipt(invoice),
                child: const Text('معاينة الإيصال')),
          ]),
          for (final line in _rows(invoice['lines']))
            ListTile(
              leading: _w._photo(line['image']),
              title: Text('${line['name']}'),
              subtitle: Text(
                  '${line['quantity']} وحدة · ${_w._money(_int(line['unit_minor']))} للوحدة'),
              trailing: Text('مرتجع ${_returned(line, returns)}'),
            ),
        ])),
        const SizedBox(height: 14),
        _w._card(
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('سجل المرتجعات',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          if (returns.isEmpty) _w._empty('لسه ما في مرتجع لهذه الفاتورة.'),
          for (final entry in returns)
            ListTile(
              title: Text('مرتجع #${entry['id']}'),
              subtitle:
                  Text('${entry['reason']} · مراجعة ${entry['revision']}'),
              trailing: OutlinedButton(
                  onPressed: _w._open ? () => _return(invoice, entry) : null,
                  child: const Text('تعديل')),
            ),
        ])),
      ],
    ]);
  }

  int _returned(_Data line, List<_Data> entries) => entries
      .expand((entry) => _rows(entry['lines']))
      .where((row) => row['line_id'] == line['id'])
      .fold(0, (total, row) => total + _int(row['quantity']));

  Future<void> _return(_Data invoice, [_Data? entry]) async {
    final other = _rows(invoice['returns'])
        .where((row) => row['id'] != entry?['id'])
        .toList();
    final selected = {
      for (final row in _rows(entry?['lines'])) row['line_id']: row,
    };
    final rows = [
      for (final row in _rows(invoice['lines']))
        _ReturnLine(row, _int(row['quantity']) - _returned(row, other),
            selected[row['id']], _w),
    ];
    final reason = TextEditingController(text: entry?['reason'] as String?);
    final limits = {
      for (final method in _paymentLabels.keys)
        method: _int(_map(invoice['payments'])[method]) -
            other.fold<int>(
                0, (sum, row) => sum + _int(_map(row['payments'])[method])),
    };
    final refund = {
      for (final method in _paymentLabels.keys)
        method: TextEditingController(
            text: _w._decimal(
                _int(entry == null ? null : _map(entry['payments'])[method]))),
    };
    int total() => rows.fold(0, (sum, line) => sum + line.count * line.price);
    void allocate() {
      var remaining = total();
      for (final method in refund.keys) {
        final value = remaining > limits[method]! ? limits[method]! : remaining;
        refund[method]!.text = _w._decimal(value);
        remaining -= value;
      }
    }

    try {
      final result = await _w._form(
          entry == null
              ? 'مرتجع من فاتورة #${invoice['id']}'
              : 'تعديل مرتجع #${entry['id']}',
          (change, pending) => [
                _w._line('الفاتورة الأصلية #${invoice['id']}',
                    _w._money(_int(invoice['total_minor']))),
                _w._split(
                  _w._card(Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('البنود المراد إرجاعها',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        for (final line in rows) ...[
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: _w._photo(line.raw['image']),
                              title: Text('${line.raw['name']}'),
                              subtitle: Text(
                                  'المتاح للمرتجع ${line.available} · الأصلي ${_w._money(_int(line.raw['unit_minor']))}')),
                          if (line.available > 0) ...[
                            _w._field(line.quantity, 'كمية الإرجاع',
                                numeric: true,
                                onChanged: (_) => change(allocate)),
                            _w._field(line.unit, 'سعر الوحدة المسترد',
                                numeric: true,
                                onChanged: (_) => change(allocate)),
                            CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: line.restock,
                                onChanged: (value) =>
                                    change(() => line.restock = value == true),
                                title: const Text('إعادة للمخزون')),
                          ],
                          const Divider(),
                        ],
                      ])),
                  _w._card(Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('تسوية المرتجع',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        for (final method in refund.keys)
                          if (limits[method]! > 0)
                            _w._field(refund[method]!,
                                '${_paymentLabels[method]} · متاح ${_w._money(limits[method]!)}',
                                numeric: true),
                        _w._field(reason, 'سبب المرتجع أو التعديل', max: 250),
                        _w._line('إجمالي رد المبلغ', _w._money(total())),
                      ])),
                ),
              ], () {
        final lines = [
          for (final row in rows)
            if (row.count > 0) row
        ];
        if (lines.isEmpty ||
            reason.text.trim().length < 3 ||
            rows.any((row) =>
                row.count < 0 ||
                row.count > row.available ||
                row.count > 0 &&
                    (row.price < 0 || row.price > _int(row.raw['unit_minor']))))
          return null;
        final payments = {
          for (final method in refund.keys)
            method: _w._minor(refund[method]!.text)
        };
        if (payments.entries.any((payment) =>
                payment.value == null ||
                payment.value! > limits[payment.key]!) ||
            payments.values.fold<int>(0, (sum, value) => sum + value!) !=
                total()) return null;
        return {
          'sale_id': invoice['id'],
          'revision': entry?['revision'] ?? 0,
          if (entry != null) 'return_id': entry['id'],
          'reason': reason.text.trim(),
          'payments': payments,
          'lines': [
            for (final row in lines)
              {
                'line_id': row.raw['id'],
                'quantity': row.count,
                'unit_minor': row.price,
                'restock': row.restock
              }
          ]
        };
      }, 'return', save: 'حفظ المرتجع', width: 850);
      if (!mounted || result == null) return;
      _w._notice(entry == null
          ? 'تم تسجيل المرتجع وتحديث المخزون.'
          : 'تم حفظ التعديل وتسوية الفرق.');
      _number.text = '${invoice['id']}';
      try {
        await _select(_int(invoice['id']));
      } catch (_) {
        if (mounted) await _find(_number.text);
      }
      if (mounted) await _w._refresh(initial: false);
    } finally {
      _w._disposeFields([
        reason,
        ...refund.values,
        for (final row in rows) ...[row.quantity, row.unit]
      ]);
    }
  }
}

const _paymentLabels = {'cash': 'نقدي', 'card': 'بطاقة', 'credit': 'آجل'};

class _ReturnLine {
  _ReturnLine(this.raw, this.available, _Data? entry, this.workspace)
      : quantity = TextEditingController(text: '${entry?['quantity'] ?? 0}'),
        unit = TextEditingController(
            text: workspace
                ._decimal(_int(entry?['unit_minor'] ?? raw['unit_minor']))),
        restock = entry?['restock'] != false && entry?['restock'] != 0;

  final _Data raw;
  final int available;
  final TextEditingController quantity, unit;
  final _SupermarketWorkspaceState workspace;
  bool restock;
  int get count => int.tryParse(quantity.text) ?? 0;
  int get price => workspace._minor(unit.text) ?? -1;
}

extension _MarketReceipts on _SupermarketWorkspaceState {
  Future<void> _receipt(_Data invoice, {bool paid = false}) async {
    final payments = _map(invoice['payments']);
    final lines = _rows(invoice['lines']);
    await showDialog<void>(
        context: _themeContext,
        builder: (context) => AlertDialog(
              title:
                  Text('${paid ? 'تم الدفع · ' : ''}إيصال #${invoice['id']}'),
              content: SizedBox(
                  width: 300,
                  child: SingleChildScrollView(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(widget.storeName,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 20)),
                          Text(
                              '${invoice['created_at']} · ${invoice['customer'] ?? 'زبون نقدي'}',
                              textAlign: TextAlign.center),
                          const Divider(),
                          for (final line in lines)
                            _line(
                                '${line['name']} × ${line['quantity']}',
                                _money(_int(line['quantity']) *
                                    _int(line['unit_minor']))),
                          const Divider(),
                          _line(
                              'الإجمالي', _money(_int(invoice['total_minor']))),
                          if (_int(invoice['change_minor']) > 0)
                            _line('الباقي النقدي',
                                _money(_int(invoice['change_minor']))),
                          for (final entry in _paymentLabels.entries)
                            if (_int(payments[entry.key]) > 0)
                              _line(entry.value,
                                  _money(_int(payments[entry.key]))),
                          if (_rows(invoice['returns']).isNotEmpty)
                            _line(
                                'إجمالي المرتجع',
                                _money(_rows(invoice['returns']).fold(
                                    0,
                                    (sum, row) =>
                                        sum +
                                        _map(row['payments']).values.fold<int>(
                                            0,
                                            (total, value) =>
                                                total + _int(value))))),
                        ]),
                  )),
              actions: [
                FilledButton.icon(
                    onPressed: () async {
                      try {
                        await _print(invoice, lines, payments);
                      } catch (_) {
                        if (context.mounted && mounted)
                          _notice(
                              'تعذّرت الطباعة. الإيصال محفوظ ويمكن المحاولة مرة ثانية.');
                      }
                    },
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('طباعة 80 مم')),
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('إغلاق الإيصال')),
              ],
            ));
  }

  Future<void> _print(_Data invoice, List<_Data> lines, _Data payments) async {
    final font = pdf.Font.ttf(
        await rootBundle.load('assets/fonts/Almarai/Almarai-Regular.ttf'));
    final document = pdf.Document(theme: pdf.ThemeData.withFont(base: font));
    final height = (95 + (lines.length * 12)).clamp(100, 1500);
    final format = PdfPageFormat(
        80 * PdfPageFormat.mm, height * PdfPageFormat.mm,
        marginAll: 4 * PdfPageFormat.mm);
    final currency = _overview['currency'] ?? '';
    String price(int value) => '${_decimal(value)} $currency';
    document.addPage(pdf.MultiPage(
      pageFormat: format,
      textDirection: pdf.TextDirection.rtl,
      build: (_) => [
        pdf.Center(
            child: pdf.Text(widget.storeName,
                style: const pdf.TextStyle(fontSize: 16))),
        pdf.Center(child: pdf.Text('فاتورة #${invoice['id']}')),
        pdf.Center(child: pdf.Text('${invoice['created_at']}')),
        pdf.Divider(),
        for (final line in lines)
          pdf.Padding(
              padding: const pdf.EdgeInsets.symmetric(vertical: 3),
              child: pdf.Text(
                  '${line['name']} × ${line['quantity']}   ${price(_int(line['quantity']) * _int(line['unit_minor']))}')),
        pdf.Divider(),
        pdf.Text('الإجمالي   ${price(_int(invoice['total_minor']))}'),
        if (_int(invoice['change_minor']) > 0)
          pdf.Text('الباقي النقدي   ${price(_int(invoice['change_minor']))}'),
        for (final entry in _paymentLabels.entries)
          if (_int(payments[entry.key]) > 0)
            pdf.Text('${entry.value}   ${price(_int(payments[entry.key]))}'),
      ],
    ));
    await Printing.layoutPdf(
        name: "invoice-${invoice['id']}",
        format: format,
        forceCustomPrintPaper: true,
        onLayout: (_) => document.save());
  }
}
