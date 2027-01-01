import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

typedef _Row = Map<String, dynamic>;

class ActivityReport extends StatefulWidget {
  const ActivityReport({
    super.key,
    required this.client,
    required this.restaurant,
    this.onAlerts,
    this.onHeld,
    this.onOpen,
  });

  final Dio client;
  final bool restaurant;
  final VoidCallback? onAlerts, onHeld;
  final ValueChanged<int>? onOpen;

  @override
  State<ActivityReport> createState() => _ActivityReportState();
}

class _ActivityReportState extends State<ActivityReport> {
  _Row? _data;
  bool _loading = true;
  String? _failure;
  int _day = 6;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ActivityReport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final response = await widget.client
          .get('${widget.restaurant ? 'restaurant' : 'supermarket'}/report');
      if (mounted && request == _request) {
        setState(() => _data = Map<String, dynamic>.from(response.data as Map));
      }
    } catch (_) {
      if (mounted && request == _request)
        setState(() => _failure = 'تعذّر تحميل تقارير المحل.');
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  List<_Row> _list(String name) => (_data?[name] as List? ?? [])
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList();
  int _integer(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  String _money(dynamic value) {
    final currency = _data?['currency'];
    final precision = currency == 'JOD' ? 3 : 2;
    final amount = _integer(value) / (precision == 3 ? 1000 : 100);
    return '\u2066${amount.toStringAsFixed(precision)} ${currency == 'ILS' ? '₪' : currency ?? ''}\u2069';
  }

  Widget _card(String title, Widget child) => Card(
          child: Padding(
        padding: const EdgeInsets.all(16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          child,
        ]),
      ));

  Widget _pair(String title, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [Expanded(child: Text(title)), Text(value)]),
      );

  Widget _grid(List<Widget> items, int columns) =>
      LayoutBuilder(builder: (context, constraints) {
        final width = (constraints.maxWidth - 10 * (columns - 1)) / columns;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final item in items) SizedBox(width: width, child: item)
        ]);
      });

  Widget _alert(
          String title, IconData icon, Color color, VoidCallback? action) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
              color: color.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(12),
              child: ListTile(
                  dense: true,
                  shape:
                      RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                  leading: CircleAvatar(
                      radius: 19,
                      backgroundColor: color.withValues(alpha: .12),
                      child: Icon(icon, color: color, size: 22)),
                  title: Text(title,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  trailing:
                      action == null ? null : const Icon(Icons.chevron_left),
                  onTap: action)));

  @override
  Widget build(BuildContext context) {
    final days = _list('week');
    final restaurant = widget.restaurant;
    final alerts = _list('alerts');
    final profit = _data?['profit_minor'];
    final today = days.isEmpty ? 0 : _integer(days.last['net_minor']);
    final color = Theme.of(context).colorScheme.primary;
    final notification = _card(
        'التنبيهات',
        Column(children: [
          if (restaurant) ...[
            if (_integer(_data?['late']) > 0)
              _alert('${_data?['late'] ?? 0} طلبات متأخرة', Icons.schedule,
                  const Color(0xffe14545), widget.onAlerts),
            if (_integer(_data?['ready']) > 0)
              _alert(
                  '${_data?['ready'] ?? 0} طلبات جاهزة للتسليم',
                  Icons.shopping_bag_outlined,
                  const Color(0xffd58b15),
                  widget.onAlerts),
          ] else ...[
            if (_integer(_data?['low_stock'] ?? alerts.length) > 0)
              _alert(
                  '${_data?['low_stock'] ?? alerts.length} أصناف قاربت على النفاد',
                  Icons.warning_amber_rounded,
                  const Color(0xffd58b15),
                  widget.onAlerts),
            if (_integer(_data?['held']) > 0)
              _alert(
                  '${_data?['held'] ?? 0} فواتير معلّقة',
                  Icons.receipt_long_outlined,
                  const Color(0xffe14545),
                  widget.onHeld),
          ],
          if (restaurant
              ? _integer(_data?['late']) == 0 && _integer(_data?['ready']) == 0
              : _integer(_data?['low_stock'] ?? alerts.length) == 0 &&
                  _integer(_data?['held']) == 0)
            _alert('ما في تنبيهات حاليًا', Icons.check_circle_outline,
                const Color(0xff279341), null),
        ]));
    final chart = _card(
        'حركة المبيعات · آخر 7 أيام',
        days.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text('تظهر حركة المبيعات بعد تحميل بيانات المحل.'))
            : _chart(days));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Expanded(
            child: Text('ملخص اليوم',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
        IconButton(
            onPressed: _loading ? null : _load,
            tooltip: 'تحديث التقارير',
            icon: const Icon(Icons.refresh, size: 20))
      ]),
      if (_loading) const LinearProgressIndicator(),
      if (_failure != null)
        _card(
            'تعذّر التحميل',
            Column(children: [
              Text(_failure!),
              TextButton(onPressed: _load, child: const Text('إعادة المحاولة'))
            ])),
      if (_data != null) ...[
        LayoutBuilder(
            builder: (context, box) => _grid([
                  _tile(restaurant ? 'مدفوعات اليوم' : 'مبيعات اليوم',
                      _money(today), Icons.payments_outlined, color),
                  _tile(
                      'الربح التقديري',
                      profit == null ? 'غير متاح' : _money(profit),
                      Icons.trending_up,
                      const Color(0xff279341)),
                  _tile(
                      restaurant ? 'طلبات مفتوحة' : 'فواتير معلّقة',
                      '${_data![restaurant ? 'open' : 'held'] ?? 0}',
                      Icons.shopping_bag_outlined,
                      const Color(0xffd98613)),
                  _tile(
                      restaurant ? 'طلبات متأخرة' : 'أصناف منخفضة',
                      '${_data![restaurant ? 'late' : 'low_stock'] ?? 0}',
                      restaurant ? Icons.schedule : Icons.inventory_2_outlined,
                      restaurant
                          ? const Color(0xffe14545)
                          : const Color(0xffd98613)),
                ], box.maxWidth >= 760 ? 4 : 2)),
        const SizedBox(height: 20),
        LayoutBuilder(
            builder: (context, box) => box.maxWidth < 760
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [notification, const SizedBox(height: 16), chart])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 4, child: notification),
                    const SizedBox(width: 16),
                    Expanded(flex: 6, child: chart)
                  ])),
      ],
    ]);
  }

  Widget _tile(String title, String value, IconData icon, Color color) => Card(
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          child: Row(children: [
            CircleAvatar(
                radius: 20,
                backgroundColor: color.withValues(alpha: .09),
                child: Icon(icon, color: color, size: 22)),
            const SizedBox(width: 9),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(value,
                      style: TextStyle(
                          fontSize: 20,
                          color: color,
                          fontWeight: FontWeight.bold)),
                ])),
          ])));

  Widget _chart(List<_Row> days) {
    final selected = math.min(_day, days.length - 1);
    return Column(children: [
      SizedBox(
          height: 170,
          child: LayoutBuilder(
              builder: (context, box) => GestureDetector(
                    onTapDown: (event) => setState(() => _day =
                        ((event.localPosition.dx / box.maxWidth) *
                                (days.length - 1))
                            .round()
                            .clamp(0, days.length - 1)),
                    child: CustomPaint(
                        size: Size(box.maxWidth, 170),
                        painter: _SalesChart(
                            values: days
                                .map((row) =>
                                    _integer(row['net_minor']).toDouble())
                                .toList(),
                            color: Theme.of(context).colorScheme.primary,
                            selected: selected)),
                  ))),
      const SizedBox(height: 8),
      Row(textDirection: TextDirection.ltr, children: [
        for (final day in days)
          Expanded(
              child: Text(_dayName('${day['day']}'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 9)))
      ]),
      const SizedBox(height: 12),
      _pair('${days[selected]['day']}', _money(days[selected]['net_minor'])),
    ]);
  }

  String _dayName(String value) {
    final date = DateTime.tryParse(value);
    return date == null
        ? value
        : const [
            'الاثنين',
            'الثلاثاء',
            'الأربعاء',
            'الخميس',
            'الجمعة',
            'السبت',
            'الأحد'
          ][date.weekday - 1];
  }
}

class _SalesChart extends CustomPainter {
  _SalesChart(
      {required this.values, required this.color, required this.selected});
  final List<double> values;
  final Color color;
  final int selected;
  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final low = math.min(0.0, values.reduce(math.min));
    final high = math.max(low + 1, values.reduce(math.max));
    final points = List.generate(
        values.length,
        (i) => Offset(
            8 + i * (size.width - 16) / math.max(1, values.length - 1),
            size.height -
                12 -
                (values[i] - low) / (high - low) * (size.height - 24)));
    for (var i = 0; i < 5; i++) {
      final y = 12 + i * (size.height - 24) / 4;
      canvas.drawLine(Offset(8, y), Offset(size.width - 8, y),
          Paint()..color = color.withValues(alpha: .10));
    }
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      line.lineTo(point.dx, point.dy);
    }
    final fill = Path.from(line)
      ..lineTo(points.last.dx, size.height - 12)
      ..lineTo(points.first.dx, size.height - 12)
      ..close();
    canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: .32),
                color.withValues(alpha: .03)
              ]).createShader(Offset.zero & size));
    canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(
          points[i], i == selected ? 5 : 3, Paint()..color = color);
      canvas.drawCircle(
          points[i], i == selected ? 2.5 : 1.5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _SalesChart old) =>
      old.values != values || old.color != color || old.selected != selected;
}
