# retail-platform — تطبيق الإدارة

المرحلة7 في النسخة المستقلة `C:\flutter_projects\retail-platform-admin-app`، استنادًا إلى Backend حتى المرحلة7. لم يعدل التطبيق الأصلي، ولا Push أو نشر أو استيراد بيانات.

قرار20 نوفمبر2026 يخص متجر العملاء فقط: تطبيق متجر مستقل لكل محل من المصدر المشترك. **تطبيق الإدارة هذا يظل واحدًا** باختيار وتبديل المحلات والصلاحيات ودخول الدعم والثيم الحالي؛ لا flavors أو نسخ إدارة لكل عميل ضمن التغيير. المرجع: `C:/laragon/www/retail-platform-backend/architecture/decisions/0006-per-store-customer-apps.md`. المرحلة8 تخص بناء وتدفق تطبيقات المتجر، ولا تغير نموذج توزيع الإدارة.

نفس تصميم Doctor Bike الأصلي: السبلاش وشعاراته، صفحة الدخول، الداشبورد، التنقل والشاشات التشغيلية نفسها. أضيف اختيار المحل بنفس الثيم والخط والشعار، وخيار «تبديل المحل» داخل قائمة الملف الشخصي دون شريط إضافي في الاستخدام العادي. تُظهر جلسة الدعم وحدها banner دائمًا.

دخول مركزي والتبديل مع تنظيف الحالة والشبكة والكاش وتجديد الجلسة والخروج. الباكند حتى المرحلة5 يعتمد المستخدم والإعدادات وتحديث الملف الشخصي فقط؛ بقية الشاشات الأصلية متاحة في التنقل، لكن طلبات وظائفها غير المدققة تعيد «غير متاحة» ولا تتصل بخادم Doctor Bike. الحفاظ على الواجهة لا يعني أن ترحيل جميع APIs اكتمل.

عنوان البيئة إلزامي ولا fallback إلى Doctor Bike. لا Firebase/Supabase/FCM/حضور/Widgets/WebSocket موروث عند الإقلاع. التكاملات من المرحلة9. هوية المحل اختيارية من إعدادات المالك؛ Doctor Bike غير المخصص يبقى كما هو والسبلاش الأصلي ثابت. [تقرير المرحلة7 وفحص هويتين على الجوال](docs/PHASE7_REPORT_AR.md).

```powershell
flutter pub get --enforce-lockfile
flutter run --dart-define=RETAIL_PLATFORM_URL=https://platform.example/
```

العنوان مثال وليس خادمًا منشورًا. يدعم subdirectory، ويرفض credentials/query/fragment وHTTP العام. للتطوير المحلي فقط:

```powershell
flutter run --dart-define=RETAIL_PLATFORM_URL=http://10.0.2.2:8757/ --dart-define=RETAIL_ALLOW_LOCAL_HTTP=true
```

Android Debug يسمح HTTP المحلي بالتعريف الصريح؛ Release يمنع cleartext. APK يستخدم `com.retailplatform.admin`، ولا يستبدل Doctor Bike. معرفات iOS/desktop الموروثة ليست معتمدة للتثبيت في هذه المرحلة؛ توقيع Release يحتاج مفاتيح مستقلة.

للهاتف الفعلي عبر USB: استخدم `adb reverse tcp:8757 tcp:8757` وابنِ بعنوان `http://127.0.0.1:8757/` بدل عنوان المحاكي. نجحت تجربة الدخول والتبديل بين محلين على Android13، وثبتت النسخة إلى جانب Doctor Bike الأصلي. رسائل الخطأ تستخدم نافذة Doctor Bike الأصلية؛ فشل الدخول لا يزحزح الفورم أو يمسح حقوله. [تفاصيل فحص الهاتف](docs/PHASE6_DEVICE_CHECK_AR.md).

[تقرير المرحلة6 والاختبارات](docs/PHASE6_REPORT_AR.md). مرجع الباكند: `C:/laragon/www/retail-platform-backend/architecture/PHASE5_REPORT_AR.md`.
