-- rollback 0106: يعيد v2_attack من 0105 ويحذف نظام التحالفات/التجارة (جداول جديدة فقط)
begin;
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
drop function if exists public.v2_ally_create(text,text), public.v2_ally_join(uuid), public.v2_ally_leave(), public.v2_ally_info(), public.v2_ally_say(text), public.v2_treaty_propose(uuid), public.v2_treaty_respond(bigint,boolean), public.v2_aid_send(uuid,text,bigint), public.v2_trade_post(text,bigint,bigint), public.v2_trade_buy(bigint), public.v2_trade_cancel(bigint), public.v2_allied(uuid,uuid) cascade;
drop table if exists public.v2_aid_log, public.v2_trade_offers, public.v2_treaties, public.v2_alliance_chat, public.v2_alliance_members, public.v2_alliances cascade;
drop function if exists public.v2_my_ally();
delete from public.game_settings where key in ('v2.aid_daily_pct','v2.trade_daily_max','v2.trade_price_lo','v2.trade_price_hi','v2.ally_max_members','v2.nap_hours');
commit;
