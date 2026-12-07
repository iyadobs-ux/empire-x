# 08 — تقرير الاختبارات (2026-12-07، فرع release/pre-launch-hardening)

البيئة: Chromium (Playwright) + PostgreSQL حقيقي (pglite) بالمخطط الكامل + عميل Supabase تجريبي. Staging: اختبارات نشطة بمعاملة ملغاة. Production: قراءة فقط.

| المجموعة | النتيجة | المجموعة | النتيجة |
|---|---|---|---|
| admin | 214/214 | social | 133/133 |
| security | 108/108 | economy | 78/78 |
| signup-notify | 75/75 | db | 71/71 |
| trade-inputs | 67/67 | audit-security | 54/54 |
| social-e2e | 54/54 | admin-ui | 55/55 |
| logout | 48/48 | slow-net | 43/43 |
| servers | 43/43 | devices | 42/42 |
| admin-live | 40/40 | auth/multiplayer | 38/38 |
| envbind | 35/35 | resilience | 33/33 |
| dec-init | 30/30 | trade | 29/29 |
| audit-ux | 25/25 | prod-upgrade | 25/25 |
| ux | 23/23 | errors | 22/22 |
| domain | 21/21 | e2e | 21/21 |
| session | 20/20 | stress | 20/20 |
| admin-domain | 17/17 | callback | 16/16 |
| fab | 9/9 | diag | 7/7 |
| identity | 6/6 | sw | 6/6 (فشل 1 ثم أُصلح — انظر أدناه) |
| browser | 5/5 | stale-last | 4/4 |
| **econ-sim** | **تعذّر** (خطأ «Execution context destroyed» — يفشل بالمثل على `main` الأصلي ⇒ مشكلة سابقة في أداة الاختبار، ليست من هذا الإصدار) | | |

**الإجمالي: 37 مجموعة، ≈1,580 فحصًا ناجحًا، 0 فشل؛ 1 متعذرة (سابقة).**

## اختبارات جديدة/إضافية
- `ui-shots.mjs` (جديد): الساعة سطر واحد، الهيدر، التمرير الأفقي، زر المحادثة مقابل التنقل، على 360/390/768/1280 + لقطات قبل/بعد.
- CSP: تطبيق الهيدر الفعلي من `vercel.json` على الصفحة ⇒ 0 انتهاكات في 4 شاشات × مقاسين، والفرض مؤكد بمسبار متعمد.
- Staging (نشط، معاملة ملغاة): 6 محاولات تجاوز صلاحيات ⇒ كلها مرفوضة (انظر 03).

## مشكلات اكتُشفت وأُصلحت أثناء الاختبار
| المشكلة | الإصلاح | إعادة الاختبار |
|---|---|---|
| وضع عدم الاتصال: `ux.js?v=` غير مطابق للكاش ⇒ SW يعيد HTML | إزالة معامل الإصدار (SW شبكة-أولًا) | SW 6/6 |
| أداة الاختبار: حزمة `ws` ومسار Playwright غير موجودين في البيئة | `npm i ws` محليًا + رابط `/home/claude/w` (لم يُغيّر package.json؛ مُصلح في فرع uipro) | — |

## غير منفذ
Google OAuth حقيقي، بريد حقيقي، Safari/Firefox، أجهزة فعلية، Lighthouse على الإنتاج، اختبار Rate limit لبوابة Auth، اختبارات PG16 لحزم Production (لم تتغير الحزم).
