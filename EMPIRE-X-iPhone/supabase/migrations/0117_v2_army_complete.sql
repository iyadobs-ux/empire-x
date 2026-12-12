-- EMPIRE X 2.0 — 0117: إكمال الجيش — معنويات، رواتب وصيانة مرتبطة بالميزانية والوقود، إمدادات وقود للجو/البحر، عمليات مشتركة مع الحلفاء.
-- لا حذف بيانات لاعبين. التراجع: rollback/rollback_0117.sql
begin;
create table if not exists public.v2_morale (empire_id uuid primary key references public.empires(id) on delete cascade, morale numeric not null default 70 check (morale between 0 and 100), settled_at timestamptz not null default now(), unpaid boolean not null default false);
create table if not exists public.v2_joint (host uuid not null references public.empires(id) on delete cascade, ally uuid not null references public.empires(id) on delete cascade, troops jsonb not null, expires_at timestamptz not null, primary key (host, ally), check (host <> ally));
do $$ declare t text; begin foreach t in array array['v2_morale','v2_joint'] loop
 execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); execute format('grant select on public.%I to authenticated', t); end loop;
 create policy v2_morale_own on public.v2_morale for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_joint_own on public.v2_joint for select to authenticated using (host = public.v2_my_empire() or ally = public.v2_my_empire()); end $$;
update public.v2_troop_defs set atk = 55, def = 20 where code = 'fighter';
update public.v2_troop_defs set atk = 45, def = 40 where code = 'destroyer';
insert into public.game_settings (key,value) values ('v2.upkeep_gold_h','0.15'),('v2.upkeep_fuel_h','0.04'),('v2.sortie_fuel','5'),('v2.joint_hours','6'),('v2.morale_base','70') on conflict (key) do nothing;

create or replace function public.v2_morale_f(p_empire uuid) returns numeric language sql stable security definer set search_path = public as $$
 select 0.7 + 0.3 * coalesce((select morale from v2_morale where empire_id = p_empire), v2_num('v2.morale_base',70)) / 100 $$;
create or replace function public.v2_morale_add(p_empire uuid, p_d numeric) returns void language plpgsql security definer set search_path = public as $$
begin
 insert into v2_morale (empire_id, morale) values (p_empire, least(100, greatest(0, v2_num('v2.morale_base',70) + p_d))) on conflict (empire_id) do update set morale = least(100, greatest(0, v2_morale.morale + p_d));
end $$;

-- رواتب وصيانة القوات: كل ساعة (حتى 12)، تخفضها حصة الدفاع في الميزانية حتى 50%؛ العجز = تراجع معنويات + فرار 2%
create or replace function public.v2_mil_upkeep(p_empire uuid) returns void language plpgsql security definer set search_path = public as $$
declare mo v2_morale; h int; n_all numeric; n_sup numeric; k numeric; g numeric; f numeric; gold numeric; fuel numeric; tgt numeric; s empire_state; i int; paid boolean;
begin
 insert into v2_morale (empire_id) values (p_empire) on conflict do nothing;
 select * into mo from v2_morale where empire_id = p_empire for update;
 h := least(12, floor(extract(epoch from (now() - mo.settled_at)) / 3600)); if h < 1 then return; end if;
 select * into s from empire_state where empire_id = p_empire;
 k := 1 - least(0.5, 0.015 * coalesce((select (bud ->> 'def')::numeric from v2_fin where empire_id = p_empire), 15));
 for i in 1..h loop
  select coalesce(sum(n),0), coalesce(sum(n) filter (where code in (select code from v2_troop_defs where air or code = 'destroyer')),0) into n_all, n_sup from v2_troops where empire_id = p_empire;
  g := n_all * v2_num('v2.upkeep_gold_h',0.15) * k; f := n_sup * v2_num('v2.upkeep_fuel_h',0.04) * k;
  select amount into gold from empire_resources where empire_id = p_empire and res_code = 'gold'; select amount into fuel from empire_resources where empire_id = p_empire and res_code = 'fuel';
  paid := gold >= g and fuel >= f;
  update empire_resources set amount = greatest(0, amount - g) where empire_id = p_empire and res_code = 'gold';
  update empire_resources set amount = greatest(0, amount - f) where empire_id = p_empire and res_code = 'fuel';
  tgt := least(100, 40 + 0.35 * s.satisfaction + 0.25 * s.army_loyalty);
  if paid then mo.morale := mo.morale + least(3, greatest(-3, tgt - mo.morale));
  else mo.morale := greatest(0, mo.morale - 8); update v2_troops set n = n - ceil(n * 0.02) where empire_id = p_empire and n > 0; end if;
  mo.unpaid := not paid;
 end loop;
 update v2_morale set morale = mo.morale, unpaid = mo.unpaid, settled_at = mo.settled_at + make_interval(hours => h) where empire_id = p_empire;
end $$;

create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform v2_settle_core(p_empire, p_now);
  perform v2_ind_settle(p_empire);
  perform v2_mil_upkeep(p_empire);
end $$;

-- إرجاع قوات التعهد المنتهية إلى أصحابها
create or replace function public.v2_military_settle(p_empire uuid) returns void language plpgsql security definer set search_path = public as $$
declare q record; j record; k text; v numeric; begin
  for q in select * from v2_train_queue where empire_id = p_empire and not done and ends_at <= now() order by id for update loop
    insert into v2_troops (empire_id, code, n) values (p_empire, q.code, q.n) on conflict (empire_id, code) do update set n = v2_troops.n + q.n;
    update v2_train_queue set done = true where id = q.id;
  end loop;
  for j in select * from v2_joint where (ally = p_empire or host = p_empire) and expires_at <= now() for update loop
    for k, v in select key, value::numeric from jsonb_each_text(j.troops) loop
      insert into v2_troops (empire_id, code, n) values (j.ally, k, v) on conflict (empire_id, code) do update set n = v2_troops.n + excluded.n;
    end loop;
    delete from v2_joint where host = j.host and ally = j.ally;
  end loop;
end $$;

create or replace function public.v2_joint_pledge(p_host uuid, p_troops jsonb, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; k text; v numeric; have bigint; tot numeric := 0; own numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('joint_pledge', p_idem); if cached is not null then return cached; end if;
  if p_host = eid then raise exception 'SELF_ATTACK'; end if;
  if not v2_allied(eid, p_host) then raise exception 'NOT_ALLIED'; end if;
  perform v2_military_settle(eid);
  if exists (select 1 from v2_joint where host = p_host and ally = eid) then raise exception 'ALREADY_PLEDGED'; end if;
  if p_troops is null or jsonb_typeof(p_troops) <> 'object' or p_troops = '{}'::jsonb then raise exception 'NO_TROOPS'; end if;
  select coalesce(sum(n),0) into own from v2_troops where empire_id = eid;
  for k, v in select key, value::numeric from jsonb_each_text(p_troops) loop
    if v < 1 or v <> trunc(v) then raise exception 'COUNT_INVALID'; end if;
    select n into have from v2_troops where empire_id = eid and code = k; if coalesce(have,0) < v then raise exception 'NOT_ENOUGH_TROOPS'; end if; tot := tot + v;
  end loop;
  if tot > own * 0.5 then raise exception 'PLEDGE_TOO_LARGE'; end if;
  for k, v in select key, value::numeric from jsonb_each_text(p_troops) loop update v2_troops set n = n - v where empire_id = eid and code = k; end loop;
  insert into v2_joint (host, ally, troops, expires_at) values (p_host, eid, p_troops, now() + make_interval(hours => v2_num('v2.joint_hours',6)::int));
  insert into audit_log (actor, action, detail) values (uid, 'v2.joint_pledge', jsonb_build_object('ally', eid, 'host', p_host, 'troops', p_troops));
  out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'joint_pledge', p_idem, out); return out;
end $$;
create or replace function public.v2_joint_withdraw(p_host uuid, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; j v2_joint; k text; v numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('joint_withdraw', p_idem); if cached is not null then return cached; end if;
  select * into j from v2_joint where host = p_host and ally = eid for update; if not found then raise exception 'NO_PLEDGE'; end if;
  for k, v in select key, value::numeric from jsonb_each_text(j.troops) loop
    insert into v2_troops (empire_id, code, n) values (eid, k, v) on conflict (empire_id, code) do update set n = v2_troops.n + excluded.n; end loop;
  delete from v2_joint where host = p_host and ally = eid;
  out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'joint_withdraw', p_idem, out); return out;
end $$;

create or replace function public.v2_army_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); n_all numeric; n_sup numeric; k numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update; perform v2_settle_at(eid, now()); perform v2_military_settle(eid);
  select coalesce(sum(n),0), coalesce(sum(n) filter (where code in (select code from v2_troop_defs where air or code = 'destroyer')),0) into n_all, n_sup from v2_troops where empire_id = eid;
  k := 1 - least(0.5, 0.015 * coalesce((select (bud ->> 'def')::numeric from v2_fin where empire_id = eid), 15));
  return jsonb_build_object('morale', coalesce((select round(morale) from v2_morale where empire_id = eid), 70), 'morale_f', round(v2_morale_f(eid), 3), 'unpaid', coalesce((select unpaid from v2_morale where empire_id = eid), false),
    'upkeep_gold_h', round(n_all * v2_num('v2.upkeep_gold_h',0.15) * k, 1), 'upkeep_fuel_h', round(n_sup * v2_num('v2.upkeep_fuel_h',0.04) * k, 1), 'upkeep_factor', round(k, 3),
    'incoming', (select coalesce(jsonb_agg(jsonb_build_object('ally', j.ally, 'name', e.name, 'troops', j.troops, 'expires_at', j.expires_at)), '[]') from v2_joint j join empires e on e.id = j.ally where j.host = eid),
    'outgoing', (select coalesce(jsonb_agg(jsonb_build_object('host', j.host, 'name', e.name, 'troops', j.troops, 'expires_at', j.expires_at)), '[]') from v2_joint j join empires e on e.id = j.host where j.ally = eid),
    'allies', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name)), '[]') from empires e where e.id <> eid and v2_allied(eid, e.id)));
end $$;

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
  if exists (select 1 from v2_unit_req r where r.code = p_code and v2_infra_lvl(eid, r.infra) < r.lvl) then raise exception 'INFRA_REQUIRED'; end if;
  if (select coalesce(sum(n),0) from v2_troops where empire_id = eid) + (select coalesce(sum(n),0) from v2_train_queue where empire_id = eid and not done) + p_n > v2_troop_cap(eid) then raise exception 'TROOP_CAP'; end if;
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
  out := jsonb_build_object('battle_id', bid, 'win', win, 'att_power', round(ap), 'def_power', round(dp), 'loot', loot, 'att_loss', aloss, 'def_loss', dloss, 'allied_power', round(sp), 'fuel_used', fuelneed);
  insert into v2_idem values (uid, 'attack', p_idem, out); return out;
end $$;

revoke all on function public.v2_morale_f(uuid), public.v2_morale_add(uuid,numeric), public.v2_mil_upkeep(uuid), public.v2_military_settle(uuid) from public, anon, authenticated;
revoke all on function public.v2_settle_at(uuid, timestamptz) from public, anon, authenticated;
revoke all on function public.v2_joint_pledge(uuid,jsonb,text), public.v2_joint_withdraw(uuid,text), public.v2_army_state(), public.v2_attack(uuid,jsonb,text), public.v2_train(text,int,text) from public, anon;
grant execute on function public.v2_joint_pledge(uuid,jsonb,text), public.v2_joint_withdraw(uuid,text), public.v2_army_state(), public.v2_attack(uuid,jsonb,text), public.v2_train(text,int,text) to authenticated;
commit;
