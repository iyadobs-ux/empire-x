-- EMPIRE X 2.0 — 0116: توسعة الجيش — وحدات جوية/بحرية بشرط بنية تحتية، تحصينات، سقف قوات من القدرة الصناعية العسكرية، مضاعف التقنية العسكرية.
-- لا حذف بيانات. التراجع: rollback/rollback_0116.sql (يعيد v2_attack من 0110 وv2_train من 0105).
begin;
alter table public.v2_troop_defs add column if not exists air boolean not null default false;
insert into public.v2_troop_defs (code,name_ar,name_en,atk,def,carry,cost,train_s,unlock_barracks,sort,air) values
 ('fighter','المقاتلات','Fighters',40,14,20,'{"gold":1500,"iron":300,"fuel":120}',120,4,4,true),
 ('destroyer','المدمرات','Destroyers',34,30,120,'{"gold":1400,"iron":400,"fuel":100}',150,4,5,false)
on conflict (code) do nothing;
create table if not exists public.v2_unit_req (code text primary key references public.v2_troop_defs(code), infra text not null, lvl int not null);
insert into public.v2_unit_req values ('fighter','air',1),('destroyer','port',1) on conflict do nothing;
create table if not exists public.v2_fort_defs (code text primary key, ord int, icon text, name_ar text not null, name_en text not null, desc_ar text not null, cost jsonb not null);
insert into public.v2_fort_defs values
 ('wall',1,'🧱','الأسوار','Walls','+4% دفاع لكل مستوى','{"gold":4000,"stone":1500}'),
 ('tower',2,'🗼','أبراج المراقبة','Towers','+3% دفاع لكل مستوى','{"gold":5000,"iron":800}'),
 ('aadef',3,'🚀','الدفاع الجوي','Air defense','-5% هجوم الطائرات المعادية لكل مستوى','{"gold":6000,"iron":1200,"fuel":300}') on conflict do nothing;
create table if not exists public.v2_fort (empire_id uuid references public.empires(id) on delete cascade, code text references public.v2_fort_defs(code), level int not null default 0 check (level between 0 and 10), primary key (empire_id, code));
do $$ declare t text; begin foreach t in array array['v2_unit_req','v2_fort_defs','v2_fort'] loop
 execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); execute format('grant select on public.%I to authenticated', t); end loop;
 create policy v2_unit_req_r on public.v2_unit_req for select to authenticated using (true);
 create policy v2_fort_defs_r on public.v2_fort_defs for select to authenticated using (true);
 create policy v2_fort_own on public.v2_fort for select to authenticated using (empire_id = public.v2_my_empire()); end $$;
insert into public.game_settings (key,value) values ('v2.fort_cost_growth','1.6'),('v2.troop_cap_base','1000'),('v2.troop_cap_per_mil','20') on conflict (key) do nothing;

create or replace function public.v2_fort_lvl(p_empire uuid, p_code text) returns int language sql stable security definer set search_path = public as $$ select coalesce((select level from v2_fort where empire_id = p_empire and code = p_code),0) $$;
create or replace function public.v2_troop_cap(p_empire uuid) returns numeric language sql stable security definer set search_path = public as $$
 select v2_num('v2.troop_cap_base',1000) * (1 + coalesce((select level from buildings where empire_id = p_empire and code = 'barracks'),0)) + v2_num('v2.troop_cap_per_mil',20) * coalesce((select mil_cap from v2_industry where empire_id = p_empire),0) $$;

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

create or replace function public.v2_fort_up(p_code text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; d v2_fort_defs; lvl int; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('fort_up', p_idem); if cached is not null then return cached; end if;
  select * into d from v2_fort_defs where code = p_code; if not found then raise exception 'FORT_UNKNOWN'; end if;
  lvl := v2_fort_lvl(eid, p_code); if lvl >= 10 then raise exception 'MAX_LEVEL'; end if;
  perform v2_pay_res(eid, d.cost, power(v2_num('v2.fort_cost_growth',1.6), lvl));
  insert into v2_fort (empire_id, code, level) values (eid, p_code, 1) on conflict (empire_id, code) do update set level = v2_fort.level + 1;
  insert into audit_log (actor, action, detail) values (uid, 'v2.fort_up', jsonb_build_object('empire', eid, 'code', p_code, 'to', lvl + 1));
  out := jsonb_build_object('ok', true, 'level', lvl + 1); insert into v2_idem values (uid, 'fort_up', p_idem, out); return out;
end $$;
create or replace function public.v2_fort_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire();
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update; perform v2_settle_at(eid, now()); perform v2_military_settle(eid);
  return jsonb_build_object('troops', (select coalesce(sum(n),0) from v2_troops where empire_id = eid), 'queued', (select coalesce(sum(n),0) from v2_train_queue where empire_id = eid and not done),
    'cap', v2_troop_cap(eid), 'mil_mult', v2_mil_mult(eid), 'mil_cap', coalesce((select mil_cap from v2_industry where empire_id = eid),0),
    'forts', (select jsonb_agg(jsonb_build_object('code', d.code, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar, 'level', v2_fort_lvl(eid, d.code), 'cost', d.cost, 'mult', power(v2_num('v2.fort_cost_growth',1.6), v2_fort_lvl(eid, d.code))) order by d.ord) from v2_fort_defs d),
    'req', (select coalesce(jsonb_object_agg(code, jsonb_build_object('infra', infra, 'lvl', lvl)),'{}') from v2_unit_req));
end $$;
revoke all on function public.v2_fort_lvl(uuid,text), public.v2_troop_cap(uuid) from public, anon, authenticated;
revoke all on function public.v2_fort_up(text,text), public.v2_fort_state() from public, anon;
grant execute on function public.v2_fort_up(text,text), public.v2_fort_state() to authenticated;
revoke all on function public.v2_train(text,int,text), public.v2_attack(uuid,jsonb,text) from public, anon;
grant execute on function public.v2_train(text,int,text), public.v2_attack(uuid,jsonb,text) to authenticated;
commit;
