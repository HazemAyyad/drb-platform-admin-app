part of 'restaurant_workspace.dart';

extension _DiningOrders on _RestaurantWorkspaceState {
  int get _draftTotal => _draft.fold(
      0,
      (sum, item) =>
          sum + _number(item['unit_minor']) * _number(item['quantity']));

  Widget _orderView() {
    final categories = _menu.map((item) => '${item['category']}').toSet();
    final items = _menu
        .where((item) =>
            _yes(item['active']) &&
            (_category == null || _category == item['category']))
        .toList();
    final options = _tables
        .where((table) =>
            table['order'] == null ||
            _object(table['order'])['id'] == _editing?['id'])
        .toList();
    final table =
        options.any((option) => option['id'] == _tableId) ? _tableId : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _heading(
          _editing == null ? 'إدخال طلب' : 'تعديل الطلب #${_editing!['id']}',
          'اختر الأصناف وخيارات التحضير.',
          _editing == null
              ? OutlinedButton(
                  onPressed: () => _go(_Page.kitchen),
                  child: const Text('المطبخ'))
              : OutlinedButton(
                  onPressed: () {
                    _clearDraft();
                    _go(_Page.history);
                  },
                  child: const Text('إلغاء التعديل'))),
      LayoutBuilder(builder: (context, bounds) {
        final menu = _card(
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _channel,
              key: ValueKey(_channel),
              decoration: const InputDecoration(labelText: 'نوع الطلب'),
              items: [
                for (final part in _channels.entries)
                  DropdownMenuItem(value: part.key, child: Text(part.value))
              ],
              onChanged: (value) => _update(() => _channel = value!)),
          if (_channel == 'table') ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: table,
                key: ValueKey(table),
                decoration: const InputDecoration(labelText: 'اختيار الطاولة'),
                items: [
                  for (final seat in options)
                    DropdownMenuItem(
                        value: _number(seat['id']),
                        child: Text(
                            '${seat['name']}${_yes(seat['reserved']) ? ' · محجوزة' : ''}'))
                ],
                onChanged: (value) => _update(() => _tableId = value)),
          ],
          const SizedBox(height: 12),
          _menuSearch(),
          Wrap(spacing: 8, children: [
            for (final name in <String?>[null, ...categories])
              ChoiceChip(
                  label: Text(name ?? 'الكل'),
                  selected: _category == name,
                  onSelected: (_) => _update(() => _category = name)),
          ]),
          const SizedBox(height: 10),
          if (items.isEmpty && !_loading)
            _empty('ما في أصناف متاحة في هذا القسم.'),
          LayoutBuilder(
              builder: (context, inner) => GridView.builder(
                    itemCount: items.length,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: inner.maxWidth >= 500 ? 3 : 2,
                        mainAxisExtent: 180,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Card(
                          child: InkWell(
                        onTap: () => _chooseDish(item),
                        borderRadius: BorderRadius.circular(15),
                        child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                    child: _picture(item['image'],
                                        full: true, size: 108)),
                                const SizedBox(height: 6),
                                Text('${item['name']}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                Text(_money(_number(item['price_minor'])),
                                    style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        fontWeight: FontWeight.bold)),
                              ],
                            )),
                      ));
                    },
                  )),
          if (_moreMenu)
            TextButton(
                onPressed: _loading ? null : () => _load(next: true),
                child: const Text('عرض المزيد')),
        ]));
        final basket = _draftBasket();
        return bounds.maxWidth < 700
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [menu, const SizedBox(height: 12), basket])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: menu),
                const SizedBox(width: 14),
                Expanded(flex: 2, child: basket),
              ]);
      }),
    ]);
  }

  Future<void> _chooseDish(_Json item) async {
    final note = TextEditingController();
    bool large = false, extra = false;
    final largePrice = _number(item['large_minor']),
        extraPrice = _number(item['extra_minor']);
    int price() =>
        _number(item['price_minor']) +
        (large ? largePrice : 0) +
        (extra ? extraPrice : 0);
    try {
      final result = await _form(
          '${item['name']}',
          '',
          (change) => [
                _picture(item['image'], full: true, size: 125),
                if (largePrice > 0)
                  DropdownButtonFormField(
                      initialValue: large,
                      decoration: const InputDecoration(labelText: 'الحجم'),
                      items: [
                        const DropdownMenuItem(
                            value: false, child: Text('عادي')),
                        DropdownMenuItem(
                            value: true,
                            child: Text('كبير · +${_money(largePrice)}'))
                      ],
                      onChanged: (value) =>
                          change(() => large = value == true)),
                if (extraPrice > 0)
                  CheckboxListTile(
                      value: extra,
                      onChanged: (value) => change(() => extra = value == true),
                      title: Text('إضافة · +${_money(extraPrice)}')),
                _field(note, 'ملاحظة للمطبخ', max: 160),
                _pair('الإجمالي', _money(price())),
              ],
          () => {
                'item_id': item['id'],
                'name': item['name'],
                'station': item['station'],
                'large': large,
                'extra': extra,
                'note': note.text.trim(),
                'unit_minor': price(),
                'quantity': 1
              },
          write: false,
          save: 'إضافة للطلب');
      if (!mounted || result == null) return;
      final existing =
          _draft.where((row) => _sameDish(row, result)).firstOrNull;
      if (existing != null && _number(existing['quantity']) >= 100) {
        _notice('وصلت للحد الأعلى لهذا البند.');
        return;
      }
      _update(() {
        if (existing == null) {
          _draft.add(result);
        } else {
          existing['quantity'] = _number(existing['quantity']) + 1;
        }
      });
    } finally {
      _disposeFields([note]);
    }
  }

  bool _sameDish(_Json a, _Json b) =>
      ['item_id', 'large', 'extra', 'note'].every((key) => a[key] == b[key]);

  String _options(_Json item) => [
        if (_yes(item['large'])) 'كبير',
        if (_yes(item['extra'])) 'إضافة',
        if ((item['note'] ?? '').toString().isNotEmpty) '${item['note']}',
      ].join(' · ');

  void _changeLine(_Json line, int difference) {
    final quantity = _number(line['quantity']) + difference;
    if (quantity > 100) return;
    _update(() {
      if (quantity <= 0) {
        _draft.remove(line);
      } else {
        line['quantity'] = quantity;
      }
    });
  }

  Widget _draftBasket() => _card(Column(
        key: const ValueKey('restaurant-draft'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('الطلب الحالي',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (_draft.isEmpty) _empty('أضف أول صنف للطلب.'),
          for (final item in _draft)
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('${item['name']}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      if (_options(item).isNotEmpty) Text(_options(item)),
                      Text(_money(_number(item['unit_minor']) *
                          _number(item['quantity']))),
                    ])),
                IconButton(
                    onPressed: () => _changeLine(item, -1),
                    tooltip: 'إنقاص الكمية',
                    icon: const Icon(Icons.remove)),
                Text('${item['quantity']}'),
                IconButton(
                    onPressed: () => _changeLine(item, 1),
                    tooltip: 'زيادة الكمية',
                    icon: const Icon(Icons.add)),
              ]),
              const Divider(),
            ]),
          _pair('الإجمالي', _money(_draftTotal)),
          FilledButton(
              onPressed: _draft.isEmpty ? null : _sendOrder,
              child: Text(
                  _editing == null ? 'إرسال للمطبخ' : 'إرسال التعديل للمطبخ')),
        ],
      ));

  Widget _orderDock() => Material(
        color: Theme.of(_themeContext).colorScheme.surface,
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            Expanded(child: Text('الطلب · ${_money(_draftTotal)}')),
            FilledButton(
                onPressed: _sendOrder, child: const Text('مراجعة وإرسال')),
          ]),
        ),
      );

  Future<void> _sendOrder() async {
    if (_draft.isEmpty) return;
    if (_channel == 'table' && _tableId == null) {
      _notice('اختَر الطاولة أولًا.');
      return;
    }
    final payload = {
      if (_editing != null) 'id': _editing!['id'],
      'revision': _editing?['revision'] ?? 0,
      'channel': _channel,
      'table_id': _channel == 'table' ? _tableId : null,
      'items': [
        for (final item in _draft)
          {
            for (final field in [
              'item_id',
              'quantity',
              'large',
              'extra',
              'note',
              'unit_minor'
            ])
              field: item[field]
          }
      ],
    };
    final result = await _form(
        _editing == null ? 'إرسال الطلب للمطبخ' : 'إرسال تعديل الطلب',
        'send',
        (_) => [
              for (final item in _draft)
                _pair(
                    '${item['name']} × ${item['quantity']}',
                    _money(_number(item['unit_minor']) *
                        _number(item['quantity']))),
              _pair('الإجمالي', _money(_draftTotal)),
            ],
        () => payload,
        save: 'إرسال للمطبخ');
    if (!mounted || result == null) return;
    _clearDraft();
    _notice('تم إرسال الطلب للمطبخ.');
    _go(_Page.kitchen);
  }

  void _clearDraft() => _update(() {
        _draft.clear();
        _editing = null;
        _channel = 'takeaway';
        _tableId = null;
      });

  Future<void> _editOrder(_Json order) async {
    if (_draft.isNotEmpty) {
      final confirm = await _form(
          'استبدال المسودة الحالية؟',
          '',
          (_) => [
                const Text(
                    'فتح الطلب للتعديل يستبدل الأصناف الموجودة في المسودة الحالية.'),
              ],
          () => {'ok': true},
          write: false,
          save: 'فتح الطلب للتعديل');
      if (!mounted || confirm == null) return;
    }
    _update(() {
      _editing = order;
      _draft
        ..clear()
        ..addAll(_list(order['items']));
      _channel = order['channel'] as String;
      _tableId = order['table_id'] == null ? null : _number(order['table_id']);
    });
    _go(_Page.order);
  }

  Widget _kitchenView() {
    final orders = _kitchen
        .where((row) =>
            _station == null ||
            _list(row['items']).any((item) => item['station'] == _station))
        .toList();
    final stages = ['new', 'preparing', 'ready'];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _heading(
          'شاشة المطبخ',
          'الوقت من إرسال الطلب · تنبيه بعد 10 دقائق وتأخير بعد 15 دقيقة.',
          Wrap(spacing: 7, children: [
            OutlinedButton.icon(
                onPressed: () => _update(() => _sound = !_sound),
                icon: Icon(_sound
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined),
                label: Text(_sound ? 'الصوت مفعّل' : 'تفعيل الصوت')),
            FilledButton(
                onPressed: () => _go(_Page.order),
                child: const Text('طلب جديد')),
          ])),
      Wrap(spacing: 8, children: [
        for (final key in <String?>[null, ..._stations.keys])
          ChoiceChip(
              label: Text(_stations[key] ?? 'كل المحطات'),
              selected: _station == key,
              onSelected: (_) => _update(() => _station = key)),
      ]),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, bounds) {
        Widget lane(String stage, int index) {
          final current =
              orders.where((row) => row['status'] == stage).toList();
          final tint = [
            const Color(0xfff4e6db),
            const Color(0xfff3e9cb),
            const Color(0xffe2f0e8),
          ][index];
          final darker = [
            const Color(0xff4b3025),
            const Color(0xff463b24),
            const Color(0xff203c32),
          ][index];
          return _card(
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DecoratedBox(
                    decoration: BoxDecoration(
                        color: _night ? darker : tint,
                        borderRadius: BorderRadius.circular(8)),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: _pair(_states[stage]!, '${current.length}'))),
                if (current.isEmpty) _empty('لا توجد طلبات هنا.'),
                for (final order in current)
                  Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: _ticket(order)),
              ]),
              padding: 9);
        }

        if (bounds.maxWidth < 760) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, stage) in stages.indexed)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: lane(stage, index)),
              ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (index, stage) in stages.indexed)
            Expanded(
                child: Padding(
                    padding: EdgeInsetsDirectional.only(end: index < 2 ? 9 : 0),
                    child: lane(stage, index))),
        ]);
      }),
    ]);
  }

  String _where(_Json order) =>
      order['table_name']?.toString() ?? _channels[order['channel']] ?? '';
  String _duration(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  Widget _ticket(_Json order) {
    final id = _number(order['id']);
    final status = order['status'];
    final delta = DateTime.now().millisecondsSinceEpoch ~/ 1000 +
        _clockOffset -
        _number(order['sent_epoch']);
    final seconds = delta < 0 ? 0 : delta;
    final delayed = seconds >= 900 && status != 'ready';
    final waiting = seconds >= 600 && status != 'ready';
    final accent = Theme.of(_themeContext).colorScheme;
    return TweenAnimationBuilder<double>(
      key: ValueKey('ticket-$id-$status'),
      tween: Tween(begin: .94, end: 1),
      duration: MediaQuery.disableAnimationsOf(_themeContext)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      builder: (context, value, child) => Opacity(opacity: value, child: child),
      child: _card(
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _pair('#$id', _where(order)),
        Text(
            '${_duration(seconds)}${delayed ? ' · متأخر' : waiting ? ' · انتباه' : ''}',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: delayed
                    ? accent.error
                    : waiting
                        ? accent.tertiary
                        : accent.onSurfaceVariant)),
        const Divider(),
        for (final item in _list(order['items']))
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Chip(label: Text('${item['quantity']}')),
                const SizedBox(width: 7),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('${item['name']}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(
                          '${_stations[item['station']]}${_options(item).isEmpty ? '' : ' · ${_options(item)}'}'),
                    ])),
              ])),
        const SizedBox(height: 8),
        FilledButton(
            onPressed: _cashierRole && status != 'ready'
                ? null
                : () => status == 'ready'
                    ? _details(id)
                    : _confirmAction(order, 'advance',
                        status == 'new' ? 'بدء التحضير' : 'الطلب كامل جاهز'),
            child: Text(status == 'new'
                ? 'بدء التحضير'
                : status == 'preparing'
                    ? 'الطلب كامل جاهز'
                    : 'الدفع والتسليم')),
        if (status != 'ready')
          Wrap(spacing: 7, children: [
            TextButton(
                onPressed: () => _editOrder(order), child: const Text('تعديل')),
            TextButton(
                onPressed: () => _cancelOrder(order),
                child: const Text('إلغاء')),
          ]),
      ])),
    );
  }

  Widget _historyView() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _heading(
            'سجل الطلبات',
            'راجع حالة الطلب والمدفوعات والإلغاءات.',
            OutlinedButton(
                onPressed: () => _go(_Page.kitchen),
                child: const Text('شاشة المطبخ'))),
        _card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_history.isEmpty && !_loading) _empty('لسه ما في طلبات.'),
          for (final order in _history)
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text('طلب #${order['id']} · ${_where(order)}'),
              subtitle:
                  Text('${_states[order['status']]} · ${order['created_at']}'),
              trailing: Text(_money(_number(order['total_minor']))),
              onTap: () => _details(_number(order['id'])),
            ),
          if (_moreHistory)
            TextButton(
                onPressed: _loading ? null : () => _load(next: true),
                child: const Text('عرض المزيد')),
        ])),
      ]);

  Future<void> _details(int id) async {
    if (_dialog) return;
    _Json order;
    try {
      final result = await _get('orders', {'id': id});
      order = _object(result['order']);
    } catch (error) {
      if (mounted) _notice(_message(error));
      return;
    }
    if (!mounted || _dialog) return;
    final state = order['status'];
    final payments = _list(order['payments']);
    final remaining =
        _number(order['total_minor']) - _number(order['paid_minor']);
    _dialog = true;
    String? action;
    try {
      action = await showDialog<String>(
          context: _themeContext,
          builder: (context) => AlertDialog(
                title: Text('طلب #$id · ${_where(order)}'),
                content: SizedBox(
                    width: 430,
                    child: SingleChildScrollView(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _pair('الحالة', '${_states[state]}'),
                        for (final item in _list(order['items']))
                          _pair(
                              '${item['name']} × ${item['quantity']}',
                              _money(_number(item['unit_minor']) *
                                  _number(item['quantity']))),
                        _pair(
                            'الإجمالي', _money(_number(order['total_minor']))),
                        for (final (index, payment) in payments.indexed)
                          _pair(
                              'حصة ${index + 1} · ${payment['method'] == 'cash' ? 'نقدي' : 'بطاقة'}',
                              _money(_number(payment['amount_minor']))),
                        if (payments.isNotEmpty)
                          _pair('المتبقي', _money(remaining)),
                        if (order['cancel_reason'] case final String reason)
                          _pair('سبب الإلغاء', reason),
                      ],
                    ))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('إغلاق')),
                  if (state == 'new' || state == 'preparing')
                    OutlinedButton(
                        onPressed: () => Navigator.pop(context, 'edit'),
                        child: const Text('تعديل')),
                  if (['new', 'preparing', 'ready'].contains(state) &&
                      order['channel'] == 'table')
                    OutlinedButton(
                        onPressed: () => Navigator.pop(context, 'transfer'),
                        child: const Text('نقل الطاولة')),
                  if (['new', 'preparing', 'ready'].contains(state) &&
                      payments.isEmpty)
                    TextButton(
                        onPressed: () => Navigator.pop(context, 'cancel'),
                        child: const Text('إلغاء الطلب')),
                  if (state == 'ready' && (remaining > 0 || payments.isEmpty))
                    FilledButton(
                        onPressed: () => Navigator.pop(context, 'pay'),
                        child: const Text('دفع الحساب')),
                  if (state == 'ready' && remaining == 0 && payments.isNotEmpty)
                    FilledButton(
                        onPressed: () => Navigator.pop(context, 'deliver'),
                        child: const Text('تسليم الطلب')),
                ],
              ));
    } finally {
      _dialog = false;
    }
    if (!mounted) return;
    switch (action) {
      case 'edit':
        await _editOrder(order);
      case 'cancel':
        await _cancelOrder(order);
      case 'transfer':
        await _transfer(order);
      case 'pay':
        await _payOrder(order);
      case 'deliver':
        await _confirmAction(order, 'deliver', 'تسليم الطلب');
    }
  }

  _Json _identity(_Json order) =>
      {'id': order['id'], 'revision': order['revision']};

  Future<void> _confirmAction(
      _Json order, String endpoint, String title) async {
    final result = await _form(
        title,
        endpoint,
        (_) => [Text('طلب #${order['id']} · ${_where(order)}')],
        () => _identity(order),
        save: title);
    if (!mounted || result == null) return;
    _notice(endpoint == 'deliver' ? 'تم تسليم الطلب.' : 'تم تحديث حالة الطلب.');
    await _load();
  }

  Future<void> _cancelOrder(_Json order) async {
    final reason = TextEditingController();
    try {
      final result = await _form(
          'إلغاء طلب #${order['id']}',
          'cancel',
          (_) => [
                _field(reason, 'سبب الإلغاء', max: 250),
              ],
          () => reason.text.trim().length < 3
              ? null
              : {..._identity(order), 'reason': reason.text.trim()},
          save: 'تأكيد الإلغاء');
      if (!mounted || result == null) return;
      _notice('تم إلغاء الطلب.');
      await _load();
    } finally {
      _disposeFields([reason]);
    }
  }

  Future<void> _transfer(_Json order) async {
    List<_Json> tables;
    try {
      tables = _list((await _get('tables'))['tables']);
    } catch (error) {
      if (mounted) _notice(_message(error));
      return;
    }
    if (!mounted) return;
    final available = tables
        .where((table) => table['order'] == null && !_yes(table['reserved']))
        .toList();
    if (available.isEmpty) {
      _notice('كل الطاولات مشغولة أو محجوزة.');
      return;
    }
    int id = _number(available.first['id']);
    final result = await _form(
        'نقل طلب #${order['id']}',
        'transfer',
        (change) => [
              DropdownButtonFormField(
                  initialValue: id,
                  decoration:
                      const InputDecoration(labelText: 'الطاولة المتاحة'),
                  items: [
                    for (final table in available)
                      DropdownMenuItem(
                          value: _number(table['id']),
                          child: Text('${table['name']}'))
                  ],
                  onChanged: (value) => change(() => id = value!)),
            ],
        () => {..._identity(order), 'table_id': id},
        save: 'تأكيد النقل');
    if (!mounted || result == null) return;
    _notice('تم نقل الطلب.');
    await _load();
  }

  Future<void> _payOrder(_Json order) async {
    final paid = _list(order['payments']).length;
    final remaining =
        _number(order['total_minor']) - _number(order['paid_minor']);
    int count = order['split_size'] == null ? 1 : _number(order['split_size']);
    String method = 'cash';
    int amount() => remaining ~/ (count - paid);
    final result = await _form(
        'دفع طلب #${order['id']}',
        'pay',
        (change) => [
              _pair('المبلغ المتبقي', _money(remaining)),
              if (paid == 0)
                DropdownButtonFormField(
                    initialValue: count,
                    decoration:
                        const InputDecoration(labelText: 'تقسيم الحساب'),
                    items: [
                      for (int i = 1; i <= 8 && (i == 1 || i <= remaining); i++)
                        DropdownMenuItem(
                            value: i,
                            child:
                                Text(i == 1 ? 'دفعة واحدة' : '$i حصص متساوية'))
                    ],
                    onChanged: (value) => change(() => count = value!)),
              _pair('الحصة ${paid + 1} من $count', _money(amount())),
              DropdownButtonFormField(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                    DropdownMenuItem(value: 'card', child: Text('بطاقة'))
                  ],
                  onChanged: (value) => change(() => method = value!)),
            ],
        () => {
              ..._identity(order),
              'split_size': count,
              'method': method,
              'amount_minor': amount()
            },
        save: 'تسجيل الدفعة');
    if (!mounted || result == null) return;
    final updated = _object(result['order']);
    _notice(updated['total_minor'] == updated['paid_minor']
        ? 'تم دفع الحساب بالكامل.'
        : 'تم تحصيل الحصة.');
    await _load();
    if (mounted) await _details(_number(updated['id']));
  }
}
