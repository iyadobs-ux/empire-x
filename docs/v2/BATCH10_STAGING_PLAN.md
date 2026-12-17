# BATCH10 — خطة Staging (للعرض والموافقة؛ لم يُنفَّذ أي شيء خارجيًا)
**الهوية:** المشروع `empire-x-staging` (`mcsnjftcjagrlfnwxlqs`، ap-northeast-2، PG17). Production = `rjkytwrgtxrnpwkalfyv` — لا يُمس.
**الحالة (قراءة فقط عبر Supabase MCP، 2026-12-17):** آخر ترحيل مطبّق `0127_v2_build_queue`. المعلّق: 0128–0137 (10 ترحيلات: 0128 التبادل، 0129 مشاريع، 0130 توازن الموارد، 0131 حماية الهزيمة، 0132 تجربة المتجر، 0133 إشعارات/دعم، 0134 شرح المؤشرات، 0135 ACL، 0136 ACL المشغّلات، 0137 أداء القراءة).
## تحقق محلي مُنجز
`tests/v2-staging-sequence.pg16.sh`: PASS — تطبيق 0127→0137 بالترتيب، تراجع عكسي 0137→0128، إعادة تطبيق؛ بصمة الدوال متطابقة. اختبارات كل ترحيل (v2-batch7/8، v2-store، v2-exchange…) ناجحة.
## الخطوات المقترحة (بانتظار Submit)
1. نسخة احتياطية قبل التطبيق (Staging): `pg_dump` للمخطط والبيانات أو Supabase branch؛ أتحقق من الحجم والاستعادة محليًا.
2. تأكيد `project_id = mcsnjftcjagrlfnwxlqs` قبل كل نداء.
3. تطبيق بالترتيب عبر `apply_migration` (واحد لكل ملف): `0128_v2_resource_exchange` ← … ← `0137_v2_batch10_read_perf` (الملفات في `EMPIRE-X-iPhone/supabase/migrations/`).
4. بعد كل ترحيل: `list_migrations` + فحص أن `get_advisors` لم يزد ERROR.
5. اختبار حي بحسابات اصطناعية (ليس بيانات لاعبين)، ثم `get_advisors` وقياس زمن RPC.
6. 0130 اقتصادي (الموارد): **قرارك صراحةً** قبل تطبيقه. إن رُفض نُنفّذ 0128–0129 و0131–0137 ونتخطاه (التسلسل يحتاج إعادة اختبار).
## أوامر SQL: ملفات الترحيل نفسها (مرفقة، حرفية)، وكل ترحيل له rollback_0NNN.sql مُختبَر. لن أنفّذ شيئًا قبل موافقتك عبر Submit.
## تحذيرات Supabase الحالية على Staging (قراءة فقط)
**الأمان 338 = 0 ERROR، 285 WARN، 53 INFO:**
| الفئة | العدد | التصنيف |
|---|---|---|
| authenticated_security_definer_function_executable | 282 | حسب التصميم (واجهة RPC؛ كل دالة تتحقق من الهوية داخليًا) — قبول موثّق |
| anon_security_definer_function_executable | 1 | `game_status` مقصود (حالة الصيانة العامة) |
| auth_leaked_password_protection | 1 | **يتطلب قرارك** (ميزة خطة Pro؛ بدائل: سياسة كلمة مرور أقوى) |
| extension_in_public | 1 | منخفض؛ نقل الامتداد لمخطط extensions (ترحيل مستقبلي) |
| rls_enabled_no_policy | 53 | مقصود: جداول للـ service_role فقط (deny-all) — INFO |
**الأداء 236:** unindexed_foreign_keys 83 (INFO)، no_primary_key 88 (INFO)، **auth_rls_initplan 51 (WARN — حقيقي: يلزم `(select auth.uid())` في السياسات)**، unused_index 9، multiple_permissive_policies 5 (WARN). لم أُعدّل السياسات: إعادة كتابة 51 سياسة تحتاج ترحيلًا واختبارًا مستقلًا (توصية 0138).
