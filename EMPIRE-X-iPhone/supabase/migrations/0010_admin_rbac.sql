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
