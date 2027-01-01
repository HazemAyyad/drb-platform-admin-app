import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;
import 'package:printing/printing.dart';
import 'activity_report.dart';
import 'activity_hero.dart';
import 'activity_navigation.dart';

part 'supermarket_checkout.dart';
part 'supermarket_stock.dart';
part 'supermarket_invoices.dart';

typedef _Data = Map<String, dynamic>;

int _int(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;
_Data _map(dynamic value) => Map<String, dynamic>.from(value as Map);
List<_Data> _rows(dynamic value) => (value as List? ?? []).map(_map).toList();

String _error(Object error) {
  if (error is DioException) {
    final body = error.response?.data;
    if (body is Map) {
      if (body['code'] == 'supermarket_not_ready') {
        return 'قاعدة السوبرماركت قيد التجهيز. حاول مرة ثانية بعد اكتمالها.';
      }
      if (body['code'] == 'activity_sales_permission_required' ||
          body['code'] == 'activity_manager_permission_required') {
        return 'ما عندك صلاحية لهذه العملية. راجع مسؤول المحل.';
      }
      if (body['errors'] case final Map errors when errors.isNotEmpty) {
        final messages = errors.values.first;
        if (messages is List && messages.isNotEmpty)
          return messages.first.toString();
      }
      if (body['message'] case final String text when text.isNotEmpty)
        return text;
    }
    if (error.response == null)
      return 'تعذّر الاتصال. أعد المحاولة بنفس البيانات.';
  }
  return 'تعذّر إكمال العملية. جرّب مرة ثانية.';
}

class SupermarketWorkspace extends StatefulWidget {
  const SupermarketWorkspace({
    super.key,
    required this.storeName,
    required this.role,
    this.userName = "",
    this.avatarUrl,
    this.onProfile,
    required this.onChooseStore,
    required this.onLogout,
    required this.client,
  });

  final String storeName;
  final String role;
  final VoidCallback onChooseStore;
  final VoidCallback onLogout;
  final String userName;
  final String? avatarUrl;
  final VoidCallback? onProfile;
  final Dio client;

  @override
  State<SupermarketWorkspace> createState() => _SupermarketWorkspaceState();
}

enum _Section {
  home('الرئيسية', Icons.dashboard_outlined),
  products('المنتجات والمخزون', Icons.inventory_2_outlined),
  receive('استلام بضاعة', Icons.local_shipping_outlined),
  cashier('الكاشير', Icons.point_of_sale_outlined),
  invoices('الفواتير والمرتجعات', Icons.receipt_long_outlined),
  shift('الوردية', Icons.schedule);

  const _Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _BasketLine {
  _BasketLine(this.product, this.quantity);
  final _Data product;
  int quantity;

  _Data toJson() => {
        'product_id': product['id'],
        'quantity': quantity,
        'price_minor': product['price_minor'],
      };
}

class _SupermarketWorkspaceState extends State<SupermarketWorkspace> {
  static const _green = Color(0xff076c55);
  static const _rail = Color(0xff10362f);

  Dio get _api => widget.client;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _basketKey = GlobalKey();
  final _basket = <int, _BasketLine>{};
  _Section _section = _Section.home;
  int? _startingInvoice;
  _Data _overview = {};
  List<_Data> _products = [];
  List<String> _categories = [];
  String? _category;
  String _customer = '';
  int _discount = 0;
  int? _holdId;
  bool _night = false;
  bool _loading = true;
  bool _searching = false;
  bool _more = false;
  bool _dialog = false;
  int _page = 1;
  int _generation = 0;
  String? _failure;
  String? _catalogFailure;
  Timer? _typing;

  _Data? get _shift =>
      _overview['shift'] == null ? null : _map(_overview['shift']);
  bool get _open => _shift != null && _shift!['closed_at'] == null;
  List<_Data> get _holds => _rows(_overview['holds']);
  String get _currency => switch (_overview['currency']) {
        'ILS' => '₪',
        'USD' => 'USD',
        'JOD' => 'د.أ',
        _ => '',
      };
  int get _scale => _overview['currency'] == 'JOD' ? 1000 : 100;
  int get _precision => _scale == 1000 ? 3 : 2;
  String _decimal(int amount) => (amount / _scale).toStringAsFixed(_precision);
  int? _minor(String value) {
    final text = value.trim().replaceAll(',', '.');
    final match = RegExp(r'^([0-9]{1,8})(?:\.([0-9]{1,3}))?$').firstMatch(text);
    if (match == null) return null;
    if ((match[2]?.length ?? 0) > _precision) return null;
    return int.parse(match[1]!) * _scale +
        int.parse((match[2] ?? '').padRight(_precision, '0'));
  }

  String _money(int amount) => '\u2066${_decimal(amount)} $_currency\u2069';
  int _discounted(int price) => (price * (100 - _discount) + 50) ~/ 100;
  int get _total => _basket.values.fold(
      0,
      (total, line) =>
          total +
          _discounted(_int(line.product['price_minor'])) * line.quantity);
  int get _count =>
      _basket.values.fold(0, (count, line) => count + line.quantity);

  @override
  void initState() {
    super.initState();
    if (_cashierRole) _section = _Section.cashier;
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<_Data> _get(String path, [_Data? query]) async =>
      _map((await _api.get('supermarket/$path', queryParameters: query)).data);
  Future<_Data> _post(String path, _Data data) async =>
      _map((await _api.post('supermarket/$path', data: data)).data);

  Future<void> _refresh({bool initial = true}) async {
    if (initial)
      setState(() {
        _loading = true;
        _failure = null;
      });
    try {
      final result = await _get('overview');
      if (!mounted) return;
      setState(() {
        _overview = result;
        _failure = null;
      });
      if (_section
          case _Section.cashier || _Section.products || _Section.receive) {
        await _catalog();
      }
    } catch (error) {
      if (mounted) setState(() => _failure = _error(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _catalog({bool next = false}) async {
    final generation = ++_generation;
    final page = next ? _page + 1 : 1;
    setState(() {
      _searching = true;
      _catalogFailure = null;
    });
    try {
      final result = await _get('products', {
        'page': page,
        'search': _search.text.trim(),
        if (_category != null) 'category': _category,
      });
      if (!mounted || generation != _generation) return;
      setState(() {
        _products = [if (next) ..._products, ..._rows(result['products'])];
        _categories = (result['categories'] as List).cast<String>();
        _more = result['more'] == true;
        _page = page;
      });
    } catch (error) {
      if (mounted && generation == _generation)
        setState(() => _catalogFailure = _error(error));
    } finally {
      if (mounted && generation == _generation)
        setState(() => _searching = false);
    }
  }

  void _navigate(_Section section, {int? invoice}) {
    if (!_allowed.contains(section)) return;
    _typing?.cancel();
    _generation++;
    setState(() {
      _section = section;
      _startingInvoice = invoice;
      _search.clear();
      _category = null;
      _products = [];
      _searching = false;
      _catalogFailure = null;
      _more = false;
    });
    unawaited(_refresh(initial: false));
  }

  void _notice(String text, {SnackBarAction? action}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<_Data?> _form(
      String title,
      List<Widget> Function(StateSetter, _Data?) fields,
      _Data? Function() payload,
      String endpoint,
      {String save = 'حفظ',
      double width = 400}) async {
    if (_dialog) return null;
    _dialog = true;
    _Data? pending;
    bool busy = false;
    String? failure;
    try {
      return await showDialog<_Data>(
        context: _themeContext,
        barrierDismissible: false,
        builder: (context) => StatefulBuilder(builder: (context, change) {
          return PopScope(
              canPop: !busy && pending == null,
              child: AlertDialog(
                title: Text(title),
                content: SizedBox(
                    width: width,
                    child: SingleChildScrollView(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AbsorbPointer(
                                absorbing: busy || pending != null,
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: fields(change, pending))),
                            if (busy) const LinearProgressIndicator(),
                            if (failure != null)
                              Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Semantics(
                                      liveRegion: true,
                                      child: Text(failure!,
                                          style: TextStyle(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .error)))),
                          ]),
                    )),
                actions: [
                  TextButton(
                      onPressed: busy || pending != null
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final data = pending ?? payload();
                              if (data == null) {
                                change(() =>
                                    failure = 'راجع الحقول والمبالغ المطلوبة.');
                                return;
                              }
                              FocusScope.of(context).unfocus();
                              change(() {
                                busy = true;
                                failure = null;
                              });
                              try {
                                final result = await _post(endpoint, data);
                                if (context.mounted)
                                  Navigator.pop(context, result);
                              } catch (error) {
                                if (!context.mounted) return;
                                final status = error is DioException
                                    ? error.response?.statusCode
                                    : null;
                                final response = error is DioException
                                    ? error.response?.data
                                    : null;
                                final uncertain = status == null ||
                                    status >= 500 ||
                                    response is Map &&
                                        response['code'] ==
                                            'financial_confirmation_pending';
                                change(() {
                                  busy = false;
                                  pending = uncertain ? data : null;
                                  failure = _error(error);
                                });
                              }
                            },
                      child: Text(failure == null ? save : 'إعادة المحاولة')),
                ],
              ));
        }),
      );
    } finally {
      _dialog = false;
    }
  }

  late BuildContext _themeContext;

  void _update(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _green,
      brightness: _night ? Brightness.dark : Brightness.light,
      primary: _night ? const Color(0xff70dfba) : _green,
      surface: _night ? const Color(0xff1d2a2a) : Colors.white,
    );
    return Theme(
      data: ThemeData(
        useMaterial3: true,
        fontFamily: 'Almarai',
        colorScheme: scheme,
        scaffoldBackgroundColor:
            _night ? const Color(0xff101a1b) : const Color(0xfff1f4f3),
        inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(), isDense: true),
        cardTheme: CardThemeData(
            color: scheme.surface,
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
                side: BorderSide(color: scheme.outlineVariant))),
      ),
      child: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(builder: (context) {
            _themeContext = context;
            return CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.f2): () {
                  if (_section == _Section.cashier) _searchFocus.requestFocus();
                },
                const SingleActivator(LogicalKeyboardKey.f4): () {
                  if (_section == _Section.cashier) unawaited(_hold());
                },
                const SingleActivator(LogicalKeyboardKey.f6): () {
                  if (_section == _Section.cashier) unawaited(_showHolds());
                },
                const SingleActivator(LogicalKeyboardKey.f8): () {
                  if (_section == _Section.cashier) unawaited(_buyer());
                },
                const SingleActivator(LogicalKeyboardKey.f9): () {
                  if (_section == _Section.cashier) unawaited(_pay());
                },
              },
              child: Scaffold(
                  body: SafeArea(child: LayoutBuilder(builder: (context, box) {
                final desktop = box.maxWidth >= 760;
                final compact = box.maxWidth < 1040;
                return Row(children: [
                  if (desktop) _sideBar(compact),
                  Expanded(
                      child: Column(children: [
                    ActivityMobileHeader(
                        name: widget.storeName,
                        role: widget.role,
                        userName: widget.userName,
                        avatarUrl: widget.avatarUrl,
                        onProfile: widget.onProfile,
                        brand: _rail,
                        icon: Icons.storefront_outlined,
                        night: _night,
                        onTheme: () => setState(() => _night = !_night),
                        onChooseStore: widget.onChooseStore,
                        onLogout: widget.onLogout),
                    Expanded(
                        child: _loading
                            ? const Center(child: CircularProgressIndicator())
                            : _failure != null
                                ? Center(
                                    child: _failureCard(_failure!, _refresh))
                                : SingleChildScrollView(
                                    key: PageStorageKey(_section),
                                    padding: EdgeInsets.fromLTRB(
                                        desktop ? 24 : 12,
                                        18,
                                        desktop ? 24 : 12,
                                        30),
                                    child: Center(
                                        child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 1390),
                                      child: Builder(
                                          builder: (context) =>
                                              switch (_section) {
                                                _Section.home => _home(),
                                                _Section.products => _stock(),
                                                _Section.receive =>
                                                  _receiving(),
                                                _Section.cashier => _cashier(),
                                                _Section.invoices =>
                                                  MarketInvoices(
                                                      key: const ValueKey(
                                                          'invoices'),
                                                      initialId:
                                                          _startingInvoice,
                                                      workspace: this),
                                                _Section.shift => _shiftView(),
                                              }),
                                    )),
                                  )),
                    if (!desktop &&
                        _section == _Section.cashier &&
                        _basket.isNotEmpty &&
                        _failure == null)
                      _bottomBasket(),
                    if (!desktop) _bottomNavigation(),
                  ])),
                ]);
              }))),
            );
          })),
    );
  }

  Widget _sideBar(bool compact) => SizedBox(
        width: compact ? 76 : 224,
        child: Material(
            color: _night ? _rail : const Color(0xffeff9f3),
            child: ListView(padding: const EdgeInsets.all(12), children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: Icon(Icons.storefront_outlined,
                    color: _night ? Colors.white : _rail),
                title: compact
                    ? null
                    : Text(widget.storeName,
                        style: TextStyle(
                            color: _night ? Colors.white : _rail,
                            fontWeight: FontWeight.bold)),
                subtitle: compact
                    ? null
                    : const Text('سوبرماركت',
                        style: TextStyle(color: Color(0xffc5d7d2))),
              ),
              const Divider(color: Colors.white24),
              for (final section in _allowed)
                Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Tooltip(
                      message: section.label,
                      child: ListTile(
                        selected: _section == section,
                        selectedTileColor: const Color(0xffe1f5eb),
                        selectedColor: _rail,
                        textColor: _night ? Colors.white : _rail,
                        iconColor: _night ? Colors.white : _rail,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
                        leading: Icon(section.icon),
                        title: compact ? null : Text(section.label),
                        onTap: () => _navigate(section),
                      ),
                    )),
            ])),
      );

  bool get _cashierRole => widget.role == 'كاشير';
  List<_Section> get _allowed => _cashierRole
      ? [_Section.cashier, _Section.invoices, _Section.shift]
      : [
          _Section.home,
          _Section.cashier,
          _Section.invoices,
          _Section.products,
          _Section.receive,
          _Section.shift
        ];

  Widget _bottomNavigation() => ActivityNavigation<_Section>(
        current: _section,
        primary: _cashierRole
            ? _allowed
            : [_Section.home, _Section.cashier, _Section.invoices],
        secondary: _cashierRole
            ? []
            : [_Section.products, _Section.receive, _Section.shift],
        label: (page) => page == _Section.cashier
            ? (_open ? 'ابدأ بيع' : 'فتح الوردية')
            : page == _Section.invoices
                ? 'الفواتير'
                : page.label,
        icon: (page) => page.icon,
        onSelect: (page) => _navigate(
            page == _Section.cashier && !_open ? _Section.shift : page),
      );

  Widget _badge(String text) => Chip(
        visualDensity: VisualDensity.compact,
        label: Text(text),
        side: BorderSide.none,
        backgroundColor: Theme.of(_themeContext).colorScheme.primaryContainer,
      );

  Widget _card(Widget child, {double padding = 16}) =>
      Card(child: Padding(padding: EdgeInsets.all(padding), child: child));

  Widget _heading(String title, String description, [Widget? action]) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 10,
            spacing: 14,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: Theme.of(_themeContext)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(description),
              ]),
              if (action != null) action,
            ],
          ));

  Widget _failureCard(String text, Future<void> Function() retry) =>
      _card(Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline),
          const SizedBox(height: 8),
          Text(text),
          TextButton(onPressed: retry, child: const Text('إعادة المحاولة')),
        ],
      ));

  Widget _empty(String text) => Padding(
      padding: const EdgeInsets.all(18),
      child: Center(child: Text(text, textAlign: TextAlign.center)));

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ]),
      );

  Widget _split(Widget left, Widget right) =>
      LayoutBuilder(builder: (_, bounds) {
        if (bounds.maxWidth < 690)
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [left, const SizedBox(height: 14), right]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: left),
          const SizedBox(width: 16),
          Expanded(flex: 2, child: right),
        ]);
      });

  Widget _home() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ActivityHero(
            restaurant: false,
            title: _open ? 'الوردية مفتوحة' : 'الوردية مغلقة',
            action: _open ? 'ابدأ بيع' : 'فتح الوردية',
            onAction: () =>
                _navigate(_open ? _Section.cashier : _Section.shift)),
        const SizedBox(height: 16),
        ActivityReport(
            client: _api,
            restaurant: false,
            onHeld: () {
              _navigate(_Section.cashier);
              unawaited(_showHolds());
            },
            onOpen: (invoice) => _navigate(_Section.invoices, invoice: invoice),
            onAlerts: () => _navigate(_Section.products)),
      ]);

  Widget _photo(dynamic value, {double size = 48, bool full = false}) {
    Uint8List? bytes;
    if (value is String && value.isNotEmpty) {
      try {
        bytes = base64Decode(value);
      } on FormatException {
        bytes = null;
      }
    }
    return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: full ? double.infinity : size,
          height: size,
          child: ColoredBox(
            color: _night ? const Color(0xff253735) : const Color(0xfff6f1e9),
            child: bytes == null
                ? Icon(Icons.inventory_2_outlined,
                    color: Theme.of(_themeContext).colorScheme.primary)
                : Image.memory(bytes,
                    fit: full ? BoxFit.contain : BoxFit.cover,
                    cacheWidth: full ? 400 : 120,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.image_outlined)),
          ),
        ));
  }
}
