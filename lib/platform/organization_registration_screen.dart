import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  @override
  void dispose() {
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
      if (!mounted) return;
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
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
      appBar: AppBar(title: const Text('تسجيل مؤسسة')),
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
                  if (verifying) ...[
                    Text('أدخل رمز التأكيد المرسل إلى ${_email.text.trim()}.'),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _code,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration:
                          const InputDecoration(labelText: 'رمز التأكيد'),
                      validator: (value) => value?.length == 6
                          ? null
                          : 'أدخل الرمز من ستة أرقام.',
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _registrationId = null;
                                _error = null;
                                _code.clear();
                              }),
                      child: const Text('العودة وطلب رمز جديد'),
                    ),
                  ] else ...[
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
