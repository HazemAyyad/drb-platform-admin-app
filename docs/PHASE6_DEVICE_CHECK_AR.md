# فحص المرحلة6 على هاتف فعلي

2026-11-20؛ جهاز2201117SI، Android13، شاشة1080×2400. كان ADB بحالة `device` ومصرحًا قبل أي تثبيت. ثبت `com.retailplatform.admin` مستقلًا، وبقي `com.application.doctorbike` الأصلي مثبتًا؛ لم يمسح أو يستبدل. لا Push أو نشر أو استيراد SQL.

## البيئة والبيانات

الخادم PHP/Laravel الفعلي من `C:/laragon/www/retail-platform-backend`، على `127.0.0.1:8757` فقط، مع `APP_ENV=testing` و`PLATFORM_MODE=platform`. الهاتف يصل إليه عبر `adb reverse tcp:8757 tcp:8757`. لا عنوان LAN عام أو خادم إنتاج.

تستخدم التجربة **ثلاثة ملفات SQLite مصطنعة**؛ ليست نسخة كاملة من قاعدة Doctor Bike:

- المركزية `central.sqlite` داخل `.phase5/http-phase6-<uuid>`: الحسابات المركزية والمحلات والعضويات والجلسات.
- ملف `.phase3/fixture-<uuid>-a.sqlite` مستقل للمحل A.
- ملف `.phase3/fixture-<uuid>-b.sqlite` مستقل للمحل B.

مسارات التشغيل الدقيقة محفوظة محليًا في `.phase5/phase6-http-fixture.json` في الباكند، وPID الخادم وسياقه في `.phase6/device-server.json` في تطبيق الإدارة. لا تستخدم التجربة MySQL أو قواعد Laragon الأصلية. الحساب `owner@example.test` وكلمة المرور `disposable-password` هما بيانات fixtures المنشأة من `tool/phase6/create-http-fixtures.php`؛ لا حسابات حقيقية.

## النتيجة المرصودة

1. ظهر سبلاش Doctor Bike وصفحة الدخول الأصليان على الهاتف.
2. لوحظ أن خطأ الدخول كان يعرض شريطًا أصفر؛ أزيل، واستعملت `Helpers.showCustomDialogError` الأصلية. التحقق الفعلي بكلمة مرور خاطئة أظهر نفس نافذة الخطأ الأصلية، مع بقاء البريد وكلمة المرور وموضع الفورم. نجحت إعادة المحاولة دون إعادة كتابة البريد.
3. دخل الحساب نفسه إلى Store a (مالك) وStore b (مدير) من نفس APK.
4. عرض A في الداشبورد `Owner a`، وفي التفاصيل `owner-a@example.test`. بعد «الحساب ← تبديل المحل»، عرض B `Owner b` و`owner-b@example.test` في نفس الشاشات الأصلية؛ لم تبق قيم A في حقول B. كلا المستخدمين المحليين لهما ID=1 في fixtures.
5. بعد إيقاف التطبيق الجديد وإعادة تشغيله تحقق من الحساب المركزي وعاد لاختيار المحل، دون فتح صفحة أو مستخدم محل قديم من الكاش.
6. لم يظهر `E/flutter` أو `Unhandled` أو `FATAL EXCEPTION` أو `RenderFlex` في المقاطع المفحوصة من logcat الخاصة بعملية التطبيق. هذا فحص للمقاطع المرصودة، لا إثبات لكل مسار أو SDK أو حركة الشبكة.

اللقطات الفعلية محلية وغير مضافة إلى Git: `.phase6/device/16-original-error-dialog.png` و`18-final-a.png` و`19-private-a.png` و`20-final-b.png` و`21-private-b.png` و`22-restart.png`. أعيد تحقق تطابق SHA-256 لملف APK المحلي مع `base.apk` المثبت.

بعد التصحيح نجحت22 حالة من اختبارات المنصة، وHTTP إلى Laravel الفعلي، والداشبورد والتنقل الأصليين، دون حالات متجاوزة في هذا التشغيل. التحليل المستهدف بلا errors/warnings مع11 ملاحظة curly braces. فحص hygiene صفر findings. هذا لا يستبدل نتائج المجموعة العامة الموروثة الموضحة في تقرير المرحلة6.

```powershell
adb reverse tcp:8757 tcp:8757
flutter build apk --debug --no-pub --target-platform android-arm64 --dart-define=RETAIL_PLATFORM_URL=http://127.0.0.1:8757/ --dart-define=RETAIL_ALLOW_LOCAL_HTTP=true
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

الحجم216907064 bytes، وSHA-256:

```text
541072DFE3067F662E6C1ECACBDC768489A25143A9DADA550515B42A7F798D84
```

أبقي الخادم المحلي وUSB reverse يعملان للتجربة الحالية، والتطبيق على قائمة المحلات. يلزم بقاء الكمبيوتر والخادم والوصلة متاحة لهذه النسخة المحلية. لا يعني هذا اكتمال ترحيل APIs المخزون والمحاسبة أو التكاملات؛ يبقى سطح الباكند المعتمد حتى المرحلة5 هو `me` و`app/settings` وتحديث الملف الشخصي دون ملفات. إلغاء الطلبات المتأخرة ومنع consumer قديم والتحقق من إبطال توكن A على السيرفر تغطيها اختبارات الجلسات وHTTP، بالإضافة إلى تجربة الهاتف المرئية أعلاه.
