-- EMPIRE X — لوحة الإدارة الرسمية: ٢) ترقية Production من 0009 إلى لوحة الإدارة (0010–0015 + 0017–0019)
-- مُولَّد آليًا بواسطة tools/build_prod_admin.py — لا تعدّله يدويًا.
-- معاملة واحدة: إمّا تنجح كلها أو لا يتغير شيء. لا يحذف جدولًا ولا صفًا ولا حسابًا. الإنفاذ الاقتصادي يبقى 0.
-- لا يتضمن 0016 (إشعارات التسجيل) — قرار منفصل بعد اختبارها على Staging.
-- قبل التشغيل: نسخة احتياطية ناجحة + نتيجة 10_preflight_admin.sql مطابقة للمتوقع.
begin;
set local lock_timeout = '10s';
set local statement_timeout = '5min';
-- لقطة قبل الترقية (للتحقق النهائي داخل المعاملة)
create temp table _adm_pre on commit drop as
  select 'auth.users'::text t, count(*) n, md5(coalesce(string_agg(id::text||coalesce(email,'')||coalesce(email_confirmed_at::text,''),',' order by id),'')) h from auth.users
  union all select 'profiles', count(*), md5(coalesce(string_agg(id::text||coalesce(display_name,'')||banned::text||is_admin::text||coalesce(public_id,''),',' order by id),'')) from public.profiles
  union all select 'server_players', count(*), md5(coalesce(string_agg(id::text||md5(coalesce(state::text,''))||diamonds::text||state_version::text,',' order by id),'')) from public.server_players
  union all select 'servers', count(*), md5(coalesce(string_agg(id::text||name||max_players::text,',' order by id),'')) from public.servers
  union all select 'messages', count(*), md5(coalesce(string_agg(id::text,',' order by id),'')) from public.messages
  union all select 'purchases', count(*), md5(coalesce(string_agg(id::text||status,',' order by id),'')) from public.purchases
  union all select 'econ_ledger', count(*), md5(coalesce(string_agg(id::text,',' order by id),'')) from public.econ_ledger;
do $$ begin
  if to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is null
  then raise exception 'PRECHECK: 0009 غير مطبقة على هذه القاعدة — توقف (لم يتغير شيء)'; end if;
  if to_regclass('public.signup_notify_queue') is not null then raise notice 'ملاحظة: 0016 موجودة مسبقًا ولن تُمس'; end if;
end $$;
-- عدد أعضاء الإدارة قبل الترقية (0 في التشغيل الأول؛ عند إعادة التشغيل بعد تراجع يبقى كما هو)
do $$ declare n bigint:=0; begin
  if to_regclass('public.admin_members') is not null then execute 'select count(*) from public.admin_members' into n; end if;
  perform set_config('empirex.adm_pre', n::text, true); end $$;

-- ======================== 0010_admin_rbac.sql (sha256:ee869ca3dc8e) ========================
-- EMPIRE X — 0010: لوحة الإدارة — الأدوار والصلاحيات (RBAC)، MFA، سجل تدقيق غير قابل للتعديل، تحديد المعدل، إعداد المالك الأول.
-- إضافي بالكامل: لا يحذف ولا يغيّر أي بيانات لاعبين. آمن للتكرار. الدوال الإدارية القديمة تبقى تعمل عبر مفتاح توافق (legacy_admin_flag).
-- يتطلب Supabase: auth.uid() و auth.jwt() (موجودتان افتراضيًا).

-- ===== الجداول
create table if not exists public.admin_roles(role text primary key, rank int not null unique, name_ar text not null, name_en text not null);
insert into public.admin_roles(role,rank,name_ar,name_en) values
 ('super_admin',100,'المالك','Super Admin'),('general_manager',90,'المدير العام','General Manager'),('operations_manager',70,'مدير التشغيل','Operations Manager'),
 ('content_manager',60,'مدير المحتوى والأحداث','Content Manager'),('finance_manager',59,'المدير المالي','Finance Manager'),('marketing_manager',50,'مدير التسويق','Marketing Manager'),
 ('customer_support',40,'خدمة العملاء','Customer Support'),('moderator',30,'المشرف','Moderator'),('analyst',20,'المحلل','Analyst'),('read_only',10,'مشاهدة فقط','Read Only')
on conflict (role) do update set rank=excluded.rank,name_ar=excluded.name_ar,name_en=excluded.name_en;

create table if not exists public.admin_permissions(perm text primary key, area text not null, action text not null, sensitive boolean not null default false, name_ar text not null);
insert into public.admin_permissions(perm,area,action,sensitive,name_ar) values
 ('dashboard.view','dashboard','view',false,'عرض لوحة المؤشرات'),
 ('players.view','players','view',false,'عرض اللاعبين'),('players.pii','players','view',true,'عرض البريد الإلكتروني'),('players.message','players','create',false,'مراسلة اللاعب'),
 ('players.reward','players','create',true,'منح هدية/مكافأة للاعب'),('players.warn','players','edit',false,'تحذير اللاعب'),('players.suspend','players','suspend',true,'إيقاف مؤقت'),
 ('players.ban','players','suspend',true,'حظر/رفع حظر'),('players.chat','players','suspend',false,'تقييد المحادثة'),('players.review','players','approve',false,'مراجعة الاشتباه بالغش'),
 ('players.note','players','create',false,'ملاحظات داخلية'),('players.balance','players','edit',true,'تصحيح الأرصدة'),('players.export','players','export',true,'تصدير بيانات اللاعبين'),
 ('servers.view','servers','view',false,'عرض السيرفرات'),('servers.create','servers','create',true,'إنشاء سيرفر'),('servers.edit','servers','edit',true,'تعديل سيرفر'),
 ('servers.maintenance','servers','suspend',true,'صيانة/فتح/إغلاق سيرفر'),('servers.notify','servers','publish',false,'إشعار لاعبي السيرفر'),
 ('countries.view','countries','view',false,'عرض الدول'),('countries.edit','countries','edit',false,'تعديل بيانات الدول'),
 ('events.view','events','view',false,'عرض الأحداث'),('events.create','events','create',false,'إنشاء حدث'),('events.edit','events','edit',false,'تعديل حدث'),
 ('events.publish','events','publish',true,'نشر/جدولة حدث'),('events.stop','events','suspend',false,'إيقاف/أرشفة حدث'),
 ('missions.view','missions','view',false,'عرض المهام'),('missions.create','missions','create',false,'إنشاء مهمة'),('missions.edit','missions','edit',false,'تعديل مهمة'),
 ('missions.publish','missions','publish',true,'نشر مهمة'),('missions.stop','missions','suspend',false,'إيقاف مهمة'),
 ('rewards.view','rewards','view',false,'عرض الجوائز'),('rewards.create','rewards','create',false,'إنشاء حملة جوائز'),('rewards.approve','rewards','approve',true,'اعتماد حملة جوائز'),
 ('rewards.distribute','rewards','publish',true,'إطلاق التوزيع'),('rewards.codes','rewards','create',true,'أكواد الهدايا'),
 ('economy.view','economy','view',false,'مراقبة الاقتصاد'),('economy.settings','economy','edit',true,'إعدادات الاقتصاد'),
 ('store.view','store','view',false,'عرض المتجر'),('store.edit','store','edit',false,'تعديل منتجات المتجر'),('store.publish','store','publish',true,'نشر عروض المتجر'),
 ('finance.view','finance','view',true,'عرض المالية'),('finance.refunds','finance','approve',true,'طلبات الاسترداد'),('finance.export','finance','export',true,'تصدير التقارير المالية'),
 ('notify.view','notify','view',false,'عرض الإشعارات'),('notify.send','notify','create',false,'إرسال إشعار لفئة محددة'),('notify.broadcast','notify','publish',true,'إشعار جميع اللاعبين'),
 ('support.view','support','view',false,'عرض التذاكر'),('support.reply','support','edit',false,'الرد على التذاكر'),('support.assign','support','approve',false,'إسناد التذاكر'),('support.manage','support','suspend',false,'إغلاق/تقارير الدعم'),
 ('analytics.view','analytics','view',false,'عرض التحليلات'),('analytics.export','analytics','export',false,'تصدير التحليلات'),
 ('game.view','game','view',false,'عرض حالة اللعبة'),('game.maintenance','game','suspend',true,'وضع الصيانة والتسجيل'),('game.flags','game','edit',true,'الخصائص (Feature Flags)'),
 ('audit.view','audit','view',false,'عرض سجل التدقيق'),('audit.export','audit','export',true,'تصدير سجل التدقيق'),
 ('team.view','team','view',false,'عرض فريق الإدارة'),('team.manage','team','manage',true,'إدارة الفريق والصلاحيات'),
 ('legacy.full','legacy','manage',true,'الدوال الإدارية القديمة')
on conflict (perm) do update set area=excluded.area,action=excluded.action,sensitive=excluded.sensitive,name_ar=excluded.name_ar;

create table if not exists public.admin_role_perms(role text references public.admin_roles(role) on delete cascade, perm text references public.admin_permissions(perm) on delete cascade, primary key(role,perm));
delete from public.admin_role_perms;  -- المصفوفة الافتراضية تُعاد بناؤها (لا تمس التخصيصات الفردية)
insert into public.admin_role_perms(role,perm) select 'super_admin',perm from public.admin_permissions;
insert into public.admin_role_perms(role,perm) select 'general_manager',perm from public.admin_permissions;
insert into public.admin_role_perms(role,perm) select r,p from (values
 ('operations_manager','dashboard.view'),('operations_manager','players.view'),('operations_manager','players.pii'),('operations_manager','players.message'),('operations_manager','players.warn'),
 ('operations_manager','players.suspend'),('operations_manager','players.ban'),('operations_manager','players.chat'),('operations_manager','players.review'),('operations_manager','players.note'),
 ('operations_manager','servers.view'),('operations_manager','servers.create'),('operations_manager','servers.edit'),('operations_manager','servers.maintenance'),('operations_manager','servers.notify'),
 ('operations_manager','countries.view'),('operations_manager','events.view'),('operations_manager','missions.view'),('operations_manager','rewards.view'),('operations_manager','economy.view'),
 ('operations_manager','support.view'),('operations_manager','support.reply'),('operations_manager','support.assign'),('operations_manager','support.manage'),
 ('operations_manager','notify.view'),('operations_manager','notify.send'),('operations_manager','analytics.view'),('operations_manager','game.view'),('operations_manager','game.maintenance'),
 ('operations_manager','audit.view'),('operations_manager','team.view'),
 ('content_manager','dashboard.view'),('content_manager','servers.view'),('content_manager','countries.view'),('content_manager','countries.edit'),
 ('content_manager','events.view'),('content_manager','events.create'),('content_manager','events.edit'),('content_manager','events.publish'),('content_manager','events.stop'),
 ('content_manager','missions.view'),('content_manager','missions.create'),('content_manager','missions.edit'),('content_manager','missions.publish'),('content_manager','missions.stop'),
 ('content_manager','rewards.view'),('content_manager','rewards.create'),('content_manager','notify.view'),('content_manager','notify.send'),('content_manager','analytics.view'),('content_manager','game.view'),
 ('finance_manager','dashboard.view'),('finance_manager','players.view'),('finance_manager','finance.view'),('finance_manager','finance.refunds'),('finance_manager','finance.export'),
 ('finance_manager','store.view'),('finance_manager','store.edit'),('finance_manager','store.publish'),('finance_manager','economy.view'),('finance_manager','rewards.view'),('finance_manager','rewards.approve'),
 ('finance_manager','analytics.view'),('finance_manager','analytics.export'),('finance_manager','audit.view'),
 ('marketing_manager','dashboard.view'),('marketing_manager','notify.view'),('marketing_manager','notify.send'),('marketing_manager','notify.broadcast'),('marketing_manager','rewards.view'),
 ('marketing_manager','rewards.create'),('marketing_manager','rewards.codes'),('marketing_manager','store.view'),('marketing_manager','events.view'),('marketing_manager','missions.view'),
 ('marketing_manager','analytics.view'),('marketing_manager','analytics.export'),
 ('customer_support','dashboard.view'),('customer_support','players.view'),('customer_support','players.pii'),('customer_support','players.message'),('customer_support','players.warn'),
 ('customer_support','players.note'),('customer_support','players.chat'),('customer_support','servers.view'),('customer_support','support.view'),('customer_support','support.reply'),('customer_support','support.assign'),
 ('moderator','dashboard.view'),('moderator','players.view'),('moderator','players.warn'),('moderator','players.chat'),('moderator','players.suspend'),('moderator','players.note'),
 ('moderator','players.review'),('moderator','support.view'),('moderator','support.reply'),('moderator','servers.view'),
 ('analyst','dashboard.view'),('analyst','analytics.view'),('analyst','analytics.export'),('analyst','economy.view'),('analyst','players.view'),('analyst','servers.view'),
 ('analyst','events.view'),('analyst','missions.view'),('analyst','rewards.view'),('analyst','finance.view'),('analyst','countries.view'),('analyst','store.view')
) v(r,p);
insert into public.admin_role_perms(role,perm) select 'read_only',perm from public.admin_permissions where action='view' and perm not in ('players.pii','finance.view','audit.view','team.view');

create table if not exists public.admin_members(
  user_id uuid primary key references public.profiles(id) on delete cascade,
  role text not null references public.admin_roles(role),
  active boolean not null default true,
  mfa_required boolean not null default true,
  invited_by uuid, suspended_reason text, last_seen_at timestamptz,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table if not exists public.admin_member_overrides(user_id uuid references public.admin_members(user_id) on delete cascade, perm text references public.admin_permissions(perm), allow boolean not null, set_by uuid, set_at timestamptz default now(), primary key(user_id,perm));
create table if not exists public.admin_invites(id uuid primary key default gen_random_uuid(), email text not null, role text not null references public.admin_roles(role), token_hash text not null unique,
  invited_by uuid not null, created_at timestamptz not null default now(), expires_at timestamptz not null, accepted_by uuid, accepted_at timestamptz, revoked_at timestamptz);
create table if not exists public.admin_audit(id bigserial primary key, at timestamptz not null default now(), actor uuid, actor_role text, action text not null,
  target_type text, target_id text, before jsonb, after jsonb, reason text, result text not null default 'ok', detail jsonb, ip text);
create index if not exists admin_audit_at_idx on public.admin_audit(at desc);
create index if not exists admin_audit_target_idx on public.admin_audit(target_type,target_id);
create table if not exists public.admin_access_log(id bigserial primary key, at timestamptz not null default now(), user_id uuid, event text not null, detail jsonb, ip text);
create table if not exists public.admin_rate(actor uuid, action text, win timestamptz, n int not null default 0, primary key(actor,action,win));

-- السجل غير قابل للتعديل أو الحذف (حتى للمسؤولين). مالك القاعدة فقط يستطيع تعطيل المشغّل عند ضرورة قانونية موثّقة.
create or replace function public.admin_audit_immutable() returns trigger language plpgsql set search_path=public, pg_temp as $$
begin raise exception 'AUDIT_IMMUTABLE'; end $$;
drop trigger if exists admin_audit_no_change on public.admin_audit;
create trigger admin_audit_no_change before update or delete on public.admin_audit for each row execute function public.admin_audit_immutable();
drop trigger if exists admin_audit_no_truncate on public.admin_audit;
create trigger admin_audit_no_truncate before truncate on public.admin_audit for each statement execute function public.admin_audit_immutable();

alter table public.admin_roles enable row level security; alter table public.admin_permissions enable row level security; alter table public.admin_role_perms enable row level security;
alter table public.admin_members enable row level security; alter table public.admin_member_overrides enable row level security; alter table public.admin_invites enable row level security;
alter table public.admin_audit enable row level security; alter table public.admin_access_log enable row level security; alter table public.admin_rate enable row level security;
revoke all on public.admin_roles, public.admin_permissions, public.admin_role_perms, public.admin_members, public.admin_member_overrides, public.admin_invites, public.admin_audit, public.admin_access_log, public.admin_rate from anon, authenticated;

insert into public.game_settings(key,value) values ('admin_require_mfa','1'),('legacy_admin_flag','1'),('admin_balance_max','50000'),('admin_rate_sensitive_hour','60')
on conflict (key) do nothing;

-- ===== النواة
create or replace function public._admin_ip() returns text language sql stable set search_path=public, pg_temp as $$
  select left(split_part(coalesce(nullif(current_setting('request.headers',true),'')::json->>'x-forwarded-for',''),',',1),64) $$;
create or replace function public._admin_aal() returns text language sql stable set search_path=public, pg_temp as $$
  select coalesce(nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'aal','aal1') $$;
-- السياق: عضو نشط غير محظور، وMFA (aal2) إن كان مطلوبًا. يُرجع null إن لم تتحقق الشروط.
create or replace function public._admin_member() returns public.admin_members language plpgsql stable security definer set search_path=public, pg_temp as $$
declare m public.admin_members; b boolean;
begin
  if auth.uid() is null then return null; end if;
  select * into m from public.admin_members where user_id=auth.uid() and active;
  if not found then return null; end if;
  select banned into b from public.profiles where id=auth.uid(); if coalesce(b,false) then return null; end if;
  if m.mfa_required and public.setting('admin_require_mfa')=1 and public._admin_aal()<>'aal2' then return null; end if;
  return m;
end $$;
create or replace function public._admin_perms(p_user uuid) returns text[] language sql stable security definer set search_path=public, pg_temp as $$
  select coalesce(array_agg(distinct perm order by perm),'{}') from (
    select rp.perm from public.admin_members m join public.admin_role_perms rp on rp.role=m.role where m.user_id=p_user and m.active
    union select o.perm from public.admin_member_overrides o join public.admin_members m on m.user_id=o.user_id where o.user_id=p_user and o.allow and m.active
    except select o.perm from public.admin_member_overrides o where o.user_id=p_user and not o.allow) x $$;
create or replace function public.admin_has(p_perm text) returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
declare m public.admin_members;
begin m:=public._admin_member(); if m.user_id is null then return false; end if; return p_perm = any(public._admin_perms(m.user_id)); end $$;
-- يرفع استثناء عند الرفض: ADMIN_ONLY (ليس مسؤولًا/موقوف) أو MFA_REQUIRED أو FORBIDDEN (لا يملك الصلاحية)
create or replace function public._admin_require(p_perm text) returns public.admin_members language plpgsql security definer set search_path=public, pg_temp as $$
declare m public.admin_members; raw public.admin_members;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into raw from public.admin_members where user_id=auth.uid();
  if not found or not raw.active then raise exception 'ADMIN_ONLY'; end if;
  m:=public._admin_member();
  if m.user_id is null then if raw.mfa_required and public.setting('admin_require_mfa')=1 and public._admin_aal()<>'aal2' then raise exception 'MFA_REQUIRED'; end if; raise exception 'ADMIN_ONLY'; end if;
  if not (p_perm = any(public._admin_perms(m.user_id))) then raise exception 'FORBIDDEN:%',p_perm; end if;
  update public.admin_members set last_seen_at=now() where user_id=m.user_id and (last_seen_at is null or last_seen_at<now()-interval '1 minute');
  return m;
end $$;
create or replace function public._admin_audit(p_action text,p_ttype text,p_tid text,p_before jsonb,p_after jsonb,p_reason text,p_result text default 'ok',p_detail jsonb default null) returns bigint
language plpgsql security definer set search_path=public, pg_temp as $$
declare i bigint; r text;
begin select role into r from public.admin_members where user_id=auth.uid();
  insert into public.admin_audit(actor,actor_role,action,target_type,target_id,before,after,reason,result,detail,ip)
  values(auth.uid(),r,p_action,p_ttype,p_tid,p_before,p_after,nullif(btrim(coalesce(p_reason,'')),''),p_result,p_detail,public._admin_ip()) returning id into i; return i; end $$;
create or replace function public._admin_rate(p_action text,p_max int,p_window interval default interval '1 hour') returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare w timestamptz:=date_bin(p_window,now(),'2000-01-01'::timestamptz); n int;
begin insert into public.admin_rate(actor,action,win,n) values(auth.uid(),p_action,w,1) on conflict(actor,action,win) do update set n=public.admin_rate.n+1 returning admin_rate.n into n;
  if n>p_max then raise exception 'RATE_LIMIT'; end if;
  delete from public.admin_rate where win<now()-interval '2 days' and actor=auth.uid(); end $$;
create or replace function public._admin_reason(p_reason text) returns text language plpgsql immutable set search_path=public, pg_temp as $$
begin if p_reason is null or char_length(btrim(p_reason))<3 then raise exception 'REASON_REQUIRED'; end if; return left(btrim(p_reason),500); end $$;
create or replace function public._admin_rank(p_user uuid) returns int language sql stable security definer set search_path=public, pg_temp as $$
  select coalesce((select r.rank from public.admin_members m join public.admin_roles r using(role) where m.user_id=p_user),0) $$;

-- التوافق: الدوال الإدارية القديمة (admin_*) تبقى تعمل لمن يملك legacy.full، أو لعلامة is_admin القديمة ما دام legacy_admin_flag=1
create or replace function public.admin_guard() returns void language plpgsql stable security definer set search_path=public, pg_temp as $$
begin
  if public.admin_has('legacy.full') then return; end if;
  if public.setting('legacy_admin_flag')=1 and public.is_admin() then return; end if;
  raise exception 'FORBIDDEN';
end $$;

-- ===== الجلسة (لا ترفع استثناء؛ تسجل محاولات الدخول المرفوضة)
create or replace function public.admin_session() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare raw public.admin_members; m public.admin_members; ev text; recent int;
begin
  if auth.uid() is null then return jsonb_build_object('ok',false,'reason','AUTH_REQUIRED'); end if;
  select * into raw from public.admin_members where user_id=auth.uid();
  m:=public._admin_member();
  ev:=case when raw.user_id is null then 'not_admin' when not raw.active then 'suspended' when m.user_id is null and raw.mfa_required and public.setting('admin_require_mfa')=1 and public._admin_aal()<>'aal2' then 'mfa_required' when m.user_id is null then 'denied' else 'granted' end;
  select count(*) into recent from public.admin_access_log where user_id=auth.uid() and event=ev and at>now()-interval '10 minutes';
  if recent<20 then insert into public.admin_access_log(user_id,event,detail,ip) values(auth.uid(),ev,jsonb_build_object('aal',public._admin_aal()),public._admin_ip()); end if;
  if ev<>'granted' then return jsonb_build_object('ok',false,'reason',upper(ev),'mfa_enrolled_hint',ev='mfa_required'); end if;
  update public.admin_members set last_seen_at=now() where user_id=m.user_id;
  return jsonb_build_object('ok',true,'user',m.user_id,'role',m.role,'rank',public._admin_rank(m.user_id),
    'role_ar',(select name_ar from public.admin_roles where role=m.role),'role_en',(select name_en from public.admin_roles where role=m.role),
    'name',(select display_name from public.profiles where id=m.user_id),'perms',to_jsonb(public._admin_perms(m.user_id)),
    'mfa',jsonb_build_object('required',m.mfa_required and public.setting('admin_require_mfa')=1,'aal',public._admin_aal()),
    'legacy_flag',public.setting('legacy_admin_flag')=1);
end $$;

-- ===== الفريق
create or replace function public.admin_team() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('team.view');
  return jsonb_build_object(
   'members',(select coalesce(jsonb_agg(jsonb_build_object('user_id',m.user_id,'name',p.display_name,'public_id',p.public_id,'role',m.role,'rank',r.rank,'active',m.active,'mfa_required',m.mfa_required,
      'last_seen_at',m.last_seen_at,'created_at',m.created_at,'suspended_reason',m.suspended_reason,
      'overrides',(select coalesce(jsonb_object_agg(o.perm,o.allow),'{}') from public.admin_member_overrides o where o.user_id=m.user_id)) order by r.rank desc, m.created_at),'[]')
      from public.admin_members m join public.admin_roles r using(role) left join public.profiles p on p.id=m.user_id),
   'roles',(select jsonb_agg(jsonb_build_object('role',role,'rank',rank,'name_ar',name_ar,'name_en',name_en,'perms',(select coalesce(jsonb_agg(perm order by perm),'[]') from public.admin_role_perms rp where rp.role=r.role)) order by rank desc) from public.admin_roles r),
   'permissions',(select jsonb_agg(jsonb_build_object('perm',perm,'area',area,'action',action,'sensitive',sensitive,'name_ar',name_ar) order by area,perm) from public.admin_permissions),
   'invites',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'email',email,'role',role,'expires_at',expires_at,'accepted_at',accepted_at,'revoked_at',revoked_at) order by created_at desc),'[]') from public.admin_invites where created_at>now()-interval '30 days'));
end $$;
create or replace function public.admin_invite(p_email text,p_role text,p_hours int default 72) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare me public.admin_members; tok text; i uuid; em text:=lower(btrim(coalesce(p_email,'')));
begin me:=public._admin_require('team.manage'); perform public._admin_rate('invite',20);
  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'BAD_EMAIL'; end if;
  if (select rank from public.admin_roles where role=p_role) is null then raise exception 'BAD_ROLE'; end if;
  if (select rank from public.admin_roles where role=p_role)>=public._admin_rank(me.user_id) then raise exception 'ESCALATION'; end if;
  if p_hours not between 1 and 168 then raise exception 'OUT_OF_RANGE'; end if;
  tok:=replace(gen_random_uuid()::text||gen_random_uuid()::text,'-','');
  insert into public.admin_invites(email,role,token_hash,invited_by,expires_at) values(em,p_role,encode(sha256(convert_to(tok,'UTF8')),'hex'),me.user_id,now()+make_interval(hours=>p_hours)) returning id into i;
  perform public._admin_audit('team.invite','invite',i::text,null,jsonb_build_object('email',em,'role',p_role,'hours',p_hours),null);
  return jsonb_build_object('id',i,'token',tok,'expires_in_hours',p_hours);  -- الرمز يظهر مرة واحدة فقط ولا يُخزَّن إلا مُجزّأً
end $$;
create or replace function public.admin_accept_invite(p_token text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare inv public.admin_invites; em text;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into inv from public.admin_invites where token_hash=encode(sha256(convert_to(coalesce(p_token,''),'UTF8')),'hex') for update;
  if not found or inv.revoked_at is not null or inv.accepted_at is not null or inv.expires_at<now() then raise exception 'BAD_INVITE'; end if;
  select lower(email) into em from auth.users where id=auth.uid();
  if em is distinct from inv.email then raise exception 'INVITE_EMAIL_MISMATCH'; end if;
  if exists(select 1 from public.admin_members where user_id=auth.uid()) then raise exception 'ALREADY_MEMBER'; end if;
  insert into public.admin_members(user_id,role,active,mfa_required,invited_by) values(auth.uid(),inv.role,true,true,inv.invited_by);
  update public.admin_invites set accepted_by=auth.uid(),accepted_at=now() where id=inv.id;
  insert into public.admin_audit(actor,actor_role,action,target_type,target_id,after,result,ip) values(auth.uid(),inv.role,'team.accept_invite','member',auth.uid()::text,jsonb_build_object('role',inv.role,'invite',inv.id),'ok',public._admin_ip());
  return jsonb_build_object('ok',true,'role',inv.role);
end $$;
create or replace function public.admin_revoke_invite(p_invite uuid) returns void language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('team.manage');
  update public.admin_invites set revoked_at=now() where id=p_invite and accepted_at is null and revoked_at is null;
  perform public._admin_audit('team.revoke_invite','invite',p_invite::text,null,null,null); end $$;
-- تغيير الدور/الإيقاف: لا تعديل للنفس، ولا لمن رتبته مساوية أو أعلى، ولا منح دور مساوٍ أو أعلى
create or replace function public.admin_set_member(p_user uuid,p_role text,p_active boolean,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare me public.admin_members; t public.admin_members; myr int; rs text:=public._admin_reason(p_reason);
begin me:=public._admin_require('team.manage'); perform public._admin_rate('set_member',60);
  if p_user=me.user_id then raise exception 'SELF_CHANGE'; end if;
  select * into t from public.admin_members where user_id=p_user for update; if not found then raise exception 'NOT_MEMBER'; end if;
  myr:=public._admin_rank(me.user_id);
  if public._admin_rank(p_user)>=myr then raise exception 'ESCALATION'; end if;
  if p_role is not null and coalesce((select rank from public.admin_roles where role=p_role),1000)>=myr then raise exception 'ESCALATION'; end if;
  update public.admin_members set role=coalesce(p_role,role),active=coalesce(p_active,active),suspended_reason=case when p_active is false then rs when p_active then null else suspended_reason end,updated_at=now() where user_id=p_user;
  perform public._admin_audit('team.set_member','member',p_user::text,jsonb_build_object('role',t.role,'active',t.active),jsonb_build_object('role',coalesce(p_role,t.role),'active',coalesce(p_active,t.active)),rs);
end $$;
-- تخصيص صلاحية فردية: لا يمنح المسؤول إلا ما يملكه هو
create or replace function public.admin_set_override(p_user uuid,p_perm text,p_allow boolean,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare me public.admin_members; rs text:=public._admin_reason(p_reason); old boolean;
begin me:=public._admin_require('team.manage');
  if p_user=me.user_id then raise exception 'SELF_CHANGE'; end if;
  if not exists(select 1 from public.admin_members where user_id=p_user) then raise exception 'NOT_MEMBER'; end if;
  if public._admin_rank(p_user)>=public._admin_rank(me.user_id) then raise exception 'ESCALATION'; end if;
  if not exists(select 1 from public.admin_permissions where perm=p_perm) then raise exception 'BAD_PERM'; end if;
  if p_allow and not (p_perm = any(public._admin_perms(me.user_id))) then raise exception 'ESCALATION'; end if;
  if p_perm in ('team.manage','legacy.full') and p_allow then raise exception 'ESCALATION'; end if;
  select allow into old from public.admin_member_overrides where user_id=p_user and perm=p_perm;
  if p_allow is null then delete from public.admin_member_overrides where user_id=p_user and perm=p_perm;
  else insert into public.admin_member_overrides(user_id,perm,allow,set_by) values(p_user,p_perm,p_allow,me.user_id) on conflict(user_id,perm) do update set allow=excluded.allow,set_by=excluded.set_by,set_at=now(); end if;
  perform public._admin_audit('team.override','member',p_user::text,jsonb_build_object(p_perm,old),jsonb_build_object(p_perm,p_allow),rs);
end $$;

-- ===== المالك الأول: يُنفَّذ فقط من SQL Editor (مالك القاعدة) — غير متاح لأي مستخدم عبر الواجهة أو API
create or replace function public.admin_bootstrap_owner(p_email text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare u uuid; em text:=lower(btrim(coalesce(p_email,'')));
begin
  if exists(select 1 from public.admin_members where role='super_admin' and active) then raise exception 'OWNER_EXISTS'; end if;
  select id into u from auth.users where lower(email)=em; if u is null then raise exception 'NO_SUCH_USER'; end if;
  if not exists(select 1 from public.profiles where id=u) then raise exception 'NO_PROFILE'; end if;
  insert into public.admin_members(user_id,role,active,mfa_required) values(u,'super_admin',true,true) on conflict(user_id) do update set role='super_admin',active=true,mfa_required=true,updated_at=now();
  insert into public.admin_audit(actor,actor_role,action,target_type,target_id,after,reason,result) values(null,'system','team.bootstrap_owner','member',u::text,jsonb_build_object('role','super_admin'),'first owner via SQL Editor','ok');
  return jsonb_build_object('ok',true,'user',u,'role','super_admin','mfa_required',true);
end $$;

-- ===== سجل التدقيق (عرض فقط)
create or replace function public.admin_audit_list(p_action text default null,p_actor uuid default null,p_target text default null,p_limit int default 100,p_before bigint default null) returns jsonb
language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('audit.view');
  return (select coalesce(jsonb_agg(x order by x.id desc),'[]') from (
    select a.id,a.at,a.actor,p.display_name actor_name,a.actor_role,a.action,a.target_type,a.target_id,a.before,a.after,a.reason,a.result,a.detail
    from public.admin_audit a left join public.profiles p on p.id=a.actor
    where (p_action is null or a.action like p_action||'%') and (p_actor is null or a.actor=p_actor) and (p_target is null or a.target_id=p_target) and (p_before is null or a.id<p_before)
    order by a.id desc limit least(greatest(coalesce(p_limit,100),1),500)) x);
end $$;
create or replace function public.admin_access_list(p_limit int default 100) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('audit.view');
  return (select coalesce(jsonb_agg(x order by x.id desc),'[]') from (select l.id,l.at,l.user_id,p.display_name,l.event,l.detail from public.admin_access_log l left join public.profiles p on p.id=l.user_id order by l.id desc limit least(greatest(p_limit,1),500)) x);
end $$;

-- ===== الصلاحيات
revoke execute on all functions in schema public from public, anon;
revoke execute on function public._admin_member(), public._admin_perms(uuid), public._admin_require(text), public._admin_audit(text,text,text,jsonb,jsonb,text,text,jsonb),
  public._admin_rate(text,int,interval), public._admin_reason(text), public._admin_rank(uuid), public._admin_ip(), public._admin_aal(), public.admin_audit_immutable(), public.admin_bootstrap_owner(text) from authenticated;
grant execute on function public.admin_session(), public.admin_has(text), public.admin_team(), public.admin_invite(text,text,int), public.admin_accept_invite(text), public.admin_revoke_invite(uuid),
  public.admin_set_member(uuid,text,boolean,text), public.admin_set_override(uuid,text,boolean,text), public.admin_audit_list(text,uuid,text,int,bigint), public.admin_access_list(int) to authenticated;
grant execute on all functions in schema public to service_role;

-- ======================== 0011_admin_ops.sql (sha256:58722335203f) ========================
-- EMPIRE X — 0011: عمليات الإدارة على اللاعبين والسيرفرات + تتبع النشاط والجلسات + الإشعارات. إضافي وآمن للتكرار.

-- ===== أعمدة إضافية (لا تغيّر بيانات موجودة)
alter table public.profiles add column if not exists warnings int not null default 0;
alter table public.profiles add column if not exists suspended_until timestamptz;
alter table public.servers add column if not exists opens_at timestamptz;
alter table public.servers add column if not exists note text;
alter table public.servers drop constraint if exists servers_status_check;
alter table public.servers add constraint servers_status_check check (status in ('open','closed','maintenance','scheduled'));

-- ===== تتبع النشاط والجلسات (يُحدَّث من مشغّل على حفظ التقدم؛ لا يمكن أن يُفشل الحفظ)
create table if not exists public.player_activity(user_id uuid not null, server_id uuid not null, day date not null, saves int not null default 0, first_at timestamptz not null default now(), last_at timestamptz not null default now(), primary key(user_id,server_id,day));
create table if not exists public.player_sessions(id bigserial primary key, user_id uuid not null, server_id uuid not null, started_at timestamptz not null default now(), last_at timestamptz not null default now(), saves int not null default 1);
create index if not exists player_sessions_user_idx on public.player_sessions(user_id,last_at desc);
create index if not exists player_activity_day_idx on public.player_activity(day);
alter table public.player_activity enable row level security; alter table public.player_sessions enable row level security;
revoke all on public.player_activity, public.player_sessions from anon, authenticated;
create or replace function public._track_activity() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
declare s public.player_sessions;
begin
  begin
    if tg_op='UPDATE' and new.last_saved is not distinct from old.last_saved then return new; end if;
    insert into public.player_activity(user_id,server_id,day,saves) values(new.user_id,new.server_id,(now() at time zone 'utc')::date,1)
      on conflict(user_id,server_id,day) do update set saves=public.player_activity.saves+1,last_at=now();
    select * into s from public.player_sessions where user_id=new.user_id and server_id=new.server_id order by last_at desc limit 1;
    if found and s.last_at>now()-interval '30 minutes' then update public.player_sessions set last_at=now(),saves=saves+1 where id=s.id;
    else insert into public.player_sessions(user_id,server_id) values(new.user_id,new.server_id); end if;
  exception when others then null;  -- التتبع لا يُفشل حفظ اللاعب أبدًا
  end;
  return new;
end $$;
drop trigger if exists track_activity on public.server_players;
create trigger track_activity after insert or update of last_saved on public.server_players for each row execute function public._track_activity();

-- ===== ملاحظات داخلية (إضافة فقط)
create table if not exists public.admin_notes(id bigserial primary key, user_id uuid not null, author uuid not null, body text not null, created_at timestamptz not null default now());
alter table public.admin_notes enable row level security; revoke all on public.admin_notes from anon, authenticated;
drop trigger if exists admin_notes_no_change on public.admin_notes;
create trigger admin_notes_no_change before update or delete on public.admin_notes for each row execute function public.admin_audit_immutable();

-- ===== الإشعارات
create table if not exists public.notifications(id bigserial primary key, target text not null check (target in ('player','server','country','all','segment')),
  user_id uuid, server_id uuid, country_id text, segment jsonb, kind text not null check (kind in ('system','maintenance','update','event','mission','reward','warning','message','marketing')),
  title text not null, body text not null, created_by uuid, created_at timestamptz not null default now(), scheduled_at timestamptz not null default now(), expires_at timestamptz,
  canceled_at timestamptz, canceled_by uuid, ref_type text, ref_id text);
create index if not exists notifications_user_idx on public.notifications(user_id) where user_id is not null;
create index if not exists notifications_sched_idx on public.notifications(scheduled_at desc);
create table if not exists public.notification_reads(notification_id bigint references public.notifications(id) on delete cascade, user_id uuid not null, read_at timestamptz not null default now(), primary key(notification_id,user_id));
create table if not exists public.player_prefs(user_id uuid primary key, marketing boolean not null default false, updated_at timestamptz not null default now());
alter table public.notifications enable row level security; alter table public.notification_reads enable row level security; alter table public.player_prefs enable row level security;
revoke all on public.notifications, public.notification_reads, public.player_prefs from anon, authenticated;
insert into public.game_settings(key,value) values ('notify_marketing_weekly','2'),('notify_player_daily','10') on conflict (key) do nothing;

-- إشعار داخلي (بدون فحص صلاحيات) تستخدمه الدوال الإدارية بعد التحقق
create or replace function public._notify(p_target text,p_user uuid,p_server uuid,p_country text,p_segment jsonb,p_kind text,p_title text,p_body text,p_sched timestamptz,p_expires timestamptz,p_ref_type text,p_ref_id text) returns bigint
language plpgsql security definer set search_path=public, pg_temp as $$
declare i bigint;
begin
  if char_length(btrim(coalesce(p_title,'')))<2 or char_length(p_title)>120 or char_length(btrim(coalesce(p_body,'')))<2 or char_length(p_body)>2000 then raise exception 'BAD_TEXT'; end if;
  insert into public.notifications(target,user_id,server_id,country_id,segment,kind,title,body,created_by,scheduled_at,expires_at,ref_type,ref_id)
  values(p_target,p_user,p_server,p_country,p_segment,p_kind,btrim(p_title),btrim(p_body),auth.uid(),coalesce(p_sched,now()),p_expires,p_ref_type,p_ref_id) returning id into i;
  return i;
end $$;

-- إشعارات اللاعب (تحترم موافقته على التسويق)
create or replace function public.my_notifications(p_server uuid default null,p_limit int default 30) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare mk boolean;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select marketing into mk from public.player_prefs where user_id=auth.uid();
  return (select coalesce(jsonb_agg(x order by x.at desc),'[]') from (
    select n.id,n.kind,n.title,n.body,n.scheduled_at at,n.ref_type,n.ref_id,exists(select 1 from public.notification_reads r where r.notification_id=n.id and r.user_id=auth.uid()) read
    from public.notifications n
    where n.canceled_at is null and n.scheduled_at<=now() and (n.expires_at is null or n.expires_at>now())
      and (n.kind<>'marketing' or coalesce(mk,false))
      and ( (n.target='player' and n.user_id=auth.uid())
         or n.target='all'
         or (n.target='server' and exists(select 1 from public.server_players sp where sp.user_id=auth.uid() and sp.server_id=n.server_id))
         or (n.target='country' and exists(select 1 from public.server_players sp where sp.user_id=auth.uid() and sp.country_id=n.country_id and (n.server_id is null or sp.server_id=n.server_id))) )
    order by n.scheduled_at desc limit least(greatest(coalesce(p_limit,30),1),100)) x);
end $$;
create or replace function public.mark_notifications_read(p_ids bigint[]) returns void language plpgsql security definer set search_path=public, pg_temp as $$
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  insert into public.notification_reads(notification_id,user_id) select unnest(p_ids[1:200]),auth.uid() on conflict do nothing; end $$;
create or replace function public.set_notification_prefs(p_marketing boolean) returns void language plpgsql security definer set search_path=public, pg_temp as $$
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  insert into public.player_prefs(user_id,marketing) values(auth.uid(),coalesce(p_marketing,false)) on conflict(user_id) do update set marketing=excluded.marketing,updated_at=now(); end $$;
-- رفع الإيقاف المؤقت المنتهي (يستدعيه العميل عند الدخول، والإدارة عند العرض)
create or replace function public.player_lift_suspension() returns boolean language plpgsql security definer set search_path=public, pg_temp as $$
declare n int;
begin if auth.uid() is null then return false; end if;
  update public.profiles set banned=false,ban_reason=null,suspended_until=null where id=auth.uid() and banned and suspended_until is not null and suspended_until<=now(); get diagnostics n=row_count; return n>0; end $$;
create or replace function public._lift_expired_suspensions() returns int language plpgsql security definer set search_path=public, pg_temp as $$
declare n int; begin update public.profiles set banned=false,ban_reason=null,suspended_until=null where banned and suspended_until is not null and suspended_until<=now(); get diagnostics n=row_count; return n; end $$;

-- ===== إجراءات اللاعبين
-- حماية الفريق: لا إجراء عقابي على مسؤول رتبته مساوية أو أعلى
create or replace function public._admin_target_ok(p_user uuid) returns void language plpgsql stable security definer set search_path=public, pg_temp as $$
begin if p_user=auth.uid() then raise exception 'SELF_ACTION'; end if;
  if public._admin_rank(p_user)>0 and public._admin_rank(p_user)>=public._admin_rank(auth.uid()) then raise exception 'ESCALATION'; end if;
  if not exists(select 1 from public.profiles where id=p_user) then raise exception 'NO_PLAYER'; end if; end $$;

create or replace function public.admin_message_player(p_user uuid,p_title text,p_body text,p_server uuid default null) returns bigint language plpgsql security definer set search_path=public, pg_temp as $$
declare i bigint;
begin perform public._admin_require('players.message'); perform public._admin_rate('message',200);
  if not exists(select 1 from public.profiles where id=p_user) then raise exception 'NO_PLAYER'; end if;
  if (select count(*) from public.notifications where user_id=p_user and created_at>now()-interval '1 day')>=public.setting('notify_player_daily') then raise exception 'PLAYER_NOTIFY_LIMIT'; end if;
  i:=public._notify('player',p_user,p_server,null,null,'message',p_title,p_body,null,null,null,null);
  perform public._admin_audit('player.message','player',p_user::text,null,jsonb_build_object('notification',i,'title',p_title),null); return i; end $$;
create or replace function public.admin_warn_player(p_user uuid,p_reason text,p_message text) returns int language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason); w int;
begin perform public._admin_require('players.warn'); perform public._admin_target_ok(p_user);
  update public.profiles set warnings=warnings+1 where id=p_user returning warnings into w;
  perform public._notify('player',p_user,null,null,null,'warning','⚠️ تحذير من الإدارة',coalesce(nullif(btrim(p_message),''),rs),null,null,null,null);
  perform public._admin_audit('player.warn','player',p_user::text,jsonb_build_object('warnings',w-1),jsonb_build_object('warnings',w),rs); return w; end $$;
create or replace function public.admin_suspend_player(p_user uuid,p_hours int,p_reason text) returns timestamptz language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason); p public.profiles; u timestamptz;
begin perform public._admin_require('players.suspend'); perform public._admin_target_ok(p_user); perform public._admin_rate('suspend',public.setting('admin_rate_sensitive_hour')::int);
  if p_hours not between 1 and 720 then raise exception 'OUT_OF_RANGE'; end if;
  select * into p from public.profiles where id=p_user for update; if p.banned and p.suspended_until is null then raise exception 'ALREADY_BANNED'; end if;
  u:=now()+make_interval(hours=>p_hours);
  update public.profiles set banned=true,ban_reason=rs,suspended_until=u where id=p_user;
  perform public._admin_audit('player.suspend','player',p_user::text,jsonb_build_object('banned',p.banned,'until',p.suspended_until),jsonb_build_object('banned',true,'until',u),rs); return u; end $$;
create or replace function public.admin_ban_player(p_user uuid,p_ban boolean,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason); p public.profiles;
begin perform public._admin_require('players.ban'); perform public._admin_target_ok(p_user); perform public._admin_rate('ban',public.setting('admin_rate_sensitive_hour')::int);
  select * into p from public.profiles where id=p_user for update;
  update public.profiles set banned=p_ban,ban_reason=case when p_ban then rs else null end,suspended_until=null where id=p_user;
  perform public._admin_audit(case when p_ban then 'player.ban' else 'player.unban' end,'player',p_user::text,jsonb_build_object('banned',p.banned,'until',p.suspended_until),jsonb_build_object('banned',p_ban),rs); end $$;
create or replace function public.admin_chat_restrict(p_user uuid,p_kind text,p_minutes int,p_reason text) returns bigint language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason); i bigint;
begin perform public._admin_require('players.chat'); perform public._admin_target_ok(p_user);
  if p_kind not in ('mute','ban') then raise exception 'BAD_VALUE'; end if; if p_minutes not between 5 and 525600 then raise exception 'OUT_OF_RANGE'; end if;
  insert into public.chat_sanctions(user_id,kind,until,reason,by) values(p_user,p_kind,now()+make_interval(mins=>p_minutes),rs,auth.uid()) returning id into i;
  perform public._admin_audit('player.chat_restrict','player',p_user::text,null,jsonb_build_object('kind',p_kind,'minutes',p_minutes,'sanction',i),rs); return i; end $$;
create or replace function public.admin_chat_lift(p_user uuid,p_reason text) returns int language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason); n int;
begin perform public._admin_require('players.chat');
  update public.chat_sanctions set until=now() where user_id=p_user and until>now(); get diagnostics n=row_count;
  perform public._admin_audit('player.chat_lift','player',p_user::text,jsonb_build_object('active',n),jsonb_build_object('active',0),rs); return n; end $$;
create or replace function public.admin_review_flag(p_user uuid,p_server uuid,p_decision text,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason); r public.server_players;
begin perform public._admin_require('players.review');
  select * into r from public.server_players where user_id=p_user and server_id=p_server for update; if not found then raise exception 'NOT_JOINED'; end if;
  if p_decision='clear' then update public.server_players set flagged=false,violations=0 where id=r.id;
  elsif p_decision='keep' then update public.server_players set flagged=true where id=r.id;
  else raise exception 'BAD_VALUE'; end if;
  perform public._admin_audit('player.review_flag','player',p_user::text,jsonb_build_object('server',p_server,'flagged',r.flagged,'violations',r.violations),
    jsonb_build_object('server',p_server,'flagged',p_decision='keep','violations',case when p_decision='clear' then 0 else r.violations end),rs); end $$;
create or replace function public.admin_add_note(p_user uuid,p_body text) returns bigint language plpgsql security definer set search_path=public, pg_temp as $$
declare i bigint;
begin perform public._admin_require('players.note');
  if char_length(btrim(coalesce(p_body,''))) not between 2 and 2000 then raise exception 'BAD_TEXT'; end if;
  insert into public.admin_notes(user_id,author,body) values(p_user,auth.uid(),btrim(p_body)) returning id into i;
  perform public._admin_audit('player.note','player',p_user::text,null,jsonb_build_object('note',i),null); return i; end $$;
-- تصحيح الأرصدة من الخادم: سبب إلزامي، حد أقصى، معرّف عملية (لا تكرار)، قيمة قبل/بعد، يرفع إصدار الحفظ (يعيد عميل اللاعب التحميل)
create or replace function public.admin_adjust_resources(p_user uuid,p_server uuid,p_resource text,p_delta numeric,p_reason text,p_op text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason); r public.server_players; ex public.econ_ledger; oldv numeric; newv numeric; me public.admin_members; res jsonb;
begin me:=public._admin_require('players.balance'); perform public._admin_target_ok(p_user);
  if p_op is null or p_op !~ '^[A-Za-z0-9_:.-]{8,64}$' then raise exception 'BAD_OP'; end if;
  select * into ex from public.econ_ledger where user_id=p_user and op_id='adm:'||p_op; if found then return ex.result||jsonb_build_object('duplicate',true); end if;
  if p_resource not in ('gold','food','wood','stone','iron','oil','power','water','fuel','meds','rp','diamonds') then raise exception 'BAD_RESOURCE'; end if;
  if p_delta is null or p_delta=0 or abs(p_delta)>public.setting('admin_balance_max') and me.role<>'super_admin' then raise exception 'OUT_OF_RANGE'; end if;
  if abs(p_delta)>public.setting('admin_balance_max')*20 then raise exception 'OUT_OF_RANGE'; end if;
  perform public._admin_rate('balance',public.setting('admin_rate_sensitive_hour')::int);
  select * into r from public.server_players where user_id=p_user and server_id=p_server for update; if not found then raise exception 'NOT_JOINED'; end if;
  if p_resource='diamonds' then oldv:=r.diamonds; newv:=greatest(0,oldv+p_delta); update public.server_players set diamonds=newv::int where id=r.id;
  else
    if r.state is null or jsonb_typeof(r.state->'res')<>'object' then raise exception 'NO_STATE'; end if;
    oldv:=coalesce((r.state->'res'->>p_resource)::numeric,0); newv:=greatest(0,oldv+p_delta);
    update public.server_players set state=jsonb_set(state,array['res',p_resource],to_jsonb(newv),true),state_version=state_version+1 where id=r.id;
  end if;
  res:=jsonb_build_object('resource',p_resource,'before',oldv,'after',newv,'delta',newv-oldv);
  insert into public.econ_ledger(user_id,server_id,op_id,kind,detail,result) values(p_user,p_server,'adm:'||p_op,'admin_adjust',res||jsonb_build_object('by',auth.uid(),'reason',rs),res);
  perform public._admin_audit('player.adjust_balance','player',p_user::text,jsonb_build_object('server',p_server,p_resource,oldv),jsonb_build_object('server',p_server,p_resource,newv),rs);
  perform public._notify('player',p_user,p_server,null,null,'system','تصحيح رصيد من الإدارة',format('تم تعديل %s بمقدار %s. السبب: %s',p_resource,newv-oldv,rs),null,null,'adjust',p_op);
  return res;
end $$;

-- ===== السيرفرات
create or replace function public._apply_server_schedule() returns int language plpgsql security definer set search_path=public, pg_temp as $$
declare n int; begin update public.servers set status='open' where status='scheduled' and opens_at is not null and opens_at<=now(); get diagnostics n=row_count; return n; end $$;
create or replace function public.admin_server_save(p_id uuid,p_name text,p_max int,p_private boolean,p_code text,p_status text,p_opens_at timestamptz,p_reason text) returns uuid
language plpgsql security definer set search_path=public, pg_temp as $$
declare s public.servers; i uuid; n int; nm text:=btrim(coalesce(p_name,'')); rs text;
begin
  if p_status is not null and p_status not in ('open','closed','maintenance','scheduled') then raise exception 'BAD_VALUE'; end if;
  if p_max is not null and p_max not between 1 and 174 then raise exception 'BAD_CAPACITY'; end if;
  if p_status='scheduled' and (p_opens_at is null or p_opens_at<=now()) then raise exception 'BAD_DATE'; end if;
  if p_private and char_length(coalesce(p_code,''))<4 and p_id is null then raise exception 'BAD_CODE'; end if;
  if p_id is null then
    perform public._admin_require('servers.create'); rs:=public._admin_reason(p_reason);
    if char_length(nm) not between 2 and 60 then raise exception 'BAD_NAME'; end if;
    insert into public.servers(name,max_players,is_private,join_code,status,opens_at) values(nm,coalesce(p_max,174),coalesce(p_private,false),case when p_private then p_code end,coalesce(p_status,'open'),p_opens_at) returning id into i;
    perform public._admin_audit('server.create','server',i::text,null,jsonb_build_object('name',nm,'max',coalesce(p_max,174),'private',coalesce(p_private,false),'status',coalesce(p_status,'open'),'opens_at',p_opens_at),rs);
    return i;
  end if;
  select * into s from public.servers where id=p_id for update; if not found then raise exception 'NO_SERVER'; end if;
  if p_status is distinct from null and p_status<>s.status then perform public._admin_require('servers.maintenance'); else perform public._admin_require('servers.edit'); end if;
  rs:=public._admin_reason(p_reason);
  if p_name is not null and char_length(nm) not between 2 and 60 then raise exception 'BAD_NAME'; end if;
  select count(*) into n from public.server_players where server_id=p_id; if p_max is not null and p_max<n then raise exception 'CAPACITY_BELOW_PLAYERS'; end if;
  update public.servers set name=coalesce(nullif(nm,''),name),max_players=coalesce(p_max,max_players),is_private=coalesce(p_private,is_private),
    join_code=case when coalesce(p_private,is_private) then coalesce(nullif(p_code,''),join_code) else null end,status=coalesce(p_status,status),opens_at=case when p_status='scheduled' or p_opens_at is not null then p_opens_at else opens_at end where id=p_id;
  perform public._admin_audit('server.edit','server',p_id::text,jsonb_build_object('name',s.name,'max',s.max_players,'private',s.is_private,'status',s.status,'opens_at',s.opens_at),
    (select jsonb_build_object('name',name,'max',max_players,'private',is_private,'status',status,'opens_at',opens_at) from public.servers where id=p_id),rs);
  return p_id;
end $$;
create or replace function public.admin_server_notify(p_server uuid,p_kind text,p_title text,p_body text,p_sched timestamptz default null) returns bigint language plpgsql security definer set search_path=public, pg_temp as $$
declare i bigint;
begin if not (public.admin_has('servers.notify') or public.admin_has('notify.send')) then perform public._admin_require('servers.notify'); end if;
  perform public._admin_require('dashboard.view'); perform public._admin_rate('notify',60);
  if p_kind not in ('system','maintenance','update','event','mission','reward') then raise exception 'BAD_VALUE'; end if;
  if not exists(select 1 from public.servers where id=p_server) then raise exception 'NO_SERVER'; end if;
  i:=public._notify('server',null,p_server,null,null,p_kind,p_title,p_body,p_sched,null,null,null);
  perform public._admin_audit('server.notify','server',p_server::text,null,jsonb_build_object('notification',i,'kind',p_kind,'title',p_title),null); return i; end $$;

-- ===== الإشعارات من الإدارة (عام/دولة/مجموعة) + الإلغاء + السجل
create or replace function public.admin_notify(p_target text,p_user uuid,p_server uuid,p_country text,p_kind text,p_title text,p_body text,p_sched timestamptz default null,p_expires timestamptz default null) returns bigint
language plpgsql security definer set search_path=public, pg_temp as $$
declare i bigint; recent int;
begin
  if p_target='all' then perform public._admin_require('notify.broadcast'); else perform public._admin_require('notify.send'); end if;
  perform public._admin_rate('notify',60);
  if p_target not in ('player','server','country','all') then raise exception 'BAD_VALUE'; end if;
  if p_kind not in ('system','maintenance','update','event','mission','reward','message','marketing') then raise exception 'BAD_VALUE'; end if;
  if p_target='player' and p_user is null or p_target='server' and p_server is null or p_target='country' and (p_country is null or p_country !~ '^[a-z]{2}$') then raise exception 'BAD_TARGET'; end if;
  if p_sched is not null and p_sched>now()+interval '90 days' then raise exception 'BAD_DATE'; end if;
  if p_kind='marketing' then
    select count(*) into recent from public.notifications where kind='marketing' and canceled_at is null and scheduled_at>coalesce(p_sched,now())-interval '7 days';
    if recent>=public.setting('notify_marketing_weekly') then raise exception 'MARKETING_LIMIT'; end if;
  end if;
  i:=public._notify(p_target,p_user,p_server,p_country,null,p_kind,p_title,p_body,p_sched,p_expires,null,null);
  perform public._admin_audit('notify.create','notification',i::text,null,jsonb_build_object('target',p_target,'kind',p_kind,'title',p_title,'scheduled_at',coalesce(p_sched,now())),null); return i; end $$;
create or replace function public.admin_cancel_notification(p_id bigint,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason);
begin perform public._admin_require('notify.send');
  update public.notifications set canceled_at=now(),canceled_by=auth.uid() where id=p_id and canceled_at is null;
  if not found then raise exception 'NOT_FOUND'; end if;
  perform public._admin_audit('notify.cancel','notification',p_id::text,null,null,rs); end $$;
create or replace function public.admin_notifications(p_limit int default 100) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('notify.view');
  return (select coalesce(jsonb_agg(x order by x.id desc),'[]') from (select n.id,n.target,n.user_id,n.server_id,n.country_id,n.kind,n.title,n.body,n.scheduled_at,n.expires_at,n.canceled_at,n.created_at,
     p.display_name creator,(select count(*) from public.notification_reads r where r.notification_id=n.id) reads,
     case when n.canceled_at is not null then 'canceled' when n.scheduled_at>now() then 'scheduled' when n.expires_at is not null and n.expires_at<now() then 'expired' else 'sent' end status
     from public.notifications n left join public.profiles p on p.id=n.created_by order by n.id desc limit least(greatest(p_limit,1),500)) x); end $$;

grant execute on function public.my_notifications(uuid,int), public.mark_notifications_read(bigint[]), public.set_notification_prefs(boolean), public.player_lift_suspension(),
  public.admin_message_player(uuid,text,text,uuid), public.admin_warn_player(uuid,text,text), public.admin_suspend_player(uuid,int,text), public.admin_ban_player(uuid,boolean,text),
  public.admin_chat_restrict(uuid,text,int,text), public.admin_chat_lift(uuid,text), public.admin_review_flag(uuid,uuid,text,text), public.admin_add_note(uuid,text),
  public.admin_adjust_resources(uuid,uuid,text,numeric,text,text), public.admin_server_save(uuid,text,int,boolean,text,text,timestamptz,text), public.admin_server_notify(uuid,text,text,text,timestamptz),
  public.admin_notify(text,uuid,uuid,text,text,text,text,timestamptz,timestamptz), public.admin_cancel_notification(bigint,text), public.admin_notifications(int) to authenticated;
revoke execute on function public._track_activity(), public._notify(text,uuid,uuid,text,jsonb,text,text,text,timestamptz,timestamptz,text,text), public._lift_expired_suspensions(),
  public._admin_target_ok(uuid), public._apply_server_schedule() from public, anon, authenticated;
grant execute on all functions in schema public to service_role;

-- لا تنفيذ لأي دالة من الدور العام أو الزائر (Supabase يمنح PUBLIC افتراضيًا عند الإنشاء)
revoke execute on all functions in schema public from public, anon;

-- ======================== 0012_live_content.sql (sha256:6acb54022b12) ========================
-- EMPIRE X — 0012: المحتوى الحي — الأحداث، المهام، الجوائز وأكواد الهدايا. كل الآثار تُطبَّق وتُتحقق على الخادم، ولا يُقبل أي كود من النماذج.
-- إضافي وآمن للتكرار. التسليم مرة واحدة فقط عبر قيود فريدة + قفل صف اللاعب + معرّف عملية في دفتر الاقتصاد.

insert into public.game_settings(key,value) values ('reward_max_each','100000'),('reward_max_diamonds','5000'),('event_res_max','50000'),('event_stock_pct_max','15'),
 ('reward_two_person','0'),('code_redeem_hour','10') on conflict (key) do nothing;

-- ===== التحقق من الحزم والآثار (قائمة بيضاء فقط)
create or replace function public._res_keys() returns text[] language sql immutable set search_path=public, pg_temp as $$
  select array['gold','food','wood','stone','iron','oil','power','water','fuel','meds','rp'] $$;
-- حزمة جائزة: {"gold":1000,"diamonds":50,"items":[{"type":"badge","id":"founder"}]}
create or replace function public._validate_bundle(b jsonb,p_allow_negative boolean default false) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare k text; v numeric; out jsonb:='{}'; it jsonb; items jsonb:='[]';
begin
  if b is null or jsonb_typeof(b)<>'object' then raise exception 'BAD_BUNDLE'; end if;
  for k in select jsonb_object_keys(b) loop
    if k='items' then
      if jsonb_typeof(b->'items')<>'array' or jsonb_array_length(b->'items')>10 then raise exception 'BAD_BUNDLE'; end if;
      for it in select * from jsonb_array_elements(b->'items') loop
        if coalesce(it->>'type','') not in ('badge','achievement','flag','emblem','cosmetic') or coalesce(it->>'id','') !~ '^[a-z0-9_-]{2,40}$' then raise exception 'BAD_ITEM'; end if;
        items:=items||jsonb_build_array(jsonb_build_object('type',it->>'type','id',it->>'id'));
      end loop;
    elsif k='diamonds' or k = any(public._res_keys()) then
      begin v:=(b->>k)::numeric; exception when others then raise exception 'BAD_BUNDLE'; end;
      if v is null or v<>trunc(v) or (v<0 and not p_allow_negative) or v=0 then raise exception 'BAD_AMOUNT:%',k; end if;
      if abs(v)>(case when k='diamonds' then public.setting('reward_max_diamonds') else public.setting('reward_max_each') end) then raise exception 'AMOUNT_TOO_LARGE:%',k; end if;
      out:=out||jsonb_build_object(k,v);
    else raise exception 'UNKNOWN_KEY:%',k; end if;
  end loop;
  if jsonb_array_length(items)>0 then out:=out||jsonb_build_object('items',items); end if;
  if out='{}'::jsonb then raise exception 'EMPTY_BUNDLE'; end if;
  return out;
end $$;

create table if not exists public.player_items(user_id uuid not null, item_type text not null, item_id text not null, source text, acquired_at timestamptz not null default now(), primary key(user_id,item_type,item_id));
alter table public.player_items enable row level security; revoke all on public.player_items from anon, authenticated;

-- تطبيق حزمة على لاعب في سيرفر: قفل الصف، لا رصيد سالب، معرّف عملية فريد، رفع إصدار الحفظ
create or replace function public._grant_bundle(p_user uuid,p_server uuid,p_bundle jsonb,p_kind text,p_op text,p_detail jsonb) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r public.server_players; ex public.econ_ledger; st jsonb; k text; v numeric; o numeric; applied jsonb:='{}'; it jsonb; d int:=0;
begin
  select * into ex from public.econ_ledger where user_id=p_user and op_id=p_op; if found then return ex.result||jsonb_build_object('duplicate',true); end if;
  select * into r from public.server_players where user_id=p_user and server_id=p_server for update; if not found then raise exception 'NOT_JOINED'; end if;
  select * into ex from public.econ_ledger where user_id=p_user and op_id=p_op; if found then return ex.result||jsonb_build_object('duplicate',true); end if;
  if r.state is null and exists(select 1 from jsonb_object_keys(p_bundle) bk where bk = any(public._res_keys())) then raise exception 'NO_STATE'; end if;
  st:=coalesce(r.state,'{}'::jsonb); if jsonb_typeof(st->'res')<>'object' then st:=jsonb_set(st,'{res}','{}'::jsonb,true); end if;
  for k in select jsonb_object_keys(p_bundle) loop
    if k = any(public._res_keys()) then v:=(p_bundle->>k)::numeric; o:=coalesce((st->'res'->>k)::numeric,0);
      st:=jsonb_set(st,array['res',k],to_jsonb(greatest(0,o+v)),true); applied:=applied||jsonb_build_object(k,greatest(0,o+v)-o);
    elsif k='diamonds' then d:=(p_bundle->>k)::int; applied:=applied||jsonb_build_object('diamonds',greatest(0,r.diamonds+d)-r.diamonds);
    end if;
  end loop;
  update public.server_players set state=case when r.state is null then r.state else st end,state_version=state_version+1,diamonds=greatest(0,diamonds+d) where id=r.id;
  if p_bundle ? 'items' then for it in select * from jsonb_array_elements(p_bundle->'items') loop
    insert into public.player_items(user_id,item_type,item_id,source) values(p_user,it->>'type',it->>'id',p_kind) on conflict do nothing; applied:=applied||jsonb_build_object('items',p_bundle->'items'); end loop; end if;
  insert into public.econ_ledger(user_id,server_id,op_id,kind,detail,result) values(p_user,p_server,p_op,p_kind,coalesce(p_detail,'{}')||jsonb_build_object('bundle',p_bundle),jsonb_build_object('applied',applied,'version',r.state_version+1));
  return jsonb_build_object('applied',applied,'version',r.state_version+1);
end $$;

-- ===== الاستهداف المشترك {"servers":[uuid],"countries":["sa"],"players":[uuid],"min_level":1,"max_level":100,"new_days":7}
create or replace function public._validate_target(t jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare o jsonb:='{}'; x text;
begin if t is null then return o; end if; if jsonb_typeof(t)<>'object' then raise exception 'BAD_TARGET'; end if;
  if t ? 'servers' then if jsonb_typeof(t->'servers')<>'array' or jsonb_array_length(t->'servers')>50 then raise exception 'BAD_TARGET'; end if;
    for x in select jsonb_array_elements_text(t->'servers') loop if not exists(select 1 from public.servers where id::text=x) then raise exception 'BAD_TARGET:server'; end if; end loop; o:=o||jsonb_build_object('servers',t->'servers'); end if;
  if t ? 'countries' then if jsonb_typeof(t->'countries')<>'array' or jsonb_array_length(t->'countries')>174 then raise exception 'BAD_TARGET'; end if;
    for x in select jsonb_array_elements_text(t->'countries') loop if x !~ '^[a-z]{2}$' then raise exception 'BAD_TARGET:country'; end if; end loop; o:=o||jsonb_build_object('countries',t->'countries'); end if;
  if t ? 'players' then if jsonb_typeof(t->'players')<>'array' or jsonb_array_length(t->'players')>1000 then raise exception 'BAD_TARGET'; end if;
    for x in select jsonb_array_elements_text(t->'players') loop if not exists(select 1 from public.profiles where id::text=x) then raise exception 'BAD_TARGET:player'; end if; end loop; o:=o||jsonb_build_object('players',t->'players'); end if;
  if t ? 'min_level' then if (t->>'min_level')::int not between 1 and 100 then raise exception 'BAD_TARGET'; end if; o:=o||jsonb_build_object('min_level',(t->>'min_level')::int); end if;
  if t ? 'max_level' then if (t->>'max_level')::int not between 1 and 100 then raise exception 'BAD_TARGET'; end if; o:=o||jsonb_build_object('max_level',(t->>'max_level')::int); end if;
  if t ? 'new_days' then if (t->>'new_days')::int not between 1 and 365 then raise exception 'BAD_TARGET'; end if; o:=o||jsonb_build_object('new_days',(t->>'new_days')::int); end if;
  return o; end $$;
create or replace function public._target_match(t jsonb,sp public.server_players) returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
declare lvl int;
begin if t is null or t='{}'::jsonb then return true; end if;
  if t ? 'servers' and not (t->'servers') ? sp.server_id::text then return false; end if;
  if t ? 'countries' and not (t->'countries') ? sp.country_id then return false; end if;
  if t ? 'players' and not (t->'players') ? sp.user_id::text then return false; end if;
  if t ? 'new_days' and sp.created_at<now()-make_interval(days=>(t->>'new_days')::int) then return false; end if;
  if t ? 'min_level' or t ? 'max_level' then lvl:=public.state_level(coalesce(sp.state,'{}'));
    if lvl<coalesce((t->>'min_level')::int,1) or lvl>coalesce((t->>'max_level')::int,100) then return false; end if; end if;
  return true; end $$;

-- ===== الأحداث
create table if not exists public.live_events(id uuid primary key default gen_random_uuid(),
  title_ar text not null, title_en text not null default '', desc_ar text not null default '', desc_en text not null default '', banner text,
  category text not null check (category in ('economic','political','disaster','health','sports','tournament','national','science','resources','energy','trade','seasonal','admin')),
  importance int not null default 2 check (importance between 1 and 4), starts_at timestamptz not null, ends_at timestamptz not null, tz text not null default 'Asia/Riyadh',
  target jsonb not null default '{}', effects jsonb not null default '[]', choices jsonb not null default '[]', notify_on_start boolean not null default true,
  recur text not null default 'none' check (recur in ('none','daily','weekly','monthly')), recur_count int not null default 1 check (recur_count between 1 and 52),
  state text not null default 'draft' check (state in ('draft','published','paused','archived')),
  created_by uuid, created_at timestamptz not null default now(), updated_by uuid, updated_at timestamptz not null default now(), published_by uuid, published_at timestamptz,
  check (ends_at>starts_at));
create table if not exists public.live_event_applied(event_id uuid references public.live_events(id) on delete cascade, occ int not null, server_id uuid not null, applied_at timestamptz not null default now(), primary key(event_id,occ,server_id));
create table if not exists public.live_event_responses(event_id uuid references public.live_events(id) on delete cascade, occ int not null, user_id uuid not null, server_id uuid not null,
  choice text not null, result jsonb, created_at timestamptz not null default now(), primary key(event_id,occ,user_id,server_id));
alter table public.live_events enable row level security; alter table public.live_event_applied enable row level security; alter table public.live_event_responses enable row level security;
revoke all on public.live_events, public.live_event_applied, public.live_event_responses from anon, authenticated;

-- الآثار المسموحة: resource (مرة واحدة لكل لاعب عند الاستجابة)، stock (تعديل أداء سهم/قطاع على الخادم ضمن الحدود)، news (خبر في موجز السيرفر)
create or replace function public._validate_effects(e jsonb,p_resource_only boolean default false) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare x jsonb; o jsonb:='[]'; t text; a numeric;
begin if e is null then return o; end if; if jsonb_typeof(e)<>'array' or jsonb_array_length(e)>8 then raise exception 'BAD_EFFECTS'; end if;
  for x in select * from jsonb_array_elements(e) loop t:=x->>'type';
    if t='resource' then
      if coalesce(x->>'resource','') <> all(public._res_keys()||array['diamonds']) then raise exception 'BAD_EFFECT:resource'; end if;
      begin a:=(x->>'amount')::numeric; exception when others then raise exception 'BAD_EFFECT:amount'; end;
      if a is null or a=0 or a<>trunc(a) or abs(a)>(case when x->>'resource'='diamonds' then public.setting('reward_max_diamonds') else public.setting('event_res_max') end) then raise exception 'BAD_EFFECT:amount'; end if;
      o:=o||jsonb_build_array(jsonb_build_object('type','resource','resource',x->>'resource','amount',a));
    elsif t='stock' and not p_resource_only then
      if not (coalesce(x->>'sector','') in ('national','foreign','all') or exists(select 1 from public.stock_catalog where sym=x->>'sym')) then raise exception 'BAD_EFFECT:stock'; end if;
      begin a:=(x->>'pct')::numeric; exception when others then raise exception 'BAD_EFFECT:pct'; end;
      if a is null or a=0 or abs(a)>public.setting('event_stock_pct_max') then raise exception 'BAD_EFFECT:pct'; end if;
      o:=o||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('type','stock','sym',x->>'sym','sector',x->>'sector','pct',a)));
    elsif t='news' and not p_resource_only then
      if char_length(coalesce(x->>'text',''))>280 then raise exception 'BAD_EFFECT:news'; end if;
      o:=o||jsonb_build_array(jsonb_build_object('type','news','text',left(coalesce(x->>'text',''),280)));
    else raise exception 'BAD_EFFECT:%',coalesce(t,'?'); end if;
  end loop; return o; end $$;
create or replace function public._validate_choices(c jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare x jsonb; o jsonb:='[]'; ids text[]:='{}';
begin if c is null then return o; end if; if jsonb_typeof(c)<>'array' or jsonb_array_length(c)>4 then raise exception 'BAD_CHOICES'; end if;
  for x in select * from jsonb_array_elements(c) loop
    if coalesce(x->>'id','') !~ '^[a-z0-9_]{1,20}$' or x->>'id' = any(ids) or char_length(btrim(coalesce(x->>'label_ar','')))<1 or char_length(x->>'label_ar')>80 then raise exception 'BAD_CHOICE'; end if;
    ids:=ids||(x->>'id');
    o:=o||jsonb_build_array(jsonb_build_object('id',x->>'id','label_ar',btrim(x->>'label_ar'),'label_en',left(coalesce(x->>'label_en',''),80),'outcome_ar',left(coalesce(x->>'outcome_ar',''),200),'effects',public._validate_effects(x->'effects',true)));
  end loop; return o; end $$;
-- نافذة التكرار الحالية: occ=-1 إن لم يكن نشطًا
create or replace function public._event_window(e public.live_events,p_at timestamptz default now(),out occ int,out occ_start timestamptz,out occ_end timestamptz) language plpgsql stable set search_path=public, pg_temp as $$
declare step interval; dur interval:=e.ends_at-e.starts_at; k int;
begin occ:=-1; occ_start:=e.starts_at; occ_end:=e.ends_at;
  if e.recur='none' then if p_at>=e.starts_at and p_at<e.ends_at then occ:=0; end if; return; end if;
  step:=case e.recur when 'daily' then interval '1 day' when 'weekly' then interval '7 days' else interval '1 month' end;
  for k in 0..e.recur_count-1 loop
    occ_start:=e.starts_at+step*k; occ_end:=occ_start+dur;
    if p_at>=occ_start and p_at<occ_end then occ:=k; return; end if;
    if occ_start>p_at then return; end if;
  end loop; end $$;
create or replace function public._event_status(e public.live_events) returns text language plpgsql stable set search_path=public, pg_temp as $$
declare w record; last_end timestamptz;
begin if e.state<>'published' then return case e.state when 'draft' then 'draft' when 'paused' then 'paused' else 'archived' end; end if;
  select * into w from public._event_window(e); if w.occ>=0 then return 'active'; end if;
  last_end:=e.ends_at+(case e.recur when 'daily' then interval '1 day' when 'weekly' then interval '7 days' when 'monthly' then interval '1 month' else interval '0' end)*(e.recur_count-1);
  if now()>=last_end then return 'ended'; end if; return 'scheduled'; end $$;
-- تفعيل آثار الخادم للأحداث النشطة (أسهم + أخبار + إشعار البداية) — مرة واحدة لكل تكرار وسيرفر
create or replace function public._activate_due_events() returns int language plpgsql security definer set search_path=public, pg_temp as $$
declare e public.live_events; w record; s record; x jsonb; n int:=0; f numeric;
begin
  for e in select * from public.live_events where state='published' and starts_at<=now() loop
    select * into w from public._event_window(e); if w.occ<0 then continue; end if;
    for s in select id from public.servers where not (e.target ? 'servers') or (e.target->'servers') ? id::text loop
      begin insert into public.live_event_applied(event_id,occ,server_id) values(e.id,w.occ,s.id); exception when unique_violation then continue; end;
      n:=n+1;
      for x in select * from jsonb_array_elements(e.effects) loop
        if x->>'type'='stock' then f:=1+(x->>'pct')::numeric/100;
          insert into public.stock_state(server_id,sym,perf,net_shares) select s.id,c.sym,1,0 from public.stock_catalog c
            where (x->>'sym' is not null and c.sym=x->>'sym') or (x->>'sector' in ('all') or c.kind=x->>'sector') on conflict(server_id,sym) do nothing;
          update public.stock_state ss set perf=least(1.6,greatest(0.6,ss.perf*f)),updated_at=now() from public.stock_catalog c
            where ss.server_id=s.id and c.sym=ss.sym and ((x->>'sym' is not null and c.sym=x->>'sym') or x->>'sector'='all' or c.kind=x->>'sector');
        elsif x->>'type'='news' then insert into public.server_feed(server_id,kind,body) values(s.id,'event','🌐 '||coalesce(nullif(x->>'text',''),e.title_ar));
        end if;
      end loop;
      if e.notify_on_start then perform public._notify('server',null,s.id,null,null,'event',left('🌐 '||e.title_ar,120),left(coalesce(nullif(e.desc_ar,''),e.title_ar),2000),null,w.occ_end,'event',e.id::text); end if;
    end loop;
  end loop; return n; end $$;

create or replace function public._event_norm(d jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare s timestamptz; e timestamptz; b text:=nullif(btrim(coalesce(d->>'banner','')),'');
begin
  if char_length(btrim(coalesce(d->>'title_ar',''))) not between 2 and 120 then raise exception 'BAD_TITLE'; end if;
  if char_length(coalesce(d->>'title_en',''))>120 or char_length(coalesce(d->>'desc_ar',''))>2000 or char_length(coalesce(d->>'desc_en',''))>2000 then raise exception 'BAD_TEXT'; end if;
  if b is not null and b !~ '^https://[A-Za-z0-9.-]+(/[A-Za-z0-9._~%/-]*)?(\?[A-Za-z0-9._~%=&-]*)?$' and char_length(b)>8 then raise exception 'BAD_BANNER'; end if;
  begin s:=(d->>'starts_at')::timestamptz; e:=(d->>'ends_at')::timestamptz; exception when others then raise exception 'BAD_DATE'; end;
  if s is null or e is null or e<=s or e-s>interval '90 days' then raise exception 'BAD_DATE'; end if;
  if coalesce(d->>'tz','Asia/Riyadh') !~ '^[A-Za-z_]+(/[A-Za-z_]+){0,2}$' then raise exception 'BAD_TZ'; end if;
  return jsonb_build_object('title_ar',btrim(d->>'title_ar'),'title_en',coalesce(d->>'title_en',''),'desc_ar',coalesce(d->>'desc_ar',''),'desc_en',coalesce(d->>'desc_en',''),'banner',b,
    'category',coalesce(d->>'category','admin'),'importance',coalesce((d->>'importance')::int,2),'starts_at',s,'ends_at',e,'tz',coalesce(d->>'tz','Asia/Riyadh'),
    'target',public._validate_target(d->'target'),'effects',public._validate_effects(d->'effects'),'choices',public._validate_choices(d->'choices'),
    'notify_on_start',coalesce((d->>'notify_on_start')::boolean,true),'recur',coalesce(d->>'recur','none'),'recur_count',coalesce((d->>'recur_count')::int,1));
end $$;
create or replace function public.admin_event_save(p_id uuid,p_def jsonb,p_reason text default null) returns uuid language plpgsql security definer set search_path=public, pg_temp as $$
declare n jsonb; old public.live_events; i uuid;
begin
  if p_id is null then perform public._admin_require('events.create'); else perform public._admin_require('events.edit'); end if;
  n:=public._event_norm(p_def);
  if p_id is null then
    insert into public.live_events(title_ar,title_en,desc_ar,desc_en,banner,category,importance,starts_at,ends_at,tz,target,effects,choices,notify_on_start,recur,recur_count,created_by,updated_by)
    values(n->>'title_ar',n->>'title_en',n->>'desc_ar',n->>'desc_en',n->>'banner',n->>'category',(n->>'importance')::int,(n->>'starts_at')::timestamptz,(n->>'ends_at')::timestamptz,n->>'tz',n->'target',n->'effects',n->'choices',(n->>'notify_on_start')::boolean,n->>'recur',(n->>'recur_count')::int,auth.uid(),auth.uid()) returning id into i;
    perform public._admin_audit('event.create','event',i::text,null,n,p_reason); return i;
  end if;
  select * into old from public.live_events where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if old.state='archived' then raise exception 'ARCHIVED'; end if;
  if old.state='published' and public._event_status(old) in ('active','ended') and (n->'effects' is distinct from old.effects or n->'choices' is distinct from old.choices) then raise exception 'LOCKED_WHILE_ACTIVE'; end if;
  update public.live_events set title_ar=n->>'title_ar',title_en=n->>'title_en',desc_ar=n->>'desc_ar',desc_en=n->>'desc_en',banner=n->>'banner',category=n->>'category',importance=(n->>'importance')::int,
    starts_at=(n->>'starts_at')::timestamptz,ends_at=(n->>'ends_at')::timestamptz,tz=n->>'tz',target=n->'target',effects=n->'effects',choices=n->'choices',notify_on_start=(n->>'notify_on_start')::boolean,
    recur=n->>'recur',recur_count=(n->>'recur_count')::int,updated_by=auth.uid(),updated_at=now() where id=p_id;
  perform public._admin_audit('event.edit','event',p_id::text,to_jsonb(old)-'created_at',n,p_reason); return p_id;
end $$;
create or replace function public.admin_event_state(p_id uuid,p_state text,p_reason text) returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.live_events; rs text:=public._admin_reason(p_reason);
begin
  if p_state='published' then perform public._admin_require('events.publish'); elsif p_state in ('paused','archived','draft') then perform public._admin_require('events.stop'); else raise exception 'BAD_VALUE'; end if;
  select * into old from public.live_events where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if old.state='archived' then raise exception 'ARCHIVED'; end if;
  if p_state='draft' and old.published_at is not null then raise exception 'BAD_VALUE'; end if;
  update public.live_events set state=p_state,published_by=case when p_state='published' then auth.uid() else published_by end,published_at=case when p_state='published' and published_at is null then now() else published_at end,updated_at=now() where id=p_id;
  perform public._admin_audit('event.state','event',p_id::text,jsonb_build_object('state',old.state),jsonb_build_object('state',p_state),rs);
  if p_state='published' then perform public._activate_due_events(); end if;
  return public._event_status((select e from public.live_events e where id=p_id));
end $$;
create or replace function public.admin_events() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('events.view'); perform public._activate_due_events();
  return (select coalesce(jsonb_agg(to_jsonb(e)||jsonb_build_object('status',public._event_status(e),
     'responses',(select count(*) from public.live_event_responses r where r.event_id=e.id),
     'by_choice',(select coalesce(jsonb_object_agg(choice,c),'{}') from (select choice,count(*) c from public.live_event_responses r where r.event_id=e.id group by choice) q)) order by e.starts_at desc),'[]') from public.live_events e);
end $$;
create or replace function public.admin_event_preview(p_def jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare n jsonb; aud int;
begin perform public._admin_require('events.view');
  begin n:=public._event_norm(p_def); exception when others then return jsonb_build_object('error',sqlerrm); end;
  select count(*) into aud from public.server_players sp where public._target_match(n->'target',sp);
  return jsonb_build_object('event',n,'audience',aud); end $$;

-- ===== المهام
create table if not exists public.missions(id uuid primary key default gen_random_uuid(), name_ar text not null, name_en text not null default '', desc_ar text not null default '', desc_en text not null default '', icon text not null default '🎯',
  category text not null check (category in ('daily','weekly','monthly','seasonal','welcome','economic','military','industrial','diplomatic','sports','group','server','country','player')),
  difficulty int not null default 1 check (difficulty between 1 and 5), starts_at timestamptz not null default now(), ends_at timestamptz,
  target jsonb not null default '{}', conditions jsonb not null, reward jsonb not null, repeat text not null default 'none' check (repeat in ('none','daily','weekly','monthly')),
  prereq uuid references public.missions(id), chain text, chain_seq int, state text not null default 'draft' check (state in ('draft','published','paused','archived')),
  created_by uuid, created_at timestamptz not null default now(), updated_by uuid, updated_at timestamptz not null default now());
create table if not exists public.mission_claims(mission_id uuid references public.missions(id) on delete cascade, user_id uuid not null, server_id uuid not null, period text not null,
  reward jsonb, claimed_at timestamptz not null default now(), primary key(mission_id,user_id,server_id,period));
alter table public.missions enable row level security; alter table public.mission_claims enable row level security; revoke all on public.missions, public.mission_claims from anon, authenticated;

-- شروط تُحسب من حالة الخادم المعتمدة أو دفتر الاقتصاد أو جداول الخادم — لا من ادعاء المتصفح
create or replace function public._validate_conditions(c jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare x jsonb; o jsonb:='[]'; t text; n numeric;
begin if c is null or jsonb_typeof(c)<>'array' or jsonb_array_length(c) not between 1 and 5 then raise exception 'BAD_CONDITIONS'; end if;
  for x in select * from jsonb_array_elements(c) loop t:=x->>'type';
    begin n:=(x->>'target')::numeric; exception when others then raise exception 'BAD_CONDITION:target'; end;
    if n is null or n<1 or n>1e9 or n<>trunc(n) then raise exception 'BAD_CONDITION:target'; end if;
    if t in ('building_level','army_units','resource_amount') then
      if coalesce(x->>'key','') !~ '^[a-z0-9_]{1,30}$' then raise exception 'BAD_CONDITION:key'; end if;
      if t='resource_amount' and x->>'key' <> all(public._res_keys()) then raise exception 'BAD_CONDITION:key'; end if;
    elsif t='infra_level' then if coalesce(x->>'key','') !~ '^[a-z0-9_]{1,30}$' then raise exception 'BAD_CONDITION:key'; end if;
    elsif t in ('player_level','territories','companies','stock_buys','stock_holding','treaties','events_joined','missions_done') then null;
    else raise exception 'BAD_CONDITION:%',coalesce(t,'?'); end if;
    if t='player_level' and n>100 then raise exception 'BAD_CONDITION:target'; end if;
    o:=o||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('type',t,'key',x->>'key','target',n,'label_ar',left(coalesce(x->>'label_ar',''),120))));
  end loop; return o; end $$;
create or replace function public._mission_period(m public.missions,p_at timestamptz default now()) returns text language sql stable set search_path=public, pg_temp as $$
  select case m.repeat when 'daily' then to_char(p_at at time zone 'utc','YYYY-MM-DD') when 'weekly' then to_char(p_at at time zone 'utc','IYYY-"W"IW') when 'monthly' then to_char(p_at at time zone 'utc','YYYY-MM') else 'once' end $$;
create or replace function public._mission_period_start(m public.missions,p_at timestamptz default now()) returns timestamptz language sql stable set search_path=public, pg_temp as $$
  select greatest(m.starts_at,case m.repeat when 'daily' then date_trunc('day',p_at at time zone 'utc') at time zone 'utc' when 'weekly' then date_trunc('week',p_at at time zone 'utc') at time zone 'utc'
    when 'monthly' then date_trunc('month',p_at at time zone 'utc') at time zone 'utc' else m.starts_at end) $$;
create or replace function public._cond_value(x jsonb,sp public.server_players,p_since timestamptz) returns numeric language plpgsql stable security definer set search_path=public, pg_temp as $$
declare st jsonb:=coalesce(sp.state,'{}'); t text:=x->>'type'; k text:=x->>'key';
begin
  return case t
    when 'building_level' then coalesce((st->'lv'->>k)::numeric,0)
    when 'army_units' then coalesce((st->'army'->>k)::numeric,0)
    when 'resource_amount' then coalesce((st->'res'->>k)::numeric,0)
    when 'infra_level' then coalesce(case jsonb_typeof(st->'inf'->k) when 'object' then (st->'inf'->k->>'lv')::numeric when 'number' then (st->'inf'->>k)::numeric end,0)
    when 'player_level' then public.state_level(st)
    when 'territories' then (select count(*) from jsonb_object_keys(case when jsonb_typeof(st->'own')='object' then st->'own' else '{}' end))
    when 'companies' then (select count(*) from jsonb_object_keys(case when jsonb_typeof(st->'comp')='object' then st->'comp' else '{}' end))
    when 'stock_buys' then (select count(*) from public.econ_ledger l where l.user_id=sp.user_id and l.server_id=sp.server_id and l.kind='stock_buy' and l.created_at>=p_since)
    when 'stock_holding' then coalesce((select sum(v::numeric) from jsonb_each_text(case when jsonb_typeof(st->'sh')='object' then st->'sh' else '{}' end) e(kk,v) where v ~ '^[0-9.]+$'),0)
    when 'treaties' then (select count(*) from public.treaties tr where tr.server_id=sp.server_id and (tr.a=sp.user_id or tr.b=sp.user_id))
    when 'events_joined' then (select count(*) from public.live_event_responses r where r.user_id=sp.user_id and r.server_id=sp.server_id and r.created_at>=p_since)
    when 'missions_done' then (select count(*) from public.mission_claims c where c.user_id=sp.user_id and c.server_id=sp.server_id and c.claimed_at>=p_since)
    else 0 end;
exception when others then return 0; end $$;
create or replace function public._mission_progress(m public.missions,sp public.server_players) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare x jsonb; v numeric; parts jsonb:='[]'; tot numeric:=0; n int:=0; since timestamptz:=public._mission_period_start(m);
begin for x in select * from jsonb_array_elements(m.conditions) loop v:=public._cond_value(x,sp,since); n:=n+1; tot:=tot+least(1,v/(x->>'target')::numeric);
    parts:=parts||jsonb_build_array(x||jsonb_build_object('value',v,'done',v>=(x->>'target')::numeric)); end loop;
  return jsonb_build_object('parts',parts,'pct',round(100*tot/greatest(n,1)),'complete',tot=n); end $$;
create or replace function public.admin_mission_save(p_id uuid,p_def jsonb,p_reason text default null) returns uuid language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.missions; i uuid; c jsonb; r jsonb; t jsonb; s timestamptz; e timestamptz;
begin
  if p_id is null then perform public._admin_require('missions.create'); else perform public._admin_require('missions.edit'); end if;
  if char_length(btrim(coalesce(p_def->>'name_ar',''))) not between 2 and 120 or char_length(coalesce(p_def->>'desc_ar',''))>1000 then raise exception 'BAD_TITLE'; end if;
  c:=public._validate_conditions(p_def->'conditions'); r:=public._validate_bundle(p_def->'reward',false); t:=public._validate_target(p_def->'target');
  begin s:=coalesce((p_def->>'starts_at')::timestamptz,now()); e:=(p_def->>'ends_at')::timestamptz; exception when others then raise exception 'BAD_DATE'; end;
  if e is not null and e<=s then raise exception 'BAD_DATE'; end if;
  if p_def->>'prereq' is not null and not exists(select 1 from public.missions where id=(p_def->>'prereq')::uuid) then raise exception 'BAD_PREREQ'; end if;
  if p_id is not null and p_def->>'prereq'=p_id::text then raise exception 'BAD_PREREQ'; end if;
  if p_id is null then
    insert into public.missions(name_ar,name_en,desc_ar,desc_en,icon,category,difficulty,starts_at,ends_at,target,conditions,reward,repeat,prereq,chain,chain_seq,created_by,updated_by)
    values(btrim(p_def->>'name_ar'),coalesce(p_def->>'name_en',''),coalesce(p_def->>'desc_ar',''),coalesce(p_def->>'desc_en',''),left(coalesce(nullif(p_def->>'icon',''),'🎯'),8),coalesce(p_def->>'category','economic'),coalesce((p_def->>'difficulty')::int,1),
      s,e,t,c,r,coalesce(p_def->>'repeat','none'),(p_def->>'prereq')::uuid,nullif(p_def->>'chain',''),(p_def->>'chain_seq')::int,auth.uid(),auth.uid()) returning id into i;
    perform public._admin_audit('mission.create','mission',i::text,null,p_def,p_reason); return i;
  end if;
  select * into old from public.missions where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if; if old.state='archived' then raise exception 'ARCHIVED'; end if;
  update public.missions set name_ar=btrim(p_def->>'name_ar'),name_en=coalesce(p_def->>'name_en',''),desc_ar=coalesce(p_def->>'desc_ar',''),desc_en=coalesce(p_def->>'desc_en',''),icon=left(coalesce(nullif(p_def->>'icon',''),'🎯'),8),
    category=coalesce(p_def->>'category',category),difficulty=coalesce((p_def->>'difficulty')::int,difficulty),starts_at=s,ends_at=e,target=t,conditions=c,reward=r,repeat=coalesce(p_def->>'repeat',repeat),
    prereq=(p_def->>'prereq')::uuid,chain=nullif(p_def->>'chain',''),chain_seq=(p_def->>'chain_seq')::int,updated_by=auth.uid(),updated_at=now() where id=p_id;
  perform public._admin_audit('mission.edit','mission',p_id::text,to_jsonb(old),p_def,p_reason); return p_id;
end $$;
create or replace function public.admin_mission_state(p_id uuid,p_state text,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.missions; rs text:=public._admin_reason(p_reason);
begin if p_state='published' then perform public._admin_require('missions.publish'); elsif p_state in ('paused','archived') then perform public._admin_require('missions.stop'); else raise exception 'BAD_VALUE'; end if;
  select * into old from public.missions where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if; if old.state='archived' then raise exception 'ARCHIVED'; end if;
  update public.missions set state=p_state,updated_at=now(),updated_by=auth.uid() where id=p_id;
  perform public._admin_audit('mission.state','mission',p_id::text,jsonb_build_object('state',old.state),jsonb_build_object('state',p_state),rs); end $$;
create or replace function public.admin_missions() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('missions.view');
  return (select coalesce(jsonb_agg(to_jsonb(m)||jsonb_build_object('claims',(select count(*) from public.mission_claims c where c.mission_id=m.id),
    'claims_today',(select count(*) from public.mission_claims c where c.mission_id=m.id and c.claimed_at>now()-interval '1 day'),
    'live',m.state='published' and m.starts_at<=now() and (m.ends_at is null or m.ends_at>now())) order by m.created_at desc),'[]') from public.missions m); end $$;

-- ===== الجوائز والأكواد
create table if not exists public.reward_campaigns(id uuid primary key default gen_random_uuid(), name text not null, kind text not null default 'resource' check (kind in ('resource','cosmetic','badge','compensation','promo')),
  bundle jsonb not null, reason text not null, audience jsonb not null, expires_at timestamptz, max_recipients int check (max_recipients is null or max_recipients>0), claims_per_user int not null default 1 check (claims_per_user between 1 and 5),
  auto_claim boolean not null default false, budget jsonb, spent jsonb not null default '{}', recipients int not null default 0,
  state text not null default 'draft' check (state in ('draft','approved','active','paused','ended')), created_by uuid, created_at timestamptz not null default now(), approved_by uuid, approved_at timestamptz, activated_by uuid, activated_at timestamptz);
create table if not exists public.reward_claims(campaign_id uuid references public.reward_campaigns(id), user_id uuid not null, server_id uuid not null, n int not null default 1, applied jsonb, via text, claimed_at timestamptz not null default now(),
  primary key(campaign_id,user_id,server_id,n));
create table if not exists public.reward_codes(id uuid primary key default gen_random_uuid(), campaign_id uuid not null references public.reward_campaigns(id), code_hash text not null unique, hint text, max_uses int not null default 1, uses int not null default 0,
  expires_at timestamptz, active boolean not null default true, created_by uuid, created_at timestamptz not null default now());
create table if not exists public.code_attempts(user_id uuid not null, at timestamptz not null default now(), ok boolean not null);
create index if not exists code_attempts_idx on public.code_attempts(user_id,at desc);
alter table public.reward_campaigns enable row level security; alter table public.reward_claims enable row level security; alter table public.reward_codes enable row level security; alter table public.code_attempts enable row level security;
revoke all on public.reward_campaigns, public.reward_claims, public.reward_codes, public.code_attempts from anon, authenticated;

-- الجمهور: {"type":"all|server|country|player|new_players|mission|event|segment", ...الاستهداف المشترك, "mission_id","event_id"}
create or replace function public._validate_audience(a jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare t text:=coalesce(a->>'type',''); o jsonb;
begin if t not in ('all','server','country','player','new_players','mission','event','segment') then raise exception 'BAD_AUDIENCE'; end if;
  o:=public._validate_target(a-'type'-'mission_id'-'event_id')||jsonb_build_object('type',t);
  if t='server' and not (o ? 'servers') then raise exception 'BAD_AUDIENCE:servers'; end if;
  if t='country' and not (o ? 'countries') then raise exception 'BAD_AUDIENCE:countries'; end if;
  if t='player' and not (o ? 'players') then raise exception 'BAD_AUDIENCE:players'; end if;
  if t='new_players' and not (o ? 'new_days') then o:=o||'{"new_days":7}'; end if;
  if t='mission' then if not exists(select 1 from public.missions where id::text=a->>'mission_id') then raise exception 'BAD_AUDIENCE:mission'; end if; o:=o||jsonb_build_object('mission_id',a->>'mission_id'); end if;
  if t='event' then if not exists(select 1 from public.live_events where id::text=a->>'event_id') then raise exception 'BAD_AUDIENCE:event'; end if; o:=o||jsonb_build_object('event_id',a->>'event_id'); end if;
  return o; end $$;
create or replace function public._audience_match(a jsonb,sp public.server_players) returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
begin if not public._target_match(a-'type'-'mission_id'-'event_id',sp) then return false; end if;
  if a->>'type'='mission' then return exists(select 1 from public.mission_claims c where c.mission_id=(a->>'mission_id')::uuid and c.user_id=sp.user_id and c.server_id=sp.server_id); end if;
  if a->>'type'='event' then return exists(select 1 from public.live_event_responses r where r.event_id=(a->>'event_id')::uuid and r.user_id=sp.user_id and r.server_id=sp.server_id); end if;
  return true; end $$;
create or replace function public.admin_reward_save(p_id uuid,p_def jsonb) returns uuid language plpgsql security definer set search_path=public, pg_temp as $$
declare b jsonb; a jsonb; i uuid; old public.reward_campaigns; bud jsonb; k text;
begin perform public._admin_require('rewards.create');
  if char_length(btrim(coalesce(p_def->>'name',''))) not between 2 and 120 then raise exception 'BAD_NAME'; end if;
  perform public._admin_reason(p_def->>'reason');
  b:=public._validate_bundle(p_def->'bundle',false); a:=public._validate_audience(p_def->'audience');
  if p_def ? 'budget' and p_def->'budget'<>'null'::jsonb then bud:=public._validate_bundle(p_def->'budget',false)-'items';
    for k in select jsonb_object_keys(b-'items') loop if not (bud ? k) then raise exception 'BUDGET_MISSING:%',k; end if; end loop; end if;
  if p_id is null then
    insert into public.reward_campaigns(name,kind,bundle,reason,audience,expires_at,max_recipients,claims_per_user,auto_claim,budget,created_by)
    values(btrim(p_def->>'name'),coalesce(p_def->>'kind','resource'),b,btrim(p_def->>'reason'),a,(p_def->>'expires_at')::timestamptz,(p_def->>'max_recipients')::int,coalesce((p_def->>'claims_per_user')::int,1),coalesce((p_def->>'auto_claim')::boolean,false),bud,auth.uid()) returning id into i;
    perform public._admin_audit('reward.create','reward',i::text,null,p_def,p_def->>'reason'); return i; end if;
  select * into old from public.reward_campaigns where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if old.state<>'draft' then raise exception 'LOCKED_AFTER_APPROVAL'; end if;
  update public.reward_campaigns set name=btrim(p_def->>'name'),kind=coalesce(p_def->>'kind',kind),bundle=b,reason=btrim(p_def->>'reason'),audience=a,expires_at=(p_def->>'expires_at')::timestamptz,
    max_recipients=(p_def->>'max_recipients')::int,claims_per_user=coalesce((p_def->>'claims_per_user')::int,1),auto_claim=coalesce((p_def->>'auto_claim')::boolean,false),budget=bud where id=p_id;
  perform public._admin_audit('reward.edit','reward',p_id::text,to_jsonb(old),p_def,p_def->>'reason'); return p_id; end $$;
create or replace function public.admin_reward_preview(p_audience jsonb,p_bundle jsonb default null) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare a jsonb; n int; b jsonb; tot jsonb:='{}'; k text;
begin perform public._admin_require('rewards.view');
  begin a:=public._validate_audience(p_audience); if p_bundle is not null then b:=public._validate_bundle(p_bundle,false); end if; exception when others then return jsonb_build_object('error',sqlerrm); end;
  select count(*) into n from public.server_players sp join public.profiles p on p.id=sp.user_id where not p.banned and public._audience_match(a,sp);
  if b is not null then for k in select jsonb_object_keys(b-'items') loop tot:=tot||jsonb_build_object(k,(b->>k)::numeric*n); end loop; end if;
  return jsonb_build_object('recipients',n,'total',tot); end $$;
create or replace function public.admin_reward_state(p_id uuid,p_state text,p_reason text) returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare c public.reward_campaigns; rs text:=public._admin_reason(p_reason);
begin select * into c from public.reward_campaigns where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if p_state='approved' then perform public._admin_require('rewards.approve'); if c.state<>'draft' then raise exception 'BAD_STATE'; end if;
    if public.setting('reward_two_person')=1 and c.created_by=auth.uid() then raise exception 'SECOND_APPROVER_REQUIRED'; end if;
    update public.reward_campaigns set state='approved',approved_by=auth.uid(),approved_at=now() where id=p_id;
  elsif p_state='active' then perform public._admin_require('rewards.distribute'); if c.state not in ('approved','paused') then raise exception 'NOT_APPROVED'; end if;
    update public.reward_campaigns set state='active',activated_by=auth.uid(),activated_at=coalesce(activated_at,now()) where id=p_id;
  elsif p_state in ('paused','ended') then perform public._admin_require('rewards.distribute'); if c.state not in ('active','approved','paused') then raise exception 'BAD_STATE'; end if;
    update public.reward_campaigns set state=p_state where id=p_id;
  else raise exception 'BAD_VALUE'; end if;
  perform public._admin_audit('reward.state','reward',p_id::text,jsonb_build_object('state',c.state),jsonb_build_object('state',p_state),rs); return p_state; end $$;
create or replace function public.admin_rewards() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('rewards.view');
  return jsonb_build_object('campaigns',(select coalesce(jsonb_agg(to_jsonb(c)||jsonb_build_object('creator',(select display_name from public.profiles where id=c.created_by),'approver',(select display_name from public.profiles where id=c.approved_by),
      'codes',(select count(*) from public.reward_codes rc where rc.campaign_id=c.id)) order by c.created_at desc),'[]') from public.reward_campaigns c),
    'codes',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'campaign_id',campaign_id,'hint',hint,'max_uses',max_uses,'uses',uses,'expires_at',expires_at,'active',active,'created_at',created_at) order by created_at desc),'[]') from public.reward_codes)); end $$;
-- إنشاء كود: يظهر مرة واحدة ويُخزّن مُجزّأ فقط
create or replace function public.admin_reward_code(p_campaign uuid,p_code text,p_max_uses int,p_expires timestamptz) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare c text:=upper(btrim(coalesce(p_code,''))); i uuid;
begin perform public._admin_require('rewards.codes');
  if not exists(select 1 from public.reward_campaigns where id=p_campaign and kind='promo') then raise exception 'CAMPAIGN_NOT_PROMO'; end if;
  if c='' then c:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,10)); end if;
  if c !~ '^[A-Z0-9-]{6,32}$' then raise exception 'BAD_CODE'; end if;
  if p_max_uses not between 1 and 1000000 then raise exception 'OUT_OF_RANGE'; end if;
  insert into public.reward_codes(campaign_id,code_hash,hint,max_uses,expires_at,created_by) values(p_campaign,encode(sha256(convert_to(c,'UTF8')),'hex'),left(c,3)||'…',p_max_uses,p_expires,auth.uid()) returning id into i;
  perform public._admin_audit('reward.code','reward',p_campaign::text,null,jsonb_build_object('code_id',i,'hint',left(c,3)||'…','max_uses',p_max_uses),null);
  return jsonb_build_object('id',i,'code',c);
exception when unique_violation then raise exception 'CODE_EXISTS'; end $$;
-- منح هدية مباشرة للاعب (players.reward): معرّف عملية فريد، سبب، إشعار
create or replace function public.admin_grant_player(p_user uuid,p_server uuid,p_bundle jsonb,p_reason text,p_op text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason); b jsonb; r jsonb;
begin perform public._admin_require('players.reward'); perform public._admin_rate('grant',public.setting('admin_rate_sensitive_hour')::int);
  if p_op is null or p_op !~ '^[A-Za-z0-9_:.-]{8,40}$' then raise exception 'BAD_OP'; end if;
  b:=public._validate_bundle(p_bundle,false);
  r:=public._grant_bundle(p_user,p_server,b,'admin_gift','gift:'||p_op,jsonb_build_object('by',auth.uid(),'reason',rs));
  if not coalesce((r->>'duplicate')::boolean,false) then
    perform public._admin_audit('player.gift','player',p_user::text,null,jsonb_build_object('server',p_server,'bundle',b,'applied',r->'applied'),rs);
    perform public._notify('player',p_user,p_server,null,null,'reward','🎁 هدية من الإدارة',rs,null,null,'gift',p_op); end if;
  return r; end $$;

-- استلام جائزة (يدوي أو تلقائي): قفل الحملة يمنع تجاوز الحد والميزانية، والقيد الفريد يمنع التكرار من جهازين
create or replace function public._claim_campaign(c_id uuid,sp public.server_players,p_via text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare c public.reward_campaigns; cnt int; r jsonb; k text; sp2 jsonb;
begin
  select * into c from public.reward_campaigns where id=c_id for update; if not found then raise exception 'NO_REWARD'; end if;
  if c.state<>'active' or (c.expires_at is not null and c.expires_at<=now()) then raise exception 'REWARD_INACTIVE'; end if;
  if (select banned from public.profiles where id=sp.user_id) then raise exception 'BANNED'; end if;
  if p_via<>'code' and not public._audience_match(c.audience,sp) then raise exception 'NOT_ELIGIBLE'; end if;
  select count(*) into cnt from public.reward_claims where campaign_id=c.id and user_id=sp.user_id; if cnt>=c.claims_per_user then raise exception 'ALREADY_CLAIMED'; end if;
  if cnt=0 and c.max_recipients is not null and c.recipients>=c.max_recipients then raise exception 'REWARD_EXHAUSTED'; end if;
  if c.budget is not null then for k in select jsonb_object_keys(c.bundle-'items') loop
    if coalesce((c.spent->>k)::numeric,0)+(c.bundle->>k)::numeric>(c.budget->>k)::numeric then raise exception 'BUDGET_EXHAUSTED'; end if; end loop; end if;
  begin insert into public.reward_claims(campaign_id,user_id,server_id,n,via) values(c.id,sp.user_id,sp.server_id,cnt+1,p_via);
  exception when unique_violation then raise exception 'ALREADY_CLAIMED'; end;
  r:=public._grant_bundle(sp.user_id,sp.server_id,c.bundle,'reward','rw:'||c.id::text||':'||(cnt+1)::text,jsonb_build_object('campaign',c.id,'via',p_via));
  update public.reward_claims set applied=r->'applied' where campaign_id=c.id and user_id=sp.user_id and server_id=sp.server_id and reward_claims.n=cnt+1;
  sp2:=c.spent; for k in select jsonb_object_keys(c.bundle-'items') loop sp2:=sp2||jsonb_build_object(k,coalesce((sp2->>k)::numeric,0)+(c.bundle->>k)::numeric); end loop;
  update public.reward_campaigns set spent=sp2,recipients=recipients+case when cnt=0 then 1 else 0 end where id=c.id;
  return jsonb_build_object('campaign',c.id,'name',c.name,'applied',r->'applied','version',r->'version');
end $$;
create or replace function public.player_reward_claim(p_campaign uuid,p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare sp public.server_players;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server; if not found then raise exception 'NOT_JOINED'; end if;
  return public._claim_campaign(p_campaign,sp,'manual'); end $$;
create or replace function public.player_redeem_code(p_code text,p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare sp public.server_players; rc public.reward_codes; r jsonb; tries int;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select count(*) into tries from public.code_attempts where user_id=auth.uid() and at>now()-interval '1 hour' and not ok;
  if tries>=public.setting('code_redeem_hour') then raise exception 'RATE_LIMIT'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server; if not found then raise exception 'NOT_JOINED'; end if;
  select * into rc from public.reward_codes where code_hash=encode(sha256(convert_to(upper(btrim(coalesce(p_code,''))),'UTF8')),'hex') for update;
  if not found or not rc.active or (rc.expires_at is not null and rc.expires_at<=now()) or rc.uses>=rc.max_uses then
    insert into public.code_attempts(user_id,ok) values(auth.uid(),false); return jsonb_build_object('error','BAD_CODE'); end if;
  r:=public._claim_campaign(rc.campaign_id,sp,'code');
  update public.reward_codes set uses=uses+1 where id=rc.id; insert into public.code_attempts(user_id,ok) values(auth.uid(),true);
  return r; end $$;
create or replace function public.player_mission_claim(p_mission uuid,p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare m public.missions; sp public.server_players; pr jsonb; per text; r jsonb;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server for update; if not found then raise exception 'NOT_JOINED'; end if;
  if (select banned from public.profiles where id=auth.uid()) then raise exception 'BANNED'; end if;
  select * into m from public.missions where id=p_mission; if not found or m.state<>'published' or m.starts_at>now() or (m.ends_at is not null and m.ends_at<=now()) then raise exception 'MISSION_INACTIVE'; end if;
  if not public._target_match(m.target,sp) then raise exception 'NOT_ELIGIBLE'; end if;
  if m.prereq is not null and not exists(select 1 from public.mission_claims c where c.mission_id=m.prereq and c.user_id=sp.user_id and c.server_id=sp.server_id) then raise exception 'PREREQ_REQUIRED'; end if;
  per:=public._mission_period(m);
  if exists(select 1 from public.mission_claims where mission_id=m.id and user_id=sp.user_id and server_id=sp.server_id and period=per) then raise exception 'ALREADY_CLAIMED'; end if;
  pr:=public._mission_progress(m,sp); if not (pr->>'complete')::boolean then raise exception 'NOT_COMPLETE'; end if;
  begin insert into public.mission_claims(mission_id,user_id,server_id,period,reward) values(m.id,sp.user_id,sp.server_id,per,m.reward);
  exception when unique_violation then raise exception 'ALREADY_CLAIMED'; end;
  r:=public._grant_bundle(sp.user_id,sp.server_id,m.reward,'mission','ms:'||m.id::text||':'||per,jsonb_build_object('mission',m.id,'period',per));
  return jsonb_build_object('mission',m.id,'applied',r->'applied','version',r->'version'); end $$;
create or replace function public.player_event_respond(p_event uuid,p_server uuid,p_choice text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare e public.live_events; sp public.server_players; w record; ch jsonb; eff jsonb; b jsonb:='{}'; r jsonb; x jsonb;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server; if not found then raise exception 'NOT_JOINED'; end if;
  if (select banned from public.profiles where id=auth.uid()) then raise exception 'BANNED'; end if;
  select * into e from public.live_events where id=p_event and state='published'; if not found then raise exception 'EVENT_INACTIVE'; end if;
  select * into w from public._event_window(e); if w.occ<0 then raise exception 'EVENT_INACTIVE'; end if;
  if not public._target_match(e.target,sp) then raise exception 'NOT_ELIGIBLE'; end if;
  if jsonb_array_length(e.choices)>0 then select c into ch from jsonb_array_elements(e.choices) c where c->>'id'=p_choice; if ch is null then raise exception 'BAD_CHOICE'; end if; eff:=ch->'effects';
  else if coalesce(p_choice,'ok')<>'ok' then raise exception 'BAD_CHOICE'; end if; eff:=(select coalesce(jsonb_agg(z),'[]') from jsonb_array_elements(e.effects) z where z->>'type'='resource'); end if;
  begin insert into public.live_event_responses(event_id,occ,user_id,server_id,choice) values(e.id,w.occ,sp.user_id,sp.server_id,coalesce(p_choice,'ok'));
  exception when unique_violation then raise exception 'ALREADY_RESPONDED'; end;
  for x in select * from jsonb_array_elements(coalesce(eff,'[]')) loop if x->>'type'='resource' then b:=b||jsonb_build_object(x->>'resource',coalesce((b->>(x->>'resource'))::numeric,0)+(x->>'amount')::numeric); end if; end loop;
  if b<>'{}'::jsonb then r:=public._grant_bundle(sp.user_id,sp.server_id,b,'event','ev:'||e.id::text||':'||w.occ,jsonb_build_object('event',e.id,'occ',w.occ,'choice',p_choice));
    update public.live_event_responses set result=r->'applied' where event_id=e.id and occ=w.occ and user_id=sp.user_id and server_id=sp.server_id; end if;
  return jsonb_build_object('event',e.id,'choice',coalesce(p_choice,'ok'),'applied',coalesce(r->'applied','{}'),'version',r->'version','outcome',ch->>'outcome_ar'); end $$;

-- ===== محتوى اللاعب في نداء واحد (يُطبّق الجوائز التلقائية ويُفعّل الأحداث المستحقة)
create or replace function public.player_content(p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare sp public.server_players; c record; auto jsonb:='[]'; r jsonb;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server; if not found then raise exception 'NOT_JOINED'; end if;
  perform public._activate_due_events(); perform public._apply_server_schedule();
  if not (select banned from public.profiles where id=auth.uid()) then
    for c in select id from public.reward_campaigns rc where state='active' and auto_claim and (expires_at is null or expires_at>now())
       and not exists(select 1 from public.reward_claims x where x.campaign_id=rc.id and x.user_id=sp.user_id) loop
      begin r:=public._claim_campaign(c.id,sp,'auto'); auto:=auto||jsonb_build_array(r); exception when others then null; end;
    end loop;
    select * into sp from public.server_players where id=sp.id;
  end if;
  return jsonb_build_object('now',now(),'version',sp.state_version,'auto_rewards',auto,
    'events',(select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'title_ar',e.title_ar,'title_en',e.title_en,'desc_ar',e.desc_ar,'banner',e.banner,'category',e.category,'importance',e.importance,
        'ends_at',(public._event_window(e)).occ_end,'choices',(select coalesce(jsonb_agg(jsonb_build_object('id',ch->>'id','label_ar',ch->>'label_ar','label_en',ch->>'label_en')),'[]') from jsonb_array_elements(e.choices) ch),
        'has_effects',exists(select 1 from jsonb_array_elements(e.effects) z where z->>'type'='resource'),
        'responded',(select r2.choice from public.live_event_responses r2 where r2.event_id=e.id and r2.occ=(public._event_window(e)).occ and r2.user_id=sp.user_id and r2.server_id=sp.server_id)) order by e.importance desc,e.starts_at),'[]')
       from public.live_events e where e.state='published' and (public._event_window(e)).occ>=0 and public._target_match(e.target,sp)),
    'missions',(select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'name_ar',m.name_ar,'name_en',m.name_en,'desc_ar',m.desc_ar,'icon',m.icon,'category',m.category,'difficulty',m.difficulty,'repeat',m.repeat,'reward',m.reward,'ends_at',m.ends_at,
        'progress',public._mission_progress(m,sp),'claimed',exists(select 1 from public.mission_claims x where x.mission_id=m.id and x.user_id=sp.user_id and x.server_id=sp.server_id and x.period=public._mission_period(m)),
        'locked',m.prereq is not null and not exists(select 1 from public.mission_claims x where x.mission_id=m.prereq and x.user_id=sp.user_id and x.server_id=sp.server_id)) order by m.chain nulls last,m.chain_seq nulls last,m.created_at),'[]')
       from public.missions m where m.state='published' and m.starts_at<=now() and (m.ends_at is null or m.ends_at>now()) and public._target_match(m.target,sp)),
    'rewards',(select coalesce(jsonb_agg(jsonb_build_object('id',rc.id,'name',rc.name,'bundle',rc.bundle,'expires_at',rc.expires_at)),'[]') from public.reward_campaigns rc
       where rc.state='active' and not rc.auto_claim and rc.kind<>'promo' and (rc.expires_at is null or rc.expires_at>now()) and (rc.max_recipients is null or rc.recipients<rc.max_recipients)
       and (select count(*) from public.reward_claims x where x.campaign_id=rc.id and x.user_id=sp.user_id)<rc.claims_per_user and public._audience_match(rc.audience,sp)),
    'items',(select coalesce(jsonb_agg(jsonb_build_object('type',item_type,'id',item_id)),'[]') from public.player_items where user_id=sp.user_id),
    'unread',(select count(*) from jsonb_array_elements(public.my_notifications(p_server,100)) n where not (n->>'read')::boolean));
end $$;

grant execute on function public.admin_event_save(uuid,jsonb,text), public.admin_event_state(uuid,text,text), public.admin_events(), public.admin_event_preview(jsonb),
  public.admin_mission_save(uuid,jsonb,text), public.admin_mission_state(uuid,text,text), public.admin_missions(),
  public.admin_reward_save(uuid,jsonb), public.admin_reward_preview(jsonb,jsonb), public.admin_reward_state(uuid,text,text), public.admin_rewards(), public.admin_reward_code(uuid,text,int,timestamptz), public.admin_grant_player(uuid,uuid,jsonb,text,text),
  public.player_reward_claim(uuid,uuid), public.player_redeem_code(text,uuid), public.player_mission_claim(uuid,uuid), public.player_event_respond(uuid,uuid,text), public.player_content(uuid) to authenticated;
revoke execute on function public._res_keys(), public._validate_bundle(jsonb,boolean), public._grant_bundle(uuid,uuid,jsonb,text,text,jsonb), public._validate_target(jsonb), public._target_match(jsonb,public.server_players),
  public._validate_effects(jsonb,boolean), public._validate_choices(jsonb), public._event_window(public.live_events,timestamptz), public._event_status(public.live_events), public._activate_due_events(), public._event_norm(jsonb),
  public._validate_conditions(jsonb), public._mission_period(public.missions,timestamptz), public._mission_period_start(public.missions,timestamptz), public._cond_value(jsonb,public.server_players,timestamptz),
  public._mission_progress(public.missions,public.server_players), public._validate_audience(jsonb), public._audience_match(jsonb,public.server_players), public._claim_campaign(uuid,public.server_players,text) from public, anon, authenticated;
grant execute on all functions in schema public to service_role;

-- لا تنفيذ لأي دالة من الدور العام أو الزائر (Supabase يمنح PUBLIC افتراضيًا عند الإنشاء)
revoke execute on all functions in schema public from public, anon;

-- ======================== 0013_admin_business.sql (sha256:d70738f0902d) ========================
-- EMPIRE X — 0013: واجهات القراءة للوحة (المؤشرات، اللاعبون، السيرفرات) + الاقتصاد، المتجر والمالية، الدعم، التحليلات، الدول، حالة اللعبة.
-- إضافي وآمن للتكرار. لا بوابات دفع ولا معاملات وهمية. المؤشرات غير المتوفرة تُعاد null (لا تُعرض صفرًا).

-- ===== الدول (بيانات عامة منفصلة عن تقدم اللاعبين)
create table if not exists public.game_countries(code text primary key check (code ~ '^[a-z]{2}$'), name_ar text not null, name_en text not null default '', flag text not null default '',
  government text, population bigint, resources jsonb not null default '[]', sectors jsonb not null default '[]', companies jsonb not null default '[]', sports jsonb not null default '[]',
  indicators jsonb not null default '{}', national_days jsonb not null default '[]', perks jsonb not null default '[]', enabled boolean not null default true, updated_by uuid, updated_at timestamptz not null default now());
alter table public.game_countries enable row level security; revoke all on public.game_countries from anon, authenticated;
insert into public.game_countries(code,name_ar,flag) values
 ('is','آيسلندا','🇮🇸'),
 ('az','أذربيجان','🇦🇿'),
 ('tf','أراض فرنسية جنوبية وأنتارتيكية','🇹🇫'),
 ('am','أرمينيا','🇦🇲'),
 ('au','أستراليا','🇦🇺'),
 ('af','أفغانستان','🇦🇫'),
 ('al','ألبانيا','🇦🇱'),
 ('de','ألمانيا','🇩🇪'),
 ('ao','أنغولا','🇦🇴'),
 ('uz','أوزبكستان','🇺🇿'),
 ('ug','أوغندا','🇺🇬'),
 ('ua','أوكرانيا','🇺🇦'),
 ('ie','أيرلندا','🇮🇪'),
 ('et','إثيوبيا','🇪🇹'),
 ('er','إريتريا','🇪🇷'),
 ('es','إسبانيا','🇪🇸'),
 ('ee','إستونيا','🇪🇪'),
 ('il','إسرائيل','🇮🇱'),
 ('id','إندونيسيا','🇮🇩'),
 ('ir','إيران','🇮🇷'),
 ('it','إيطاليا','🇮🇹'),
 ('ar','الأرجنتين','🇦🇷'),
 ('jo','الأردن','🇯🇴'),
 ('uy','الأوروغواي','🇺🇾'),
 ('ec','الإكوادور','🇪🇨'),
 ('ae','الإمارات العربية المتحدة','🇦🇪'),
 ('br','البرازيل','🇧🇷'),
 ('pt','البرتغال','🇵🇹'),
 ('ba','البوسنة والهرسك','🇧🇦'),
 ('me','الجبل الأسود','🇲🇪'),
 ('dz','الجزائر','🇩🇿'),
 ('dk','الدنمارك','🇩🇰'),
 ('sa','السعودية','🇸🇦'),
 ('sv','السلفادور','🇸🇻'),
 ('sn','السنغال','🇸🇳'),
 ('sd','السودان','🇸🇩'),
 ('se','السويد','🇸🇪'),
 ('eh','الصحراء الغربية','🇪🇭'),
 ('so','الصومال','🇸🇴'),
 ('cn','الصين','🇨🇳'),
 ('iq','العراق','🇮🇶'),
 ('ga','الغابون','🇬🇦'),
 ('ph','الفلبين','🇵🇭'),
 ('cm','الكاميرون','🇨🇲'),
 ('kw','الكويت','🇰🇼'),
 ('hu','المجر','🇭🇺'),
 ('ma','المغرب','🇲🇦'),
 ('mx','المكسيك','🇲🇽'),
 ('gb','المملكة المتحدة','🇬🇧'),
 ('no','النرويج','🇳🇴'),
 ('at','النمسا','🇦🇹'),
 ('ne','النيجر','🇳🇪'),
 ('in','الهند','🇮🇳'),
 ('us','الولايات المتحدة','🇺🇸'),
 ('jp','اليابان','🇯🇵'),
 ('ye','اليمن','🇾🇪'),
 ('gr','اليونان','🇬🇷'),
 ('pg','بابوا غينيا الجديدة','🇵🇬'),
 ('py','باراغواي','🇵🇾'),
 ('pk','باكستان','🇵🇰'),
 ('bs','باهاماس','🇧🇸'),
 ('bn','بروناي','🇧🇳'),
 ('be','بلجيكا','🇧🇪'),
 ('bg','بلغاريا','🇧🇬'),
 ('bz','بليز','🇧🇿'),
 ('bd','بنغلاديش','🇧🇩'),
 ('pa','بنما','🇵🇦'),
 ('bj','بنين','🇧🇯'),
 ('bt','بوتان','🇧🇹'),
 ('bw','بوتسوانا','🇧🇼'),
 ('pr','بورتوريكو','🇵🇷'),
 ('bf','بوركينا فاسو','🇧🇫'),
 ('mm','بورما','🇲🇲'),
 ('bi','بوروندي','🇧🇮'),
 ('pl','بولندا','🇵🇱'),
 ('bo','بوليفيا','🇧🇴'),
 ('pe','بيرو','🇵🇪'),
 ('tz','تانزانيا','🇹🇿'),
 ('th','تايلاند','🇹🇭'),
 ('tw','تايوان','🇹🇼'),
 ('tm','تركمانستان','🇹🇲'),
 ('tr','تركيا','🇹🇷'),
 ('tt','ترينيداد وتوباغو','🇹🇹'),
 ('td','تشاد','🇹🇩'),
 ('cl','تشيلي','🇨🇱'),
 ('tg','توغو','🇹🇬'),
 ('tn','تونس','🇹🇳'),
 ('tl','تيمور الشرقية','🇹🇱'),
 ('jm','جامايكا','🇯🇲'),
 ('gl','جرينلاند','🇬🇱'),
 ('sb','جزر سليمان','🇸🇧'),
 ('fk','جزر فوكلاند','🇫🇰'),
 ('cf','جمهورية أفريقيا الوسطى','🇨🇫'),
 ('cz','جمهورية التشيك','🇨🇿'),
 ('do','جمهورية الدومينيكان','🇩🇴'),
 ('cg','جمهورية الكونغو','🇨🇬'),
 ('cd','جمهورية الكونغو الديمقراطية','🇨🇩'),
 ('za','جنوب أفريقيا','🇿🇦'),
 ('ss','جنوب السودان','🇸🇸'),
 ('ge','جورجيا','🇬🇪'),
 ('dj','جيبوتي','🇩🇯'),
 ('rw','رواندا','🇷🇼'),
 ('ru','روسيا','🇷🇺'),
 ('by','روسيا البيضاء','🇧🇾'),
 ('ro','رومانيا','🇷🇴'),
 ('zm','زامبيا','🇿🇲'),
 ('zw','زيمبابوي','🇿🇼'),
 ('ci','ساحل العاج','🇨🇮'),
 ('lk','سريلانكا','🇱🇰'),
 ('sk','سلوفاكيا','🇸🇰'),
 ('si','سلوفينيا','🇸🇮'),
 ('sz','سوازيلاند','🇸🇿'),
 ('sy','سوريا','🇸🇾'),
 ('sr','سورينام','🇸🇷'),
 ('ch','سويسرا','🇨🇭'),
 ('sl','سيراليون','🇸🇱'),
 ('rs','صربيا','🇷🇸'),
 ('tj','طاجيكستان','🇹🇯'),
 ('om','عمان','🇴🇲'),
 ('gm','غامبيا','🇬🇲'),
 ('gh','غانا','🇬🇭'),
 ('gt','غواتيمالا','🇬🇹'),
 ('gy','غيانا','🇬🇾'),
 ('gn','غينيا','🇬🇳'),
 ('gq','غينيا الاستوائية','🇬🇶'),
 ('gw','غينيا بيساو','🇬🇼'),
 ('vu','فانواتو','🇻🇺'),
 ('fr','فرنسا','🇫🇷'),
 ('ps','فلسطين','🇵🇸'),
 ('ve','فنزويلا','🇻🇪'),
 ('fi','فنلندا','🇫🇮'),
 ('vn','فيتنام','🇻🇳'),
 ('fj','فيجي','🇫🇯'),
 ('cy','قبرص','🇨🇾'),
 ('qa','قطر','🇶🇦'),
 ('kg','قيرغيزستان','🇰🇬'),
 ('kz','كازاخستان','🇰🇿'),
 ('nc','كاليدونيا الجديدة','🇳🇨'),
 ('hr','كرواتيا','🇭🇷'),
 ('kh','كمبوديا','🇰🇭'),
 ('ca','كندا','🇨🇦'),
 ('cu','كوبا','🇨🇺'),
 ('kr','كوريا الجنوبية','🇰🇷'),
 ('kp','كوريا الشمالية','🇰🇵'),
 ('cr','كوستاريكا','🇨🇷'),
 ('xk','كوسوفو','🇽🇰'),
 ('co','كولومبيا','🇨🇴'),
 ('ke','كينيا','🇰🇪'),
 ('lv','لاتفيا','🇱🇻'),
 ('la','لاوس','🇱🇦'),
 ('lb','لبنان','🇱🇧'),
 ('lu','لوكسمبورغ','🇱🇺'),
 ('ly','ليبيا','🇱🇾'),
 ('lr','ليبيريا','🇱🇷'),
 ('lt','ليتوانيا','🇱🇹'),
 ('ls','ليسوتو','🇱🇸'),
 ('mw','مالاوي','🇲🇼'),
 ('ml','مالي','🇲🇱'),
 ('my','ماليزيا','🇲🇾'),
 ('mg','مدغشقر','🇲🇬'),
 ('eg','مصر','🇪🇬'),
 ('mk','مقدونيا الشمالية','🇲🇰'),
 ('mn','منغوليا','🇲🇳'),
 ('mr','موريتانيا','🇲🇷'),
 ('mz','موزمبيق','🇲🇿'),
 ('md','مولدوفا','🇲🇩'),
 ('na','ناميبيا','🇳🇦'),
 ('np','نيبال','🇳🇵'),
 ('ng','نيجيريا','🇳🇬'),
 ('ni','نيكاراغوا','🇳🇮'),
 ('nz','نيوزيلندا','🇳🇿'),
 ('ht','هايتي','🇭🇹'),
 ('hn','هندوراس','🇭🇳'),
 ('nl','هولندا','🇳🇱')
on conflict (code) do nothing;

-- ===== حالة اللعبة والخصائص
create table if not exists public.game_flags(key text primary key, value jsonb not null, note text, updated_by uuid, updated_at timestamptz not null default now());
insert into public.game_flags(key,value,note) values ('maintenance_mode','false','وضع الصيانة لكل اللاعبين (المسؤولون يستمرون)'),('registration_open','true','التسجيل والانضمام للاعبين الجدد'),
 ('min_client_version','"0"','أقل إصدار مسموح للعبة'),('update_message','""','رسالة التحديث'),('global_banner','""','تنبيه عام أعلى اللعبة'),
 ('feature_events','true','عرض الأحداث الحية'),('feature_missions','true','عرض المهام'),('feature_rewards','true','الجوائز والأكواد'),('feature_tickets','true','تذاكر الدعم داخل اللعبة')
on conflict (key) do nothing;
alter table public.game_flags enable row level security; revoke all on public.game_flags from anon, authenticated;
insert into public.game_settings(key,value) values ('last_backup_at','null') on conflict (key) do nothing;

-- ===== الاقتصاد
create table if not exists public.econ_snapshots(day date not null, server_id uuid not null, totals jsonb not null, players int not null, primary key(day,server_id));
create table if not exists public.econ_setting_bounds(key text primary key, min numeric not null, max numeric not null, label_ar text not null, impact_ar text not null);
insert into public.econ_setting_bounds(key,min,max,label_ar,impact_ar) values
 ('res_max_hourly',10000,200000,'أقصى زيادة موارد في الساعة','يرفع/يخفض السقف الذي يقبله الخادم لنمو الموارد'),
 ('res_burst',10000,300000,'دفعة استثنائية في الساعة','هامش إضافي للأحداث والمكافآت داخل اللعبة'),
 ('stock_daily_vol',10000,5000000,'حد الشراء اليومي في البورصة','يحد من المراجحة؛ البيع لا يُقيد'),
 ('stock_max_hold',100,100000,'أقصى حيازة لكل سهم','يمنع الاحتكار'),('stock_max_qty',10,10000,'أقصى كمية في العملية','يحد حجم الصفقة الواحدة'),
 ('stock_slip',0.005,0.1,'تحمل تغير السعر','نسبة تغير السعر المسموحة بين العرض والتنفيذ'),('stock_halt',0.1,0.5,'إيقاف التداول عند تغير','يوقف السهم مؤقتًا عند تغير سريع'),
 ('gift_cap_daily',0,100000,'حد الهدايا بين اللاعبين يوميًا','يحد تحويل الموارد بين الحسابات'),('reward_max_each',1000,1000000,'أقصى مورد في جائزة','حد الأمان لحملات الجوائز'),
 ('reward_max_diamonds',0,100000,'أقصى ألماس في جائزة','حد الأمان لحملات الجوائز'),('event_res_max',0,500000,'أقصى أثر موارد لحدث','حد آثار الأحداث'),('event_stock_pct_max',1,30,'أقصى أثر حدث على سهم %','حد تأثير الأحداث على الأسعار')
on conflict (key) do update set min=excluded.min,max=excluded.max,label_ar=excluded.label_ar,impact_ar=excluded.impact_ar;
alter table public.econ_snapshots enable row level security; alter table public.econ_setting_bounds enable row level security; revoke all on public.econ_snapshots, public.econ_setting_bounds from anon, authenticated;

create or replace function public._econ_totals(p_server uuid) returns jsonb language sql stable security definer set search_path=public, pg_temp as $$
  select jsonb_build_object('gold',coalesce(sum((sp.state->'res'->>'gold')::numeric) filter (where sp.state->'res'->>'gold' ~ '^-?[0-9.]+$'),0),
    'food',coalesce(sum((sp.state->'res'->>'food')::numeric) filter (where sp.state->'res'->>'food' ~ '^-?[0-9.]+$'),0),
    'oil',coalesce(sum((sp.state->'res'->>'oil')::numeric) filter (where sp.state->'res'->>'oil' ~ '^-?[0-9.]+$'),0),
    'iron',coalesce(sum((sp.state->'res'->>'iron')::numeric) filter (where sp.state->'res'->>'iron' ~ '^-?[0-9.]+$'),0),
    'diamonds',coalesce(sum(sp.diamonds),0),'players',count(*)) from public.server_players sp where sp.server_id=p_server $$;
create or replace function public.admin_economy() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare s record; d date:=(now() at time zone 'utc')::date;
begin perform public._admin_require('economy.view');
  for s in select id from public.servers loop
    insert into public.econ_snapshots(day,server_id,totals,players) select d,s.id,t,(t->>'players')::int from public._econ_totals(s.id) t on conflict do nothing; end loop;
  return jsonb_build_object(
   'servers',(select coalesce(jsonb_agg(jsonb_build_object('id',sv.id,'name',sv.name,'totals',public._econ_totals(sv.id),
       'week_ago',(select totals from public.econ_snapshots e where e.server_id=sv.id and e.day<=d-7 order by day desc limit 1),
       'first_snapshot',(select min(day) from public.econ_snapshots e where e.server_id=sv.id))),'[]') from public.servers sv),
   'ledger_24h',(select coalesce(jsonb_object_agg(kind,c),'{}') from (select kind,count(*) c from public.econ_ledger where created_at>now()-interval '1 day' group by kind) q),
   'ledger_7d',(select coalesce(jsonb_object_agg(kind,c),'{}') from (select kind,count(*) c from public.econ_ledger where created_at>now()-interval '7 days' group by kind) q),
   'top_stocks_7d',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select detail->>'sym' sym,count(*) n,sum(coalesce((detail->>'amount')::numeric,0)) volume from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>now()-interval '7 days' group by 1 order by 2 desc limit 10) q),
   'prices',(select coalesce(jsonb_agg(jsonb_build_object('server',ss.server_id,'sym',ss.sym,'kind',c.kind,'perf',ss.perf,'net_shares',ss.net_shares,'price',round(c.base*ss.perf,2))),'[]') from public.stock_state ss join public.stock_catalog c using(sym)),
   'granted_7d',(select coalesce(jsonb_object_agg(kind,tot),'{}') from (select kind,jsonb_object_agg(k,v) tot from (select l.kind,k,sum(v::numeric) v from public.econ_ledger l,jsonb_each_text(coalesce(l.result->'applied',l.result)-'items'-'version') e(k,v)
       where l.kind in ('reward','mission','event','admin_gift','admin_adjust') and l.created_at>now()-interval '7 days' and v ~ '^-?[0-9.]+$' group by 1,2) z group by kind) q),
   'suspicious',jsonb_build_object('flagged',(select count(*) from public.server_players where flagged),'save_rejected_24h',(select count(*) from public.audit_log where action='save_rejected' and created_at>now()-interval '1 day'),
      'near_daily_cap',(select coalesce(jsonb_agg(q),'[]') from (select user_id,sum((detail->>'amount')::numeric) vol from public.econ_ledger where kind='stock_buy' and created_at>now()-interval '1 day' group by 1 having sum((detail->>'amount')::numeric)>0.8*public.setting('stock_daily_vol') limit 20) q)),
   'event_effects',(select coalesce(jsonb_agg(jsonb_build_object('event',e.id,'title',e.title_ar,'effects',e.effects,'applied',(select count(*) from public.live_event_applied a where a.event_id=e.id))),'[]') from public.live_events e where exists(select 1 from jsonb_array_elements(e.effects) z where z->>'type'='stock')),
   'settings',(select jsonb_agg(jsonb_build_object('key',b.key,'value',(select value from public.game_settings g where g.key=b.key),'min',b.min,'max',b.max,'label',b.label_ar,'impact',b.impact_ar) order by b.key) from public.econ_setting_bounds b),
   'enforcement',jsonb_build_object('econ_enforce_shares',(select value from public.game_settings where key='econ_enforce_shares'),'editable',false));
end $$;
create or replace function public.admin_econ_preview(p_key text,p_value numeric) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare b public.econ_setting_bounds; cur numeric;
begin perform public._admin_require('economy.view');
  select * into b from public.econ_setting_bounds where key=p_key; if not found then return jsonb_build_object('error','UNKNOWN_SETTING'); end if;
  cur:=public.setting(p_key);
  return jsonb_build_object('key',p_key,'current',cur,'new',p_value,'change_pct',case when cur<>0 then round(100*(p_value-cur)/cur,1) end,'in_range',p_value between b.min and b.max,'min',b.min,'max',b.max,'impact',b.impact_ar); end $$;
create or replace function public.admin_econ_set(p_key text,p_value numeric,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare b public.econ_setting_bounds; rs text:=public._admin_reason(p_reason); old jsonb;
begin perform public._admin_require('economy.settings'); perform public._admin_rate('econ_set',30);
  if p_key='econ_enforce_shares' then raise exception 'REQUIRES_SEPARATE_APPROVAL'; end if;
  select * into b from public.econ_setting_bounds where key=p_key; if not found then raise exception 'UNKNOWN_SETTING'; end if;
  if p_value is null or p_value<b.min or p_value>b.max then raise exception 'OUT_OF_RANGE'; end if;
  select value into old from public.game_settings where key=p_key;
  insert into public.game_settings(key,value) values(p_key,to_jsonb(p_value)) on conflict(key) do update set value=excluded.value;
  perform public._admin_audit('economy.setting','setting',p_key,jsonb_build_object('value',old),jsonb_build_object('value',p_value),rs); end $$;

-- ===== المتجر والمالية (إدارة الكتالوج والسجلات فقط؛ لا بوابة دفع)
create table if not exists public.store_products(id text primary key check (id ~ '^[a-z0-9_-]{2,40}$'), name_ar text not null, name_en text not null default '',
  kind text not null check (kind in ('diamonds','bundle','welcome','seasonal','offer')), price_sar numeric not null check (price_sar>=0 and price_sar<=10000), diamonds int not null default 0 check (diamonds between 0 and 1000000),
  bundle jsonb not null default '{}', discount_pct int not null default 0 check (discount_pct between 0 and 90), starts_at timestamptz, ends_at timestamptz, active boolean not null default false, sort int not null default 0,
  updated_by uuid, updated_at timestamptz not null default now());
create table if not exists public.store_promos(id uuid primary key default gen_random_uuid(), code_hash text not null unique, hint text, pct int not null check (pct between 1 and 90), max_uses int not null default 100, uses int not null default 0,
  expires_at timestamptz, active boolean not null default true, created_by uuid, created_at timestamptz not null default now());
create table if not exists public.refund_requests(id bigserial primary key, purchase_id uuid not null references public.purchases(id), user_id uuid not null, reason text not null, status text not null default 'requested' check (status in ('requested','approved','rejected')),
  handled_by uuid, handled_at timestamptz, note text, created_at timestamptz not null default now(), unique(purchase_id));
alter table public.store_products enable row level security; alter table public.store_promos enable row level security; alter table public.refund_requests enable row level security;
revoke all on public.store_products, public.store_promos, public.refund_requests from anon, authenticated;
create or replace function public.admin_store() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('store.view');
  return jsonb_build_object('products',(select coalesce(jsonb_agg(to_jsonb(p) order by sort,id),'[]') from public.store_products p),
    'promos',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'hint',hint,'pct',pct,'max_uses',max_uses,'uses',uses,'expires_at',expires_at,'active',active) order by created_at desc),'[]') from public.store_promos)); end $$;
create or replace function public.admin_store_save(p jsonb,p_reason text default null) returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.store_products; b jsonb:='{}';
begin perform public._admin_require('store.edit');
  if p->>'id' !~ '^[a-z0-9_-]{2,40}$' or char_length(btrim(coalesce(p->>'name_ar',''))) not between 2 and 80 then raise exception 'BAD_VALUE'; end if;
  if p ? 'bundle' and p->'bundle'<>'{}'::jsonb then b:=public._validate_bundle(p->'bundle',false); end if;
  if coalesce((p->>'active')::boolean,false) and not public.admin_has('store.publish') then raise exception 'FORBIDDEN:store.publish'; end if;
  select * into old from public.store_products where id=p->>'id';
  insert into public.store_products(id,name_ar,name_en,kind,price_sar,diamonds,bundle,discount_pct,starts_at,ends_at,active,sort,updated_by)
  values(p->>'id',btrim(p->>'name_ar'),coalesce(p->>'name_en',''),coalesce(p->>'kind','diamonds'),(p->>'price_sar')::numeric,coalesce((p->>'diamonds')::int,0),b,coalesce((p->>'discount_pct')::int,0),
    (p->>'starts_at')::timestamptz,(p->>'ends_at')::timestamptz,coalesce((p->>'active')::boolean,false),coalesce((p->>'sort')::int,0),auth.uid())
  on conflict(id) do update set name_ar=excluded.name_ar,name_en=excluded.name_en,kind=excluded.kind,price_sar=excluded.price_sar,diamonds=excluded.diamonds,bundle=excluded.bundle,discount_pct=excluded.discount_pct,
    starts_at=excluded.starts_at,ends_at=excluded.ends_at,active=excluded.active,sort=excluded.sort,updated_by=auth.uid(),updated_at=now();
  perform public._admin_audit(case when old.id is null then 'store.create' else 'store.edit' end,'product',p->>'id',to_jsonb(old),p,p_reason); return p->>'id'; end $$;
create or replace function public.admin_store_promo(p_code text,p_pct int,p_max int,p_expires timestamptz) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare c text:=upper(btrim(coalesce(p_code,''))); i uuid;
begin perform public._admin_require('store.publish');
  if c='' then c:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,10)); end if; if c !~ '^[A-Z0-9-]{6,32}$' then raise exception 'BAD_CODE'; end if;
  insert into public.store_promos(code_hash,hint,pct,max_uses,expires_at,created_by) values(encode(sha256(convert_to(c,'UTF8')),'hex'),left(c,3)||'…',p_pct,p_max,p_expires,auth.uid()) returning id into i;
  perform public._admin_audit('store.promo','promo',i::text,null,jsonb_build_object('pct',p_pct,'max',p_max,'hint',left(c,3)||'…'),null); return jsonb_build_object('id',i,'code',c);
exception when unique_violation then raise exception 'CODE_EXISTS'; end $$;
create or replace function public.admin_finance(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare since timestamptz:=now()-make_interval(days=>least(greatest(p_days,1),365));
begin perform public._admin_require('finance.view');
  return jsonb_build_object('days',p_days,
   'totals',(select jsonb_build_object('revenue',coalesce(sum(amount_sar) filter (where status='paid'),0),'paid',count(*) filter (where status='paid'),'failed',count(*) filter (where status<>'paid'),'payers',count(distinct user_id) filter (where status='paid')) from public.purchases where created_at>=since),
   'prev_revenue',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=since-(now()-since) and created_at<since),
   'by_day',(select coalesce(jsonb_agg(q order by q.d),'[]') from (select (created_at at time zone 'utc')::date d,sum(amount_sar) filter (where status='paid') revenue,count(*) n from public.purchases where created_at>=since group by 1) q),
   'by_product',(select coalesce(jsonb_agg(q order by q.revenue desc nulls last),'[]') from (select product_id,sum(amount_sar) filter (where status='paid') revenue,count(*) n from public.purchases where created_at>=since group by 1) q),
   'by_server',(select coalesce(jsonb_agg(q),'[]') from (select p.server_id,s.name,sum(p.amount_sar) filter (where p.status='paid') revenue,count(*) n from public.purchases p left join public.servers s on s.id=p.server_id where p.created_at>=since group by 1,2) q),
   'recent',(select coalesce(jsonb_agg(q),'[]') from (select p.id,p.created_at,p.user_id,pr.display_name,p.product_id,p.amount_sar,p.diamonds,p.provider,p.status from public.purchases p left join public.profiles pr on pr.id=p.user_id order by p.created_at desc limit 100) q),
   'refunds',(select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]') from public.refund_requests r)); end $$;
create or replace function public.admin_refund_decide(p_id bigint,p_approve boolean,p_note text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare r public.refund_requests; rs text:=public._admin_reason(p_note);
begin perform public._admin_require('finance.refunds');
  select * into r from public.refund_requests where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if; if r.status<>'requested' then raise exception 'ALREADY_DECIDED'; end if;
  update public.refund_requests set status=case when p_approve then 'approved' else 'rejected' end,handled_by=auth.uid(),handled_at=now(),note=rs where id=p_id;
  perform public._admin_audit('finance.refund','refund',p_id::text,jsonb_build_object('status',r.status),jsonb_build_object('status',case when p_approve then 'approved' else 'rejected' end,'note','القرار يُسجَّل فقط؛ الاسترداد الفعلي يتم عبر مزود الدفع'),rs); end $$;

-- ===== الدعم الفني
create table if not exists public.tickets(id bigserial primary key, ref text unique, user_id uuid not null, server_id uuid, category text not null check (category in ('complaint','report','bug','account','purchase','cheat','chat')),
  subject text not null, status text not null default 'open' check (status in ('open','pending','resolved','closed')), priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  assignee uuid, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), first_response_at timestamptz, resolved_at timestamptz);
create table if not exists public.ticket_messages(id bigserial primary key, ticket_id bigint not null references public.tickets(id) on delete cascade, author uuid not null, staff boolean not null default false, internal boolean not null default false, body text not null, created_at timestamptz not null default now());
alter table public.tickets enable row level security; alter table public.ticket_messages enable row level security; revoke all on public.tickets, public.ticket_messages from anon, authenticated;
create or replace function public.player_ticket_create(p_category text,p_subject text,p_body text,p_server uuid default null) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare i bigint; rf text;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if (select count(*) from public.tickets where user_id=auth.uid() and created_at>now()-interval '1 day')>=5 then raise exception 'RATE_LIMIT'; end if;
  if p_category not in ('complaint','report','bug','account','purchase','cheat','chat') then raise exception 'BAD_VALUE'; end if;
  if char_length(btrim(coalesce(p_subject,''))) not between 3 and 120 or char_length(btrim(coalesce(p_body,''))) not between 5 and 4000 then raise exception 'BAD_TEXT'; end if;
  insert into public.tickets(user_id,server_id,category,subject) values(auth.uid(),p_server,p_category,btrim(p_subject)) returning id into i;
  rf:='EX-T-'||lpad(i::text,6,'0'); update public.tickets set ref=rf where id=i;
  insert into public.ticket_messages(ticket_id,author,body) values(i,auth.uid(),btrim(p_body));
  return jsonb_build_object('id',i,'ref',rf); end $$;
create or replace function public.player_tickets() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'ref',t.ref,'category',t.category,'subject',t.subject,'status',t.status,'updated_at',t.updated_at,
    'messages',(select coalesce(jsonb_agg(jsonb_build_object('staff',m.staff,'body',m.body,'at',m.created_at) order by m.id),'[]') from public.ticket_messages m where m.ticket_id=t.id and not m.internal)) order by t.updated_at desc),'[]')
    from public.tickets t where t.user_id=auth.uid()); end $$;
create or replace function public.player_ticket_reply(p_ticket bigint,p_body text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if not exists(select 1 from public.tickets where id=p_ticket and user_id=auth.uid() and status<>'closed') then raise exception 'NOT_FOUND'; end if;
  if char_length(btrim(coalesce(p_body,''))) not between 1 and 4000 then raise exception 'BAD_TEXT'; end if;
  insert into public.ticket_messages(ticket_id,author,body) values(p_ticket,auth.uid(),btrim(p_body)); update public.tickets set updated_at=now(),status=case when status='resolved' then 'open' else status end where id=p_ticket; end $$;
create or replace function public.admin_tickets(p_status text default null,p_assignee uuid default null,p_limit int default 200) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('support.view');
  return jsonb_build_object('tickets',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'ref',t.ref,'user_id',t.user_id,'player',p.display_name,'public_id',p.public_id,'category',t.category,'subject',t.subject,'status',t.status,'priority',t.priority,
      'assignee',t.assignee,'assignee_name',(select display_name from public.profiles where id=t.assignee),'created_at',t.created_at,'updated_at',t.updated_at,'first_response_at',t.first_response_at,
      'messages',(select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'staff',m.staff,'internal',m.internal,'body',m.body,'at',m.created_at,'author',(select display_name from public.profiles where id=m.author)) order by m.id),'[]') from public.ticket_messages m where m.ticket_id=t.id))
      order by case t.priority when 'urgent' then 0 when 'high' then 1 when 'normal' then 2 else 3 end,t.updated_at desc),'[]')
     from (select * from public.tickets where (p_status is null or status=p_status) and (p_assignee is null or assignee=p_assignee) order by updated_at desc limit least(greatest(p_limit,1),500)) t left join public.profiles p on p.id=t.user_id),
   'report',jsonb_build_object('open',(select count(*) from public.tickets where status in ('open','pending')),'resolved_7d',(select count(*) from public.tickets where resolved_at>now()-interval '7 days'),
     'avg_first_response_min',(select round(avg(extract(epoch from first_response_at-created_at)/60)) from public.tickets where first_response_at is not null and created_at>now()-interval '30 days'),
     'by_agent',(select coalesce(jsonb_agg(q),'[]') from (select m.author,p.display_name,count(*) replies from public.ticket_messages m left join public.profiles p on p.id=m.author where m.staff and m.created_at>now()-interval '30 days' group by 1,2) q)),
   'chat_reports_open',(select count(*) from public.reports where status='open')); end $$;
create or replace function public.admin_ticket_reply(p_ticket bigint,p_body text,p_internal boolean default false) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare t public.tickets;
begin perform public._admin_require('support.reply');
  select * into t from public.tickets where id=p_ticket for update; if not found then raise exception 'NOT_FOUND'; end if;
  if char_length(btrim(coalesce(p_body,''))) not between 1 and 4000 then raise exception 'BAD_TEXT'; end if;
  insert into public.ticket_messages(ticket_id,author,staff,internal,body) values(p_ticket,auth.uid(),true,coalesce(p_internal,false),btrim(p_body));
  update public.tickets set updated_at=now(),first_response_at=case when not coalesce(p_internal,false) then coalesce(first_response_at,now()) else first_response_at end,status=case when not coalesce(p_internal,false) and status='open' then 'pending' else status end where id=p_ticket;
  if not coalesce(p_internal,false) then perform public._notify('player',t.user_id,t.server_id,null,null,'message','💬 رد على تذكرتك '||t.ref,left(btrim(p_body),300),null,null,'ticket',p_ticket::text); end if;
  perform public._admin_audit('support.reply','ticket',p_ticket::text,null,jsonb_build_object('internal',coalesce(p_internal,false)),null); end $$;
create or replace function public.admin_ticket_update(p_ticket bigint,p_status text,p_priority text,p_assignee uuid,p_reason text default null) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare t public.tickets;
begin perform public._admin_require('support.reply');
  select * into t from public.tickets where id=p_ticket for update; if not found then raise exception 'NOT_FOUND'; end if;
  if p_assignee is distinct from t.assignee then perform public._admin_require('support.assign'); if p_assignee is not null and not exists(select 1 from public.admin_members where user_id=p_assignee and active) then raise exception 'BAD_ASSIGNEE'; end if; end if;
  if p_status in ('closed') then perform public._admin_require('support.manage'); else perform public._admin_require('support.reply'); end if;
  if p_status is not null and p_status not in ('open','pending','resolved','closed') or p_priority is not null and p_priority not in ('low','normal','high','urgent') then raise exception 'BAD_VALUE'; end if;
  update public.tickets set status=coalesce(p_status,status),priority=coalesce(p_priority,priority),assignee=case when p_assignee is distinct from t.assignee then p_assignee else assignee end,
    resolved_at=case when p_status in ('resolved','closed') then coalesce(resolved_at,now()) else resolved_at end,updated_at=now() where id=p_ticket;
  perform public._admin_audit('support.update','ticket',p_ticket::text,jsonb_build_object('status',t.status,'priority',t.priority,'assignee',t.assignee),jsonb_build_object('status',coalesce(p_status,t.status),'priority',coalesce(p_priority,t.priority),'assignee',p_assignee),p_reason); end $$;

-- ===== الدول
create or replace function public.admin_countries() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('countries.view');
  return (select coalesce(jsonb_agg(to_jsonb(c)||jsonb_build_object('taken',(select coalesce(jsonb_agg(jsonb_build_object('server',sp.server_id,'player',p.display_name)),'[]') from public.server_players sp left join public.profiles p on p.id=sp.user_id where sp.country_id=c.code)) order by c.name_ar),'[]') from public.game_countries c); end $$;
create or replace function public.admin_country_save(p_code text,p jsonb,p_reason text default null) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.game_countries; k text;
begin perform public._admin_require('countries.edit');
  select * into old from public.game_countries where code=p_code for update; if not found then raise exception 'NOT_FOUND'; end if;
  for k in select jsonb_object_keys(p) loop if k not in ('name_ar','name_en','government','population','resources','sectors','companies','sports','indicators','national_days','perks','enabled') then raise exception 'UNKNOWN_KEY:%',k; end if; end loop;
  if p ? 'population' and ((p->>'population')::numeric<0 or (p->>'population')::numeric>3e9) then raise exception 'OUT_OF_RANGE'; end if;
  if pg_column_size(p)>20000 then raise exception 'TOO_LARGE'; end if;
  update public.game_countries set name_ar=coalesce(nullif(btrim(p->>'name_ar'),''),name_ar),name_en=coalesce(p->>'name_en',name_en),government=coalesce(p->>'government',government),population=coalesce((p->>'population')::bigint,population),
    resources=coalesce(p->'resources',resources),sectors=coalesce(p->'sectors',sectors),companies=coalesce(p->'companies',companies),sports=coalesce(p->'sports',sports),indicators=coalesce(p->'indicators',indicators),
    national_days=coalesce(p->'national_days',national_days),perks=coalesce(p->'perks',perks),enabled=coalesce((p->>'enabled')::boolean,enabled),updated_by=auth.uid(),updated_at=now() where code=p_code;
  perform public._admin_audit('country.edit','country',p_code,to_jsonb(old),p,p_reason); end $$;

-- ===== حالة اللعبة
create or replace function public.game_status() returns jsonb language sql stable security definer set search_path=public, pg_temp as $$
  select coalesce(jsonb_object_agg(key,value),'{}') from public.game_flags where key in ('maintenance_mode','registration_open','min_client_version','update_message','global_banner','feature_events','feature_missions','feature_rewards','feature_tickets') $$;
create or replace function public.admin_game_state() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('game.view'); perform public._apply_server_schedule();
  return jsonb_build_object('flags',(select jsonb_agg(jsonb_build_object('key',key,'value',value,'note',note,'updated_at',updated_at,'by',(select display_name from public.profiles where id=updated_by)) order by key) from public.game_flags),
   'servers',(select jsonb_agg(jsonb_build_object('id',id,'name',name,'status',status,'opens_at',opens_at) order by created_at) from public.servers),
   'errors_24h',(select count(*) from public.error_log where created_at>now()-interval '1 day'),
   'recent_errors',(select coalesce(jsonb_agg(q),'[]') from (select id,created_at,user_id,left(message,200) message from public.error_log order by id desc limit 20) q),
   'save_rejected_24h',(select count(*) from public.audit_log where action='save_rejected' and created_at>now()-interval '1 day'),
   'stock_halts',(select count(*) from public.stock_state ss where public.stock_halted(ss.server_id,ss.sym)),
   'db',jsonb_build_object('size_mb',round(pg_database_size(current_database())/1048576.0,1),'connections',(select count(*) from pg_stat_activity where datname=current_database()),'version',current_setting('server_version'),'now',now()),
   'last_backup',(select value from public.game_settings where key='last_backup_at')); end $$;
create or replace function public.admin_set_flag(p_key text,p_value jsonb,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare old jsonb; rs text:=public._admin_reason(p_reason);
begin if p_key in ('maintenance_mode','registration_open') then perform public._admin_require('game.maintenance'); else perform public._admin_require('game.flags'); end if;
  select value into old from public.game_flags where key=p_key; if not found then raise exception 'UNKNOWN_FLAG'; end if;
  if jsonb_typeof(old) is distinct from jsonb_typeof(p_value) then raise exception 'BAD_VALUE'; end if;
  if jsonb_typeof(p_value)='string' and char_length(p_value#>>'{}')>300 then raise exception 'BAD_VALUE'; end if;
  update public.game_flags set value=p_value,updated_by=auth.uid(),updated_at=now() where key=p_key;
  perform public._admin_audit('game.flag','flag',p_key,jsonb_build_object('value',old),jsonb_build_object('value',p_value),rs); end $$;

-- ===== لوحة المؤشرات
create or replace function public._tracking_since() returns date language sql stable security definer set search_path=public, pg_temp as $$ select min(day) from public.player_activity $$;
create or replace function public.admin_dashboard(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare d int:=least(greatest(coalesce(p_days,30),1),365); since timestamptz:=now()-make_interval(days=>d); prev timestamptz:=since-make_interval(days=>d); ts date;
begin perform public._admin_require('dashboard.view'); perform public._lift_expired_suspensions(); perform public._apply_server_schedule(); perform public._activate_due_events();
  ts:=public._tracking_since();
  return jsonb_build_object('days',d,'generated_at',now(),'tracking_since',ts,
   'accounts',jsonb_build_object('total',(select count(*) from public.profiles),
      'new_today',(select count(*) from public.profiles where created_at>=date_trunc('day',now())),'new_7d',(select count(*) from public.profiles where created_at>now()-interval '7 days'),
      'new_30d',(select count(*) from public.profiles where created_at>now()-interval '30 days'),
      'new_period',(select count(*) from public.profiles where created_at>=since),'new_prev_period',(select count(*) from public.profiles where created_at>=prev and created_at<since)),
   'activity',jsonb_build_object(
      'online_now',(select count(distinct id) from (select id from public.profiles where last_seen>now()-interval '5 minutes' union select user_id from public.server_players where last_saved>now()-interval '5 minutes') o),
      'dau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '1 day'),
      'wau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '7 days'),
      'mau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '30 days'),
      'inactive_30d',(select count(*) from public.profiles p where not exists(select 1 from public.server_players sp where sp.user_id=p.id and sp.last_saved>now()-interval '30 days')),
      'avg_session_min',(select round(avg(extract(epoch from last_at-started_at)/60)::numeric,1) from public.player_sessions where started_at>=since and saves>1),
      'sessions_period',(select count(*) from public.player_sessions where started_at>=since)),
   'moderation',jsonb_build_object('banned',(select count(*) from public.profiles where banned and suspended_until is null),'suspended',(select count(*) from public.profiles where banned and suspended_until is not null),
      'flagged',(select count(*) from public.server_players where flagged),'reports_open',(select count(*) from public.reports where status='open'),'tickets_open',(select count(*) from public.tickets where status in ('open','pending'))),
   'servers',(select jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'status',s.status,'capacity',s.max_players,'players',(select count(*) from public.server_players sp where sp.server_id=s.id),
      'active_24h',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.last_saved>now()-interval '1 day')) order by s.created_at) from public.servers s),
   'countries',jsonb_build_object('per_server',174,'taken',(select count(*) from public.server_players),'capacity_total',(select coalesce(sum(least(max_players,174)),0) from public.servers)),
   'avg_level',(select round(avg(public.state_level(state))::numeric,1) from public.server_players where state is not null),
   'economy',jsonb_build_object('trades_total',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell')),'trades_period',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=since),
      'trades_prev_period',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=prev and created_at<since)),
   'finance',jsonb_build_object('purchases_total',(select count(*) from public.purchases where status='paid'),'revenue_total',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid'),
      'revenue_period',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=since),'revenue_prev_period',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=prev and created_at<since)),
   'content',jsonb_build_object('events_active',(select count(*) from public.live_events e where public._event_status(e)='active'),'events_scheduled',(select count(*) from public.live_events e where public._event_status(e)='scheduled'),
      'missions_live',(select count(*) from public.missions where state='published' and starts_at<=now() and (ends_at is null or ends_at>now())),
      'rewards_claimed',(select count(*) from public.reward_claims)+(select count(*) from public.gift_claims),'rewards_claimed_period',(select count(*) from public.reward_claims where claimed_at>=since),'missions_claimed_period',(select count(*) from public.mission_claims where claimed_at>=since)),
   'system',jsonb_build_object('db_size_mb',round(pg_database_size(current_database())/1048576.0,1),'errors_24h',(select count(*) from public.error_log where created_at>now()-interval '1 day'),
      'save_rejected_24h',(select count(*) from public.audit_log where action='save_rejected' and created_at>now()-interval '1 day'),'maintenance',(select value from public.game_flags where key='maintenance_mode'),
      'econ_enforce_shares',(select value from public.game_settings where key='econ_enforce_shares')),
   'series',jsonb_build_object(
      'signups',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',(select count(*) from public.profiles where created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(date_trunc('day',since),date_trunc('day',now()),interval '1 day') g),
      'active',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',case when ts is null or g::date<ts then null else (select count(distinct user_id) from public.player_activity a where a.day=g::date) end) order by g),'[]') from generate_series(date_trunc('day',since),date_trunc('day',now()),interval '1 day') g),
      'trades',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(date_trunc('day',since),date_trunc('day',now()),interval '1 day') g),
      'revenue',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(date_trunc('day',since),date_trunc('day',now()),interval '1 day') g)));
end $$;

-- ===== اللاعبون
create or replace function public._mask_email(e text) returns text language sql immutable set search_path=public, pg_temp as $$
  select case when e is null or position('@' in e)<2 then null else left(e,1)||'•••@'||split_part(e,'@',2) end $$;
create or replace function public.admin_players_search(p jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare pii boolean:=public.admin_has('players.pii'); q text:=nullif(btrim(coalesce(p->>'q','')),''); lim int:=least(greatest(coalesce((p->>'limit')::int,50),1),200); off int:=greatest(coalesce((p->>'offset')::int,0),0);
  srt text:=coalesce(p->>'sort','created_at'); dir text:=case when lower(coalesce(p->>'dir','desc'))='asc' then 'asc' else 'desc' end; res jsonb; tot int;
begin perform public._admin_require('players.view');
  if srt not in ('created_at','last_active','level','name','violations','spent') then srt:='created_at'; end if;
  with base as (
    select pr.id user_id,pr.display_name name,pr.public_id,pr.banned,pr.suspended_until,pr.warnings,pr.created_at,pr.last_seen,u.email,sp.server_id,s.name server_name,sp.country_id,
      sp.last_saved,sp.violations,sp.flagged,public.state_level(coalesce(sp.state,'{}')) level,
      (select coalesce(sum(amount_sar),0) from public.purchases pu where pu.user_id=pr.id and pu.status='paid') spent,
      greatest(pr.last_seen,sp.last_saved) last_active
    from public.profiles pr left join auth.users u on u.id=pr.id left join public.server_players sp on sp.user_id=pr.id left join public.servers s on s.id=sp.server_id),
  f as (select * from base b where
      (q is null or b.name ilike '%'||q||'%' or b.public_id ilike q||'%' or b.user_id::text=q or (pii and b.email ilike '%'||q||'%'))
      and (p->>'server' is null or b.server_id::text=p->>'server') and (p->>'country' is null or b.country_id=p->>'country')
      and (p->>'level_min' is null or b.level>=(p->>'level_min')::int) and (p->>'level_max' is null or b.level<=(p->>'level_max')::int)
      and (p->>'reg_from' is null or b.created_at>=(p->>'reg_from')::timestamptz) and (p->>'reg_to' is null or b.created_at<(p->>'reg_to')::timestamptz)
      and (p->>'active_within_days' is null or b.last_active>now()-make_interval(days=>(p->>'active_within_days')::int))
      and (p->>'status' is null or (p->>'status'='banned' and b.banned and b.suspended_until is null) or (p->>'status'='suspended' and b.banned and b.suspended_until is not null) or (p->>'status'='active' and not b.banned))
      and (p->>'online' is null or ((p->>'online')::boolean = (b.last_active>now()-interval '5 minutes')))
      and (p->>'flagged' is null or b.flagged=(p->>'flagged')::boolean) and (p->>'min_violations' is null or b.violations>=(p->>'min_violations')::int)
      and (p->>'buyers' is null or ((p->>'buyers')::boolean = (b.spent>0))))
  select (select count(*) from f),(select coalesce(jsonb_agg(jsonb_build_object('user_id',user_id,'name',name,'public_id',public_id,'email',case when pii then email else public._mask_email(email) end,
      'server_id',server_id,'server',server_name,'country',country_id,'level',level,'created_at',created_at,'last_active',last_active,'online',last_active>now()-interval '5 minutes',
      'status',case when banned and suspended_until is null then 'banned' when banned then 'suspended' else 'active' end,'violations',coalesce(violations,0),'flagged',coalesce(flagged,false),'warnings',warnings,'spent',spent)),'[]')
    from (select * from f order by
      case when srt='created_at' and dir='desc' then extract(epoch from created_at) end desc nulls last, case when srt='created_at' and dir='asc' then extract(epoch from created_at) end asc nulls last,
      case when srt='last_active' and dir='desc' then extract(epoch from last_active) end desc nulls last, case when srt='last_active' and dir='asc' then extract(epoch from last_active) end asc nulls last,
      case when srt='level' and dir='desc' then level end desc nulls last, case when srt='level' and dir='asc' then level end asc nulls last,
      case when srt='violations' and dir='desc' then violations end desc nulls last, case when srt='spent' and dir='desc' then spent end desc nulls last,
      case when srt='name' and dir='asc' then name end asc, case when srt='name' and dir='desc' then name end desc
      limit lim offset off) x) into tot,res;
  return jsonb_build_object('total',tot,'rows',res,'pii',pii);
end $$;
create or replace function public.admin_player(p_user uuid) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare pii boolean:=public.admin_has('players.pii'); pr public.profiles; u record;
begin perform public._admin_require('players.view');
  select * into pr from public.profiles where id=p_user; if not found then raise exception 'NO_PLAYER'; end if;
  select email,created_at,last_sign_in_at,coalesce(raw_app_meta_data->>'provider','email') provider into u from auth.users where id=p_user;  -- أعمدة آمنة فقط (لا كلمات مرور ولا رموز)
  return jsonb_build_object(
   'profile',jsonb_build_object('user_id',pr.id,'name',pr.display_name,'public_id',pr.public_id,'avatar',pr.avatar,'banned',pr.banned,'ban_reason',pr.ban_reason,'suspended_until',pr.suspended_until,'warnings',pr.warnings,
      'created_at',pr.created_at,'last_seen',pr.last_seen,'email',case when pii then u.email else public._mask_email(u.email) end,'provider',u.provider,'last_sign_in_at',u.last_sign_in_at,
      'admin_role',(select role from public.admin_members where user_id=pr.id)),
   'servers',(select coalesce(jsonb_agg(jsonb_build_object('server_id',sp.server_id,'server',s.name,'country',sp.country_id,'country_name',(select name_ar from public.game_countries where code=sp.country_id),
      'level',public.state_level(coalesce(sp.state,'{}')),'state_version',sp.state_version,'last_saved',sp.last_saved,'joined_at',sp.created_at,'violations',sp.violations,'flagged',sp.flagged,'diamonds',sp.diamonds,'score',sp.score,
      'res',sp.state->'res','buildings',sp.state->'lv','army',sp.state->'army','army_total',(select coalesce(sum(v::numeric),0) from jsonb_each_text(case when jsonb_typeof(sp.state->'army')='object' then sp.state->'army' else '{}' end) e(k,v) where v ~ '^[0-9.]+$'),
      'territories',(select count(*) from jsonb_object_keys(case when jsonb_typeof(sp.state->'own')='object' then sp.state->'own' else '{}' end)),
      'companies',sp.state->'comp','shares',sp.state->'sh','infra_keys',(select coalesce(jsonb_agg(k),'[]') from jsonb_object_keys(case when jsonb_typeof(sp.state->'inf')='object' then sp.state->'inf' else '{}' end) k),
      'tutorial_done',coalesce((sp.state->>'tutDone')::boolean,false),'state_keys',(select coalesce(jsonb_agg(k),'[]') from jsonb_object_keys(coalesce(sp.state,'{}')) k)) order by sp.created_at),'[]')
      from public.server_players sp left join public.servers s on s.id=sp.server_id where sp.user_id=p_user),
   'trades',(select coalesce(jsonb_agg(jsonb_build_object('at',created_at,'server',server_id,'kind',kind,'detail',detail-'by') order by id desc),'[]') from (select * from public.econ_ledger where user_id=p_user order by id desc limit 100) l),
   'purchases',(select coalesce(jsonb_agg(jsonb_build_object('at',created_at,'product',product_id,'amount_sar',amount_sar,'diamonds',diamonds,'status',status,'provider',provider) order by created_at desc),'[]') from public.purchases where user_id=p_user),
   'missions',(select coalesce(jsonb_agg(jsonb_build_object('mission',m.name_ar,'period',c.period,'at',c.claimed_at,'server',c.server_id) order by c.claimed_at desc),'[]') from public.mission_claims c join public.missions m on m.id=c.mission_id where c.user_id=p_user),
   'missions_open',(select coalesce(jsonb_agg(jsonb_build_object('mission',m.name_ar,'server',sp.server_id,'progress',public._mission_progress(m,sp))),'[]') from public.missions m join public.server_players sp on sp.user_id=p_user
      where m.state='published' and m.starts_at<=now() and (m.ends_at is null or m.ends_at>now()) and public._target_match(m.target,sp)
      and not exists(select 1 from public.mission_claims c where c.mission_id=m.id and c.user_id=p_user and c.server_id=sp.server_id and c.period=public._mission_period(m))),
   'rewards',(select coalesce(jsonb_agg(jsonb_build_object('campaign',c.name,'via',rc.via,'at',rc.claimed_at,'applied',rc.applied) order by rc.claimed_at desc),'[]') from public.reward_claims rc join public.reward_campaigns c on c.id=rc.campaign_id where rc.user_id=p_user),
   'gifts',(select coalesce(jsonb_agg(jsonb_build_object('message',g.message,'payload',g.payload,'at',gc.claimed_at) order by gc.claimed_at desc),'[]') from public.gift_claims gc join public.gifts g on g.id=gc.gift_id where gc.user_id=p_user),
   'items',(select coalesce(jsonb_agg(jsonb_build_object('type',item_type,'id',item_id,'source',source,'at',acquired_at)),'[]') from public.player_items where user_id=p_user),
   'sessions',jsonb_build_object('count',(select count(*) from public.player_sessions where user_id=p_user),'total_min',(select round(coalesce(sum(extract(epoch from last_at-started_at)),0)/60) from public.player_sessions where user_id=p_user),
      'active_days',(select count(distinct day) from public.player_activity where user_id=p_user),'tracking_since',public._tracking_since(),
      'recent',(select coalesce(jsonb_agg(jsonb_build_object('start',started_at,'end',last_at,'saves',saves) order by started_at desc),'[]') from (select * from public.player_sessions where user_id=p_user order by started_at desc limit 20) s)),
   'reports',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'reason',reason,'status',status,'at',created_at) order by created_at desc),'[]') from public.reports where target=p_user),
   'chat_sanctions',(select coalesce(jsonb_agg(jsonb_build_object('kind',kind,'until',until,'reason',reason,'active',until>now()) order by created_at desc),'[]') from public.chat_sanctions where user_id=p_user),
   'notes',(select coalesce(jsonb_agg(jsonb_build_object('body',n.body,'at',n.created_at,'author',(select display_name from public.profiles where id=n.author)) order by n.id desc),'[]') from public.admin_notes n where n.user_id=p_user),
   'admin_actions',(select coalesce(jsonb_agg(jsonb_build_object('at',a.at,'action',a.action,'by',(select display_name from public.profiles where id=a.actor),'role',a.actor_role,'before',a.before,'after',a.after,'reason',a.reason) order by a.id desc),'[]')
      from (select * from public.admin_audit where target_type='player' and target_id=p_user::text order by id desc limit 100) a),
   'tickets',(select coalesce(jsonb_agg(jsonb_build_object('ref',ref,'subject',subject,'status',status,'at',created_at) order by created_at desc),'[]') from public.tickets where user_id=p_user),
   'pii',pii);
end $$;

-- ===== السيرفرات
create or replace function public.admin_servers() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('servers.view'); perform public._apply_server_schedule();
  return (select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'status',s.status,'capacity',s.max_players,'is_private',s.is_private,'has_code',s.join_code is not null,'opens_at',s.opens_at,'season',s.season,'created_at',s.created_at,
    'players',(select count(*) from public.server_players sp where sp.server_id=s.id),'active_24h',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.last_saved>now()-interval '1 day'),
    'active_7d',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.last_saved>now()-interval '7 days'),'flagged',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.flagged),
    'trades_24h',(select count(*) from public.econ_ledger l where l.server_id=s.id and l.kind in ('stock_buy','stock_sell') and l.created_at>now()-interval '1 day'),
    'halted',(select count(*) from public.stock_state ss where ss.server_id=s.id and public.stock_halted(ss.server_id,ss.sym)),
    'errors_24h',(select count(*) from public.error_log e where e.created_at>now()-interval '1 day' and (e.context->>'server'=s.id::text or exists(select 1 from public.server_players sp where sp.server_id=s.id and sp.user_id=e.user_id)))) order by s.created_at),'[]') from public.servers s); end $$;
create or replace function public.admin_server(p_id uuid) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('servers.view');
  if not exists(select 1 from public.servers where id=p_id) then raise exception 'NO_SERVER'; end if;
  return jsonb_build_object('server',(select to_jsonb(s)-'join_code' from public.servers s where id=p_id),
   'players',(select coalesce(jsonb_agg(jsonb_build_object('user_id',sp.user_id,'name',p.display_name,'country',sp.country_id,'level',public.state_level(coalesce(sp.state,'{}')),'last_saved',sp.last_saved,'flagged',sp.flagged) order by sp.last_saved desc nulls last),'[]')
      from public.server_players sp left join public.profiles p on p.id=sp.user_id where sp.server_id=p_id),
   'countries',jsonb_build_object('taken',(select coalesce(jsonb_agg(country_id),'[]') from public.server_players where server_id=p_id),
      'available',(select coalesce(jsonb_agg(code order by name_ar),'[]') from public.game_countries c where c.enabled and not exists(select 1 from public.server_players sp where sp.server_id=p_id and sp.country_id=c.code))),
   'activity_14d',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',(select count(distinct user_id) from public.player_activity a where a.server_id=p_id and a.day=g::date)) order by g),'[]') from generate_series(date_trunc('day',now()-interval '13 days'),date_trunc('day',now()),interval '1 day') g),
   'economy',jsonb_build_object('totals',public._econ_totals(p_id),'ledger_7d',(select coalesce(jsonb_object_agg(kind,c),'{}') from (select kind,count(*) c from public.econ_ledger where server_id=p_id and created_at>now()-interval '7 days' group by kind) q),
      'stocks',(select coalesce(jsonb_agg(jsonb_build_object('sym',ss.sym,'perf',ss.perf,'net',ss.net_shares,'halted',public.stock_halted(ss.server_id,ss.sym))),'[]') from public.stock_state ss where ss.server_id=p_id)),
   'events',(select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'title',e.title_ar,'status',public._event_status(e))),'[]') from public.live_events e where e.target->'servers' ? p_id::text),
   'errors',(select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'message',left(e.message,200))),'[]') from (select * from public.error_log e where exists(select 1 from public.server_players sp where sp.server_id=p_id and sp.user_id=e.user_id) order by id desc limit 30) e),
   'notifications',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'kind',kind,'at',scheduled_at,'canceled',canceled_at is not null) order by id desc),'[]') from (select * from public.notifications where server_id=p_id order by id desc limit 20) n)); end $$;

-- ===== التحليلات (من إشارات الخادم الفعلية فقط؛ ما لا يتوفر يُعاد null)
create or replace function public.admin_analytics(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare d int:=least(greatest(coalesce(p_days,30),7),365); ts date:=public._tracking_since(); since date:=(now() at time zone 'utc')::date-d; users int; payers int; rev numeric;
begin perform public._admin_require('analytics.view');
  select count(*) into users from public.profiles; select count(distinct user_id),coalesce(sum(amount_sar),0) into payers,rev from public.purchases where status='paid' and created_at>=since;
  return jsonb_build_object('days',d,'tracking_since',ts,
   'dau_wau_mau',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,
      'dau',case when ts is null or g::date<ts then null else (select count(distinct user_id) from public.player_activity a where a.day=g::date) end,
      'wau',case when ts is null or g::date-6<ts then null else (select count(distinct user_id) from public.player_activity a where a.day between g::date-6 and g::date) end,
      'mau',case when ts is null or g::date-29<ts then null else (select count(distinct user_id) from public.player_activity a where a.day between g::date-29 and g::date) end) order by g),'[]')
      from generate_series(since::timestamp,(now() at time zone 'utc')::date::timestamp,interval '1 day') g),
   'retention',(select jsonb_object_agg('d'||k,case when ts is null then null else (select case when count(*)=0 then null else round(100.0*count(*) filter (where exists(select 1 from public.player_activity a where a.user_id=p.id and a.day=(p.created_at at time zone 'utc')::date+k))/count(*),1) end
        from public.profiles p where (p.created_at at time zone 'utc')::date>=ts and (p.created_at at time zone 'utc')::date+k<=(now() at time zone 'utc')::date and (p.created_at at time zone 'utc')::date>=since-30) end) from unnest(array[1,3,7,30]) k),
   'churn_pct',(select case when count(*)=0 then null else round(100.0*count(*) filter (where last_active<now()-interval '14 days')/count(*),1) end from (select max(last_saved) last_active from public.server_players group by user_id) q),
   'sessions',jsonb_build_object('avg_min',(select round(avg(extract(epoch from last_at-started_at)/60)::numeric,1) from public.player_sessions where started_at>=since and saves>1),
      'per_player',(select round(count(*)::numeric/nullif(count(distinct user_id),0),2) from public.player_sessions where started_at>=since),'note','المدة تقديرية بين أول وآخر حفظ في الجلسة'),
   'funnel',jsonb_build_object('registered',users,'joined_server',(select count(distinct user_id) from public.server_players),'saved_progress',(select count(distinct user_id) from public.server_players where state is not null),
      'tutorial_done',(select count(distinct user_id) from public.server_players where coalesce((state->>'tutDone')::boolean,false))),
   'top_countries',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select country_id,(select name_ar from public.game_countries where code=country_id) name,count(*) n from public.server_players group by 1 order by 3 desc limit 10) q),
   'top_servers',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select a.server_id,s.name,count(distinct a.user_id) n from public.player_activity a join public.servers s on s.id=a.server_id where a.day>=(now() at time zone 'utc')::date-7 group by 1,2) q),
   'top_missions',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select m.name_ar,count(*) n from public.mission_claims c join public.missions m on m.id=c.mission_id where c.claimed_at>=since group by 1 order by 2 desc limit 10) q),
   'top_events',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select e.title_ar,count(*) n from public.live_event_responses r join public.live_events e on e.id=r.event_id where r.created_at>=since group by 1 order by 2 desc limit 10) q),
   'monetization',jsonb_build_object('revenue',rev,'payers',payers,'conversion_pct',case when users=0 then null else round(100.0*payers/users,2) end,'arpu',case when users=0 then null else round(rev/users,2) end,'arppu',case when payers=0 then null else round(rev/payers,2) end,
      'revenue_by_month',(select coalesce(jsonb_agg(q order by q.m),'[]') from (select to_char(created_at,'YYYY-MM') m,sum(amount_sar) revenue from public.purchases where status='paid' group by 1) q)),
   'acquisition',null,'acquisition_note','لا تتوفر بيانات مصادر اكتساب موثوقة حاليًا');
end $$;

grant execute on function public.game_status() to anon, authenticated;
grant execute on function public.admin_economy(), public.admin_econ_preview(text,numeric), public.admin_econ_set(text,numeric,text), public.admin_store(), public.admin_store_save(jsonb,text), public.admin_store_promo(text,int,int,timestamptz),
  public.admin_finance(int), public.admin_refund_decide(bigint,boolean,text), public.player_ticket_create(text,text,text,uuid), public.player_tickets(), public.player_ticket_reply(bigint,text),
  public.admin_tickets(text,uuid,int), public.admin_ticket_reply(bigint,text,boolean), public.admin_ticket_update(bigint,text,text,uuid,text), public.admin_countries(), public.admin_country_save(text,jsonb,text),
  public.admin_game_state(), public.admin_set_flag(text,jsonb,text), public.admin_dashboard(int), public.admin_players_search(jsonb), public.admin_player(uuid), public.admin_servers(), public.admin_server(uuid), public.admin_analytics(int) to authenticated;
revoke execute on function public._econ_totals(uuid), public._tracking_since(), public._mask_email(text) from public, anon, authenticated;
grant execute on all functions in schema public to service_role;

-- لا تنفيذ لأي دالة من الدور العام أو الزائر (Supabase يمنح PUBLIC افتراضيًا عند الإنشاء)
revoke execute on all functions in schema public from public, anon;
grant execute on function public.game_status() to anon, authenticated;

-- ======================== 0014_admin_fixes.sql (sha256:ff2cda94fd57) ========================
-- EMPIRE X — 0014: إصلاحات لوحة الإدارة بعد اختبار Staging (إضافي، آمن للتكرار، لا يغيّر بيانات)
-- السبب الجذري: PostgREST ينفّذ الدوال STABLE داخل معاملة للقراءة فقط، بينما _admin_require يحدّث
-- admin_members.last_seen_at ⇒ «cannot execute UPDATE in a read-only transaction» في 17 دالة إدارية
-- (صفحات اللاعبين، الفريق، التدقيق، المهام، الجوائز، الإشعارات، الدول، المتجر، الدعم، التحليلات، المعاينات).

-- 1) فحص الصلاحية لا يكتب أبدًا داخل معاملة قراءة فقط (دفاع إضافي)
create or replace function public._admin_require(p_perm text) returns public.admin_members language plpgsql security definer set search_path=public, pg_temp as $$
declare m public.admin_members; raw public.admin_members;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into raw from public.admin_members where user_id=auth.uid();
  if not found or not raw.active then raise exception 'ADMIN_ONLY'; end if;
  m:=public._admin_member();
  if m.user_id is null then if raw.mfa_required and public.setting('admin_require_mfa')=1 and public._admin_aal()<>'aal2' then raise exception 'MFA_REQUIRED'; end if; raise exception 'ADMIN_ONLY'; end if;
  if not (p_perm = any(public._admin_perms(m.user_id))) then raise exception 'FORBIDDEN:%',p_perm; end if;
  if current_setting('transaction_read_only',true) is distinct from 'on' then
    update public.admin_members set last_seen_at=now() where user_id=m.user_id and (last_seen_at is null or last_seen_at<now()-interval '1 minute');
  end if;
  return m;
end $$;

-- 2) كل دالة إدارية قابلة للاستدعاء تصبح VOLATILE (معاملة قراءة/كتابة عادية في PostgREST)
do $$ declare f record; begin
  for f in select p.oid::regprocedure sig from pg_proc p join pg_namespace n on n.oid=p.pronamespace
           where n.nspname='public' and p.proname like 'admin\_%' and p.provolatile in ('s','i') and p.proname not in ('admin_has','admin_guard') loop
    execute format('alter function %s volatile', f.sig);
  end loop; end $$;

-- 3) أخطاء بمعرّف مرجعي: عرض المرجع والمصدر في حالة اللعبة + بحث بالمرجع (بلا بيانات حساسة: الرسالة مقصوصة ومنقّاة من الواجهة)
create or replace function public.admin_errors(p_ref text default null, p_limit int default 50) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('game.view');
  return (select coalesce(jsonb_agg(q),'[]') from (
    select e.id,e.created_at at,coalesce(e.context->>'ref','') ref,coalesce(e.context->>'src','game') src,coalesce(e.context->>'rpc','') rpc,coalesce(e.context->>'code','') code,
           coalesce(e.context->>'page','') page,left(e.message,200) message,(select public_id from public.profiles where id=e.user_id) player
    from public.error_log e where p_ref is null or e.context->>'ref'=upper(btrim(p_ref)) order by e.id desc limit least(greatest(coalesce(p_limit,50),1),200)) q);
end $$;
revoke execute on function public.admin_errors(text,int) from public, anon;
grant execute on function public.admin_errors(text,int) to authenticated;

-- 4) أسماء الشركات للأسهم (للعرض بدل الرموز) — قراءة فقط من الكتالوج الموجود
create or replace function public.admin_name_maps() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('dashboard.view');
  return jsonb_build_object(
    'countries',(select coalesce(jsonb_object_agg(code,jsonb_build_object('ar',name_ar,'en',name_en,'flag',flag)),'{}') from public.game_countries),
    'stocks',(select coalesce(jsonb_object_agg(sym,to_jsonb(c)-'sym'),'{}') from public.stock_catalog c),
    'servers',(select coalesce(jsonb_object_agg(id::text,name),'{}') from public.servers));
end $$;
revoke execute on function public.admin_name_maps() from public, anon;
grant execute on function public.admin_name_maps() to authenticated;

-- ======================== 0015_admin_live.sql (sha256:6702521c7dd3) ========================
-- EMPIRE X — 0015: التحديث المستمر للوحة الإدارة (إضافي، آمن للتكرار، لا يحذف بيانات)
-- يُطبَّق بعد 0014. يعتمد على الموجود: profiles.last_seen + heartbeat() + player_activity + الدوال الإدارية.
--  1) Heartbeat كل 30 ثانية (نفس الدالة heartbeat مع معاملات اختيارية)، واللاعب غير متصل بعد 90 ثانية أو عند تسجيل الخروج.
--  2) جدول إشارات صغير admin_live_signals (موضوع + رقم إصدار فقط) تحدّثه مشغّلات على مستوى الجملة؛ يُبث عبر Realtime
--     للمسؤولين النشطين ذوي MFA فقط (RLS)، ثم تُجلب البيانات عبر الدوال الإدارية المحمية كما هي.
--  3) admin_live_stats(): عدادات خفيفة للتحديث الدوري كل 30 ثانية بدل إعادة تشغيل الاستعلامات الثقيلة.
--  4) التقارير اليومية بتوقيت السعودية (Asia/Riyadh) — بلا تغيير لتوقيت إعادة تعيين المهام اليومية.
--  5) الإيرادات في لوحة المؤشرات تُحجب على الخادم عمّن لا يملك finance.view.

-- ===== مساعدات الوقت والاتصال
create or replace function public._sa_today() returns date language sql stable set search_path=public, pg_temp as $$ select (now() at time zone 'Asia/Riyadh')::date $$;
create or replace function public._sa_midnight(t timestamptz) returns timestamptz language sql immutable set search_path=public, pg_temp as $$ select date_trunc('day', t at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh' $$;
alter table public.profiles add column if not exists presence_off boolean not null default false;
alter table public.profiles add column if not exists last_server uuid;
create index if not exists profiles_last_seen_idx on public.profiles(last_seen);
create or replace function public.is_online(p_last timestamptz, p_off boolean) returns boolean language sql stable set search_path=public, pg_temp as $$
  select p_last is not null and not coalesce(p_off,false) and p_last > now()-interval '90 seconds' $$;
create or replace function public._online_count(p_server uuid) returns int language sql stable security definer set search_path=public, pg_temp as $$
  select count(*)::int from public.profiles where last_seen > now()-interval '90 seconds' and not presence_off and (p_server is null or last_server=p_server) $$;

create table if not exists public.admin_live_signals(topic text primary key, ver bigint not null default 0, at timestamptz not null default now());
create or replace function public._live_signal(p_topic text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
begin update public.admin_live_signals set ver=ver+1,at=clock_timestamp() where topic=p_topic and at<clock_timestamp()-interval '2 seconds'; exception when others then null; end $$;
revoke execute on function public._live_signal(text) from public, anon, authenticated;
-- ===== Heartbeat: نفس الدالة الموجودة مع معاملات اختيارية (الاستدعاء القديم بلا معاملات يبقى يعمل)
drop function if exists public.heartbeat();
create or replace function public.heartbeat(p_server uuid default null, p_state text default 'online') returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare me uuid:=auth.uid(); srv uuid; was boolean;
begin
  if me is null then return null; end if;
  if p_server is not null and exists(select 1 from public.server_players where user_id=me and server_id=p_server) then srv:=p_server; end if;
  select public.is_online(last_seen,presence_off) into was from public.profiles where id=me;
  if p_state='offline' then
    update public.profiles set presence_off=true where id=me and not presence_off;
    if coalesce(was,false) then perform public._live_signal('players'); end if;   -- انتقال إلى غير متصل
  else
    -- تخفيف الكتابة: تحديث واحد كل 15 ثانية على الأكثر لكل لاعب
    update public.profiles set last_seen=now(),presence_off=false,last_server=coalesce(srv,last_server)
      where id=me and (last_seen is null or last_seen<now()-interval '15 seconds' or presence_off or (srv is not null and last_server is distinct from srv));
    if found and srv is not null then
      insert into public.player_activity(user_id,server_id,day,saves) values(me,srv,public._sa_today(),0)
        on conflict(user_id,server_id,day) do update set last_at=now();
    end if;
    if not coalesce(was,false) then perform public._live_signal('players'); end if;  -- انتقال إلى متصل فقط (لا ضجيج مع كل نبضة)
  end if;
  return jsonb_build_object('ok',true,'interval_sec',30,'offline_after_sec',90,'server_time',now());
end $$;
revoke execute on function public.heartbeat(uuid,text) from public, anon;
grant execute on function public.heartbeat(uuid,text) to authenticated;

-- ===== إشارات التغيير (بلا بيانات حساسة: موضوع + رقم إصدار + وقت)
create table if not exists public.admin_live_signals(topic text primary key, ver bigint not null default 0, at timestamptz not null default now());
insert into public.admin_live_signals(topic) values ('players'),('servers'),('store'),('events'),('missions'),('rewards'),('support'),('notify'),('team') on conflict do nothing;
alter table public.admin_live_signals enable row level security;
revoke all on public.admin_live_signals from anon, authenticated;
grant select on public.admin_live_signals to authenticated;
create or replace function public._admin_live_ok() returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
declare m public.admin_members; begin m:=public._admin_member(); return m.user_id is not null; exception when others then return false; end $$;
revoke execute on function public._admin_live_ok() from public, anon;
grant execute on function public._admin_live_ok() to authenticated;
drop policy if exists admin_live_read on public.admin_live_signals;
create policy admin_live_read on public.admin_live_signals for select to authenticated using (public._admin_live_ok());
do $$ begin alter publication supabase_realtime add table public.admin_live_signals; exception when duplicate_object then null; when undefined_object then null; end $$;
-- مشغّل على مستوى الصف (يعمل فقط عند تغيّر صف فعلًا — لا عند UPDATE بلا صفوف) ومخفف: إصدار جديد كل ثانيتين على الأكثر لكل موضوع.
-- عند التخفيف لا كتابة إطلاقًا (شرط WHERE لا يطابق)، فتكلفة الصف الإضافي قراءة واحدة.
create or replace function public._live_bump() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
begin
  begin
    perform public._live_signal(tg_argv[0]);
  exception when others then null;  -- الإشارة لا تُفشل عملية اللاعب أبدًا
  end;
  return null;
end $$;
do $$ declare r record; begin
  for r in select * from (values
    ('profiles','players','insert or update of banned,suspended_until,warnings,display_name or delete'),
    ('server_players','players','insert or update of flagged,violations or delete'),
    ('servers','servers','insert or update or delete'),
    ('purchases','store','insert or update or delete'),
    ('refund_requests','store','insert or update'),
    ('live_events','events','insert or update or delete'),
    ('live_event_responses','events','insert'),
    ('missions','missions','insert or update or delete'),
    ('mission_claims','missions','insert'),
    ('reward_campaigns','rewards','insert or update or delete'),
    ('reward_claims','rewards','insert'),
    ('gift_claims','rewards','insert'),
    ('reports','support','insert or update'),
    ('tickets','support','insert or update'),
    ('ticket_messages','support','insert'),
    ('notifications','notify','insert or update'),
    ('admin_members','team','insert or update of role,active,mfa_required or delete')) v(tbl,topic,ev)
  loop
    execute format('drop trigger if exists live_bump on public.%I',r.tbl);
    execute format('create trigger live_bump after %s on public.%I for each row execute function public._live_bump(%L)',r.ev,r.tbl,r.topic);
  end loop; end $$;

-- ===== عدادات خفيفة للتحديث الدوري (30 ثانية)
create or replace function public.admin_live_stats() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare midnight timestamptz:=public._sa_midnight(now()); fin boolean:=public.admin_has('finance.view');
begin perform public._admin_require('dashboard.view');
  return jsonb_build_object('generated_at',now(),'tz','Asia/Riyadh','today',public._sa_today(),'heartbeat_sec',30,'online_window_sec',90,
   'online',public._online_count(null),
   'accounts',jsonb_build_object('total',(select count(*) from public.profiles),'new_today',(select count(*) from public.profiles where created_at>=midnight)),
   'servers',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'status',s.status,'capacity',s.max_players,
        'players',(select count(*) from public.server_players sp where sp.server_id=s.id),'online',public._online_count(s.id)) order by s.created_at),'[]') from public.servers s),
   'support',jsonb_build_object('reports_open',(select count(*) from public.reports where status='open'),'tickets_open',(select count(*) from public.tickets where status in ('open','pending'))),
   'content',jsonb_build_object('events_active',(select count(*) from public.live_events e where e.state='published' and public._event_status(e)='active'),
        'event_responses_today',(select count(*) from public.live_event_responses where created_at>=midnight),
        'mission_claims_today',(select count(*) from public.mission_claims where claimed_at>=midnight),
        'reward_claims_today',(select count(*) from public.reward_claims where claimed_at>=midnight)+(select count(*) from public.gift_claims where claimed_at>=midnight)),
   'store',case when fin then jsonb_build_object('purchases_today',(select count(*) from public.purchases where status='paid' and created_at>=midnight),
        'revenue_today',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=midnight)) else null end,
   'errors_1h',(select count(*) from public.error_log where created_at>now()-interval '1 hour'),
   'signals',(select coalesce(jsonb_object_agg(topic,ver),'{}') from public.admin_live_signals));
end $$;
revoke execute on function public.admin_live_stats() from public, anon;
grant execute on function public.admin_live_stats() to authenticated;

-- ===== الدوال المعاد تعريفها (نفس منطق 0011/0013 + يوم سعودي + قاعدة الاتصال 90 ثانية + بلا STABLE)
create or replace function public._track_activity() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
declare s public.player_sessions;
begin
  begin
    if tg_op='UPDATE' and new.last_saved is not distinct from old.last_saved then return new; end if;
    insert into public.player_activity(user_id,server_id,day,saves) values(new.user_id,new.server_id,public._sa_today(),1)
      on conflict(user_id,server_id,day) do update set saves=public.player_activity.saves+1,last_at=now();
    select * into s from public.player_sessions where user_id=new.user_id and server_id=new.server_id order by last_at desc limit 1;
    if found and s.last_at>now()-interval '30 minutes' then update public.player_sessions set last_at=now(),saves=saves+1 where id=s.id;
    else insert into public.player_sessions(user_id,server_id) values(new.user_id,new.server_id); end if;
  exception when others then null;  -- التتبع لا يُفشل حفظ اللاعب أبدًا
  end;
  return new;
end $$;

create or replace function public.admin_dashboard(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare d int:=least(greatest(coalesce(p_days,30),1),365); since timestamptz:=now()-make_interval(days=>d); prev timestamptz:=since-make_interval(days=>d); ts date;
begin perform public._admin_require('dashboard.view'); perform public._lift_expired_suspensions(); perform public._apply_server_schedule(); perform public._activate_due_events();
  ts:=public._tracking_since();
  return jsonb_build_object('days',d,'generated_at',now(),'tz','Asia/Riyadh','online_window_sec',90,'tracking_since',ts,
   'accounts',jsonb_build_object('total',(select count(*) from public.profiles),
      'new_today',(select count(*) from public.profiles where created_at>=public._sa_midnight(now())),'new_7d',(select count(*) from public.profiles where created_at>now()-interval '7 days'),
      'new_30d',(select count(*) from public.profiles where created_at>now()-interval '30 days'),
      'new_period',(select count(*) from public.profiles where created_at>=since),'new_prev_period',(select count(*) from public.profiles where created_at>=prev and created_at<since)),
   'activity',jsonb_build_object(
      'online_now',public._online_count(null),
      'dau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '1 day'),
      'wau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '7 days'),
      'mau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '30 days'),
      'inactive_30d',(select count(*) from public.profiles p where not exists(select 1 from public.server_players sp where sp.user_id=p.id and sp.last_saved>now()-interval '30 days')),
      'avg_session_min',(select round(avg(extract(epoch from last_at-started_at)/60)::numeric,1) from public.player_sessions where started_at>=since and saves>1),
      'sessions_period',(select count(*) from public.player_sessions where started_at>=since)),
   'moderation',jsonb_build_object('banned',(select count(*) from public.profiles where banned and suspended_until is null),'suspended',(select count(*) from public.profiles where banned and suspended_until is not null),
      'flagged',(select count(*) from public.server_players where flagged),'reports_open',(select count(*) from public.reports where status='open'),'tickets_open',(select count(*) from public.tickets where status in ('open','pending'))),
   'servers',(select jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'status',s.status,'capacity',s.max_players,'players',(select count(*) from public.server_players sp where sp.server_id=s.id),
      'active_24h',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.last_saved>now()-interval '1 day')) order by s.created_at) from public.servers s),
   'countries',jsonb_build_object('per_server',174,'taken',(select count(*) from public.server_players),'capacity_total',(select coalesce(sum(least(max_players,174)),0) from public.servers)),
   'avg_level',(select round(avg(public.state_level(state))::numeric,1) from public.server_players where state is not null),
   'economy',jsonb_build_object('trades_total',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell')),'trades_period',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=since),
      'trades_prev_period',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=prev and created_at<since)),
   'finance',case when not public.admin_has('finance.view') then null else jsonb_build_object('purchases_total',(select count(*) from public.purchases where status='paid'),'revenue_total',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid'),
      'revenue_period',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=since),'revenue_prev_period',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=prev and created_at<since)) end,
   'content',jsonb_build_object('events_active',(select count(*) from public.live_events e where public._event_status(e)='active'),'events_scheduled',(select count(*) from public.live_events e where public._event_status(e)='scheduled'),
      'missions_live',(select count(*) from public.missions where state='published' and starts_at<=now() and (ends_at is null or ends_at>now())),
      'rewards_claimed',(select count(*) from public.reward_claims)+(select count(*) from public.gift_claims),'rewards_claimed_period',(select count(*) from public.reward_claims where claimed_at>=since),'missions_claimed_period',(select count(*) from public.mission_claims where claimed_at>=since)),
   'system',jsonb_build_object('db_size_mb',round(pg_database_size(current_database())/1048576.0,1),'errors_24h',(select count(*) from public.error_log where created_at>now()-interval '1 day'),
      'save_rejected_24h',(select count(*) from public.audit_log where action='save_rejected' and created_at>now()-interval '1 day'),'maintenance',(select value from public.game_flags where key='maintenance_mode'),
      'econ_enforce_shares',(select value from public.game_settings where key='econ_enforce_shares')),
   'series',jsonb_build_object(
      'signups',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',(select count(*) from public.profiles where created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(public._sa_midnight(since),public._sa_midnight(now()),interval '1 day') g),
      'active',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',case when ts is null or (g at time zone 'Asia/Riyadh')::date<ts then null else (select count(distinct user_id) from public.player_activity a where a.day=(g at time zone 'Asia/Riyadh')::date) end) order by g),'[]') from generate_series(public._sa_midnight(since),public._sa_midnight(now()),interval '1 day') g),
      'trades',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(public._sa_midnight(since),public._sa_midnight(now()),interval '1 day') g),
      'revenue',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(public._sa_midnight(since),public._sa_midnight(now()),interval '1 day') g)));
end $$;

create or replace function public.admin_players_search(p jsonb) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare pii boolean:=public.admin_has('players.pii'); q text:=nullif(btrim(coalesce(p->>'q','')),''); lim int:=least(greatest(coalesce((p->>'limit')::int,50),1),200); off int:=greatest(coalesce((p->>'offset')::int,0),0);
  srt text:=coalesce(p->>'sort','created_at'); dir text:=case when lower(coalesce(p->>'dir','desc'))='asc' then 'asc' else 'desc' end; res jsonb; tot int;
begin perform public._admin_require('players.view');
  if srt not in ('created_at','last_active','level','name','violations','spent') then srt:='created_at'; end if;
  with base as (
    select pr.id user_id,pr.display_name name,pr.public_id,pr.banned,pr.suspended_until,pr.warnings,pr.created_at,pr.last_seen,u.email,sp.server_id,s.name server_name,sp.country_id,
      sp.last_saved,sp.violations,sp.flagged,public.state_level(coalesce(sp.state,'{}')) level,
      (select coalesce(sum(amount_sar),0) from public.purchases pu where pu.user_id=pr.id and pu.status='paid') spent,
      greatest(pr.last_seen,sp.last_saved) last_active,public.is_online(pr.last_seen,pr.presence_off) online
    from public.profiles pr left join auth.users u on u.id=pr.id left join public.server_players sp on sp.user_id=pr.id left join public.servers s on s.id=sp.server_id),
  f as (select * from base b where
      (q is null or b.name ilike '%'||q||'%' or b.public_id ilike q||'%' or b.user_id::text=q or (pii and b.email ilike '%'||q||'%'))
      and (p->>'server' is null or b.server_id::text=p->>'server') and (p->>'country' is null or b.country_id=p->>'country')
      and (p->>'level_min' is null or b.level>=(p->>'level_min')::int) and (p->>'level_max' is null or b.level<=(p->>'level_max')::int)
      and (p->>'reg_from' is null or b.created_at>=(p->>'reg_from')::timestamptz) and (p->>'reg_to' is null or b.created_at<(p->>'reg_to')::timestamptz)
      and (p->>'active_within_days' is null or b.last_active>now()-make_interval(days=>(p->>'active_within_days')::int))
      and (p->>'status' is null or (p->>'status'='banned' and b.banned and b.suspended_until is null) or (p->>'status'='suspended' and b.banned and b.suspended_until is not null) or (p->>'status'='active' and not b.banned))
      and (p->>'online' is null or ((p->>'online')::boolean = b.online))
      and (p->>'flagged' is null or b.flagged=(p->>'flagged')::boolean) and (p->>'min_violations' is null or b.violations>=(p->>'min_violations')::int)
      and (p->>'buyers' is null or ((p->>'buyers')::boolean = (b.spent>0))))
  select (select count(*) from f),(select coalesce(jsonb_agg(jsonb_build_object('user_id',user_id,'name',name,'public_id',public_id,'email',case when pii then email else public._mask_email(email) end,
      'server_id',server_id,'server',server_name,'country',country_id,'level',level,'created_at',created_at,'last_active',last_active,'online',online,
      'status',case when banned and suspended_until is null then 'banned' when banned then 'suspended' else 'active' end,'violations',coalesce(violations,0),'flagged',coalesce(flagged,false),'warnings',warnings,'spent',spent)),'[]')
    from (select * from f order by
      case when srt='created_at' and dir='desc' then extract(epoch from created_at) end desc nulls last, case when srt='created_at' and dir='asc' then extract(epoch from created_at) end asc nulls last,
      case when srt='last_active' and dir='desc' then extract(epoch from last_active) end desc nulls last, case when srt='last_active' and dir='asc' then extract(epoch from last_active) end asc nulls last,
      case when srt='level' and dir='desc' then level end desc nulls last, case when srt='level' and dir='asc' then level end asc nulls last,
      case when srt='violations' and dir='desc' then violations end desc nulls last, case when srt='spent' and dir='desc' then spent end desc nulls last,
      case when srt='name' and dir='asc' then name end asc, case when srt='name' and dir='desc' then name end desc
      limit lim offset off) x) into tot,res;
  return jsonb_build_object('total',tot,'rows',res,'pii',pii);
end $$;

create or replace function public.admin_server(p_id uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('servers.view');
  if not exists(select 1 from public.servers where id=p_id) then raise exception 'NO_SERVER'; end if;
  return jsonb_build_object('server',(select to_jsonb(s)-'join_code' from public.servers s where id=p_id),
   'players',(select coalesce(jsonb_agg(jsonb_build_object('user_id',sp.user_id,'name',p.display_name,'country',sp.country_id,'level',public.state_level(coalesce(sp.state,'{}')),'last_saved',sp.last_saved,'flagged',sp.flagged) order by sp.last_saved desc nulls last),'[]')
      from public.server_players sp left join public.profiles p on p.id=sp.user_id where sp.server_id=p_id),
   'countries',jsonb_build_object('taken',(select coalesce(jsonb_agg(country_id),'[]') from public.server_players where server_id=p_id),
      'available',(select coalesce(jsonb_agg(code order by name_ar),'[]') from public.game_countries c where c.enabled and not exists(select 1 from public.server_players sp where sp.server_id=p_id and sp.country_id=c.code))),
   'activity_14d',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',(select count(distinct user_id) from public.player_activity a where a.server_id=p_id and a.day=(g at time zone 'Asia/Riyadh')::date)) order by g),'[]') from generate_series(public._sa_midnight(now()-interval '13 days'),public._sa_midnight(now()),interval '1 day') g),
   'economy',jsonb_build_object('totals',public._econ_totals(p_id),'ledger_7d',(select coalesce(jsonb_object_agg(kind,c),'{}') from (select kind,count(*) c from public.econ_ledger where server_id=p_id and created_at>now()-interval '7 days' group by kind) q),
      'stocks',(select coalesce(jsonb_agg(jsonb_build_object('sym',ss.sym,'perf',ss.perf,'net',ss.net_shares,'halted',public.stock_halted(ss.server_id,ss.sym))),'[]') from public.stock_state ss where ss.server_id=p_id)),
   'events',(select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'title',e.title_ar,'status',public._event_status(e))),'[]') from public.live_events e where e.target->'servers' ? p_id::text),
   'errors',(select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'message',left(e.message,200))),'[]') from (select * from public.error_log e where exists(select 1 from public.server_players sp where sp.server_id=p_id and sp.user_id=e.user_id) order by id desc limit 30) e),
   'notifications',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'kind',kind,'at',scheduled_at,'canceled',canceled_at is not null) order by id desc),'[]') from (select * from public.notifications where server_id=p_id order by id desc limit 20) n)); end $$;

create or replace function public.admin_analytics(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare d int:=least(greatest(coalesce(p_days,30),7),365); ts date:=public._tracking_since(); since date:=(now() at time zone 'Asia/Riyadh')::date-d; users int; payers int; rev numeric;
begin perform public._admin_require('analytics.view');
  select count(*) into users from public.profiles; select count(distinct user_id),coalesce(sum(amount_sar),0) into payers,rev from public.purchases where status='paid' and created_at>=since;
  return jsonb_build_object('days',d,'tracking_since',ts,
   'dau_wau_mau',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,
      'dau',case when ts is null or g::date<ts then null else (select count(distinct user_id) from public.player_activity a where a.day=g::date) end,
      'wau',case when ts is null or g::date-6<ts then null else (select count(distinct user_id) from public.player_activity a where a.day between g::date-6 and g::date) end,
      'mau',case when ts is null or g::date-29<ts then null else (select count(distinct user_id) from public.player_activity a where a.day between g::date-29 and g::date) end) order by g),'[]')
      from generate_series(since::timestamp,(now() at time zone 'Asia/Riyadh')::date::timestamp,interval '1 day') g),
   'retention',(select jsonb_object_agg('d'||k,case when ts is null then null else (select case when count(*)=0 then null else round(100.0*count(*) filter (where exists(select 1 from public.player_activity a where a.user_id=p.id and a.day=(p.created_at at time zone 'Asia/Riyadh')::date+k))/count(*),1) end
        from public.profiles p where (p.created_at at time zone 'Asia/Riyadh')::date>=ts and (p.created_at at time zone 'Asia/Riyadh')::date+k<=(now() at time zone 'Asia/Riyadh')::date and (p.created_at at time zone 'Asia/Riyadh')::date>=since-30) end) from unnest(array[1,3,7,30]) k),
   'churn_pct',(select case when count(*)=0 then null else round(100.0*count(*) filter (where last_active<now()-interval '14 days')/count(*),1) end from (select max(last_saved) last_active from public.server_players group by user_id) q),
   'sessions',jsonb_build_object('avg_min',(select round(avg(extract(epoch from last_at-started_at)/60)::numeric,1) from public.player_sessions where started_at>=since and saves>1),
      'per_player',(select round(count(*)::numeric/nullif(count(distinct user_id),0),2) from public.player_sessions where started_at>=since),'note','المدة تقديرية بين أول وآخر حفظ في الجلسة'),
   'funnel',jsonb_build_object('registered',users,'joined_server',(select count(distinct user_id) from public.server_players),'saved_progress',(select count(distinct user_id) from public.server_players where state is not null),
      'tutorial_done',(select count(distinct user_id) from public.server_players where coalesce((state->>'tutDone')::boolean,false))),
   'top_countries',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select country_id,(select name_ar from public.game_countries where code=country_id) name,count(*) n from public.server_players group by 1 order by 3 desc limit 10) q),
   'top_servers',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select a.server_id,s.name,count(distinct a.user_id) n from public.player_activity a join public.servers s on s.id=a.server_id where a.day>=(now() at time zone 'Asia/Riyadh')::date-7 group by 1,2) q),
   'top_missions',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select m.name_ar,count(*) n from public.mission_claims c join public.missions m on m.id=c.mission_id where c.claimed_at>=since group by 1 order by 2 desc limit 10) q),
   'top_events',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select e.title_ar,count(*) n from public.live_event_responses r join public.live_events e on e.id=r.event_id where r.created_at>=since group by 1 order by 2 desc limit 10) q),
   'monetization',jsonb_build_object('revenue',rev,'payers',payers,'conversion_pct',case when users=0 then null else round(100.0*payers/users,2) end,'arpu',case when users=0 then null else round(rev/users,2) end,'arppu',case when payers=0 then null else round(rev/payers,2) end,
      'revenue_by_month',(select coalesce(jsonb_agg(q order by q.m),'[]') from (select to_char(created_at,'YYYY-MM') m,sum(amount_sar) revenue from public.purchases where status='paid' group by 1) q)),
   'acquisition',null,'acquisition_note','لا تتوفر بيانات مصادر اكتساب موثوقة حاليًا');
end $$;

create or replace function public.admin_finance(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare since timestamptz:=now()-make_interval(days=>least(greatest(p_days,1),365));
begin perform public._admin_require('finance.view');
  return jsonb_build_object('days',p_days,
   'totals',(select jsonb_build_object('revenue',coalesce(sum(amount_sar) filter (where status='paid'),0),'paid',count(*) filter (where status='paid'),'failed',count(*) filter (where status<>'paid'),'payers',count(distinct user_id) filter (where status='paid')) from public.purchases where created_at>=since),
   'prev_revenue',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=since-(now()-since) and created_at<since),
   'by_day',(select coalesce(jsonb_agg(q order by q.d),'[]') from (select (created_at at time zone 'Asia/Riyadh')::date d,sum(amount_sar) filter (where status='paid') revenue,count(*) n from public.purchases where created_at>=since group by 1) q),
   'by_product',(select coalesce(jsonb_agg(q order by q.revenue desc nulls last),'[]') from (select product_id,sum(amount_sar) filter (where status='paid') revenue,count(*) n from public.purchases where created_at>=since group by 1) q),
   'by_server',(select coalesce(jsonb_agg(q),'[]') from (select p.server_id,s.name,sum(p.amount_sar) filter (where p.status='paid') revenue,count(*) n from public.purchases p left join public.servers s on s.id=p.server_id where p.created_at>=since group by 1,2) q),
   'recent',(select coalesce(jsonb_agg(q),'[]') from (select p.id,p.created_at,p.user_id,pr.display_name,p.product_id,p.amount_sar,p.diamonds,p.provider,p.status from public.purchases p left join public.profiles pr on pr.id=p.user_id order by p.created_at desc limit 100) q),
   'refunds',(select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]') from public.refund_requests r)); end $$;

revoke execute on function public._sa_today(), public._sa_midnight(timestamptz), public.is_online(timestamptz,boolean), public._online_count(uuid), public._live_bump() from public, anon;
grant execute on function public.admin_dashboard(int), public.admin_players_search(jsonb), public.admin_server(uuid), public.admin_analytics(int), public.admin_finance(int) to authenticated;

-- ======================== 0017_admin_account_counts.sql (sha256:0f9f1a8e27c7) ========================
-- EMPIRE X — 0017: عدادات الحسابات الدقيقة للوحة الإدارة الرسمية (إضافي، آمن للتكرار، لا يحذف ولا يعدّل بيانات)
-- يُطبَّق بعد 0015. لا يعتمد على 0016 (الإشعارات) ولا يغيّر أي دالة يستدعيها اللاعبون.
--  1) يميّز بين: الحسابات المسجلة (auth.users) / المؤكدة / المنضمة لسيرفر (لاعبون فعليون) / المتصلة الآن.
--  2) تسجيلات اليوم تُحسب من auth.users منذ منتصف الليل بتوقيت السعودية.
--  3) إشارة Realtime فورية عند تأكيد البريد (مشغّل آمن على auth.users لا يمكن أن يُفشل المصادقة أبدًا).

-- ===== عدادات الحسابات (داخلية: غير قابلة للتنفيذ من أي دور عام)
create or replace function public._account_counts() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare midnight timestamptz:=public._sa_midnight(now()); r jsonb;
begin
  -- to_jsonb يجعل الدالة تعمل حتى لو اختلفت أعمدة auth.users بين البيئات (الأعمدة الاختيارية تُقرأ إن وُجدت)
  select jsonb_build_object(
    'total',count(*),
    'confirmed',count(*) filter (where to_jsonb(u)->>'email_confirmed_at' is not null),
    'new_today',count(*) filter (where (to_jsonb(u)->>'created_at')::timestamptz>=midnight))
  into r from auth.users u;
  return r||jsonb_build_object(
    'unconfirmed',(r->>'total')::bigint-(r->>'confirmed')::bigint,
    'joined',(select count(distinct sp.user_id) from public.server_players sp),
    'profiles',(select count(*) from public.profiles));
end $$;
revoke execute on function public._account_counts() from public, anon, authenticated;

-- ===== admin_live_stats: نفس 0015 مع تفصيل الحسابات (المفاتيح القديمة total/new_today باقية بنفس المعنى المحسّن)
create or replace function public.admin_live_stats() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare midnight timestamptz:=public._sa_midnight(now()); fin boolean:=public.admin_has('finance.view'); ac jsonb; onl int;
begin perform public._admin_require('dashboard.view'); ac:=public._account_counts(); onl:=public._online_count(null);
  return jsonb_build_object('generated_at',now(),'tz','Asia/Riyadh','today',public._sa_today(),'heartbeat_sec',30,'online_window_sec',90,
   'online',onl,
   'accounts',ac||jsonb_build_object('not_joined',greatest((ac->>'total')::bigint-(ac->>'joined')::bigint,0),'online',onl),
   'servers',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'status',s.status,'capacity',s.max_players,
        'players',(select count(*) from public.server_players sp where sp.server_id=s.id),'online',public._online_count(s.id)) order by s.created_at),'[]') from public.servers s),
   'support',jsonb_build_object('reports_open',(select count(*) from public.reports where status='open'),'tickets_open',(select count(*) from public.tickets where status in ('open','pending'))),
   'content',jsonb_build_object('events_active',(select count(*) from public.live_events e where e.state='published' and public._event_status(e)='active'),
        'event_responses_today',(select count(*) from public.live_event_responses where created_at>=midnight),
        'mission_claims_today',(select count(*) from public.mission_claims where claimed_at>=midnight),
        'reward_claims_today',(select count(*) from public.reward_claims where claimed_at>=midnight)+(select count(*) from public.gift_claims where claimed_at>=midnight)),
   'store',case when fin then jsonb_build_object('purchases_today',(select count(*) from public.purchases where status='paid' and created_at>=midnight),
        'revenue_today',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=midnight)) else null end,
   'errors_1h',(select count(*) from public.error_log where created_at>now()-interval '1 hour'),
   'signals',(select coalesce(jsonb_object_agg(topic,ver),'{}') from public.admin_live_signals));
end $$;
revoke execute on function public.admin_live_stats() from public, anon;
grant execute on function public.admin_live_stats() to authenticated;

-- ===== إشارة فورية عند التسجيل أو تأكيد البريد (لا تُفشل المصادقة أبدًا: أي خطأ يُتجاهل)
create or replace function public._live_auth_bump() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
begin begin perform public._live_signal('players'); exception when others then null; end; return null; end $$;
revoke execute on function public._live_auth_bump() from public, anon, authenticated;
do $do$ begin
  if exists(select 1 from information_schema.columns where table_schema='auth' and table_name='users' and column_name='email_confirmed_at') then
    drop trigger if exists admin_live_auth_confirm on auth.users;
    create trigger admin_live_auth_confirm after update of email_confirmed_at on auth.users for each row
      when (old.email_confirmed_at is distinct from new.email_confirmed_at) execute function public._live_auth_bump();
  end if;
end $do$;

-- ===== تطبيق «إغلاق التسجيل» و«وضع الصيانة» على الخادم (كانا علامتين في لوحة الإدارة لا يطبقهما شيء)
-- يمنع فقط الانضمام الجديد لسيرفر (اختيار دولة). لا يمس اللاعبين المنضمين ولا الحفظ ولا الحسابات. المسؤولون مستثنون.
create or replace function public._flag_on(p_key text) returns boolean language sql stable security definer set search_path=public, pg_temp as $$
  select coalesce((select value in ('true'::jsonb,'"true"'::jsonb,'1'::jsonb,'"1"'::jsonb) from public.game_flags where key=p_key),false) $$;
revoke execute on function public._flag_on(text) from public, anon, authenticated;
create or replace function public._join_gate() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
begin
  if exists(select 1 from public.admin_members m where m.user_id=new.user_id and m.active) then return new; end if;
  if public._flag_on('maintenance_mode') then raise exception 'MAINTENANCE'; end if;
  if exists(select 1 from public.game_flags where key='registration_open') and not public._flag_on('registration_open') then raise exception 'REGISTRATION_CLOSED'; end if;
  return new;
end $$;
revoke execute on function public._join_gate() from public, anon, authenticated;
drop trigger if exists join_gate on public.server_players;
create trigger join_gate before insert on public.server_players for each row execute function public._join_gate();

-- ======================== 0018_admin_finance_gating.sql (sha256:8495c6bdc7b3) ========================
-- EMPIRE X — 0018: حجب البيانات المالية على الخادم عمّن لا يملك finance.view (إضافي، آمن للتكرار، لا يحذف بيانات)
-- قبل هذا الترحيل كان كل من يملك analytics.view أو players.view يرى:
--   admin_analytics: الإيرادات/ARPU/ARPPU/التحول/الإيرادات الشهرية
--   admin_players_search: مبلغ إنفاق كل لاعب + الفرز حسب الإنفاق + تصفية «مشترون/غير مشترين» (تكشف الإنفاق حتى لو حُجب العمود)
--   admin_player: سجل مشتريات اللاعب بالمبالغ
-- الأسلوب: الدالة الأصلية تُعاد تسميتها إلى _core (غير قابلة للتنفيذ لأي دور عام) وتُستبدل بغلاف يتحقق من الصلاحية على الخادم.
-- الغلاف آمن للتكرار: إن أعادت ترحيلات سابقة إنشاء الدالة الكاملة، يستبدل الغلاف النسخة الأساسية القديمة بالجديدة.

create or replace function public._admin_wrap_core(p_name text, p_args text) returns void language plpgsql set search_path=public, pg_temp as $$
declare full_sig text:=format('public.%I(%s)',p_name,p_args); core_name text:='_'||p_name||'_core'; core_sig text:=format('public.%I(%s)',core_name,p_args); src text;
begin
  if to_regprocedure(full_sig) is null then return; end if;
  select prosrc into src from pg_proc where oid=to_regprocedure(full_sig);
  if position(core_name in src)>0 then return; end if;                 -- الغلاف مركّب مسبقًا
  if to_regprocedure(core_sig) is not null then execute 'drop function '||core_sig; end if;  -- نسخة أساسية قديمة: تُستبدل بالأحدث
  execute format('alter function %s rename to %I', full_sig, core_name);
  execute format('revoke execute on function %s from public, anon, authenticated', core_sig);
end $$;
revoke execute on function public._admin_wrap_core(text,text) from public, anon, authenticated;

select public._admin_wrap_core('admin_analytics','integer');
select public._admin_wrap_core('admin_players_search','jsonb');
select public._admin_wrap_core('admin_player','uuid');

-- ===== admin_analytics: مؤشرات الاستخدام لمن يملك analytics.view، والمالية فقط مع finance.view
create or replace function public.admin_analytics(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r jsonb;
begin perform public._admin_require('analytics.view');
  r:=public._admin_analytics_core(p_days);
  if not public.admin_has('finance.view') then r:=jsonb_set(r,'{monetization}','null'::jsonb)||jsonb_build_object('finance_hidden',true); end if;
  return r;
end $$;

-- ===== admin_players_search: لا عمود إنفاق ولا فرز ولا تصفية مالية بدون finance.view (رفض صريح بدل تجاهل صامت)
create or replace function public.admin_players_search(p jsonb) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r jsonb; fin boolean;
begin perform public._admin_require('players.view');
  fin:=public.admin_has('finance.view');
  if not fin and (coalesce(p->>'sort','')='spent' or (p ? 'buyers' and jsonb_typeof(p->'buyers')<>'null')) then raise exception 'FINANCE_PERMISSION_REQUIRED'; end if;
  r:=public._admin_players_search_core(p);
  if not fin then
    r:=jsonb_set(r,'{rows}',(select coalesce(jsonb_agg(x-'spent'),'[]') from jsonb_array_elements(coalesce(r->'rows','[]')) x))||jsonb_build_object('finance_hidden',true);
  end if;
  return r;
end $$;

-- ===== admin_player: سجل المشتريات بالمبالغ فقط مع finance.view
create or replace function public.admin_player(p_user uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r jsonb;
begin perform public._admin_require('players.view');
  r:=public._admin_player_core(p_user);
  if not public.admin_has('finance.view') then r:=jsonb_set(r,'{purchases}','null'::jsonb)||jsonb_build_object('finance_hidden',true); end if;
  return r;
end $$;

revoke execute on function public.admin_analytics(int), public.admin_players_search(jsonb), public.admin_player(uuid) from public, anon;
grant execute on function public.admin_analytics(int), public.admin_players_search(jsonb), public.admin_player(uuid) to authenticated;

-- ======================== 0019_flags_missions_errors.sql (sha256:2c8569296c34) ========================
-- EMPIRE X — 0019: تطبيق مفاتيح الصيانة والتسجيل وفق غرضها، إعادة المهام اليومية بتوقيت السعودية، سجل أخطاء مفصّل للوحة الإدارة
-- إضافي، آمن للتكرار، لا يحذف ولا يعدّل بيانات لاعبين. الحفظ لا يُمنع أبدًا (لا ضياع تقدم).

-- ===== ١) إغلاق التسجيل = لا حسابات جديدة (البريد وGoogle) + لا انضمام جديد (join_gate في 0017)
--     يُطبَّق على auth.users قبل الإدراج. لا يمس الحسابات الحالية ولا تسجيل الدخول. القراءة الآمنة: أي خطأ في القراءة = مفتوح.
create or replace function public._registration_gate() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
declare closed boolean:=false;
begin
  begin
    closed:=exists(select 1 from public.game_flags where key='registration_open') and not public._flag_on('registration_open');
  exception when others then closed:=false; end;
  if closed then raise exception 'REGISTRATION_CLOSED' using hint='التسجيل مغلق مؤقتًا من إدارة اللعبة'; end if;
  return new;
end $$;
revoke execute on function public._registration_gate() from public, anon, authenticated;
drop trigger if exists registration_gate on auth.users;
create trigger registration_gate before insert on auth.users for each row execute function public._registration_gate();

-- ===== ٢) وضع الصيانة = لا دخول للعبة لغير فريق الإدارة (load_state)، ولا انضمام جديد (join_gate)
--     الحفظ (save_state) يستمر لمن كان داخل اللعبة حتى لا يضيع تقدمه. الواجهة تعرض شاشة الصيانة (game_status).
select public._admin_wrap_core('load_state','uuid');
create or replace function public.load_state(p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin
  if public._flag_on('maintenance_mode') and not exists(select 1 from public.admin_members m where m.user_id=auth.uid() and m.active) then
    raise exception 'MAINTENANCE'; end if;
  return public._load_state_core(p_server);
end $$;
revoke execute on function public.load_state(uuid) from public, anon;
grant execute on function public.load_state(uuid) to authenticated, service_role;

-- ===== ٣) المهام اليومية تُعاد عند منتصف الليل بتوقيت السعودية (الأسبوعية/الشهرية بلا تغيير)
create or replace function public._mission_period(m public.missions,p_at timestamptz default now()) returns text language sql stable set search_path=public, pg_temp as $$
  select case m.repeat when 'daily' then to_char(p_at at time zone 'Asia/Riyadh','YYYY-MM-DD') when 'weekly' then to_char(p_at at time zone 'utc','IYYY-"W"IW') when 'monthly' then to_char(p_at at time zone 'utc','YYYY-MM') else 'once' end $$;
create or replace function public._mission_period_start(m public.missions,p_at timestamptz default now()) returns timestamptz language sql stable set search_path=public, pg_temp as $$
  select greatest(m.starts_at,case m.repeat when 'daily' then date_trunc('day',p_at at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh' when 'weekly' then date_trunc('week',p_at at time zone 'utc') at time zone 'utc'
    when 'monthly' then date_trunc('month',p_at at time zone 'utc') at time zone 'utc' else m.starts_at end) $$;
-- منع المكافأة المزدوجة يوم الانتقال (ودائمًا): لا استلام ثانٍ لمهمة يومية في اليوم السعودي نفسه مهما كان مفتاح الفترة القديم
create or replace function public._mission_daily_guard() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
begin
  if exists(select 1 from public.missions m where m.id=new.mission_id and m.repeat='daily')
     and exists(select 1 from public.mission_claims c where c.mission_id=new.mission_id and c.user_id=new.user_id and c.server_id=new.server_id
                and c.claimed_at>=date_trunc('day',now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh') then
    raise exception 'ALREADY_CLAIMED'; end if;
  return new;
end $$;
revoke execute on function public._mission_daily_guard() from public, anon, authenticated;
drop trigger if exists mission_daily_guard on public.mission_claims;
create trigger mission_daily_guard before insert on public.mission_claims for each row execute function public._mission_daily_guard();

-- ===== ٤) سجل الأخطاء في لوحة الإدارة: الوقت، الخطورة، نوع الجهاز، النظام، المتصفح، إصدار اللعبة — بلا بيانات شخصية
--     (لا يُعاد نص user-agent الخام، ولا البريد، ولا معرّف الحساب الداخلي؛ فقط المعرّف العام للاعب لمن يملك players.view)
create or replace function public._ua_parse(ua text) returns jsonb language sql immutable set search_path=public, pg_temp as $$
  select jsonb_build_object(
    'device',case when ua is null or ua='' then null when ua ~* 'ipad|tablet' then 'tablet' when ua ~* 'mobi|android|iphone' then 'mobile' else 'desktop' end,
    'os',case when ua ~* 'android' then 'Android' when ua ~* 'iphone|ipad|ipod' then 'iOS' when ua ~* 'windows' then 'Windows' when ua ~* 'mac os' then 'macOS' when ua ~* 'linux' then 'Linux' else null end,
    'browser',case when ua ~* 'samsungbrowser' then 'Samsung Internet' when ua ~* 'edg/' then 'Edge' when ua ~* 'firefox|fxios' then 'Firefox' when ua ~* 'crios|chrome' then 'Chrome' when ua ~* 'safari' then 'Safari' else null end) $$;
revoke execute on function public._ua_parse(text) from public, anon, authenticated;
create or replace function public.admin_errors(p_ref text default null, p_limit int default 50) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare pv boolean:=public.admin_has('players.view');
begin perform public._admin_require('game.view');
  return (select coalesce(jsonb_agg(q),'[]') from (
    select e.id,e.created_at at,coalesce(e.context->>'ref','') ref,coalesce(e.context->>'src','game') src,coalesce(e.context->>'rpc','') rpc,coalesce(e.context->>'code','') code,
           coalesce(e.context->>'page','') page,left(e.message,200) message,
           case when e.message ~ '^(PANEL|failClosed)' then 'critical' when e.message ~ '^وعد مرفوض' or e.context->>'rpc' is not null then 'warning' else 'error' end severity,
           nullif(e.context->>'build','') build, public._ua_parse(e.context->>'ua') client, (e.context->>'online')::boolean online,
           case when pv then (select public_id from public.profiles where id=e.user_id) end player
    from public.error_log e where p_ref is null or e.context->>'ref'=upper(btrim(p_ref)) order by e.id desc limit least(greatest(coalesce(p_limit,50),1),200)) q);
end $$;
revoke execute on function public.admin_errors(text,int) from public, anon;
grant execute on function public.admin_errors(text,int) to authenticated;


-- ======================== تحصين إضافي (آمن): سحب TRUNCATE/TRIGGER/REFERENCES/MAINTAIN من الأدوار العامة
-- (منحتها إعدادات Supabase الافتراضية لبعض الجداول؛ لا تستخدمها اللعبة ولا تمر عبر RLS)
do $$ declare r record; pv text:=case when current_setting('server_version_num')::int>=170000 then 'truncate, trigger, references, maintain' else 'truncate, trigger, references' end; begin
  for r in select c.relname from pg_class c where c.relnamespace='public'::regnamespace and c.relkind='r' loop
    execute format('revoke %s on public.%I from anon, authenticated', pv, r.relname);
  end loop; end $$;

-- ======================== تحقق نهائي داخل المعاملة: أي فشل يلغي الترقية كلها
do $$ declare x record; h text; c bigint; begin
  for x in select * from _adm_pre loop
    execute case x.t
      when 'auth.users' then $q$select count(*), md5(coalesce(string_agg(id::text||coalesce(email,'')||coalesce(email_confirmed_at::text,''),',' order by id),'')) from auth.users$q$
      when 'profiles' then $q$select count(*), md5(coalesce(string_agg(id::text||coalesce(display_name,'')||banned::text||is_admin::text||coalesce(public_id,''),',' order by id),'')) from public.profiles$q$
      when 'server_players' then $q$select count(*), md5(coalesce(string_agg(id::text||md5(coalesce(state::text,''))||diamonds::text||state_version::text,',' order by id),'')) from public.server_players$q$
      when 'servers' then $q$select count(*), md5(coalesce(string_agg(id::text||name||max_players::text,',' order by id),'')) from public.servers$q$
      when 'messages' then $q$select count(*), md5(coalesce(string_agg(id::text,',' order by id),'')) from public.messages$q$
      when 'purchases' then $q$select count(*), md5(coalesce(string_agg(id::text||status,',' order by id),'')) from public.purchases$q$
      else $q$select count(*), md5(coalesce(string_agg(id::text,',' order by id),'')) from public.econ_ledger$q$ end into c, h;
    if c<>x.n or h<>x.h then raise exception 'POSTCHECK: تغيّرت بيانات % (% → %) — أُلغيت الترقية', x.t, x.n, c; end if;
  end loop;
  if coalesce((select value::text from public.game_settings where key='econ_enforce_shares'),'0') not in ('0','"0"') then raise exception 'POSTCHECK: الإنفاذ ليس 0'; end if;
  if (select count(*) from public.admin_members) > current_setting('empirex.adm_pre')::bigint then raise exception 'POSTCHECK: أُضيف أعضاء إدارة أثناء الترقية (يجب ألا يُنقل أي حساب)'; end if;
  if to_regprocedure('public.admin_live_stats()') is null or to_regprocedure('public.admin_session()') is null or to_regprocedure('public._account_counts()') is null
     or to_regclass('public.admin_live_signals') is null then raise exception 'POSTCHECK: دوال/جداول ناقصة'; end if;
  if to_regprocedure('public.heartbeat(uuid,text)') is null then raise exception 'POSTCHECK: heartbeat الجديدة غير موجودة'; end if;
  if position('_admin_analytics_core' in (select prosrc from pg_proc where oid='public.admin_analytics(integer)'::regprocedure))=0
     or position('_admin_players_search_core' in (select prosrc from pg_proc where oid='public.admin_players_search(jsonb)'::regprocedure))=0
     or position('_admin_player_core' in (select prosrc from pg_proc where oid='public.admin_player(uuid)'::regprocedure))=0
     or has_function_privilege('authenticated','public._admin_analytics_core(integer)','execute') or has_function_privilege('authenticated','public._admin_players_search_core(jsonb)','execute') or has_function_privilege('authenticated','public._admin_player_core(uuid)','execute')
  then raise exception 'POSTCHECK: حجب المالية (0018) غير مركّب'; end if;
  if not exists(select 1 from pg_trigger where tgname='registration_gate' and tgrelid='auth.users'::regclass) or not exists(select 1 from pg_trigger where tgname='mission_daily_guard')
     or position('_load_state_core' in (select prosrc from pg_proc where oid='public.load_state(uuid)'::regprocedure))=0
     or not has_function_privilege('authenticated','public.load_state(uuid)','execute') or has_function_privilege('authenticated','public._load_state_core(uuid)','execute')
  then raise exception 'POSTCHECK: 0019 غير مركّب'; end if;
  if has_function_privilege('anon','public.admin_live_stats()','execute') or has_function_privilege('authenticated','public._account_counts()','execute')
     or has_function_privilege('authenticated','public.admin_bootstrap_owner(text)','execute') or has_function_privilege('authenticated','public._live_signal(text)','execute')
  then raise exception 'POSTCHECK: دالة داخلية مكشوفة'; end if;
  if exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and has_function_privilege('anon',p.oid,'execute')
            and p.proname not in ('game_status')) then raise exception 'POSTCHECK: دالة قابلة للتنفيذ للزوار: %', (select string_agg(proname,',') from pg_proc p where pronamespace='public'::regnamespace and has_function_privilege('anon',p.oid,'execute')); end if;
  if exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and not exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value like '%pg_temp'))
  then raise exception 'POSTCHECK: دالة بلا search_path آمن: %', (select string_agg(proname,',') from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and not exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value like '%pg_temp')); end if;
  if exists(select 1 from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity) then raise exception 'POSTCHECK: جدول بلا RLS'; end if;
  if exists(select 1 from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated') and privilege_type in ('TRUNCATE','TRIGGER','REFERENCES','MAINTAIN'))
  then raise exception 'POSTCHECK: صلاحيات TRUNCATE/TRIGGER باقية'; end if;
  raise notice 'EMPIRE X: ترقية لوحة الإدارة نجحت والتحقق سليم';
end $$;
commit;
select 'ADMIN UPGRADE OK' as result, (select count(*) from auth.users) accounts, (select count(distinct user_id) from public.server_players) joined,
  (select count(*) from public.admin_members) admin_members, (select value::text from public.game_settings where key='econ_enforce_shares') econ_enforce_shares;
