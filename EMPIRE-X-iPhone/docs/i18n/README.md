# English dictionary review (for Gemini)
- File: `GEMINI_TRANSLATION_REVIEW.csv` (3,354 Arabic UI segments).
- `draft_en` is a machine draft already merged into `src/i18n/en.js`. Review/correct it; do NOT change the key or the number of `#` placeholders.
- Rules: keep `#` count and order; British spelling (Defence, organisation); concise game-UI wording; standard English spelling for places/people; fragments (ending with "(" or "،") are joined at runtime — translate as fragments.
- Return a CSV with the same columns (only rows you changed) — it will be merged with `tools/i18n_merge.py`.

## المتبقي بلا ترجمة (ملف ثانٍ)
- `missing_strings.json` — **390** مقطعًا ما زالت بلا أي ترجمة بعد دمج المسودة: شاشات الدخول/السيرفر/الدولة (`deploy/cloud.template.js`: 271) والمحادثة (`deploy/social.js`: 119). مولّد بـ`python3 tools/i18n_export.py`.
- الحقول: `key`، `ar` (الأرقام = `#`)، `ar_raw`، `file`، `line`، `screen`، `function`، `context`، `placeholders`، `variables`، `html_tags`، `occurrences`. المطلوب: حقل `en` لكل عنصر بنفس القواعد أعلاه.
- **الأعداد:** 3,354 = مقاطع `game.html` (مطابقة لعدد CSV المراجعة)؛ التقدير السابق 3,700 كان عدًّا خامًا قبل استبعاد طبقة الواجهة المترجمة؛ مع شاشات الدخول والمحادثة كان المجموع 3,744، والمتبقي الآن 390.
