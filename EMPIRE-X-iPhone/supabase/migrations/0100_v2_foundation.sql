-- EMPIRE X 2.0 — 0100: الأساس الخادمي (إضافي فقط؛ لا يعدّل جدولًا قائمًا ولا يحذف شيئًا)
-- يعتمد فقط على: profiles, servers, audit_log, game_settings (متوفرة في Production منذ 0001–0009).
-- التراجع: supabase/rollback/rollback_0100.sql
begin;

-- ===== أدوات =====
create or replace function public.v2_num(k text, d numeric) returns numeric
language sql stable set search_path = public as
$$ select coalesce((select (value #>> '{}')::numeric from public.game_settings where key = k), d) $$;

create or replace function public.v2_hex_dist(q1 int, r1 int, q2 int, r2 int) returns int
language sql immutable set search_path = public as
$$ select greatest(abs(q1 - q2), abs(r1 - r2), abs((q1 + r1) - (q2 + r2))) $$;

-- مفاتيح تكرار العمليات (Idempotency)
create table if not exists public.v2_idem (
  user_id uuid not null, fn text not null, key text not null,
  response jsonb, created_at timestamptz not null default now(),
  primary key (user_id, fn, key)
);

-- ===== تعريفات (قابلة للتعديل من الإدارة؛ لا قيم مثبتة في الكود) =====
create table if not exists public.resource_defs (
  code text primary key, kind text not null default 'basic', name_ar text not null, name_en text not null,
  base_cap numeric,                      -- null = بلا سقف
  start_amount numeric not null default 0 check (start_amount >= 0),
  premium boolean not null default false, sort int not null default 0
);
create table if not exists public.building_defs (
  code text primary key, kind text not null, name_ar text not null, name_en text not null,
  produces text references public.resource_defs(code), base_out numeric not null default 0,
  base_cost jsonb not null default '{}', base_time_s numeric not null default 60,
  g_cost numeric not null default 1.19, g_time numeric not null default 1.12, g_out numeric not null default 1.16,
  unlock_hq int not null default 1, max_level int not null default 30,
  enabled boolean not null default true, sort int not null default 0
);

-- ===== الأراضي (شبكة سداسية محورية axial q,r) =====
create table if not exists public.land_cells (
  id bigserial primary key,
  server_id uuid not null references public.servers(id) on delete cascade,
  q int not null, r int not null,
  terrain text not null, resource_type text,
  owner_empire_id uuid, reserved_by uuid, reserved_until timestamptz,
  unique (server_id, q, r)
);
create index if not exists land_cells_free_idx on public.land_cells (server_id) where owner_empire_id is null;

-- ===== الدول =====
create table if not exists public.empires (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  server_id uuid not null references public.servers(id),
  name text not null, name_norm text not null, capital text not null,
  ruler_name text not null, ruler_style text not null check (ruler_style in ('economic','industrial','military','developmental')),
  flag jsonb not null default '{}', emblem jsonb not null default '{}', colors jsonb not null default '{}',
  cell_id bigint not null unique references public.land_cells(id),
  status text not null default 'active', created_at timestamptz not null default now(), name_changed_at timestamptz,
  unique (server_id, name_norm), unique (user_id, server_id)
);
alter table public.land_cells add constraint land_cells_owner_fk foreign key (owner_empire_id) references public.empires(id);

create table if not exists public.empire_state (
  empire_id uuid primary key references public.empires(id) on delete cascade,
  hq_level int not null default 1, power numeric not null default 0,
  satisfaction numeric not null default 70 check (satisfaction between 0 and 100),
  stability numeric not null default 70 check (stability between 0 and 100),
  army_loyalty numeric not null default 70 check (army_loyalty between 0 and 100),
  prosperity numeric not null default 50 check (prosperity between 0 and 100),
  tax_rate numeric not null default 0.15 check (tax_rate between 0.05 and 0.35),
  pop numeric not null default 10000 check (pop >= 0), shortage boolean not null default false,
  last_settled_at timestamptz not null default now(),
  protection_state text not null default 'active' check (protection_state in ('active','expiring','ended','revoked')),
  protection_started_at timestamptz not null default now(), protection_ends_at timestamptz,
  protection_ended_reason text,
  onboarding_step int not null default 1, direction text, ftue_started_at timestamptz not null default now(), ftue_completed_at timestamptz,
  updated_at timestamptz not null default now()
);
create table if not exists public.empire_resources (
  empire_id uuid not null references public.empires(id) on delete cascade,
  res_code text not null references public.resource_defs(code),
  amount numeric not null default 0 check (amount >= 0),
  primary key (empire_id, res_code)
);
create table if not exists public.buildings (
  empire_id uuid not null references public.empires(id) on delete cascade,
  code text not null references public.building_defs(code),
  level int not null default 0 check (level >= 0),
  primary key (empire_id, code)
);
create table if not exists public.build_queue (
  id uuid primary key default gen_random_uuid(),
  empire_id uuid not null references public.empires(id) on delete cascade,
  building_code text not null references public.building_defs(code),
  from_level int not null, to_level int not null,
  started_at timestamptz not null default now(), ends_at timestamptz not null,
  state text not null default 'active' check (state in ('active','done','cancelled')),
  cost jsonb not null default '{}', completed_at timestamptz
);
create unique index if not exists build_queue_one_active on public.build_queue (empire_id) where state = 'active';

create table if not exists public.v2_effect_instances (
  id uuid primary key default gen_random_uuid(),
  empire_id uuid not null references public.empires(id) on delete cascade,
  target text not null, value numeric not null, source text,
  started_at timestamptz not null default now(), expires_at timestamptz not null
);
create index if not exists v2_effect_inst_idx on public.v2_effect_instances (empire_id, expires_at);

-- ===== الأمان: لا كتابة مباشرة من العميل، قراءة المالك فقط =====
do $$ declare t text; begin
  foreach t in array array['v2_idem','resource_defs','building_defs','land_cells','empires','empire_state','empire_resources','buildings','build_queue','v2_effect_instances'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;
grant select on public.resource_defs, public.building_defs to authenticated;
create policy resource_defs_read on public.resource_defs for select to authenticated using (true);
create policy building_defs_read on public.building_defs for select to authenticated using (enabled);
grant select on public.land_cells to authenticated;
create policy land_cells_read on public.land_cells for select to authenticated using (true);
grant select on public.empires, public.empire_state, public.empire_resources, public.buildings, public.build_queue to authenticated;
create policy empires_own on public.empires for select to authenticated using (user_id = auth.uid());
create policy empire_state_own on public.empire_state for select to authenticated
  using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()));
create policy empire_res_own on public.empire_resources for select to authenticated
  using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()));
create policy buildings_own on public.buildings for select to authenticated
  using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()));
grant select on public.v2_effect_instances to authenticated;
create policy v2_effect_own on public.v2_effect_instances for select to authenticated
  using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()));
create policy build_queue_own on public.build_queue for select to authenticated
  using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()));

-- ===== بيانات التعريف الأولية (منحنى B مبدئي — غير نهائي) =====
insert into public.resource_defs (code, kind, name_ar, name_en, base_cap, start_amount, premium, sort) values
 ('gold','basic','الذهب','Gold',500000,100000,false,1),
 ('food','basic','الغذاء','Food',300000,50000,false,2),
 ('wood','basic','الخشب','Wood',300000,50000,false,3),
 ('stone','basic','الحجر','Stone',200000,30000,false,4),
 ('iron','basic','الحديد','Iron',150000,25000,false,5),
 ('energy','secondary','الطاقة','Energy',100000,20000,false,6),
 ('water','secondary','المياه','Water',100000,20000,false,7),
 ('fuel','secondary','الوقود','Fuel',100000,10000,false,8),
 ('medicine','secondary','الدواء','Medicine',50000,5000,false,9),
 ('gems','premium','الجواهر','Gems',null,500,true,10),
 ('speedup_min','item','دقائق التسريع','Speedup minutes',null,120,false,11)
on conflict (code) do nothing;
insert into public.building_defs (code, kind, name_ar, name_en, produces, base_out, base_cost, base_time_s, unlock_hq, sort) values
 ('hq','hq','القصر','Palace',null,0,'{"gold":3000,"wood":1500,"stone":1000}',120,1,1),
 ('treasury','tax','الخزينة','Treasury','gold',900,'{"gold":1200,"wood":600,"stone":400}',60,1,2),
 ('farm','producer','المزرعة','Farm','food',600,'{"gold":1000,"wood":800}',60,1,3),
 ('lumberyard','producer','معسكر الأخشاب','Lumberyard','wood',500,'{"gold":1000,"stone":500}',60,1,4),
 ('quarry','producer','المحجر','Quarry','stone',350,'{"gold":1200,"wood":800}',75,1,5),
 ('mine','producer','منجم الحديد','Iron Mine','iron',250,'{"gold":1800,"wood":1000,"stone":800}',90,2,6),
 ('warehouse','storage','المستودع','Warehouse',null,0,'{"gold":2000,"wood":1500,"stone":1000}',90,2,7)
on conflict (code) do nothing;
insert into public.game_settings (key, value) values
 ('v2.max_offline_h','12'),('v2.ftue_time_factor','0.02'),('v2.protection_hq','8'),('v2.protection_power','10000'),
 ('v2.protection_max_days','14'),('v2.min_empire_dist','4'),('v2.reserve_seconds','120'),('v2.pop_food_per_h','0.01'),
 ('v2.tax_gold_per_capita_h','0.5'),('v2.indicator_drift_per_h','2'),('v2.speedup_daily_max_min','2880')
on conflict (key) do nothing;

create table if not exists public.v2_reserved_names (word text primary key);
alter table public.v2_reserved_names enable row level security; revoke all on public.v2_reserved_names from anon, authenticated;
insert into public.v2_reserved_names values ('admin'),('administrator'),('support'),('moderator'),('empirex'),('official'),('staff'),('إدارة'),('ادارة'),('الدعم'),('مشرف'),('امبايراكس') on conflict do nothing;

-- ===== توليد الأراضي (داخلي؛ لا يُمنح للعملاء) =====
create or replace function public.v2_seed_land(p_server uuid, p_radius int) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into land_cells (server_id, q, r, terrain, resource_type)
  select p_server, q, r,
    case when greatest(abs(q), abs(r), abs(q + r)) >= p_radius then 'water'
         else (array['plains','plains','plains','plains','plains','forest','forest','mountain','mountain','desert'])[1 + abs(hashtext(p_server::text || q || ',' || r)) % 10] end,
    case when greatest(abs(q), abs(r), abs(q + r)) >= p_radius then null
         when abs(hashtext('res' || p_server::text || q || ',' || r)) % 100 < 35
           then (array['food','wood','stone','iron'])[1 + abs(hashtext('rt' || p_server::text || q || ',' || r)) % 4] end
  from generate_series(-p_radius, p_radius) q, generate_series(-p_radius, p_radius) r
  where greatest(abs(q), abs(r), abs(q + r)) <= p_radius
  on conflict (server_id, q, r) do nothing;
  get diagnostics n = row_count; return n;
end $$;
revoke all on function public.v2_seed_land(uuid, int) from public, anon, authenticated;

-- ===== اقتراح مواقع التأسيس (حجز مؤقت) =====
create or replace function public.v2_suggest_cells(p_server uuid, p_limit int default 5) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); mind int := v2_num('v2.min_empire_dist', 4)::int; secs int := v2_num('v2.reserve_seconds', 120)::int; res jsonb;
begin
  if uid is null then raise exception 'AUTH_REQUIRED'; end if;
  if exists (select 1 from empires where user_id = uid and server_id = p_server) then raise exception 'ALREADY_FOUNDED'; end if;
  update land_cells set reserved_by = null, reserved_until = null where server_id = p_server and reserved_by = uid;
  with pick as (
    select c.id from land_cells c
    where c.server_id = p_server and c.owner_empire_id is null and c.terrain <> 'water'
      and (c.reserved_until is null or c.reserved_until < now())
      and not exists (select 1 from land_cells o where o.server_id = p_server and o.owner_empire_id is not null
                      and v2_hex_dist(o.q, o.r, c.q, c.r) < mind)
      and (select count(*) from land_cells n where n.server_id = p_server and n.resource_type is not null
           and n.owner_empire_id is null and v2_hex_dist(n.q, n.r, c.q, c.r) <= 3) >= 2
    order by random() limit greatest(1, least(p_limit, 8)) for update of c skip locked
  ), upd as (
    update land_cells c set reserved_by = uid, reserved_until = now() + make_interval(secs => secs)
    from pick where c.id = pick.id returning c.id, c.q, c.r, c.terrain, c.resource_type
  )
  select coalesce(jsonb_agg(jsonb_build_object('cell_id', id, 'q', q, 'r', r, 'terrain', terrain, 'resource', resource_type)), '[]') into res from upd;
  return res;
end $$;

-- ===== تأسيس الدولة =====
create or replace function public.v2_found_empire(p_server uuid, p_name text, p_capital text, p_ruler text, p_style text,
  p_flag jsonb, p_emblem jsonb, p_colors jsonb, p_cell bigint, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); cell land_cells; eid uuid; norm text; out jsonb; r record;
begin
  if uid is null then raise exception 'AUTH_REQUIRED'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  perform pg_advisory_xact_lock(hashtextextended(uid::text || ':found', 0));
  select response into out from v2_idem where user_id = uid and fn = 'found' and key = p_idem;
  if found then return out; end if;
  if not exists (select 1 from profiles where id = uid and not banned) then raise exception 'PROFILE_INVALID'; end if;
  if not exists (select 1 from servers where id = p_server and status = 'open') then raise exception 'SERVER_NOT_OPEN'; end if;
  if exists (select 1 from empires where user_id = uid and server_id = p_server) then raise exception 'ALREADY_FOUNDED'; end if;
  p_name := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  p_capital := btrim(regexp_replace(coalesce(p_capital, ''), '\s+', ' ', 'g'));
  p_ruler := btrim(regexp_replace(coalesce(p_ruler, ''), '\s+', ' ', 'g'));
  if char_length(p_name) not between 3 and 24 or p_name ~ '[<>"&{}\[\]\\/|`~^*=+;:@#$%!?()_.,]' or p_name ~ '[[:cntrl:]]' then raise exception 'NAME_INVALID'; end if;
  if char_length(p_capital) not between 3 and 20 or p_capital ~ '[<>"&{}\[\]\\/|`~^*=+;:@#$%!?()_.,]' then raise exception 'CAPITAL_INVALID'; end if;
  if char_length(p_ruler) not between 2 and 24 or p_ruler ~ '[<>"&{}\[\]\\/|`~^*=+;:@#$%!?()_.,]' then raise exception 'RULER_INVALID'; end if;
  if p_style not in ('economic','industrial','military','developmental') then raise exception 'STYLE_INVALID'; end if;
  if jsonb_typeof(coalesce(p_flag,'{}')) <> 'object' or length(coalesce(p_flag,'{}')::text) > 600 or length(coalesce(p_emblem,'{}')::text) > 600 or length(coalesce(p_colors,'{}')::text) > 300
     then raise exception 'IDENTITY_INVALID'; end if;
  norm := lower(regexp_replace(p_name, '\s', '', 'g'));
  if exists (select 1 from v2_reserved_names w where norm like '%' || w.word || '%') then raise exception 'NAME_RESERVED'; end if;
  if exists (select 1 from empires where server_id = p_server and name_norm = norm) then raise exception 'NAME_TAKEN'; end if;
  select * into cell from land_cells where id = p_cell and server_id = p_server for update;
  if not found or cell.terrain = 'water' or cell.owner_empire_id is not null then raise exception 'CELL_UNAVAILABLE'; end if;
  if cell.reserved_by is distinct from uid or cell.reserved_until is null or cell.reserved_until < now() then raise exception 'CELL_NOT_RESERVED'; end if;
  if exists (select 1 from land_cells o where o.server_id = p_server and o.owner_empire_id is not null
             and v2_hex_dist(o.q, o.r, cell.q, cell.r) < v2_num('v2.min_empire_dist', 4)::int) then raise exception 'CELL_TOO_CLOSE'; end if;

  insert into empires (user_id, server_id, name, name_norm, capital, ruler_name, ruler_style, flag, emblem, colors, cell_id)
  values (uid, p_server, p_name, norm, p_capital, p_ruler, p_style, coalesce(p_flag,'{}'), coalesce(p_emblem,'{}'), coalesce(p_colors,'{}'), p_cell) returning id into eid;
  update land_cells set owner_empire_id = eid, reserved_by = null, reserved_until = null where id = p_cell;
  insert into empire_state (empire_id, protection_ends_at)
  values (eid, now() + make_interval(days => v2_num('v2.protection_max_days', 14)::int));
  insert into empire_resources (empire_id, res_code, amount) select eid, code, start_amount from resource_defs;
  insert into buildings (empire_id, code, level) select eid, code, case when code in ('hq','warehouse') then 1 else 0 end from building_defs;
  insert into audit_log (actor, action, detail) values (uid, 'v2.found_empire', jsonb_build_object('empire', eid, 'server', p_server));
  out := jsonb_build_object('ok', true, 'empire_id', eid, 'cell_id', p_cell);
  insert into v2_idem (user_id, fn, key, response) values (uid, 'found', p_idem, out);
  return out;
end $$;

-- ===== التسوية الكسولة (وقت الخادم فقط) =====
create or replace function public.v2_cap(p_empire uuid, p_res text) returns numeric
language sql stable security definer set search_path = public as $$
  select d.base_cap * power(1.4, greatest(coalesce((select level from buildings where empire_id = p_empire and code = 'warehouse'), 1), 1) - 1)
  from resource_defs d where d.code = p_res $$;

create or replace function public.v2_accrue(p_empire uuid, p_hours numeric, p_at timestamptz) returns void
language plpgsql security definer set search_path = public as $$
declare s empire_state; eff numeric; r record; delta numeric; cap numeric; popcap numeric; food_need numeric; pm numeric; tm numeric;
begin
  if p_hours <= 0 then return; end if;
  select * into s from empire_state where empire_id = p_empire;
  eff := 0.6 + 0.4 * s.stability / 100;
  pm := 1 + least(0.3, coalesce((select sum(value) from v2_effect_instances where empire_id = p_empire and target = 'mod.prod_mult' and expires_at > p_at), 0));
  tm := 1 + least(0.3, coalesce((select sum(value) from v2_effect_instances where empire_id = p_empire and target = 'mod.tax_mult' and expires_at > p_at), 0));
  for r in select d.produces as res, sum(d.base_out * power(d.g_out, b.level - 1) * eff * p_hours * pm) as amt
           from buildings b join building_defs d on d.code = b.code
           where b.empire_id = p_empire and b.level > 0 and d.produces is not null group by d.produces loop
    delta := r.amt; cap := v2_cap(p_empire, r.res);
    update empire_resources set amount = case when cap is null then amount + delta else greatest(amount, least(cap, amount + delta)) end
      where empire_id = p_empire and res_code = r.res;
  end loop;
  -- ضرائب
  delta := s.pop * s.tax_rate * v2_num('v2.tax_gold_per_capita_h', 0.5) * (0.5 + 0.5 * s.stability / 100) * p_hours * tm;
  cap := v2_cap(p_empire, 'gold');
  update empire_resources set amount = greatest(amount, least(cap, amount + delta)) where empire_id = p_empire and res_code = 'gold';
  -- استهلاك الغذاء
  food_need := s.pop * v2_num('v2.pop_food_per_h', 0.01) * p_hours;
  update empire_resources set amount = greatest(0, amount - food_need) where empire_id = p_empire and res_code = 'food';
  -- السكان
  popcap := 8000 + 2000 * s.hq_level;
  update empire_state set pop = pop + (popcap - pop) * (1 - exp(-0.02 * p_hours)) where empire_id = p_empire;
end $$;
revoke all on function public.v2_accrue(uuid, numeric, timestamptz) from public, anon, authenticated;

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
    elsif p_now >= s.protection_ends_at then ended := 'time'; end if;
    if ended is not null then
      update empire_state set protection_state = 'ended', protection_ended_reason = ended where empire_id = p_empire;
    elsif s.protection_ends_at - p_now < interval '24 hours' and s.protection_state = 'active' then
      update empire_state set protection_state = 'expiring' where empire_id = p_empire;
    end if;
  end if;
end $$;
revoke all on function public.v2_settle_at(uuid, timestamptz) from public, anon, authenticated;

create or replace function public.v2_my_empire() returns uuid
language sql stable security definer set search_path = public as $$
  select e.id from empires e where e.user_id = auth.uid() order by e.created_at limit 1 $$;

-- ===== الحماية =====
create or replace function public.v2_is_protected(p_empire uuid) returns boolean
language sql stable security definer set search_path = public as
$$ select coalesce((select protection_state in ('active','expiring') from empire_state where empire_id = p_empire), false) $$;

create or replace function public.v2_can_attack(p_attacker uuid, p_target uuid) returns boolean
language sql stable security definer set search_path = public as
$$ select p_attacker <> p_target and not v2_is_protected(p_attacker) and not v2_is_protected(p_target) $$;
revoke all on function public.v2_can_attack(uuid, uuid) from public, anon, authenticated;

create or replace function public.v2_end_protection_early(p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); out jsonb;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select response into out from v2_idem where user_id = uid and fn = 'prot_end' and key = p_idem;
  if found then return out; end if;
  update empire_state set protection_state = 'ended', protection_ended_reason = 'player' where empire_id = eid and protection_state in ('active','expiring');
  insert into audit_log (actor, action, detail) values (uid, 'v2.protection_end_early', jsonb_build_object('empire', eid));
  out := jsonb_build_object('ok', true);
  insert into v2_idem values (uid, 'prot_end', p_idem, out);
  return out;
end $$;

-- ===== البناء والتطوير =====
create or replace function public.v2_build_cost(p_code text, p_target int) returns jsonb
language sql stable set search_path = public as $$
  select coalesce(jsonb_object_agg(k, ceil(v::numeric * power(d.g_cost, p_target - 1))), '{}')
  from building_defs d, jsonb_each_text(d.base_cost) as x(k, v) where d.code = p_code $$;

create or replace function public.v2_build_start(p_code text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); s empire_state; d building_defs; lvl int; tgt int; cost jsonb; k text; v numeric;
        secs numeric; out jsonb; q build_queue;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  select * into s from empire_state where empire_id = eid for update;
  select response into out from v2_idem where user_id = uid and fn = 'build' and key = p_idem;
  if found then return out; end if;
  perform v2_settle_at(eid, now());
  select * into s from empire_state where empire_id = eid;
  select * into d from building_defs where code = p_code and enabled;
  if not found then raise exception 'BUILDING_UNKNOWN'; end if;
  select level into lvl from buildings where empire_id = eid and code = p_code;
  tgt := lvl + 1;
  if tgt > d.max_level then raise exception 'MAX_LEVEL'; end if;
  if d.unlock_hq > s.hq_level then raise exception 'LOCKED_BY_HQ'; end if;
  if p_code <> 'hq' and tgt > s.hq_level + 0 then raise exception 'EXCEEDS_HQ'; end if;
  if exists (select 1 from build_queue where empire_id = eid and state = 'active') then raise exception 'QUEUE_BUSY'; end if;
  cost := v2_build_cost(p_code, tgt);
  for k, v in select key, value::numeric from jsonb_each_text(cost) loop
    if (select amount from empire_resources where empire_id = eid and res_code = k) < v then raise exception 'INSUFFICIENT_%', upper(k); end if;
  end loop;
  for k, v in select key, value::numeric from jsonb_each_text(cost) loop
    update empire_resources set amount = amount - v where empire_id = eid and res_code = k;
  end loop;
  secs := d.base_time_s * power(d.g_time, tgt - 1) * case when s.onboarding_step < 6 then v2_num('v2.ftue_time_factor', 0.02) else 1 end;
  insert into build_queue (empire_id, building_code, from_level, to_level, ends_at, cost)
  values (eid, p_code, lvl, tgt, now() + make_interval(secs => greatest(2, secs)), cost) returning * into q;
  insert into audit_log (actor, action, detail) values (uid, 'v2.build_start', jsonb_build_object('empire', eid, 'code', p_code, 'to', tgt));
  out := jsonb_build_object('ok', true, 'queue_id', q.id, 'ends_at', q.ends_at, 'to_level', tgt, 'cost', cost);
  insert into v2_idem values (uid, 'build', p_idem, out);
  return out;
end $$;

create or replace function public.v2_speedup(p_queue uuid, p_minutes numeric, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); q build_queue; have numeric; used numeric; out jsonb; day_used numeric;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_minutes is null or p_minutes <= 0 or p_minutes > 1440 then raise exception 'MINUTES_INVALID'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select response into out from v2_idem where user_id = uid and fn = 'speedup' and key = p_idem;
  if found then return out; end if;
  perform v2_settle_at(eid, now());
  select * into q from build_queue where id = p_queue and empire_id = eid and state = 'active';
  if not found then raise exception 'QUEUE_NOT_ACTIVE'; end if;
  used := least(p_minutes, ceil(extract(epoch from (q.ends_at - now())) / 60));
  select amount into have from empire_resources where empire_id = eid and res_code = 'speedup_min';
  if have < used then raise exception 'INSUFFICIENT_SPEEDUP'; end if;
  select coalesce(sum((detail ->> 'minutes')::numeric), 0) into day_used from audit_log
    where actor = uid and action = 'v2.speedup' and created_at > now() - interval '24 hours';
  if day_used + used > v2_num('v2.speedup_daily_max_min', 2880) then raise exception 'SPEEDUP_DAILY_LIMIT'; end if;
  update empire_resources set amount = amount - used where empire_id = eid and res_code = 'speedup_min';
  update build_queue set ends_at = ends_at - make_interval(mins => used::int) where id = q.id;
  insert into audit_log (actor, action, detail) values (uid, 'v2.speedup', jsonb_build_object('empire', eid, 'minutes', used));
  perform v2_settle_at(eid, now());
  out := jsonb_build_object('ok', true, 'used_minutes', used);
  insert into v2_idem values (uid, 'speedup', p_idem, out);
  return out;
end $$;

-- ===== لقطة الحالة =====
create or replace function public.v2_snapshot() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); s empire_state; e empires; res jsonb; bl jsonb; qu jsonb; eff numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if eid is null then return jsonb_build_object('empire', null, 'server_time', now()); end if;
  perform 1 from empire_state where empire_id = eid for update;
  perform v2_settle_at(eid, now());
  select * into e from empires where id = eid; select * into s from empire_state where empire_id = eid;
  eff := 0.6 + 0.4 * s.stability / 100;
  select jsonb_object_agg(r.res_code, jsonb_build_object('amount', floor(r.amount), 'cap', v2_cap(eid, r.res_code),
      'rate_h', coalesce((select sum(d.base_out * power(d.g_out, b.level - 1) * eff) from buildings b join building_defs d on d.code = b.code
                          where b.empire_id = eid and b.level > 0 and d.produces = r.res_code), 0)
        + case when r.res_code = 'gold' then s.pop * s.tax_rate * v2_num('v2.tax_gold_per_capita_h', 0.5) * (0.5 + 0.5 * s.stability / 100) else 0 end
        - case when r.res_code = 'food' then s.pop * v2_num('v2.pop_food_per_h', 0.01) else 0 end))
    into res from empire_resources r where r.empire_id = eid;
  select jsonb_agg(jsonb_build_object('code', d.code, 'name_ar', d.name_ar, 'name_en', d.name_en, 'level', b.level,
      'max_level', d.max_level, 'unlock_hq', d.unlock_hq, 'locked', d.unlock_hq > s.hq_level,
      'next_cost', v2_build_cost(d.code, b.level + 1),
      'next_time_s', d.base_time_s * power(d.g_time, b.level) * case when s.onboarding_step < 6 then v2_num('v2.ftue_time_factor', 0.02) else 1 end,
      'produces', d.produces, 'out_h', case when b.level > 0 then d.base_out * power(d.g_out, b.level - 1) * eff else 0 end) order by d.sort)
    into bl from buildings b join building_defs d on d.code = b.code where b.empire_id = eid and d.enabled;
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'code', building_code, 'to_level', to_level, 'ends_at', ends_at)), '[]')
    into qu from build_queue where empire_id = eid and state = 'active';
  return jsonb_build_object('server_time', now(), 'empire', to_jsonb(e) - 'user_id', 'cell', (select jsonb_build_object('q', q, 'r', r, 'terrain', terrain, 'resource', resource_type) from land_cells where id = e.cell_id),
    'state', to_jsonb(s) - 'empire_id', 'resources', res, 'buildings', bl, 'queue', qu,
    'protection', jsonb_build_object('state', s.protection_state, 'ends_at', s.protection_ends_at, 'reason', s.protection_ended_reason,
      'need_hq', v2_num('v2.protection_hq', 8), 'need_power', v2_num('v2.protection_power', 10000), 'hq', s.hq_level, 'power', s.power, 'ftue_done', s.ftue_completed_at is not null));
end $$;

-- ===== الصلاحيات =====
revoke all on function public.v2_suggest_cells(uuid,int), public.v2_found_empire(uuid,text,text,text,text,jsonb,jsonb,jsonb,bigint,text),
  public.v2_my_empire(), public.v2_end_protection_early(text), public.v2_build_start(text,text), public.v2_speedup(uuid,numeric,text),
  public.v2_snapshot(), public.v2_cap(uuid,text), public.v2_is_protected(uuid) from public, anon;
grant execute on function public.v2_suggest_cells(uuid,int), public.v2_found_empire(uuid,text,text,text,text,jsonb,jsonb,jsonb,bigint,text),
  public.v2_end_protection_early(text), public.v2_build_start(text,text), public.v2_speedup(uuid,numeric,text), public.v2_snapshot(), public.v2_my_empire() to authenticated;
commit;
