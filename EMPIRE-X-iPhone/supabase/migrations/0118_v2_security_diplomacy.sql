-- EMPIRE X 2.0 — 0118: الأمن الوطني والمخابرات والدبلوماسية والمنظمات الدولية، مترابطة مع الجيش والاقتصاد والسياسة والأبحاث.
-- لا حذف بيانات لاعبين. التراجع: rollback/rollback_0118.sql
begin;

-- ===== السمعة والعلاقات =====
create table if not exists public.v2_rep (empire_id uuid primary key references public.empires(id) on delete cascade, rep numeric not null default 50 check (rep between 0 and 100));
create table if not exists public.v2_rel (a uuid not null references public.empires(id) on delete cascade, b uuid not null references public.empires(id) on delete cascade, score numeric not null default 0 check (score between -100 and 100), primary key (a, b), check (a < b));
create table if not exists public.v2_agreements (id bigserial primary key, a uuid not null references public.empires(id) on delete cascade, b uuid not null references public.empires(id) on delete cascade, kind text not null check (kind in ('trade','defense')), status text not null default 'pending' check (status in ('pending','active','declined','cancelled','expired')), created_at timestamptz not null default now(), ends_at timestamptz, check (a <> b));
create table if not exists public.v2_sanctions (id bigserial primary key, from_empire uuid not null references public.empires(id) on delete cascade, to_empire uuid not null references public.empires(id) on delete cascade, started_at timestamptz not null default now(), expires_at timestamptz not null, active boolean not null default true, check (from_empire <> to_empire));
-- ===== الأمن الداخلي والمخابرات =====
create table if not exists public.v2_secx (empire_id uuid primary key references public.empires(id) on delete cascade, police int not null default 0 check (police between 0 and 10), spy int not null default 0 check (spy between 0 and 10), counter int not null default 0 check (counter between 0 and 10), unrest numeric not null default 10 check (unrest between 0 and 100), settled_at timestamptz not null default now(), last_crack timestamptz);
create table if not exists public.v2_ops (id bigserial primary key, attacker uuid not null references public.empires(id) on delete cascade, target uuid not null references public.empires(id) on delete cascade, kind text not null check (kind in ('recon','sabotage')), ok boolean not null, at timestamptz not null default now());
create table if not exists public.v2_intel_reports (id bigserial primary key, empire_id uuid not null references public.empires(id) on delete cascade, target uuid not null references public.empires(id) on delete cascade, at timestamptz not null default now(), data jsonb not null);
create table if not exists public.v2_threats (id bigserial primary key, empire_id uuid not null references public.empires(id) on delete cascade, kind text not null check (kind in ('spy_caught','spy_unknown','sabotage','riot','sanction')), at timestamptz not null default now(), src uuid, src_known boolean not null default false, traced boolean not null default false);
create table if not exists public.v2_threat_src (threat_id bigint primary key references public.v2_threats(id) on delete cascade, src uuid not null);
-- ===== المنظمات الدولية =====
create table if not exists public.v2_org_defs (code text primary key, ord int, icon text, name_ar text not null, name_en text not null, desc_ar text not null, kinds text[] not null, fee numeric not null default 3000);
create table if not exists public.v2_org_members (org text not null references public.v2_org_defs(code), empire_id uuid not null references public.empires(id) on delete cascade, joined_at timestamptz not null default now(), primary key (org, empire_id));
create table if not exists public.v2_org_motions (id bigserial primary key, org text not null references public.v2_org_defs(code), server_id uuid not null, proposer uuid not null references public.empires(id) on delete cascade, kind text not null check (kind in ('trade_boom','embargo','unity')), target uuid references public.empires(id) on delete cascade, ends_at timestamptz not null, status text not null default 'open' check (status in ('open','passed','failed','void')), yes int not null default 0, no int not null default 0);
create table if not exists public.v2_org_votes (motion bigint not null references public.v2_org_motions(id) on delete cascade, empire_id uuid not null references public.empires(id) on delete cascade, yes boolean not null, primary key (motion, empire_id));

do $$ declare t text; begin
 foreach t in array array['v2_rep','v2_rel','v2_agreements','v2_sanctions','v2_secx','v2_ops','v2_intel_reports','v2_threats','v2_threat_src','v2_org_defs','v2_org_members','v2_org_motions','v2_org_votes'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t);
  if t <> 'v2_threat_src' then execute format('grant select on public.%I to authenticated', t); end if;
 end loop;
 create policy v2_rep_r on public.v2_rep for select to authenticated using (true);
 create policy v2_rel_r on public.v2_rel for select to authenticated using (a = public.v2_my_empire() or b = public.v2_my_empire());
 create policy v2_agr_r on public.v2_agreements for select to authenticated using (a = public.v2_my_empire() or b = public.v2_my_empire());
 create policy v2_sanc_r on public.v2_sanctions for select to authenticated using (true);
 create policy v2_secx_r on public.v2_secx for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_ops_r on public.v2_ops for select to authenticated using (attacker = public.v2_my_empire());
 create policy v2_ir_r on public.v2_intel_reports for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_thr_r on public.v2_threats for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_orgd_r on public.v2_org_defs for select to authenticated using (true);
 create policy v2_orgm_r on public.v2_org_members for select to authenticated using (true);
 create policy v2_orgmo_r on public.v2_org_motions for select to authenticated using (true);
 create policy v2_orgv_r on public.v2_org_votes for select to authenticated using (empire_id = public.v2_my_empire());
end $$;

insert into public.v2_org_defs (code, ord, icon, name_ar, name_en, desc_ar, kinds, fee) values
 ('council', 1, '🏛️', 'مجلس الأمن الدولي', 'Security Council', 'عقوبات جماعية (حظر) على المعتدين وتعزيز الاستقرار', array['embargo','unity'], 3000),
 ('wto', 2, '⚖️', 'منظمة التجارة العالمية', 'Trade Organization', 'قرارات انتعاش تجاري وحظر تجاري', array['trade_boom','embargo'], 3000),
 ('union', 3, '🤝', 'الاتحاد الاقتصادي', 'Economic Union', 'انتعاش وتضامن بين الأعضاء', array['trade_boom','unity'], 3000)
on conflict (code) do nothing;
insert into public.game_settings (key, value) values ('v2.sanction_cost','5000'),('v2.sanction_hours','48'),('v2.sanction_max','3'),('v2.agree_days','7'),('v2.agree_max','3'),('v2.spy_base_gold','3000'),('v2.recon_cost','500'),('v2.sabotage_cost','3000'),('v2.crack_cost','4000'),('v2.org_vote_h','12'),('v2.org_quorum','2'),('v2.org_motion_cost','1500'),('v2.org_min_rep','35'),('v2.org_min_hq','3')
on conflict (key) do nothing;

-- ===== أدوات داخلية =====
create or replace function public.v2_fx_put(p_empire uuid, p_target text, p_value numeric, p_source text, p_until timestamptz) returns void language plpgsql security definer set search_path = public as $$
begin
 delete from v2_effect_instances where empire_id = p_empire and source = p_source;
 if p_value <> 0 then insert into v2_effect_instances (empire_id, target, value, source, expires_at) values (p_empire, p_target, p_value, p_source, p_until); end if;
end $$;
create or replace function public.v2_rep_add(p_empire uuid, p_d numeric) returns void language plpgsql security definer set search_path = public as $$
declare r numeric;
begin
 insert into v2_rep (empire_id, rep) values (p_empire, least(100, greatest(0, 50 + p_d))) on conflict (empire_id) do update set rep = least(100, greatest(0, v2_rep.rep + p_d)) returning rep into r;
 perform v2_fx_put(p_empire, 'mod.tax_mult', (r - 50) / 1000, 'dip:rep', now() + interval '3650 days');
end $$;
create or replace function public.v2_rel_add(p_x uuid, p_y uuid, p_d numeric) returns void language plpgsql security definer set search_path = public as $$
begin
 insert into v2_rel (a, b, score) values (least(p_x, p_y), greatest(p_x, p_y), least(100, greatest(-100, p_d))) on conflict (a, b) do update set score = least(100, greatest(-100, v2_rel.score + p_d));
end $$;
create or replace function public.v2_rel_of(p_x uuid, p_y uuid) returns numeric language sql stable security definer set search_path = public as $$ select coalesce((select score from v2_rel where a = least(p_x, p_y) and b = greatest(p_x, p_y)), 0) $$;
create or replace function public.v2_rep_of(p_empire uuid) returns numeric language sql stable security definer set search_path = public as $$ select coalesce((select rep from v2_rep where empire_id = p_empire), 50) $$;

-- السمعة والعلاقات تتأثران بالأفعال العسكرية والمساعدات تلقائيًا (دون تعديل v2_attack)
create or replace function public.v2_trg_battle() returns trigger language plpgsql security definer set search_path = public as $$
begin
 perform v2_rel_add(new.attacker, new.defender, -25);
 perform v2_rep_add(new.attacker, case when new.win then -2 else -1 end);
 perform v2_rep_add(new.defender, 1);
 return new;
end $$;
create or replace trigger v2_battle_dip after insert on public.v2_battles for each row execute function public.v2_trg_battle();
create or replace function public.v2_trg_aid() returns trigger language plpgsql security definer set search_path = public as $$
begin
 perform v2_rel_add(new.from_empire, new.to_empire, 5); perform v2_rep_add(new.from_empire, 1); return new;
end $$;
create or replace trigger v2_aid_dip after insert on public.v2_aid_log for each row execute function public.v2_trg_aid();

-- التحالف الدفاعي يُعدّ تحالفًا: يمنع الهجوم المتبادل ويسمح بالعمليات المشتركة
create or replace function public.v2_allied(x uuid, y uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from v2_alliance_members m1 join v2_alliance_members m2 on m1.alliance_id = m2.alliance_id where m1.empire_id = x and m2.empire_id = y)
      or exists (select 1 from v2_treaties t where t.status = 'active' and t.ends_at > now() and ((t.a = x and t.b = y) or (t.a = y and t.b = x)))
      or exists (select 1 from v2_agreements g where g.kind = 'defense' and g.status = 'active' and g.ends_at > now() and ((g.a = x and g.b = y) or (g.a = y and g.b = x))) $$;

create or replace function public.v2_agree_fx(p_empire uuid) returns void language plpgsql security definer set search_path = public as $$
declare n int; mx timestamptz;
begin
 select count(*), max(ends_at) into n, mx from (select ends_at from v2_agreements where kind = 'trade' and status = 'active' and ends_at > now() and (a = p_empire or b = p_empire) order by ends_at desc limit 3) x;
 perform v2_fx_put(p_empire, 'mod.tax_mult', 0.03 * n, 'dip:trade', coalesce((select min(ends_at) from v2_agreements where kind = 'trade' and status = 'active' and ends_at > now() and (a = p_empire or b = p_empire)), now()));
end $$;
create or replace function public.v2_dip_lazy(p_empire uuid) returns void language plpgsql security definer set search_path = public as $$
declare g record;
begin
 for g in update v2_agreements set status = 'expired' where status = 'active' and ends_at <= now() and (a = p_empire or b = p_empire) returning a, b loop
  perform v2_agree_fx(g.a); perform v2_agree_fx(g.b);
 end loop;
 update v2_sanctions set active = false where active and expires_at <= now() and (from_empire = p_empire or to_empire = p_empire);
end $$;

-- ===== الأمن الداخلي (كل ساعة) =====
create or replace function public.v2_secx_settle(p_empire uuid) returns void language plpgsql security definer set search_path = public as $$
declare sx v2_secx; h int; i int; s empire_state; secpct numeric; rl int; delta numeric; riot boolean := false;
begin
 insert into v2_secx (empire_id) values (p_empire) on conflict do nothing;
 select * into sx from v2_secx where empire_id = p_empire for update;
 h := least(12, floor(extract(epoch from (now() - sx.settled_at)) / 3600)); if h < 1 then return; end if;
 secpct := coalesce((select (bud ->> 'sec')::numeric from v2_fin where empire_id = p_empire), 10);
 rl := coalesce((select level from v2_rsch where empire_id = p_empire and track = 'security'), 0);
 for i in 1..h loop
  select * into s from empire_state where empire_id = p_empire;
  delta := (50 - s.stability) / 10 + (50 - s.army_loyalty) / 20 + (case when exists (select 1 from v2_sanctions where to_empire = p_empire and active and expires_at > now()) then 1 else 0 end) - sx.police * 0.8 - 0.1 * secpct - 0.5 * rl;
  sx.unrest := least(100, greatest(0, sx.unrest + delta));
  if sx.unrest > 60 then riot := true; perform v2_ind_add(p_empire, 'stability', -1); perform v2_ind_add(p_empire, 'satisfaction', -0.5); end if;
 end loop;
 update v2_secx set unrest = sx.unrest, settled_at = sx.settled_at + make_interval(hours => h) where empire_id = p_empire;
 if riot then
  perform v2_fx_put(p_empire, 'mod.prod_mult', -0.03, 'secx:riot', now() + interval '2 hours');
  insert into v2_threats (empire_id, kind) values (p_empire, 'riot');
 end if;
end $$;

create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform v2_settle_core(p_empire, p_now);
  perform v2_ind_settle(p_empire);
  perform v2_mil_upkeep(p_empire);
  perform v2_secx_settle(p_empire);
end $$;

-- ===== واجهات الدبلوماسية =====
create or replace function public.v2_dip_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 perform 1 from empire_state where empire_id = eid for update; perform v2_settle_at(eid, now()); perform v2_dip_lazy(eid);
 select server_id into sv from empires where id = eid;
 return jsonb_build_object('rep', v2_rep_of(eid), 'rep_fx', round((v2_rep_of(eid) - 50) / 10, 1),
  'sanctions_out', (select count(*) from v2_sanctions where from_empire = eid and active and expires_at > now()),
  'sanctioned', exists (select 1 from v2_sanctions where to_empire = eid and active and expires_at > now()),
  'empires', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name, 'flag', e.flag, 'power', s.power, 'protected', s.protection_state in ('active','expiring'),
     'rel', v2_rel_of(eid, e.id), 'rep', v2_rep_of(e.id), 'allied', v2_allied(eid, e.id),
     'sanctioned_by_me', exists (select 1 from v2_sanctions z where z.from_empire = eid and z.to_empire = e.id and z.active and z.expires_at > now()),
     'trade', exists (select 1 from v2_agreements g where g.kind = 'trade' and g.status = 'active' and g.ends_at > now() and ((g.a = eid and g.b = e.id) or (g.a = e.id and g.b = eid))),
     'defense', exists (select 1 from v2_agreements g where g.kind = 'defense' and g.status = 'active' and g.ends_at > now() and ((g.a = eid and g.b = e.id) or (g.a = e.id and g.b = eid)))) order by s.power desc), '[]')
    from (select * from empires where server_id = sv and id <> eid limit 60) e join empire_state s on s.empire_id = e.id),
  'incoming', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'kind', g.kind, 'from', e.name)), '[]') from v2_agreements g join empires e on e.id = g.a where g.b = eid and g.status = 'pending'),
  'active', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'kind', g.kind, 'with', e.name, 'ends_at', g.ends_at)), '[]') from v2_agreements g join empires e on e.id = (case when g.a = eid then g.b else g.a end) where g.status = 'active' and g.ends_at > now() and (g.a = eid or g.b = eid)));
end $$;

create or replace function public.v2_agree_propose(p_target uuid, p_kind text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; v_id bigint;
begin
 select * into uid, eid, cached from v2_fin_idem('agree_propose', p_idem); if cached is not null then return cached; end if;
 if p_kind not in ('trade','defense') then raise exception 'KIND_INVALID'; end if;
 if p_target = eid then raise exception 'SELF_ATTACK'; end if;
 if (select server_id from empires where id = p_target) is distinct from (select server_id from empires where id = eid) then raise exception 'TARGET_INVALID'; end if;
 if exists (select 1 from v2_sanctions where active and expires_at > now() and ((from_empire = eid and to_empire = p_target) or (from_empire = p_target and to_empire = eid))) then raise exception 'SANCTIONED'; end if;
 if v2_rel_of(eid, p_target) < -20 then raise exception 'RELATIONS_TOO_LOW'; end if;
 if exists (select 1 from v2_agreements where kind = p_kind and status in ('pending','active') and ((a = eid and b = p_target) or (a = p_target and b = eid)) and (status = 'pending' or ends_at > now())) then raise exception 'ALREADY_EXISTS'; end if;
 if (select count(*) from v2_agreements where kind = p_kind and status = 'active' and ends_at > now() and (a = eid or b = eid)) >= v2_num('v2.agree_max', 3) then raise exception 'AGREEMENT_LIMIT'; end if;
 insert into v2_agreements (a, b, kind) values (eid, p_target, p_kind) returning v2_agreements.id into v_id;
 out := jsonb_build_object('ok', true, 'id', v_id); insert into v2_idem values (uid, 'agree_propose', p_idem, out); return out;
end $$;
create or replace function public.v2_agree_respond(p_id bigint, p_accept boolean, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; g v2_agreements; out jsonb;
begin
 select * into uid, eid, cached from v2_fin_idem('agree_respond', p_idem); if cached is not null then return cached; end if;
 select * into g from v2_agreements where id = p_id and b = eid and status = 'pending' for update; if not found then raise exception 'NOT_FOUND'; end if;
 if p_accept then
  if (select count(*) from v2_agreements where kind = g.kind and status = 'active' and ends_at > now() and (a = eid or b = eid)) >= v2_num('v2.agree_max', 3) then raise exception 'AGREEMENT_LIMIT'; end if;
  update v2_agreements set status = 'active', ends_at = now() + make_interval(days => v2_num('v2.agree_days', 7)::int) where id = p_id;
  perform v2_rel_add(g.a, g.b, 15); perform v2_rep_add(g.a, 1); perform v2_rep_add(g.b, 1);
  if g.kind = 'trade' then perform v2_agree_fx(g.a); perform v2_agree_fx(g.b); end if;
 else update v2_agreements set status = 'declined' where id = p_id; end if;
 out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'agree_respond', p_idem, out); return out;
end $$;
create or replace function public.v2_agree_cancel(p_id bigint, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; g v2_agreements; out jsonb;
begin
 select * into uid, eid, cached from v2_fin_idem('agree_cancel', p_idem); if cached is not null then return cached; end if;
 select * into g from v2_agreements where id = p_id and (a = eid or b = eid) and status = 'active' for update; if not found then raise exception 'NOT_FOUND'; end if;
 update v2_agreements set status = 'cancelled' where id = p_id;
 perform v2_rel_add(g.a, g.b, -10); perform v2_rep_add(eid, -2); perform v2_agree_fx(g.a); perform v2_agree_fx(g.b);
 out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'agree_cancel', p_idem, out); return out;
end $$;

create or replace function public.v2_sanction(p_target uuid, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; hrs int := v2_num('v2.sanction_hours', 48)::int; sid bigint;
begin
 select * into uid, eid, cached from v2_fin_idem('sanction', p_idem); if cached is not null then return cached; end if;
 if p_target = eid then raise exception 'SELF_ATTACK'; end if;
 if (select server_id from empires where id = p_target) is distinct from (select server_id from empires where id = eid) then raise exception 'TARGET_INVALID'; end if;
 if v2_is_protected(eid) then raise exception 'ATTACKER_PROTECTED'; end if;
 if v2_is_protected(p_target) then raise exception 'TARGET_PROTECTED'; end if;
 if v2_allied(eid, p_target) then raise exception 'ALLIED_TARGET'; end if;
 if exists (select 1 from v2_sanctions where from_empire = eid and to_empire = p_target and active and expires_at > now()) then raise exception 'ALREADY_EXISTS'; end if;
 if (select count(*) from v2_sanctions where from_empire = eid and active and expires_at > now()) >= v2_num('v2.sanction_max', 3) then raise exception 'SANCTION_LIMIT'; end if;
 perform v2_gov_pay(eid, v2_num('v2.sanction_cost', 5000));
 insert into v2_sanctions (from_empire, to_empire, expires_at) values (eid, p_target, now() + make_interval(hours => hrs)) returning id into sid;
 perform v2_fx_put(p_target, 'mod.tax_mult', -0.03 * least(3, (select count(*) from v2_sanctions where to_empire = p_target and active and expires_at > now())), 'dip:sanctioned', now() + make_interval(hours => hrs));
 perform v2_rel_add(eid, p_target, -30); perform v2_rep_add(eid, -1);
 insert into v2_threats (empire_id, kind, src, src_known) values (p_target, 'sanction', eid, true);
 out := jsonb_build_object('ok', true, 'id', sid); insert into v2_idem values (uid, 'sanction', p_idem, out); return out;
end $$;
create or replace function public.v2_sanction_lift(p_target uuid, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; n int;
begin
 select * into uid, eid, cached from v2_fin_idem('sanction_lift', p_idem); if cached is not null then return cached; end if;
 update v2_sanctions set active = false where from_empire = eid and to_empire = p_target and active; get diagnostics n = row_count; if n = 0 then raise exception 'NOT_FOUND'; end if;
 perform v2_fx_put(p_target, 'mod.tax_mult', -0.03 * least(3, (select count(*) from v2_sanctions where to_empire = p_target and active and expires_at > now())), 'dip:sanctioned', now() + interval '48 hours');
 perform v2_rel_add(eid, p_target, 10);
 out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'sanction_lift', p_idem, out); return out;
end $$;

-- ===== واجهات الأمن والمخابرات =====
create or replace function public.v2_sec_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sx v2_secx; rl int;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 perform 1 from empire_state where empire_id = eid for update; perform v2_settle_at(eid, now());
 select * into sx from v2_secx where empire_id = eid; rl := coalesce((select level from v2_rsch where empire_id = eid and track = 'security'), 0);
 return jsonb_build_object('police', sx.police, 'spy', sx.spy, 'counter', sx.counter, 'unrest', round(sx.unrest), 'riot', sx.unrest > 60, 'rsch_security', rl,
  'sec_budget', coalesce((select (bud ->> 'sec')::numeric from v2_fin where empire_id = eid), 10), 'counter_eff', sx.counter + 0.5 * rl,
  'costs', jsonb_build_object('police', ceil(v2_num('v2.spy_base_gold', 3000) * power(1.5, sx.police)), 'spy', ceil(v2_num('v2.spy_base_gold', 3000) * power(1.5, sx.spy)), 'counter', ceil(v2_num('v2.spy_base_gold', 3000) * power(1.5, sx.counter)), 'crackdown', v2_num('v2.crack_cost', 4000), 'recon', v2_num('v2.recon_cost', 500), 'sabotage', v2_num('v2.sabotage_cost', 3000)),
  'crack_ready', sx.last_crack is null or sx.last_crack < now() - interval '6 hours',
  'threats', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'kind', t.kind, 'at', t.at, 'src', case when t.src_known then (select name from empires where id = t.src) else null end, 'traced', t.traced) order by t.id desc), '[]') from (select * from v2_threats where empire_id = eid order by id desc limit 15) t),
  'reports', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'target', (select name from empires where id = r.target), 'at', r.at, 'data', r.data) order by r.id desc), '[]') from (select * from v2_intel_reports where empire_id = eid order by id desc limit 5) r),
  'targets', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name, 'protected', s.protection_state in ('active','expiring'), 'allied', v2_allied(eid, e.id))), '[]') from (select * from empires where server_id = (select server_id from empires where id = eid) and id <> eid limit 40) e join empire_state s on s.empire_id = e.id));
end $$;

create or replace function public.v2_secx_up(p_kind text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; lvl int; sx v2_secx;
begin
 select * into uid, eid, cached from v2_fin_idem('secx_up', p_idem); if cached is not null then return cached; end if;
 if p_kind not in ('police','spy','counter') then raise exception 'KIND_INVALID'; end if;
 perform v2_secx_settle(eid); select * into sx from v2_secx where empire_id = eid for update;
 lvl := case p_kind when 'police' then sx.police when 'spy' then sx.spy else sx.counter end; if lvl >= 10 then raise exception 'MAX_LEVEL'; end if;
 perform v2_gov_pay(eid, ceil(v2_num('v2.spy_base_gold', 3000) * power(1.5, lvl)));
 execute format('update v2_secx set %I = %I + 1 where empire_id = $1', p_kind, p_kind) using eid;
 out := jsonb_build_object('ok', true, 'level', lvl + 1); insert into v2_idem values (uid, 'secx_up', p_idem, out); return out;
end $$;
create or replace function public.v2_crackdown(p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; sx v2_secx;
begin
 select * into uid, eid, cached from v2_fin_idem('crackdown', p_idem); if cached is not null then return cached; end if;
 perform v2_secx_settle(eid); select * into sx from v2_secx where empire_id = eid for update;
 if sx.last_crack is not null and sx.last_crack > now() - interval '6 hours' then raise exception 'COOLDOWN'; end if;
 perform v2_gov_pay(eid, v2_num('v2.crack_cost', 4000));
 update v2_secx set unrest = greatest(0, unrest - 25), last_crack = now() where empire_id = eid;
 perform v2_ind_add(eid, 'satisfaction', -3);
 out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'crackdown', p_idem, out); return out;
end $$;

create or replace function public.v2_spy(p_target uuid, p_op text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; sa v2_secx; sd v2_secx; cnt numeric; p numeric; ok boolean; cost numeric; cd interval; tid bigint; seen boolean; rep jsonb; noise numeric;
begin
 select * into uid, eid, cached from v2_fin_idem('spy', p_idem); if cached is not null then return cached; end if;
 if p_op not in ('recon','sabotage') then raise exception 'KIND_INVALID'; end if;
 if p_target = eid then raise exception 'SELF_ATTACK'; end if;
 if (select server_id from empires where id = p_target) is distinct from (select server_id from empires where id = eid) then raise exception 'TARGET_INVALID'; end if;
 if v2_is_protected(eid) then raise exception 'ATTACKER_PROTECTED'; end if;
 if v2_is_protected(p_target) then raise exception 'TARGET_PROTECTED'; end if;
 if v2_allied(eid, p_target) then raise exception 'ALLIED_TARGET'; end if;
 perform v2_settle_at(p_target, now()); perform v2_secx_settle(eid); perform v2_secx_settle(p_target);
 select * into sa from v2_secx where empire_id = eid; select * into sd from v2_secx where empire_id = p_target;
 if sa.spy < (case p_op when 'recon' then 1 else 2 end) then raise exception 'SPY_LEVEL'; end if;
 cd := case p_op when 'recon' then interval '30 minutes' else interval '2 hours' end;
 if exists (select 1 from v2_ops where attacker = eid and target = p_target and kind = p_op and at > now() - cd) then raise exception 'COOLDOWN'; end if;
 cost := case p_op when 'recon' then v2_num('v2.recon_cost', 500) else v2_num('v2.sabotage_cost', 3000) end;
 perform v2_gov_pay(eid, cost);
 cnt := sd.counter + 0.5 * coalesce((select level from v2_rsch where empire_id = p_target and track = 'security'), 0);
 p := case p_op when 'recon' then least(0.9, greatest(0.1, 0.55 + 0.06 * (sa.spy - cnt))) else least(0.8, greatest(0.1, 0.40 + 0.05 * (sa.spy - cnt))) end;
 ok := random() < p;
 insert into v2_ops (attacker, target, kind, ok) values (eid, p_target, p_op, ok);
 if ok then
  if p_op = 'recon' then
   noise := greatest(0, 0.25 - 0.025 * sa.spy);
   rep := jsonb_build_object('troops', (select coalesce(jsonb_object_agg(code, round(n * (1 + (random() - 0.5) * 2 * noise))), '{}') from v2_troops where empire_id = p_target),
     'gold', (select round(amount * (1 + (random() - 0.5) * 2 * noise)) from empire_resources where empire_id = p_target and res_code = 'gold'),
     'morale', (select round(morale) from v2_morale where empire_id = p_target), 'unrest', round(sd.unrest),
     'forts', (select coalesce(jsonb_object_agg(code, level), '{}') from v2_fort where empire_id = p_target), 'hq', (select hq_level from empire_state where empire_id = p_target), 'accuracy', round(100 * (1 - noise)));
   insert into v2_intel_reports (empire_id, target, data) values (eid, p_target, rep);
  else
   perform v2_fx_put(p_target, 'mod.prod_mult', -0.05, 'sab:' || eid::text, now() + interval '2 hours');
   update v2_secx set unrest = least(100, unrest + 10) where empire_id = p_target;
   perform v2_rel_add(eid, p_target, -20);
   insert into v2_threats (empire_id, kind) values (p_target, 'sabotage') returning id into tid; insert into v2_threat_src values (tid, eid);
  end if;
  seen := random() < least(0.8, 0.08 * cnt);
  if seen and p_op = 'recon' then insert into v2_threats (empire_id, kind) values (p_target, 'spy_unknown') returning id into tid; insert into v2_threat_src values (tid, eid); end if;
 else
  perform v2_rel_add(eid, p_target, -20); perform v2_rep_add(eid, -3);
  insert into v2_threats (empire_id, kind, src, src_known) values (p_target, 'spy_caught', eid, true);
 end if;
 out := jsonb_build_object('ok', true, 'success', ok, 'op', p_op, 'chance', round(p, 2), 'report', rep); insert into v2_idem values (uid, 'spy', p_idem, out); return out;
end $$;

create or replace function public.v2_threat_trace(p_id bigint, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; t v2_threats; sx v2_secx; p numeric; v_src uuid; hit boolean;
begin
 select * into uid, eid, cached from v2_fin_idem('threat_trace', p_idem); if cached is not null then return cached; end if;
 select * into t from v2_threats where id = p_id and empire_id = eid for update; if not found then raise exception 'NOT_FOUND'; end if;
 if t.traced or t.src_known then raise exception 'ALREADY_EXISTS'; end if;
 select src into v_src from v2_threat_src where threat_id = p_id; if v_src is null then raise exception 'NOT_FOUND'; end if;
 perform v2_gov_pay(eid, 1000); select * into sx from v2_secx where empire_id = eid;
 p := least(0.9, 0.4 + 0.05 * (sx.counter + 0.5 * coalesce((select level from v2_rsch where empire_id = eid and track = 'security'), 0)));
 hit := random() < p; update v2_threats set traced = true, src = case when hit then v_src else null end, src_known = hit where id = p_id;
 out := jsonb_build_object('ok', true, 'found', hit, 'src', case when hit then (select name from empires where id = v_src) else null end);
 insert into v2_idem values (uid, 'threat_trace', p_idem, out); return out;
end $$;

-- ===== المنظمات الدولية =====
create or replace function public.v2_org_lazy(p_empire uuid) returns void language plpgsql security definer set search_path = public as $$
declare m v2_org_motions; y int; n int; q int := v2_num('v2.org_quorum', 2)::int; pass boolean; mem record; sv uuid;
begin
 select server_id into sv from empires where id = p_empire;
 for m in select * from v2_org_motions where status = 'open' and server_id = sv and (ends_at <= now() or (select count(*) from v2_org_votes where motion = v2_org_motions.id) >= (select count(*) from v2_org_members om join empires e on e.id = om.empire_id where om.org = v2_org_motions.org and e.server_id = sv)) for update loop
  select count(*) filter (where yes), count(*) filter (where not yes) into y, n from v2_org_votes where motion = m.id;
  pass := (y + n) >= q and (case when m.kind = 'embargo' then y * 3 >= (y + n) * 2 else y > n end);
  if m.kind = 'embargo' and (m.target is null or v2_is_protected(m.target)) then pass := false; end if;
  update v2_org_motions set status = case when pass then 'passed' else 'failed' end, yes = y, no = n where id = m.id;
  if pass then
   if m.kind = 'trade_boom' then for mem in select om.empire_id from v2_org_members om join empires e on e.id = om.empire_id where om.org = m.org and e.server_id = sv loop perform v2_fx_put(mem.empire_id, 'mod.tax_mult', 0.02, 'orgm:' || m.id, now() + interval '24 hours'); end loop;
   elsif m.kind = 'unity' then for mem in select om.empire_id from v2_org_members om join empires e on e.id = om.empire_id where om.org = m.org and e.server_id = sv loop perform v2_ind_add(mem.empire_id, 'stability', 2); end loop;
   else perform v2_fx_put(m.target, 'mod.tax_mult', -0.05, 'orgm:' || m.id, now() + interval '24 hours'); perform v2_rep_add(m.target, -4); perform v2_ind_add(m.target, 'stability', -2);
        insert into v2_threats (empire_id, kind, src, src_known) values (m.target, 'sanction', null, false); end if;
  end if;
 end loop;
end $$;
create or replace function public.v2_org_fx(p_empire uuid) returns void language plpgsql security definer set search_path = public as $$
declare n int;
begin select count(*) into n from v2_org_members where empire_id = p_empire; perform v2_fx_put(p_empire, 'mod.tax_mult', 0.01 * least(3, n), 'org:member', now() + interval '3650 days'); end $$;

create or replace function public.v2_org_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 perform 1 from empire_state where empire_id = eid for update; perform v2_settle_at(eid, now()); perform v2_org_lazy(eid); select server_id into sv from empires where id = eid;
 return jsonb_build_object('rep', v2_rep_of(eid), 'hq', (select hq_level from empire_state where empire_id = eid), 'min_rep', v2_num('v2.org_min_rep', 35), 'min_hq', v2_num('v2.org_min_hq', 3), 'motion_cost', v2_num('v2.org_motion_cost', 1500),
  'orgs', (select jsonb_agg(jsonb_build_object('code', d.code, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar, 'kinds', d.kinds, 'fee', d.fee,
     'member', exists (select 1 from v2_org_members m where m.org = d.code and m.empire_id = eid),
     'members', (select count(*) from v2_org_members m join empires e on e.id = m.empire_id where m.org = d.code and e.server_id = sv),
     'motions', (select coalesce(jsonb_agg(jsonb_build_object('id', mo.id, 'kind', mo.kind, 'target', (select name from empires where id = mo.target), 'ends_at', mo.ends_at, 'status', mo.status, 'yes', mo.yes, 'no', mo.no,
        'my_vote', (select case when v.yes then 'yes' else 'no' end from v2_org_votes v where v.motion = mo.id and v.empire_id = eid), 'live_yes', (select count(*) from v2_org_votes v where v.motion = mo.id and v.yes), 'live_no', (select count(*) from v2_org_votes v where v.motion = mo.id and not v.yes)) order by mo.id desc), '[]')
        from (select * from v2_org_motions where org = d.code and server_id = sv order by id desc limit 6) mo)) order by d.ord) from v2_org_defs d),
  'targets', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name)), '[]') from (select * from empires where server_id = sv and id <> eid limit 40) e join empire_state s on s.empire_id = e.id where s.protection_state not in ('active','expiring')));
end $$;
create or replace function public.v2_org_join(p_code text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; d v2_org_defs;
begin
 select * into uid, eid, cached from v2_fin_idem('org_join', p_idem); if cached is not null then return cached; end if;
 select * into d from v2_org_defs where code = p_code; if not found then raise exception 'ORG_UNKNOWN'; end if;
 if exists (select 1 from v2_org_members where org = p_code and empire_id = eid) then raise exception 'ALREADY_EXISTS'; end if;
 if (select hq_level from empire_state where empire_id = eid) < v2_num('v2.org_min_hq', 3) then raise exception 'HQ_TOO_LOW'; end if;
 if v2_rep_of(eid) < v2_num('v2.org_min_rep', 35) then raise exception 'REPUTATION_TOO_LOW'; end if;
 perform v2_gov_pay(eid, d.fee); insert into v2_org_members (org, empire_id) values (p_code, eid); perform v2_org_fx(eid); perform v2_rep_add(eid, 1);
 out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'org_join', p_idem, out); return out;
end $$;
create or replace function public.v2_org_leave(p_code text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; n int;
begin
 select * into uid, eid, cached from v2_fin_idem('org_leave', p_idem); if cached is not null then return cached; end if;
 delete from v2_org_members where org = p_code and empire_id = eid; get diagnostics n = row_count; if n = 0 then raise exception 'NOT_FOUND'; end if;
 perform v2_org_fx(eid); out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'org_leave', p_idem, out); return out;
end $$;
create or replace function public.v2_org_propose(p_code text, p_kind text, p_target uuid, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; d v2_org_defs; mid bigint;
begin
 select * into uid, eid, cached from v2_fin_idem('org_propose', p_idem); if cached is not null then return cached; end if;
 select * into d from v2_org_defs where code = p_code; if not found then raise exception 'ORG_UNKNOWN'; end if;
 if not exists (select 1 from v2_org_members where org = p_code and empire_id = eid) then raise exception 'NOT_MEMBER'; end if;
 if not (p_kind = any (d.kinds)) then raise exception 'KIND_INVALID'; end if;
 if p_kind = 'embargo' then
  if p_target is null or p_target = eid then raise exception 'TARGET_INVALID'; end if;
  if (select server_id from empires where id = p_target) is distinct from (select server_id from empires where id = eid) then raise exception 'TARGET_INVALID'; end if;
  if v2_is_protected(p_target) then raise exception 'TARGET_PROTECTED'; end if;
 else p_target := null; end if;
 if exists (select 1 from v2_org_motions where org = p_code and proposer = eid and status = 'open') then raise exception 'ALREADY_EXISTS'; end if;
 perform v2_gov_pay(eid, v2_num('v2.org_motion_cost', 1500));
 insert into v2_org_motions (org, server_id, proposer, kind, target, ends_at) values (p_code, (select server_id from empires where id = eid), eid, p_kind, p_target, now() + make_interval(hours => v2_num('v2.org_vote_h', 12)::int)) returning id into mid;
 insert into v2_org_votes values (mid, eid, true);
 out := jsonb_build_object('ok', true, 'id', mid); insert into v2_idem values (uid, 'org_propose', p_idem, out); return out;
end $$;
create or replace function public.v2_org_vote(p_motion bigint, p_yes boolean, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; m v2_org_motions;
begin
 select * into uid, eid, cached from v2_fin_idem('org_vote', p_idem); if cached is not null then return cached; end if;
 select * into m from v2_org_motions where id = p_motion and status = 'open' and ends_at > now(); if not found then raise exception 'NOT_FOUND'; end if;
 if not exists (select 1 from v2_org_members where org = m.org and empire_id = eid) then raise exception 'NOT_MEMBER'; end if;
 if exists (select 1 from v2_org_votes where motion = p_motion and empire_id = eid) then raise exception 'ALREADY_EXISTS'; end if;
 insert into v2_org_votes values (p_motion, eid, p_yes); perform v2_org_lazy(eid);
 out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'org_vote', p_idem, out); return out;
end $$;

do $$ declare f text; begin
 foreach f in array array['v2_fx_put(uuid,text,numeric,text,timestamptz)','v2_rep_add(uuid,numeric)','v2_rel_add(uuid,uuid,numeric)','v2_rel_of(uuid,uuid)','v2_rep_of(uuid)','v2_trg_battle()','v2_trg_aid()','v2_agree_fx(uuid)','v2_dip_lazy(uuid)','v2_secx_settle(uuid)','v2_org_lazy(uuid)','v2_org_fx(uuid)','v2_allied(uuid,uuid)','v2_settle_at(uuid,timestamptz)'] loop
  execute format('revoke all on function public.%s from public, anon, authenticated', f); end loop;
 foreach f in array array['v2_dip_state()','v2_agree_propose(uuid,text,text)','v2_agree_respond(bigint,boolean,text)','v2_agree_cancel(bigint,text)','v2_sanction(uuid,text)','v2_sanction_lift(uuid,text)','v2_sec_state()','v2_secx_up(text,text)','v2_crackdown(text)','v2_spy(uuid,text,text)','v2_threat_trace(bigint,text)','v2_org_state()','v2_org_join(text,text)','v2_org_leave(text,text)','v2_org_propose(text,text,uuid,text)','v2_org_vote(bigint,boolean,text)'] loop
  execute format('revoke all on function public.%s from public, anon', f); execute format('grant execute on function public.%s to authenticated', f); end loop;
end $$;
commit;
