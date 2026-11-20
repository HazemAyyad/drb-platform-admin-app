import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import '../core/helpers/app_button.dart';
import '../core/helpers/app_failure_notice.dart';
import '../core/helpers/outline_input_style.dart';
import '../platform/platform_session.dart';
import '../platform/tenant_scope.dart';
import 'store_branding.dart';

class BrandingEditor extends StatefulWidget {
  const BrandingEditor({super.key, required this.session});
  final PlatformSession session;
  @override
  State<BrandingEditor> createState() => _BrandingEditorState();
}

class _BrandingEditorState extends State<BrandingEditor> {
  final form = GlobalKey<FormState>();
  late final TenantLease? lease = PlatformRuntime.lease;
  late StoreBranding? initial = widget.session.branding;
  late final name = TextEditingController(
      text: initial?.name ?? widget.session.selected?.name ?? '');
  late final primary = TextEditingController(
      text: StoreBranding.hex(initial?.primary ?? StoreBranding.legacyPrimary));
  late final secondary = TextEditingController(
      text: StoreBranding.hex(
          initial?.secondary ?? StoreBranding.legacySecondary));
  late final invoice = TextEditingController(text: initial?.invoiceLabel ?? '');
  late bool customized = initial?.customized ?? false;
  bool saving = false, removeLogo = false;
  Uint8List? logo;
  @override
  void dispose() {
    for (final field in [name, primary, secondary, invoice]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> pickLogo() async {
    final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 196608) {
      AppFailureNotice.show(
          title: 'الشعار', message: 'اختر صورة بحجم192KB أو أقل.');
      return;
    }
    setState(() {
      logo = bytes;
      removeLogo = false;
    });
  }

  Future<void> save() async {
    if (!form.currentState!.validate() ||
        saving ||
        !PlatformRuntime.valid(lease)) return;
    setState(() => saving = true);
    final saved = await widget.session.saveBranding({
      'expected_version': initial?.version ?? 1,
      'display_name': name.text.trim(),
      'primary_color': primary.text.trim(),
      'secondary_color': secondary.text.trim(),
      'invoice_label': invoice.text.trim(),
      'customized': customized,
      'remove_logo': removeLogo,
      if (logo != null) 'logo_base64': base64Encode(logo!),
    });
    if (!mounted) return;
    setState(() => saving = false);
    if (saved) Get.back();
  }

  Future<void> refresh() async {
    await widget.session.reloadBranding();
    if (!mounted || !PlatformRuntime.valid(lease)) return;
    final next = widget.session.branding;
    if (next == null) return;
    setState(() {
      initial = next;
      name.text = next.name;
      primary.text = StoreBranding.hex(next.primary);
      secondary.text = StoreBranding.hex(next.secondary);
      invoice.text = next.invoiceLabel ?? '';
      customized = next.customized;
      logo = null;
      removeLogo = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!PlatformRuntime.valid(lease) || !PlatformRuntime.canEditBranding)
      return const SizedBox.shrink();
    String? colorValidator(String? raw, double contrast) {
      final value = StoreBranding.color(raw?.trim());
      if (value == null) return 'اكتب اللون بالشكل #6B65BD';
      if (StoreBranding.contrast(value, Colors.white) < contrast)
        return 'اختر لونًا أوضح على الخلفية البيضاء';
      return null;
    }

    return Scaffold(
        appBar: AppBar(
            title: Text('هوية المحل',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(fontSize: 22, fontWeight: FontWeight.w700)),
            actions: [
              IconButton(
                  tooltip: 'تحديث الهوية',
                  onPressed: saving ? null : refresh,
                  icon: const Icon(Icons.refresh))
            ]),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: Form(
                    key: form,
                    child:
                        ListView(padding: const EdgeInsets.all(24), children: [
                      const Text('تظهر هوية المحل على الشاشات والفواتير.'),
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('استخدام هوية مخصصة'),
                          value: customized,
                          onChanged: saving
                              ? null
                              : (value) => setState(() => customized = value)),
                      TextFormField(
                          controller: name,
                          maxLength: 100,
                          decoration: OutlineInputStyle.merge(context,
                              labelText: 'اسم المحل'),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'أدخل اسم المحل'
                                  : null),
                      const SizedBox(height: 16),
                      TextFormField(
                          controller: primary,
                          textDirection: TextDirection.ltr,
                          decoration: OutlineInputStyle.merge(context,
                              labelText: 'اللون الأساسي'),
                          validator: (v) => colorValidator(v, 3)),
                      const SizedBox(height: 16),
                      TextFormField(
                          controller: secondary,
                          textDirection: TextDirection.ltr,
                          decoration: OutlineInputStyle.merge(context,
                              labelText: 'اللون الثانوي'),
                          validator: (v) => colorValidator(v, 4.5)),
                      const SizedBox(height: 16),
                      TextFormField(
                          controller: invoice,
                          maxLength: 160,
                          decoration: OutlineInputStyle.merge(context,
                              labelText:
                                  'الاسم التجاري على الفواتير (اختياري)')),
                      const SizedBox(height: 16),
                      if (logo != null ||
                          (!removeLogo && initial?.logo != null))
                        SizedBox(
                            height: 100,
                            child: Image.memory(logo ?? initial!.logo!,
                                errorBuilder: (_, __, ___) =>
                                    const Icon(Icons.broken_image))),
                      TextButton.icon(
                          onPressed: saving ? null : pickLogo,
                          icon: const Icon(Icons.image_outlined),
                          label: const Text('اختيار شعار')),
                      TextButton(
                          onPressed: saving
                              ? null
                              : () => setState(() {
                                    logo = null;
                                    removeLogo = true;
                                  }),
                          child: const Text('إزالة الشعار')),
                      const SizedBox(height: 20),
                      AppButton(
                          text: saving ? 'جارٍ الحفظ…' : 'حفظ',
                          onPressed: saving ? null : save),
                    ])))));
  }
}
