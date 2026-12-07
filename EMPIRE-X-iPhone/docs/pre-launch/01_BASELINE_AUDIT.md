# 01 — الوضع الأولي (PRE_LAUNCH_BASELINE) — 2026-12-07

## الإصدار والبنية
| البند | الحالة الفعلية (متحقق) |
|---|---|
| الفرع الأساسي | `main` = `0616edc` (مرجع معتمد: `release/v1.0.0-stable` = `a06a847`) |
| فرع العمل | `release/pre-launch-hardening` (+ نسخة على `ccr-f1353b85-0xqawj`) |
| الواجهة | HTML/JS أصلي بلا Framework: `src/game.html` (≈590KB، 1,694 سطرًا) + `deploy/cloud.template.js` + `deploy/social.js`؛ `supabase-js 2.119.2` مستضاف ذاتيًا (`vendor/`) — لا CDN |
| البناء | `python3 deploy/build.py` ⇒ `deploy/public` (مُلتزم في Git)؛ Vercel يشغّل `write-config.py` فقط |
| الاستضافة | Vercel (main ⇒ Production)؛ `admin.empirexgame.com` بتوجيه المضيف في `vercel.json` |
| قاعدة البيانات | Supabase Production `rjkytwrgtxrnpwkalfyv` / Staging `mcsnjftcjagrlfnwxlqs` |
| Production (استعلام قراءة 2026-12-07) | 68 جدولًا، 0 بلا RLS، 0 سياسات مفتوحة، 0 دوال DEFINER بلا search_path، دالة DEFINER واحدة للزوار (`game_status` — عامة مقصودة)، **0** صلاحيات كتابة مباشرة، 0 Storage buckets، 6 جداول Realtime، `econ_enforce_shares=0` |
| Staging | 69 جدولًا (+`player_ux_events` من فرع `ux/phase-2-2` غير المدمج)، ترحيلات 0020/0021/0021b مطبقة على Staging فقط |
| Edge Functions | `signup-notifications` (أسرار على الوظيفة فقط) |
| المدفوعات | غير مفعّلة (جداول `purchases`/`store_products` فارغة الاستخدام؛ لا بوابة دفع) |
| الاختبارات | 38 مجموعة Node + 3 اختبارات PostgreSQL 16 |

## الوثائق السابقة
`docs/audit/*` (تدقيق 2026-11-30/12-01) متحقق منها جزئيًا اليوم: أرقام Production الأمنية مطابقة. `FINAL_SYSTEM_AUDIT.md` و`PLAYER_EXPERIENCE_BLUEPRINT.md` موجودة فقط في فروع غير مدمجة (`ux/phase-2-2*`).

## المخاطر المكتشفة في البداية
| # | الخطورة | المشكلة |
|---|---|---|
| B1 | P1 | لا CSP على صفحة اللعبة؛ HSTS بلا includeSubDomains؛ لا Permissions-Policy على اللعبة؛ X-Frame SAMEORIGIN |
| B2 | P1 (UX) | ساعة الهيدر تلتف إلى 5–6 أسطر على الجوال؛ هيدر 187px |
| B3 | P2 | Staging: 84 صلاحية كتابة مباشرة لـanon/authenticated على 14 جدولًا (RLS يمنعها فعليًا) — انحراف عن Production |
| B4 | P2 | فرع `ux/phase-2-2-uipro` (عمل جلسة موازية) غير مدمج ويعدّل نفس الملفات |
| B5 | P2 | لا `/.well-known/security.txt` |
| B6 | P3 | الاختبارات تعتمد على مسار Playwright ثابت `/home/claude/w` وحزمة `ws` غير مُدرجة |

## خطة التنفيذ
1) هيدرز الأمان ← 2) إصلاحات الواجهة (الهيدر، الأشرطة، التنقل، الخريطة، المدينة، المزيد) ← 3) فحوص غير تدخلية للإنتاج + اختبارات نشطة على Staging ← 4) الاختبارات الكاملة ← 5) التقارير وطلب الموافقة.
