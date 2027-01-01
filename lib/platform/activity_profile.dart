import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'platform_session.dart';

class ActivityProfile extends StatefulWidget {
  const ActivityProfile({super.key, required this.session, required this.role});
  final PlatformSession session;
  final String role;
  @override
  State<ActivityProfile> createState() => _ActivityProfileState();
}

class _ActivityProfileState extends State<ActivityProfile> {
  Map<String, dynamic>? _user;
  String? _photo, _error;
  bool _loading = true, _saving = false, _dirty = false;
  bool _imageError = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await widget.session.activityProfile();
      if (mounted)
        setState(() {
          _user = user;
          _photo = user['photo_base64'] as String?;
        });
    } catch (_) {
      if (mounted)
        setState(() => _error = 'تعذّر تحميل الملف الشخصي. أعد المحاولة.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pick() async {
    try {
      final result = await FilePicker.platform
          .pickFiles(type: FileType.image, withData: true);
      if (result == null) return;
      final bytes = result.files.single.bytes;
      if (bytes == null || bytes.length > 10 * 1024 * 1024)
        throw const FormatException();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) throw const FormatException();
      final resized =
          img.copyResizeCropSquare(img.bakeOrientation(decoded), size: 384);
      final photo = base64Encode(img.encodeJpg(resized, quality: 82));
      if (mounted)
        setState(() {
          _photo = photo;
          _dirty = true;
          _error = null;
        });
    } catch (_) {
      if (mounted)
        setState(() => _error =
            'تعذّر قراءة الصورة. اختر صورة أخرى بحجم أقل من 10 ميجابايت.');
      _imageError = true;
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _imageError = false;
      _error = null;
    });
    try {
      await widget.session.activityProfile(save: true, photo: _photo);
      if (mounted) {
        setState(() => _dirty = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم حفظ الصورة بنجاح'),
            backgroundColor: Color(0xff126644)));
      }
    } catch (_) {
      if (mounted)
        setState(() =>
            _error = 'تعذّر حفظ الصورة. التعديل محفوظ هنا، أعد المحاولة.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final restaurant =
        widget.session.selected?.data['workspace'] == 'restaurant';
    final color =
        restaurant ? const Color(0xff542c20) : const Color(0xff105139);
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor:
                restaurant ? const Color(0xfffcf8f4) : const Color(0xfff2faf6),
            appBar: AppBar(
                title: const Text('الملف الشخصي'),
                backgroundColor: color,
                foregroundColor: Colors.white),
            body: _loading
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 620),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_error != null)
                                    Card(
                                        child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Column(children: [
                                              Text(_error!),
                                              TextButton(
                                                  onPressed: _saving
                                                      ? null
                                                      : (_user == null
                                                          ? _load
                                                          : _imageError
                                                              ? _pick
                                                              : _save),
                                                  child: const Text(
                                                      'إعادة المحاولة'))
                                            ]))),
                                  if (_user != null) ...[
                                    Card(
                                        child: Padding(
                                            padding: const EdgeInsets.all(24),
                                            child: Column(children: [
                                              CircleAvatar(
                                                  radius: 48,
                                                  backgroundColor: color
                                                      .withValues(alpha: .12),
                                                  backgroundImage:
                                                      _photo == null
                                                          ? null
                                                          : MemoryImage(
                                                              base64Decode(
                                                                  _photo!)),
                                                  child: _photo == null
                                                      ? Icon(
                                                          Icons.person_outline,
                                                          size: 48,
                                                          color: color)
                                                      : null),
                                              const SizedBox(height: 12),
                                              Text('${_user!['name']}',
                                                  style: const TextStyle(
                                                      fontSize: 23,
                                                      fontWeight:
                                                          FontWeight.bold)),
                                              Text(
                                                  '${widget.role} · ${widget.session.selected!.name}'),
                                              TextButton.icon(
                                                  onPressed:
                                                      _saving ? null : _pick,
                                                  icon: const Icon(Icons
                                                      .add_a_photo_outlined),
                                                  label: const Text(
                                                      'تغيير الصورة')),
                                              if (_photo != null)
                                                TextButton(
                                                    onPressed: _saving
                                                        ? null
                                                        : () => setState(() {
                                                              _photo = null;
                                                              _dirty = true;
                                                            }),
                                                    child: const Text(
                                                        'إزالة الصورة')),
                                            ]))),
                                    const SizedBox(height: 16),
                                    Card(
                                        child: Column(children: [
                                      ListTile(
                                          leading:
                                              const Icon(Icons.mail_outline),
                                          title:
                                              const Text('البريد الإلكتروني'),
                                          subtitle: Text('${_user!['email']}')),
                                      ListTile(
                                          leading:
                                              const Icon(Icons.phone_outlined),
                                          title: const Text('رقم الجوال'),
                                          subtitle: Text(
                                              '${_user!['phone'] ?? 'غير مسجّل'}')),
                                      ListTile(
                                          leading: const Icon(
                                              Icons.verified_user_outlined),
                                          title: Text(widget.role),
                                          subtitle: Text(widget.role == 'كاشير'
                                              ? 'البيع والفواتير والوردية حسب صلاحياتك بالمحل.'
                                              : 'إدارة عمليات المحل والتقارير حسب دورك.')),
                                    ])),
                                    const SizedBox(height: 20),
                                    FilledButton(
                                        onPressed:
                                            _dirty && !_saving ? _save : null,
                                        style: FilledButton.styleFrom(
                                            backgroundColor: color,
                                            minimumSize:
                                                const Size.fromHeight(48)),
                                        child: Text(_saving
                                            ? 'جارٍ الحفظ…'
                                            : 'حفظ التغييرات')),
                                  ],
                                ]))))));
  }
}
