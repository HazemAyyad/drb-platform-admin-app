import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/online_store_settings_controller.dart';
import '../utils/online_store_permissions.dart';
import '../utils/online_store_admin_ui.dart';

class OnlineStoreSettingsScreen extends GetView<OnlineStoreSettingsController> {
  const OnlineStoreSettingsScreen({super.key});

  static const _languages = {
    'ar': 'العربية',
    'en': 'English',
    'he': 'עברית',
  };

  static const _policies = {
    'cancellation_policy_translations': 'سياسة الإلغاء',
    'return_policy_translations': 'سياسة الإرجاع',
    'warranty_policy_translations': 'سياسة الضمان',
    'terms_translations': 'الشروط والأحكام',
  };

  static const _information = {
    'about': 'عن المتجر',
    'help': 'المساعدة والدعم',
    'contact': 'معلومات التواصل',
    'maintenance': 'رسالة الصيانة للزبائن',
    'service': 'وصف خدمات المحل في الرئيسية',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: OnlineStoreAdminUi.pageBackground,
        appBar: AppBar(title: const Text('إعدادات المتجر')),
        body: Obx(() {
          if (controller.loading.value) {
            return const Center(child: CircularProgressIndicator());
          }
          final enabledLanguages = _enabledLanguages;
          return RefreshIndicator(
              onRefresh: controller.load,
              child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(14),
                  children: [
                    Card(
                      color: OnlineStoreAdminUi.surfaceMuted,
                      child: ListTile(
                        leading: const Icon(Icons.power_settings_new),
                        title: const Text('الحالة التشغيلية الفعلية'),
                        subtitle: Text(
                            _stateLabel(controller.effectiveOperatingState)),
                      ),
                    ),
                    _switch('store_enabled', 'المتجر مفعّل'),
                    _switch('maintenance_mode', 'وضع الصيانة'),
                    _switch('checkout_enabled', 'إتمام الطلبات مفعّل'),
                    _switch('cod_enabled', 'الدفع عند الاستلام'),
                    _switch('guest_browsing_enabled', 'تصفح الزوار'),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(
                            'store-sales-mode-${controller.values['sales_mode']}'),
                        initialValue: const {'retail', 'wholesale', 'both'}
                                .contains(controller.values['sales_mode'])
                            ? controller.values['sales_mode'] as String
                            : 'both',
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'قنوات البيع المتاحة في المتجر'),
                        items: const [
                          DropdownMenuItem(
                              value: 'retail', child: Text('التجزئة فقط')),
                          DropdownMenuItem(
                              value: 'wholesale', child: Text('الجملة فقط')),
                          DropdownMenuItem(
                              value: 'both', child: Text('التجزئة والجملة')),
                        ],
                        onChanged: OnlineStorePermissions.canManageSettings &&
                                !controller.saving.value
                            ? (value) => controller.values['sales_mode'] = value
                            : null,
                      ),
                    ),
                    _number('minimum_order', 'الحد الأدنى للطلب'),
                    _text('support_phone', 'هاتف الدعم'),
                    _text('whatsapp', 'واتساب'),
                    const Divider(height: 28),
                    const Text('لغات المتجر',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    Wrap(
                      spacing: 8,
                      children: _languages.entries
                          .map((entry) => FilterChip(
                                label: Text(entry.value),
                                selected: enabledLanguages.contains(entry.key),
                                onSelected: OnlineStorePermissions
                                        .canManageSettings
                                    ? (selected) {
                                        final next = {...enabledLanguages};
                                        selected
                                            ? next.add(entry.key)
                                            : next.remove(entry.key);
                                        if (next.isEmpty) {
                                          Get.snackbar('اللغات',
                                              'يجب اختيار لغة واحدة على الأقل',
                                              snackPosition:
                                                  SnackPosition.BOTTOM);
                                          return;
                                        }
                                        controller.values['enabled_languages'] =
                                            _languages.keys
                                                .where(next.contains)
                                                .toList(growable: false);
                                      }
                                    : null,
                              ))
                          .toList(growable: false),
                    ),
                    const SizedBox(height: 12),
                    DefaultTabController(
                      key: ValueKey(enabledLanguages.join(':')),
                      length: enabledLanguages.length,
                      child: Container(
                        decoration: BoxDecoration(
                          color: OnlineStoreAdminUi.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: OnlineStoreAdminUi.border),
                        ),
                        child: Column(children: [
                          TabBar(
                            isScrollable: true,
                            tabAlignment: TabAlignment.start,
                            labelColor: OnlineStoreAdminUi.accent,
                            unselectedLabelColor:
                                OnlineStoreAdminUi.textSecondary,
                            tabs: enabledLanguages
                                .map((language) => Tab(
                                      icon:
                                          const Icon(Icons.language, size: 18),
                                      text: _languages[language],
                                    ))
                                .toList(growable: false),
                          ),
                          SizedBox(
                            height: 430,
                            child: TabBarView(
                              children: enabledLanguages
                                  .map(_languageEditor)
                                  .toList(growable: false),
                            ),
                          ),
                        ]),
                      ),
                    ),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.visibility_outlined),
                      title: Text('سلوك نفاد المخزون'),
                      subtitle: Text('ظاهر وغير قابل للشراء'),
                      trailing: Text('visible_non_purchasable'),
                    ),
                    _number('low_stock_threshold', 'حد تنبيه انخفاض المخزون',
                        integer: true),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.lock_outline),
                      title: Text('السعر الأساسي والمخزون للقراءة فقط'),
                      subtitle: Text('تتم إدارتهما فقط من نظام المخزون'),
                    ),
                    if (controller.error.value != null)
                      Text(controller.error.value!,
                          style: const TextStyle(color: Colors.red)),
                    if (OnlineStorePermissions.canManageSettings)
                      OutlinedButton.icon(
                        style: OnlineStoreAdminUi.actionButtonStyle,
                        onPressed:
                            controller.saving.value ? null : controller.save,
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('حفظ الإعدادات'),
                      ),
                  ]));
        }),
      );

  Set<String> get _enabledLanguages {
    final raw = controller.values['enabled_languages'];
    if (raw is! List) return {'ar'};
    final result = raw.map((value) => '$value').toSet();
    return result.isEmpty ? {'ar'} : result;
  }

  Widget _switch(String key, String label) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: controller.values[key] == true,
        onChanged: OnlineStorePermissions.canManageSettings
            ? (value) => controller.values[key] = value
            : null,
      );

  Widget _text(String key, String label) => TextFormField(
        key: ValueKey(key),
        initialValue: '${controller.values[key] ?? ''}',
        enabled: OnlineStorePermissions.canManageSettings,
        decoration: InputDecoration(labelText: label, isDense: true),
        onChanged: (value) => controller.values[key] = value.trim(),
      );

  Widget _number(String key, String label, {bool integer = false}) =>
      TextFormField(
        key: ValueKey(key),
        initialValue: '${controller.values[key] ?? 0}',
        enabled: OnlineStorePermissions.canManageSettings,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label, isDense: true),
        onChanged: (value) => controller.values[key] =
            integer ? (int.tryParse(value) ?? 0) : (num.tryParse(value) ?? 0),
      );

  Widget _translation(String policy, String language, String label) {
    final values = controller.values[policy];
    final current = values is Map ? values[language] : null;
    return TextFormField(
      key: ValueKey('$policy:$language'),
      initialValue: '$current' == 'null' ? '' : '$current',
      enabled: OnlineStorePermissions.canManageSettings,
      maxLines: 3,
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: (value) {
        final translations = Map<String, dynamic>.from(
            controller.values[policy] is Map
                ? controller.values[policy] as Map
                : const {});
        translations[language] = value.trim();
        controller.values[policy] = translations;
      },
    );
  }

  Widget _languageEditor(String language) => SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'محتوى ${_languages[language]}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'أدخل سياسات ومعلومات هذه اللغة، ثم انتقل إلى اللغة التالية.',
              style: TextStyle(
                  fontSize: 11, color: OnlineStoreAdminUi.textSecondary),
            ),
            const SizedBox(height: 12),
            ..._policies.entries.expand((policy) => [
                  _translation(policy.key, language, policy.value),
                  const SizedBox(height: 10),
                ]),
            const Divider(height: 24),
            const Text('معلومات تظهر لزبائن هذا المتجر',
                style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            ..._information.entries.expand((entry) => [
                  _publicInformation(entry.key, language, entry.value),
                  const SizedBox(height: 10),
                ]),
          ],
        ),
      );

  Widget _publicInformation(String page, String language, String label) {
    final raw = controller.values['public_information'];
    final pages = raw is Map ? raw : const {};
    final translations = pages[page] is Map ? pages[page] as Map : const {};
    return TextFormField(
      key: ValueKey('public-information-$page-$language'),
      initialValue:
          translations[language] is String ? translations[language] : '',
      enabled:
          OnlineStorePermissions.canManageSettings && !controller.saving.value,
      maxLength: 20000,
      maxLines: 4,
      textDirection: language == 'en' ? TextDirection.ltr : TextDirection.rtl,
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: (value) {
        final next = Map<String, dynamic>.from(
            controller.values['public_information'] is Map
                ? controller.values['public_information'] as Map
                : const {});
        final text = Map<String, dynamic>.from(
            next[page] is Map ? next[page] as Map : const {});
        text[language] = value.trim();
        next[page] = text;
        controller.values['public_information'] = next;
      },
    );
  }

  String _stateLabel(String state) {
    switch (state) {
      case 'disabled':
        return 'المتجر مغلق';
      case 'maintenance':
        return 'وضع الصيانة';
      case 'browse_only':
        return 'تصفح فقط';
      default:
        return 'مفتوح للطلبات';
    }
  }
}
