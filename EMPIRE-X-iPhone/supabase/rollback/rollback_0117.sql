-- تراجع 0117: يعيد v2_attack (0116) وv2_military_settle (0105) وغلاف v2_settle_at (0114) ويحذف المعنويات والتعهدات. تُعاد قوات التعهد الجارية إلى أصحابها أولًا.
begin;
insert into public.v2_troops (empire_id, code, n) select j.ally, t.key, t.value::numeric from public.v2_joint j, jsonb_each_text(j.troops) t on conflict (empire_id, code) do update set n = public.v2_troops.n + excluded.n;
create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void language plpgsql security definer set search_path = public as $$
begin perform v2_settle_core(p_empire, p_now); perform v2_ind_settle(p_empire); end $$;
create or replace function public.v2_military_settle(p_empire uuid) returns void language plpgsql security definer set search_path = public as $$
declare q record; begin
  for q in select * from v2_train_queue where empire_id = p_empire and not done and ends_at <= now() order by id for update loop
    insert into v2_troops (empire_id, code, n) values (p_empire, q.code, q.n) on conflict (empire_id, code) do update set n = v2_troops.n + q.n;
    update v2_train_queue set done = true where id = q.id;
  end loop; end $$;
revoke all on function public.v2_military_settle(uuid) from public, anon, authenticated;

create or replace function public.v2_train(p_code text, p_n int, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); d v2_troop_defs; bl int; out jsonb; k text; v numeric; secs numeric; qn bigint;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  select response into out from v2_idem where user_id = uid and fn = 'train' and key = p_idem; if found then return out; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select * into d from v2_troop_defs where code = p_code; if not found then raise exception 'UNKNOWN_UNIT'; end if;
  if p_n is null or p_n < 1 or p_n > v2_num('v2.max_train_batch', 1000) then raise exception 'COUNT_INVALID'; end if;
  perform v2_settle_at(eid, now()); perform v2_military_settle(eid);
  select level into bl from buildings where empire_id = eid and code = 'barracks';
  if coalesce(bl,0) < d.unlock_barracks then raise exception 'BARRACKS_LEVEL'; end if;
  select coalesce(sum(n),0) into qn from v2_train_queue where empire_id = eid and not done; if qn + p_n > 5000 then raise exception 'QUEUE_FULL'; end if;
  for k, v in select key, value::numeric from jsonb_each_text(d.cost) loop
    if (select amount from empire_resources where empire_id = eid and res_code = k) < v * p_n then raise exception 'INSUFFICIENT_RESOURCES'; end if;
  end loop;
  for k, v in select key, value::numeric from jsonb_each_text(d.cost) loop update empire_resources set amount = amount - v * p_n where empire_id = eid and res_code = k; end loop;
  secs := d.train_s * p_n / (1 + 0.1 * bl);
  insert into v2_train_queue (empire_id, code, n, ends_at) values (eid, p_code, p_n, greatest(now(), coalesce((select max(ends_at) from v2_train_queue where empire_id = eid and not done), now())) + make_interval(secs => secs));
  out := jsonb_build_object('ok', true, 'code', p_code, 'n', p_n, 'secs', secs);
  insert into v2_idem values (uid, 'train', p_idem, out); return out;
end $$;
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
  ap := ap * (1 + 0.05 * coalesce(bl,0)) * v2_mil_mult(eid);
  ap := ap - coalesce((select sum((p_troops->>t.code)::numeric * t.atk) from v2_troop_defs t where t.air and p_troops ? t.code),0) * least(0.5, 0.05 * v2_fort_lvl(p_target,'aadef'));
  select hq_level into hq from empire_state where empire_id = p_target;
  select coalesce(sum(t.n * f.def),0) into dp from v2_troops t join v2_troop_defs f on f.code = t.code where t.empire_id = p_target;
  dp := (dp * (1 + 0.03 * hq) + 1500 * hq) * v2_mil_mult(p_target) * (1 + 0.04 * v2_fort_lvl(p_target,'wall') + 0.03 * v2_fort_lvl(p_target,'tower'));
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
update public.v2_troop_defs set atk = 40, def = 14 where code = 'fighter'; update public.v2_troop_defs set atk = 34, def = 30 where code = 'destroyer';
drop function if exists public.v2_army_state(), public.v2_joint_withdraw(uuid,text), public.v2_joint_pledge(uuid,jsonb,text), public.v2_mil_upkeep(uuid), public.v2_morale_add(uuid,numeric), public.v2_morale_f(uuid);
drop table if exists public.v2_joint, public.v2_morale;
delete from public.game_settings where key in ('v2.upkeep_gold_h','v2.upkeep_fuel_h','v2.sortie_fuel','v2.joint_hours','v2.morale_base');
revoke all on function public.v2_settle_at(uuid, timestamptz) from public, anon, authenticated;
commit;
