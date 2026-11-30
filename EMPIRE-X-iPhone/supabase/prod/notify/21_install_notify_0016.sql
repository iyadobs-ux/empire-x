-- EMPIRE X — إشعارات التسجيل على Production: ٢) التثبيت (معطّل) — مُولَّد آليًا من 0016 (sha256:5b02142ff0ab). لا تعدّله يدويًا.
-- معاملة واحدة. لا يرسل أي بريد: النظام يُثبَّت بحالة enabled=false حتى خطوة التفعيل (22).
-- لا يمس الحسابات أو الملفات أو الحفظ أو الأرصدة. المشغّل الجديد على auth.users لا يمكن أن يُفشل التسجيل (يتجاهل أي خطأ).
begin;
set local lock_timeout = '10s';
set local statement_timeout = '2min';
create temp table _nt_pre on commit drop as
  select 'auth.users'::text t, count(*) n, md5(coalesce(string_agg(id::text||coalesce(email,'')||coalesce(email_confirmed_at::text,''),',' order by id),'')) h from auth.users
  union all select 'profiles', count(*), md5(coalesce(string_agg(id::text||coalesce(display_name,'')||banned::text||is_admin::text,',' order by id),'')) from public.profiles
  union all select 'server_players', count(*), md5(coalesce(string_agg(id::text||md5(coalesce(state::text,''))||diamonds::text,',' order by id),'')) from public.server_players;
do $$ begin
  if to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is null then raise exception 'PRECHECK: 0009 غير مطبقة — توقف'; end if;
  if not exists(select 1 from pg_extension where extname='pg_net') or not exists(select 1 from pg_extension where extname='pg_cron') then raise exception 'PRECHECK: pg_net/pg_cron غير مفعّلة'; end if;
end $$;
-- ======================== 0016_signup_notifications.sql ========================
-- EMPIRE X — 0016: إشعار بريدي عند تسجيل كل لاعب جديد (Resend عبر Edge Function «signup-notifications»)
-- مستقل: يعمل فوق 0001–0009 (الإنتاج الحالي) وفوق 0010–0015 أيضًا. إضافي بالكامل، آمن للتكرار.
-- لا يعدّل auth.users ولا الحسابات ولا on_auth_user_created، ولا يمس رسائل التأكيد/الاستعادة، ولا الاقتصاد.
-- يبدأ «معطّلًا»: لا شيء يُرسل قبل signup_notify_configure(...,true). الحسابات الأقدم من لحظة التفعيل لا تُشعَر أبدًا.
--
-- التدفق: إدراج في auth.users ← مشغّل يضيف صفًا إلى الطابور (لا يفشل التسجيل أبدًا)
--         ← pg_cron كل دقيقة: إن وُجد عمل مستحق فقط يستدعي الوظيفة عبر pg_net بسر مخزّن في Vault
--         ← الوظيفة تتحقق من السر، تحجز الدفعة، ترسل عبر Resend بمفتاح Idempotency-Key فريد، وتسجّل النتيجة.

-- ===== الإعدادات (صف واحد)
create table if not exists public.signup_notify_config(
  id boolean primary key default true check (id),
  enabled boolean not null default false,
  activated_at timestamptz,                 -- يُضبط عند أول تفعيل: لا إشعارات لحسابات أقدم
  function_url text,                        -- https://<ref>.supabase.co/functions/v1/signup-notifications
  max_attempts int not null default 5 check (max_attempts between 1 and 10),
  daily_cap int not null default 30 check (daily_cap between 0 and 90),  -- يحمي حصة Resend المجانية (100/يوم) لرسائل التأكيد
  batch int not null default 10 check (batch between 1 and 20),
  updated_at timestamptz not null default now());
insert into public.signup_notify_config(id) values(true) on conflict do nothing;

-- ===== الطابور: صف واحد لكل حساب (مفتاح فريد = منع التكرار نهائيًا، بما فيه إعادة تسجيل الدخول)
create table if not exists public.signup_notify_queue(
  user_id uuid primary key,
  idem_key text not null unique,            -- signup-<user_id> يُرسل كـ Idempotency-Key إلى Resend
  account_created_at timestamptz not null,
  provider text,
  status text not null default 'pending' check (status in ('pending','sending','sent','failed')),
  attempts int not null default 0,
  next_attempt_at timestamptz not null default now(),
  locked_until timestamptz,
  resend_id text,
  last_error text,
  payload jsonb,                            -- محتوى الرسالة مجمّد عند أول حجز: إعادة المحاولة ترسل نفس المحتوى بنفس مفتاح Idempotency
  enqueued_at timestamptz not null default now(),
  sent_at timestamptz);
create index if not exists signup_notify_queue_due on public.signup_notify_queue(status,next_attempt_at);

-- ===== سجل كل محاولة (ناجحة/فاشلة) — بلا مفاتيح ولا بيانات حساسة
create table if not exists public.notify_email_log(
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('signup','test')),
  user_id uuid,
  idem_key text,
  ok boolean not null,
  resend_id text,
  http_status int,
  error text,
  at timestamptz not null default now());
create index if not exists notify_email_log_at on public.notify_email_log(at desc);

alter table public.signup_notify_queue add column if not exists payload jsonb;
alter table public.signup_notify_config enable row level security;
alter table public.signup_notify_queue enable row level security;
alter table public.notify_email_log enable row level security;
revoke all on public.signup_notify_config, public.signup_notify_queue, public.notify_email_log from anon, authenticated;

-- ===== سر الجدولة: يُولَّد داخل Vault (لا يراه أحد ولا يُنسخ يدويًا)
do $$ begin
  if exists(select 1 from pg_namespace where nspname='vault') then   -- شرطان متداخلان: لا يُحلَّل vault.secrets إن لم يوجد Vault
    if not exists(select 1 from vault.secrets where name='signup_notify_cron_secret') then
      perform vault.create_secret(replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''),'signup_notify_cron_secret','EMPIRE X: سر استدعاء signup-notifications من pg_cron');
    end if;
  end if;
end $$;

-- ===== المشغّل على auth.users: يضيف للطابور فقط؛ أي خطأ يُبتلع حتى لا يتأثر التسجيل
create or replace function public._signup_notify_enqueue() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
declare c public.signup_notify_config;
begin
  begin
    select * into c from public.signup_notify_config where id;
    if c.enabled and c.activated_at is not null and coalesce(new.created_at,now())>=c.activated_at then
      insert into public.signup_notify_queue(user_id,idem_key,account_created_at,provider)
        values(new.id,'signup-'||new.id,coalesce(new.created_at,now()),coalesce(new.raw_app_meta_data->>'provider','email'))
        on conflict (user_id) do nothing;
    end if;
  exception when others then null;   -- لا يفشل تسجيل لاعب بسبب الإشعار أبدًا
  end;
  return new;
end $$;
drop trigger if exists signup_notify_enqueue on auth.users;
create trigger signup_notify_enqueue after insert on auth.users for each row execute function public._signup_notify_enqueue();

-- ===== دوال الوظيفة (service_role فقط)
create or replace function public.signup_notify_auth(p_secret text) returns boolean language plpgsql security definer set search_path=public, pg_temp as $$
declare s text;
begin
  if p_secret is null or length(p_secret)<32 then return false; end if;
  select decrypted_secret into s from vault.decrypted_secrets where name='signup_notify_cron_secret' limit 1;
  return s is not null and s=p_secret;
exception when others then return false;
end $$;

create or replace function public._sa_day_start() returns timestamptz language sql stable set search_path=public, pg_temp as $$
  select date_trunc('day', now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh' $$;

-- حجز دفعة: يلتقط أي حساب جديد فات المشغّل (احتياط) ثم يحجز المستحق بقفل لا يتكرر بين استدعاءين متزامنين
create or replace function public.signup_notify_claim(p_limit int default null) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare c public.signup_notify_config; sent_today int; room int; items jsonb;
begin
  select * into c from public.signup_notify_config where id;
  if not c.enabled or c.activated_at is null then return jsonb_build_object('enabled',false,'items','[]'::jsonb); end if;
  insert into public.signup_notify_queue(user_id,idem_key,account_created_at,provider)
    select u.id,'signup-'||u.id,u.created_at,coalesce(u.raw_app_meta_data->>'provider','email') from auth.users u
    where u.created_at>=c.activated_at and u.created_at<now()-interval '10 seconds'
      and not exists(select 1 from public.signup_notify_queue q where q.user_id=u.id)
    on conflict (user_id) do nothing;
  select count(*) into sent_today from public.notify_email_log where ok and kind='signup' and at>=public._sa_day_start();
  room:=greatest(0,least(coalesce(p_limit,c.batch),c.batch,c.daily_cap-sent_today));
  with due as (
    select q.user_id from public.signup_notify_queue q
    where (q.status='pending' or (q.status='sending' and q.locked_until<now())) and q.next_attempt_at<=now() and q.attempts<c.max_attempts
    order by q.account_created_at limit room for update skip locked),
  upd as (
    update public.signup_notify_queue q set status='sending',attempts=q.attempts+1,locked_until=now()+interval '5 minutes',
      payload=coalesce(q.payload,jsonb_build_object('name',(select display_name from public.profiles p where p.id=q.user_id),
        'public_id',(select to_jsonb(p)->>'public_id' from public.profiles p where p.id=q.user_id),
        'provider',q.provider,'created_at',q.account_created_at,'total_accounts',(select count(*) from public.profiles)))
    from due where q.user_id=due.user_id returning q.*)
  select coalesce(jsonb_agg(jsonb_build_object('user_id',u.user_id,'idem_key',u.idem_key,'attempt',u.attempts,'data',u.payload) order by u.account_created_at),'[]') into items from upd u;
  return jsonb_build_object('enabled',true,'items',items,'total_accounts',(select count(*) from public.profiles),
    'sent_today',sent_today,'daily_cap',c.daily_cap,'held_by_cap',greatest(0,(select count(*) from public.signup_notify_queue where status='pending')-room));
end $$;

-- نتيجة الإرسال: نجاح / إعادة محاولة بتراجع زمني / فشل نهائي بعد الحد
create or replace function public.signup_notify_result(p_user uuid, p_ok boolean, p_resend_id text, p_http int, p_error text, p_retryable boolean) returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare q public.signup_notify_queue; c public.signup_notify_config; st text; err text:=left(regexp_replace(coalesce(p_error,''),'(re_[A-Za-z0-9_]{8,}|Bearer\s+\S+|eyJ[\w-]+\.[\w-]+\.[\w-]*|sb_secret_\S+)','[redacted]','g'),300);
begin
  select * into c from public.signup_notify_config where id;
  select * into q from public.signup_notify_queue where user_id=p_user for update;
  if not found then return 'not_found'; end if;
  if q.status='sent' then return 'sent'; end if;  -- لا تراجع عن نجاح سابق
  if p_ok then
    update public.signup_notify_queue set status='sent',resend_id=p_resend_id,sent_at=now(),locked_until=null,last_error=null where user_id=p_user; st:='sent';
  elsif p_retryable and q.attempts<c.max_attempts then
    update public.signup_notify_queue set status='pending',locked_until=null,last_error=err,
      next_attempt_at=now()+(case q.attempts when 1 then interval '1 minute' when 2 then interval '5 minutes' when 3 then interval '15 minutes' else interval '60 minutes' end)
      where user_id=p_user; st:='retry';
  else
    update public.signup_notify_queue set status='failed',locked_until=null,last_error=err where user_id=p_user; st:='failed';
  end if;
  insert into public.notify_email_log(kind,user_id,idem_key,ok,resend_id,http_status,error) values('signup',p_user,q.idem_key,p_ok,p_resend_id,p_http,nullif(err,''));
  return st;
end $$;

create or replace function public.signup_notify_log_test(p_ok boolean, p_resend_id text, p_http int, p_error text, p_idem text) returns void language sql security definer set search_path=public, pg_temp as $$
  insert into public.notify_email_log(kind,idem_key,ok,resend_id,http_status,error) values('test',p_idem,p_ok,p_resend_id,p_http,left(nullif(p_error,''),300)) $$;

-- هل المستدعي مسؤول يحق له رسالة الاختبار؟ (يدعم نظام الأدوار الجديد إن وُجد، وإلا علامة is_admin القديمة)
create or replace function public.signup_notify_is_admin(p_user uuid) returns boolean language plpgsql security definer set search_path=public, pg_temp as $$
declare ok boolean:=false;
begin
  if to_regclass('public.admin_members') is not null then
    execute 'select exists(select 1 from public.admin_members where user_id=$1 and active and role in (''super_admin'',''general_manager''))' into ok using p_user;
    if ok then return true; end if;
  end if;
  select coalesce(is_admin,false) into ok from public.profiles where id=p_user;
  return coalesce(ok,false);
exception when others then return false;
end $$;

-- ===== الجدولة: نبضة كل دقيقة لا تستدعي الوظيفة إلا عند وجود عمل مستحق (توفير الاستدعاءات)
create or replace function public._signup_notify_tick() returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare c public.signup_notify_config; s text; gw text; due int;
begin
  select * into c from public.signup_notify_config where id;
  if not c.enabled or c.function_url is null then return 'disabled'; end if;
  select count(*) into due from public.signup_notify_queue q where (q.status='pending' or (q.status='sending' and q.locked_until<now())) and q.next_attempt_at<=now() and q.attempts<c.max_attempts;
  if due=0 and not exists(select 1 from auth.users u where u.created_at>=c.activated_at and u.created_at<now()-interval '10 seconds' and not exists(select 1 from public.signup_notify_queue q where q.user_id=u.id)) then return 'idle'; end if;
  select decrypted_secret into s from vault.decrypted_secrets where name='signup_notify_cron_secret' limit 1;
  select decrypted_secret into gw from vault.decrypted_secrets where name='signup_notify_gateway_key' limit 1;  -- اختياري: مفتاح anon (عام) إن كانت حماية JWT في البوابة مفعّلة
  perform net.http_post(url:=c.function_url, body:=jsonb_build_object('mode','cron'),
    headers:=jsonb_strip_nulls(jsonb_build_object('Content-Type','application/json','x-cron-secret',s,'Authorization',case when gw is not null then 'Bearer '||gw end,'apikey',gw)),
    timeout_milliseconds:=20000);
  return 'called';
end $$;

-- تفعيل/تعطيل بأمان (من SQL Editor فقط)
create or replace function public.signup_notify_configure(p_function_url text, p_enabled boolean, p_daily_cap int default null) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin
  if p_function_url is not null and p_function_url !~ '^https://[a-z0-9]+\.supabase\.co/functions/v1/signup-notifications$' then raise exception 'BAD_URL'; end if;
  update public.signup_notify_config set function_url=coalesce(p_function_url,function_url),enabled=p_enabled,
    activated_at=case when p_enabled and activated_at is null then now() else activated_at end,
    daily_cap=coalesce(p_daily_cap,daily_cap),updated_at=now() where id;
  return (select jsonb_build_object('enabled',enabled,'activated_at',activated_at,'function_url',function_url,'daily_cap',daily_cap,'max_attempts',max_attempts) from public.signup_notify_config where id);
end $$;

-- حالة النظام للمراقبة (SQL Editor / service_role)
create or replace function public.signup_notify_status() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare vs boolean:=null; cj jsonb:=null;
begin
  begin select exists(select 1 from vault.secrets where name='signup_notify_cron_secret') into vs; exception when others then vs:=null; end;
  begin execute 'select to_jsonb(j)-''command'' from cron.job j where jobname=''signup-notifications'' limit 1' into cj; exception when others then cj:=null; end;
  return jsonb_build_object('config',(select jsonb_build_object('enabled',enabled,'activated_at',activated_at,'function_url',function_url,'daily_cap',daily_cap,'max_attempts',max_attempts) from public.signup_notify_config where id),
    'queue',(select coalesce(jsonb_object_agg(status,n),'{}') from (select status,count(*) n from public.signup_notify_queue group by 1) x),
    'sent_today',(select count(*) from public.notify_email_log where ok and kind='signup' and at>=public._sa_day_start()),
    'cron_secret_in_vault',vs,'cron_job',cj,
    'recent',(select coalesce(jsonb_agg(l order by l.id desc),'[]') from (select id,kind,user_id,ok,resend_id,http_status,error,at from public.notify_email_log order by id desc limit 20) l));
end $$;

-- عدد الحسابات لرسالة الاختبار (security definer: في Production لا يملك service_role قراءة profiles مباشرة)
create or replace function public.signup_notify_total_accounts() returns bigint language sql stable security definer set search_path=public, pg_temp as $$ select count(*) from public.profiles $$;
revoke execute on function public.signup_notify_total_accounts() from public, anon, authenticated;
do $$ begin grant execute on function public.signup_notify_total_accounts() to service_role; exception when undefined_object then null; end $$;

-- الصلاحيات: لا شيء للاعبين أو الزوار
revoke execute on function public._signup_notify_enqueue(), public.signup_notify_auth(text), public.signup_notify_claim(int), public.signup_notify_result(uuid,boolean,text,int,text,boolean),
  public.signup_notify_log_test(boolean,text,int,text,text), public.signup_notify_is_admin(uuid), public._signup_notify_tick(), public.signup_notify_configure(text,boolean,int), public.signup_notify_status(), public._sa_day_start()
  from public, anon, authenticated;
do $$ begin
  grant execute on function public.signup_notify_auth(text), public.signup_notify_claim(int), public.signup_notify_result(uuid,boolean,text,int,text,boolean),
    public.signup_notify_log_test(boolean,text,int,text,text), public.signup_notify_is_admin(uuid), public.signup_notify_status() to service_role;
exception when undefined_object then null; end $$;

-- لوحة الإدارة (إن كانت مثبتة 0010+): عرض الحالة لمن يملك game.view
do $do$ begin
  if to_regprocedure('public._admin_require(text)') is not null then
    execute $f$create or replace function public.admin_signup_notify_status() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $b$
      begin perform public._admin_require('game.view'); return public.signup_notify_status(); end $b$$f$;
    execute 'revoke execute on function public.admin_signup_notify_status() from public, anon';
    execute 'grant execute on function public.admin_signup_notify_status() to authenticated';
  end if;
end $do$;

-- جدولة كل دقيقة (إن كانت pg_cron مفعّلة) — تبقى خاملة حتى التفعيل
do $$ begin
  if exists(select 1 from pg_extension where extname='pg_cron') then
    perform cron.schedule('signup-notifications','* * * * *','select public._signup_notify_tick()');
  end if;
end $$;

-- ======================== تحقق نهائي داخل المعاملة
do $$ declare x record; c bigint; hh text; begin
  for x in select * from _nt_pre loop
    execute case x.t
      when 'auth.users' then $q$select count(*), md5(coalesce(string_agg(id::text||coalesce(email,'')||coalesce(email_confirmed_at::text,''),',' order by id),'')) from auth.users$q$
      when 'profiles' then $q$select count(*), md5(coalesce(string_agg(id::text||coalesce(display_name,'')||banned::text||is_admin::text,',' order by id),'')) from public.profiles$q$
      else $q$select count(*), md5(coalesce(string_agg(id::text||md5(coalesce(state::text,''))||diamonds::text,',' order by id),'')) from public.server_players$q$ end into c, hh;
    if c<>x.n or hh<>x.h then raise exception 'POSTCHECK: تغيّرت بيانات % — أُلغي التثبيت', x.t; end if; end loop;
  if (select enabled from public.signup_notify_config where id) then raise exception 'POSTCHECK: النظام مفعّل (يجب أن يُثبَّت معطّلًا)'; end if;
  if not exists(select 1 from pg_trigger where tgname='signup_notify_enqueue' and tgrelid='auth.users'::regclass) then raise exception 'POSTCHECK: مشغّل الإشعار غير موجود'; end if;
  if not exists(select 1 from pg_trigger where tgname='on_auth_user_created' and tgrelid='auth.users'::regclass) then raise exception 'POSTCHECK: مشغّل إنشاء الملف الأصلي مفقود'; end if;
  if exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and (proname like 'signup_notify%' or proname like '_signup_notify%') and (has_function_privilege('anon',p.oid,'execute') or has_function_privilege('authenticated',p.oid,'execute')))
    then raise exception 'POSTCHECK: دالة إشعار مكشوفة للاعبين/الزوار'; end if;
  if not has_function_privilege('service_role','public.signup_notify_claim(integer)','execute') or not has_function_privilege('service_role','public.signup_notify_result(uuid,boolean,text,integer,text,boolean)','execute')
     or not has_function_privilege('service_role','public.signup_notify_auth(text)','execute') or not has_function_privilege('service_role','public.signup_notify_total_accounts()','execute')
    then raise exception 'POSTCHECK: صلاحيات service_role ناقصة (صلاحيات Production الافتراضية لا تمنحها تلقائيًا)'; end if;
  if exists(select 1 from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity) then raise exception 'POSTCHECK: جدول بلا RLS'; end if;
  if exists(select 1 from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated') and table_name in ('signup_notify_config','signup_notify_queue','notify_email_log'))
    then raise exception 'POSTCHECK: جداول الإشعار مكشوفة'; end if;
  raise notice 'EMPIRE X: تثبيت الإشعارات (معطّل) نجح';
end $$;
commit;
select 'NOTIFY INSTALL OK (disabled)' as result, (select count(*) from auth.users) accounts, (select enabled from public.signup_notify_config where id) enabled;
