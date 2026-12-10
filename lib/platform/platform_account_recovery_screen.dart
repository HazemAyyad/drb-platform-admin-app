import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'platform_session.dart';

class PlatformAccountRecoveryScreen extends StatefulWidget {
  const PlatformAccountRecoveryScreen({super.key, required this.session});

  final PlatformSession session;

  @override
  State<PlatformAccountRecoveryScreen> createState() =>
      _PlatformAccountRecoveryScreenState();
}

class _PlatformAccountRecoveryScreenState
    extends State<PlatformAccountRecoveryScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _codeRequested = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit({bool resend = false}) async {
    if (_busy || (!resend && !_form.currentState!.validate())) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final email = _email.text.trim();
      if (!_codeRequested || resend) {
        await widget.session.requestAccountRecovery(email);
        if (!mounted) return;
        setState(() {
          _codeRequested = true;
          _message = 'إذا كان البريد مرتبطًا بحساب، سيصلك رمز الاستعادة.';
        });
      } else {
        await widget.session.resetAccountPassword(
          email: email,
          code: _code.text,
          password: _password.text,
          confirmation: _confirmation.text,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تغيير كلمة المرور. سجّل الدخول.')),
        );
        Navigator.of(context).pop();
      }
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      final code = data is Map ? data['code'] : null;
      setState(() {
        _message = switch (code) {
          'account_recovery_code_invalid' =>
            'الرمز غير صحيح أو انتهت صلاحيته. تأكد منه أو اطلب رمزًا جديدًا.',
          'account_mail_unavailable' =>
            'استعادة كلمة المرور بالبريد غير متاحة حاليًا.',
          _ => 'تعذر إكمال الطلب. تأكد من البيانات وحاول مرة ثانية.',
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('استعادة كلمة المرور')),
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
                    TextFormField(
                      controller: _email,
                      enabled: !_codeRequested && !_busy,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration:
                          const InputDecoration(labelText: 'البريد الإلكتروني'),
                      validator: (value) =>
                          (value?.trim().contains('@') ?? false)
                              ? null
                              : 'أدخل البريد الإلكتروني.',
                    ),
                    if (_codeRequested) ...[
                      TextFormField(
                        controller: _code,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        textDirection: TextDirection.ltr,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        decoration:
                            const InputDecoration(labelText: 'رمز الاستعادة'),
                        validator: (value) => value?.length == 6
                            ? null
                            : 'أدخل الرمز من ستة أرقام.',
                      ),
                      TextFormField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: true,
                        decoration: const InputDecoration(
                            labelText: 'كلمة المرور الجديدة'),
                        validator: (value) => (value?.length ?? 0) < 12
                            ? 'استخدم 12 حرفًا على الأقل.'
                            : null,
                      ),
                      TextFormField(
                        controller: _confirmation,
                        enabled: !_busy,
                        obscureText: true,
                        decoration: const InputDecoration(
                            labelText: 'تأكيد كلمة المرور'),
                        validator: (value) => value == _password.text
                            ? null
                            : 'الكلمتان غير متطابقتين.',
                      ),
                      TextButton(
                        onPressed: _busy ? null : () => _submit(resend: true),
                        child: const Text('إعادة طلب الرمز'),
                      ),
                    ],
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(_message!),
                      ),
                    if (_busy) const LinearProgressIndicator(),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(
                          _codeRequested ? 'تغيير كلمة المرور' : 'طلب الرمز'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
