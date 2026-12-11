-- 0106: تحالفات ودبلوماسية وتجارة وشات تحالف (v2، خادمية). قيم اختبارية.
begin;
insert into public.game_settings (key,value) values ('v2.aid_daily_pct','0.20'),('v2.trade_daily_max','20'),('v2.trade_price_lo','0.5'),('v2.trade_price_hi','2'),('v2.ally_max_members','30'),('v2.nap_hours','72') on conflict (key) do nothing;
create table if not exists public.v2_alliances (id uuid primary key default gen_random_uuid(), server_id uuid not null, name text not null check (char_length(name) between 3 and 24), tag text not null check (char_length(tag) between 2 and 5),
  owner_empire uuid not null references public.empires(id), created_at timestamptz not null default now(), unique (server_id, name), unique (server_id, tag));
create table if not exists public.v2_alliance_members (empire_id uuid primary key references public.empires(id) on delete cascade, alliance_id uuid not null references public.v2_alliances(id) on delete cascade, role text not null default 'member' check (role in ('leader','officer','member')), joined_at timestamptz not null default now());
create table if not exists public.v2_alliance_chat (id bigserial primary key, alliance_id uuid not null references public.v2_alliances(id) on delete cascade, empire_id uuid not null references public.empires(id), body text not null check (char_length(body) between 1 and 300), at timestamptz not null default now());
create table if not exists public.v2_treaties (id bigserial primary key, a uuid not null references public.empires(id), b uuid not null references public.empires(id), kind text not null check (kind in ('nap')), status text not null default 'pending' check (status in ('pending','active','declined','expired')), created_at timestamptz not null default now(), ends_at timestamptz, check (a<>b));
create table if not exists public.v2_trade_offers (id bigserial primary key, server_id uuid not null, seller uuid not null references public.empires(id), res text not null check (res in ('food','wood','stone','iron')), n bigint not null check (n>0), price_gold bigint not null check (price_gold>0), status text not null default 'open' check (status in ('open','sold','cancelled')), buyer uuid references public.empires(id), created_at timestamptz not null default now(), closed_at timestamptz);
create table if not exists public.v2_aid_log (id bigserial primary key, from_empire uuid not null, to_empire uuid not null, res text not null, n bigint not null, at timestamptz not null default now());
alter table public.v2_alliances enable row level security; alter table public.v2_alliance_members enable row level security; alter table public.v2_alliance_chat enable row level security; alter table public.v2_treaties enable row level security; alter table public.v2_trade_offers enable row level security; alter table public.v2_aid_log enable row level security;
create or replace function public.v2_my_ally() returns uuid language sql stable security definer set search_path = public as $$ select alliance_id from v2_alliance_members where empire_id = v2_my_empire() $$;
create policy v2_all_read on public.v2_alliances for select to authenticated using (server_id = (select server_id from empires where id = v2_my_empire()));
create policy v2_allm_read on public.v2_alliance_members for select to authenticated using (alliance_id = v2_my_ally() or empire_id = v2_my_empire());
create policy v2_allc_read on public.v2_alliance_chat for select to authenticated using (alliance_id = v2_my_ally());
create policy v2_tre_read on public.v2_treaties for select to authenticated using (a = v2_my_empire() or b = v2_my_empire());
create policy v2_trd_read on public.v2_trade_offers for select to authenticated using (server_id = (select server_id from empires where id = v2_my_empire()));
create policy v2_aid_read on public.v2_aid_log for select to authenticated using (from_empire = v2_my_empire() or to_empire = v2_my_empire());
grant select on public.v2_alliances, public.v2_alliance_members, public.v2_alliance_chat, public.v2_treaties, public.v2_trade_offers, public.v2_aid_log to authenticated;
revoke insert, update, delete on public.v2_alliances, public.v2_alliance_members, public.v2_alliance_chat, public.v2_treaties, public.v2_trade_offers, public.v2_aid_log from anon, authenticated;

create or replace function public.v2_allied(x uuid, y uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from v2_alliance_members m1 join v2_alliance_members m2 on m1.alliance_id = m2.alliance_id where m1.empire_id = x and m2.empire_id = y)
      or exists (select 1 from v2_treaties t where t.status = 'active' and t.ends_at > now() and ((t.a = x and t.b = y) or (t.a = y and t.b = x))) $$;
revoke all on function public.v2_allied(uuid, uuid) from public, anon, authenticated;

create or replace function public.v2_ally_create(p_name text, p_tag text) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid; aid uuid; begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  if exists (select 1 from v2_alliance_members where empire_id = eid) then raise exception 'ALREADY_IN_ALLIANCE'; end if;
  select server_id into sv from empires where id = eid;
  begin insert into v2_alliances (server_id, name, tag, owner_empire) values (sv, trim(p_name), upper(trim(p_tag)), eid) returning v2_alliances.id into aid;
  exception when unique_violation then raise exception 'NAME_TAKEN'; when check_violation then raise exception 'NAME_INVALID'; end;
  insert into v2_alliance_members values (eid, aid, 'leader'); return jsonb_build_object('id', aid); end $$;

create or replace function public.v2_ally_join(p_alliance uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); a v2_alliances; begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  select * into a from v2_alliances where id = p_alliance and server_id = (select server_id from empires where id = eid); if not found then raise exception 'ALLIANCE_NOT_FOUND'; end if;
  if exists (select 1 from v2_alliance_members where empire_id = eid) then raise exception 'ALREADY_IN_ALLIANCE'; end if;
  if (select count(*) from v2_alliance_members where alliance_id = a.id) >= v2_num('v2.ally_max_members', 30) then raise exception 'ALLIANCE_FULL'; end if;
  insert into v2_alliance_members values (eid, a.id, 'member'); return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_ally_leave() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); m v2_alliance_members; nxt uuid; begin
  select * into m from v2_alliance_members where empire_id = eid; if not found then raise exception 'NOT_IN_ALLIANCE'; end if;
  delete from v2_alliance_members where empire_id = eid;
  if m.role = 'leader' then select empire_id into nxt from v2_alliance_members where alliance_id = m.alliance_id order by (role='officer') desc, joined_at limit 1;
    if nxt is null then delete from v2_alliances where id = m.alliance_id;
    else update v2_alliance_members set role = 'leader' where empire_id = nxt; update v2_alliances set owner_empire = nxt where id = m.alliance_id; end if; end if;
  return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_ally_info() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid; me uuid := v2_my_ally(); begin
  select server_id into sv from empires where id = eid;
  return jsonb_build_object('mine', (select to_jsonb(a) from v2_alliances a where a.id = me),
   'members', coalesce((select jsonb_agg(jsonb_build_object('empire', m.empire_id, 'name', e.name, 'role', m.role, 'power', s.power) order by s.power desc) from v2_alliance_members m join empires e on e.id = m.empire_id join empire_state s on s.empire_id = m.empire_id where m.alliance_id = me), '[]'),
   'open', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'name', a.name, 'tag', a.tag, 'n', (select count(*) from v2_alliance_members m where m.alliance_id = a.id)) order by a.created_at) from v2_alliances a where a.server_id = sv), '[]'),
   'chat', coalesce((select jsonb_agg(x order by x->>'id') from (select jsonb_build_object('id', c.id, 'name', e.name, 'body', c.body, 'at', c.at) x from v2_alliance_chat c join empires e on e.id = c.empire_id where c.alliance_id = me order by c.id desc limit 30) q), '[]'),
   'treaties', coalesce((select jsonb_agg(to_jsonb(t)) from v2_treaties t where (t.a = eid or t.b = eid) and t.status in ('pending','active')), '[]')); end $$;

create or replace function public.v2_ally_say(p_body text) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); me uuid := v2_my_ally(); begin
  if me is null then raise exception 'NOT_IN_ALLIANCE'; end if;
  if (select count(*) from v2_alliance_chat where empire_id = eid and at > now() - interval '10 seconds') >= 6 then raise exception 'RATE_LIMIT'; end if;
  insert into v2_alliance_chat (alliance_id, empire_id, body) values (me, eid, left(trim(p_body), 300)); return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_treaty_propose(p_target uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); begin
  if p_target = eid or not exists (select 1 from empires where id = p_target and server_id = (select server_id from empires where id = eid)) then raise exception 'TARGET_INVALID'; end if;
  if exists (select 1 from v2_treaties where status in ('pending','active') and ((a = eid and b = p_target) or (a = p_target and b = eid))) then raise exception 'TREATY_EXISTS'; end if;
  insert into v2_treaties (a, b, kind) values (eid, p_target, 'nap'); return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_treaty_respond(p_id bigint, p_accept boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); begin
  update v2_treaties set status = case when p_accept then 'active' else 'declined' end, ends_at = case when p_accept then now() + make_interval(hours => v2_num('v2.nap_hours', 72)::int) end
   where id = p_id and b = eid and status = 'pending'; if not found then raise exception 'TREATY_NOT_FOUND'; end if; return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_aid_send(p_to uuid, p_res text, p_n bigint) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); bal numeric; sent numeric; begin
  if p_res not in ('food','wood','stone','iron') or p_n < 1 then raise exception 'COUNT_INVALID'; end if;
  if not exists (select 1 from v2_alliance_members m1 join v2_alliance_members m2 on m1.alliance_id = m2.alliance_id where m1.empire_id = eid and m2.empire_id = p_to) or p_to = eid then raise exception 'NOT_ALLIES'; end if;
  perform v2_settle_at(eid, now()); select amount into bal from empire_resources where empire_id = eid and res_code = p_res for update;
  select coalesce(sum(n),0) into sent from v2_aid_log where from_empire = eid and res = p_res and at > now() - interval '24 hours';
  if sent + p_n > floor((bal + sent) * v2_num('v2.aid_daily_pct', 0.2)) then raise exception 'AID_LIMIT'; end if;
  update empire_resources set amount = amount - p_n where empire_id = eid and res_code = p_res;
  update empire_resources set amount = least(v2_cap(p_to, p_res), amount + p_n) where empire_id = p_to and res_code = p_res;
  insert into v2_aid_log (from_empire, to_empire, res, n) values (eid, p_to, p_res, p_n); return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_trade_post(p_res text, p_n bigint, p_price bigint) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid; ref numeric; bal numeric; oid bigint; begin
  if p_res not in ('food','wood','stone','iron') or p_n < 1 or p_price < 1 then raise exception 'COUNT_INVALID'; end if;
  ref := case p_res when 'food' then 1 when 'wood' then 1.2 when 'stone' then 1.5 else 2 end;
  if p_price < p_n * ref * v2_num('v2.trade_price_lo', 0.5) or p_price > p_n * ref * v2_num('v2.trade_price_hi', 2) then raise exception 'PRICE_OUT_OF_RANGE'; end if;
  if (select count(*) from v2_trade_offers where seller = eid and created_at > now() - interval '24 hours') >= v2_num('v2.trade_daily_max', 20) then raise exception 'TRADE_LIMIT'; end if;
  select server_id into sv from empires where id = eid; perform v2_settle_at(eid, now());
  select amount into bal from empire_resources where empire_id = eid and res_code = p_res for update; if bal < p_n then raise exception 'INSUFFICIENT_RESOURCES'; end if;
  update empire_resources set amount = amount - p_n where empire_id = eid and res_code = p_res;
  insert into v2_trade_offers (server_id, seller, res, n, price_gold) values (sv, eid, p_res, p_n, p_price) returning v2_trade_offers.id into oid; return jsonb_build_object('id', oid); end $$;

create or replace function public.v2_trade_buy(p_id bigint) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); o v2_trade_offers; g numeric; begin
  select * into o from v2_trade_offers where id = p_id and status = 'open' for update; if not found then raise exception 'OFFER_GONE'; end if;
  if o.seller = eid or o.server_id <> (select server_id from empires where id = eid) then raise exception 'TARGET_INVALID'; end if;
  if (select count(*) from v2_trade_offers where buyer = eid and closed_at > now() - interval '24 hours') >= v2_num('v2.trade_daily_max', 20) then raise exception 'TRADE_LIMIT'; end if;
  perform v2_settle_at(eid, now()); select amount into g from empire_resources where empire_id = eid and res_code = 'gold' for update; if g < o.price_gold then raise exception 'INSUFFICIENT_RESOURCES'; end if;
  update empire_resources set amount = amount - o.price_gold where empire_id = eid and res_code = 'gold';
  update empire_resources set amount = least(v2_cap(eid, o.res), amount + o.n) where empire_id = eid and res_code = o.res;
  update empire_resources set amount = least(v2_cap(o.seller, 'gold'), amount + o.price_gold) where empire_id = o.seller and res_code = 'gold';
  update v2_trade_offers set status = 'sold', buyer = eid, closed_at = now() where id = o.id; return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_trade_cancel(p_id bigint) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); o v2_trade_offers; begin
  select * into o from v2_trade_offers where id = p_id and seller = eid and status = 'open' for update; if not found then raise exception 'OFFER_GONE'; end if;
  update empire_resources set amount = least(v2_cap(eid, o.res), amount + o.n) where empire_id = eid and res_code = o.res;
  update v2_trade_offers set status = 'cancelled', closed_at = now() where id = o.id; return jsonb_build_object('ok', true); end $$;

revoke all on function public.v2_ally_create(text,text), public.v2_ally_join(uuid), public.v2_ally_leave(), public.v2_ally_info(), public.v2_ally_say(text), public.v2_treaty_propose(uuid), public.v2_treaty_respond(bigint,boolean), public.v2_aid_send(uuid,text,bigint), public.v2_trade_post(text,bigint,bigint), public.v2_trade_buy(bigint), public.v2_trade_cancel(bigint), public.v2_my_ally() from public, anon;
grant execute on function public.v2_ally_create(text,text), public.v2_ally_join(uuid), public.v2_ally_leave(), public.v2_ally_info(), public.v2_ally_say(text), public.v2_treaty_propose(uuid), public.v2_treaty_respond(bigint,boolean), public.v2_aid_send(uuid,text,bigint), public.v2_trade_post(text,bigint,bigint), public.v2_trade_buy(bigint), public.v2_trade_cancel(bigint), public.v2_my_ally() to authenticated;
create or replace function public.v2_attack(p_target uuid, p_troops jsonb, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); out jsonb; sv uuid; tsv uuid; k text; v numeric; have bigint; ap numeric := 0; dp numeric := 0; cap numeric := 0; r numeric;
  win boolean; loot jsonb := '{}'; aloss jsonb := '{}'; dloss jsonb := '{}'; lp numeric; bl int; hq int; d record; lf numeric; take numeric; bid bigint; res text; amt numeric;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  select response into out from v2_idem where user_id = uid and fn = 'attack' and key = p_idem; if found then return out; end if;
  if p_target = eid then raise exception 'SELF_ATTACK'; end if;
  select server_id into sv from empires where id = eid; select server_id into tsv from empires where id = p_target;
  if tsv is null or tsv <> sv then raise exception 'TARGET_INVALID'; end if;
  perform 1 from empire_state where empire_id in (eid, p_target) order by empire_id for update;
  perform v2_settle_at(eid, now()); perform v2_settle_at(p_target, now()); perform v2_military_settle(eid); perform v2_military_settle(p_target);
  if v2_is_protected(eid) then raise exception 'ATTACKER_PROTECTED'; end if;
  if v2_is_protected(p_target) then raise exception 'TARGET_PROTECTED'; end if;
  if v2_allied(eid, p_target) then raise exception 'ALLIED_TARGET'; end if;
  if exists (select 1 from v2_battles where attacker = eid and defender = p_target and at > now() - make_interval(mins => v2_num('v2.attack_cooldown_min', 60)::int)) then raise exception 'COOLDOWN'; end if;
  if p_troops is null or jsonb_typeof(p_troops) <> 'object' or p_troops = '{}'::jsonb then raise exception 'NO_TROOPS'; end if;
  select level into bl from buildings where empire_id = eid and code = 'barracks';
  for k, v in select key, value::numeric from jsonb_each_text(p_troops) loop
    if v < 1 or v <> trunc(v) then raise exception 'COUNT_INVALID'; end if;
    select n into have from v2_troops where empire_id = eid and code = k; if coalesce(have,0) < v then raise exception 'NOT_ENOUGH_TROOPS'; end if;
    select * into d from v2_troop_defs where code = k; ap := ap + v * d.atk; cap := cap + v * d.carry;
  end loop;
  ap := ap * (1 + 0.05 * coalesce(bl,0));
  select hq_level into hq from empire_state where empire_id = p_target;
  select coalesce(sum(t.n * f.def),0) into dp from v2_troops t join v2_troop_defs f on f.code = t.code where t.empire_id = p_target;
  dp := dp * (1 + 0.03 * hq) + 1500 * hq;
  r := 0.9 + random() * 0.2; win := ap * r > dp;
  -- خسائر
  lf := case when win then least(0.30, 0.10 + 0.20 * dp / greatest(ap,1)) else 0.50 end;
  for k, v in select key, value::numeric from jsonb_each_text(p_troops) loop
    aloss := aloss || jsonb_build_object(k, ceil(v * lf)); update v2_troops set n = n - ceil(v * lf) where empire_id = eid and code = k;
  end loop;
  lf := case when win then 0.35 else 0.08 end;
  for d in select * from v2_troops where empire_id = p_target and n > 0 loop
    dloss := dloss || jsonb_build_object(d.code, floor(d.n * lf)); update v2_troops set n = n - floor(d.n * lf) where empire_id = p_target and code = d.code;
  end loop;
  -- غنائم: فقط عند الفوز، ولا غنائم من هدف أضعف من 25% (منع مزارع الضعفاء)، بسقف حمولة الجنود الباقين
  if win and dp >= ap * v2_num('v2.loot_min_ratio', 0.25) then
    lp := v2_num('v2.loot_pct', 0.10); take := cap;
    foreach res in array array['gold','food','wood','stone','iron'] loop
      select amount into amt from empire_resources where empire_id = p_target and res_code = res;
      amt := least(floor(amt * lp), take / 5); if amt > 0 then
        update empire_resources set amount = amount - amt where empire_id = p_target and res_code = res;
        update empire_resources set amount = least(v2_cap(eid, res), amount + amt) where empire_id = eid and res_code = res;
        loot := loot || jsonb_build_object(res, amt); end if;
    end loop;
  end if;
  insert into v2_battles (server_id, attacker, defender, att_power, def_power, win, loot, att_loss, def_loss) values (sv, eid, p_target, round(ap), round(dp), win, loot, aloss, dloss) returning id into bid;
  out := jsonb_build_object('battle_id', bid, 'win', win, 'att_power', round(ap), 'def_power', round(dp), 'loot', loot, 'att_loss', aloss, 'def_loss', dloss);
  insert into v2_idem values (uid, 'attack', p_idem, out); return out;
end $$;

revoke all on function public.v2_attack(uuid,jsonb,text) from public, anon;
grant execute on function public.v2_attack(uuid,jsonb,text) to authenticated;
commit;
