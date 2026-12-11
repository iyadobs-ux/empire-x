-- 0107: أحداث عالمية + مهام يومية/أسبوعية + إنجازات + مكافأة العودة + موسم + صحيفة العالم (خادمية). قيم اختبارية.
begin;
insert into public.game_settings (key,value) values ('v2.season_days','90'),('v2.server_days','365'),('v2.return_hours','24'),('v2.return_cooldown_days','7') on conflict (key) do nothing;
alter table public.empire_state add column if not exists last_seen_at timestamptz, add column if not exists return_claimed_at timestamptz;
create table if not exists public.v2_events (id bigserial primary key, server_id uuid, title_ar text not null, title_en text not null default '', desc_ar text not null default '', desc_en text not null default '',
  starts_at timestamptz not null, ends_at timestamptz not null, mod_target text check (mod_target in ('mod.prod_mult','mod.tax_mult')), mod_value numeric check (mod_value between 0 and 0.3),
  state text not null default 'draft' check (state in ('draft','published','archived')), created_at timestamptz not null default now(), check (ends_at > starts_at));
create table if not exists public.v2_event_claims (event_id bigint references public.v2_events(id) on delete cascade, empire_id uuid references public.empires(id) on delete cascade, at timestamptz not null default now(), primary key (event_id, empire_id));
create table if not exists public.v2_periodic_defs (code text primary key, kind text not null check (kind in ('daily','weekly')), metric text not null, gte numeric not null, name_ar text not null, name_en text not null, reward jsonb not null, enabled boolean not null default true);
create table if not exists public.v2_periodic_claims (empire_id uuid references public.empires(id) on delete cascade, code text references public.v2_periodic_defs(code), period_key text not null, at timestamptz not null default now(), primary key (empire_id, code, period_key));
alter table public.v2_events enable row level security; alter table public.v2_event_claims enable row level security; alter table public.v2_periodic_defs enable row level security; alter table public.v2_periodic_claims enable row level security;
create policy v2_ev_read on public.v2_events for select to authenticated using (state = 'published');
create policy v2_evc_read on public.v2_event_claims for select to authenticated using (empire_id = v2_my_empire());
create policy v2_pd_read on public.v2_periodic_defs for select to authenticated using (enabled);
create policy v2_pc_read on public.v2_periodic_claims for select to authenticated using (empire_id = v2_my_empire());
grant select on public.v2_events, public.v2_event_claims, public.v2_periodic_defs, public.v2_periodic_claims to authenticated;
revoke insert, update, delete on public.v2_events, public.v2_event_claims, public.v2_periodic_defs, public.v2_periodic_claims from anon, authenticated;
insert into public.v2_periodic_defs values
 ('d_build','daily','buildings_total',1,'ابنِ أو طوّر منشأة','Build or upgrade once','{"gold":3000,"speedup_min":10}',true),
 ('d_train','daily','troops_trained',10,'درّب 10 جنود','Train 10 troops','{"gold":2000,"iron":500}',true),
 ('d_trade','daily','trades',1,'أتمم صفقة تجارية','Complete a trade','{"gold":2500,"speedup_min":10}',true),
 ('w_battles','weekly','battles',3,'خض 3 معارك','Fight 3 battles','{"gold":15000,"gems":10}',true),
 ('w_aid','weekly','aid',2,'ساعد حليفًا مرتين','Aid allies twice','{"gold":10000,"wood":5000}',true) on conflict do nothing;

-- مقاييس متراكمة/زمنية (since)
create or replace function public.v2_metric(p_empire uuid, p_metric text, p_since timestamptz) returns numeric language sql stable security definer set search_path = public as $$
  select case p_metric
    when 'buildings_total' then (select count(*) from build_queue where empire_id = p_empire and state = 'done' and completed_at >= p_since)
    when 'troops_trained' then (select coalesce(sum(n),0) from v2_train_queue where empire_id = p_empire and ends_at >= p_since and ends_at <= now())
    when 'trades' then (select count(*) from v2_trade_offers where (seller = p_empire or buyer = p_empire) and status = 'sold' and closed_at >= p_since)
    when 'battles' then (select count(*) from v2_battles where (attacker = p_empire or defender = p_empire) and at >= p_since)
    when 'battles_won' then (select count(*) from v2_battles where attacker = p_empire and win and at >= p_since)
    when 'aid' then (select count(*) from v2_aid_log where from_empire = p_empire and at >= p_since)
    when 'in_alliance' then (select count(*) from v2_alliance_members where empire_id = p_empire)
    else 0 end $$;
revoke all on function public.v2_metric(uuid, text, timestamptz) from public, anon, authenticated;

create or replace function public.v2_quest_met(p_empire uuid, p_cond jsonb) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare c jsonb; ok boolean := true; s empire_state;
begin
  select * into s from empire_state where empire_id = p_empire;
  for c in select * from jsonb_array_elements(p_cond -> 'all') loop
    case c ->> 'type'
      when 'hq_level' then ok := ok and s.hq_level >= (c ->> 'gte')::int;
      when 'producer' then ok := ok and (select count(*) from buildings b join building_defs d on d.code = b.code
                                         where b.empire_id = p_empire and b.level >= 1 and d.kind = 'producer') >= (c ->> 'gte')::int;
      when 'direction' then ok := ok and s.direction is not null;
      when 'metric' then ok := ok and v2_metric(p_empire, c ->> 'metric', '-infinity') >= (c ->> 'gte')::numeric;
      else ok := false;
    end case;
  end loop;
  return ok;
end $$;
revoke all on function public.v2_quest_met(uuid, jsonb) from public, anon, authenticated;
insert into public.v2_quest_defs (code, ord, kind, name_ar, name_en, desc_ar, desc_en, cond, reward) values
 ('ach_first_ally',100,'achievement','عضو تحالف','Alliance member','انضم إلى تحالف.','Join an alliance.','{"all":[{"type":"metric","metric":"in_alliance","gte":1}]}','{"gold":5000,"gems":15}'),
 ('ach_first_win',101,'achievement','أول انتصار','First victory','انتصر في معركة.','Win a battle.','{"all":[{"type":"metric","metric":"battles_won","gte":1}]}','{"gold":8000,"iron":2000,"gems":25}'),
 ('ach_trader',102,'achievement','تاجر','Trader','أتمم 5 صفقات.','Complete 5 trades.','{"all":[{"type":"metric","metric":"trades","gte":5}]}','{"gold":10000,"gems":20}'),
 ('ach_hq8',103,'achievement','قصر مستوى 8','Palace level 8','ارفع القصر للمستوى 8.','Reach palace level 8.','{"all":[{"type":"hq_level","gte":8}]}','{"gold":20000,"gems":50}') on conflict (code) do nothing;

create or replace function public.v2_period_key(p_kind text) returns text language sql stable as $$ select case p_kind when 'daily' then to_char(now() at time zone 'UTC','YYYY-MM-DD') else to_char(now() at time zone 'UTC','IYYY-"W"IW') end $$;
create or replace function public.v2_period_start(p_kind text) returns timestamptz language sql stable as $$ select case p_kind when 'daily' then date_trunc('day', now() at time zone 'UTC') at time zone 'UTC' else date_trunc('week', now() at time zone 'UTC') at time zone 'UTC' end $$;

create or replace function public.v2_periodic_claim(p_code text) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); d v2_periodic_defs; pk text; k text; v numeric; cap numeric;
begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  select * into d from v2_periodic_defs where code = p_code and enabled; if not found then raise exception 'QUEST_NOT_FOUND'; end if;
  pk := v2_period_key(d.kind);
  if exists (select 1 from v2_periodic_claims where empire_id = eid and code = p_code and period_key = pk) then raise exception 'ALREADY_CLAIMED'; end if;
  if v2_metric(eid, d.metric, v2_period_start(d.kind)) < d.gte then raise exception 'QUEST_NOT_MET'; end if;
  insert into v2_periodic_claims (empire_id, code, period_key) values (eid, p_code, pk);
  for k, v in select key, value::numeric from jsonb_each_text(d.reward) loop
    cap := v2_cap(eid, k);
    update empire_resources set amount = case when cap is null then amount + v else greatest(amount, least(cap, amount + v)) end where empire_id = eid and res_code = k;
  end loop;
  return jsonb_build_object('ok', true, 'reward', d.reward); end $$;

create or replace function public.v2_event_join(p_id bigint) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); e v2_events; begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  select * into e from v2_events where id = p_id and state = 'published' and now() between starts_at and ends_at and (server_id is null or server_id = (select server_id from empires where id = eid));
  if not found then raise exception 'EVENT_NOT_ACTIVE'; end if;
  if exists (select 1 from v2_event_claims where event_id = p_id and empire_id = eid) then raise exception 'ALREADY_CLAIMED'; end if;
  insert into v2_event_claims (event_id, empire_id) values (p_id, eid);
  if e.mod_target is not null and e.mod_value > 0 then insert into v2_effect_instances (empire_id, target, value, expires_at) values (eid, e.mod_target, e.mod_value, e.ends_at); end if;
  return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_season_info() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare sv timestamptz; d int; sd int := v2_num('v2.season_days',90)::int; td int := v2_num('v2.server_days',365)::int;
begin
  select s.created_at into sv from servers s join empires e on e.server_id = s.id where e.id = v2_my_empire();
  if sv is null then raise exception 'NO_EMPIRE'; end if; d := greatest(0, floor(extract(epoch from (now() - sv)) / 86400))::int;
  return jsonb_build_object('day', d, 'season', d / sd + 1, 'season_day', d % sd + 1, 'season_days', sd, 'server_days', td, 'days_left', greatest(0, td - d), 'ending', d >= td - 14); end $$;

create or replace function public.v2_checkin() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); s empire_state; away numeric; reward jsonb := null; begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  select * into s from empire_state where empire_id = eid for update;
  away := case when s.last_seen_at is null then 0 else extract(epoch from (now() - s.last_seen_at)) / 3600 end;
  if away >= v2_num('v2.return_hours', 24) and (s.return_claimed_at is null or s.return_claimed_at < now() - make_interval(days => v2_num('v2.return_cooldown_days', 7)::int)) then
    reward := jsonb_build_object('gold', 3000, 'speedup_min', 60);
    update empire_resources set amount = least(v2_cap(eid, 'gold'), amount + 3000) where empire_id = eid and res_code = 'gold';
    update empire_resources set amount = amount + 60 where empire_id = eid and res_code = 'speedup_min';
    update empire_state set return_claimed_at = now() where empire_id = eid;
  end if;
  update empire_state set last_seen_at = now() where empire_id = eid;
  return jsonb_build_object('away_h', round(away), 'reward', reward); end $$;

create or replace function public.v2_world_hub() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid; begin
  if eid is null then raise exception 'NO_EMPIRE'; end if; select server_id into sv from empires where id = eid;
  return jsonb_build_object('season', v2_season_info(),
   'events', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'title_ar', e.title_ar, 'title_en', e.title_en, 'desc_ar', e.desc_ar, 'desc_en', e.desc_en, 'ends_at', e.ends_at, 'mod_target', e.mod_target, 'mod_value', e.mod_value,
      'joined', exists (select 1 from v2_event_claims c where c.event_id = e.id and c.empire_id = eid)) order by e.ends_at) from v2_events e where e.state = 'published' and now() between e.starts_at and e.ends_at and (e.server_id is null or e.server_id = sv)), '[]'),
   'periodic', coalesce((select jsonb_agg(jsonb_build_object('code', d.code, 'kind', d.kind, 'name_ar', d.name_ar, 'name_en', d.name_en, 'gte', d.gte, 'cur', v2_metric(eid, d.metric, v2_period_start(d.kind)), 'reward', d.reward,
      'claimed', exists (select 1 from v2_periodic_claims c where c.empire_id = eid and c.code = d.code and c.period_key = v2_period_key(d.kind))) order by d.kind, d.code) from v2_periodic_defs d where d.enabled), '[]'),
   'news', coalesce((select jsonb_agg(x order by (x->>'at') desc) from (
      select jsonb_build_object('at', b.at, 'kind', 'battle', 'a', ea.name, 'd', ed.name, 'win', b.win) x from v2_battles b join empires ea on ea.id = b.attacker join empires ed on ed.id = b.defender where b.server_id = sv order by b.at desc limit 8) q1), '[]'),
   'alliances_new', coalesce((select jsonb_agg(jsonb_build_object('name', a.name, 'tag', a.tag, 'at', a.created_at) order by a.created_at desc) from (select * from v2_alliances where server_id = sv order by created_at desc limit 5) a), '[]')); end $$;

revoke all on function public.v2_periodic_claim(text), public.v2_event_join(bigint), public.v2_season_info(), public.v2_checkin(), public.v2_world_hub(), public.v2_period_key(text), public.v2_period_start(text) from public, anon;
grant execute on function public.v2_periodic_claim(text), public.v2_event_join(bigint), public.v2_season_info(), public.v2_checkin(), public.v2_world_hub() to authenticated;
commit;
