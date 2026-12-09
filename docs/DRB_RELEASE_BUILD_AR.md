# بناء DRB بوضع Release على F

أداة `tool/admin_build.py` تدعم `--build-release` و`--build-preview` كخيارين متنافيين. تنسخ مصدر المشروع الحالي الظاهر لـGit إلى مجلد مستقل على F وتستبعد كلمات المرور ومفاتيح الخادم وملفات توقيع النشر. لا تغيّر ملفات Android في المشروع الأصلي.

Release هنا وضع تجميع محسّن، ويستخدم شهادة Android debug الموجودة على الجهاز لتوافق نسخ الفحص الحالية. لا يدّعي توقيع Play أو النشر، ولا ينسخ key.properties. تفشل الأداة إذا تغيّر سطر إعداد توقيع Gradle المتوقع. بعد البناء تفحص هوية DRB وFirebase وتوقيع APK وتسجل بصمة الشهادة في manifest؛ قارنها بشهادة النسخة المثبتة قبل توزيع تحديث على أجهزة أخرى.

من Git Bash:

```bash
cd /c/flutter_projects/retail-platform-admin-app
export JAVA_HOME="/c/Program Files/Eclipse Adoptium/jdk-17.0.20.101-hotspot"
export TEMP="F:/retail-platform-build-cache/test-temp"
export TMP="$TEMP"

"/c/laragon/bin/python/python-3.13/python.exe" -B tool/admin_build.py \
  --build-release \
  --android-skip-build-dependency-validation -v \
  --output-root "F:/retail-platform-build-cache" \
  --firebase-config "F:/retail-platform-build-cache/admin-preview/ee5ca587-127f-48a8-b2f6-c1be55dc839a/source/android/app/google-services.json" \
  --firebase-project doctor-bike-platform \
  --build-name 1.0.0 --build-number 85
```

الناتج: `F:/retail-platform-build-cache/admin-release/<uuid>/admin_DRB_1.0.0+85.apk`. تطبع الأداة المسار النهائي. مسار Firebase أعلاه ملف عميل محلي موجود وقت إعداد الأمر، وليس مفتاح Firebase Admin SDK. رقم85 هو الرقم المطلوب في الأمر، ولا يُزاد إصدار المصدر تلقائيًا.

التحقق من إضافة الخيار:3 اختبارات ناجحة لأوامر Debug/Release وإعداد التوقيع المعزول ورفض مفاتيح الخادم، وفحص CLI. لم يُشغّل بناء Release فعلي ضمن إضافة هذا الخيار.
