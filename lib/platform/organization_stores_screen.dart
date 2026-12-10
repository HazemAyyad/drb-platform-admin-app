import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import 'platform_session.dart';

String _requestError(Object error) {
  if (error is DioException && error.response?.data is Map) {
    final body = error.response!.data as Map;
    final errors = body['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final messages = errors.values.first;
      if (messages is List && messages.isNotEmpty) {
        return messages.first.toString();
      }
    }
    return switch (body['code']) {
      'organization_store_plan_required' =>
        'إدارة المنصة بحاجة لتحديد خطة فعّالة للمحلات الجديدة.',
      'organization_store_request_conflict' =>
        'راجِع قائمة المحلات قبل إعادة الإضافة.',
      'invitation_already_pending' => 'في دعوة فعّالة لهذا البريد.',
      'invitation_invalid' ||
      'invitation_unavailable' =>
        'رمز الدعوة غير صالح أو انتهت صلاحيته.',
      'invited_account_login_required' ||
      'invalid_credentials' =>
        'تحقق من بيانات الحساب المرتبط بالبريد المدعو.',
      'membership_already_exists' => 'هذا الحساب مرتبط بالمحل مسبقًا.',
      'organization_owner_required' ||
      'store_membership_required' =>
        'صلاحية الإدارة غير متاحة لهذا الحساب.',
      'store_operation_busy' => 'تجهيز المحل غير متاح حاليًا. حاول مرة ثانية.',
      _ => 'تعذر إكمال الطلب. حاول مرة ثانية.',
    };
  }
  return 'تعذر الاتصال بالمنصة. حاول مرة ثانية.';
}

List<Map<String, dynamic>> _rows(Object? data) =>
    (data as List).map((row) => Map<String, dynamic>.from(row as Map)).toList();

class OrganizationStoresScreen extends StatefulWidget {
  const OrganizationStoresScreen({
    super.key,
    required this.session,
    required this.organization,
  });

  final PlatformSession session;
  final Map<String, dynamic> organization;

  @override
  State<OrganizationStoresScreen> createState() => _OrganizationStoresState();
}

class _OrganizationStoresState extends State<OrganizationStoresScreen> {
  String get _path => 'organizations/${widget.organization['id']}/stores';
  List<Map<String, dynamic>> _stores = [];
  bool _canCreate = false;
  bool _loading = false;
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_stores.any((store) =>
          store['provision_status'] == 'queued' ||
          store['provision_status'] == 'running')) {
        _load(quiet: true);
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (_loading) return;
    _loading = true;
    if (!quiet) setState(() => _error = null);
    try {
      final result = await widget.session.organizationRequest('GET', _path);
      if (!mounted) return;
      setState(() {
        _stores = _rows(result['stores']);
        _canCreate = result['can_create'] == true;
        _error = null;
      });
    } catch (error) {
      if (mounted && !quiet) setState(() => _error = _requestError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final requestId = const Uuid().v4();
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StoreAccessForm(
        title: 'إضافة محل',
        submitLabel: 'إضافة وتجهيز',
        fields: const [
          _Field('name', 'اسم المحل'),
          _Field('slug', 'رابط المحل', hint: 'my-store', latin: true),
          _Field('timezone', 'المنطقة الزمنية',
              latin: true, initial: 'Asia/Hebron'),
          _Field('currency', 'العملة', choices: ['ILS', 'USD', 'JOD']),
        ],
        submit: (values) async {
          await widget.session.organizationRequest('POST', _path,
              data: {...values, 'request_id': requestId});
        },
      ),
    );
    if (created == true && mounted) await _load();
  }

  Future<void> _retry(String id) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.session.organizationRequest('POST', '$_path/$id/retry');
    } catch (error) {
      if (mounted) setState(() => _error = _requestError(error));
      return;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (mounted) await _load();
  }

  String _state(Map<String, dynamic> store) {
    return switch (store['provision_status']) {
      'failed' => 'تعذّر تجهيز المحل',
      'queued' => 'بانتظار التجهيز',
      'running' => 'جارٍ تجهيز المحل',
      _ => switch (store['status']) {
          'draft' => 'مسودة',
          'active' => 'نشط',
          'maintenance' => 'قيد الصيانة',
          _ => 'غير متاح',
        },
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text('محلات ${widget.organization['name']}'),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (_loading) const LinearProgressIndicator(),
              if (_error != null) Text(_error!),
              if (_canCreate)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _create,
                    icon: const Icon(Icons.add_business_outlined),
                    label: const Text('إضافة محل'),
                  ),
                )
              else if (!_loading && _error == null)
                const Text('إضافة المحلات من التطبيق غير مفعّلة لهذه المؤسسة.'),
              if (!_loading && _error == null && _stores.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('ما في محلات تابعة لهذه المؤسسة بعد.'),
                ),
              for (final store in _stores)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.storefront_outlined),
                    title: Text(store['name'].toString()),
                    subtitle: Text(_state(store)),
                    trailing: store['can_retry'] == true
                        ? TextButton(
                            onPressed: _loading
                                ? null
                                : () => _retry(store['id'].toString()),
                            child: const Text('إعادة التجهيز'),
                          )
                        : store['can_manage'] == true
                            ? TextButton(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => _StoreManagersScreen(
                                        session: widget.session, store: store),
                                  ),
                                ),
                                child: const Text('إدارة المدير'),
                              )
                            : null,
                  ),
                ),
            ],
          ),
        ),
      );
}

class _StoreManagersScreen extends StatefulWidget {
  const _StoreManagersScreen({required this.session, required this.store});

  final PlatformSession session;
  final Map<String, dynamic> store;

  @override
  State<_StoreManagersScreen> createState() => _StoreManagersState();
}

class _StoreManagersState extends State<_StoreManagersScreen> {
  String get _path => 'stores/${widget.store['id']}';
  List<Map<String, dynamic>> _members = [], _invitations = [];
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh([Future<void> Function()? action]) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action?.call();
      final responses = await Future.wait([
        widget.session.organizationRequest('GET', '$_path/memberships'),
        widget.session.organizationRequest('GET', '$_path/invitations'),
      ]);
      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        _members = _rows(responses[0]['memberships'])
            .where((row) => row['role'] == 'manager')
            .toList();
        _invitations = _rows(responses[1]['invitations'])
            .where((row) =>
                row['role'] == 'manager' &&
                row['status'] == 'pending' &&
                DateTime.tryParse(row['expires_at'].toString())?.isAfter(now) ==
                    true)
            .toList();
      });
    } catch (error) {
      if (mounted) setState(() => _error = _requestError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite() async {
    String? code;
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StoreAccessForm(
        title: 'دعوة مدير محل',
        submitLabel: 'إنشاء الدعوة',
        fields: const [_Field('email', 'بريد المدير', latin: true)],
        submit: (values) async {
          final response = await widget.session.organizationRequest(
              'POST', '$_path/invitations',
              data: {...values, 'role': 'manager'});
          code =
              '${(response['invitation'] as Map)['id']}.${response['invitation_token']}';
        },
      ),
    );
    if (created != true || !mounted) return;
    final inviteCode = code!;
    final inviteLink = widget.session.environment.root
        .resolve('platform/store-invitation')
        .replace(fragment: inviteCode)
        .toString();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('رمز دعوة المدير'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
                'الدعوة صالحة لمدة 48 ساعة. بإمكانك كمان مشاركة الرابط مع المدير.'),
            const SizedBox(height: 12),
            SelectableText(inviteCode, textDirection: TextDirection.ltr),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق')),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: inviteLink));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('نسخ الرابط'),
          ),
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: inviteCode));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('نسخ الرمز'),
          ),
        ],
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('مدير محل ${widget.store['name']}')),
        body: RefreshIndicator(
          onRefresh: () => _refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(_error!),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  icon: const Icon(Icons.person_add_outlined),
                  onPressed: _busy ? null : _invite,
                  label: const Text('دعوة مدير'),
                ),
              ),
              if (!_busy &&
                  _error == null &&
                  _members.isEmpty &&
                  _invitations.isEmpty)
                const ListTile(title: Text('ما في مدير معيّن لهذا المحل بعد.')),
              for (final member in _members)
                ListTile(
                  title: Text(
                      (member['user'] as Map?)?['name']?.toString() ?? 'مدير'),
                  subtitle:
                      Text(member['status'] == 'active' ? 'نشط' : 'موقوف'),
                  trailing: TextButton(
                    onPressed: _busy
                        ? null
                        : () => _refresh(() async {
                              await widget.session.organizationRequest(
                                'PATCH',
                                '$_path/memberships/${member['id']}',
                                data: {
                                  'status': member['status'] == 'active'
                                      ? 'suspended'
                                      : 'active',
                                },
                              );
                            }),
                    child:
                        Text(member['status'] == 'active' ? 'إيقاف' : 'تفعيل'),
                  ),
                ),
              for (final invitation in _invitations)
                ListTile(
                  title: Text(invitation['email'].toString()),
                  subtitle: const Text('بانتظار قبول الدعوة'),
                  trailing: TextButton(
                    onPressed: _busy
                        ? null
                        : () => _refresh(() async {
                              await widget.session.organizationRequest('DELETE',
                                  '$_path/invitations/${invitation['id']}');
                            }),
                    child: const Text('إلغاء الدعوة'),
                  ),
                ),
            ],
          ),
        ),
      );
}

Future<void> chooseInvitationAccount(
    BuildContext context, PlatformSession session) async {
  final existingAccount = await showDialog<bool>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('قبول دعوة محل'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('عندي حساب في التطبيق'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('إنشاء حساب جديد'),
        ),
      ],
    ),
  );
  if (existingAccount != null && context.mounted) {
    await showStoreInvitation(context, session,
        existingAccount: existingAccount);
  }
}

Future<void> showStoreInvitation(BuildContext context, PlatformSession session,
    {required bool existingAccount}) async {
  final signedIn = session.account != null;
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _StoreAccessForm(
      title: 'قبول دعوة محل',
      submitLabel: 'قبول الدعوة',
      fields: [
        _Field('code', 'رمز الدعوة',
            latin: true, initial: session.invitationCode),
        if (!signedIn) ...[
          if (existingAccount)
            const _Field('email', 'البريد الإلكتروني', latin: true)
          else
            const _Field('name', 'اسمك'),
          _Field(
              'password', existingAccount ? 'كلمة المرور' : 'كلمة مرور جديدة',
              hint: existingAccount ? null : '12 حرفًا على الأقل',
              password: true),
        ],
      ],
      submit: (values) async {
        final code = values['code']!.split('.');
        await session.acceptStoreInvitation(code[0], code[1],
            existingAccount: existingAccount,
            email: values['email'],
            name: values['name'],
            password: values['password']);
      },
    ),
  );
  if (accepted == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(signedIn
          ? 'تم قبول الدعوة.'
          : 'تم قبول الدعوة. سجّل الدخول ببريدك وكلمة المرور.'),
    ));
    session.clearInvitationCode();
    if (signedIn) await session.reloadAfterInvitation();
  }
}

class _Field {
  const _Field(this.key, this.label,
      {this.hint,
      this.latin = false,
      this.password = false,
      this.initial,
      this.choices});

  final String key, label;
  final String? hint, initial;
  final bool latin, password;
  final List<String>? choices;
}

class _StoreAccessForm extends StatefulWidget {
  const _StoreAccessForm({
    required this.title,
    required this.submitLabel,
    required this.fields,
    required this.submit,
  });

  final String title, submitLabel;
  final List<_Field> fields;
  final Future<void> Function(Map<String, String>) submit;

  @override
  State<_StoreAccessForm> createState() => _StoreAccessFormState();
}

class _StoreAccessFormState extends State<_StoreAccessForm> {
  final _form = GlobalKey<FormState>();
  final _values = <String, String>{};
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.submit(_values);
      if (mounted) {
        setState(() => _busy = false);
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _requestError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AlertDialog(
          title: Text(widget.title),
          content: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final field in widget.fields)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: field.choices != null
                          ? DropdownButtonFormField<String>(
                              initialValue: field.choices!.first,
                              decoration:
                                  InputDecoration(labelText: field.label),
                              items: [
                                for (final choice in field.choices!)
                                  DropdownMenuItem(
                                      value: choice, child: Text(choice)),
                              ],
                              onChanged: _busy ? null : (_) {},
                              onSaved: (value) => _values[field.key] = value!,
                            )
                          : TextFormField(
                              initialValue: field.initial,
                              enabled: !_busy,
                              decoration: InputDecoration(
                                  labelText: field.label, hintText: field.hint),
                              textDirection:
                                  field.latin ? TextDirection.ltr : null,
                              obscureText: field.password,
                              autocorrect: !field.latin && !field.password,
                              enableSuggestions: !field.password,
                              validator: (value) {
                                final text = value?.trim() ?? '';
                                if (text.isEmpty) return 'هذا الحقل مطلوب.';
                                if (field.key == 'code' &&
                                    !RegExp(r'^[0-9a-f-]{36}\.[0-9a-f]{64}$')
                                        .hasMatch(text)) {
                                  return 'تأكد من نسخ الرمز كاملًا.';
                                }
                                return null;
                              },
                              onSaved: (value) => _values[field.key] =
                                  field.password ? value! : value!.trim(),
                            ),
                    ),
                  if (_error != null) Text(_error!),
                  if (_busy) const LinearProgressIndicator(),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(widget.submitLabel)),
          ],
        ),
      );
}
