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
