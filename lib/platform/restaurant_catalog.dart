part of 'restaurant_workspace.dart';

extension _DiningCatalog on _RestaurantWorkspaceState {
  Widget _floor() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _heading(
            'صالة المطعم',
            'افتح طلب، احجز طاولة أو انقل حسابها.',
            _cashierRole
                ? null
                : FilledButton.icon(
                    onPressed: () => _tableEditor(),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة طاولة'))),
        _card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, children: [
            Chip(
                label: Text(
                    '${_tables.where((table) => table['order'] == null && !_yes(table['reserved'])).length} متاحة')),
            Chip(
                label: Text(
                    '${_tables.where((table) => _yes(table['reserved']) && table['order'] == null).length} محجوزة')),
            Chip(
                label: Text(
                    '${_tables.where((table) => table['order'] != null).length} مشغولة')),
          ]),
          const SizedBox(height: 10),
          LayoutBuilder(
              builder: (context, bounds) => GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: bounds.maxWidth >= 850
                        ? 4
                        : bounds.maxWidth >= 520
                            ? 3
                            : 2,
                    mainAxisExtent: 136,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    children: [
                      for (final table in _tables)
                        Builder(builder: (context) {
                          final order = table['order'] == null
                              ? null
                              : _object(table['order']);
                          final reserved = _yes(table['reserved']);
                          final colors = Theme.of(context).colorScheme;
                          return OutlinedButton(
                            onPressed: () => _tableActions(table, order),
                            style: OutlinedButton.styleFrom(
                                backgroundColor: order != null
                                    ? colors.primaryContainer
                                    : reserved
                                        ? (_night
                                            ? const Color(0xff45371f)
                                            : const Color(0xffffefc6))
                                        : colors.surface,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(15))),
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.table_restaurant_outlined,
                                      size: 28,
                                      color: order != null
                                          ? colors.primary
                                          : const Color(0xff168363)),
                                  const SizedBox(height: 6),
                                  Text('${table['name']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: colors.onSurface,
                                          fontWeight: FontWeight.bold)),
                                  Text(order == null
                                      ? reserved
                                          ? 'محجوزة'
                                          : 'متاحة'
                                      : '${_states[order['status']]} · #${order['id']}'),
                                  Text(order == null
                                      ? '${table['capacity']} أشخاص'
                                      : _money(_number(order['total_minor']) -
                                          _number(order['paid_minor']))),
                                ]),
                          );
                        }),
                    ],
                  )),
        ])),
      ]);

  Future<void> _tableActions(_Json table, _Json? order) async {
    final reserved = _yes(table['reserved']);
    final action = await showDialog<String>(
        context: _themeContext,
        builder: (context) =>
            SimpleDialog(title: Text('${table['name']}'), children: [
              if (order != null)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, 'details'),
                    child: const Text('فتح الطلب'))
              else ...[
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, 'new'),
                    child: Text(
                        reserved ? 'فتح طلب للطاولة المحجوزة' : 'فتح طلب')),
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, 'reserve'),
                    child: Text(reserved ? 'إلغاء الحجز' : 'حجز الطاولة')),
              ],
              if (!_cashierRole)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, 'edit'),
                    child: const Text('تعديل اسم الطاولة والسعة')),
            ]));
    if (!mounted) return;
    switch (action) {
      case 'details':
        await _details(_number(order!['id']));
      case 'edit':
        await _tableEditor(table);
      case 'new':
        if (_editing != null) {
          _notice('أنهِ تعديل الطلب الحالي أولًا.');
          return;
        }
        _update(() {
          _channel = 'table';
          _tableId = _number(table['id']);
        });
        _go(_Page.order);
      case 'reserve':
        final result = await _form(
            reserved ? 'إلغاء الحجز' : 'حجز الطاولة',
            'reserve',
            (_) => [Text('${table['name']} · ${table['capacity']} أشخاص')],
            () => {'table_id': table['id'], 'reserved': !reserved},
            save: 'تأكيد');
        if (mounted && result != null) {
          _notice(reserved ? 'تم إلغاء الحجز.' : 'تم حجز الطاولة.');
          await _load();
        }
    }
  }

  Future<void> _tableEditor([_Json? table]) async {
    final name = TextEditingController(text: table?['name'] as String?);
    final capacity = TextEditingController(text: '${table?['capacity'] ?? 4}');
    try {
      final result = await _form(
          table == null ? 'إضافة طاولة' : 'تعديل الطاولة',
          'table',
          (_) => [
                _field(name, 'اسم الطاولة', max: 80),
                _field(capacity, 'السعة', number: true),
              ], () {
        final value = int.tryParse(capacity.text);
        return name.text.trim().isEmpty ||
                value == null ||
                value < 1 ||
                value > 24
            ? null
            : {
                if (table != null) 'id': table['id'],
                'name': name.text.trim(),
                'capacity': value
              };
      });
      if (mounted && result != null) {
        _notice('تم حفظ الطاولة.');
        await _load();
      }
    } finally {
      _disposeFields([name, capacity]);
    }
  }

  Widget _menuSearch() => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            controller: _query,
            maxLength: 140,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
                labelText: 'ابحث عن صنف',
                counterText: '',
                suffixIcon: IconButton(
                    onPressed: _load,
                    tooltip: 'بحث',
                    icon: const Icon(Icons.search)))),
      );

  Widget _menuView() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _heading(
            'المنيو',
            'عدّل الأصناف والأسعار والإضافات ومحطات التحضير.',
            FilledButton.icon(
                onPressed: () => _menuEditor(),
                icon: const Icon(Icons.add),
                label: const Text('إضافة صنف'))),
        _card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _menuSearch(),
          if (!_loading && _menu.isEmpty) _empty('المنيو فاضية. أضف أول صنف.'),
          for (final item in _menu)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: _picture(item['image']),
              title: Text('${item['name']}'),
              subtitle: Text(
                  '${item['category']} · ${_stations[item['station']]} · ${_money(_number(item['price_minor']))}'),
              trailing: OutlinedButton(
                  onPressed: () => _menuEditor(item),
                  child:
                      Text(_yes(item['active']) ? 'تعديل' : 'موقوف · تعديل')),
            ),
          if (_moreMenu)
            TextButton(
                onPressed: _loading ? null : () => _load(next: true),
                child: const Text('عرض المزيد')),
        ])),
      ]);

  Future<void> _menuEditor([_Json? item]) async {
    final name = TextEditingController(text: item?['name'] as String?);
    final category = TextEditingController(text: item?['category'] as String?);
    final price = TextEditingController(
        text: item == null ? '' : _value(_number(item['price_minor'])));
    final cost = TextEditingController(
        text: item?['cost_minor'] == null
            ? ''
            : _value(_number(item!['cost_minor'])));
    final large =
        TextEditingController(text: _value(_number(item?['large_minor'])));
    final extra =
        TextEditingController(text: _value(_number(item?['extra_minor'])));
    String station = item?['station'] as String? ?? 'grill';
    bool active = item == null || _yes(item['active']);
    String? image = item?['image'] as String?;
    String? imageError;
    try {
      final result = await _form(
          item == null ? 'إضافة صنف' : 'تعديل الصنف',
          'menu',
          (change) => [
                _picture(image, full: true, size: 100),
                Wrap(children: [
                  TextButton.icon(
                      onPressed: () async {
                        try {
                          final selected = await FilePicker.platform.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
                              withData: true);
                          if (!mounted || !_dialog || selected == null) return;
                          final bytes = selected.files.single.bytes;
                          change(() {
                            imageError = bytes == null || bytes.length > 185000
                                ? 'اختر صورة بحجم 180 كيلوبايت أو أقل.'
                                : null;
                            if (imageError == null)
                              image = base64Encode(bytes!);
                          });
                        } catch (_) {
                          if (mounted && _dialog)
                            change(() => imageError = 'تعذّر فتح الصورة.');
                        }
                      },
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('اختيار صورة')),
                  if (image != null)
                    TextButton(
                        onPressed: () => change(() => image = null),
                        child: const Text('حذف الصورة')),
                ]),
                if (imageError != null) Text(imageError!),
                _field(name, 'اسم الصنف', max: 140),
                _field(category, 'القسم', max: 80),
                const SizedBox(height: 10),
                DropdownButtonFormField(
                    initialValue: station,
                    decoration:
                        const InputDecoration(labelText: 'محطة التحضير'),
                    items: [
                      for (final item in _stations.entries)
                        DropdownMenuItem(
                            value: item.key, child: Text(item.value))
                    ],
                    onChanged: (value) => change(() => station = value!)),
                _field(price, 'السعر الأساسي', number: true),
                _field(cost, 'تكلفة الصنف الأساسية · اختياري', number: true),
                _field(large, 'فرق سعر الحجم الكبير', number: true),
                _field(extra, 'سعر الإضافة', number: true),
                SwitchListTile(
                    value: active,
                    onChanged: (value) => change(() => active = value),
                    title: const Text('متوفر للطلب')),
              ], () {
        final p = _parse(price.text),
            c = _parse(cost.text),
            l = _parse(large.text),
            e = _parse(extra.text);
        if (name.text.trim().isEmpty ||
            category.text.trim().isEmpty ||
            p == null ||
            l == null ||
            e == null ||
            (cost.text.trim().isNotEmpty && c == null)) return null;
        return {
          if (item != null) 'id': item['id'],
          'name': name.text.trim(),
          'category': category.text.trim(),
          'station': station,
          'price_minor': p,
          'cost_minor': c,
          'large_minor': l,
          'extra_minor': e,
          'active': active,
          'image': image
        };
      }, save: 'حفظ الصنف');
      if (mounted && result != null) {
        _notice('تم حفظ الصنف.');
        await _load();
      }
    } finally {
      _disposeFields([name, category, price, cost, large, extra]);
    }
  }
}
