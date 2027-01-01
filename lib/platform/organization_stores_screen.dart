import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../branding/store_branding.dart';
import '../core/utils/app_colors.dart';
import 'platform_session.dart';
import 'business_activity.dart';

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
      'manager_profile_requires_review' =>
        'تعديل هذا الحساب بيحتاج مراجعة من إدارة المنصة.',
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

String organizationPlanLabel(Map? plan) {
  if (plan == null) return 'الخطة غير محددة';
  if (plan['is_active'] == false) return 'الخطة غير مفعّلة';
  return plan['price_minor'] == 0 ? 'الخطة المجانية' : 'خطة ${plan['name']}';
}

class OrganizationToolbarTitle extends StatelessWidget {
  const OrganizationToolbarTitle({super.key, required this.name, this.plan});

  final String name;
  final Map? plan;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(organizationPlanLabel(plan),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium),
        ],
      );
}

class PlatformStoreStatusBadge extends StatelessWidget {
  const PlatformStoreStatusBadge(
      {super.key,
      this.provisionStatus,
      required this.status,
      required this.available});
  final Object? provisionStatus, status;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch ((provisionStatus, status, available)) {
      ('failed', _, _) => (
          'تعذّر التجهيز',
          Icons.error_outline,
          const Color(0xffa73336)
        ),
      ('queued', _, _) => (
          'بانتظار التجهيز',
          Icons.schedule,
          const Color(0xff82530d)
        ),
      ('running', _, _) || (_, 'provisioning', _) => (
          'قيد التجهيز',
          Icons.build_outlined,
          const Color(0xff82530d)
        ),
      (_, _, true) => (
          'جاهز',
          Icons.check_circle_outline,
          const Color(0xff166039)
        ),
      (_, 'maintenance', _) => (
          'قيد الصيانة',
          Icons.handyman_outlined,
          const Color(0xff82530d)
        ),
      (_, 'draft', _) => (
          'مسودة',
          Icons.edit_note_outlined,
          const Color(0xff505568)
        ),
      (_, 'suspended', _) => (
          'موقوف',
          Icons.pause_circle_outline,
          const Color(0xffa73336)
        ),
      _ => ('غير متاح', Icons.info_outline, const Color(0xff505568)),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withAlpha(24), Colors.white),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(label,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

class PlatformStoreCard extends StatelessWidget {
  const PlatformStoreCard({
    super.key,
    required this.storeId,
    required this.name,
    required this.branding,
    required this.subtitle,
    this.onTap,
    this.actions = const [],
  });

  final String storeId, name;
  final StoreBranding? branding;
  final Widget subtitle;
  final VoidCallback? onTap;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Card(
        color: Theme.of(context).colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              key: Key('store-$storeId'),
              title: Text(name,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: subtitle,
              leading: StoreBrandLogo(
                branding: branding?.logo == null ? null : branding,
                width: 48,
                height: 48,
                fallback: SizedBox.square(
                  dimension: 48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.storefront_outlined,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
              onTap: onTap,
            ),
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 8),
                child: Wrap(spacing: 8, children: actions),
              ),
          ],
        ),
      );
}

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
  Map? _organizationDetails;
  String get _organizationName =>
      (_organizationDetails?['name'] ?? widget.organization['name']).toString();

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
        _organizationDetails = result['organization'] as Map?;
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
    final created = await showCreateOrganizationStore(context, widget.session, {
      ...widget.organization,
      if (_organizationDetails case final details?)
        ...Map<String, dynamic>.from(details),
    });
    if (created && mounted) await _load();
  }

  Future<void> _edit(
      Map<String, dynamic> store, StoreBranding? branding) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StoreAccessForm(
        title: 'تعديل بيانات المحل',
        submitLabel: 'حفظ التعديلات',
        photoField: 'logo_base64',
        photoLabel: 'صورة المحل',
        initialPhoto: branding?.logo,
        fields: _storeFields(store),
        submit: (data) async {
          await widget.session.organizationRequest(
              'PATCH', '$_path/${store['id']}',
              data: data);
        },
      ),
    );
    if (result == true && mounted) {
      await _load();
    }
  }

  Widget _card(Map<String, dynamic> store) {
    final id = store['id'].toString();
    final branding = StoreBranding.parse(store['branding'], storeId: id) ??
        widget.session.stores
            .where((choice) => choice.id == id)
            .firstOrNull
            ?.branding;
    return PlatformStoreCard(
      storeId: id,
      name: store['name'].toString(),
      branding: branding,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PlatformStoreStatusBadge(
              provisionStatus: store['provision_status'],
              status: store['status'],
              available: store['can_manage'] == true),
          _ContactDetails(
              phone: store['contact_phone'], email: store['contact_email']),
        ],
      ),
      actions: [
        OutlinedButton.icon(
          onPressed: () => _edit(store, branding),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('تعديل المحل'),
        ),
        if (store['can_manage'] == true)
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) =>
                  _StoreManagersScreen(session: widget.session, store: store),
            )),
            icon: const Icon(Icons.manage_accounts_outlined, size: 18),
            label: const Text('إدارة المدير'),
          ),
        if (store['can_retry'] == true)
          TextButton(
            onPressed: _loading ? null : () => _retry(id),
            child: const Text('إعادة التجهيز'),
          ),
      ],
    );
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: OrganizationToolbarTitle(
              name: _organizationName,
              plan: _organizationDetails?['plan'] as Map?),
          actions: [
            if (_canCreate)
              IconButton(
                  tooltip: 'إضافة محل',
                  onPressed: _loading ? null : _create,
                  icon: const Icon(Icons.add_business_outlined)),
            IconButton(
              tooltip: 'إعدادات المؤسسة',
              onPressed: _loading
                  ? null
                  : () async {
                      final saved = await showOrganizationSettings(
                          context,
                          widget.session,
                          _organizationDetails ?? widget.organization);
                      if (saved && mounted) await _load();
                    },
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text('أهلًا بمؤسسة $_organizationName',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      if (_loading) const LinearProgressIndicator(),
                      if (_error != null) Text(_error!),
                      if (!_canCreate && !_loading && _error == null)
                        const Text(
                            'إضافة المحلات من التطبيق غير مفعّلة لهذه المؤسسة.'),
                      if (!_loading && _error == null && _stores.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Text('ما في محلات تابعة لهذه المؤسسة بعد.'),
                        ),
                      const SizedBox(height: 8),
                      for (final store in _stores) _card(store),
                    ],
                  ),
                ))),
      );
}

Future<bool> showOrganizationSettings(BuildContext context,
        PlatformSession session, Map organization) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StoreAccessForm(
        title: 'إعدادات المؤسسة',
        description: organizationPlanLabel(organization['plan'] as Map?),
        submitLabel: 'حفظ التعديلات',
        fields: [
          _Field('name', 'اسم المؤسسة',
              initial: organization['name']?.toString()),
          _Field('billing_email', 'بريد المؤسسة الإلكتروني',
              latin: true,
              keyboard: TextInputType.emailAddress,
              initial: organization['billing_email']?.toString()),
        ],
        submit: (data) async {
          await session.organizationRequest(
              'PATCH', 'organizations/${organization['id']}/profile',
              data: data);
        },
      ),
    ) ??
    false;

List<_Field> _storeFields([Map<String, dynamic>? store]) => [
      _Field('name', 'اسم المحل', initial: store?['name']?.toString()),
      if (store == null)
        const _Field('slug', 'رابط المحل', hint: 'my-store', latin: true),
      _Field('contact_phone', 'رقم جوال المحل',
          latin: true,
          keyboard: TextInputType.phone,
          initial: store?['contact_phone']?.toString()),
      _Field('contact_email', 'بريد المحل الإلكتروني',
          latin: true,
          keyboard: TextInputType.emailAddress,
          initial: store?['contact_email']?.toString()),
      _Field('timezone', 'المنطقة الزمنية',
          latin: true,
          initial: store?['timezone']?.toString() ?? 'Asia/Hebron'),
      _Field('currency', 'العملة',
          choices: const ['ILS', 'USD', 'JOD'],
          initial: store?['currency']?.toString()),
    ];

class _ContactDetails extends StatelessWidget {
  const _ContactDetails({this.phone, this.email});
  final Object? phone, email;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (email != null && email.toString().isNotEmpty)
            Text(email.toString(), textDirection: TextDirection.ltr),
          if (phone != null && phone.toString().isNotEmpty)
            Text(phone.toString(), textDirection: TextDirection.ltr),
        ],
      );
}

Future<bool> showCreateOrganizationStore(BuildContext context,
    PlatformSession session, Map<String, dynamic> organization) async {
  final organizationId = organization['id'].toString();
  final types = (organization['creatable_business_types'] as List? ?? [])
      .map(BusinessActivity.parse)
      .whereType<BusinessActivity>()
      .toList();
  final requestId = const Uuid().v4();
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _StoreAccessForm(
          title: 'إضافة محل',
          submitLabel: 'إضافة وتجهيز',
          photoField: 'logo_base64',
          photoLabel: 'صورة المحل',
          fields: [
            if (types.length > 1)
              _Field('business_type', 'نوع النشاط',
                  choices: types.map((activity) => activity.name).toList(),
                  initial:
                      organization['preferred_business_type']?.toString() ??
                          'retail'),
            ..._storeFields(),
          ],
          submit: (values) async {
            await session.organizationRequest(
                'POST', 'organizations/$organizationId/stores',
                data: {...values, 'request_id': requestId});
          },
        ),
      ) ??
      false;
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

  Future<void> _editManager(Map<String, dynamic> member, Map user) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StoreAccessForm(
        title: 'تعديل بيانات المدير',
        submitLabel: 'حفظ التعديلات',
        photoField: 'photo_base64',
        photoLabel: 'صورة المدير',
        initialPhoto: _managerPhoto(user['photo_base64']),
        fields: [
          _Field('name', 'اسم المدير', initial: user['name']?.toString()),
          _Field('email', 'بريد المدير',
              latin: true,
              keyboard: TextInputType.emailAddress,
              initial: user['email']?.toString()),
          _Field('phone', 'رقم جوال المدير',
              latin: true,
              optional: true,
              keyboard: TextInputType.phone,
              initial: user['phone']?.toString()),
          const _Field('password', 'كلمة مرور جديدة',
              optional: true,
              password: true,
              hint: 'اتركها فارغة للإبقاء على الكلمة الحالية'),
        ],
        submit: (data) async {
          await widget.session.organizationRequest(
              'PATCH', '$_path/memberships/${member['id']}/profile',
              data: data);
        },
      ),
    );
    if (saved == true && mounted) await _refresh();
  }

  Widget _managerCard(Map<String, dynamic> member) {
    final user = member['user'] as Map? ?? const {};
    final photo = _managerPhoto(user['photo_base64']);
    final active = member['status'] == 'active';
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.whiteColor2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: CircleAvatar(
              foregroundImage: photo == null ? null : MemoryImage(photo),
              child: const Icon(Icons.person_outline),
            ),
            title: Text(user['name']?.toString() ?? 'مدير'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(active ? 'نشط' : 'موقوف'),
                _ContactDetails(email: user['email'], phone: user['phone']),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 8),
            child: Wrap(spacing: 8, children: [
              if (member['can_edit_profile'] == true)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _editManager(member, user),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('تعديل بيانات المدير'),
                )
              else if (member['can_edit_profile'] == false)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child:
                      Text('تعديل هذا الحساب بيحتاج مراجعة من إدارة المنصة.'),
                ),
              if (active || member['status'] == 'suspended')
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _refresh(() async {
                            await widget.session.organizationRequest(
                              'PATCH',
                              '$_path/memberships/${member['id']}',
                              data: {'status': active ? 'suspended' : 'active'},
                            );
                          }),
                  child: Text(active ? 'إيقاف' : 'تفعيل'),
                ),
            ]),
          ),
        ],
      ),
    );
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
              for (final member in _members) _managerCard(member),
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

Uint8List? _managerPhoto(Object? photo) {
  if (photo is! String || photo.length > 262144) return null;
  try {
    return base64Decode(photo);
  } on FormatException {
    return null;
  }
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
      this.optional = false,
      this.initial,
      this.keyboard,
      this.choices});

  final String key, label;
  final String? hint, initial;
  final bool latin, password, optional;
  final TextInputType? keyboard;
  final List<String>? choices;
}

class _StoreAccessForm extends StatefulWidget {
  const _StoreAccessForm({
    required this.title,
    required this.submitLabel,
    required this.fields,
    required this.submit,
    this.photoField,
    this.photoLabel,
    this.initialPhoto,
    this.description,
  });

  final String title, submitLabel;
  final List<_Field> fields;
  final Future<void> Function(Map<String, String>) submit;
  final String? photoField, photoLabel;
  final Uint8List? initialPhoto;
  final String? description;

  @override
  State<_StoreAccessForm> createState() => _StoreAccessFormState();
}

class _StoreAccessFormState extends State<_StoreAccessForm> {
  final _form = GlobalKey<FormState>();
  final _values = <String, String>{};
  bool _busy = false;
  bool _pickingPhoto = false;
  String? _error;
  Uint8List? _photo;

  Future<void> _pickPhoto() async {
    setState(() => _pickingPhoto = true);
    try {
      final file = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 256,
          maxHeight: 256,
          imageQuality: 80);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر فتح الصورة. اختر صورة ثانية.');
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    _form.currentState!.save();
    if (_photo != null) _values[widget.photoField!] = base64Encode(_photo!);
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
  Widget build(BuildContext context) {
    final photo = _photo ?? widget.initialPhoto;
    final palette = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy && !_pickingPhoto,
      child: AlertDialog(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(widget.title),
        content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.description != null)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(widget.description!)),
                    if (widget.photoField != null) ...[
                      Center(
                          child: CircleAvatar(
                        radius: 40,
                        foregroundImage:
                            photo == null ? null : MemoryImage(photo),
                        child: Icon(
                            widget.photoField == 'logo_base64'
                                ? Icons.storefront_outlined
                                : Icons.person_outline,
                            size: 32),
                      )),
                      TextButton.icon(
                        onPressed: _busy || _pickingPhoto ? null : _pickPhoto,
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: Text(
                            '${photo == null ? 'اختيار' : 'تغيير'} ${widget.photoLabel}'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    for (final field in widget.fields)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: field.choices != null
                            ? DropdownButtonFormField<String>(
                                initialValue:
                                    field.choices!.contains(field.initial)
                                        ? field.initial
                                        : field.choices!.first,
                                decoration: InputDecoration(
                                    labelText: field.label,
                                    border: const OutlineInputBorder()),
                                items: [
                                  for (final choice in field.choices!)
                                    DropdownMenuItem(
                                        value: choice,
                                        child: Text(field.key == 'business_type'
                                            ? BusinessActivity.parse(choice)!
                                                .label
                                            : choice)),
                                ],
                                onChanged: _busy ? null : (_) {},
                                onSaved: (value) => _values[field.key] = value!,
                              )
                            : TextFormField(
                                initialValue: field.initial,
                                enabled: !_busy,
                                keyboardType: field.keyboard,
                                decoration: InputDecoration(
                                    labelText: field.label,
                                    hintText: field.hint,
                                    border: const OutlineInputBorder()),
                                textDirection:
                                    field.latin ? TextDirection.ltr : null,
                                obscureText: field.password,
                                autocorrect: !field.latin && !field.password,
                                enableSuggestions: !field.password,
                                validator: (value) {
                                  final text = value?.trim() ?? '';
                                  if (text.isEmpty) {
                                    return field.optional
                                        ? null
                                        : 'هذا الحقل مطلوب.';
                                  }
                                  if (field.optional &&
                                      field.password &&
                                      value!.length < 12) {
                                    return 'استخدم 12 حرفًا على الأقل.';
                                  }
                                  if (field.keyboard ==
                                          TextInputType.emailAddress &&
                                      !text.contains('@')) {
                                    return 'أدخل بريدًا إلكترونيًا صالحًا.';
                                  }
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
            )),
        actions: [
          TextButton(
              onPressed:
                  _busy || _pickingPhoto ? null : () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: _busy || _pickingPhoto ? null : _submit,
              child: Text(widget.submitLabel)),
        ],
      ),
    );
  }
}
