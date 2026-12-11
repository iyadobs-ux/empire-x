-- 0110: سقف النهب اليومي لكل مدافع (قيمة 0.30 تجريبية، تُضبط من اللوحة 0.05–1) + تسريع v2_suggest_cells (عيّنة مرشحين بدل مسح تربيعي) + فهارس.
begin;
insert into public.game_settings (key,value) values ('v2.loot_cap_pct','0.30') on conflict (key) do nothing;
create or replace function public.v2_attack(p_target uuid, p_troops jsonb, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); out jsonb; sv uuid; tsv uuid; k text; v numeric; have bigint; ap numeric := 0; dp numeric := 0; cap numeric := 0; r numeric;
  win boolean; loot jsonb := '{}'; aloss jsonb := '{}'; dloss jsonb := '{}'; lp numeric; looted24 numeric; amt_before numeric; bl int; hq int; d record; lf numeric; take numeric; bid bigint; res text; amt numeric;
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
      select amount into amt from empire_resources where empire_id = p_target and res_code = res; amt_before := amt;
      amt := least(floor(amt * lp), take / 5);
      -- سقف النهب اليومي: إجمالي ما نُهب من المدافع خلال 24س (من كل المهاجمين/التحالفات) لا يتجاوز نسبة من مخزونه قبل الهجمات
      looted24 := coalesce((select sum((b.loot->>res)::numeric) from v2_battles b where b.defender = p_target and b.win and b.at > now() - interval '24 hours'), 0);
      amt := least(amt, greatest(0, floor((amt_before + looted24) * v2_num('v2.loot_cap_pct', 0.30)) - looted24));
      if amt > 0 then
        update empire_resources set amount = amount - amt where empire_id = p_target and res_code = res;
        update empire_resources set amount = least(v2_cap(eid, res), amount + amt) where empire_id = eid and res_code = res;
        loot := loot || jsonb_build_object(res, amt); end if;
    end loop;
  end if;
  insert into v2_battles (server_id, attacker, defender, att_power, def_power, win, loot, att_loss, def_loss) values (sv, eid, p_target, round(ap), round(dp), win, loot, aloss, dloss) returning id into bid;
  out := jsonb_build_object('battle_id', bid, 'win', win, 'att_power', round(ap), 'def_power', round(dp), 'loot', loot, 'att_loss', aloss, 'def_loss', dloss);
  insert into v2_idem values (uid, 'attack', p_idem, out); return out;
end $$;
create or replace function public.v2_admin_setting_set(p_key text, p_value numeric, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; old jsonb; lo numeric; hi numeric; begin
  m := _admin_require('economy.settings'); perform _admin_reason(p_reason);
  if p_key not in ('v2.season_days','v2.protection_max_days','v2.protection_hard_days','v2.attack_cooldown_min','v2.loot_cap_pct','v2.loot_pct','v2.aid_daily_pct','v2.trade_daily_max','v2.spend_cap_sar_daily','v2.vip_prod_bonus','v2.royal_prod_bonus','v2.royal_tax_bonus','v2.terrain_bonus','v2.terrain_match_bonus','v2.style_econ_tax','v2.style_ind_prod','v2.style_mil_iron') then raise exception 'KEY_NOT_ALLOWED'; end if;
  lo := 0; hi := case when p_key in ('v2.season_days','v2.protection_max_days','v2.protection_hard_days') then 365 when p_key = 'v2.spend_cap_sar_daily' then 5000 when p_key in ('v2.attack_cooldown_min','v2.trade_daily_max') then 1440 when p_key = 'v2.loot_cap_pct' then 1 else 0.5 end;
  if p_key = 'v2.season_days' then lo := 7; end if; if p_key = 'v2.loot_cap_pct' then lo := 0.05; end if;
  if p_value < lo or p_value > hi then raise exception 'VALUE_OUT_OF_RANGE'; end if;
  select value into old from game_settings where key = p_key;
  insert into game_settings (key, value) values (p_key, to_jsonb(p_value)) on conflict (key) do update set value = excluded.value;
  perform _admin_audit('v2.setting.set', 'setting', p_key, to_jsonb(old), to_jsonb(p_value), p_reason); return jsonb_build_object('ok', true); end $$;
create or replace function public.v2_suggest_cells(p_server uuid, p_limit int default 5) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); mind int := v2_num('v2.min_empire_dist', 4)::int; secs int := v2_num('v2.reserve_seconds', 120)::int; res jsonb := '[]'; samp int;
begin
  if uid is null then raise exception 'AUTH_REQUIRED'; end if;
  if exists (select 1 from empires where user_id = uid and server_id = p_server) then raise exception 'ALREADY_FOUNDED'; end if;
  update land_cells set reserved_by = null, reserved_until = null where server_id = p_server and reserved_by = uid;
  -- مرور أول بعيّنة صغيرة (سريع)، ثم مرور كامل إن لم تُوجد نتيجة (خريطة شبه ممتلئة)
  foreach samp in array array[48, 1000000] loop
  with owned as materialized (select q, r from land_cells where server_id = p_server and owner_empire_id is not null),
  rescells as materialized (select q, r from land_cells where server_id = p_server and resource_type is not null and owner_empire_id is null),
  cand as materialized (
    select c.id, c.q, c.r from land_cells c
    where c.server_id = p_server and c.owner_empire_id is null and c.terrain <> 'water' and (c.reserved_until is null or c.reserved_until < now())
      and not exists (select 1 from owned o where greatest(abs(o.q - c.q), abs(o.r - c.r), abs((o.q + o.r) - (c.q + c.r))) < mind)
    order by random() limit samp),
  good as (select cd.id from cand cd where (select count(*) from rescells n where greatest(abs(n.q - cd.q), abs(n.r - cd.r), abs((n.q + n.r) - (cd.q + cd.r))) <= 3) >= 2),
  pick as (select c.id from land_cells c join good g on g.id = c.id order by random() limit greatest(1, least(p_limit, 8)) for update of c skip locked),
  upd as (update land_cells c set reserved_by = uid, reserved_until = now() + make_interval(secs => secs) from pick where c.id = pick.id returning c.id, c.q, c.r, c.terrain, c.resource_type)
  select coalesce(jsonb_agg(jsonb_build_object('cell_id', id, 'q', q, 'r', r, 'terrain', terrain, 'resource', resource_type)), '[]') into res from upd;
  exit when jsonb_array_length(res) > 0;
  end loop;
  return res;
end $$;
create index if not exists land_cells_server_owner_idx on public.land_cells (server_id) where owner_empire_id is not null;
create index if not exists land_cells_server_res_idx on public.land_cells (server_id) where resource_type is not null and owner_empire_id is null;
commit;
