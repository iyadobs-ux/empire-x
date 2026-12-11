# Asset Pipeline — EMPIRE X 2.0 (الفن البصري v3)
مستقل تمامًا عن الأنظمة والقاعدة. المصدر الوحيد: `tools/gen.py` → `manifest.json` + `ASSET_SPEC.md` + `PROMPTS.md`.
1. اقرأ `ASSET_SPEC.md` (المقاسات/الطبقات/الإضاءة) و`PROMPTS.md` (أوامر ChatGPT جاهزة؛ أنشئ على خلفية خضراء #00FF00).
2. ضع الصور الخام في `inbox/` باسم المعرّف أو اسم الملف (مثل `b_hq_t1.png`).
3. `python3 art/v3/tools/import.py` → إزالة الأخضر (chroma key)، قص، تحجيم للمقاس، مرساة أسفل-منتصف، WebP → `processed/` و`deploy/public/v3-preview/assets/` وتحديث الحالة.
4. `python3 art/v3/tools/validate.py` → تقرير الجاهزية.
5. المعاينة: `/v3-preview/` (الواجهة الرئيسية المرجعية) و`/v3-preview/compose.html` (المشهد الطبقي: كل مبنى مستقل/تفاعلي/قابل للترقية؛ يعرض أشكالًا مؤقتة للمفقود).
التكامل لاحقًا: `scene.js` يستقبل الحالة بـ`setState(code,{tier,building})` من بيانات `v2_snapshot` دون تغيير أي RPC. لا يُدمج في `/v2/` قبل موافقة المالك.
`tools/placeholders.py` لاختبار الأنبوب فقط (لا تُرفق مخرجاته كفن).
