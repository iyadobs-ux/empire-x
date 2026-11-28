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
