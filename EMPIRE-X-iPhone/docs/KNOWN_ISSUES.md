# EMPIRE X — الأخطاء والمخاطر (مفتوحة / مغلقة)

## مراجعة الأمان (Production، قراءة فقط، 2026-12-01) — Supabase Advisors
| الملاحظة | العدد | التصنيف | الدليل |
|---|---|---|---|
| SECURITY DEFINER قابلة للتنفيذ من المسجلين | 150 | **مقصودة وآمنة** | فُحص مصدر كل دالة: 148 تتحقق من الهوية/الصلاحية (`need_auth`/`admin_guard`/`_admin_require`/`auth.uid`/`is_admin`)، والباقيتان: `game_status` (أعلام عامة للصيانة) و`taken_countries` (الدول المحجوزة) — بيانات لعبة عامة. 86 دالة admin_*: 82 بحارس مباشر + 4 بحارس خاص (accept_invite/has/session/set_stock_perf) |
| دالة واحدة متاحة للزائر | 1 (`game_status`) | مقصودة (شاشة الصيانة قبل الدخول) | تعيد مفاتيح محددة فقط |
| RLS بلا سياسات | 45 جدولًا | **مقصودة** (رفض افتراضي؛ الوصول عبر دوال محروسة) | لا صلاحية جدول لـ anon/authenticated على الجداول المفحوصة |
| pg_net في public | 1 | تحسين لاحق (لا يُنقل الآن: تعتمد عليه الإشعارات وحزم Production) | — |
| حماية كلمات المرور المسربة | — | تحسين مؤجل (خطة Pro) | — |
| `admin_reward_state` يقرأ الحملة قبل الصلاحية | 1 | **ثغرة منخفضة مؤكدة (P3)**: غير المخوَّل يفرّق بين معرّف موجود/غير موجود؛ لا تغيير بيانات؛ يحتاج UUID صحيحًا | أثبته اختبار `reward-state-guard` قبل الإصلاح · الإصلاح 0022 جاهز (غير مطبق) |
**ثغرات مؤكدة بتأثير على الأرصدة/المكافآت/الحظر/الإدارة: لا شيء وُجد.** (لم تُفحص بالاختبار الحي ضد Production.)

## مراجعة الأداء (Production، حجم بيانات صغير جدًا: أكبر جدول 308 صفًا)
26 مفتاحًا أجنبيًا بلا فهرس · 21 سياسة RLS بـ `auth.uid()` غير مغلّف · 5 سياسات متداخلة (servers) · `code_attempts` بلا مفتاح أساسي · 5 فهارس غير مستخدمة (0 مسح — الجداول صغيرة). **التأثير الفعلي الآن لا يُذكر؛ لا تغيير قبل القياس عند نمو اللاعبين.** Realtime: 6 جداول منشورة؛ الحد 200 اتصال (خطة مجانية). المؤقتات: مهمة cron واحدة كل دقيقة (إشعارات).

## مفتوحة
AUD-01 اقتصاد في المتصفح (قرار المالك) · OPEN-004 Realtime 200 · اختبار الأجهزة الحقيقية · حجم game.html ~810KB (القاموس) · `devices/audit-ux` تعتمد على Chrome محلي ومسار Playwright (`PW_ROOT`).

## أُغلقت في هذه الجلسة
- `tests/node_modules` كان رابطًا رمزيًا مطلقًا مُلتزَمًا (`/home/claude/proj/...`) → أُزيل، `ws` أُضيفت للاعتماديات، مسار Playwright قابل للضبط.
- `admin_ux_metrics` كانت STABLE (يخالف اتفاقية الإدارة، كشفه `admin.test`) → VOLATILE (مطبّق على Staging).
- `callback.test` كان يفحص نص السكربت (ظهرت «Unable» من القاموس) → يستثني script/style.
- تعارض ترقيم: القياس صار 0021 (الوثائق القديمة تقول 0020 = قياس؛ الفعلي 0020 = السعة).

## آخر تشغيل للاختبارات (2026-12-01، مرشَّح `ux/phase-2-2` ≈ c5a6cde؛ نتائج فعلية)
نجح كله (0 فشل): admin 214 · admin-ui 55 · admin-live 40 · admin-domain 17 · advisor 44 · audit-security 54 · auth 38 · callback 16 · country 10 · db 71 · dec-init 30 · decisions 11 · devices 42 · diag 7 · domain 21 · e2e 21 · economy 78 · envbind 36 · errors 22 · fab 9 · i18n 10 · i18n-full 5 (35 شاشة) · logout 48 · onboard 58 · progress 17 · prod-upgrade 25 · resilience 33 · reward-state-guard 15 · security 110 · servers 43 · session 20 · shell 55 · signup-notify 75 · slow-net 43 · social 133 · social-e2e 54 · stale-last 4 · stress 20 · sw 6 · trade 29 · trade-inputs 67 · ux 23 · ux-analytics 27 · identity 6 · audit-ux (35 شاشة × 5 أجهزة، 0 أخطاء).
لم تُشغَّل: econ-sim (طويل)، backup-pipeline وملفات `.pg16.sh` (تتطلب PG16 محلي)، اختبار شامل نهائي بعد دمج 94e29bc و1c85b79 (أُعيد تشغيل advisor/i18n-full/ux-analytics/reward-state-guard فقط). **الاختبار الشامل الواحد قبل الاعتماد لم يُنفَّذ بعد.**
ملاحظة: تشغيل جزء من الاختبارات تزامن مع rebase فأُعيد تشغيله؛ النتائج أعلاه من التشغيل الصحيح.
