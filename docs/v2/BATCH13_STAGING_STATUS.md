# حالة Staging — Batch 13 (2026-12-18)
المشروع: `mcsnjftcjagrlfnwxlqs` (empire-x-staging، PG17.12). Production لم يُلمس. لا دمج مع main.

## النسخة الاحتياطية (داخل نفس القاعدة — ليست بديلًا عن نسخة مستقلة)
`bak_b13`: 171 جدولًا (1993 صفًا) بتطابق count+MD5، و458 دالة و120 سياسة و225 فهرسًا و27 مشغّلًا + الجداول/الصلاحيات/cron. معزولة عن anon/authenticated/service_role.
اختبار الاستعادة في `restore_test_b13`: 44/48 جدولًا (4 جديدة لا وجود لها قبل الترحيل)، 39/39 سياسة، 6/6 دوال موجودة قبل الترحيل، 7 مفاتيح أجنبية (68 تشير لجداول خارج المجموعة لم تُعَد). ليس إثباتًا لاستعادة القاعدة كاملة.

## الترحيلات المطبّقة (مسجّلة بالترتيب، بدون 0130)
0128, 0129, 0131, 0132, 0133, 0134, 0135, 0136, 0137, 0138 — كلها success، النصوص مطابقة لملفات GitHub حرفيًا (0128 بما فيه drop policy if exists).
عمليات مؤثرة: 0132 `update game_settings v2.speedup_daily_max_min=180` + إعادة إنشاء قيدين CHECK؛ 0133 مشغّلات على build_queue/v2_battles/v2_rsch/v2_trade_offers/v2_treaties؛ 0135 سحب execute من PUBLIC/anon لكل دوال public عدا game_status (9 دوال سُجّلت في v2_b8_acl_backup)؛ 0138 تعديل سياسات RLS (auth.uid → select) + 49 فهرسًا.

## Advisors (قبل → بعد، دون مخططي bak_b13/restore_test_b13)
- auth_rls_initplan: 51 → 0
- unindexed_foreign_keys: 83 → 33
- unused_index: 9 → 61 (فهارس جديدة لم تُستخدم بعد — متوقع)
- no_primary_key: 88 → 88؛ multiple_permissive_policies: 5 → 5
- authenticated_security_definer_function_executable: 282 → 295 (13 دالة جديدة مقصودة)
- rls_enabled_no_policy: 53 → 56 (جداول خادمية جديدة بلا سياسة عمدًا)
- unsupported_reg_types: 0 → 2 (عمود regprocedure في v2_b8_acl_backup)
- auth_leaked_password_protection: بلا تغيير (يتطلب Pro، لم يُشترَ)

## فحوص بعد التنفيذ (قراءة فقط)
anon ينفّذ game_status فقط؛ 0 دوال مشغّل مكشوفة؛ 0 صلاحيات كتابة للاعبين على جداول المال؛ 0 سياسات بنداء auth غير مغلّف؛ سقف التسريع=180؛ 11 مشروعًا حضريًا؛ 5 مشغّلات؛ settings 145→157 (+12).

## لم يُنفَّذ بعد (لا يُحتسب ناجحًا)
اختبارات الصلاحيات/الأرصدة/العزل بحسابات اصطناعية على Staging (معاملات تُلغى)، Realtime/WebSocket، Rate Limiting عبر HTTP. اختبار تبادل الموارد وحماية الهزيمة والمتجر محلية (PG16) فقط حتى الآن.
