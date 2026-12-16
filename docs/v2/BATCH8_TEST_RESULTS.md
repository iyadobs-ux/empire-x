# نتائج الاختبارات — الدفعة 8 (محلي؛ PG16 + Playwright/JSDOM)
## ناجح
| الحزمة | النتيجة |
|---|---|
| DB v2: foundation 794 · exchange 32 · batch7 36 · store 36 · notif-support 34 · gold-sinks 10 · city-build 66 · interlink 8 · social-notify 40 · rollback-v2 15 · **batch8 (0135) 10** | كلها ناجحة (1,081) |
| DB v1/prod: admin-roles 98 · prod-notify 34 · prod-admin 96 · rollback 21 | ناجحة (بعد إصلاح اختبارين، أدناه) |
| Node/JSDOM: admin 214 · admin-ui 55 · admin-domain 17 · admin-live 40 · audit-security 54 · audit-ux 25 · auth 38 · browser 5 · callback 16 · country 10 · db 71 · dec-init 30 · decisions-base 6 · devices 42 · diag 7 · domain 21 · e2e 21 · economy 78 · envbind 36 · errors 22 · fab 9 · i18n 7 · identity 6 · logout 48 · prod-upgrade 25 · resilience 33 · reward-state-guard 15 · security 134 · servers 43 · session 20 · signup-notify 75 · social-e2e 54 · social 133 · stale-last 4 · stress 20 · sw 6 · trade-inputs 67 · trade 29 · ux-analytics 27 · ux-retention 18 · ux 23 | ناجحة |
| Playwright v2-ui: run 63 · run3 24 · run4 19 · run6 (رحلة اللاعب) 10 · run7 (دفعة 7) 23 · admin_run 22 · perf | ناجحة |
## فشل اكتُشف وعولج (السبب / الخطورة / إعادة الإنتاج / الإصلاح / إعادة الاختبار)
1. **security.test «search_path ثابت»**: `v2_notif_cat_of` (0133) بلا `set search_path` — متوسطة؛ تشغيل الاختبار — أُضيف الإعداد في 0133 — 134/134.
2. **security.test «دالة وحيدة لـanon»**: 17 دالة v2 (مساعدة/محفّزات) قابلة للتنفيذ من PUBLIC — منخفضة-متوسطة (لا جداول مكشوفة) — **0135** جديد + رجوعه + اختبار (10/10)، authenticated ثابت (288 دالة قبل/بعد). **غير مطبق على Staging.**
3. **security.test «24 ملف هجرة»**: عدّ قديم لا يعرف ترحيلات v2 — اختبار قديم؛ عُدِّل ليتحقق: 24 ترحيلًا v1 بالترتيب + v2 تصاعديًا (لم يُضعَف الفحص).
4. **admin-ui «16 قسمًا»**: الإدارة صارت 24 قسمًا (v2) — عُدِّل ليتحقق أن الأقسام الـ16 كلها موجودة + أقسام v2.
5. **prod-admin «بداية اليوم»**: الاختبار يعتمد على تاريخ الجهاز (`now()-2 days`)؛ ثُبِّت بتاريخ ثابت — 96/96.
6. **rollback**: الاختبار يحمّل كل الترحيلات ثم يتراجع 0010–0013 فتبقى دوال 0014+؛ قُيِّد نطاقه بـ0001–0015 كما صُمِّم — 21/21.
## فشل **لم يُحل** (لا إخفاء)
| الاختبار | العَرَض | الخطورة | الحالة |
|---|---|---|---|
| v2-ui/run2.py | انتظار `#alr` (تنبيهات ذكية) انتهت مهلته 8ث | منخفضة (ميزة فرعية/اختبار) | لم يُشخَّص السبب الجذري: إما قائمة `v2_alerts` فارغة بعد الدفعة 7 أو تغيّر الواجهة. **لم أعدّل الاختبار.** يلزم تحقيق |
| v2-ui/audit_all.py | `OPEN_FAIL` مهلة 30ث على النقر `#nav [data-t=more]` لكل الشاشات | غير معروفة | لم يُشخَّص (احتمال عنصر يعترض النقر أو قفل بداية). يلزم تحقيق |
| econ-sim / slow-net (.test.mjs) | انهيار `page.evaluate` (تنقّل) / انقضاء المهلة | منخفضة | اختبارات متصفح v1 طويلة وهشّة؛ لم تكتمل |
| Google الحقيقي | محجوب: `accounts.google.com` 403 من الشبكة | — | **لم يُختبر** |
**ملاحظة:** نجاح كل ما سبق محلي؛ لا يثبت عمل النسخة الحية.
