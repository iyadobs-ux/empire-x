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
