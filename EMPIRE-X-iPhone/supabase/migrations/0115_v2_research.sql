-- EMPIRE X 2.0 — 0115: الأبحاث (8 مسارات × 10 مستويات). نقاط البحث تنتج من ميزانية البحث + التعليم + الاتصالات + الجامعة الوطنية، وتؤثر في الإنتاج/الضرائب/المؤشرات/القدرة العسكرية.
-- لا يحذف بيانات قائمة. التراجع: rollback/rollback_0115.sql
begin;

create table if not exists public.v2_rsch_defs (
  track text primary key, ord int not null, icon text not null, name_ar text not null, name_en text not null, desc_ar text not null, fx jsonb not null);
create table if not exists public.v2_rsch (
  empire_id uuid not null references public.empires(id) on delete cascade, track text not null references public.v2_rsch_defs(track),
  level int not null default 0 check (level between 0 and 10), primary key (empire_id, track));
create table if not exists public.v2_rsch_pool (
  empire_id uuid primary key references public.empires(id) on delete cascade, rp numeric not null default 0 check (rp >= 0), settled_at timestamptz not null default now(), spent numeric not null default 0);

do $$ declare t text; begin
  foreach t in array array['v2_rsch_defs','v2_rsch','v2_rsch_pool'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
  create policy v2_rsch_defs_read on public.v2_rsch_defs for select to authenticated using (true);
  foreach t in array array['v2_rsch','v2_rsch_pool'] loop
    execute format('create policy %I on public.%I for select to authenticated using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()))', t || '_own', t);
  end loop;
end $$;

insert into public.v2_rsch_defs (track, ord, icon, name_ar, name_en, desc_ar, fx) values
 ('agri',1,'🌾','الزراعة','Agriculture','+0.4% إنتاج لكل مستوى','[{"t":"mod.prod_mult","v":0.004}]'),
 ('industry',2,'🏭','الصناعة','Industry','+0.3% إنتاج و+0.1% ضرائب لكل مستوى','[{"t":"mod.prod_mult","v":0.003},{"t":"mod.tax_mult","v":0.001}]'),
 ('economy',3,'💰','الاقتصاد','Economy','+0.4% ضرائب لكل مستوى','[{"t":"mod.tax_mult","v":0.004}]'),
 ('education',4,'🎓','التعليم','Education','+1.5 ازدهار لكل مستوى','[{"t":"ind.prosperity","v":1.5}]'),
 ('health',5,'🏥','الصحة','Health','+1.5 رضا لكل مستوى','[{"t":"ind.satisfaction","v":1.5}]'),
 ('tech',6,'💻','التقنية','Technology','+0.2% إنتاج و+1 ثقة مستثمرين لكل مستوى','[{"t":"mod.prod_mult","v":0.002},{"t":"adj.inv","v":1}]'),
 ('security',7,'🛡️','الأمن','Security','+1 استقرار لكل مستوى','[{"t":"ind.stability","v":1}]'),
 ('military',8,'⚔️','التقنية العسكرية','Military tech','+1.5 ولاء الجيش و+2% قوة عسكرية لكل مستوى','[{"t":"ind.army_loyalty","v":1.5}]')
on conflict (track) do nothing;
insert into public.game_settings (key, value) values ('v2.rsch_base_rp','100'),('v2.rsch_rp_growth','1.6'),('v2.rsch_base_gold','2000'),('v2.rsch_gold_growth','1.5'),('v2.rsch_pool_cap','2000')
on conflict (key) do nothing;

-- معدل نقاط البحث/س: ميزانية البحث + البنية التعليمية والاتصالات + الجامعة الوطنية
create or replace function public.v2_rp_rate(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select 5 + 3 * coalesce((select (bud ->> 'rsch')::numeric from v2_fin where empire_id = p_empire), 5)
    + 4 * v2_infra_lvl(p_empire, 'edu') + 3 * v2_infra_lvl(p_empire, 'tele')
    + case when exists (select 1 from v2_projects where empire_id = p_empire and proj = 'natuniv' and state = 'done') then 10 else 0 end $$;

create or replace function public.v2_mil_mult(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select 1 + 0.02 * coalesce((select level from v2_rsch where empire_id = p_empire and track = 'military'), 0) $$;

create or replace function public.v2_rsch_settle(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
declare pl v2_rsch_pool; h numeric;
begin
  insert into v2_rsch_pool (empire_id) values (p_empire) on conflict do nothing;
  select * into pl from v2_rsch_pool where empire_id = p_empire for update;
  h := least(48, floor(extract(epoch from (now() - pl.settled_at)) / 3600));
  if h < 1 then return; end if;
  update v2_rsch_pool set rp = least(v2_num('v2.rsch_pool_cap', 2000), rp + v2_rp_rate(p_empire) * h), settled_at = pl.settled_at + make_interval(hours => h::int) where empire_id = p_empire;
end $$;

create or replace function public.v2_rsch_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); pl v2_rsch_pool;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  perform v2_settle_at(eid, now()); perform v2_gov_settle(eid); perform v2_fin_settle(eid); perform v2_rsch_settle(eid);
  select * into pl from v2_rsch_pool where empire_id = eid;
  return jsonb_build_object('server_time', now(), 'rp', floor(pl.rp), 'rp_h', v2_rp_rate(eid), 'cap', v2_num('v2.rsch_pool_cap', 2000), 'spent', floor(pl.spent), 'mil_mult', v2_mil_mult(eid),
    'gold', (select floor(amount) from empire_resources where empire_id = eid and res_code = 'gold'),
    'tracks', (select jsonb_agg(jsonb_build_object('track', d.track, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar, 'level', coalesce(r.level, 0),
        'rp_cost', ceil(v2_num('v2.rsch_base_rp', 100) * power(v2_num('v2.rsch_rp_growth', 1.6), coalesce(r.level, 0))),
        'gold_cost', ceil(v2_num('v2.rsch_base_gold', 2000) * power(v2_num('v2.rsch_gold_growth', 1.5), coalesce(r.level, 0)))) order by d.ord)
      from v2_rsch_defs d left join v2_rsch r on r.track = d.track and r.empire_id = eid));
end $$;

create or replace function public.v2_rsch_up(p_track text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; d v2_rsch_defs; lvl int; rpc numeric; gc numeric; pl v2_rsch_pool; e jsonb; mods jsonb := '[]'; inds jsonb := '[]'; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('rsch_up', p_idem); if cached is not null then return cached; end if;
  select * into d from v2_rsch_defs where track = p_track; if not found then raise exception 'TRACK_UNKNOWN'; end if;
  perform v2_rsch_settle(eid);
  select coalesce(level, 0) into lvl from v2_rsch where empire_id = eid and track = p_track; lvl := coalesce(lvl, 0);
  if lvl >= 10 then raise exception 'MAX_LEVEL'; end if;
  rpc := ceil(v2_num('v2.rsch_base_rp', 100) * power(v2_num('v2.rsch_rp_growth', 1.6), lvl));
  gc := ceil(v2_num('v2.rsch_base_gold', 2000) * power(v2_num('v2.rsch_gold_growth', 1.5), lvl));
  select * into pl from v2_rsch_pool where empire_id = eid for update;
  if pl.rp < rpc then raise exception 'INSUFFICIENT_RP'; end if;
  perform v2_gov_pay(eid, gc);
  update v2_rsch_pool set rp = rp - rpc, spent = spent + rpc where empire_id = eid;
  insert into v2_rsch (empire_id, track, level) values (eid, p_track, 1) on conflict (empire_id, track) do update set level = v2_rsch.level + 1;
  delete from v2_effect_instances where empire_id = eid and source = 'rsch:' || p_track;
  for e in select * from jsonb_array_elements(d.fx) loop
    if (e ->> 't') like 'mod.%' then
      insert into v2_effect_instances (empire_id, target, value, source, expires_at) values (eid, e ->> 't', (e ->> 'v')::numeric * (lvl + 1), 'rsch:' || p_track, now() + interval '3650 days');
    else inds := inds || jsonb_build_array(e); end if;
  end loop;
  if jsonb_array_length(inds) > 0 then perform v2_gov_fx(eid, inds, 'rsch:' || p_track || ':ind', 1); end if;
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'research', jsonb_build_object('track', p_track, 'level', lvl + 1));
  insert into audit_log (actor, action, detail) values (uid, 'v2.rsch_up', jsonb_build_object('empire', eid, 'track', p_track, 'to', lvl + 1, 'rp', rpc, 'gold', gc));
  out := jsonb_build_object('ok', true, 'level', lvl + 1); insert into v2_idem values (uid, 'rsch_up', p_idem, out); return out;
end $$;

do $$ declare f text; begin
  foreach f in array array['v2_rp_rate(uuid)','v2_mil_mult(uuid)','v2_rsch_settle(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['v2_rsch_state()','v2_rsch_up(text,text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
commit;
