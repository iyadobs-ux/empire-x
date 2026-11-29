# خطة تطبيق تحديثات SQL على Supabase الحقيقية (خطوة بخطوة)

> **الحالة:** كل الملفات مختبرة محليًا فقط (Postgres حقيقي عبر pglite). **لم يُطبَّق أي منها على Supabase الحقيقية** ولم تُختبر هناك. لا تنفّذ شيئًا قبل أن توافق، وطبّق أولًا على مشروع تجريبي (Staging).

## 0) قبل البدء (خطوات تحتاج حسابك)
1. **مشروع تجريبي:** أنشئ مشروع Supabase ثانيًا (مجاني) باسم `empire-x-staging`، وشغّل فيه `supabase/empire-x-full.sql` كاملًا، وجرّب الواجهة عليه (متغيرات Vercel للمعاينة تشير إليه). لا تلمس الإنتاج قبل نجاح كل الاختبارات هناك.
2. **نسخة احتياطية للإنتاج:** من Dashboard → Database → Backups تحقّق مما تتيحه خطتك (قد لا تتوفر نسخ تلقائية في الخطة المجانية). البديل المضمون: Supabase CLI `supabase db dump -f backup.sql` أو `pg_dump` برابط الاتصال (سر: لا ترسله لي). احتفظ بالملف خارج المستودع.
3. **وقت هادئ:** نفّذ والسيرفرات خفيفة، ولا تفعّل الإنفاذ (`econ_enforce_shares`) في هذه الخطة إطلاقًا.
4. افتح **SQL Editor** وشغّل كل ملف على حدة (لا تلصق عدة ملفات معًا)، وانتظر نتيجة «Success» قبل التالي.

## 1) فحص الحالة الحالية (للقراءة فقط)
```sql
select proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
 and proname in ('infra_violations','admin_create_server','trade_stock','refresh_stock_perf') order by 1;
select count(*) as players from public.server_players;
select count(*) as servers, max(max_players) as max_cap from public.servers;
select tablename from pg_tables where schemaname='public' and not rowsecurity;  -- يجب أن تكون النتيجة فارغة
```
- لو ظهر `infra_violations` فالترحيل 0002 مطبّق؛ لو ظهر `admin_create_server` فالترحيل 0005 مطبّق. شغّل فقط ما ينقصك بالترتيب: `0004 → 0005 → 0006 → 0007`.
- سجّل الأرقام (عدد اللاعبين/الخوادم) لتقارنها بعد كل خطوة: **يجب ألا تتغير أعداد اللاعبين ولا الأرصدة**.

## 2) الخطوة 0005 (سعة السيرفرات 1..174)
شغّل `supabase/migrations/0005_server_capacity.sql`. تحقق:
```sql
select count(*) from public.servers where max_players>174;           -- 0
select count(*) from public.server_players;                           -- نفس الرقم السابق
```
**التراجع:** `alter table public.servers drop constraint if exists servers_max_players_check;` (واسم القيد قد يختلف؛ اعرضه بـ `\d` أو من Table Editor) وأعد دوال admin_create_server/admin_set_server من 0004.

## 3) الخطوة 0006 (دفتر الاقتصاد + تشديد save_state)
شغّل `0006_economy_guard.sql`. تحقق:
```sql
select to_regclass('public.econ_ledger') is not null as ledger, to_regclass('public.stock_catalog') is not null as catalog;
select count(*) from public.stock_catalog;                              -- 14
select (select prosrc from pg_proc where proname='save_state' and pronamespace='public'::regnamespace) like '%econ_enforce_shares%' as save_state_new;  -- true
select value from public.game_settings where key='econ_enforce_shares'; -- "0" (مراقبة فقط)
select has_function_privilege('anon','public.save_state(uuid,jsonb,int,numeric)','execute') as anon_can_save;  -- false
select count(*) from public.server_players;                              -- نفس الرقم السابق
```
**التراجع:** أعد تشغيل تعريف `save_state` من `0004_hardening.sql`، ثم:
`drop function if exists public.trade_stock(uuid,text,text,int,text,int), public.get_stock_prices(uuid), public.my_trades(uuid,int), public.admin_set_stock_perf(uuid,text,numeric), public.stock_price(uuid,text);` — يمكن ترك الجداول والأعمدة الجديدة دون ضرر.

## 4) الخطوة 0007 (أداء الأسهم)
شغّل `0007_stock_performance.sql`. تحقق:
```sql
select proname, pronargs from pg_proc where pronamespace='public'::regnamespace and proname in ('trade_stock','get_stock_prices','quote_stock','refresh_stock_perf','stock_halted','admin_set_stock_perf') order by 1;
-- trade_stock يجب أن تظهر مرة واحدة بـ 7 معاملات
select (select prosrc from pg_proc where proname='save_state' and pronamespace='public'::regnamespace) like '%first_save_res_max%' as first_save_guard;  -- true
select has_function_privilege('anon','public.trade_stock(uuid,text,text,int,text,int,numeric)','execute') as anon_can_trade;                          -- false
select has_function_privilege('authenticated','public.trade_stock(uuid,text,text,int,text,int,numeric)','execute') as auth_can_trade;               -- true
select has_function_privilege('authenticated','public.refresh_stock_perf(uuid)','execute') as auth_can_refresh;                                       -- false
```
**التراجع:** `drop function public.get_stock_prices(uuid), public.trade_stock(uuid,text,text,int,text,int,numeric), public.admin_set_stock_perf(uuid,text,numeric,text), public.quote_stock(uuid,text,int,text), public.refresh_stock_perf(uuid), public.stock_halted(uuid,text);` ثم أعد تشغيل `0006_economy_guard.sql` كاملًا (آمن: create or replace / if not exists).

## 4ب) الخطوتان 0008 و0009 (تحصين أمني + التحقق من مدخلات التداول) — على Staging أولًا

**ماذا تفعلان (لا تمسّان أي بيانات، قابلتان للتكرار):**
- 0008: `search_path = public, pg_temp` للدوال الست (`server_now`, `state_level`, `dm_channel`, `infra_violations`, `profiles_pid`, `need_auth`) ولكل دوال `public` (يمنع حجب الجداول بجداول مؤقتة)؛ سحب `setting()` من المستخدمين (كانت تكشف عتبات الحماية)؛ `chan_ok` لا تُجيب عن عضوية مستخدم آخر.
- 0009: غلاف لـ `trade_stock` يتحقق من المدخلات (معرّف العملية 8–64 حرفًا آمنًا، الرمز، الجانب، الكمية، السعر المتوقع > 0) ثم يستدعي الدالة الأصلية بعد إعادة تسميتها `_trade_stock_core` (غير متاحة للمستخدمين)؛ `quote_stock` يتحقق من الجانب والكمية والحظر؛ `save_state` يقيس الحجم النصي الفعلي بدل المضغوط.

**التطبيق:** SQL Editor ← الصق `0008_security_hardening.sql` ← Run ← ثم `0009_trade_input_validation.sql` ← Run.

**التحقق:**
```sql
-- يجب أن يعيد 0 صفوف
select p.oid::regprocedure from pg_proc p where pronamespace='public'::regnamespace and prokind='f'
 and not exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value like '%pg_temp');
-- يجب: false, false, true
select has_function_privilege('authenticated','public.setting(text)','execute'),
       has_function_privilege('authenticated','public._trade_stock_core(uuid,text,text,int,text,int,numeric)','execute'),
       has_function_privilege('authenticated','public.trade_stock(uuid,text,text,int,text,int,numeric)','execute');
```
ثم شغّل `audit.sql` (للقراءة فقط) واحتفظ بالنتيجة.

**التراجع:** 0009 ← `drop function public.trade_stock(uuid,text,text,int,text,int,numeric); alter function public._trade_stock_core(uuid,text,text,int,text,int,numeric) rename to trade_stock; grant execute on function public.trade_stock(uuid,text,text,int,text,int,numeric) to authenticated;` ثم أعد تشغيل تعريف `quote_stock` و`save_state` من 0007. 0008 ← `grant execute on function public.setting(text) to authenticated;` (search_path لا يحتاج تراجعًا).

**الجداول الثمانية بلا سياسات** (`audit_log, chat_sanctions, chat_words, error_log, game_settings, reports, stock_meta, stock_snap`): RLS مفعّل ولا صلاحيات مباشرة للمستخدمين ← مغلقة تمامًا، والوصول فقط عبر دوال محروسة (مثل `admin_settings`). هذا مقصود؛ مختبر محليًا (قراءة/كتابة مباشرة مرفوضة).

## 5) اختبار دخان بعد كل خطوة (حسابان تجريبيان)
1. سجّل حسابين جديدين على السيرفر التجريبي وادخل كلاعبَين بدولتين مختلفتين.
2. من الواجهة: افتح البورصة، اشترِ سهمًا أجنبيًا (يظهر نافذة التأكيد)، ثم تحقق:
```sql
select kind, detail->>'sym' sym, detail->>'qty' qty, detail->>'amount' amount, created_at from public.econ_ledger order by id desc limit 5;
select sym, price, chg, halted from public.get_stock_prices('<server_id>');  -- نفّذها كمستخدم مسجل من الواجهة وليس من المحرر
select action, count(*) from public.audit_log where created_at>now()-interval '1 hour' group by 1;
```
3. لا يجب أن يظهر `save_rejected` للعب الطبيعي. إن ظهر فسجّل `detail` وتوقف.

## 6) ما لا يُنفَّذ قبل اعتمادك
- **الإنفاذ:** `update public.game_settings set value='1' where key='econ_enforce_shares';` فقط بعد نشر الواجهة الجديدة على الإنتاج وتجربتها أسبوعًا مع المراقبة (تقرير `audit_log` حيث `action='econ_monitor'` يجب أن يكون فارغًا للعب الطبيعي). التراجع: القيمة `'0'`.
- لا دمج في `main` قبل نجاح كل ما سبق على Staging ثم موافقتك.
- لا حذف أو إعادة تعيين لأي بيانات لاعبين في أي خطوة (كل الملفات إضافية).

## 7) علامات التوقف وطلب المساعدة
أي خطأ SQL، أو انخفاض عدد اللاعبين، أو ظهور `save_rejected` لحسابات سليمة، أو فشل `has_function_privilege` المتوقع: **توقف ولا تكمل**، وأرسل نص الخطأ (بلا أي مفاتيح) لأحدّد التراجع.
