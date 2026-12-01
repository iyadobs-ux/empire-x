# EMPIRE X — المهام القادمة ونقطة الاستئناف

## نقطة الاستئناف (Claude)
1. اجلب `ux/phase-2-2` (آخر معروف `c5a6cde`) · نفّذ `cd EMPIRE-X-iPhone/tests && npm install`.
2. افحص نتائج آخر تشغيل شامل في KNOWN_ISSUES ثم أعد تشغيل أي اختبار فشل فقط.
3. ادمج ما يعيده Gemini من مراجعة الترجمة: `python3 tools/i18n_merge.py <json> "label"` ثم `python3 tools/sync_ux.py` و`python3 deploy/build.py` ثم `node tests/i18n-full.test.mjs` (و`DEEP=1` لفحص التفاعلات).
4. تحقق من وصول أحداث التحليلات على Staging بعد لعب فعلي (جدول `player_ux_events`) وأن بطاقة «تجربة اللاعب» تعرضها.

## بانتظار المالك
- اختبار الأجهزة الحقيقية (MOBILE_TESTS.md) وتأكيد إصلاح Android.
- موافقة تطبيق **0022** على Staging (ثم Production لاحقًا) — تحصين P3.
- ربط staging.empirexgame.com (D9).
- قرار دمج `ux/phase-2-2` و0020/0021/0022 على Production (بعد الاختبارات؛ نسخة احتياطية قبل أي ترحيلة).
- إرسال `docs/i18n/GEMINI_TRANSLATION_REVIEW.csv` إلى Gemini.

## لاحقًا
تحسينات الأداء بعد قياس (فهارس FK الـ26، تغليف `auth.uid()` بـ select في 21 سياسة RLS، دمج سياسات servers) — لا تُنفَّذ بلا قياس · تحميل كسول للقاموس · اقتصاد على الخادم (AUD-01) · اختبار ضغط Realtime>200 (يتطلب خدمة مدفوعة).

## ملفات من جلسة موازية (على `ux/phase-2-2`)
`docs/handoff/MANUS_TEST_CHECKLIST.md` (قائمة اختبارات Manus) · `docs/i18n/missing_strings.json` (390 نصًا ما زالت بلا ترجمة) · `docs/audit/AI_RANKING_STUDY.md` · `tools/i18n_export.py`. ملف مراجعة المسودة الكامل: `docs/i18n/GEMINI_TRANSLATION_REVIEW.csv`.
