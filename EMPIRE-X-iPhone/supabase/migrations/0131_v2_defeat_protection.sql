-- 0131: حماية اللاعبين بعد الهزائم — (1) 20% من كل مورد محمية من النهب، (2) درع متدرج بعد الهزائم المتكررة خلال 48 س
-- (12 س × عدد الهزائم، حد 4)، يُلغى إن هاجم المدافع نفسه بعد آخر هزيمة، (3) نسبة النهب تُقسم على (1+عدد الهزائم الأخيرة)،
-- (4) مطابقة: يُمنع الهجوم على هدف قوته < 50% من المهاجم، (5) الهزائم من حسابات تشارك جهازًا مع المدافع لا تُحتسب (منع استغلال الحسابات المتعددة).
-- حماية المبتدئين/المنضمين متأخرًا قائمة (v2_is_protected). لا تغيير للتبريد ولا سقف النهب اليومي.
begin;
insert into public.game_settings (key,value) values ('v2.protect_pct','0.20'),('v2.shield_h_per_defeat','12'),('v2.defeat_window_h','48'),('v2.match_min_ratio','0.5') on conflict (key) do nothing;
create or replace function public.v2_same_device(a uuid, b uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from empires ea join empires eb on eb.id = b join v2_devices da on da.user_id = ea.user_id join v2_devices db on db.user_id = eb.user_id and db.fp_hash = da.fp_hash where ea.id = a) $$;
create or replace function public.v2_defeat_count(p_emp uuid) returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from v2_battles b where b.defender = p_emp and b.win and b.at > now() - make_interval(hours => v2_num('v2.defeat_window_h', 48)::int) and not v2_same_device(b.attacker, p_emp) $$;
create or replace function public.v2_defeat_shield(p_emp uuid) returns timestamptz language plpgsql stable security definer set search_path = public as $$
declare n int; last timestamptz;
begin
  select count(*), max(b.at) into n, last from v2_battles b where b.defender = p_emp and b.win and b.at > now() - make_interval(hours => v2_num('v2.defeat_window_h', 48)::int) and not v2_same_device(b.attacker, p_emp);
  if n = 0 then return null; end if;
  if exists (select 1 from v2_battles b where b.attacker = p_emp and b.at > last) then return null; end if;
  return last + make_interval(hours => (v2_num('v2.shield_h_per_defeat', 12) * least(n, 4))::int);
end $$;
create or replace function public.v2_protection_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); s empire_state; sh timestamptz; n int;
begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  select * into s from empire_state where empire_id = eid; sh := v2_defeat_shield(eid); n := v2_defeat_count(eid);
  return jsonb_build_object('newbie', jsonb_build_object('state', s.protection_state, 'ends_at', s.protection_ends_at, 'reason', s.protection_ended_reason),
    'shield_until', case when sh > now() then sh end, 'recent_defeats', n, 'protected_pct', v2_num('v2.protect_pct', 0.20),
    'loot_pct_next', round(v2_num('v2.loot_pct', 0.10) / (1 + n), 4), 'window_h', v2_num('v2.defeat_window_h', 48));
end $$;
create or replace function public.v2_attack(p_target uuid, p_troops jsonb, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); out jsonb; sv uuid; tsv uuid; k text; v numeric; have bigint; ap numeric := 0; dp numeric := 0; cap numeric := 0; r numeric;
  win boolean; loot jsonb := '{}'; aloss jsonb := '{}'; dloss jsonb := '{}'; lp numeric; looted24 numeric; amt_before numeric; bl int; hq int; d record; lf numeric; take numeric; bid bigint; res text; amt numeric; sp numeric := 0; pr record; fuelneed numeric := 0;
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
  if v2_defeat_shield(p_target) > now() then raise exception 'TARGET_SHIELDED'; end if;
  if p_troops is null or jsonb_typeof(p_troops) <> 'object' or p_troops = '{}'::jsonb then raise exception 'NO_TROOPS'; end if;
  select level into bl from buildings where empire_id = eid and code = 'barracks';
  for k, v in select key, value::numeric from jsonb_each_text(p_troops) loop
    if v < 1 or v <> trunc(v) then raise exception 'COUNT_INVALID'; end if;
    select n into have from v2_troops where empire_id = eid and code = k; if coalesce(have,0) < v then raise exception 'NOT_ENOUGH_TROOPS'; end if;
    select * into d from v2_troop_defs where code = k; ap := ap + v * d.atk; cap := cap + v * d.carry;
    if d.air or d.code = 'destroyer' then fuelneed := fuelneed + v * v2_num('v2.sortie_fuel', 5); end if;
  end loop;
  if fuelneed > 0 then
    if (select amount from empire_resources where empire_id = eid and res_code = 'fuel') < fuelneed then raise exception 'NO_FUEL'; end if;
    update empire_resources set amount = amount - fuelneed where empire_id = eid and res_code = 'fuel';
  end if;
  -- عمليات مشتركة: قوات الحلفاء المتعهَّدة لهذا المهاجم تضيف نصف قوتها
  for pr in select * from v2_joint where host = eid and expires_at > now() and v2_allied(ally, eid) loop
    for k, v in select key, value::numeric from jsonb_each_text(pr.troops) loop
      select * into d from v2_troop_defs where code = k; sp := sp + v * d.atk * 0.5 * v2_mil_mult(pr.ally);
    end loop;
  end loop;
  ap := ap - coalesce((select sum((p_troops->>t.code)::numeric * t.atk) from v2_troop_defs t where t.air and p_troops ? t.code),0) * least(0.5, 0.05 * v2_fort_lvl(p_target,'aadef'));
  ap := (ap * (1 + 0.05 * coalesce(bl,0)) * v2_mil_mult(eid) + sp) * v2_morale_f(eid);
  select hq_level into hq from empire_state where empire_id = p_target;
  select coalesce(sum(t.n * f.def),0) into dp from v2_troops t join v2_troop_defs f on f.code = t.code where t.empire_id = p_target;
  dp := (dp * (1 + 0.03 * hq) + 1500 * hq) * v2_mil_mult(p_target) * v2_morale_f(p_target) * (1 + 0.04 * v2_fort_lvl(p_target,'wall') + 0.03 * v2_fort_lvl(p_target,'tower'));
  if dp < ap * v2_num('v2.match_min_ratio', 0.5) then raise exception 'TARGET_TOO_WEAK'; end if;
  r := 0.9 + random() * 0.2; win := ap * r > dp;
  -- خسائر
  lf := case when win then least(0.30, 0.10 + 0.20 * dp / greatest(ap,1)) else 0.50 end;
  for k, v in select key, value::numeric from jsonb_each_text(p_troops) loop
    aloss := aloss || jsonb_build_object(k, ceil(v * lf)); update v2_troops set n = n - ceil(v * lf) where empire_id = eid and code = k;
  end loop;
  for pr in select * from v2_joint where host = eid and expires_at > now() and v2_allied(ally, eid) loop
    for k, v in select key, value::numeric from jsonb_each_text(pr.troops) loop
      insert into v2_troops (empire_id, code, n) values (pr.ally, k, greatest(0, v - ceil(v * (case when win then least(0.30, 0.10 + 0.20 * dp / greatest(ap,1)) else 0.50 end)))) on conflict (empire_id, code) do update set n = v2_troops.n + excluded.n;
    end loop;
    delete from v2_joint where host = pr.host and ally = pr.ally;
  end loop;
  perform v2_morale_add(eid, case when win then 5 else -12 end); perform v2_morale_add(p_target, case when win then -8 else 3 end);
  lf := case when win then 0.35 else 0.08 end;
  for d in select * from v2_troops where empire_id = p_target and n > 0 loop
    dloss := dloss || jsonb_build_object(d.code, floor(d.n * lf)); update v2_troops set n = n - floor(d.n * lf) where empire_id = p_target and code = d.code;
  end loop;
  -- غنائم: فقط عند الفوز، ولا غنائم من هدف أضعف من 25% (منع مزارع الضعفاء)، بسقف حمولة الجنود الباقين
  if win and dp >= ap * v2_num('v2.loot_min_ratio', 0.25) then
    lp := v2_num('v2.loot_pct', 0.10) / (1 + v2_defeat_count(p_target)); take := cap;
    foreach res in array array['gold','food','wood','stone','iron'] loop
      select amount into amt from empire_resources where empire_id = p_target and res_code = res; amt_before := amt;
      amt := least(floor(amt * (1 - v2_num('v2.protect_pct', 0.20)) * lp), take / 5);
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
  out := jsonb_build_object('battle_id', bid, 'win', win, 'att_power', round(ap), 'def_power', round(dp), 'loot', loot, 'att_loss', aloss, 'def_loss', dloss, 'allied_power', round(sp), 'fuel_used', fuelneed);
  insert into v2_idem values (uid, 'attack', p_idem, out); return out;
end $$;

revoke all on function public.v2_same_device(uuid,uuid), public.v2_defeat_count(uuid), public.v2_defeat_shield(uuid) from public, anon, authenticated;
revoke all on function public.v2_protection_state() from public, anon; grant execute on function public.v2_protection_state() to authenticated;
revoke all on function public.v2_attack(uuid,jsonb,text) from public, anon; grant execute on function public.v2_attack(uuid,jsonb,text) to authenticated;
commit;
