-- 0105: جيوش وحروب (خادمية) + تمديد الحماية المشروط. قيم اختبارية غير معتمدة.
begin;
insert into public.game_settings (key,value) values ('v2.protection_hard_days','60'),('v2.protection_extend_days','7'),('v2.attack_cooldown_min','60'),
 ('v2.loot_pct','0.10'),('v2.loot_min_ratio','0.25'),('v2.max_train_batch','1000') on conflict (key) do nothing;
create table if not exists public.v2_troop_defs (code text primary key, name_ar text not null, name_en text not null, atk numeric not null, def numeric not null,
  carry numeric not null default 50, cost jsonb not null, train_s numeric not null, unlock_barracks int not null default 1, sort int not null default 0);
insert into public.v2_troop_defs values
 ('infantry','المشاة','Infantry',10,12,40,'{"gold":300,"food":100,"iron":50}',30,1,1),
 ('archer','الرماة','Archers',14,6,30,'{"gold":350,"wood":120,"iron":40}',40,2,2),
 ('cavalry','الفرسان','Cavalry',24,10,80,'{"gold":700,"food":200,"iron":150}',70,3,3) on conflict do nothing;
create table if not exists public.v2_troops (empire_id uuid references public.empires(id) on delete cascade, code text references public.v2_troop_defs(code), n bigint not null default 0 check (n>=0), primary key (empire_id, code));
create table if not exists public.v2_train_queue (id bigserial primary key, empire_id uuid not null references public.empires(id) on delete cascade, code text not null references public.v2_troop_defs(code), n bigint not null check (n>0), ends_at timestamptz not null, done boolean not null default false);
create table if not exists public.v2_battles (id bigserial primary key, server_id uuid not null, attacker uuid not null references public.empires(id), defender uuid not null references public.empires(id), at timestamptz not null default now(),
  att_power numeric not null, def_power numeric not null, win boolean not null, loot jsonb not null default '{}', att_loss jsonb not null default '{}', def_loss jsonb not null default '{}');
create index if not exists v2_battles_att on public.v2_battles(attacker, at desc); create index if not exists v2_battles_def on public.v2_battles(defender, at desc);
alter table public.v2_troop_defs enable row level security; alter table public.v2_troops enable row level security; alter table public.v2_train_queue enable row level security; alter table public.v2_battles enable row level security;
create policy v2_troop_defs_read on public.v2_troop_defs for select to authenticated using (true);
create policy v2_troops_own on public.v2_troops for select to authenticated using (empire_id = public.v2_my_empire());
create policy v2_tq_own on public.v2_train_queue for select to authenticated using (empire_id = public.v2_my_empire());
create policy v2_battles_own on public.v2_battles for select to authenticated using (attacker = public.v2_my_empire() or defender = public.v2_my_empire());
grant select on public.v2_troop_defs, public.v2_troops, public.v2_train_queue, public.v2_battles to authenticated;
revoke insert, update, delete on public.v2_troop_defs, public.v2_troops, public.v2_train_queue, public.v2_battles from anon, authenticated;
insert into public.buildings select e.id, 'barracks', 0 from empires e where not exists (select 1 from buildings b where b.empire_id=e.id and b.code='barracks') and exists (select 1 from building_defs where code='barracks') on conflict do nothing;

create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void
language plpgsql security definer set search_path = public as $$
declare s empire_state; t0 timestamptz; q record; seg numeric; max_h numeric := v2_num('v2.max_offline_h', 12);
        drift numeric; tsat numeric; tst numeric; food numeric; pw numeric; hq int; ended text;
begin
  select * into s from empire_state where empire_id = p_empire for update;
  if not found then return; end if;
  if p_now <= s.last_settled_at then return; end if;
  t0 := greatest(s.last_settled_at, p_now - make_interval(secs => max_h * 3600));
  for q in select * from build_queue where empire_id = p_empire and state = 'active' and ends_at <= p_now order by ends_at loop
    seg := greatest(0, extract(epoch from (least(q.ends_at, p_now) - t0)) / 3600);
    perform v2_accrue(p_empire, seg, least(q.ends_at, p_now));
    t0 := greatest(t0, q.ends_at);
    update buildings set level = q.to_level where empire_id = p_empire and code = q.building_code;
    update build_queue set state = 'done', completed_at = q.ends_at where id = q.id;
    if q.building_code = 'hq' then update empire_state set hq_level = q.to_level where empire_id = p_empire; end if;
  end loop;
  perform v2_accrue(p_empire, greatest(0, extract(epoch from (p_now - t0)) / 3600), p_now);
  select * into s from empire_state where empire_id = p_empire;
  select amount into food from empire_resources where empire_id = p_empire and res_code = 'food';
  seg := extract(epoch from (p_now - s.last_settled_at)) / 3600;
  drift := v2_num('v2.indicator_drift_per_h', 2) * least(seg, max_h);
  tsat := 65 + case when food > 0 then 12 else -15 end - least(30, 120 * greatest(0, s.tax_rate - 0.15));
  tst := 0.6 * s.satisfaction + 0.4 * s.army_loyalty;
  select coalesce(sum(power(level, 2) * 50), 0) into pw from buildings where empire_id = p_empire and level > 0;
  update empire_state set
    satisfaction = least(100, greatest(0, satisfaction + least(drift, greatest(-drift, tsat - satisfaction)))),
    stability    = least(100, greatest(0, stability + least(drift, greatest(-drift, tst - stability)))),
    shortage = (food <= 0), power = pw, last_settled_at = p_now, updated_at = now()
  where empire_id = p_empire;
  -- حماية المبتدئين
  select * into s from empire_state where empire_id = p_empire;
  if s.protection_state in ('active','expiring') then
    ended := null;
    if s.hq_level >= v2_num('v2.protection_hq', 8) and s.power >= v2_num('v2.protection_power', 10000) and s.ftue_completed_at is not null then ended := 'readiness';
    elsif p_now >= s.protection_ends_at then
      -- تمديد مشروط: غير الجاهز يُمدَّد 7 أيام حتى سقف 60 يومًا من البدء؛ بعدها تنتهي بالزمن
      if s.protection_started_at + make_interval(days => v2_num('v2.protection_hard_days', 60)::int) > p_now then
        update empire_state set protection_ends_at = least(s.protection_started_at + make_interval(days => v2_num('v2.protection_hard_days', 60)::int),
          p_now + make_interval(days => v2_num('v2.protection_extend_days', 7)::int)), protection_state = 'active' where empire_id = p_empire;
      else ended := 'time'; end if;
    end if;
    if ended is not null then
      update empire_state set protection_state = 'ended', protection_ended_reason = ended where empire_id = p_empire;
    elsif s.protection_ends_at - p_now < interval '24 hours' and s.protection_state = 'active' then
      update empire_state set protection_state = 'expiring' where empire_id = p_empire;
    end if;
  end if;
end $$;
revoke all on function public.v2_settle_at(uuid, timestamptz) from public, anon, authenticated;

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

create or replace function public.v2_military() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); begin
  if eid is null then raise exception 'NO_EMPIRE'; end if; perform v2_military_settle(eid);
  return jsonb_build_object('troops', coalesce((select jsonb_object_agg(code, n) from v2_troops where empire_id = eid and n > 0), '{}'),
    'queue', coalesce((select jsonb_agg(jsonb_build_object('code', code, 'n', n, 'ends_at', ends_at) order by id) from v2_train_queue where empire_id = eid and not done), '[]'),
    'defs', (select jsonb_agg(to_jsonb(d) order by sort) from v2_troop_defs d),
    'battles', coalesce((select jsonb_agg(to_jsonb(b) order by b.id desc) from (select * from v2_battles where attacker = eid or defender = eid order by id desc limit 20) b), '[]'),
    'protected', v2_is_protected(eid));
end $$;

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

create or replace function public.v2_targets() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name, 'flag', e.flag, 'power', s.power, 'hq', s.hq_level, 'protected', s.protection_state in ('active','expiring')) order by s.power desc), '[]')
  from empires e join empire_state s on s.empire_id = e.id where e.server_id = (select server_id from empires where id = v2_my_empire()) and e.id <> v2_my_empire() $$;
revoke all on function public.v2_train(text,int,text), public.v2_military(), public.v2_attack(uuid,jsonb,text), public.v2_targets() from public, anon;
grant execute on function public.v2_train(text,int,text), public.v2_military(), public.v2_attack(uuid,jsonb,text), public.v2_targets() to authenticated;
commit;
