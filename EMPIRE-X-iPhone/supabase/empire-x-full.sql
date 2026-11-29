-- ============================================================================
-- EMPIRE X | امباير اكس — قاعدة البيانات الكاملة (النسخة الأحدث)
-- شغّل هذا الملف كاملًا دفعة واحدة في Supabase ← SQL Editor ← New query ← Run.
-- يشمل: 0001 الأساس (حسابات، سيرفرات، حجز الدول، حفظ التقدم المُتحقَّق)
--        0002 فحوص البنية التحتية  |  0003 النظام الاجتماعي (دردشة، أصدقاء، عروض، إشراف)
--        0004 تحصين الحفظ  |  0005 سعة السيرفرات 174
--        0006 حماية الاقتصاد | 0007 أداء الأسهم | 0008 تحصين أمني | 0009 التحقق من مدخلات التداول
--        + بيانات السيرفرات الأولية + تفعيل Realtime.
-- آمن لإعادة التشغيل (idempotent): لا يحذف بيانات اللاعبين.
-- ============================================================================
-- EMPIRE X — المخطط الأساسي (Supabase / PostgreSQL)
-- يُشغَّل مرة واحدة من SQL Editor أو عبر supabase db push

create table if not exists public.profiles(
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'لاعب',
  is_admin boolean not null default false,
  banned boolean not null default false,
  ban_reason text,
  created_at timestamptz not null default now(),
  last_seen timestamptz
);

create table if not exists public.servers(
  id uuid primary key default gen_random_uuid(),
  name text not null,
  max_players int not null default 100 check (max_players between 1 and 5000),
  is_private boolean not null default false,
  join_code text,
  status text not null default 'open' check (status in ('open','closed')),
  season int not null default 1,
  created_at timestamptz not null default now()
);

create table if not exists public.server_players(
  id uuid primary key default gen_random_uuid(),
  server_id uuid not null references public.servers(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  country_id text not null,
  state jsonb,
  state_version int not null default 0,
  diamonds int not null default 20 check (diamonds >= 0),
  dia_seen int not null default 20,
  dia_free_today int not null default 0,
  dia_day date not null default current_date,
  score numeric not null default 0,
  violations int not null default 0,
  flagged boolean not null default false,
  last_saved timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique(server_id,country_id),
  unique(server_id,user_id)
);

create table if not exists public.gifts(
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles(id) on delete cascade,
  server_id uuid references public.servers(id) on delete cascade,
  message text not null,
  payload jsonb not null default '{}',
  created_at timestamptz not null default now(),
  expires_at timestamptz
);
create table if not exists public.gift_claims(
  gift_id uuid references public.gifts(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  claimed_at timestamptz not null default now(),
  primary key(gift_id,user_id)
);

create table if not exists public.purchases(
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id),
  server_id uuid references public.servers(id),
  product_id text not null,
  amount_sar numeric(10,2) not null,
  diamonds int not null default 0,
  provider text not null,
  provider_ref text not null unique,
  status text not null default 'paid',
  created_at timestamptz not null default now()
);

create table if not exists public.server_feed(
  id bigint generated always as identity primary key,
  server_id uuid not null references public.servers(id) on delete cascade,
  kind text not null default 'info',
  body text not null,
  created_at timestamptz not null default now()
);
create index if not exists server_feed_idx on public.server_feed(server_id,id desc);

create table if not exists public.world_events(
  id uuid primary key default gen_random_uuid(),
  server_id uuid references public.servers(id) on delete cascade,
  title text not null,
  payload jsonb not null default '{}',
  starts_at timestamptz not null default now(),
  ends_at timestamptz
);

create table if not exists public.game_settings(key text primary key, value jsonb not null);
insert into public.game_settings(key,value) values
 ('res_max_hourly','40000'),('res_burst','60000'),('dia_free_daily','600'),('max_state_bytes','3000000'),('max_clock_skew_sec','600')
on conflict do nothing;

create table if not exists public.audit_log(
  id bigint generated always as identity primary key,
  actor uuid, action text not null, detail jsonb, created_at timestamptz not null default now());
create table if not exists public.error_log(
  id bigint generated always as identity primary key,
  user_id uuid, message text, context jsonb, created_at timestamptz not null default now());

-- ---------- helpers
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path=public as
$$ select coalesce((select is_admin from public.profiles where id=auth.uid()),false) $$;

create or replace function public.setting(k text) returns numeric language sql stable security definer set search_path=public as
$$ select (value#>>'{}')::numeric from public.game_settings where key=k $$;

create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path=public as $$
begin
  insert into public.profiles(id,display_name) values(new.id,coalesce(nullif(split_part(new.raw_user_meta_data->>'name',' ',1),''),split_part(new.email,'@',1),'لاعب')) on conflict do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

-- ---------- RLS
alter table public.profiles enable row level security;
alter table public.servers enable row level security;
alter table public.server_players enable row level security;
alter table public.gifts enable row level security;
alter table public.gift_claims enable row level security;
alter table public.purchases enable row level security;
alter table public.server_feed enable row level security;
alter table public.world_events enable row level security;
alter table public.game_settings enable row level security;
alter table public.audit_log enable row level security;
alter table public.error_log enable row level security;

drop policy if exists p_profiles_sel on public.profiles; create policy p_profiles_sel on public.profiles for select using (id=auth.uid());
drop policy if exists p_profiles_upd on public.profiles; create policy p_profiles_upd on public.profiles for update using (id=auth.uid());
drop policy if exists p_servers_sel on public.servers; create policy p_servers_sel on public.servers for select using (not is_private or exists(select 1 from public.server_players sp where sp.server_id=servers.id and sp.user_id=auth.uid()));
drop policy if exists p_servers_admin on public.servers; create policy p_servers_admin on public.servers for select using (public.is_admin());
drop policy if exists p_sp_sel on public.server_players; create policy p_sp_sel on public.server_players for select using (user_id=auth.uid());
drop policy if exists p_gifts_sel on public.gifts; create policy p_gifts_sel on public.gifts for select using (user_id=auth.uid() or user_id is null);
drop policy if exists p_claims_sel on public.gift_claims; create policy p_claims_sel on public.gift_claims for select using (user_id=auth.uid());
drop policy if exists p_purch_sel on public.purchases; create policy p_purch_sel on public.purchases for select using (user_id=auth.uid());
drop policy if exists p_feed_sel on public.server_feed; create policy p_feed_sel on public.server_feed for select using (exists(select 1 from public.server_players sp where sp.server_id=server_feed.server_id and sp.user_id=auth.uid()));
drop policy if exists p_ev_sel on public.world_events; create policy p_ev_sel on public.world_events for select using (server_id is null or exists(select 1 from public.server_players sp where sp.server_id=world_events.server_id and sp.user_id=auth.uid()));
-- لا سياسات كتابة مباشرة: كل الكتابة عبر الدوال أدناه

-- صلاحيات الأعمدة: المستخدم لا يعدّل إلا الاسم
revoke all on all tables in schema public from anon, authenticated;
grant select on public.profiles, public.server_players, public.gifts, public.gift_claims, public.purchases, public.server_feed, public.world_events to authenticated;
grant update(display_name) on public.profiles to authenticated;
grant select(id,name,max_players,is_private,status,season,created_at) on public.servers to anon, authenticated;

-- ---------- player RPCs
create or replace function public.server_now() returns timestamptz language sql stable as $$ select now() $$;

create or replace function public.my_profile() returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  update public.profiles set last_seen=now() where id=auth.uid() returning * into r;
  return jsonb_build_object('id',r.id,'name',r.display_name,'banned',r.banned,'ban_reason',r.ban_reason,'is_admin',r.is_admin,'now',now());
end $$;

create or replace function public.set_display_name(p_name text) returns void language plpgsql security definer set search_path=public as $$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  p_name:=btrim(p_name);
  if length(p_name) not between 2 and 24 then raise exception 'BAD_NAME'; end if;
  update public.profiles set display_name=p_name where id=auth.uid();
end $$;

create or replace function public.list_servers() returns table(id uuid,name text,max_players int,players bigint,is_private boolean,season int,status text)
language sql stable security definer set search_path=public as $$
  select s.id,s.name,s.max_players,(select count(*) from public.server_players sp where sp.server_id=s.id),s.is_private,s.season,s.status
  from public.servers s where (not s.is_private or exists(select 1 from public.server_players sp where sp.server_id=s.id and sp.user_id=auth.uid())) order by s.created_at $$;

create or replace function public.taken_countries(p_server uuid) returns text[] language sql stable security definer set search_path=public as $$
  select coalesce(array_agg(country_id),'{}') from public.server_players where server_id=p_server $$;

create or replace function public.join_server(p_server uuid,p_country text,p_code text default null) returns jsonb language plpgsql security definer set search_path=public as $$
declare s public.servers; me public.profiles; n int; r public.server_players;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into s from public.servers where id=p_server for update;
  if not found then raise exception 'NO_SERVER'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid();
  if found then return jsonb_build_object('country_id',r.country_id,'rejoin',true); end if;
  if s.status<>'open' then raise exception 'SERVER_CLOSED'; end if;
  if s.is_private and coalesce(s.join_code,'')<>coalesce(p_code,'') then raise exception 'BAD_CODE'; end if;
  if p_country is null or p_country !~ '^[a-z]{2}$' then raise exception 'BAD_COUNTRY'; end if;
  select count(*) into n from public.server_players where server_id=p_server;
  if n>=s.max_players then raise exception 'SERVER_FULL'; end if;
  begin
    insert into public.server_players(server_id,user_id,country_id) values(p_server,auth.uid(),p_country);
  exception when unique_violation then raise exception 'COUNTRY_TAKEN'; end;
  insert into public.server_feed(server_id,kind,body) values(p_server,'join','🌍 انضم '||me.display_name||' وتولّى قيادة دولة جديدة');
  return jsonb_build_object('country_id',p_country,'rejoin',false);
end $$;

create or replace function public.load_state(p_server uuid) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid();
  if not found then raise exception 'NOT_JOINED'; end if;
  update public.server_players set dia_seen=diamonds where id=r.id;
  return jsonb_build_object('state',r.state,'version',r.state_version,'dia',r.diamonds,'country_id',r.country_id,'name',me.display_name,'now',now(),'flagged',r.flagged);
end $$;

-- حفظ مُتحقَّق منه: تحقق من تدرج الموارد والزمن والإصدار والألماس
create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  if p_state is null or jsonb_typeof(p_state)<>'object' then raise exception 'BAD_STATE'; end if;
  if pg_column_size(p_state)>setting('max_state_bytes') then raise exception 'STATE_TOO_LARGE'; end if;
  el:=greatest(0,extract(epoch from (now()-r.last_saved))/3600.0);
  if r.state is not null and jsonb_typeof(p_state->'res')='object' then
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      lim:=ov+setting('res_burst')+el*setting('res_max_hourly');
      if nv>lim then viol:=viol||('res_'||k); end if;
    end loop;
  end if;
  -- منع إرجاع الزمن أو تقديمه
  begin last_ms:=(p_state->>'last')::numeric; exception when others then last_ms:=null; end;
  if last_ms is not null then
    skew:=abs(last_ms/1000.0-extract(epoch from now()));
    if skew>setting('max_clock_skew_sec') then viol:=viol||'clock_skew'; end if;
  end if;
  if r.state is not null and (r.state->>'start') is not null and (p_state->>'start') is distinct from (r.state->>'start') then viol:=viol||'start_changed'; end if;
  if array_length(viol,1)>0 then
    update public.server_players set violations=violations+1,flagged=(violations+1>=5) where id=r.id;
    insert into public.audit_log(actor,action,detail) values(auth.uid(),'save_rejected',jsonb_build_object('server',p_server,'violations',viol));
    raise exception 'REJECTED:%',array_to_string(viol,',');
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=coalesce(p_score,0),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;

create or replace function public.get_roster(p_server uuid) returns table(country_id text,display_name text,score numeric,last_saved timestamptz)
language plpgsql stable security definer set search_path=public as $$
begin
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=auth.uid()) then raise exception 'NOT_JOINED'; end if;
  return query select sp.country_id,pr.display_name,sp.score,sp.last_saved from public.server_players sp join public.profiles pr on pr.id=sp.user_id where sp.server_id=p_server and not pr.banned order by sp.score desc limit 200;
end $$;

create or replace function public.pending_gifts(p_server uuid) returns setof public.gifts language sql stable security definer set search_path=public as $$
  select g.* from public.gifts g where (g.user_id=auth.uid() or g.user_id is null) and (g.server_id is null or g.server_id=p_server) and (g.expires_at is null or g.expires_at>now())
   and not exists(select 1 from public.gift_claims c where c.gift_id=g.id and c.user_id=auth.uid()) order by g.created_at $$;

create or replace function public.claim_gift(p_gift uuid) returns jsonb language plpgsql security definer set search_path=public as $$
declare g public.gifts; d int;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into g from public.gifts where id=p_gift and (user_id=auth.uid() or user_id is null) and (expires_at is null or expires_at>now());
  if not found then raise exception 'NO_GIFT'; end if;
  begin insert into public.gift_claims(gift_id,user_id) values(p_gift,auth.uid()); exception when unique_violation then raise exception 'ALREADY_CLAIMED'; end;
  d:=coalesce((g.payload->>'dia')::int,0);
  if d>0 then update public.server_players set diamonds=diamonds+d where user_id=auth.uid() and (g.server_id is null or server_id=g.server_id); end if;
  return g.payload;
end $$;

create or replace function public.log_error(p_msg text,p_ctx jsonb default null) returns void language plpgsql security definer set search_path=public as $$
begin
  if auth.uid() is null then return; end if;
  if (select count(*) from public.error_log where user_id=auth.uid() and created_at>now()-interval '1 minute')>20 then return; end if;
  insert into public.error_log(user_id,message,context) values(auth.uid(),left(p_msg,500),p_ctx);
end $$;

-- ---------- service-only: الشراء (يُستدعى من Edge Function بعد التحقق من بوابة الدفع)
create or replace function public.credit_purchase(p_ref text,p_user uuid,p_server uuid,p_product text,p_amount numeric,p_dia int,p_provider text) returns boolean language plpgsql security definer set search_path=public as $$
begin
  begin
    insert into public.purchases(user_id,server_id,product_id,amount_sar,diamonds,provider,provider_ref) values(p_user,p_server,p_product,p_amount,p_dia,p_provider,p_ref);
  exception when unique_violation then return false; end;
  update public.server_players set diamonds=diamonds+p_dia where user_id=p_user and (p_server is null or server_id=p_server);
  insert into public.audit_log(actor,action,detail) values(p_user,'purchase',jsonb_build_object('ref',p_ref,'product',p_product,'sar',p_amount));
  return true;
end $$;

-- ---------- admin RPCs
create or replace function public.admin_guard() returns void language plpgsql stable security definer set search_path=public as $$
begin if not public.is_admin() then raise exception 'FORBIDDEN'; end if; end $$;

create or replace function public.admin_stats() returns jsonb language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard();
  return jsonb_build_object('players',(select count(*) from public.profiles),'active24h',(select count(*) from public.profiles where last_seen>now()-interval '24 hours'),'servers',(select count(*) from public.servers),'banned',(select count(*) from public.profiles where banned),'flagged',(select count(*) from public.server_players where flagged),'revenue_sar',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid'),'purchases',(select count(*) from public.purchases),'errors24h',(select count(*) from public.error_log where created_at>now()-interval '24 hours'));
end $$;

create or replace function public.admin_players(p_q text default '') returns table(id uuid,display_name text,banned boolean,ban_reason text,last_seen timestamptz,servers bigint,flagged bigint)
language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard();
  return query select p.id,p.display_name,p.banned,p.ban_reason,p.last_seen,(select count(*) from public.server_players sp where sp.user_id=p.id),(select count(*) from public.server_players sp where sp.user_id=p.id and sp.flagged) from public.profiles p where p_q='' or p.display_name ilike '%'||p_q||'%' or p.id::text=p_q order by p.last_seen desc nulls last limit 200;
end $$;

create or replace function public.admin_ban(p_user uuid,p_banned boolean,p_reason text default null) returns void language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard();
  update public.profiles set banned=p_banned,ban_reason=case when p_banned then p_reason else null end where id=p_user;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),case when p_banned then 'ban' else 'unban' end,jsonb_build_object('user',p_user,'reason',p_reason));
end $$;

create or replace function public.admin_create_server(p_name text,p_max int,p_private boolean,p_code text default null) returns uuid language plpgsql security definer set search_path=public as $$
declare i uuid;
begin perform public.admin_guard();
  insert into public.servers(name,max_players,is_private,join_code) values(p_name,p_max,p_private,case when p_private then p_code end) returning id into i;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'create_server',jsonb_build_object('id',i,'name',p_name));
  return i;
end $$;

create or replace function public.admin_set_server(p_server uuid,p_status text,p_max int) returns void language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard();
  update public.servers set status=p_status,max_players=p_max where id=p_server;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_server',jsonb_build_object('id',p_server,'status',p_status,'max',p_max));
end $$;

create or replace function public.admin_send_gift(p_user uuid,p_server uuid,p_msg text,p_payload jsonb) returns uuid language plpgsql security definer set search_path=public as $$
declare i uuid;
begin perform public.admin_guard();
  insert into public.gifts(user_id,server_id,message,payload,expires_at) values(p_user,p_server,p_msg,coalesce(p_payload,'{}'),now()+interval '30 days') returning id into i;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'send_gift',jsonb_build_object('gift',i,'user',p_user,'payload',p_payload));
  return i;
end $$;

create or replace function public.admin_post_feed(p_server uuid,p_body text) returns void language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard();
  insert into public.server_feed(server_id,kind,body) values(p_server,'admin',left(p_body,300));
end $$;

create or replace function public.admin_create_event(p_server uuid,p_title text,p_payload jsonb,p_hours int) returns uuid language plpgsql security definer set search_path=public as $$
declare i uuid;
begin perform public.admin_guard();
  insert into public.world_events(server_id,title,payload,ends_at) values(p_server,p_title,coalesce(p_payload,'{}'),now()+make_interval(hours=>p_hours)) returning id into i;
  if p_server is not null then insert into public.server_feed(server_id,kind,body) values(p_server,'event','🌐 حدث عالمي: '||p_title); end if;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'create_event',jsonb_build_object('id',i,'title',p_title));
  return i;
end $$;

create or replace function public.admin_set_setting(p_key text,p_value jsonb) returns void language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard();
  insert into public.game_settings(key,value) values(p_key,p_value) on conflict(key) do update set value=excluded.value;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_setting',jsonb_build_object('key',p_key,'value',p_value));
end $$;

create or replace function public.admin_settings() returns setof public.game_settings language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard(); return query select * from public.game_settings order by key; end $$;

create or replace function public.admin_purchases() returns setof public.purchases language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard(); return query select * from public.purchases order by created_at desc limit 200; end $$;

create or replace function public.admin_logs(p_kind text default 'audit') returns table(id bigint,at timestamptz,who uuid,what text,detail jsonb) language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard();
  if p_kind='errors' then return query select e.id,e.created_at,e.user_id,e.message,e.context from public.error_log e order by e.id desc limit 200;
  else return query select a.id,a.created_at,a.actor,a.action,a.detail from public.audit_log a order by a.id desc limit 200; end if;
end $$;

create or replace function public.admin_server_countries(p_server uuid) returns table(country_id text,display_name text,score numeric,violations int,flagged boolean,last_saved timestamptz,diamonds int)
language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard();
  return query select sp.country_id,pr.display_name,sp.score,sp.violations,sp.flagged,sp.last_saved,sp.diamonds from public.server_players sp join public.profiles pr on pr.id=sp.user_id where sp.server_id=p_server order by sp.score desc;
end $$;

-- صلاحيات التنفيذ: لا شيء للزوار عدا القائمة العامة
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.server_now(), public.my_profile(), public.set_display_name(text), public.list_servers(), public.taken_countries(uuid), public.join_server(uuid,text,text), public.load_state(uuid), public.save_state(uuid,jsonb,int,numeric), public.get_roster(uuid), public.pending_gifts(uuid), public.claim_gift(uuid), public.log_error(text,jsonb) to authenticated;
grant execute on function public.admin_stats(), public.admin_players(text), public.admin_ban(uuid,boolean,text), public.admin_create_server(text,int,boolean,text), public.admin_set_server(uuid,text,int), public.admin_send_gift(uuid,uuid,text,jsonb), public.admin_post_feed(uuid,text), public.admin_create_event(uuid,text,jsonb,int), public.admin_set_setting(text,jsonb), public.admin_settings(), public.admin_purchases(), public.admin_logs(text), public.admin_server_countries(uuid) to authenticated;
grant execute on function public.credit_purchase(text,uuid,uuid,text,numeric,int,text) to service_role;
grant execute on function public.is_admin(), public.setting(text) to authenticated;

-- بث الأحداث الحية
do $$ begin
  begin alter publication supabase_realtime add table public.server_feed; exception when others then null; end;
end $$;


-- ===== 0002_infra_checks =====
-- EMPIRE X | امباير اكس — 0002: التحقق من بيانات البنية التحتية الوطنية على الخادم
create or replace function public.infra_violations(o jsonb,n jsonb,el numeric,gold_allow numeric) returns text[] language plpgsql immutable as $f$
declare v text[]:='{}'; k text; p jsonb; sl_n numeric:=0; sl_o numeric:=0; inv_n numeric:=0; inv_o numeric:=0; dn numeric; do_ numeric; ql int:=0; lv numeric; ef numeric; x numeric;
 ids text[]:=array['road_hw','road_tun','rail_p','rail_f','rail_m','air_dom','air_int','air_cargo','port_c','port_o','pow_gas','pow_sol','pow_nuc','pow_grid','wat_des','wat_dam','wat_net','tel_fib','tel_5g','tel_dc','hea_h','hea_med','hea_em','edu_s','edu_u','edu_r','urb_smart','urb_park','urb_sport','urb_zone'];
begin
  if n is null or n='null'::jsonb then return v; end if;
  if jsonb_typeof(n)<>'object' then return array['inf_type']; end if;
  if jsonb_typeof(n->'P')='object' then
    for k,p in select * from jsonb_each(n->'P') loop
      begin
        if jsonb_typeof(p)<>'object' then v:=array_append(v,'inf_entry_type'); continue; end if;
        lv:=(p->>'lv')::numeric; ef:=(p->>'eff')::numeric;
        if lv<0 or lv>10 or lv<>floor(lv) then v:=array_append(v,'inf_level_range'); end if;
        if ef<-0.01 or ef>100.01 then v:=array_append(v,'inf_eff_range'); end if;
        if not ((p->>'id')=any(ids)) then v:=array_append(v,'inf_unknown_project'); end if;
        if k !~ '^c[0-9]{1,2}[|]' then v:=array_append(v,'inf_bad_key'); end if;
        sl_n:=sl_n+lv;
        if coalesce((p->>'mig')::int,0)=0 then inv_n:=inv_n+coalesce((p->>'inv')::numeric,0); end if;
      exception when others then v:=array_append(v,'inf_bad_entry'); end;
    end loop;
  end if;
  if jsonb_typeof(n->'J')='array' then
    if jsonb_array_length(n->'J')>6 then v:=array_append(v,'inf_too_many_joint'); end if;
    for p in select * from jsonb_array_elements(n->'J') loop
      begin x:=(p->>'sh')::numeric; if x<30 or x>80 then v:=array_append(v,'inf_joint_share'); end if; exception when others then v:=array_append(v,'inf_joint_bad'); end;
    end loop;
  end if;
  if jsonb_typeof(n->'q')='array' and jsonb_array_length(n->'q')>4 then v:=array_append(v,'inf_queue_len'); end if;
  if jsonb_typeof(n->'co')='array' and jsonb_array_length(n->'co')>6 then v:=array_append(v,'inf_companies'); end if;
  begin x:=coalesce((n->>'mb')::numeric,1); if x<0 or x>2 then v:=array_append(v,'inf_budget'); end if; exception when others then v:=array_append(v,'inf_budget'); end;
  if jsonb_typeof(n->'ct')='object' then
    for k,p in select * from jsonb_each(n->'ct') loop
      begin x:=(p->>'r')::numeric; if x<0 or x>100 then v:=array_append(v,'inf_rating'); end if; exception when others then v:=array_append(v,'inf_rating'); end;
    end loop;
  end if;
  if o is not null and jsonb_typeof(o)='object' then
    if jsonb_typeof(o->'P')='object' then
      for k,p in select * from jsonb_each(o->'P') loop
        begin sl_o:=sl_o+(p->>'lv')::numeric; if coalesce((p->>'mig')::int,0)=0 then inv_o:=inv_o+coalesce((p->>'inv')::numeric,0); end if; exception when others then null; end;
      end loop;
    elsif jsonb_typeof(o->'lv')='object' then
      for k,p in select * from jsonb_each(o->'lv') loop begin sl_o:=sl_o+p::text::numeric; exception when others then null; end; end loop;
    end if;
    begin dn:=coalesce((n->>'done')::numeric,0); do_:=coalesce((o->>'done')::numeric,0);
      if dn<do_ then v:=array_append(v,'inf_done_back'); end if;
      if jsonb_typeof(o->'q')='array' then ql:=jsonb_array_length(o->'q'); end if;
      if dn-do_>4+ql+floor(el*30) then v:=array_append(v,'inf_done_jump'); end if;
      if sl_n-sl_o>greatest(0,dn-do_) then v:=array_append(v,'inf_levels_free'); end if;
    exception when others then v:=array_append(v,'inf_done_bad'); end;
    if inv_n-inv_o>gold_allow then v:=array_append(v,'inf_invest_exceeds'); end if;
  end if;
  return v;
end $f$;

create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  if p_state is null or jsonb_typeof(p_state)<>'object' then raise exception 'BAD_STATE'; end if;
  if pg_column_size(p_state)>setting('max_state_bytes') then raise exception 'STATE_TOO_LARGE'; end if;
  el:=greatest(0,extract(epoch from (now()-r.last_saved))/3600.0);
  if r.state is not null and jsonb_typeof(p_state->'res')='object' then
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      lim:=ov+setting('res_burst')+el*setting('res_max_hourly');
      if nv>lim then viol:=viol||('res_'||k); end if;
    end loop;
  end if;
  -- فحص بيانات البنية التحتية الوطنية (الخادم لا يقبل مستويات أو كفاءات أو استثمارات غير منطقية)
  viol:=viol||public.infra_violations(r.state->'inf',p_state->'inf',el,coalesce((r.state->'res'->>'gold')::numeric,0)+setting('res_burst')+el*setting('res_max_hourly'));
  -- منع إرجاع الزمن أو تقديمه
  begin last_ms:=(p_state->>'last')::numeric; exception when others then last_ms:=null; end;
  if last_ms is not null then
    skew:=abs(last_ms/1000.0-extract(epoch from now()));
    if skew>setting('max_clock_skew_sec') then viol:=array_append(viol,'clock_skew'); end if;
  end if;
  if r.state is not null and (r.state->>'start') is not null and (p_state->>'start') is distinct from (r.state->>'start') then viol:=array_append(viol,'start_changed'); end if;
  if array_length(viol,1)>0 then
    update public.server_players set violations=violations+1,flagged=(violations+1>=5) where id=r.id;
    insert into public.audit_log(actor,action,detail) values(auth.uid(),'save_rejected',jsonb_build_object('server',p_server,'violations',viol));
    raise exception 'REJECTED:%',array_to_string(viol,',');
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=coalesce(p_score,0),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;


-- ===== 0003_social + تقييد الصلاحيات =====
-- EMPIRE X | امباير اكس — 0003: النظام الاجتماعي (محادثات، أصدقاء، ملفات، عروض، بلاغات)
-- كل الكتابة عبر دوال security definer تتحقق من الهوية والصلاحيات. القراءة عبر RLS.

alter table public.profiles add column if not exists public_id text;
alter table public.profiles add column if not exists avatar text not null default '👑';
alter table public.profiles add column if not exists show_last_seen boolean not null default true;
create unique index if not exists profiles_public_id_key on public.profiles(public_id);
create or replace function public.profiles_pid() returns trigger language plpgsql as $$
begin
  if new.public_id is null then
    loop new.public_id:='EX-'||lpad((floor(random()*100000000))::int::text,8,'0');
      exit when not exists(select 1 from public.profiles where public_id=new.public_id);
    end loop;
  end if; return new;
end $$;
drop trigger if exists profiles_pid_tr on public.profiles;
create trigger profiles_pid_tr before insert on public.profiles for each row execute function public.profiles_pid();
update public.profiles set public_id=null where false;
do $$ declare r record; begin for r in select id from public.profiles where public_id is null loop
  update public.profiles set public_id='EX-'||lpad((floor(random()*100000000))::int::text,8,'0') where id=r.id; end loop; end $$;

insert into public.game_settings(key,value) values ('gift_min_age_hours','24'),('gift_cap_each','3000'),('gift_cap_daily','6000'),('msg_rate_10s','8'),('offer_hours','48') on conflict do nothing;

create table if not exists public.alliances(
  id uuid primary key default gen_random_uuid(),
  server_id uuid not null references public.servers(id) on delete cascade,
  name text not null check(char_length(name) between 3 and 24),
  owner uuid not null references public.profiles(id),
  created_at timestamptz not null default now(), unique(server_id,name));
create table if not exists public.alliance_members(
  alliance_id uuid not null references public.alliances(id) on delete cascade,
  server_id uuid not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member', joined_at timestamptz not null default now(),
  primary key(alliance_id,user_id), unique(server_id,user_id));
create table if not exists public.chat_groups(id uuid primary key default gen_random_uuid(), name text not null check(char_length(name) between 2 and 40), owner uuid not null references public.profiles(id), created_at timestamptz not null default now());
create table if not exists public.chat_group_members(group_id uuid references public.chat_groups(id) on delete cascade, user_id uuid references public.profiles(id) on delete cascade, joined_at timestamptz not null default now(), primary key(group_id,user_id));
create table if not exists public.friendships(
  a uuid not null references public.profiles(id) on delete cascade, b uuid not null references public.profiles(id) on delete cascade,
  status text not null check(status in('pending','accepted')), requested_by uuid not null, created_at timestamptz not null default now(),
  primary key(a,b), check(a<b));
create table if not exists public.blocks(blocker uuid references public.profiles(id) on delete cascade, blocked uuid references public.profiles(id) on delete cascade, created_at timestamptz not null default now(), primary key(blocker,blocked), check(blocker<>blocked));
create table if not exists public.messages(
  id bigint generated always as identity primary key,
  channel text not null, server_id uuid, sender uuid not null references public.profiles(id) on delete cascade,
  sname text, cc text, lvl int, body text not null check(char_length(body)<=1000),
  kind text not null default 'text' check(kind in('text','offer','system')),
  offer_id uuid, reply_to bigint, client_id text, deleted boolean not null default false,
  created_at timestamptz not null default now(), unique(sender,client_id));
create index if not exists messages_chan_idx on public.messages(channel,id desc);
create table if not exists public.channel_prefs(user_id uuid references public.profiles(id) on delete cascade, channel text, muted boolean not null default false, last_read bigint not null default 0, primary key(user_id,channel));
create table if not exists public.offers(
  id uuid primary key default gen_random_uuid(), server_id uuid not null references public.servers(id) on delete cascade,
  from_user uuid not null references public.profiles(id) on delete cascade, to_user uuid not null references public.profiles(id) on delete cascade,
  kind text not null, payload jsonb not null default '{}', escrow jsonb not null default '{}',
  status text not null default 'pending' check(status in('pending','accepted','rejected','countered','cancelled','expired')),
  parent uuid, created_at timestamptz not null default now(), resolved_at timestamptz, expires_at timestamptz not null);
create index if not exists offers_to_idx on public.offers(to_user,status); create index if not exists offers_from_idx on public.offers(from_user,status);
create table if not exists public.deliveries(
  id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
  server_id uuid, offer_id uuid, delta jsonb not null default '{}', grant_ jsonb not null default '{}', reason text,
  available_at timestamptz not null default now(), claimed_at timestamptz, created_at timestamptz not null default now());
create index if not exists deliveries_user_idx on public.deliveries(user_id,claimed_at);
create table if not exists public.treaties(server_id uuid, a uuid, b uuid, kind text, created_at timestamptz not null default now(), primary key(server_id,a,b,kind), check(a<b));
create table if not exists public.reports(
  id bigint generated always as identity primary key, reporter uuid not null references public.profiles(id) on delete cascade,
  target uuid not null references public.profiles(id) on delete cascade, message_id bigint, channel text,
  reason text not null, detail text, snapshot text, status text not null default 'open' check(status in('open','actioned','dismissed')),
  action text, handled_by uuid, handled_at timestamptz, created_at timestamptz not null default now());
create table if not exists public.chat_sanctions(id bigint generated always as identity primary key, user_id uuid not null references public.profiles(id) on delete cascade, kind text not null check(kind in('mute','chat_ban')), until timestamptz not null, reason text, by uuid, created_at timestamptz not null default now());
create table if not exists public.chat_words(word text primary key);
insert into public.chat_words(word) values ('fuck'),('shit'),('bitch'),('ابن الكلب'),('يلعن'),('حقير') on conflict do nothing;

alter table public.alliances enable row level security; alter table public.alliance_members enable row level security;
alter table public.chat_groups enable row level security; alter table public.chat_group_members enable row level security;
alter table public.friendships enable row level security; alter table public.blocks enable row level security;
alter table public.messages enable row level security; alter table public.channel_prefs enable row level security;
alter table public.offers enable row level security; alter table public.deliveries enable row level security;
alter table public.treaties enable row level security; alter table public.reports enable row level security;
alter table public.chat_sanctions enable row level security; alter table public.chat_words enable row level security;

create or replace function public.chan_ok(u uuid,ch text,w boolean default false) returns boolean language plpgsql stable security definer set search_path=public as $$
declare k text:=split_part(ch,':',1); a text:=split_part(ch,':',2); b text:=split_part(ch,':',3); uu text:='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
begin
  if u is null or ch is null then return false; end if;
  if k in('pub','trd','dip','off') then
    if a !~ uu then return false; end if;
    if k='off' and w then return exists(select 1 from public.profiles where id=u and is_admin); end if;
    return exists(select 1 from public.server_players where server_id=a::uuid and user_id=u);
  elsif k='all' then
    if a !~ uu then return false; end if;
    return exists(select 1 from public.alliance_members where alliance_id=a::uuid and user_id=u);
  elsif k='dm' then
    if a !~ uu or b !~ uu or not (a<b) then return false; end if;
    return a::uuid=u or b::uuid=u;
  elsif k='grp' then
    if a !~ uu then return false; end if;
    return exists(select 1 from public.chat_group_members where group_id=a::uuid and user_id=u);
  end if;
  return false;
end $$;

drop policy if exists p_msg_sel on public.messages; create policy p_msg_sel on public.messages for select using (public.chan_ok(auth.uid(),channel));
drop policy if exists p_prefs_sel on public.channel_prefs; create policy p_prefs_sel on public.channel_prefs for select using (user_id=auth.uid());
drop policy if exists p_off_sel on public.offers; create policy p_off_sel on public.offers for select using (from_user=auth.uid() or to_user=auth.uid());
drop policy if exists p_del_sel on public.deliveries; create policy p_del_sel on public.deliveries for select using (user_id=auth.uid());
drop policy if exists p_fr_sel on public.friendships; create policy p_fr_sel on public.friendships for select using (a=auth.uid() or b=auth.uid());
drop policy if exists p_bl_sel on public.blocks; create policy p_bl_sel on public.blocks for select using (blocker=auth.uid());
drop policy if exists p_grp_sel on public.chat_groups; create policy p_grp_sel on public.chat_groups for select using (exists(select 1 from public.chat_group_members m where m.group_id=id and m.user_id=auth.uid()));
drop policy if exists p_grpm_sel on public.chat_group_members; create policy p_grpm_sel on public.chat_group_members for select using (user_id=auth.uid());
drop policy if exists p_all_sel on public.alliances; create policy p_all_sel on public.alliances for select using (exists(select 1 from public.server_players sp where sp.server_id=alliances.server_id and sp.user_id=auth.uid()));
drop policy if exists p_allm_sel on public.alliance_members; create policy p_allm_sel on public.alliance_members for select using (user_id=auth.uid());
drop policy if exists p_tr_sel on public.treaties; create policy p_tr_sel on public.treaties for select using (a=auth.uid() or b=auth.uid());
grant select on public.messages,public.channel_prefs,public.offers,public.deliveries,public.friendships,public.blocks,public.chat_groups,public.chat_group_members,public.alliances,public.alliance_members,public.treaties to authenticated;
grant update(avatar,show_last_seen) on public.profiles to authenticated;

do $$ begin if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  begin alter publication supabase_realtime add table public.messages; exception when others then null; end;
  begin alter publication supabase_realtime add table public.offers; exception when others then null; end;
  begin alter publication supabase_realtime add table public.deliveries; exception when others then null; end;
  begin alter publication supabase_realtime add table public.friendships; exception when others then null; end;
end if; end $$;

-- ---------- helpers
create or replace function public.state_level(s jsonb) returns int language sql immutable as $$
  select greatest(1,least(100,(coalesce((select floor(sum(value::numeric)/2) from jsonb_each_text(coalesce(s->'lv','{}'::jsonb)) where value ~ '^[0-9.]+$'),0)
   + floor(coalesce((select count(*) from jsonb_object_keys(coalesce(s->'own','{}'::jsonb))),0)/6.0) - 1)::int)) $$;
create or replace function public.is_blocked(x uuid,y uuid) returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.blocks where (blocker=x and blocked=y) or (blocker=y and blocked=x)) $$;
create or replace function public.dm_channel(x uuid,y uuid) returns text language sql immutable as $$ select 'dm:'||least(x,y)||':'||greatest(x,y) $$;
create or replace function public.need_auth() returns uuid language plpgsql stable as $$
declare b boolean; begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select banned into b from public.profiles where id=auth.uid(); if coalesce(b,true) then raise exception 'BANNED'; end if;
  return auth.uid(); end $$;
create or replace function public.shared_server(x uuid,y uuid) returns uuid language sql stable security definer set search_path=public as $$
  select a.server_id from public.server_players a join public.server_players b on a.server_id=b.server_id where a.user_id=x and b.user_id=y limit 1 $$;
create or replace function public.badges_of(u uuid,srv uuid) returns text[] language plpgsql stable security definer set search_path=public as $$
declare r text[]:='{}'; p public.profiles; n int; rk int;
begin select * into p from public.profiles where id=u; if not found then return r; end if;
  if p.created_at<now()-interval '30 days' then r:=array_append(r,'🏛️ من القدامى'); end if;
  select count(*) into n from public.friendships where status='accepted' and (a=u or b=u); if n>=10 then r:=array_append(r,'🤝 محبوب'); end if;
  if exists(select 1 from public.alliances where owner=u) then r:=array_append(r,'⚔️ قائد تحالف'); end if;
  select count(*) into n from public.offers where status='accepted' and (from_user=u or to_user=u) and kind in('trade','res_sale','invest'); if n>=5 then r:=array_append(r,'💼 تاجر ماهر'); end if;
  if srv is not null then select count(*)+1 into rk from public.server_players where server_id=srv and score>(select score from public.server_players where server_id=srv and user_id=u); if rk<=3 then r:=array_append(r,'🏆 ضمن الثلاثة الأوائل'); end if; end if;
  return r; end $$;

-- ---------- messages
create or replace function public.send_message(p_channel text,p_body text,p_client_id text,p_reply_to bigint default null,p_server uuid default null) returns jsonb language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); prof public.profiles; sp public.server_players; v_body text; srv uuid; other uuid; v_id bigint; w text; i int:=0; pos int; r public.messages; rt public.messages;
begin
  if exists(select 1 from public.chat_sanctions where user_id=me and until>now()) then raise exception 'CHAT_MUTED'; end if;
  if not public.chan_ok(me,p_channel,true) then raise exception 'NO_ACCESS'; end if;
  v_body:=btrim(coalesce(p_body,'')); if char_length(v_body)<1 or char_length(v_body)>1000 then raise exception 'BAD_BODY'; end if;
  if p_client_id is null or char_length(p_client_id)>64 then raise exception 'BAD_CLIENT_ID'; end if;
  select * into r from public.messages where sender=me and client_id=p_client_id;
  if found then return jsonb_build_object('id',r.id,'created_at',r.created_at,'dup',true); end if;
  if split_part(p_channel,':',1)='dm' then
    other:=case when split_part(p_channel,':',2)::uuid=me then split_part(p_channel,':',3)::uuid else split_part(p_channel,':',2)::uuid end;
    if public.is_blocked(me,other) then raise exception 'BLOCKED'; end if;
  end if;
  if (select count(*) from public.messages where sender=me and created_at>now()-interval '10 seconds')>=coalesce(public.setting('msg_rate_10s'),8) then raise exception 'RATE_LIMIT'; end if;
  if (select count(*) from public.messages where sender=me and public.messages.body=p_body and created_at>now()-interval '60 seconds')>=2 then raise exception 'DUPLICATE_SPAM'; end if;
  if v_body ~* '(https?://|www\.|[a-z0-9-]+\.(com|net|org|io|ru|cn|xyz|info|me|tk|ly|top|site)([/ ]|$))' then raise exception 'LINKS_BLOCKED'; end if;
  for w in select word from public.chat_words loop
    i:=0; loop pos:=position(lower(w) in lower(v_body)); exit when pos=0 or i>20; v_body:=overlay(v_body placing '***' from pos for char_length(w)); i:=i+1; end loop;
  end loop;
  if p_reply_to is not null then select * into rt from public.messages where id=p_reply_to and channel=p_channel; if not found then raise exception 'BAD_REPLY'; end if; end if;
  srv:=case when split_part(p_channel,':',1) in('pub','trd','dip','off') then split_part(p_channel,':',2)::uuid else p_server end;
  select * into prof from public.profiles where id=me;
  if srv is not null then select * into sp from public.server_players where server_id=srv and user_id=me; end if;
  insert into public.messages(channel,server_id,sender,sname,cc,lvl,body,reply_to,client_id) values(p_channel,case when sp.id is null then null else srv end,me,prof.display_name,sp.country_id,case when sp.id is null then null else public.state_level(sp.state) end,v_body,p_reply_to,p_client_id) returning id into v_id;
  insert into public.channel_prefs(user_id,channel,last_read) values(me,p_channel,v_id) on conflict(user_id,channel) do update set last_read=greatest(public.channel_prefs.last_read,v_id);
  return jsonb_build_object('id',v_id,'created_at',now());
end $$;

create or replace function public.fetch_messages(p_channel text,p_before bigint default null,p_limit int default 30) returns table(id bigint,channel text,sender uuid,sname text,cc text,lvl int,body text,kind text,offer_id uuid,reply_to bigint,client_id text,deleted boolean,created_at timestamptz,avatar text)
language plpgsql stable security definer set search_path=public as $$
declare me uuid:=auth.uid();
begin
  if not public.chan_ok(me,p_channel) then raise exception 'NO_ACCESS'; end if;
  return query select m.id,m.channel,m.sender,m.sname,m.cc,m.lvl,case when m.deleted then '' else m.body end,m.kind,m.offer_id,m.reply_to,m.client_id,m.deleted,m.created_at,p.avatar
   from public.messages m join public.profiles p on p.id=m.sender
   where m.channel=p_channel and (p_before is null or m.id<p_before) and not exists(select 1 from public.blocks b where b.blocker=me and b.blocked=m.sender)
   order by m.id desc limit least(greatest(p_limit,1),50);
end $$;

create or replace function public.my_channels(p_server uuid) returns table(channel text,title text,kind text,muted boolean,unread bigint,last_id bigint,last_at timestamptz)
language plpgsql stable security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=me) then raise exception 'NOT_JOINED'; end if;
  return query
  with ch as (
    select 'pub:'||p_server c,'🌍 المحادثة العامة' t,'public' k union all
    select 'trd:'||p_server,'💼 التجارة والاستثمار','trade' union all
    select 'dip:'||p_server,'🕊️ الدبلوماسية','diplo' union all
    select 'off:'||p_server,'📢 إعلانات الإدارة','official' union all
    select 'all:'||m.alliance_id,'⚔️ '||a.name,'alliance' from public.alliance_members m join public.alliances a on a.id=m.alliance_id where m.user_id=me and m.server_id=p_server union all
    select 'grp:'||g.group_id,'👥 '||cg.name,'group' from public.chat_group_members g join public.chat_groups cg on cg.id=g.group_id where g.user_id=me union all
    select distinct x.channel,'✉️ '||coalesce((select display_name from public.profiles pr where pr.id=case when split_part(x.channel,':',2)::uuid=me then split_part(x.channel,':',3)::uuid else split_part(x.channel,':',2)::uuid end),'لاعب'),'dm' from public.messages x where x.channel like 'dm:%' and x.channel like '%'||me::text||'%'
  )
  select ch.c,ch.t,ch.k,coalesce(cp.muted,false),
   (select count(*) from public.messages m where m.channel=ch.c and m.id>coalesce(cp.last_read,0) and m.sender<>me and not exists(select 1 from public.blocks b where b.blocker=me and b.blocked=m.sender)),
   (select max(m.id) from public.messages m where m.channel=ch.c),(select max(m.created_at) from public.messages m where m.channel=ch.c)
  from ch left join public.channel_prefs cp on cp.user_id=me and cp.channel=ch.c;
end $$;
create or replace function public.mark_read(p_channel text) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); mx bigint;
begin if not public.chan_ok(me,p_channel) then raise exception 'NO_ACCESS'; end if;
  select coalesce(max(id),0) into mx from public.messages where channel=p_channel;
  insert into public.channel_prefs(user_id,channel,last_read) values(me,p_channel,mx) on conflict(user_id,channel) do update set last_read=greatest(public.channel_prefs.last_read,mx); end $$;
create or replace function public.set_mute(p_channel text,p_muted boolean) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin if not public.chan_ok(me,p_channel) then raise exception 'NO_ACCESS'; end if;
  insert into public.channel_prefs(user_id,channel,muted) values(me,p_channel,p_muted) on conflict(user_id,channel) do update set muted=p_muted; end $$;

-- ---------- profile / presence
create or replace function public.heartbeat() returns void language plpgsql security definer set search_path=public as $$
begin if auth.uid() is not null then update public.profiles set last_seen=now() where id=auth.uid(); end if; end $$;
create or replace function public.set_social_prefs(p_avatar text,p_show_last_seen boolean) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin if p_avatar is null or char_length(p_avatar)>8 then raise exception 'BAD_AVATAR'; end if;
  update public.profiles set avatar=p_avatar,show_last_seen=coalesce(p_show_last_seen,true) where id=me; end $$;
create or replace function public.my_social() returns jsonb language plpgsql stable security definer set search_path=public as $$
declare me uuid:=public.need_auth(); p public.profiles;
begin select * into p from public.profiles where id=me; return jsonb_build_object('id',p.id,'public_id',p.public_id,'avatar',p.avatar,'show_last_seen',p.show_last_seen,'name',p.display_name); end $$;

create or replace function public.get_profile(p_target uuid,p_server uuid) returns jsonb language plpgsql stable security definer set search_path=public as $$
declare me uuid:=public.need_auth(); p public.profiles; sp public.server_players; rk int; al text; pub jsonb; fr public.friendships; rel text:='none'; seen timestamptz;
begin
  select * into p from public.profiles where id=p_target; if not found then raise exception 'NO_PLAYER'; end if;
  if public.is_blocked(me,p_target) and me<>p_target then raise exception 'BLOCKED'; end if;
  select * into sp from public.server_players where server_id=p_server and user_id=p_target;
  if me<>p_target and not exists(select 1 from public.server_players where server_id=p_server and user_id=me) then raise exception 'NOT_JOINED'; end if;
  if sp.id is not null then select count(*)+1 into rk from public.server_players where server_id=p_server and score>sp.score; end if;
  select a.name into al from public.alliance_members m join public.alliances a on a.id=m.alliance_id where m.user_id=p_target and m.server_id=p_server;
  pub:=jsonb_build_object('econ',least(greatest(coalesce((sp.state->'pub'->>'econ')::numeric,0),0),1e9),'mil',least(greatest(coalesce((sp.state->'pub'->>'mil')::numeric,0),0),1e9));
  select * into fr from public.friendships where a=least(me,p_target) and b=greatest(me,p_target);
  if found then rel:=case when fr.status='accepted' then 'friend' when fr.requested_by=me then 'outgoing' else 'incoming' end; end if;
  seen:=case when p.show_last_seen or rel='friend' and p.show_last_seen then p.last_seen else null end;
  return jsonb_build_object('id',p.id,'name',p.display_name,'avatar',p.avatar,'public_id',p.public_id,'country_id',sp.country_id,'level',case when sp.id is null then null else public.state_level(sp.state) end,
   'rank',rk,'score',sp.score,'declared',pub,'alliance',al,'badges',public.badges_of(p_target,p_server),'joined',p.created_at,'rel',rel,'last_seen',seen,
   'online',coalesce(p.show_last_seen and p.last_seen>now()-interval '90 seconds',false),'me',me=p_target);
end $$;

-- ---------- friends
create or replace function public.search_players(p_q text,p_server uuid) returns table(id uuid,name text,avatar text,public_id text,country_id text)
language plpgsql stable security definer set search_path=public as $$
declare me uuid:=public.need_auth(); q text:=btrim(coalesce(p_q,''));
begin
  if char_length(q)<2 then return; end if;
  return query select p.id,p.display_name,p.avatar,p.public_id,sp.country_id from public.profiles p join public.server_players sp on sp.user_id=p.id and sp.server_id=p_server
   where p.id<>me and not p.banned and not public.is_blocked(me,p.id) and (p.display_name ilike '%'||q||'%' or p.public_id=upper(q) or sp.country_id=lower(q)) order by p.display_name limit 20;
end $$;
create or replace function public.send_friend_request(p_target uuid) returns text language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); f public.friendships;
begin
  if p_target=me then raise exception 'SELF'; end if;
  if not exists(select 1 from public.profiles where id=p_target and not banned) then raise exception 'NO_PLAYER'; end if;
  if public.is_blocked(me,p_target) then raise exception 'BLOCKED'; end if;
  select * into f from public.friendships where a=least(me,p_target) and b=greatest(me,p_target);
  if found then
    if f.status='accepted' then raise exception 'ALREADY_FRIENDS'; end if;
    if f.requested_by=me then raise exception 'ALREADY_REQUESTED'; end if;
    update public.friendships set status='accepted' where a=f.a and b=f.b; return 'accepted';
  end if;
  if (select count(*) from public.friendships where requested_by=me and status='pending')>=30 then raise exception 'TOO_MANY_REQUESTS'; end if;
  insert into public.friendships(a,b,status,requested_by) values(least(me,p_target),greatest(me,p_target),'pending',me); return 'pending';
end $$;
create or replace function public.respond_friend(p_target uuid,p_accept boolean) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); n int;
begin
  if p_accept then update public.friendships set status='accepted' where a=least(me,p_target) and b=greatest(me,p_target) and status='pending' and requested_by=p_target;
  else delete from public.friendships where a=least(me,p_target) and b=greatest(me,p_target) and status='pending' and requested_by=p_target; end if;
  get diagnostics n=row_count; if n=0 then raise exception 'NO_REQUEST'; end if;
end $$;
create or replace function public.cancel_friend_request(p_target uuid) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin delete from public.friendships where a=least(me,p_target) and b=greatest(me,p_target) and status='pending' and requested_by=me; end $$;
create or replace function public.remove_friend(p_target uuid) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin delete from public.friendships where a=least(me,p_target) and b=greatest(me,p_target) and status='accepted'; end $$;
create or replace function public.list_friends(p_server uuid) returns table(id uuid,name text,avatar text,public_id text,rel text,online boolean,last_seen timestamptz,country_id text)
language plpgsql stable security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin
  return query select p.id,p.display_name,p.avatar,p.public_id,
    case when f.status='accepted' then 'friend' when f.requested_by=me then 'outgoing' else 'incoming' end,
    coalesce(p.show_last_seen and p.last_seen>now()-interval '90 seconds',false),
    case when p.show_last_seen then p.last_seen else null end,
    (select sp.country_id from public.server_players sp where sp.user_id=p.id and sp.server_id=p_server)
   from public.friendships f join public.profiles p on p.id=case when f.a=me then f.b else f.a end where f.a=me or f.b=me order by p.display_name;
end $$;
create or replace function public.block_user(p_target uuid) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin if p_target=me then raise exception 'SELF'; end if;
  insert into public.blocks(blocker,blocked) values(me,p_target) on conflict do nothing;
  delete from public.friendships where a=least(me,p_target) and b=greatest(me,p_target);
  update public.offers set status='cancelled',resolved_at=now() where status='pending' and ((from_user=me and to_user=p_target) or (from_user=p_target and to_user=me)) and escrow='{}'::jsonb; end $$;
create or replace function public.unblock_user(p_target uuid) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); begin delete from public.blocks where blocker=me and blocked=p_target; end $$;
create or replace function public.list_blocks() returns table(id uuid,name text) language sql stable security definer set search_path=public as $$
  select p.id,p.display_name from public.blocks b join public.profiles p on p.id=b.blocked where b.blocker=auth.uid() $$;

-- ---------- groups
create or replace function public.create_group(p_name text,p_members uuid[]) returns uuid language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); g uuid; m uuid;
begin
  if (select count(*) from public.chat_groups where owner=me)>=10 then raise exception 'TOO_MANY_GROUPS'; end if;
  if array_length(p_members,1)>19 then raise exception 'GROUP_FULL'; end if;
  insert into public.chat_groups(name,owner) values(btrim(p_name),me) returning id into g;
  insert into public.chat_group_members(group_id,user_id) values(g,me);
  foreach m in array coalesce(p_members,'{}') loop
    if m<>me and exists(select 1 from public.friendships where a=least(me,m) and b=greatest(me,m) and status='accepted') and not public.is_blocked(me,m) then insert into public.chat_group_members(group_id,user_id) values(g,m) on conflict do nothing; end if;
  end loop; return g;
end $$;
create or replace function public.add_to_group(p_group uuid,p_user uuid) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin
  if not exists(select 1 from public.chat_group_members where group_id=p_group and user_id=me) then raise exception 'NO_ACCESS'; end if;
  if not exists(select 1 from public.friendships where a=least(me,p_user) and b=greatest(me,p_user) and status='accepted') then raise exception 'NOT_FRIEND'; end if;
  if (select count(*) from public.chat_group_members where group_id=p_group)>=20 then raise exception 'GROUP_FULL'; end if;
  insert into public.chat_group_members(group_id,user_id) values(p_group,p_user) on conflict do nothing; end $$;
create or replace function public.leave_group(p_group uuid) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); begin delete from public.chat_group_members where group_id=p_group and user_id=me; end $$;

-- ---------- alliances
create or replace function public.create_alliance(p_server uuid,p_name text) returns uuid language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); a uuid;
begin
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=me) then raise exception 'NOT_JOINED'; end if;
  if exists(select 1 from public.alliance_members where server_id=p_server and user_id=me) then raise exception 'ALREADY_IN_ALLIANCE'; end if;
  begin insert into public.alliances(server_id,name,owner) values(p_server,btrim(p_name),me) returning id into a; exception when unique_violation then raise exception 'NAME_TAKEN'; end;
  insert into public.alliance_members(alliance_id,server_id,user_id,role) values(a,p_server,me,'owner'); return a;
end $$;
create or replace function public.leave_alliance(p_server uuid) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); m public.alliance_members; nx uuid;
begin select * into m from public.alliance_members where server_id=p_server and user_id=me; if not found then return; end if;
  delete from public.alliance_members where alliance_id=m.alliance_id and user_id=me;
  select user_id into nx from public.alliance_members where alliance_id=m.alliance_id order by joined_at limit 1;
  if nx is null then delete from public.alliances where id=m.alliance_id; elsif m.role='owner' then update public.alliances set owner=nx where id=m.alliance_id; update public.alliance_members set role='owner' where alliance_id=m.alliance_id and user_id=nx; end if; end $$;
create or replace function public.alliance_info(p_server uuid) returns jsonb language plpgsql stable security definer set search_path=public as $$
declare me uuid:=public.need_auth(); m public.alliance_members;
begin select * into m from public.alliance_members where server_id=p_server and user_id=me; if not found then return null; end if;
  return jsonb_build_object('id',m.alliance_id,'name',(select name from public.alliances where id=m.alliance_id),'role',m.role,
   'members',(select coalesce(jsonb_agg(jsonb_build_object('id',x.user_id,'name',p.display_name,'role',x.role)),'[]'::jsonb) from public.alliance_members x join public.profiles p on p.id=x.user_id where x.alliance_id=m.alliance_id)); end $$;
create or replace function public.kick_member(p_server uuid,p_target uuid) returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); a uuid;
begin select alliance_id into a from public.alliance_members where server_id=p_server and user_id=me and role='owner'; if a is null then raise exception 'NOT_OWNER'; end if;
  if p_target=me then raise exception 'SELF'; end if; delete from public.alliance_members where alliance_id=a and user_id=p_target; end $$;

-- ---------- offers
create or replace function public.sres(u uuid,srv uuid,k text) returns numeric language sql stable security definer set search_path=public as $$
  select coalesce((state->'res'->>k)::numeric,0) from public.server_players where user_id=u and server_id=srv $$;
create or replace function public.push_delivery(u uuid,srv uuid,o uuid,d jsonb,g jsonb,why text,delay interval default '0') returns void language sql security definer set search_path=public as $$
  insert into public.deliveries(user_id,server_id,offer_id,delta,grant_,reason,available_at) values(u,srv,o,d,g,why,now()+delay) $$;
create or replace function public.offer_msg(o public.offers,txt text,k text default 'offer') returns void language plpgsql security definer set search_path=public as $$
declare p public.profiles; sp public.server_players;
begin select * into p from public.profiles where id=o.from_user; select * into sp from public.server_players where server_id=o.server_id and user_id=o.from_user;
  insert into public.messages(channel,server_id,sender,sname,cc,lvl,body,kind,offer_id,client_id) values(public.dm_channel(o.from_user,o.to_user),o.server_id,o.from_user,p.display_name,sp.country_id,public.state_level(sp.state),txt,k,o.id,'offer-'||o.id||'-'||k||'-'||extract(epoch from clock_timestamp())); end $$;
create or replace function public.refund_escrow(o public.offers) returns void language plpgsql security definer set search_path=public as $$
declare k text; v numeric;
begin if o.escrow<>'{}'::jsonb then
  perform public.push_delivery(o.from_user,o.server_id,o.id,(select jsonb_object_agg(key,value::numeric) from jsonb_each_text(o.escrow)),'{}','refund');
end if; end $$;
create or replace function public.expire_offers() returns void language plpgsql security definer set search_path=public as $$
declare o public.offers;
begin for o in select * from public.offers where status='pending' and expires_at<now() for update loop
  update public.offers set status='expired',resolved_at=now() where id=o.id; perform public.refund_escrow(o); end loop; end $$;

create or replace function public._offer_new(me uuid,p_to uuid,p_server uuid,p_kind text,p_payload jsonb,p_parent uuid) returns uuid language plpgsql security definer set search_path=public as $$
declare esc jsonb:='{}'; o public.offers; v_id uuid; res text; amt numeric; pend numeric; ress text[]:=array['food','wood','stone','iron','gold']; sh numeric; cap numeric:=coalesce(public.setting('gift_cap_each'),3000); txt text; minh numeric:=coalesce(public.setting('gift_min_age_hours'),24); t text;
begin
  if p_to=me then raise exception 'SELF'; end if;
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=me) or (p_kind<>'server_invite' and not exists(select 1 from public.server_players where server_id=p_server and user_id=p_to)) then raise exception 'NOT_SAME_SERVER'; end if;
  if public.is_blocked(me,p_to) then raise exception 'BLOCKED'; end if;
  if exists(select 1 from public.chat_sanctions where user_id=me and until>now()) then raise exception 'CHAT_MUTED'; end if;
  if (select count(*) from public.offers where from_user=me and status='pending')>=10 then raise exception 'TOO_MANY_OFFERS'; end if;
  if p_kind not in('trade','alliance','peace','res_sale','invest','aid','joint','gift','server_invite') then raise exception 'BAD_KIND'; end if;
  if p_kind in('gift','aid') then
    if (select count(*) from public.profiles where id in(me,p_to) and created_at<now()-(minh||' hours')::interval)<2 then raise exception 'ACCOUNT_TOO_NEW'; end if;
  end if;
  if p_kind='res_sale' then
    res:=p_payload#>>'{give,res}'; amt:=(p_payload#>>'{give,amt}')::numeric;
    if res is null or not (res=any(ress)) or amt is null or amt<1 or amt>20000 then raise exception 'BAD_PAYLOAD'; end if;
    if not ((p_payload#>>'{want,res}')=any(ress)) or (p_payload#>>'{want,res}')=res or (p_payload#>>'{want,amt}')::numeric not between 1 and 20000 then raise exception 'BAD_PAYLOAD'; end if;
    esc:=jsonb_build_object(res,amt); txt:='📦 عرض: أبيع '||amt||' '||res||' مقابل '||(p_payload#>>'{want,amt}')||' '||(p_payload#>>'{want,res}');
  elsif p_kind='invest' then
    amt:=(p_payload->>'amt')::numeric; if amt is null or amt<500 or amt>20000 then raise exception 'BAD_PAYLOAD'; end if;
    esc:=jsonb_build_object('gold',amt); txt:='📈 عرض استثمار: '||amt||' ذهب بعائد 8% خلال 3 أيام';
  elsif p_kind='gift' then
    res:=p_payload->>'res'; amt:=(p_payload->>'amt')::numeric; if res is null or not (res=any(ress)) or amt is null or amt<1 or amt>cap then raise exception 'BAD_PAYLOAD'; end if;
    esc:=jsonb_build_object(res,amt); txt:='🎁 هدية: '||amt||' '||res;
  elsif p_kind='aid' then
    amt:=(p_payload->>'amt')::numeric; if amt is null or amt<100 or amt>10000 then raise exception 'BAD_PAYLOAD'; end if; txt:='🆘 طلب مساعدة اقتصادية: '||amt||' ذهب';
  elsif p_kind='trade' then txt:='🤝 اقتراح اتفاقية تجارية (إعفاءات جمركية متبادلة)';
  elsif p_kind='peace' then txt:='🕊️ اقتراح اتفاقية سلام';
  elsif p_kind='alliance' then
    if not exists(select 1 from public.alliance_members where server_id=p_server and user_id=me) then raise exception 'NO_ALLIANCE'; end if;
    txt:='⚔️ دعوة للانضمام إلى تحالف '||(select a.name from public.alliance_members m join public.alliances a on a.id=m.alliance_id where m.user_id=me and m.server_id=p_server);
  elsif p_kind='joint' then
    t:=p_payload->>'type'; sh:=(p_payload->>'share')::numeric;
    if t is null or not (t=any(array['jr_rail','jr_bridge','jr_pow','jr_wat','jr_gas','jr_oil','jr_zone'])) or sh is null or sh<40 or sh>70 then raise exception 'BAD_PAYLOAD'; end if;
    txt:='🏗️ دعوة لمشروع مشترك ('||t||') بحصتي '||sh||'%';
  elsif p_kind='server_invite' then txt:='🌍 دعوة للانضمام إلى السيرفر'; end if;
  if esc<>'{}'::jsonb then
    select coalesce(sum((value)::numeric),0) into pend from public.offers x, jsonb_each_text(x.escrow) where x.from_user=me and x.status='pending' and x.server_id=p_server and key=(select key from jsonb_each_text(esc) limit 1);
    if public.sres(me,p_server,(select key from jsonb_each_text(esc) limit 1))<pend+amt then raise exception 'INSUFFICIENT'; end if;
  end if;
  insert into public.offers(server_id,from_user,to_user,kind,payload,escrow,parent,expires_at) values(p_server,me,p_to,p_kind,p_payload,esc,p_parent,now()+(coalesce(public.setting('offer_hours'),48)||' hours')::interval) returning * into o;
  if esc<>'{}'::jsonb then perform public.push_delivery(me,p_server,o.id,(select jsonb_object_agg(key,-value::numeric) from jsonb_each_text(esc)),'{}','escrow'); end if;
  perform public.offer_msg(o,txt);
  return o.id;
end $$;
create or replace function public.send_offer(p_to uuid,p_server uuid,p_kind text,p_payload jsonb default '{}') returns uuid language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin perform public.expire_offers(); return public._offer_new(me,p_to,p_server,p_kind,coalesce(p_payload,'{}'),null); end $$;

create or replace function public.respond_offer(p_offer uuid,p_action text,p_counter jsonb default null) returns jsonb language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); o public.offers; amt numeric; res text; wres text; wamt numeric; per numeric; cost numeric; sh numeric; t text; al uuid; used numeric; cap_d numeric:=coalesce(public.setting('gift_cap_daily'),6000); other uuid; costs jsonb:='{"jr_rail":5200,"jr_bridge":4200,"jr_pow":4800,"jr_wat":4200,"jr_gas":5600,"jr_oil":6200,"jr_zone":5800}'; nid uuid; i int;
begin
  perform public.expire_offers();
  select * into o from public.offers where id=p_offer for update; if not found then raise exception 'NO_OFFER'; end if;
  if o.status='expired' then return jsonb_build_object('status','expired'); end if;
  if o.status<>'pending' then raise exception 'OFFER_CLOSED:%',o.status; end if;
  if p_action='cancel' then
    if o.from_user<>me then raise exception 'NOT_ALLOWED'; end if;
    update public.offers set status='cancelled',resolved_at=now() where id=o.id; perform public.refund_escrow(o); perform public.offer_msg(o,'🚫 ألغى المرسل العرض','system'); return jsonb_build_object('status','cancelled');
  end if;
  if o.to_user<>me then raise exception 'NOT_ALLOWED'; end if;
  if public.is_blocked(me,o.from_user) then raise exception 'BLOCKED'; end if;
  if p_action='reject' then
    update public.offers set status='rejected',resolved_at=now() where id=o.id; perform public.refund_escrow(o); perform public.offer_msg(o,'❌ رُفض العرض','system'); return jsonb_build_object('status','rejected');
  end if;
  if p_action='counter' then
    if o.kind not in('res_sale','invest','aid','gift') then raise exception 'NO_COUNTER'; end if;
    update public.offers set status='countered',resolved_at=now() where id=o.id; perform public.refund_escrow(o);
    nid:=public._offer_new(me,o.from_user,o.server_id,o.kind,coalesce(p_counter,o.payload),o.id);
    return jsonb_build_object('status','countered','new_offer',nid);
  end if;
  if p_action<>'accept' then raise exception 'BAD_ACTION'; end if;
  if o.kind in('gift','aid') then
    amt:=coalesce((o.payload->>'amt')::numeric,0);
    select coalesce(sum(coalesce((x.payload->>'amt')::numeric,0)),0) into used from public.offers x where x.status='accepted' and x.kind in('gift','aid') and x.resolved_at>now()-interval '24 hours' and (x.from_user=o.from_user or x.to_user=o.to_user);
    if used+amt>cap_d then raise exception 'DAILY_LIMIT'; end if;
  end if;
  if o.kind='res_sale' then
    res:=o.payload#>>'{give,res}'; amt:=(o.payload#>>'{give,amt}')::numeric; wres:=o.payload#>>'{want,res}'; wamt:=(o.payload#>>'{want,amt}')::numeric;
    if public.sres(me,o.server_id,wres)<wamt then raise exception 'INSUFFICIENT'; end if;
    perform public.push_delivery(me,o.server_id,o.id,jsonb_build_object(wres,-wamt,res,amt),'{}','res_sale');
    perform public.push_delivery(o.from_user,o.server_id,o.id,jsonb_build_object(wres,wamt),'{}','res_sale');
  elsif o.kind='invest' then
    amt:=(o.payload->>'amt')::numeric; per:=round(amt*1.08/3);
    perform public.push_delivery(me,o.server_id,o.id,jsonb_build_object('gold',amt),'{}','invest');
    for i in 1..3 loop
      perform public.push_delivery(me,o.server_id,o.id,jsonb_build_object('gold',-per),'{}','invest_repay',(i||' days')::interval);
      perform public.push_delivery(o.from_user,o.server_id,o.id,jsonb_build_object('gold',per),'{}','invest_return',(i||' days')::interval);
    end loop;
  elsif o.kind='gift' then
    perform public.push_delivery(me,o.server_id,o.id,jsonb_build_object(o.payload->>'res',(o.payload->>'amt')::numeric),'{}','gift');
  elsif o.kind='aid' then
    amt:=(o.payload->>'amt')::numeric; if public.sres(me,o.server_id,'gold')<amt then raise exception 'INSUFFICIENT'; end if;
    perform public.push_delivery(me,o.server_id,o.id,jsonb_build_object('gold',-amt),'{}','aid_given'); perform public.push_delivery(o.from_user,o.server_id,o.id,jsonb_build_object('gold',amt),'{}','aid_received');
  elsif o.kind in('trade','peace') then
    insert into public.treaties(server_id,a,b,kind) values(o.server_id,least(me,o.from_user),greatest(me,o.from_user),o.kind) on conflict do nothing;
    perform public.push_delivery(me,o.server_id,o.id,'{}',jsonb_build_object('treaty',jsonb_build_object('kind',o.kind,'with',o.from_user,'wname',(select display_name from public.profiles where id=o.from_user))),o.kind);
    perform public.push_delivery(o.from_user,o.server_id,o.id,'{}',jsonb_build_object('treaty',jsonb_build_object('kind',o.kind,'with',me,'wname',(select display_name from public.profiles where id=me))),o.kind);
  elsif o.kind='alliance' then
    select alliance_id into al from public.alliance_members where server_id=o.server_id and user_id=o.from_user; if al is null then raise exception 'NO_ALLIANCE'; end if;
    if exists(select 1 from public.alliance_members where server_id=o.server_id and user_id=me) then raise exception 'ALREADY_IN_ALLIANCE'; end if;
    insert into public.alliance_members(alliance_id,server_id,user_id) values(al,o.server_id,me);
    insert into public.messages(channel,server_id,sender,sname,body,kind,client_id) values('all:'||al,o.server_id,me,(select display_name from public.profiles where id=me),'🎖️ انضم إلى التحالف','system','join-'||o.id);
  elsif o.kind='joint' then
    t:=o.payload->>'type'; sh:=(o.payload->>'share')::numeric; cost:=(costs->>t)::numeric;
    if public.sres(o.from_user,o.server_id,'gold')<cost*sh/100 or public.sres(me,o.server_id,'gold')<cost*(100-sh)/100 then raise exception 'INSUFFICIENT'; end if;
    perform public.push_delivery(o.from_user,o.server_id,o.id,jsonb_build_object('gold',-round(cost*sh/100)),jsonb_build_object('joint',jsonb_build_object('t',t,'sh',sh,'partner',(select display_name from public.profiles where id=me))),'joint');
    perform public.push_delivery(me,o.server_id,o.id,jsonb_build_object('gold',-round(cost*(100-sh)/100)),jsonb_build_object('joint',jsonb_build_object('t',t,'sh',100-sh,'partner',(select display_name from public.profiles where id=o.from_user))),'joint');
  elsif o.kind='server_invite' then
    perform public.push_delivery(me,null,o.id,'{}',jsonb_build_object('invite',jsonb_build_object('server',o.server_id,'name',(select name from public.servers where id=o.server_id))),'invite');
  end if;
  update public.offers set status='accepted',resolved_at=now() where id=o.id;
  perform public.offer_msg(o,'✅ قُبل العرض','system');
  return jsonb_build_object('status','accepted');
end $$;
create or replace function public.my_offers(p_server uuid) returns setof public.offers language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth();
begin perform public.expire_offers(); return query select * from public.offers where server_id=p_server and (from_user=me or to_user=me) order by created_at desc limit 60; end $$;
create or replace function public.get_offers(p_ids uuid[]) returns table(id uuid,from_user uuid,to_user uuid,kind text,payload jsonb,status text,created_at timestamptz,expires_at timestamptz)
language sql stable security definer set search_path=public as $$ select id,from_user,to_user,kind,payload,status,created_at,expires_at from public.offers where id=any(p_ids) and (from_user=auth.uid() or to_user=auth.uid()) $$;
create or replace function public.my_deliveries(p_server uuid) returns setof public.deliveries language sql stable security definer set search_path=public as $$
  select * from public.deliveries where user_id=auth.uid() and claimed_at is null and available_at<=now() and (server_id is null or server_id=p_server) order by created_at $$;
create or replace function public.claim_delivery(p_id uuid) returns jsonb language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); d public.deliveries;
begin update public.deliveries set claimed_at=now() where id=p_id and user_id=me and claimed_at is null and available_at<=now() returning * into d;
  if not found then raise exception 'ALREADY_CLAIMED'; end if;
  return jsonb_build_object('delta',d.delta,'grant',d.grant_,'reason',d.reason,'server',d.server_id); end $$;

-- ---------- reports & moderation
create or replace function public.report_message(p_msg bigint,p_reason text,p_detail text default null) returns bigint language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); m public.messages; v_id bigint;
begin select * into m from public.messages where id=p_msg; if not found or not public.chan_ok(me,m.channel) then raise exception 'NO_ACCESS'; end if;
  if m.sender=me then raise exception 'SELF'; end if;
  if (select count(*) from public.reports where reporter=me and created_at>now()-interval '24 hours')>=20 then raise exception 'TOO_MANY_REPORTS'; end if;
  insert into public.reports(reporter,target,message_id,channel,reason,detail,snapshot) values(me,m.sender,p_msg,m.channel,left(coalesce(p_reason,'أخرى'),40),left(p_detail,500),left(m.body,1000)) returning id into v_id; return v_id; end $$;
create or replace function public.report_user(p_target uuid,p_reason text,p_detail text default null) returns bigint language plpgsql security definer set search_path=public as $$
declare me uuid:=public.need_auth(); v_id bigint;
begin if p_target=me then raise exception 'SELF'; end if;
  if (select count(*) from public.reports where reporter=me and created_at>now()-interval '24 hours')>=20 then raise exception 'TOO_MANY_REPORTS'; end if;
  insert into public.reports(reporter,target,reason,detail) values(me,p_target,left(coalesce(p_reason,'أخرى'),40),left(p_detail,500)) returning id into v_id; return v_id; end $$;

create or replace function public.admin_reports(p_status text default 'open') returns table(id bigint,created_at timestamptz,reporter text,target_id uuid,target text,reason text,detail text,snapshot text,channel text,status text,action text)
language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard();
  return query select r.id,r.created_at,(select pr.display_name from public.profiles pr where pr.id=r.reporter),r.target,(select pr.display_name from public.profiles pr where pr.id=r.target),r.reason,r.detail,r.snapshot,r.channel,r.status,r.action from public.reports r where p_status is null or r.status=p_status order by r.id desc limit 200; end $$;
create or replace function public.admin_report_context(p_report bigint) returns table(id bigint,sname text,body text,created_at timestamptz)
language plpgsql security definer set search_path=public as $$
declare r public.reports;
begin perform public.admin_guard(); select * into r from public.reports where public.reports.id=p_report; if not found or r.message_id is null then return; end if;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'report_context',jsonb_build_object('report',p_report,'channel',r.channel));
  return query select m.id,m.sname,case when m.deleted then '' else m.body end,m.created_at from public.messages m where m.channel=r.channel and m.id between r.message_id-5 and r.message_id+5 order by m.id; end $$;
create or replace function public.admin_chat_sanction(p_user uuid,p_kind text,p_hours int,p_reason text default null) returns void language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard(); if p_kind not in('mute','chat_ban') then raise exception 'BAD_KIND'; end if;
  insert into public.chat_sanctions(user_id,kind,until,reason,by) values(p_user,p_kind,now()+(greatest(p_hours,1)||' hours')::interval,p_reason,auth.uid());
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'chat_sanction',jsonb_build_object('user',p_user,'kind',p_kind,'hours',p_hours)); end $$;
create or replace function public.admin_lift_sanction(p_user uuid) returns void language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard(); update public.chat_sanctions set until=now() where user_id=p_user and until>now(); end $$;
create or replace function public.admin_delete_message(p_msg bigint) returns void language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard(); update public.messages set deleted=true where id=p_msg; insert into public.audit_log(actor,action,detail) values(auth.uid(),'delete_message',jsonb_build_object('msg',p_msg)); end $$;
create or replace function public.admin_handle_report(p_report bigint,p_action text,p_hours int default 24,p_note text default null) returns void language plpgsql security definer set search_path=public as $$
declare r public.reports;
begin perform public.admin_guard(); select * into r from public.reports where id=p_report for update; if not found then raise exception 'NO_REPORT'; end if;
  if p_action='dismiss' then update public.reports set status='dismissed',action='dismiss',handled_by=auth.uid(),handled_at=now() where id=p_report;
  elsif p_action='delete_message' then if r.message_id is not null then update public.messages set deleted=true where id=r.message_id; end if; update public.reports set status='actioned',action=p_action,handled_by=auth.uid(),handled_at=now() where id=p_report;
  elsif p_action in('mute','chat_ban') then perform public.admin_chat_sanction(r.target,p_action,p_hours,coalesce(p_note,r.reason)); update public.reports set status='actioned',action=p_action,handled_by=auth.uid(),handled_at=now() where id=p_report;
  elsif p_action='ban_account' then update public.profiles set banned=true,ban_reason=coalesce(p_note,r.reason) where id=r.target; update public.reports set status='actioned',action=p_action,handled_by=auth.uid(),handled_at=now() where id=p_report;
  else raise exception 'BAD_ACTION'; end if;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'report_'||p_action,jsonb_build_object('report',p_report,'target',r.target)); end $$;
create or replace function public.admin_post_official(p_server uuid,p_body text) returns void language plpgsql security definer set search_path=public as $$
declare s uuid; me public.profiles;
begin perform public.admin_guard(); select * into me from public.profiles where id=auth.uid();
  for s in select id from public.servers where p_server is null or id=p_server loop
    insert into public.messages(channel,server_id,sender,sname,body,kind,client_id) values('off:'||s,s,auth.uid(),'📢 إدارة '||'EMPIRE X',left(p_body,1000),'system','off-'||clock_timestamp()||'-'||s);
  end loop; insert into public.audit_log(actor,action,detail) values(auth.uid(),'official_post',jsonb_build_object('server',p_server)); end $$;
create or replace function public.admin_words() returns setof text language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard(); return query select word from public.chat_words order by 1; end $$;
create or replace function public.admin_set_words(p_words text[]) returns void language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard(); delete from public.chat_words; insert into public.chat_words(word) select distinct lower(btrim(x)) from unnest(p_words) x where btrim(x)<>''; end $$;
create or replace function public.admin_sanctions() returns table(id bigint,user_id uuid,name text,kind text,until timestamptz,reason text)
language plpgsql security definer set search_path=public as $$
begin perform public.admin_guard(); return query select s.id,s.user_id,(select pr.display_name from public.profiles pr where pr.id=s.user_id),s.kind,s.until,s.reason from public.chat_sanctions s where s.until>now() order by s.until desc; end $$;


-- ============================================================================
-- تقييد الصلاحيات (يجب أن يبقى في آخر الملف دائمًا)
-- كل دوال public مغلقة افتراضيًا؛ يُفتح فقط ما يستدعيه العميل أو سياسات RLS.
-- الدوال الداخلية (push_delivery, refund_escrow, _offer_new, sres, ...) لا تُستدعى إلا من داخل الدوال المؤمَّنة.
-- ============================================================================
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.add_to_group(uuid,uuid),
  public.admin_ban(uuid,boolean,text),
  public.admin_chat_sanction(uuid,text,integer,text),
  public.admin_create_event(uuid,text,jsonb,integer),
  public.admin_create_server(text,integer,boolean,text),
  public.admin_delete_message(bigint),
  public.admin_handle_report(bigint,text,integer,text),
  public.admin_lift_sanction(uuid),
  public.admin_logs(text),
  public.admin_players(text),
  public.admin_post_feed(uuid,text),
  public.admin_post_official(uuid,text),
  public.admin_purchases(),
  public.admin_report_context(bigint),
  public.admin_reports(text),
  public.admin_sanctions(),
  public.admin_send_gift(uuid,uuid,text,jsonb),
  public.admin_server_countries(uuid),
  public.admin_set_server(uuid,text,integer),
  public.admin_set_setting(text,jsonb),
  public.admin_set_words(text[]),
  public.admin_settings(),
  public.admin_stats(),
  public.admin_words(),
  public.alliance_info(uuid),
  public.block_user(uuid),
  public.cancel_friend_request(uuid),
  public.chan_ok(uuid,text,boolean),
  public.claim_delivery(uuid),
  public.claim_gift(uuid),
  public.create_alliance(uuid,text),
  public.create_group(text,uuid[]),
  public.fetch_messages(text,bigint,integer),
  public.get_offers(uuid[]),
  public.get_profile(uuid,uuid),
  public.get_roster(uuid),
  public.heartbeat(),
  public.is_admin(),
  public.join_server(uuid,text,text),
  public.kick_member(uuid,uuid),
  public.leave_alliance(uuid),
  public.leave_group(uuid),
  public.list_blocks(),
  public.list_friends(uuid),
  public.list_servers(),
  public.load_state(uuid),
  public.log_error(text,jsonb),
  public.mark_read(text),
  public.my_channels(uuid),
  public.my_deliveries(uuid),
  public.my_offers(uuid),
  public.my_profile(),
  public.my_social(),
  public.pending_gifts(uuid),
  public.remove_friend(uuid),
  public.report_message(bigint,text,text),
  public.report_user(uuid,text,text),
  public.respond_friend(uuid,boolean),
  public.respond_offer(uuid,text,jsonb),
  public.save_state(uuid,jsonb,integer,numeric),
  public.search_players(text,uuid),
  public.send_friend_request(uuid),
  public.send_message(text,text,text,bigint,uuid),
  public.send_offer(uuid,uuid,text,jsonb),
  public.server_now(),
  public.set_display_name(text),
  public.set_mute(text,boolean),
  public.set_social_prefs(text,boolean),
  public.setting(text),
  public.taken_countries(uuid),
  public.unblock_user(uuid)
to authenticated;
grant execute on all functions in schema public to service_role;
do $$ begin
  begin alter default privileges in schema public revoke execute on functions from public, anon, authenticated; exception when others then null; end;
end $$;


-- ===== 0004_hardening =====
-- EMPIRE X — 0004: تحصين (تحديث تدريجي آمن؛ لا يحذف ولا يعيد إنشاء أي جدول)
-- 1) رفض الحفظ المشبوه يُسجَّل فعلًا (العدّاد + audit_log) ويُرجع {rejected:true} بدل استثناء يُلغي التسجيل.
-- 2) سقف لاعبي السيرفرات = عدد الدول (174) لأن كل دولة تُحجز للاعب واحد.
-- 3) النقاط تُقيَّد بين 0 و1e9.

create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  if p_state is null or jsonb_typeof(p_state)<>'object' then raise exception 'BAD_STATE'; end if;
  if pg_column_size(p_state)>setting('max_state_bytes') then raise exception 'STATE_TOO_LARGE'; end if;
  el:=greatest(0,extract(epoch from (now()-r.last_saved))/3600.0);
  if r.state is not null and jsonb_typeof(p_state->'res')='object' then
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      lim:=ov+setting('res_burst')+el*setting('res_max_hourly');
      if nv>lim then viol:=viol||('res_'||k); end if;
    end loop;
  end if;
  -- فحص بيانات البنية التحتية الوطنية (الخادم لا يقبل مستويات أو كفاءات أو استثمارات غير منطقية)
  viol:=viol||public.infra_violations(r.state->'inf',p_state->'inf',el,coalesce((r.state->'res'->>'gold')::numeric,0)+setting('res_burst')+el*setting('res_max_hourly'));
  -- منع إرجاع الزمن أو تقديمه
  begin last_ms:=(p_state->>'last')::numeric; exception when others then last_ms:=null; end;
  if last_ms is not null then
    skew:=abs(last_ms/1000.0-extract(epoch from now()));
    if skew>setting('max_clock_skew_sec') then viol:=array_append(viol,'clock_skew'); end if;
  end if;
  if r.state is not null and (r.state->>'start') is not null and (p_state->>'start') is distinct from (r.state->>'start') then viol:=array_append(viol,'start_changed'); end if;
  if array_length(viol,1)>0 then
    update public.server_players set violations=violations+1,flagged=(violations+1>=5) where id=r.id;
    insert into public.audit_log(actor,action,detail) values(auth.uid(),'save_rejected',jsonb_build_object('server',p_server,'violations',viol));
    -- لا نرمي استثناءً هنا: الاستثناء يُلغي المعاملة فيضيع عدّاد المخالفات وسجل التدقيق. نُرجع الرفض كنتيجة عادية.
    return jsonb_build_object('rejected',true,'violations',to_jsonb(viol),'flagged',(r.violations+1>=5),'version',r.state_version,'now',now());
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=least(greatest(coalesce(p_score,0),0),1e9),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;

update public.servers set max_players=least(max_players,174) where max_players>174;

-- الصلاحيات: save_state كانت ممنوحة لـ authenticated؛ إعادة تعريف الدالة تحافظ عليها، ونؤكدها صراحةً:
revoke execute on function public.save_state(uuid,jsonb,int,numeric) from public, anon;
grant execute on function public.save_state(uuid,jsonb,int,numeric) to authenticated, service_role;


-- ===== 0005_server_capacity =====
-- EMPIRE X — 0005: سعة السيرفرات = عدد الدول (174، لاعب واحد لكل دولة) + تحقق مدخلات الإدارة
-- تحديث تدريجي آمن: لا يحذف جداول ولا بيانات لاعبين. يمكن تشغيله أكثر من مرة.

update public.servers set max_players=174 where max_players>174;
alter table public.servers alter column max_players set default 174;
alter table public.servers drop constraint if exists servers_max_players_check;
alter table public.servers add constraint servers_max_players_check check (max_players between 1 and 174);

create or replace function public.admin_create_server(p_name text,p_max int,p_private boolean,p_code text default null) returns uuid language plpgsql security definer set search_path=public as $$
declare i uuid; nm text:=btrim(coalesce(p_name,''));
begin perform public.admin_guard();
  if char_length(nm) not between 2 and 60 then raise exception 'BAD_NAME'; end if;
  if p_max is null or p_max<1 or p_max>174 then raise exception 'BAD_CAPACITY'; end if;
  if p_private and char_length(coalesce(p_code,''))<4 then raise exception 'BAD_CODE'; end if;
  insert into public.servers(name,max_players,is_private,join_code) values(nm,p_max,p_private,case when p_private then p_code end) returning id into i;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'create_server',jsonb_build_object('id',i,'name',nm,'max',p_max,'private',p_private));
  return i;
end $$;

create or replace function public.admin_set_server(p_server uuid,p_status text,p_max int) returns void language plpgsql security definer set search_path=public as $$
declare n int;
begin perform public.admin_guard();
  if p_max is null or p_max<1 or p_max>174 then raise exception 'BAD_CAPACITY'; end if;
  select count(*) into n from public.server_players where server_id=p_server;
  if p_max<n then raise exception 'CAPACITY_BELOW_PLAYERS'; end if;
  update public.servers set status=p_status,max_players=p_max where id=p_server;
  if not found then raise exception 'NO_SERVER'; end if;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_server',jsonb_build_object('id',p_server,'status',p_status,'max',p_max));
end $$;

revoke execute on function public.admin_create_server(text,int,boolean,text), public.admin_set_server(uuid,text,int) from public, anon;
grant execute on function public.admin_create_server(text,int,boolean,text), public.admin_set_server(uuid,text,int) to authenticated, service_role;


-- ===== بيانات أولية: السيرفرات =====
insert into public.servers(name,max_players) select 'السيرفر الأول — الشرق الأوسط',174 where not exists(select 1 from public.servers);
insert into public.servers(name,max_players) select 'السيرفر الثاني — العالم',174 where (select count(*) from public.servers)=1;
-- لتعيين أول مدير بعد تسجيل حسابك: 
-- update public.profiles set is_admin=true where id=(select id from auth.users where email='you@example.com');


-- ===== للتحقق بعد التشغيل (اختياري، شغّلها كل واحدة على حدة) =====
-- 1) جداول Realtime (يجب أن تظهر: deliveries, friendships, messages, offers, server_feed):
-- select tablename from pg_publication_tables where pubname='supabase_realtime' order by 1;
-- 2) جداول بلا RLS (يجب أن تكون النتيجة فارغة):
-- select tablename from pg_tables where schemaname='public' and not rowsecurity;
-- 3) لتعيين المدير بعد تسجيل حسابك في اللعبة:
-- update public.profiles set is_admin=true where id=(select id from auth.users where email='you@example.com');


-- EMPIRE X | امباير اكس — 0006: حماية الاقتصاد (الخادم هو المرجع)
-- لا يُشغَّل على القاعدة الحقيقية قبل موافقة المالك. إضافي فقط: لا حذف ولا تعديل لبيانات اللاعبين.
alter table public.server_players add column if not exists burst jsonb not null default '{}'::jsonb;
alter table public.server_players add column if not exists burst_at timestamptz;
insert into public.game_settings(key,value) values ('econ_enforce_shares','0'),('stock_max_qty','1000'),('stock_min_hold_sec','60'),('stock_depth','100000') on conflict do nothing;

-- دفتر الاقتصاد: سجل لا يُعدَّل للعمليات الحساسة، مع مفتاح عملية فريد لكل لاعب (منع التكرار)
create table if not exists public.econ_ledger(
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  server_id uuid not null references public.servers(id) on delete cascade,
  op_id text not null check(char_length(op_id) between 8 and 64),
  kind text not null,
  detail jsonb not null default '{}'::jsonb,
  result jsonb,
  created_at timestamptz not null default now(),
  unique(user_id,op_id)
);
create index if not exists econ_ledger_user_idx on public.econ_ledger(user_id,created_at desc);
alter table public.econ_ledger enable row level security;
drop policy if exists econ_ledger_own on public.econ_ledger;
create policy econ_ledger_own on public.econ_ledger for select to authenticated using(user_id=auth.uid());
revoke all on public.econ_ledger from anon, authenticated;
grant select on public.econ_ledger to authenticated;

-- كتالوج الأسهم + حالة السعر الموحّدة لكل خادم
create table if not exists public.stock_catalog(sym text primary key, kind text not null check(kind in('national','foreign')), base numeric not null check(base>0));
insert into public.stock_catalog(sym,kind,base) values
 ('cars','national',124.5),('planes','national',285),('petro','national',312),('elec','national',185),('food_p','national',82),('ships','national',215),('pharma','national',140),('defense','national',260),
 ('jp','foreign',150),('cn','foreign',95),('de','foreign',210),('us','foreign',340),('kr','foreign',120),('fr','foreign',260)
on conflict do nothing;
create table if not exists public.stock_state(server_id uuid not null references public.servers(id) on delete cascade, sym text not null references public.stock_catalog(sym), perf numeric not null default 1 check(perf between 0.3 and 3), net_shares bigint not null default 0, updated_at timestamptz not null default now(), primary key(server_id,sym));
alter table public.stock_catalog enable row level security; alter table public.stock_state enable row level security;
drop policy if exists stock_catalog_read on public.stock_catalog; create policy stock_catalog_read on public.stock_catalog for select to authenticated using(true);
drop policy if exists stock_state_read on public.stock_state; create policy stock_state_read on public.stock_state for select to authenticated using(true);
revoke all on public.stock_catalog, public.stock_state from anon, authenticated;
grant select on public.stock_catalog, public.stock_state to authenticated;

-- السعر الموحّد: الأساس × الأداء (أرباح/إنتاج/دين/أحداث تُدخَل عبر perf) × عامل العرض والطلب
create or replace function public.stock_price(p_server uuid,p_sym text) returns numeric language sql stable security definer set search_path=public as $$
  select round(c.base*coalesce(s.perf,1)*(1+greatest(-0.3,least(0.5,coalesce(s.net_shares,0)/setting('stock_depth'))))::numeric,2)
  from public.stock_catalog c left join public.stock_state s on s.server_id=p_server and s.sym=c.sym where c.sym=p_sym $$;

create or replace function public.get_stock_prices(p_server uuid) returns table(sym text,kind text,price numeric) language sql stable security definer set search_path=public as $$
  select c.sym,c.kind,public.stock_price(p_server,c.sym) from public.stock_catalog c where auth.uid() is not null order by c.sym $$;

create or replace function public.admin_set_stock_perf(p_server uuid,p_sym text,p_perf numeric) returns void language plpgsql security definer set search_path=public as $$
begin
  if not exists(select 1 from public.profiles where id=auth.uid() and is_admin) then raise exception 'ADMIN_ONLY'; end if;
  insert into public.stock_state(server_id,sym,perf) values(p_server,p_sym,p_perf) on conflict(server_id,sym) do update set perf=excluded.perf,updated_at=now();
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'stock_perf',jsonb_build_object('server',p_server,'sym',p_sym,'perf',p_perf));
end $$;

-- تداول الأسهم: ذرّي، مقفل، idempotent، بسعر الخادم فقط
create or replace function public.trade_stock(p_server uuid,p_op text,p_sym text,p_qty int,p_side text,p_version int default null) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; c public.stock_catalog; price numeric; amt numeric; gold numeric; hold numeric; shc numeric; avg numeric; ex public.econ_ledger; res jsonb; st jsonb; lastbuy timestamptz;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid(); if me.banned then raise exception 'BANNED'; end if;
  if p_side not in('buy','sell') then raise exception 'BAD_SIDE'; end if;
  if p_qty is null or p_qty<1 or p_qty>setting('stock_max_qty') then raise exception 'BAD_QTY'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  select * into ex from public.econ_ledger where user_id=auth.uid() and op_id=p_op;
  if found then return ex.result||jsonb_build_object('duplicate',true); end if;
  if r.state is null then raise exception 'NO_STATE'; end if;
  if p_version is not null and r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  select * into c from public.stock_catalog where sym=p_sym; if not found then raise exception 'UNKNOWN_SYMBOL'; end if;
  st:=r.state; gold:=coalesce((st->'res'->>'gold')::numeric,0); hold:=coalesce((st->'sh'->>p_sym)::numeric,0); shc:=coalesce((st->'shc'->>p_sym)::numeric,0);
  price:=public.stock_price(p_server,p_sym);
  if p_side='buy' then
    if c.kind='national' and coalesce(st->'comp'->>p_sym,'')='' then raise exception 'NOT_LISTED'; end if;
    if c.kind='foreign' and p_sym=r.country_id then raise exception 'OWN_COUNTRY_COMPANY'; end if;
    amt:=round(price*p_qty*1.01,2);
    if gold<amt then raise exception 'INSUFFICIENT_FUNDS'; end if;
    st:=jsonb_set(st,'{res,gold}',to_jsonb(gold-amt),true);
    st:=jsonb_set(st,array['sh',p_sym],to_jsonb(hold+p_qty),true);
    st:=jsonb_set(st,array['shc',p_sym],to_jsonb(shc+amt),true);
    update public.server_players set state=st,state_version=state_version+1 where id=r.id;
    insert into public.stock_state(server_id,sym,net_shares) values(p_server,p_sym,p_qty) on conflict(server_id,sym) do update set net_shares=public.stock_state.net_shares+p_qty,updated_at=now();
  else
    if hold<p_qty then raise exception 'INSUFFICIENT_SHARES'; end if;
    -- منع الشراء ثم البيع الفوري للتلاعب بالسعر
    select max(created_at) into lastbuy from public.econ_ledger where user_id=auth.uid() and server_id=p_server and kind='stock_buy' and detail->>'sym'=p_sym;
    if lastbuy is not null and lastbuy>now()-make_interval(secs=>setting('stock_min_hold_sec')) then raise exception 'HOLD_PERIOD'; end if;
    amt:=round(price*p_qty*0.99,2); avg:=case when hold>0 then shc/hold else 0 end;
    st:=jsonb_set(st,'{res,gold}',to_jsonb(gold+amt),true);
    if hold-p_qty<=0 then st:=jsonb_set(st,'{sh}',(st->'sh')-p_sym); st:=jsonb_set(st,'{shc}',coalesce(st->'shc','{}'::jsonb)-p_sym);
    else st:=jsonb_set(st,array['sh',p_sym],to_jsonb(hold-p_qty),true); st:=jsonb_set(st,array['shc',p_sym],to_jsonb(avg*(hold-p_qty)),true); end if;
    update public.server_players set state=st,state_version=state_version+1 where id=r.id;
    insert into public.stock_state(server_id,sym,net_shares) values(p_server,p_sym,-p_qty) on conflict(server_id,sym) do update set net_shares=public.stock_state.net_shares-p_qty,updated_at=now();
  end if;
  res:=jsonb_build_object('ok',true,'side',p_side,'sym',p_sym,'qty',p_qty,'price',price,'amount',amt,'gold',(st->'res'->>'gold')::numeric,'hold',coalesce((st->'sh'->>p_sym)::numeric,0),'basis',coalesce((st->'shc'->>p_sym)::numeric,0),'version',r.state_version+1);
  insert into public.econ_ledger(user_id,server_id,op_id,kind,detail,result) values(auth.uid(),p_server,p_op,'stock_'||p_side,jsonb_build_object('sym',p_sym,'qty',p_qty,'price',price,'amount',amt,'gold_before',gold,'gold_after',(st->'res'->>'gold')::numeric),res);
  return res;
end $$;
revoke execute on function public.trade_stock(uuid,text,text,int,text,int),public.get_stock_prices(uuid),public.admin_set_stock_perf(uuid,text,numeric) from public, anon;
grant execute on function public.trade_stock(uuid,text,text,int,text,int),public.get_stock_prices(uuid),public.admin_set_stock_perf(uuid,text,numeric) to authenticated, service_role;
-- سجل عمليات التداول للاعب (قراءة فقط)
create or replace function public.my_trades(p_server uuid,p_limit int default 50) returns table(created_at timestamptz,kind text,sym text,qty int,price numeric,amount numeric) language sql stable security definer set search_path=public as $$
  select l.created_at,l.kind,l.detail->>'sym',(l.detail->>'qty')::int,(l.detail->>'price')::numeric,(l.detail->>'amount')::numeric
  from public.econ_ledger l where l.user_id=auth.uid() and l.server_id=p_server and l.kind like 'stock\_%' order by l.id desc limit least(greatest(p_limit,1),200) $$;
revoke execute on function public.my_trades(uuid,int) from public, anon; grant execute on function public.my_trades(uuid,int) to authenticated, service_role;
revoke execute on function public.stock_price(uuid,text) from public, anon, authenticated;

create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric; bu jsonb:='{}'; ex numeric; used_b numeric; sk text; osh numeric; nsh numeric; enf boolean:=coalesce(setting('econ_enforce_shares'),0)=1;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  if p_state is null or jsonb_typeof(p_state)<>'object' then raise exception 'BAD_STATE'; end if;
  if pg_column_size(p_state)>setting('max_state_bytes') then raise exception 'STATE_TOO_LARGE'; end if;
  el:=greatest(0,extract(epoch from (now()-r.last_saved))/3600.0);
  if r.state is not null and jsonb_typeof(p_state->'res')='object' then
    if r.burst_at is null or r.burst_at<now()-interval '1 hour' then bu:='{}'::jsonb; else bu:=coalesce(r.burst,'{}'::jsonb); end if;
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      ex:=nv-(ov+el*setting('res_max_hourly'));
      if ex>0 then
        -- الدفعة الاستثنائية (res_burst) تُحسب تراكميًا لكل ساعة، لا لكل حفظ (ثغرة التكرار)
        used_b:=coalesce((bu->>k)::numeric,0);
        if used_b+ex>setting('res_burst') then viol:=viol||('res_'||k); else bu:=jsonb_set(bu,array[k],to_jsonb(used_b+ex),true); end if;
      end if;
    end loop;
  end if;
  -- فحص بيانات البنية التحتية الوطنية (الخادم لا يقبل مستويات أو كفاءات أو استثمارات غير منطقية)
  viol:=viol||public.infra_violations(r.state->'inf',p_state->'inf',el,coalesce((r.state->'res'->>'gold')::numeric,0)+setting('res_burst')+el*setting('res_max_hourly'));
  -- حراسة الأسهم والشركات المدرجة: الزيادة لا تأتي إلا من trade_stock / found_company. وضع المراقبة افتراضي (econ_enforce_shares=0)
  if r.state is not null and jsonb_typeof(p_state->'sh')='object' then
    for sk in select jsonb_object_keys(p_state->'sh') loop
      begin nsh:=(p_state->'sh'->>sk)::numeric; exception when others then nsh:=-1; end;
      osh:=coalesce((r.state->'sh'->>sk)::numeric,0);
      if nsh<0 or nsh>osh then
        if enf then viol:=viol||('sh_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','shares_up','sym',sk,'old',osh,'new',nsh)); end if;
      end if;
    end loop;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'comp')='object' then
    for sk in select jsonb_object_keys(p_state->'comp') loop
      if coalesce(r.state->'comp'->>sk,'')='' then
        if enf then viol:=viol||('comp_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','comp_new','sym',sk)); end if;
      end if;
    end loop;
  end if;
  -- منع إرجاع الزمن أو تقديمه
  begin last_ms:=(p_state->>'last')::numeric; exception when others then last_ms:=null; end;
  if last_ms is not null then
    skew:=abs(last_ms/1000.0-extract(epoch from now()));
    if skew>setting('max_clock_skew_sec') then viol:=array_append(viol,'clock_skew'); end if;
  end if;
  if r.state is not null and (r.state->>'start') is not null and (p_state->>'start') is distinct from (r.state->>'start') then viol:=array_append(viol,'start_changed'); end if;
  if array_length(viol,1)>0 then
    update public.server_players set violations=violations+1,flagged=(violations+1>=5) where id=r.id;
    insert into public.audit_log(actor,action,detail) values(auth.uid(),'save_rejected',jsonb_build_object('server',p_server,'violations',viol));
    -- لا نرمي استثناءً هنا: الاستثناء يُلغي المعاملة فيضيع عدّاد المخالفات وسجل التدقيق. نُرجع الرفض كنتيجة عادية.
    return jsonb_build_object('rejected',true,'violations',to_jsonb(viol),'flagged',(r.violations+1>=5),'version',r.state_version,'now',now());
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set burst=bu,burst_at=case when r.burst_at is null or r.burst_at<now()-interval '1 hour' then now() else r.burst_at end,state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=least(greatest(coalesce(p_score,0),0),1e9),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;
revoke execute on function public.save_state(uuid,jsonb,int,numeric) from public, anon;
grant execute on function public.save_state(uuid,jsonb,int,numeric) to authenticated, service_role;

-- EMPIRE X | امباير اكس — 0007: أداء الأسهم التلقائي، أسعار موحدة بإحصاءات، عرض سعر قبل التأكيد، إيقاف تداول، حد حيازة، حفظ أول آمن
-- يُشغَّل بعد 0006. لا يُشغَّل على القاعدة الحقيقية قبل موافقة المالك. إضافي: لا حذف لبيانات اللاعبين.
insert into public.game_settings(key,value) values ('stock_max_hold','5000'),('stock_slip','0.02'),('stock_halt','0.25'),('perf_step','0.05'),('first_save_res_max','5000'),('stock_refresh_sec','300'),('stock_daily_vol','250000') on conflict do nothing;

create table if not exists public.stock_snap(server_id uuid not null references public.servers(id) on delete cascade, sym text not null, ts timestamptz not null, price numeric not null, primary key(server_id,sym,ts));
create table if not exists public.stock_meta(server_id uuid primary key references public.servers(id) on delete cascade, refreshed_at timestamptz not null default 'epoch', last_factors jsonb);
alter table public.stock_snap enable row level security; alter table public.stock_meta enable row level security;
revoke all on public.stock_snap, public.stock_meta from anon, authenticated;

-- حساب perf تلقائيًا من بيانات الخادم؛ لكل شركة حركتها (ضجيج حتمي مستقل لكل رمز) وبحدود: خطوة ≤ perf_step لكل تحديث، والمدى 0.6–1.6
create or replace function public.refresh_stock_perf(p_server uuid) returns void language plpgsql security definer set search_path=public as $$
declare c record; s public.stock_state; target numeric; ev numeric; stab numeric; fac numeric; debt numeric; noise numeric; np numeric; n int; slot bigint; factors jsonb:='{}'; ref timestamptz; cnt int;
begin
  perform pg_advisory_xact_lock(hashtext('stock_refresh_'||p_server::text));
  select refreshed_at into ref from public.stock_meta where server_id=p_server;
  if ref is not null and ref>now()-make_interval(secs=>setting('stock_refresh_sec')) then return; end if;
  slot:=(extract(epoch from now())::bigint/300);
  -- استقرار الدولة (تقدير من مستويات الأسوار/الداخلية والضرائب والأمن في الحالة المحفوظة، مقيّد 0–100)
  select count(*) into cnt from public.server_players where server_id=p_server and state is not null;
  for c in select * from public.stock_catalog order by sym loop
    ev:=1; stab:=0.65; fac:=0; debt:=0;
    -- الأحداث العالمية النشطة (عامة أو للسيرفر): مفاتيح اختيارية في payload: oil/food/stk
    select coalesce(exp(sum(ln(greatest(0.7,least(1.3,coalesce((payload->>(case c.sym when 'petro' then 'oil' when 'food_p' then 'food' else 'stk' end))::numeric,1)))))),1) into ev
      from public.world_events where (server_id is null or server_id=p_server) and starts_at<=now() and (ends_at is null or ends_at>now());
    if c.kind='national' then
      select avg(least(30,greatest(0,coalesce((state->'fac'->>c.sym)::numeric,0))))/30.0,
             avg(least(100,greatest(0,65+2*coalesce((state->'lv'->>'wall')::numeric,0)+3*coalesce((state->'lv'->>'interior')::numeric,0)-greatest(0,coalesce((state->'bud'->>'tax')::numeric,30)-30)*2+(coalesce((state->'bud'->>'sec')::numeric,10)-10)*0.5))/100.0),
             avg(least(1,coalesce((state->'loan'->>'debt')::numeric,0)/greatest(1000,coalesce((state->'res'->>'gold')::numeric,0)+1000)))
        into fac,stab,debt from public.server_players where server_id=p_server and state is not null and coalesce(state->'comp'->>c.sym,'')<>'';
      if fac is null then fac:=0; stab:=0.65; debt:=0; end if;
    else
      select avg(least(100,greatest(0,65+2*coalesce((state->'lv'->>'wall')::numeric,0)+3*coalesce((state->'lv'->>'interior')::numeric,0)))/100.0),
             avg(least(1,coalesce((state->'loan'->>'debt')::numeric,0)/greatest(1000,coalesce((state->'res'->>'gold')::numeric,0)+1000)))
        into stab,debt from public.server_players where server_id=p_server and state is not null and country_id=c.sym;
      if stab is null then stab:=0.65; debt:=0; end if;
      fac:=0;
    end if;
    noise:=0;
    target:=ev*(0.85+0.3*stab)*(1+0.15*fac)*(1-0.1*coalesce(debt,0))*(1+noise);
    target:=greatest(0.6,least(1.6,target));
    select * into s from public.stock_state where server_id=p_server and sym=c.sym;
    np:=coalesce(s.perf,1);
    -- الأساسيات تسحب ببطء (≤20% من الخطوة) + مشي عشوائي مستقل لكل شركة: لا اتجاه متوقع للمراجحة، والحركة الكلية ≤ perf_step
    np:=np+greatest(-setting('perf_step')*0.2,least(setting('perf_step')*0.2,target-np))+(random()-0.5)*setting('perf_step')*0.6;
    np:=greatest(0.6,least(1.6,np));
    insert into public.stock_state(server_id,sym,perf,updated_at) values(p_server,c.sym,round(np,4),now()) on conflict(server_id,sym) do update set perf=excluded.perf,updated_at=now();
    factors:=factors||jsonb_build_object(c.sym,jsonb_build_object('target',round(target,4),'ev',round(ev,3),'stab',round(stab,3),'fac',round(coalesce(fac,0),3),'debt',round(coalesce(debt,0),3)));
  end loop;
  insert into public.stock_meta(server_id,refreshed_at,last_factors) values(p_server,now(),factors) on conflict(server_id) do update set refreshed_at=now(),last_factors=excluded.last_factors;
  insert into public.stock_snap(server_id,sym,ts,price) select p_server,sym,to_timestamp(floor(extract(epoch from now())/300)*300),public.stock_price(p_server,sym) from public.stock_catalog on conflict do nothing;
end $$;
revoke execute on function public.refresh_stock_perf(uuid) from public, anon, authenticated;

drop function if exists public.get_stock_prices(uuid);
create or replace function public.get_stock_prices(p_server uuid) returns table(sym text,kind text,price numeric,chg numeric,open_day numeric,high_day numeric,low_day numeric,net_shares bigint,halted boolean) language plpgsql security definer set search_path=public as $$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=auth.uid()) then raise exception 'NOT_JOINED'; end if;
  perform public.refresh_stock_perf(p_server);
  return query
  select c.sym,c.kind,public.stock_price(p_server,c.sym) pr,
    coalesce(round(public.stock_price(p_server,c.sym)/nullif((select s.price from public.stock_snap s where s.server_id=p_server and s.sym=c.sym and s.ts<=now()-interval '1 hour' order by s.ts desc limit 1),0)-1,4),
             round(public.stock_price(p_server,c.sym)/nullif((select s.price from public.stock_snap s where s.server_id=p_server and s.sym=c.sym order by s.ts limit 1),0)-1,4),0) chg,
    coalesce((select s.price from public.stock_snap s where s.server_id=p_server and s.sym=c.sym and s.ts>=date_trunc('day',now()) order by s.ts limit 1),public.stock_price(p_server,c.sym)),
    greatest(public.stock_price(p_server,c.sym),coalesce((select max(s.price) from public.stock_snap s where s.server_id=p_server and s.sym=c.sym and s.ts>=date_trunc('day',now())),0)),
    least(public.stock_price(p_server,c.sym),coalesce((select min(s.price) from public.stock_snap s where s.server_id=p_server and s.sym=c.sym and s.ts>=date_trunc('day',now())),1e12)),
    coalesce((select st.net_shares from public.stock_state st where st.server_id=p_server and st.sym=c.sym),0),
    public.stock_halted(p_server,c.sym)
  from public.stock_catalog c order by c.sym;
end $$;
revoke execute on function public.get_stock_prices(uuid) from public, anon; grant execute on function public.get_stock_prices(uuid) to authenticated, service_role;

-- إيقاف التداول عند تغير غير طبيعي خلال ساعة
create or replace function public.stock_halted(p_server uuid,p_sym text) returns boolean language sql stable security definer set search_path=public as $$
  select coalesce(abs(public.stock_price(p_server,p_sym)/nullif((select s.price from public.stock_snap s where s.server_id=p_server and s.sym=p_sym and s.ts<=now()-interval '1 hour' order by s.ts desc limit 1),0)-1)>setting('stock_halt'),false) $$;
revoke execute on function public.stock_halted(uuid,text) from public, anon, authenticated;

-- عرض سعر الصفقة قبل التأكيد
create or replace function public.quote_stock(p_server uuid,p_sym text,p_qty int,p_side text) returns jsonb language plpgsql security definer set search_path=public as $$
declare pr numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=auth.uid()) then raise exception 'NOT_JOINED'; end if;
  if not exists(select 1 from public.stock_catalog where sym=p_sym) then raise exception 'UNKNOWN_SYMBOL'; end if;
  perform public.refresh_stock_perf(p_server);
  pr:=public.stock_price(p_server,p_sym);
  return jsonb_build_object('price',pr,'amount',round(pr*p_qty*(case when p_side='buy' then 1.01 else 0.99 end),2),'halted',public.stock_halted(p_server,p_sym),'at',now());
end $$;
revoke execute on function public.quote_stock(uuid,text,int,text) from public, anon; grant execute on function public.quote_stock(uuid,text,int,text) to authenticated, service_role;

-- المدير: تغيير الأداء يتطلب سببًا ويُسجَّل (before/after)
drop function if exists public.admin_set_stock_perf(uuid,text,numeric);
create or replace function public.admin_set_stock_perf(p_server uuid,p_sym text,p_perf numeric,p_reason text) returns void language plpgsql security definer set search_path=public as $$
declare old numeric;
begin
  if not exists(select 1 from public.profiles where id=auth.uid() and is_admin) then raise exception 'ADMIN_ONLY'; end if;
  if p_reason is null or char_length(trim(p_reason))<5 then raise exception 'REASON_REQUIRED'; end if;
  if not exists(select 1 from public.stock_catalog where sym=p_sym) then raise exception 'UNKNOWN_SYMBOL'; end if;
  select perf into old from public.stock_state where server_id=p_server and sym=p_sym;
  insert into public.stock_state(server_id,sym,perf) values(p_server,p_sym,p_perf) on conflict(server_id,sym) do update set perf=excluded.perf,updated_at=now();
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'stock_perf',jsonb_build_object('server',p_server,'sym',p_sym,'before',old,'after',p_perf,'reason',p_reason));
end $$;
revoke execute on function public.admin_set_stock_perf(uuid,text,numeric,text) from public, anon; grant execute on function public.admin_set_stock_perf(uuid,text,numeric,text) to authenticated, service_role;

-- إعدادات المالك: تحقق من الحدود (يمنع قيمة غير رقمية أو متطرفة تكسر الاقتصاد) + تسجيل before/after. الحد اليومي stock_daily_vol قابل للتعديل من لوحة المالك.
create or replace function public.admin_set_setting(p_key text,p_value jsonb) returns void language plpgsql security definer set search_path=public as $$
declare v numeric; lo numeric; hi numeric; old jsonb;
begin perform public.admin_guard();
  select value into old from public.game_settings where key=p_key;
  if old is null then raise exception 'UNKNOWN_SETTING'; end if;
  begin v:=(p_value#>>'{}')::numeric; exception when others then raise exception 'BAD_VALUE'; end;
  select b[1],b[2] into lo,hi from (select case p_key
    when 'stock_daily_vol' then array[10000,5000000] when 'stock_max_hold' then array[100,50000] when 'stock_max_qty' then array[1,5000]
    when 'stock_slip' then array[0.005,0.2] when 'stock_halt' then array[0.1,0.9] when 'perf_step' then array[0.01,0.15]
    when 'stock_min_hold_sec' then array[0,3600] when 'stock_refresh_sec' then array[60,3600] when 'first_save_res_max' then array[1000,50000]
    when 'econ_enforce_shares' then array[0,1] when 'res_max_hourly' then array[1,1000000] when 'res_burst' then array[1,1000000]
    when 'dia_free_daily' then array[0,100000] when 'max_state_bytes' then array[100000,10000000] when 'max_clock_skew_sec' then array[10,86400]
    else array[0,1e12] end::numeric[] b) x;
  if v<lo or v>hi then raise exception 'OUT_OF_RANGE:%..%',lo,hi; end if;
  update public.game_settings set value=to_jsonb(v) where key=p_key;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_setting',jsonb_build_object('key',p_key,'before',old,'after',to_jsonb(v)));
end $$;

-- التداول: يضيف حد الحيازة، إيقاف التداول، تحمّل انزلاق السعر (إعادة موافقة)، وسقف المخزن
drop function if exists public.trade_stock(uuid,text,text,int,text,int);
create or replace function public.trade_stock(p_server uuid,p_op text,p_sym text,p_qty int,p_side text,p_version int default null,p_expect numeric default null) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; c public.stock_catalog; price numeric; amt numeric; gold numeric; hold numeric; shc numeric; avg numeric; ex public.econ_ledger; res jsonb; st jsonb; lastbuy timestamptz; cap numeric; newgold numeric; lost numeric:=0;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid(); if me.banned then raise exception 'BANNED'; end if;
  if p_side not in('buy','sell') then raise exception 'BAD_SIDE'; end if;
  if p_qty is null or p_qty<1 or p_qty>setting('stock_max_qty') then raise exception 'BAD_QTY'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  select * into ex from public.econ_ledger where user_id=auth.uid() and op_id=p_op;
  if found then return ex.result||jsonb_build_object('duplicate',true); end if;
  if r.state is null then raise exception 'NO_STATE'; end if;
  if r.flagged then raise exception 'ACCOUNT_UNDER_REVIEW'; end if;
  if p_version is not null and r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  select * into c from public.stock_catalog where sym=p_sym; if not found then raise exception 'UNKNOWN_SYMBOL'; end if;
  perform public.refresh_stock_perf(p_server);
  if public.stock_halted(p_server,p_sym) then raise exception 'HALTED'; end if;
  st:=r.state; gold:=coalesce((st->'res'->>'gold')::numeric,0); hold:=coalesce((st->'sh'->>p_sym)::numeric,0); shc:=coalesce((st->'shc'->>p_sym)::numeric,0);
  price:=public.stock_price(p_server,p_sym);
  if p_expect is not null and abs(price/nullif(p_expect,0)-1)>setting('stock_slip') then raise exception 'PRICE_MOVED:%',price; end if;
  if p_side='buy' then
    if c.kind='national' and coalesce(st->'comp'->>p_sym,'')='' then raise exception 'NOT_LISTED'; end if;
    if c.kind='foreign' and p_sym=r.country_id then raise exception 'OWN_COUNTRY_COMPANY'; end if;
    if hold+p_qty>setting('stock_max_hold') then raise exception 'HOLD_LIMIT'; end if;
    -- الحد اليومي لحجم الشراء (يحدّ من المراجحة)؛ البيع لا يُحظر أبدًا حتى لا يُحبَس اللاعب في مركز خاسر
    if coalesce((select sum((detail->>'amount')::numeric) from public.econ_ledger where user_id=auth.uid() and kind='stock_buy' and created_at>now()-interval '24 hours'),0)+price*p_qty>setting('stock_daily_vol') then raise exception 'DAILY_LIMIT'; end if;
    amt:=round(price*p_qty*1.01,2);
    if gold<amt then raise exception 'INSUFFICIENT_FUNDS'; end if;
    newgold:=gold-amt;
    st:=jsonb_set(st,'{res,gold}',to_jsonb(newgold),true);
    st:=jsonb_set(st,array['sh',p_sym],to_jsonb(hold+p_qty),true);
    st:=jsonb_set(st,array['shc',p_sym],to_jsonb(shc+amt),true);
    update public.server_players set state=st,state_version=state_version+1 where id=r.id;
    insert into public.stock_state(server_id,sym,net_shares) values(p_server,p_sym,p_qty) on conflict(server_id,sym) do update set net_shares=public.stock_state.net_shares+p_qty,updated_at=now();
  else
    if hold<p_qty then raise exception 'INSUFFICIENT_SHARES'; end if;
    select max(created_at) into lastbuy from public.econ_ledger where user_id=auth.uid() and server_id=p_server and kind='stock_buy' and detail->>'sym'=p_sym;
    if lastbuy is not null and lastbuy>now()-make_interval(secs=>setting('stock_min_hold_sec')) then raise exception 'HOLD_PERIOD'; end if;
    amt:=round(price*p_qty*0.99,2); avg:=case when hold>0 then shc/hold else 0 end;
    -- سقف المخزن (نفس قاعدة اللعبة: 50000×1.35^مستوى المخزن، مستوى ≤ 40): الزيادة فوق السقف تُفقد كما في اللعبة
    cap:=50000*power(1.35,least(40,greatest(0,coalesce((st->'lv'->>'wh')::numeric,0))));
    newgold:=least(cap,gold+amt); if gold+amt>cap then lost:=gold+amt-cap; end if; newgold:=greatest(newgold,gold);
    st:=jsonb_set(st,'{res,gold}',to_jsonb(newgold),true);
    if hold-p_qty<=0 then st:=jsonb_set(st,'{sh}',(st->'sh')-p_sym); st:=jsonb_set(st,'{shc}',coalesce(st->'shc','{}'::jsonb)-p_sym);
    else st:=jsonb_set(st,array['sh',p_sym],to_jsonb(hold-p_qty),true); st:=jsonb_set(st,array['shc',p_sym],to_jsonb(avg*(hold-p_qty)),true); end if;
    update public.server_players set state=st,state_version=state_version+1 where id=r.id;
    insert into public.stock_state(server_id,sym,net_shares) values(p_server,p_sym,-p_qty) on conflict(server_id,sym) do update set net_shares=public.stock_state.net_shares-p_qty,updated_at=now();
  end if;
  res:=jsonb_build_object('ok',true,'side',p_side,'sym',p_sym,'qty',p_qty,'price',price,'amount',amt,'gold',newgold,'lost_over_cap',lost,'hold',coalesce((st->'sh'->>p_sym)::numeric,0),'basis',coalesce((st->'shc'->>p_sym)::numeric,0),'version',r.state_version+1);
  insert into public.econ_ledger(user_id,server_id,op_id,kind,detail,result) values(auth.uid(),p_server,p_op,'stock_'||p_side,jsonb_build_object('sym',p_sym,'qty',p_qty,'price',price,'amount',amt,'gold_before',gold,'gold_after',newgold,'lost_over_cap',lost),res);
  return res;
end $$;
revoke execute on function public.trade_stock(uuid,text,text,int,text,int,numeric) from public, anon; grant execute on function public.trade_stock(uuid,text,text,int,text,int,numeric) to authenticated, service_role;

create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric; bu jsonb:='{}'; ex numeric; used_b numeric; sk text; osh numeric; nsh numeric; enf boolean:=coalesce(setting('econ_enforce_shares'),0)=1;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  if p_state is null or jsonb_typeof(p_state)<>'object' then raise exception 'BAD_STATE'; end if;
  if pg_column_size(p_state)>setting('max_state_bytes') then raise exception 'STATE_TOO_LARGE'; end if;
  el:=greatest(0,extract(epoch from (now()-r.last_saved))/3600.0);
  -- أول حفظ: لا حالة سابقة للمقارنة، فنقبل فقط حالة بداية معقولة (يمنع إنشاء حساب بأرصدة/أسهم/شركات مضخّمة أو نقل أرصدة النسخة المستقلة)
  if r.state is null then
    if jsonb_typeof(p_state->'res')='object' then
      for k in select jsonb_object_keys(p_state->'res') loop
        begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
        if nv is null or nv<0 or nv>setting('first_save_res_max') then viol:=viol||('first_'||k); end if;
      end loop;
    end if;
    if jsonb_typeof(p_state->'sh')='object' and p_state->'sh'<>'{}'::jsonb then viol:=array_append(viol,'first_sh'); end if;
    if jsonb_typeof(p_state->'comp')='object' and p_state->'comp'<>'{}'::jsonb then viol:=array_append(viol,'first_comp'); end if;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'res')='object' then
    if r.burst_at is null or r.burst_at<now()-interval '1 hour' then bu:='{}'::jsonb; else bu:=coalesce(r.burst,'{}'::jsonb); end if;
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      ex:=nv-(ov+el*setting('res_max_hourly'));
      if ex>0 then
        -- الدفعة الاستثنائية (res_burst) تُحسب تراكميًا لكل ساعة، لا لكل حفظ (ثغرة التكرار)
        used_b:=coalesce((bu->>k)::numeric,0);
        if used_b+ex>setting('res_burst') then viol:=viol||('res_'||k); else bu:=jsonb_set(bu,array[k],to_jsonb(used_b+ex),true); end if;
      end if;
    end loop;
  end if;
  -- فحص بيانات البنية التحتية الوطنية (الخادم لا يقبل مستويات أو كفاءات أو استثمارات غير منطقية)
  viol:=viol||public.infra_violations(r.state->'inf',p_state->'inf',el,coalesce((r.state->'res'->>'gold')::numeric,0)+setting('res_burst')+el*setting('res_max_hourly'));
  -- حراسة الأسهم والشركات المدرجة: الزيادة لا تأتي إلا من trade_stock / found_company. وضع المراقبة افتراضي (econ_enforce_shares=0)
  if r.state is not null and jsonb_typeof(p_state->'sh')='object' then
    for sk in select jsonb_object_keys(p_state->'sh') loop
      begin nsh:=(p_state->'sh'->>sk)::numeric; exception when others then nsh:=-1; end;
      osh:=coalesce((r.state->'sh'->>sk)::numeric,0);
      if nsh<0 or nsh>osh then
        if enf then viol:=viol||('sh_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','shares_up','sym',sk,'old',osh,'new',nsh)); end if;
      end if;
    end loop;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'comp')='object' then
    for sk in select jsonb_object_keys(p_state->'comp') loop
      if coalesce(r.state->'comp'->>sk,'')='' then
        if enf then viol:=viol||('comp_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','comp_new','sym',sk)); end if;
      end if;
    end loop;
  end if;
  -- منع إرجاع الزمن أو تقديمه
  begin last_ms:=(p_state->>'last')::numeric; exception when others then last_ms:=null; end;
  if last_ms is not null then
    skew:=abs(last_ms/1000.0-extract(epoch from now()));
    if skew>setting('max_clock_skew_sec') then viol:=array_append(viol,'clock_skew'); end if;
  end if;
  if r.state is not null and (r.state->>'start') is not null and (p_state->>'start') is distinct from (r.state->>'start') then viol:=array_append(viol,'start_changed'); end if;
  if array_length(viol,1)>0 then
    update public.server_players set violations=violations+1,flagged=(violations+1>=5) where id=r.id;
    insert into public.audit_log(actor,action,detail) values(auth.uid(),'save_rejected',jsonb_build_object('server',p_server,'violations',viol));
    -- لا نرمي استثناءً هنا: الاستثناء يُلغي المعاملة فيضيع عدّاد المخالفات وسجل التدقيق. نُرجع الرفض كنتيجة عادية.
    return jsonb_build_object('rejected',true,'violations',to_jsonb(viol),'flagged',(r.violations+1>=5),'version',r.state_version,'now',now());
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set burst=bu,burst_at=case when r.burst_at is null or r.burst_at<now()-interval '1 hour' then now() else r.burst_at end,state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=least(greatest(coalesce(p_score,0),0),1e9),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;
revoke execute on function public.save_state(uuid,jsonb,int,numeric) from public, anon;
grant execute on function public.save_state(uuid,jsonb,int,numeric) to authenticated, service_role;

-- 0008: تحصين أمني (يُطبَّق بعد 0007). آمن للتكرار. لا يمسّ أي بيانات.
-- 1) search_path ثابت للدوال الست التي حذّر منها Supabase Linter
alter function public.server_now() set search_path = public, pg_temp;
alter function public.state_level(jsonb) set search_path = public, pg_temp;
alter function public.dm_channel(uuid,uuid) set search_path = public, pg_temp;
alter function public.infra_violations(jsonb,jsonb,numeric,numeric) set search_path = public, pg_temp;
alter function public.profiles_pid() set search_path = public, pg_temp;
alter function public.need_auth() set search_path = public, pg_temp;

-- 2) كل دالة في public كان search_path فيها 'public' فقط: أضف pg_temp في النهاية صراحةً
--    (وإلا يُبحث في المخطط المؤقت أولًا ويمكن لمستخدم إنشاء جدول مؤقت يحجب جدولًا حقيقيًا)
do $$ declare r record; begin
 for r in select p.oid::regprocedure as f from pg_proc p join pg_namespace n on n.oid=p.pronamespace
   where n.nspname='public' and p.prokind='f' and exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value in ('public','"public"'))
 loop execute format('alter function %s set search_path = public, pg_temp', r.f); end loop; end $$;

-- 3) setting(text): تكشف عتبات الحماية لأي مستخدم ولا تستخدمها الواجهة. تبقى متاحة للدوال الداخلية وللخدمة فقط
revoke execute on function public.setting(text) from public, anon, authenticated;
grant execute on function public.setting(text) to service_role;

-- 4) chan_ok(u,...): لا تُجيب عن عضوية مستخدم آخر لمن يستدعيها مباشرة (تبقى سياسات RLS والدوال تعمل لأن u = auth.uid())
create or replace function public.chan_ok(u uuid,ch text,w boolean default false) returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
declare k text:=split_part(ch,':',1); a text:=split_part(ch,':',2); b text:=split_part(ch,':',3); uu text:='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
begin
  if u is null or ch is null then return false; end if;
  if auth.uid() is not null and u is distinct from auth.uid() then return false; end if;
  if k in('pub','trd','dip','off') then
    if a !~ uu then return false; end if;
    if k='off' and w then return exists(select 1 from public.profiles where id=u and is_admin); end if;
    return exists(select 1 from public.server_players where server_id=a::uuid and user_id=u);
  elsif k='all' then
    if a !~ uu then return false; end if;
    return exists(select 1 from public.alliance_members where alliance_id=a::uuid and user_id=u);
  elsif k='dm' then
    if a !~ uu or b !~ uu or not (a<b) then return false; end if;
    return a::uuid=u or b::uuid=u;
  elsif k='grp' then
    if a !~ uu then return false; end if;
    return exists(select 1 from public.chat_group_members where group_id=a::uuid and user_id=u);
  end if;
  return false;
end $$;
revoke execute on function public.chan_ok(uuid,text,boolean) from public, anon;
grant execute on function public.chan_ok(uuid,text,boolean) to authenticated, service_role;

-- 0009: التحقق من مدخلات التداول وعرض السعر + حدّ حجم الحفظ الحقيقي (يُطبَّق بعد 0008). آمن للتكرار، لا يمسّ بيانات.
-- 5) التحقق من مدخلات التداول وعرض السعر
-- trade_stock الأصلية تصبح دالة داخلية (للخادم فقط) ويُنشأ غلاف يتحقق من المدخلات أولًا
do $$ begin
 if to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is null then
   alter function public.trade_stock(uuid,text,text,int,text,int,numeric) rename to _trade_stock_core;
 end if; end $$;
revoke execute on function public._trade_stock_core(uuid,text,text,int,text,int,numeric) from public, anon, authenticated;
grant execute on function public._trade_stock_core(uuid,text,text,int,text,int,numeric) to service_role;
create or replace function public.trade_stock(p_server uuid,p_op text,p_sym text,p_qty int,p_side text,p_version int default null,p_expect numeric default null) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if p_server is null then raise exception 'NO_SERVER'; end if;
  if p_op is null or length(p_op)<8 or length(p_op)>64 or p_op !~ '^[A-Za-z0-9_:.-]+$' then raise exception 'BAD_OP'; end if;
  if p_sym is null or p_sym !~ '^[A-Za-z0-9_]{1,16}$' then raise exception 'UNKNOWN_SYMBOL'; end if;
  if p_side is null or p_side not in('buy','sell') then raise exception 'BAD_SIDE'; end if;
  if p_qty is null or p_qty<1 then raise exception 'BAD_QTY'; end if;
  if p_expect is not null and (p_expect<=0 or p_expect>1000000000) then raise exception 'BAD_VALUE'; end if;
  return public._trade_stock_core(p_server,p_op,p_sym,p_qty,p_side,p_version,p_expect);
end $$;
revoke execute on function public.trade_stock(uuid,text,text,int,text,int,numeric) from public, anon;
grant execute on function public.trade_stock(uuid,text,text,int,text,int,numeric) to authenticated, service_role;

create or replace function public.quote_stock(p_server uuid,p_sym text,p_qty int,p_side text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare pr numeric; me public.profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid(); if coalesce(me.banned,true) then raise exception 'BANNED'; end if;
  if p_side is null or p_side not in('buy','sell') then raise exception 'BAD_SIDE'; end if;
  if p_qty is null or p_qty<1 or p_qty>public.setting('stock_max_qty') then raise exception 'BAD_QTY'; end if;
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=auth.uid()) then raise exception 'NOT_JOINED'; end if;
  if p_sym is null or not exists(select 1 from public.stock_catalog where sym=p_sym) then raise exception 'UNKNOWN_SYMBOL'; end if;
  perform public.refresh_stock_perf(p_server);
  pr:=public.stock_price(p_server,p_sym);
  return jsonb_build_object('price',pr,'amount',round(pr*p_qty*(case when p_side='buy' then 1.01 else 0.99 end),2),'halted',public.stock_halted(p_server,p_sym),'at',now());
end $$;
revoke execute on function public.quote_stock(uuid,text,int,text) from public, anon;
grant execute on function public.quote_stock(uuid,text,int,text) to authenticated, service_role;

-- 6) حدّ حجم الحفظ: pg_column_size يقيس الحجم المضغوط فيمكن تمرير بيانات مكررة كبيرة. نقيس الحجم النصي الفعلي
create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric; bu jsonb:='{}'; ex numeric; used_b numeric; sk text; osh numeric; nsh numeric; enf boolean:=coalesce(setting('econ_enforce_shares'),0)=1;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  if p_state is null or jsonb_typeof(p_state)<>'object' then raise exception 'BAD_STATE'; end if;
  if octet_length(p_state::text)>setting('max_state_bytes') then raise exception 'STATE_TOO_LARGE'; end if;
  el:=greatest(0,extract(epoch from (now()-r.last_saved))/3600.0);
  -- أول حفظ: لا حالة سابقة للمقارنة، فنقبل فقط حالة بداية معقولة (يمنع إنشاء حساب بأرصدة/أسهم/شركات مضخّمة أو نقل أرصدة النسخة المستقلة)
  if r.state is null then
    if jsonb_typeof(p_state->'res')='object' then
      for k in select jsonb_object_keys(p_state->'res') loop
        begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
        if nv is null or nv<0 or nv>setting('first_save_res_max') then viol:=viol||('first_'||k); end if;
      end loop;
    end if;
    if jsonb_typeof(p_state->'sh')='object' and p_state->'sh'<>'{}'::jsonb then viol:=array_append(viol,'first_sh'); end if;
    if jsonb_typeof(p_state->'comp')='object' and p_state->'comp'<>'{}'::jsonb then viol:=array_append(viol,'first_comp'); end if;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'res')='object' then
    if r.burst_at is null or r.burst_at<now()-interval '1 hour' then bu:='{}'::jsonb; else bu:=coalesce(r.burst,'{}'::jsonb); end if;
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      ex:=nv-(ov+el*setting('res_max_hourly'));
      if ex>0 then
        -- الدفعة الاستثنائية (res_burst) تُحسب تراكميًا لكل ساعة، لا لكل حفظ (ثغرة التكرار)
        used_b:=coalesce((bu->>k)::numeric,0);
        if used_b+ex>setting('res_burst') then viol:=viol||('res_'||k); else bu:=jsonb_set(bu,array[k],to_jsonb(used_b+ex),true); end if;
      end if;
    end loop;
  end if;
  -- فحص بيانات البنية التحتية الوطنية (الخادم لا يقبل مستويات أو كفاءات أو استثمارات غير منطقية)
  viol:=viol||public.infra_violations(r.state->'inf',p_state->'inf',el,coalesce((r.state->'res'->>'gold')::numeric,0)+setting('res_burst')+el*setting('res_max_hourly'));
  -- حراسة الأسهم والشركات المدرجة: الزيادة لا تأتي إلا من trade_stock / found_company. وضع المراقبة افتراضي (econ_enforce_shares=0)
  if r.state is not null and jsonb_typeof(p_state->'sh')='object' then
    for sk in select jsonb_object_keys(p_state->'sh') loop
      begin nsh:=(p_state->'sh'->>sk)::numeric; exception when others then nsh:=-1; end;
      osh:=coalesce((r.state->'sh'->>sk)::numeric,0);
      if nsh<0 or nsh>osh then
        if enf then viol:=viol||('sh_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','shares_up','sym',sk,'old',osh,'new',nsh)); end if;
      end if;
    end loop;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'comp')='object' then
    for sk in select jsonb_object_keys(p_state->'comp') loop
      if coalesce(r.state->'comp'->>sk,'')='' then
        if enf then viol:=viol||('comp_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','comp_new','sym',sk)); end if;
      end if;
    end loop;
  end if;
  -- منع إرجاع الزمن أو تقديمه
  begin last_ms:=(p_state->>'last')::numeric; exception when others then last_ms:=null; end;
  if last_ms is not null then
    skew:=abs(last_ms/1000.0-extract(epoch from now()));
    if skew>setting('max_clock_skew_sec') then viol:=array_append(viol,'clock_skew'); end if;
  end if;
  if r.state is not null and (r.state->>'start') is not null and (p_state->>'start') is distinct from (r.state->>'start') then viol:=array_append(viol,'start_changed'); end if;
  if array_length(viol,1)>0 then
    update public.server_players set violations=violations+1,flagged=(violations+1>=5) where id=r.id;
    insert into public.audit_log(actor,action,detail) values(auth.uid(),'save_rejected',jsonb_build_object('server',p_server,'violations',viol));
    -- لا نرمي استثناءً هنا: الاستثناء يُلغي المعاملة فيضيع عدّاد المخالفات وسجل التدقيق. نُرجع الرفض كنتيجة عادية.
    return jsonb_build_object('rejected',true,'violations',to_jsonb(viol),'flagged',(r.violations+1>=5),'version',r.state_version,'now',now());
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set burst=bu,burst_at=case when r.burst_at is null or r.burst_at<now()-interval '1 hour' then now() else r.burst_at end,state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=least(greatest(coalesce(p_score,0),0),1e9),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;
revoke execute on function public.save_state(uuid,jsonb,int,numeric) from public, anon;
grant execute on function public.save_state(uuid,jsonb,int,numeric) to authenticated, service_role;
