# المرحلة6 — تطبيق الإدارة متعدد المحلات

2026-11-20؛ الفرع `codex/phase-6-admin-platform-session`، من baseline `29579d40`. Backend بقي عند `39722c2` دون تغيير مصدر؛ fixtures فقط في مجلداته المجهولة لـGit. لم يعدل أي Repo أصلي، ولا Push أو نشر أو استيراد SQL Doctor Bike.

## السلوك والعزل

**الحفاظ على تجربة Doctor Bike شرط قبول صريح من المستخدم.** يستعمل التطبيق `SplashScreen` و`LoginScreen` و`BottomNavBarScreen` و`AppPages` و`AppThemes` الأصلية مباشرة. لم تتغير ملفات تصميم السبلاش والدخول والداشبورد والتنقل أو الشعارات. يحافظ الجذر على إعدادات المقاسات والخطوط وRTL واللغة والوضع الداكن وحركة التنقل الأصلية، ويعرض السبلاش الأصلي قبل استعادة الهوية. شاشة اختيار المحل الجديدة تستخدم الشعار والألوان وخط Almarai الموجودين. التبديل عنصر إضافي بنفس `BuildSidebarItem` في الملف الشخصي؛ لا شريط محل دائم فوق الواجهة اليومية. عُدلت طبقة الجلسة/controllers لتعمل مع الهوية المركزية دون استبدال تصميم الواجهة.

إقلاع المنصة يستخدم `RETAIL_PLATFORM_URL` دون fallback أو bootstrap قديم. غياب الإعداد يعرض رسالة ولا يرسل طلبات. القائمة من Platform API، وتظهر حالة المحل ودور المستخدم؛ يفتح المحل الوحيد المتاح تلقائيًا. draft/provisioning/maintenance والاشتراك/الصلاحية غير المتاحة لا تفتح workspace. بعد switch يتحقق العميل من bootstrap و`/api/me` و`/api/app/settings` قبل عرض المحل.

كل تبديل أو تجديد يلغي lease وطلبات المحل ويحجب شاشته، ويمسح المستخدم والصلاحيات والإعدادات وGetX instances/fenix factories ومكدس التنقل وكاش الصور. Navigator له مفتاح جديد لكل جيل. كل DioConsumer يلتقط lease عند إنشائه، ويتحقق قبل الإرسال وتسليم الرد؛ يلغي رد A المتأخر ويمنع consumer قديمًا من العمل علىB. يستبدل token/header اليدويين بسياق المحل، ويرفض origin أجنبي وخلط APIs. لا يعاد POST فاشل تلقائيًا.

تعاد تهيئة AppSettings/AttendanceSettings/StockServices/GeneralDataServes لكل جيل. التخزين تحت البيئة/الحساب المركزي/Store UUID، لا local ID المشترك. لا profile أو token محل محفوظًا كجلسة offline. التذكر يحفظ توكن المنصة فقط في FlutterSecureStorage، بلا plaintext backup أو كلمات مرور؛ Web يستخدم الذاكرة فقط. الاستعادة تتحقق مركزيًا وتطلب اختيار المحل، ولا تفتح cached tenant عند انقطاع الشبكة.

التجديد يعيد switch لنفس المحل ويعيد تحميل الصلاحيات والإعدادات، ولا يمدد جلسة مركزية منتهية. خطأ المحل لا يحذف جلسة مركزية صالحة. logout يمسح بيانات الجهاز حتى مع فشل الشبكة ويعرض تعذر تأكيد الإلغاء عن بعد. فشل تنظيف محلي يمنع فتحB حتى ينجح. طلب سبق تنفيذه على السيرفر قد يكتمل في محله القديم؛ رده لا يغير المحل الجديد.

## الدعم وحدود الوظائف

Super Admin يبدأ بسبب وStore UUID. banner دائم فوق Navigator أثناء الدعم فقط مع سياق المحل ووضع القراءة/الكتابة. القراءة تمنع حفظ profile في controller وinterceptor. التفعيل يتطلب امتياز الحساب وسببًا وتأكيدًا ونجاح API، ولا يمدد lease. الانتهاء يغلق المحل دون تجديد تلقائي؛ إنهاء الدعم ينهيه عن بعد ثم محليًا.

الصلاحيات من المستخدم المحلي لا الدور المركزي وحده. الباكند يفتح ثلاثة مسارات فقط: `POST me` و`GET app/settings` و`POST update/profile` دون ملفات. تعاد الشاشات الأصلية ضمن نفس التنقل مع حماية الجلسة؛ طلبات بقية الوظائف تعيد503 محليًا حتى اعتماد API الخاص بها، ولا تجلب بيانات وهمية أو أصلية. هذا قيد وظيفي قائم في الباكند حتى المرحلة5، وليس اكتمال تشغيل المخزون والمحاسبة وكل الأقسام. البصمة وانتحال الموظف القديم ليسا مدخلًا بديلًا.

لم تفتح media أو exports أو رفع ملفات Legacy. Network guard يرفض الشبكة غير المدققة، والكاش يخلى عند التبديل. Firebase/FCM وSupabase والحضور وتتبع الإصدار وShortcuts/Home widgets وPusher متوقفة في وضع المنصة حتى المرحلة9. بعض Android SDKs الموروثة باقية كاعتماد compile؛ تعطيل وظائفها ليس حذفًا لكل SDK. يلزم فحص شبكة على جهاز قبل اعتماد التكاملات. تخصيص Branding لكل محل من المرحلة7؛ تصميم وشعارات هذه المرحلة هي Doctor Bike الأصلية حسب توجيه المستخدم.

## Android والإعداد

applicationId الجديد `com.retailplatform.admin`، والاسم المؤقت retail-platform في اللغات الثلاث، مع إبقاء أيقونة Doctor Bike وموارد شاشة الإقلاع الأصلية. Namespace/classes داخليًا باقية لتوافق Kotlin؛ app data وprovider authorities مستقلة عن Doctor Bike. Firebase Gradle processing وFCM auto-init متوقفان، ولا Tuya keys موروثة عند الإقلاع. لا Release بمفاتيح الأصل أو debug signing. معرفات iOS/desktop غير معتمدة للتثبيت.

اللغة Dart3.3، وcrypto3.0.6 المثبت في lockfile صار اعتمادًا مباشرًا؛ لم ترق حزم pub. استلزم Flutter3.47.7 المثبت Gradle8.14 وAGP8.11.1 وKotlin2.2.20 وفق حدود مصدره المحلي. لا bypass أو تعديل Flutter SDK/المشاريع الأصلية. تبقى تحذيرات إصدارات مستقبلية ومكتبات Android موروثة.

```powershell
flutter build apk --debug --no-pub --target-platform android-arm64 --dart-define=RETAIL_PLATFORM_URL=http://10.0.2.2:8757/ --dart-define=RETAIL_ALLOW_LOCAL_HTTP=true
```

الناتج `build/app/outputs/flutter-apk/app-debug.apk`، Debug لخادم fixtures محلي وليس عنوان نشر. بُني لاحقًا للهاتف الفعلي بعنوان `http://127.0.0.1:8757/` مع `adb reverse tcp:8757 tcp:8757` وثبت مستقلًا إلى جانب Doctor Bike. version1.0.0+67 الموروثة كما هي. Release يمنع cleartext؛ Debug يسمح بالتطوير المحلي مع LOCAL_HTTP صراحة. التفاصيل في [تقرير الهاتف](PHASE6_DEVICE_CHECK_AR.md).

## التحقق

| الفحص النهائي | النتيجة |
|---|---|
| المجموعة النهائية: المنصة والـHTTP الفعلي والداشبورد والتنقل | 22 ناجحة، دون تجاوز في التشغيل النهائي |
| HTTP الفعلي منفصلًا | ناجح، بما فيه UserData parser |
| تحليل ملفات المنصة | بلا errors/warnings؛ توجد ملاحظات curly braces |
| Android Debug | بناء ناجح، ومعرف واسم مستقلان مثبتان بـaapt |
| Hygiene | صفر findings في شجرة العمل |

حجم APK النهائي المثبت على الهاتف216907064 bytes؛ SHA-256 (مطابق لـbase.apk المثبت):

```text
541072DFE3067F662E6C1ECACBDC768489A25143A9DADA550515B42A7F798D84
```

- 11 حالة جلسة: إعداد آمن وتوكن مركزي فقط، المحل الوحيد وprovisioning، IDs متطابقة بصلاحيات وإعدادات مختلفة، consumer/رد قديم، تزوير URL/token/header، فشل switch/offline، دعم ومدته وتأكيده، logout offline، وفشل cache cleanup.
- خمس حالات واجهة: التبديل وإزالة controller/navigation/اسمA، وbanner ثابت في صفحة دعم فرعية، وإقلاع الداشبورد الأصلي والتبديل والخروج، والسبلاش والدخول الأصليان، وخطأ الدخول بنفس نافذة Doctor Bike مع بقاء الحقول وإمكانية إعادة المحاولة. لا شريط أخطاء أصفر ولا تحريك لشاشة الدخول. اختبارات أقسام الداشبورد والتنقل الأصلية ناجحة أيضًا. لقطات widgets في `.phase6/previews` تختلف عن صور الهاتف الفعلية في `.phase6/device`.
- HTTP حي: PlatformSession/Dio إلى Laravel الفعلي على127.0.0.1:8757، بـSQLite مركزية وقاعدتي محل من fixtures المرحلة3. Owner a ثمOwner b بنفس ID=1، دور مختلف، إبطال توكنA على السيرفر، توافق UserData parser، ودعم وإنهاؤه. لا mock لردود السيرفر هنا ولا MySQL/Laragon/إنتاج. adapter tests منفصلة للتحكم في رد متأخر.
- فحص Flutter الكامل السابق أثناء المرحلة:328 ناجحة و11 إخفاقًا موروثًا وحالة live متجاوزة افتراضيًا. مقارنة أسماء baseline لم تجد فشلًا جديدًا حينها. الإخفاقات في listing editor/golden وpurchase approval/partner selector؛ لم تغير goldens أو الأعمال لإخفائها. بعد تصحيح حفظ التصميم أعيدت المجموعة المستهدفة والداشبورد والتنقل؛ لا ادعاء بأن المجموعة العامة كلها خضراء.
- التحليل العام بلا compiler errors، مع warnings/infos موروثة أو ظاهرة بقواعد Dart الحديثة. تحليل مستهدف لملفات المنصة، وPHP helper lint ناجح. hygiene لا يشمل تاريخ Git؛ diff check يقبل CRLF الموروث على Windows.
- APK Debug بُني وفحص package/label/SDKs بـaapt، ثم ثبت وفحص على Android13؛ الدخول والخطأ وإعادة المحاولة والتبديل A/B والتفاصيل الشخصية وإعادة التشغيل. لا نشر أو اعتماد Pilot أو اكتمال لجميع APIs التشغيلية.

```powershell
flutter test --no-pub test/platform --reporter expanded --concurrency=1
flutter analyze --no-pub --no-fatal-infos lib/platform lib/main.dart test/platform
./ci/run-platform-http-check.ps1 -BackendRoot C:/laragon/www/retail-platform-backend -PhpBinary C:/laragon/bin/php/php-8.3.33-Win32-vs16-x64/php.exe
```

الاختبار الحي متجاوز افتراضيًا ويشغله script صراحة. مولد fixtures يرفض `.env`/config cache ويلغي إعداد MySQL fixture السابق؛ ينشئ SQLite مصطنعة فقط. السيرفر localhost وPID يتحقق منه قبل إيقافه في finally. يحتاج vendor dev dependencies في الباكند، ولا ينسخ بيانات حقيقية. فحص HTTP السابق أوقف سيرفره؛ شغّل فحص الهاتف سيرفرًا محليًا مستقلًا تُحفظ معلوماته في `.phase6/device-server.json`، وأبقي للتجربة عبر USB. Laragon3306 كما هو.

أضيف job مستقل لفحوص المنصة. بقيت فحوص Legacy صريحة بإخفاقاتها ولم تضعف، ولا CI خارجي دون Push. تظل الأسرار/البيانات التاريخية وفروق مخطط الباكند السابقة ضمن بوابات الإطلاق. التالي المرحلة7 للـBranding؛ الوظائف المغلقة والتكاملات واختبار الجهاز وPilot ليست ادعاءات مكتملة.
