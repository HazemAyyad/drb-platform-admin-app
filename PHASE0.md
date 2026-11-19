# retail-platform — المرحلة 0

نسخة محلية مستقلة من `C:\flutter_projects\doctorbike` بتاريخ 2026-11-19.
الأصل: `471c3afbaf2f7bdae3e4f021cf15b90bbb56f9b8`؛ عدد commits الموروثة: 858.
الفرع: `codex/phase-0-foundation`. لا يوجد remote، ولا commit جديد للمرحلة 0.

هذه مرحلة عزل الكود وتجهيز الفحص فقط. هوية التطبيق وعناوين API وFirebase client configuration الموروثة لا تزال تخص Doctor Bike؛ لا تشغّل التطبيق على بيانات حقيقية. تغييرات العزل والهوية والثيم مؤجلة لمراحلها.

لم تُنسخ ملفات `.env` أو dependencies أو build outputs من المصدر. يعاد تثبيت dependencies من lockfiles داخل هذه النسخة فقط. بيانات SQL وuploads وserver credentials المتتبعة مستبعدة من ملفات العمل وتظهر كحذف مقصود حتى يطلب المستخدم commit.

تاريخ Git محفوظ دون إعادة كتابة، وقد يحتوي بيانات أو أسرارًا موروثة. اجتياز فحص ملفات العمل لا يعني خلو التاريخ من الأسرار. لا تنشر المستودع قبل معالجة هذا التعارض واختيار حساب GitHub والدومين.

فحص ملفات العمل: `python ci/repository-hygiene.py`.
التقرير المرجعي والقرارات المعمارية في `C:/laragon/www/retail-platform-backend/architecture/`.
