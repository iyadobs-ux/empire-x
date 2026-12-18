# تدقيق الترحيل 0139 — اعتماديات الجداول الأربعة على SELECT لـ anon
(قراءة فقط؛ لم يُنفَّذ أي تعديل. تاريخ: 2026-12-18)

## نص 0139 كاملًا (`EMPIRE-X-iPhone/supabase/migrations/0139_v2_batch13_anon_select_regproc.sql`)
```sql
-- 0139 (الدفعة 13): (1) تحويل v2_b8_acl_backup.fn من regprocedure إلى text (يزيل تحذير unsupported_reg_types ويسمح بـpg_upgrade).
-- (2) سحب SELECT من anon على أربعة جداول اجتماعية قديمة (friendships/messages/offers/deliveries): الواجهة تقرأها بجلسة authenticated فقط،
--     وسياسات RLS تعيد صفرًا لـanon أصلًا، فلا أثر وظيفي؛ دفاع متعدد الطبقات. لا تغيير على authenticated. لم يُطبَّق على أي بيئة بعد.
begin;
do $$ begin
  if exists (select 1 from pg_attribute a where a.attrelid='public.v2_b8_acl_backup'::regclass and a.attname='fn' and a.atttypid='regprocedure'::regtype) then
    alter table public.v2_b8_acl_backup alter column fn type text using fn::text;
  end if;
end $$;
revoke select on public.friendships, public.messages, public.offers, public.deliveries from anon;
commit;
```

## نص التراجع كاملًا (`supabase/rollback/rollback_0139.sql`)
```sql
-- تراجع 0139: إعادة SELECT لـanon على الجداول الأربعة (كما كانت). تحويل العمود إلى regprocedure اختياري (كل الدوال المسجلة ما زالت موجودة).
begin;
grant select on public.friendships, public.messages, public.offers, public.deliveries to anon;
do $$ begin
  if exists (select 1 from pg_attribute a where a.attrelid='public.v2_b8_acl_backup'::regclass and a.attname='fn' and a.atttypid='text'::regtype) then
    begin alter table public.v2_b8_acl_backup alter column fn type regprocedure using fn::regprocedure;
    exception when others then raise notice 'regprocedure revert skipped: %', sqlerrm; end;
  end if;
end $$;
commit;
```

## الفحوص والأدلة
| المجال | النتيجة | الدليل |
|---|---|---|
| منح الجداول الأصلية | الأصل `authenticated` فقط؛ منح anon الحالي ناتج عن الصلاحيات الافتراضية في Supabase | `0003_social.sql:114` (grant select ... to authenticated). Staging: لكل جدول SELECT لـ anon وauthenticated |
| سياسات RLS | مفعّلة، SELECT واحدة لكل جدول بدور `public` وتعتمد على `auth.uid()`؛ لـ anon تعيد 0 صفوف أصلًا (`chan_ok` ترجع false إن كان uid فارغًا) | `0003_social.sql:103-107`، `:85`؛ Staging pg_policies |
| الواجهة (social.js، القديمة والـpublic) | كل القراءة عبر RPC (`my_offers`, `my_deliveries`, `fetch_messages`, `claim_delivery`...) بجلسة اللاعب؛ لا `.from('messages')` مباشر | `deploy/public/social.js:29,107` وgrep: لا استعلام جدول مباشر |
| Realtime | الاشتراك `postgres_changes` على الجداول الأربعة داخل `subscribe()` باسم `social-<ME>` أي بعد تسجيل دخول؛ الجلسة authenticated | `social.js:113-117`. Staging: الجداول الأربعة في publication |
| واجهة v2 | RPC فقط (`fetch_messages` في `v2/app.js:528`)، ومفتاح anon يُستعمل لـ auth/settings فقط | `v2/api.js:10,22` |
| الدوال | الدوال التي تلمس الجداول كلها security definer ولا تعتمد على صلاحية جدول المستدعي؛ Staging: لا دالة قابلة للتنفيذ من anon تذكر هذه الجداول | استعلام pg_proc/has_function_privilege |
| Views / Triggers | لا view تعتمد على الجداول الأربعة في Staging ولا في migrations | pg_depend/pg_rewrite = 0؛ grep migrations |
| Cron | لا مهمة pg_cron تذكرها | `cron.job` على Staging = 0 |
| Edge Functions / CI / أدوات | لا ذكر في `supabase/functions` أو `.github`؛ `tools/build_prod_admin.py:37,68` يعدّ messages بحساب إداري (مفتاح خدمة/اتصال مباشر) لا anon | grep |
| لوحة الإدارة | `admin/admin.js:651`/`content.js:208` تستعمل `x.messages` من استجابة RPC، لا الجدول | grep |

## الخلاصة
**آمن وظيفيًا** (استنادًا إلى الأدلة أعلاه): لا اعتماد قائم على قراءة anon لهذه الجداول؛ التأثير الوحيد دفاعي (طبقة إضافية فوق RLS). authenticated لا يتأثر.

## مخاطر متبقية
- اختبار Realtime عبر WebSocket حقيقي غير مُنفّذ (الشبكة تحجب Staging)؛ التحليل نصّي فقط. إن حاول عميل ما الاشتراك بدور anon فسيتوقف ذلك (وهو المقصود).
- لا يمكن نفي وجود عملاء خارجيين غير موثّقين بمفتاح anon؛ لم يظهر أي دليل عليهم.
- Production لم يُفحص (ممنوع)؛ لا افتراض أن منحه مطابق لـ Staging.
- اختبار الإنتاج بعد التطبيق: أول دخول لاعب + إرسال رسالة + استلام Realtime على Staging قبل أي اعتماد.
- تحويل `fn` إلى text يتطلب أن يعالج أي كود يقرأ `v2_b8_acl_backup.fn` النص (لا استخدام له في الواجهة؛ راجع `0135`).
