import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pin_code_fields/pin_code_fields.dart';

import 'platform_session.dart';
import 'business_activity.dart';

class OrganizationRegistrationScreen extends StatefulWidget {
  const OrganizationRegistrationScreen({super.key, required this.session});

  final PlatformSession session;

  @override
  State<OrganizationRegistrationScreen> createState() =>
      _OrganizationRegistrationScreenState();
}

class _OrganizationRegistrationScreenState
    extends State<OrganizationRegistrationScreen> {
  final _form = GlobalKey<FormState>();
  final _organization = TextEditingController();
  final _owner = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final _code = TextEditingController();
  String? _registrationId;
  String? _error;
  bool _busy = false;
  Timer? _timer;
  int _secondsLeft = 0;
  BusinessActivity _activity = BusinessActivity.supermarket;
  bool _showActivities = true;

  @override
  void dispose() {
    _timer?.cancel();
    for (final controller in [
      _organization,
      _owner,
      _email,
      _password,
      _confirmation,
      _code,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _startCountdown([int seconds = 60]) {
    _timer?.cancel();
    setState(() => _secondsLeft = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() =>
          _secondsLeft = (seconds - timer.tick).clamp(0, seconds).toInt());
      if (_secondsLeft == 0) timer.cancel();
    });
  }

  Future<void> _resend() async {
    final id = _registrationId;
    if (id == null || _busy || _secondsLeft > 0) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final seconds = await widget.session.resendOrganizationRegistration(id);
      if (!mounted) return;
      _code.clear();
      _startCountdown(seconds);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم طلب رمز تأكيد جديد.')));
    } on DioException catch (error) {
      if (!mounted) return;
      _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(DioException error) {
    final body = error.response?.data;
    final code = body is Map ? body['code'] : null;
    final fields = body is Map ? body['errors'] : null;
    setState(() {
      _error = switch (code) {
        'organization_registration_code_invalid' =>
          'الرمز غير صحيح أو انتهت صلاحيته. اطلب رمزًا جديدًا عند الحاجة.',
        'organization_registration_unavailable' =>
          'تسجيل المؤسسات غير متاح حاليًا.',
        'organization_registration_rate_limited' =>
          'تم إرسال عدة طلبات. حاول بعد 15 دقيقة.',
        _ => fields is Map && fields.isNotEmpty && fields.values.first is List
            ? (fields.values.first as List).first.toString()
            : 'تعذر إكمال الطلب. حاول مرة ثانية.',
      };
    });
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = _registrationId;
      if (id == null) {
        final created = await widget.session.startOrganizationRegistration({
          'organization_name': _organization.text.trim(),
          'owner_name': _owner.text.trim(),
          'email': _email.text.trim(),
          'password': _password.text,
          'password_confirmation': _confirmation.text,
          'preferred_business_type': _activity.name,
        });
        if (mounted) {
          _password.clear();
          _confirmation.clear();
          setState(() => _registrationId = created);
          _startCountdown();
        }
      } else {
        await widget.session.verifyOrganizationRegistration(id, _code.text);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('تم تسجيل مؤسستك. سجّل الدخول لإضافة محلاتك.')),
          );
          Navigator.of(context).pop();
        }
      }
    } on DioException catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _verificationCode(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: CircleAvatar(
              radius: 30,
              backgroundColor: colors.secondaryContainer,
              child: Icon(Icons.mark_email_read_outlined,
                  size: 30, color: colors.onSecondaryContainer)),
        ),
        const SizedBox(height: 16),
        Text('أكد بريد مؤسستك',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('أدخل رمز التأكيد المكوّن من 6 أرقام المرسل إلى بريدك.',
            textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(_email.text.trim(),
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: theme.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        Directionality(
          textDirection: TextDirection.ltr,
          child: LayoutBuilder(
              builder: (context, constraints) => PinCodeTextField(
                    appContext: context,
                    length: 6,
                    controller: _code,
                    autoDisposeControllers: false,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      TextInputFormatter.withFunction(
                          (_, value) => value.copyWith(
                                text: value.text.replaceAllMapped(
                                    RegExp('[٠-٩۰-۹]'), (match) {
                                  final digit = match[0]!.codeUnitAt(0);
                                  return (digit >= 0x06f0
                                          ? digit - 0x06f0
                                          : digit - 0x0660)
                                      .toString();
                                }),
                              )),
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    pinTheme: PinTheme(
                      shape: PinCodeFieldShape.box,
                      borderRadius: BorderRadius.circular(10),
                      fieldHeight: 52,
                      fieldWidth: ((constraints.maxWidth - 36) / 6)
                          .clamp(24.0, 56.0)
                          .toDouble(),
                      inactiveColor: colors.outlineVariant,
                      activeColor: colors.outline,
                      selectedColor: colors.primary,
                    ),
                    onChanged: (_) {},
                    validator: (value) =>
                        value?.length == 6 ? null : 'أدخل الرمز من ستة أرقام.',
                    errorTextDirection: TextDirection.rtl,
                  )),
        ),
      ],
    );
  }

  Widget _text(TextEditingController controller, String label,
      {bool password = false,
      bool email = false,
      String? Function(String)? validate}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        enabled: !_busy,
        obscureText: password,
        keyboardType: email ? TextInputType.emailAddress : null,
        textDirection: email ? TextDirection.ltr : null,
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          if (value == null || value.trim().isEmpty) return 'هذا الحقل مطلوب.';
          return validate?.call(value);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final verifying = _registrationId != null;
    return ActivityJourney(
      step: verifying
          ? 2
          : _showActivities
              ? 0
              : 1,
      title: verifying
          ? 'التحقق من البريد'
          : _showActivities
              ? 'شو نوع نشاط أول محل؟'
              : 'بيانات المؤسسة',
      description: verifying
          ? 'أكد حسابك لمتابعة تسجيل المؤسسة.'
          : _showActivities
              ? 'اختيارك بيساعدنا نجهّز الأقسام المناسبة لمحلك.'
              : _activity.label,
      child: _showActivities
          ? _activityPicker()
          : Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (verifying)
                    _verificationCode(context)
                  else ...[
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _error = null;
                                _showActivities = true;
                              }),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('تعديل النشاط'),
                    ),
                    _text(_organization, 'اسم المؤسسة'),
                    _text(_owner, 'اسم صاحب المؤسسة'),
                    _text(_email, 'البريد الإلكتروني',
                        email: true,
                        validate: (value) => value.contains('@')
                            ? null
                            : 'أدخل بريدًا إلكترونيًا صالحًا.'),
                    _text(_password, 'كلمة المرور',
                        password: true,
                        validate: (value) => value.length < 12
                            ? 'استخدم 12 حرفًا على الأقل.'
                            : null),
                    _text(_confirmation, 'تأكيد كلمة المرور',
                        password: true,
                        validate: (value) => value == _password.text
                            ? null
                            : 'الكلمتان غير متطابقتين.'),
                  ],
                  if (_error case final message?)
                    Semantics(
                        liveRegion: true,
                        child: Text(message,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                  if (_busy) const LinearProgressIndicator(),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(verifying
                        ? 'تأكيد وتسجيل المؤسسة'
                        : 'إرسال رمز التأكيد'),
                  ),
                  if (verifying) ...[
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: _busy || _secondsLeft > 0 ? null : _resend,
                      icon: const Icon(Icons.refresh),
                      label: const Text('إعادة إرسال الرمز'),
                    ),
                    if (_secondsLeft > 0)
                      Text(
                        '${(_secondsLeft ~/ 60).toString().padLeft(2, '0')}:${(_secondsLeft % 60).toString().padLeft(2, '0')}',
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.center,
                      ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              _timer?.cancel();
                              _code.clear();
                              setState(() {
                                _registrationId = null;
                                _error = null;
                              });
                            },
                      child: const Text('تعديل بيانات التسجيل'),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _activityPicker() => LayoutBuilder(builder: (context, bounds) {
        final colors = Theme.of(context).colorScheme;
        final width = bounds.maxWidth >= 300
            ? (bounds.maxWidth - 10) / 2
            : bounds.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final activity in BusinessActivity.values)
                SizedBox(
                  width: width,
                  child: Semantics(
                    selected: activity == _activity,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        alignment: AlignmentDirectional.centerStart,
                        foregroundColor: colors.onSurface,
                        backgroundColor: activity == _activity
                            ? colors.primaryContainer
                            : colors.surface,
                        padding: const EdgeInsets.all(12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        side: BorderSide(
                            color: activity == _activity
                                ? colors.primary
                                : colors.outlineVariant),
                      ),
                      onPressed: () => setState(() => _activity = activity),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 105),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Icon(activity.icon, color: colors.primary),
                                const Spacer(),
                                if (activity == _activity)
                                  Icon(Icons.check_circle,
                                      color: colors.primary),
                              ]),
                              const SizedBox(height: 8),
                              Text(activity.label,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Text(activity.description,
                                  style: Theme.of(context).textTheme.bodySmall),
                            ]),
                      ),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => setState(() => _showActivities = false),
              child: const Text('متابعة لتسجيل المؤسسة'),
            ),
          ],
        );
      });
}
