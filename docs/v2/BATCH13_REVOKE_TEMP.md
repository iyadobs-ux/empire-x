# سحب صلاحية TEMP من anon/authenticated/PUBLIC — فحص الاعتماديات (محلي، غير مطبّق)

## الفحص (grep على كل المشروع)
`create temp table` / `pg_temp` / `on commit` في: ترحيلات، دوال، اختبارات، واجهة، Edge Functions.
- **ترحيلات الدوال (supabase/migrations)**: لا أي `create temp table`. `pg_temp` يظهر فقط في `SET search_path = public, pg_temp` (تحصين، لا يحتاج صلاحية TEMP).
- **حزم Production المولّدة** (`supabase/prod/02_upgrade_*`, `prod/admin/11_*`, `prod/notify/21_*`, `03_rollback_*`, أدوات `tools/build_prod_*.py`) و`docs/v2/tools/econ_restore_reconcile.sql`: تنشئ جداول مؤقتة `on commit drop` — تُنفَّذ بدور **المالك/postgres** عبر SQL المحرر (يتجاوز الصلاحية)، لا من anon/authenticated.
- **الاختبارات**: `tests/security.test.mjs` و`tests/v2-econ-adversarial.pg16.sh` تنشئ جدولًا مؤقتًا كـauthenticated **عمدًا** لمحاكاة هجوم الحجب؛ بعد السحب يفشل الإنشاء (= الهجوم مغلق).
- **Edge Functions / الواجهة**: لا استخدام (لا SQL خام من العميل؛ PostgREST لا ينشئ جداول مؤقتة).
- الفرز/التجزئة الكبيرة تستخدم **ملفات** مؤقتة (temp_tablespaces)، ولا تحتاج صلاحية TEMP على القاعدة.

## الاختبار المحلي (PG16، غلاف createdb يطبّق السحب على كل قاعدة اختبار)
`REVOKE TEMPORARY ON DATABASE <db> FROM PUBLIC, anon, authenticated` ثم تشغيل كل الحزم: foundation 794/794، econ-closure 100/100، econ-guard 133/133، econ-adversarial 115/116 (الفشل الوحيد هو مقارنة الاختبار نفسها: محاولة الهجوم بجدول مؤقت صارت **ترفض**، أي مغلقة)، econ-restore 31/31، econ-round2 76/76، v2-ui run.py 71/71 وrun2.py 145/145، وباقي حزم v2-*.pg16.sh (batch7–11، city-build، exchange، gold-sinks، interlink، multiacct-audit، notif-support، rollback، social-notify، staging-sequence، store، tamper) كلها ناجحة.

## العبارة الدقيقة (لا تُنفَّذ قبل موافقة المالك، على Staging أولًا)
```sql
-- استبدل postgres باسم القاعدة الفعلي إن اختلف (select current_database())
REVOKE TEMPORARY ON DATABASE postgres FROM PUBLIC, anon, authenticated;
```
التحقق بعدها:
```sql
select r, has_database_privilege(r, current_database(), 'TEMP') from unnest(array['anon','authenticated','service_role','postgres','authenticator']) r;
```
## التراجع
```sql
GRANT TEMPORARY ON DATABASE postgres TO PUBLIC;   -- الافتراضي الأصلي في PostgreSQL
```
(إن كان الوضع الأصلي منحًا صريحًا لأدوار بعينها: أعدها كما سجّلها `select datacl from pg_database where datname=current_database()` قبل التنفيذ — **سجّلها أولًا**.)

## المخاطر (غير مختبرة محليًا لأن Supabase الفعلي يحوي أدوارًا وخدمات غير موجودة هنا)
1. السحب من PUBLIC يشمل أدوار Supabase الداخلية غير المالكة (`supabase_auth_admin`, `supabase_storage_admin`, `supabase_functions_admin`, `dashboard_user`, `pgbouncer`/supavisor…). المحرّكات ذات الامتياز العالي (supabase_admin/postgres) تتجاوزه. إن احتاجت خدمة جدولًا مؤقتًا (ترحيلات GoTrue/Storage أو امتداد) فستفشل بخطأ `permission denied to create temporary tables`. **بديل أضيق**: `REVOKE ... FROM anon, authenticated` فقط، مع إبقاء PUBLIC (لكن anon/authenticated يرثان من PUBLIC، فيلزم السحب من PUBLIC ثم `GRANT TEMPORARY ... TO` الأدوار الداخلية المسمّاة بعد التحقق من وجودها).
2. أي دالة SECURITY INVOKER تُنفَّذ بدور authenticated وتنشئ جدولًا مؤقتًا ستفشل: لم نجد أي واحدة محليًا؛ **يجب** فحص Staging بـ`select proname from pg_proc where prosrc ilike '%temp%table%'` قبل الاعتماد (Production: قراءة فقط).
3. أدوات الإدارة اليدوية (حزم prod-admin/notify/المصالحة) تُنفَّذ من المحرر بدور المالك: لا تتأثر.
4. التوصية: التطبيق على Staging أولًا، تشغيل اختبارات الدخان الحية (Auth/Storage/Realtime/Edge)، ثم قرار المالك لـProduction.
