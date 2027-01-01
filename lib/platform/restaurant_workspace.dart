import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'activity_report.dart';
import 'activity_hero.dart';
import 'activity_navigation.dart';

part 'restaurant_catalog.dart';
part 'restaurant_orders.dart';

typedef _Json = Map<String, dynamic>;

_Json _object(dynamic value) => Map<String, dynamic>.from(value as Map);
List<_Json> _list(dynamic value) =>
    (value as List? ?? []).map(_object).toList();
int _number(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;
bool _yes(dynamic value) => value == true || value == 1 || value == '1';

const _stations = {
  'grill': 'الشواية',
  'fryer': 'المقالي',
  'drinks': 'المشروبات'
};
const _channels = {'table': 'طاولة', 'takeaway': 'سفري', 'pickup': 'استلام'};
const _states = {
  'new': 'جديد',
  'preparing': 'قيد التحضير',
  'ready': 'جاهز',
  'delivered': 'تم التسليم',
  'cancelled': 'ملغى',
};

enum _Page {
  home('الرئيسية', Icons.dashboard_outlined),
  tables('الطاولات', Icons.table_restaurant_outlined),
  menu('المنيو', Icons.menu_book_outlined),
  order('إدخال طلب', Icons.add_circle_outline),
  kitchen('المطبخ', Icons.soup_kitchen_outlined),
  history('سجل الطلبات', Icons.receipt_long_outlined);

  const _Page(this.label, this.icon);
  final String label;
  final IconData icon;
}

class RestaurantWorkspace extends StatefulWidget {
  const RestaurantWorkspace({
    super.key,
    required this.client,
    required this.storeName,
    required this.role,
    this.userName = "",
    this.avatarUrl,
    this.onProfile,
    required this.onChooseStore,
    required this.onLogout,
  });
  final String userName;
  final String? avatarUrl;
  final VoidCallback? onProfile;
  final Dio client;
  final String storeName, role;
  final VoidCallback onChooseStore, onLogout;

  @override
  State<RestaurantWorkspace> createState() => _RestaurantWorkspaceState();
}

class _RestaurantWorkspaceState extends State<RestaurantWorkspace> {
  static const _rail = Color(0xff382822);
  static const _ink = Color(0xffa63e24);
  _Page _page = _Page.home;
  String _currency = '';
  String? _failure;
  bool _loading = true;
  bool _night = false;
  bool _sound = false;
  bool _kitchenLoaded = false;
  bool _polling = false;
  bool _dialog = false;
  int _generation = 0;
  int _clockOffset = 0;
  int _menuPage = 1;
  int _historyPage = 1;
  bool _moreMenu = false;
  bool _moreHistory = false;
  String? _station;
  String? _category;
  final _query = TextEditingController();
  final List<_Json> _draft = [];
  String _channel = 'takeaway';
  int? _tableId;
  _Json? _editing;
  List<_Json> _menu = [], _tables = [], _kitchen = [], _history = [];
  Timer? _timer;
  late BuildContext _themeContext;

  int get _scale => _currency == 'JOD' ? 1000 : 100;
  int get _precision => _scale == 1000 ? 3 : 2;
  String _value(int minor) => (minor / _scale).toStringAsFixed(_precision);
  String _money(int minor) =>
      '\u2066${_value(minor)} ${_currency == 'ILS' ? '₪' : _currency}\u2069';
  int? _parse(String text) {
    final match = RegExp(r'^([0-9]{1,8})(?:\.([0-9]{1,3}))?$').firstMatch(
      text.trim().replaceAll(',', '.'),
    );
    if (match == null || (match[2]?.length ?? 0) > _precision) return null;
    return int.parse(match[1]!) * _scale +
        int.parse((match[2] ?? '').padRight(_precision, '0'));
  }

  @override
  void initState() {
    super.initState();
    if (_cashierRole) _page = _Page.order;
    unawaited(_load());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _page != _Page.kitchen) return;
      setState(() {});
      if (DateTime.now().second % 5 == 0) unawaited(_poll());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<_Json> _get(String path, [_Json? query]) async => _object(
      (await widget.client.get('restaurant/$path', queryParameters: query))
          .data);

  Future<_Json> _post(String path, _Json data) async =>
      _object((await widget.client.post('restaurant/$path', data: data)).data);

  String _message(Object error) {
    if (error is DioException) {
      final value = error.response?.data;
      if (value is Map) {
        if (value['code'] == 'restaurant_not_ready')
          return 'قاعدة المطعم قيد التجهيز.';
        if (value['code'] == 'activity_sales_permission_required' ||
            value['code'] == 'activity_manager_permission_required') {
          return 'ما عندك صلاحية لهذه العملية. راجع مسؤول المحل.';
        }
        if (value['errors'] case final Map errors when errors.isNotEmpty) {
          final first = errors.values.first;
          if (first is List && first.isNotEmpty) return first.first.toString();
        }
        if (value['message'] is String) return value['message'] as String;
      }
      if (error.response == null)
        return 'تعذّر الاتصال. أعد المحاولة بنفس البيانات.';
    }
    return 'تعذّر إكمال العملية. حاول مرة ثانية.';
  }

  void _kitchenData(_Json result) {
    final orders = _list(result['orders']);
    final oldIds = _kitchen.map((row) => row['id']).toSet();
    if (_sound &&
        _kitchenLoaded &&
        orders.any(
            (row) => row['status'] == 'new' && !oldIds.contains(row['id']))) {
      unawaited(SystemSound.play(SystemSoundType.alert));
    }
    _kitchenLoaded = true;
    _kitchen = orders;
    _clockOffset = _number(result['server_time']) -
        DateTime.now().millisecondsSinceEpoch ~/ 1000;
  }

  Future<void> _poll() async {
    if (_polling || _loading || _dialog) return;
    final generation = _generation;
    _polling = true;
    try {
      final result = await _get('kitchen');
      if (mounted && generation == _generation)
        setState(() {
          _failure = null;
          _kitchenData(result);
        });
    } catch (error) {
      if (mounted && generation == _generation)
        setState(() => _failure = _message(error));
    } finally {
      _polling = false;
    }
  }

  Future<void> _load({bool next = false}) async {
    if (!mounted) return;
    final epoch = ++_generation;
    final page = _page;
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      _Json? tables, menu, kitchen, orders;
      if (_currency.isEmpty ||
          page == _Page.home ||
          page == _Page.tables ||
          page == _Page.order ||
          page == _Page.history ||
          page == _Page.kitchen) {
        tables = await _get('tables');
      }
      if (page == _Page.menu || page == _Page.order) {
        menu = await _get('menu', {
          'page': next ? _menuPage + 1 : 1,
          'q': _query.text.trim(),
          if (page == _Page.order) 'active': 1
        });
      }
      if (page == _Page.kitchen) kitchen = await _get('kitchen');
      if (page == _Page.history)
        orders = await _get('orders', {'page': next ? _historyPage + 1 : 1});
      if (!mounted || epoch != _generation) return;
      setState(() {
        if (tables != null) {
          _tables = _list(tables['tables']);
          _currency = tables['currency'] as String? ?? _currency;
        }
        if (menu != null) {
          _menu = [if (next) ..._menu, ..._list(menu['items'])];
          _moreMenu = menu['more'] == true;
          _menuPage = next ? _menuPage + 1 : 1;
        }
        if (kitchen != null) _kitchenData(kitchen);
        if (orders != null) {
          _history = [if (next) ..._history, ..._list(orders['orders'])];
          _moreHistory = orders['more'] == true;
          _historyPage = next ? _historyPage + 1 : 1;
        }
      });
    } catch (error) {
      if (mounted && epoch == _generation)
        setState(() => _failure = _message(error));
    } finally {
      if (mounted && epoch == _generation) setState(() => _loading = false);
    }
  }

  void _go(_Page page) {
    if (!_allowed.contains(page)) return;
    _query.clear();
    setState(() {
      _page = page;
      _category = null;
    });
    unawaited(_load());
  }

  void _notice(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<_Json?> _form(String title, String endpoint,
      List<Widget> Function(StateSetter) fields, _Json? Function() payload,
      {String save = 'حفظ', bool write = true}) async {
    if (_dialog) return null;
    _dialog = true;
    bool busy = false;
    _Json? pending;
    String? failure;
    try {
      return await showDialog<_Json>(
        context: _themeContext,
        barrierDismissible: false,
        builder: (context) => StatefulBuilder(builder: (context, update) {
          return PopScope(
              canPop: !busy && pending == null,
              child: AlertDialog(
                title: Text(title),
                content: SizedBox(
                    width: 410,
                    child: SingleChildScrollView(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AbsorbPointer(
                                absorbing: busy || pending != null,
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: fields(update))),
                            if (busy) const LinearProgressIndicator(),
                            if (failure != null)
                              Semantics(
                                  liveRegion: true,
                                  child: Text(failure!,
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error))),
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
                                update(() => failure = 'راجع الحقول المطلوبة.');
                                return;
                              }
                              if (!write) {
                                Navigator.pop(context, data);
                                return;
                              }
                              FocusScope.of(context).unfocus();
                              update(() {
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
                                final body = error is DioException
                                    ? error.response?.data
                                    : null;
                                update(() {
                                  busy = false;
                                  pending = status == null ||
                                          status >= 500 ||
                                          body is Map &&
                                              body['code'] ==
                                                  'financial_confirmation_pending'
                                      ? data
                                      : null;
                                  failure = _message(error);
                                });
                              }
                            },
                      child: Text(
                          failure != null && write ? 'إعادة المحاولة' : save)),
                ],
              ));
        }),
      );
    } finally {
      _dialog = false;
    }
  }

  void _update(VoidCallback update) => setState(update);

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
        seedColor: _ink,
        brightness: _night ? Brightness.dark : Brightness.light,
        primary: _night ? const Color(0xffffac86) : _ink,
        surface: _night ? const Color(0xff2e2726) : Colors.white);
    return Theme(
      data: ThemeData(
          useMaterial3: true,
          fontFamily: 'Almarai',
          colorScheme: scheme,
          scaffoldBackgroundColor:
              _night ? const Color(0xff1e1918) : const Color(0xfff8f4f0),
          inputDecorationTheme: const InputDecorationTheme(
              border: OutlineInputBorder(), isDense: true),
          cardTheme: CardThemeData(
              color: scheme.surface,
              margin: EdgeInsets.zero,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                  side: BorderSide(color: scheme.outlineVariant)))),
      child: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(builder: (context) {
            _themeContext = context;
            return Scaffold(
                body: SafeArea(child: LayoutBuilder(builder: (context, bounds) {
              final desktop = bounds.maxWidth >= 760;
              return Row(children: [
                if (desktop) _sidebar(bounds.maxWidth < 1040),
                Expanded(
                    child: Column(children: [
                  ActivityMobileHeader(
                      name: widget.storeName,
                      role: widget.role,
                      userName: widget.userName,
                      avatarUrl: widget.avatarUrl,
                      onProfile: widget.onProfile,
                      brand: _rail,
                      icon: Icons.restaurant,
                      night: _night,
                      onTheme: () => setState(() => _night = !_night),
                      onChooseStore: widget.onChooseStore,
                      onLogout: widget.onLogout),
                  if (_loading) const LinearProgressIndicator(),
                  Expanded(
                      child: SingleChildScrollView(
                    key: PageStorageKey(_page),
                    padding: EdgeInsets.all(desktop ? 24 : 12),
                    child: Center(
                        child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1390),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_failure != null)
                              _card(Column(children: [
                                Text(_failure!),
                                TextButton(
                                    onPressed: _load,
                                    child: const Text('إعادة المحاولة')),
                              ])),
                            if (_failure == null || _page == _Page.kitchen)
                              switch (_page) {
                                _Page.home => _home(),
                                _Page.tables => _floor(),
                                _Page.menu => _menuView(),
                                _Page.order => _orderView(),
                                _Page.kitchen => _kitchenView(),
                                _Page.history => _historyView(),
                              },
                          ]),
                    )),
                  )),
                  if (!desktop && _page == _Page.order && _draft.isNotEmpty)
                    _orderDock(),
                  if (!desktop) _bottomNavigation(),
                ])),
              ]);
            })));
          })),
    );
  }

  Widget _sidebar(bool compact) => SizedBox(
        width: compact ? 76 : 224,
        child: Material(
            color: _night ? _rail : const Color(0xfffff7ef),
            child: ListView(padding: const EdgeInsets.all(12), children: [
              ListTile(
                  leading: Icon(Icons.restaurant,
                      color: _night ? Colors.white : _rail),
                  title: compact
                      ? null
                      : Text(widget.storeName,
                          style: TextStyle(
                              color: _night ? Colors.white : _rail,
                              fontWeight: FontWeight.bold)),
                  subtitle: compact
                      ? null
                      : Text('مطعم أو كافيه',
                          style: TextStyle(
                              color: _night ? Colors.white70 : _rail))),
              const Divider(color: Colors.white24),
              for (final page in _allowed)
                Tooltip(
                    message: page.label,
                    child: ListTile(
                      leading: Icon(page.icon),
                      title: compact ? null : Text(page.label),
                      selected: page == _page,
                      selectedTileColor: const Color(0xfffff0e5),
                      iconColor: _night ? Colors.white : _rail,
                      textColor: _night ? Colors.white : _rail,
                      selectedColor: _ink,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: compact ? 7 : 12),
                      onTap: () => _go(page),
                    )),
            ])),
      );

  bool get _cashierRole => widget.role == 'كاشير';
  List<_Page> get _allowed => _cashierRole
      ? [_Page.tables, _Page.order, _Page.kitchen, _Page.history]
      : _Page.values;

  Widget _bottomNavigation() => ActivityNavigation<_Page>(
        current: _page,
        primary: _cashierRole
            ? _allowed
            : [_Page.home, _Page.tables, _Page.order, _Page.kitchen],
        secondary: _cashierRole ? [] : [_Page.menu, _Page.history],
        label: (page) => page == _Page.history
            ? 'الطلبات'
            : page == _Page.order
                ? 'طلب جديد'
                : page.label,
        icon: (page) => page.icon,
        onSelect: _go,
      );

  Widget _heading(String title, String details, [Widget? action]) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 8,
            children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: Theme.of(_themeContext)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(details),
              ]),
              if (action != null) action,
            ]),
      );
  Widget _card(Widget child, {double padding = 14}) =>
      Card(child: Padding(padding: EdgeInsets.all(padding), child: child));
  Widget _empty(String message) => Padding(
      padding: const EdgeInsets.all(16),
      child: Center(child: Text(message, textAlign: TextAlign.center)));
  Widget _pair(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold))
        ]),
      );
  Widget _field(TextEditingController controller, String label,
          {bool number = false, int? max, VoidCallback? change}) =>
      Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextField(
            controller: controller,
            maxLength: max,
            onChanged: (_) => change?.call(),
            keyboardType: number
                ? const TextInputType.numberWithOptions(decimal: true)
                : null,
            decoration: InputDecoration(labelText: label, counterText: ''),
          ));

  void _disposeFields(Iterable<TextEditingController> fields) {
    Timer(const Duration(milliseconds: 350), () {
      for (final controller in fields) {
        controller.dispose();
      }
    });
  }

  Widget _picture(dynamic source, {double size = 50, bool full = false}) {
    Uint8List? bytes;
    if (source is String && source.isNotEmpty) {
      try {
        bytes = base64Decode(source);
      } on FormatException {
        bytes = null;
      }
    }
    return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: size,
          width: full ? double.infinity : size,
          child: ColoredBox(
              color: _night ? const Color(0xff3a302c) : const Color(0xfff6f1e9),
              child: bytes == null
                  ? Icon(Icons.restaurant_outlined,
                      color: Theme.of(_themeContext).colorScheme.primary)
                  : Image.memory(bytes,
                      fit: BoxFit.contain,
                      cacheWidth: full ? 400 : 120,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.image_outlined))),
        ));
  }

  Widget _home() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ActivityHero(
            restaurant: true,
            title: 'صالة المطعم',
            action: 'طلب جديد',
            onAction: () => _go(_Page.order)),
        const SizedBox(height: 16),
        ActivityReport(
            client: widget.client,
            restaurant: true,
            onOpen: _details,
            onAlerts: () => _go(_Page.kitchen)),
      ]);
}
