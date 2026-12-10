import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pin_code_fields/pin_code_fields.dart';

import 'platform_session.dart';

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
    return Scaffold(
      appBar: AppBar(
          title: Text(verifying ? 'تأكيد البريد الإلكتروني' : 'تسجيل مؤسسة')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (verifying)
                    _verificationCode(context)
                  else ...[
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
                  if (_error != null) Text(_error!),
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
          ),
        ),
      ),
    );
  }
}
