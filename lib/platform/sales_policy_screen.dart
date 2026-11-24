import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart' hide Response;
import 'tenant_scope.dart';

/// Owner-only, store-bound policy editing while legacy operations stay gated.
class SalesPolicyScreen extends StatefulWidget {
  const SalesPolicyScreen({super.key, this.client});
  final Dio? client;
  @override
  State<SalesPolicyScreen> createState() => _SalesPolicyScreenState();
}

class _SalesPolicyScreenState extends State<SalesPolicyScreen> {
  late final TenantLease? _lease = PlatformRuntime.lease;
  late final Dio _client =
      widget.client ?? PlatformRuntime.createTenantClient();
  final _search = TextEditingController(),
      _minimum = TextEditingController(),
      _threshold = TextEditingController();
  final _form = GlobalKey<FormState>();
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic>? _settings, _listing;
  bool _loading = true, _saving = false, _more = false, _stale = false;
  int _page = 1, _generation = 0;
  String? _error, _saved;
  String _mode = 'both', _eligibility = 'approved_accounts';
  bool _retail = true, _wholesale = true;
  String t(String ar, String en, String he) =>
      switch (Get.locale?.languageCode) {
        'en' => en,
        'he' => he,
        _ => ar,
      };
  bool get _active => mounted && PlatformRuntime.valid(_lease);
  bool get _editable => _active && !_loading && !_saving && !_stale;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _generation++;
    for (final field in [_search, _minimum, _threshold]) {
      field.dispose();
    }
    if (widget.client == null) _client.close(force: true);
    super.dispose();
  }

  Map<String, dynamic> _verified(Response response) {
    if (!_active ||
        response.data is! Map ||
        response.data['store_id'] != _lease!.storeId ||
        response.headers.value('X-Store-ID') != _lease.storeId) {
      throw const FormatException('sales_policy_scope');
    }
    return Map<String, dynamic>.from(response.data['data'] as Map);
  }

  void _choose(Map<String, dynamic>? row) {
    _listing = row;
    _minimum.text = '${row?['minimum_sale_quantity'] ?? 1}';
    _threshold.text = row?['wholesale_min_quantity']?.toString() ?? '';
    _retail = row?['retail_enabled'] == true;
    _wholesale = row?['wholesale_enabled'] == true;
    _eligibility = row?['wholesale_eligibility'] ?? 'approved_accounts';
  }

  Future<void> _load() async {
    if (!_active) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _stale = true;
    });
    try {
      final data = _verified(await _client.get('online-store/sales-policy',
          queryParameters: {'page': _page, 'q': _search.text.trim()}));
      if (!_active || generation != _generation) return;
      setState(() {
        _settings = Map<String, dynamic>.from(data['settings']);
        _mode = _settings!['sales_mode'];
        _rows = [
          for (final row in data['listings']) Map<String, dynamic>.from(row)
        ];
        _more = data['has_more'] == true;
        _choose(_rows.isEmpty ? null : _rows.first);
        _stale = false;
      });
    } catch (_) {
      if (_active && generation == _generation) {
        setState(() {
          _error = t(
              'تعذر تحميل إعدادات هذا المحل. أعد المحاولة.',
              'Could not load this shop. Try again.',
              'לא ניתן לטעון את החנות. נסו שוב.');
        });
      }
    } finally {
      if (_active && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save(bool settings) async {
    if (!_editable ||
        settings && _settings == null ||
        !settings && (_listing == null || !_form.currentState!.validate())) {
      return;
    }
    final selected = settings ? _settings! : _listing!;
    setState(() {
      _saving = true;
      _error = null;
      _saved = null;
    });
    try {
      final data =
          _verified(await _client.put('online-store/sales-policy', data: {
        'expected_version': selected['version'],
        if (settings)
          'settings': {'sales_mode': _mode}
        else
          'listing': {
            'id': selected['id'],
            'minimum_sale_quantity': int.parse(_minimum.text),
            'retail_enabled': _retail,
            'wholesale_enabled': _wholesale,
            'wholesale_min_quantity': _threshold.text.trim().isEmpty
                ? null
                : int.parse(_threshold.text),
            'wholesale_eligibility': _eligibility,
          },
      }));
      if (!_active) return;
      setState(() {
        selected.addAll(data);
        _saved = t('حُفظت الإعدادات لهذا المحل.', 'Saved for this shop.',
            'נשמר עבור חנות זו.');
      });
    } catch (error) {
      if (!_active) return;
      final conflict =
          error is DioException && error.response?.statusCode == 409;
      setState(() {
        _stale =
            true; // An unknown receipt must be re-read before another write.
        _error = conflict
            ? t(
                'تغيّرت الإعدادات. أعد تحميلها قبل الحفظ.',
                'Settings changed. Reload before saving.',
                'ההגדרות השתנו. טענו מחדש לפני שמירה.')
            : t(
                'تعذر تأكيد الحفظ. أعد تحميل الإعدادات.',
                'Could not confirm the save. Reload settings.',
                'לא ניתן לאשר שמירה. טענו מחדש.');
      });
    } finally {
      if (_active) setState(() => _saving = false);
    }
  }

  String? _quantity(String? value, {bool optional = false}) {
    if (optional && (value?.trim().isEmpty ?? true)) return null;
    final number = int.tryParse(value?.trim() ?? '');
    return number != null && number >= 1 && number <= 999
        ? null
        : t('أدخل عددًا صحيحًا من 1 إلى 999',
            'Enter a whole number from 1 to 999', 'הזינו מספר שלם בין 1 ל־999');
  }

  Widget _card(List<Widget> children) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children)));
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(t('سياسة البيع والكميات', 'Sales and quantities',
                'מכירה וכמויות')),
            actions: [
              IconButton(
                  key: const Key('policy-refresh'),
                  onPressed: _saving || _loading ? null : _load,
                  tooltip: t('إعادة تحميل', 'Reload', 'טעינה מחדש'),
                  icon: const Icon(Icons.refresh))
            ]),
        body: SafeArea(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(padding: const EdgeInsets.all(12), children: [
                    if (_error != null)
                      Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(_error!, key: const Key('policy-error'))),
                    if (_saved != null)
                      Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(_saved!, key: const Key('policy-saved'))),
                    if (_settings != null)
                      _card([
                        Text(
                            t('قنوات البيع في المتجر', 'Shop sales channels',
                                'ערוצי מכירה בחנות'),
                            style: Theme.of(context).textTheme.titleMedium),
                        DropdownButtonFormField<String>(
                            key: ValueKey('policy-mode-$_generation'),
                            initialValue: _mode,
                            isExpanded: true,
                            items: [
                              DropdownMenuItem(
                                  value: 'both',
                                  child: Text(t(
                                      'التجزئة والجملة',
                                      'Retail and wholesale',
                                      'קמעונאות וסיטונאות'))),
                              DropdownMenuItem(
                                  value: 'retail',
                                  child: Text(t('التجزئة فقط', 'Retail only',
                                      'קמעונאות בלבד'))),
                              DropdownMenuItem(
                                  value: 'wholesale',
                                  child: Text(t('الجملة فقط', 'Wholesale only',
                                      'סיטונאות בלבד'))),
                            ],
                            onChanged: _editable
                                ? (value) => setState(() => _mode = value!)
                                : null),
                        const SizedBox(height: 12),
                        FilledButton(
                            key: const Key('policy-save-settings'),
                            onPressed: _editable ? () => _save(true) : null,
                            child: Text(t('حفظ قنوات البيع',
                                'Save sales channels', 'שמירת ערוצי מכירה'))),
                      ]),
                    _card([
                      TextField(
                          key: const Key('policy-search'),
                          controller: _search,
                          enabled: !_loading && !_saving,
                          decoration: InputDecoration(
                              labelText: t(
                                  'بحث باسم المنتج أو رمزه',
                                  'Search product name or code',
                                  'חיפוש שם או קוד מוצר'),
                              suffixIcon: IconButton(
                                  onPressed: _saving
                                      ? null
                                      : () {
                                          _page = 1;
                                          _load();
                                        },
                                  icon: const Icon(Icons.search))),
                          onSubmitted: (_) {
                            _page = 1;
                            _load();
                          }),
                      const SizedBox(height: 12),
                      if (_rows.isEmpty)
                        Text(t('لا توجد منتجات', 'No products', 'אין מוצרים'))
                      else
                        DropdownButtonFormField<int>(
                            key: ValueKey('policy-product-$_generation'),
                            initialValue: _listing?['id'],
                            isExpanded: true,
                            decoration: InputDecoration(
                                labelText: t('المنتج', 'Product', 'מוצר')),
                            items: [
                              for (final row in _rows)
                                DropdownMenuItem(
                                    value: row['id'] as int,
                                    child: Text(
                                        '${row['product_name']} · ${row['product_code']}',
                                        overflow: TextOverflow.ellipsis))
                            ],
                            onChanged: _editable
                                ? (id) => setState(() {
                                      _choose(_rows.firstWhere(
                                          (row) => row['id'] == id));
                                      _saved = null;
                                    })
                                : null),
                      if (_listing != null)
                        Form(
                            key: _form,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SizedBox(height: 12),
                                  TextFormField(
                                      key: const Key('policy-minimum'),
                                      controller: _minimum,
                                      enabled: _editable,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                          labelText: t(
                                              'أقل كمية مسموحة للبيع',
                                              'Minimum purchase quantity',
                                              'כמות מינימום לרכישה'),
                                          helperText: t(
                                              'مثال 5: يقبل 5 أو 6 وما فوق، وليس مضاعفات 5.',
                                              '5 allows 5, 6 or more; multiples are not required.',
                                              '5 מאפשר 5, 6 ומעלה; אין צורך בכפולות.')),
                                      validator: _quantity),
                                  SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(t(
                                          'إتاحة التجزئة للمنتج',
                                          'Enable retail for this product',
                                          'אפשר קמעונאות למוצר')),
                                      value: _retail,
                                      onChanged: _editable
                                          ? (value) =>
                                              setState(() => _retail = value)
                                          : null),
                                  SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(t(
                                          'إتاحة الجملة للمنتج',
                                          'Enable wholesale for this product',
                                          'אפשר סיטונאות למוצר')),
                                      value: _wholesale,
                                      onChanged: _editable
                                          ? (value) =>
                                              setState(() => _wholesale = value)
                                          : null),
                                  TextFormField(
                                      key: const Key('policy-threshold'),
                                      controller: _threshold,
                                      enabled: _editable,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                          labelText: t(
                                              'كمية بدء سعر الجملة (اختياري)',
                                              'Wholesale threshold (optional)',
                                              'סף כמות לסיטונאות (אופציונלי)'),
                                          helperText: t(
                                              'مثال 10: يبدأ من 10 قطع. اتركه فارغًا لسعر الحساب المعتمد.',
                                              '10 starts at 10 units. Leave empty for approved account pricing.',
                                              '10 מתחיל ב־10 יחידות. השאירו ריק לתמחור חשבון מאושר.')),
                                      validator: (value) =>
                                          _quantity(value, optional: true)),
                                  const SizedBox(height: 12),
                                  DropdownButtonFormField<String>(
                                      key: ValueKey(
                                          'policy-eligibility-${_listing!['id']}-$_generation'),
                                      initialValue: _eligibility,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                          labelText: t(
                                              'من يستحق سعر الكمية؟',
                                              'Who qualifies for quantity pricing?',
                                              'מי זכאי למחיר לפי כמות?')),
                                      items: [
                                        DropdownMenuItem(
                                            value: 'approved_accounts',
                                            child: Text(t(
                                                'حسابات الجملة المعتمدة فقط',
                                                'Approved wholesale accounts',
                                                'חשבונות סיטונאות מאושרים'))),
                                        DropdownMenuItem(
                                            value: 'everyone',
                                            child: Text(t(
                                                'أي زبون يصل للكمية',
                                                'Anyone reaching the quantity',
                                                'כל מי שמגיע לכמות')))
                                      ],
                                      onChanged: _editable
                                          ? (value) => setState(
                                              () => _eligibility = value!)
                                          : null),
                                  const SizedBox(height: 16),
                                  FilledButton(
                                      key: const Key('policy-save-product'),
                                      onPressed:
                                          _editable ? () => _save(false) : null,
                                      child: Text(t(
                                          'حفظ سياسة المنتج',
                                          'Save product policy',
                                          'שמירת מדיניות מוצר'))),
                                ])),
                      if (_page > 1 || _more)
                        Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              TextButton(
                                  onPressed: _page > 1 && !_saving
                                      ? () {
                                          _page--;
                                          _load();
                                        }
                                      : null,
                                  child:
                                      Text(t('السابق', 'Previous', 'הקודם'))),
                              Text('$_page'),
                              TextButton(
                                  onPressed: _more && !_saving
                                      ? () {
                                          _page++;
                                          _load();
                                        }
                                      : null,
                                  child: Text(t('التالي', 'Next', 'הבא'))),
                            ]),
                    ]),
                    if (_saving)
                      const Center(child: CircularProgressIndicator()),
                  ])),
      );
}
