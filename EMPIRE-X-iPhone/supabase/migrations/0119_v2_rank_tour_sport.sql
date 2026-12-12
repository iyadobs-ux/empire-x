-- EMPIRE X 2.0 — 0119: التصنيفات (5 فئات) + السياحة والمعالم + الدوري الرياضي، مترابطة بالاقتصاد والسمعة والرضا والصناعة والأبحاث.
-- لا حذف بيانات لاعبين. التراجع: rollback/rollback_0119.sql
begin;
create table if not exists public.v2_lm_defs (code text primary key, ord int, icon text, name_ar text not null, name_en text not null, desc_ar text not null, base_cost numeric not null, hq_min int not null default 1, inc_h numeric not null);
create table if not exists public.v2_lm (empire_id uuid not null references public.empires(id) on delete cascade, code text not null references public.v2_lm_defs(code), level int not null default 0 check (level between 0 and 10), primary key (empire_id, code));
create table if not exists public.v2_tour (empire_id uuid primary key references public.empires(id) on delete cascade, last_claim timestamptz not null default now());
create table if not exists public.v2_sport (empire_id uuid primary key references public.empires(id) on delete cascade, stadium int not null default 0 check (stadium between 0 and 10), academy int not null default 0 check (academy between 0 and 10), last_play timestamptz);
create table if not exists public.v2_sport_pts (empire_id uuid not null references public.empires(id) on delete cascade, wk text not null, pts int not null default 0, played int not null default 0, wins int not null default 0, primary key (empire_id, wk));
create table if not exists public.v2_sport_log (id bigserial primary key, a uuid not null references public.empires(id) on delete cascade, b uuid not null references public.empires(id) on delete cascade, win boolean not null, sa int not null, sb int not null, at timestamptz not null default now());
do $$ declare t text; begin
 foreach t in array array['v2_lm_defs','v2_lm','v2_tour','v2_sport','v2_sport_pts','v2_sport_log'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); execute format('grant select on public.%I to authenticated', t); end loop;
 create policy v2_lmd_r on public.v2_lm_defs for select to authenticated using (true);
 create policy v2_lm_r on public.v2_lm for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_tour_r on public.v2_tour for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_sp_r on public.v2_sport for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_spp_r on public.v2_sport_pts for select to authenticated using (true);
 create policy v2_spl_r on public.v2_sport_log for select to authenticated using (a = public.v2_my_empire() or b = public.v2_my_empire());
end $$;
insert into public.v2_lm_defs (code, ord, icon, name_ar, name_en, desc_ar, base_cost, hq_min, inc_h) values
 ('museum', 1, '🏺', 'المتحف الوطني', 'National museum', 'سياحة ثقافية ورفع السمعة', 6000, 2, 40),
 ('tower', 2, '🗼', 'البرج الشاهق', 'Grand tower', 'معلم أيقوني يجذب الزوار', 9000, 3, 70),
 ('gardens', 3, '🌳', 'الحدائق الملكية', 'Royal gardens', 'يرفع الرضا ويجذب العائلات', 5000, 1, 30),
 ('resort', 4, '🏖️', 'المنتجع الساحلي', 'Seaside resort', 'أعلى دخل سياحي', 14000, 5, 130),
 ('palace', 5, '🏰', 'القصر التاريخي', 'Historic palace', 'سياحة تراثية وهيبة دولية', 20000, 7, 190),
 ('expo', 6, '🎡', 'مدينة المعارض', 'Expo city', 'فعاليات دولية ومؤتمرات', 30000, 9, 280)
on conflict (code) do nothing;
insert into public.game_settings (key, value) values ('v2.tour_cap_h','12'),('v2.sport_cost','1500'),('v2.sport_cd_min','180'),('v2.sport_day_max','4'),('v2.sport_up_base','5000'),('v2.sport_prize','2500')
on conflict (key) do nothing;

-- ===== التصنيفات =====
create or replace function public.v2_rank_score(p_empire uuid, p_cat text) returns numeric language sql stable security definer set search_path = public as $$
 select case p_cat
  when 'mil' then coalesce((select power from empire_state where empire_id = p_empire), 0)
  when 'eco' then coalesce((select amount from empire_resources where empire_id = p_empire and res_code = 'gold'), 0) / 100 + coalesce((select prosperity from empire_state where empire_id = p_empire), 0) * 10 + coalesce((select sum(level) from v2_infra where empire_id = p_empire), 0) * 20
  when 'pol' then v2_rep_of(p_empire) * 10 + coalesce((select stability from empire_state where empire_id = p_empire), 0) * 5 + (select count(*) from v2_org_members where empire_id = p_empire) * 50 + (select count(*) from v2_laws where empire_id = p_empire) * 25
  when 'ind' then coalesce((select sum(level) from v2_factories where empire_id = p_empire), 0) * 100 + coalesce((select sum(level) from v2_infra where empire_id = p_empire), 0) * 50 + (select count(*) from v2_projects where empire_id = p_empire) * 150
  when 'tech' then coalesce((select sum(level) from v2_rsch where empire_id = p_empire), 0) * 100 + coalesce((select sum(level) from v2_fort where empire_id = p_empire), 0) * 30
  else 0 end $$;
create or replace function public.v2_rank_state(p_cat text) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid; mine numeric; rk int;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 if p_cat not in ('mil','eco','pol','ind','tech') then raise exception 'KIND_INVALID'; end if;
 select server_id into sv from empires where id = eid; mine := v2_rank_score(eid, p_cat);
 select count(*) + 1 into rk from empires e where e.server_id = sv and e.id <> eid and v2_rank_score(e.id, p_cat) > mine;
 return jsonb_build_object('cat', p_cat, 'me', jsonb_build_object('rank', rk, 'score', round(mine)), 'total', (select count(*) from empires where server_id = sv),
  'top', (select coalesce(jsonb_agg(jsonb_build_object('rank', x.r, 'id', x.id, 'name', x.name, 'flag', x.flag, 'score', round(x.sc), 'me', x.id = eid) order by x.r), '[]')
    from (select e.id, e.name, e.flag, v2_rank_score(e.id, p_cat) sc, rank() over (order by v2_rank_score(e.id, p_cat) desc) r from empires e where e.server_id = sv order by sc desc limit 20) x));
end $$;

-- ===== السياحة =====
create or replace function public.v2_tour_rate(p_empire uuid) returns numeric language sql stable security definer set search_path = public as $$
 select coalesce(sum(l.level * d.inc_h), 0) * (0.5 + v2_rep_of(p_empire) / 100) * (1 + coalesce((select sum(level) from v2_infra where empire_id = p_empire and sec in ('road','rail','air','port')), 0) * 0.02)
 from v2_lm l join v2_lm_defs d on d.code = l.code where l.empire_id = p_empire $$;
create or replace function public.v2_tour_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); lc timestamptz; cap numeric := v2_num('v2.tour_cap_h', 12); hrs numeric;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 insert into v2_tour (empire_id) values (eid) on conflict do nothing; select last_claim into lc from v2_tour where empire_id = eid;
 hrs := least(cap, extract(epoch from (now() - lc)) / 3600);
 return jsonb_build_object('rate_h', round(v2_tour_rate(eid)), 'pending', floor(v2_tour_rate(eid) * hrs), 'cap_h', cap, 'rep', v2_rep_of(eid), 'hq', (select hq_level from empire_state where empire_id = eid),
  'lms', (select jsonb_agg(jsonb_build_object('code', d.code, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar, 'hq_min', d.hq_min, 'inc_h', d.inc_h,
      'level', coalesce(l.level, 0), 'cost', ceil(d.base_cost * power(1.6, coalesce(l.level, 0)))) order by d.ord) from v2_lm_defs d left join v2_lm l on l.code = d.code and l.empire_id = eid));
end $$;
create or replace function public.v2_lm_up(p_code text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; d v2_lm_defs; lvl int;
begin
 select * into uid, eid, cached from v2_fin_idem('lm_up', p_idem); if cached is not null then return cached; end if;
 select * into d from v2_lm_defs where code = p_code; if not found then raise exception 'KIND_INVALID'; end if;
 if (select hq_level from empire_state where empire_id = eid) < d.hq_min then raise exception 'HQ_TOO_LOW'; end if;
 select coalesce(level, 0) into lvl from v2_lm where empire_id = eid and code = p_code; lvl := coalesce(lvl, 0); if lvl >= 10 then raise exception 'MAX_LEVEL'; end if;
 -- اجمع ما تراكم قبل تغيّر المعدل
 perform v2_tour_collect(eid);
 perform v2_gov_pay(eid, ceil(d.base_cost * power(1.6, lvl)));
 insert into v2_lm (empire_id, code, level) values (eid, p_code, lvl + 1) on conflict (empire_id, code) do update set level = lvl + 1;
 perform v2_rep_add(eid, 0.5); perform v2_ind_add(eid, 'satisfaction', case p_code when 'gardens' then 2 else 1 end); perform v2_ind_add(eid, 'prosperity', 1);
 out := jsonb_build_object('ok', true, 'level', lvl + 1); insert into v2_idem values (uid, 'lm_up', p_idem, out); return out;
end $$;
create or replace function public.v2_tour_collect(p_empire uuid) returns numeric language plpgsql security definer set search_path = public as $$
declare lc timestamptz; hrs numeric; g numeric;
begin
 insert into v2_tour (empire_id) values (p_empire) on conflict do nothing; select last_claim into lc from v2_tour where empire_id = p_empire for update;
 hrs := least(v2_num('v2.tour_cap_h', 12), extract(epoch from (now() - lc)) / 3600); g := floor(v2_tour_rate(p_empire) * hrs);
 update v2_tour set last_claim = now() where empire_id = p_empire;
 if g > 0 then perform v2_ind_gold(p_empire, g); end if; return g;
end $$;
create or replace function public.v2_ind_gold(p_empire uuid, p_g numeric) returns void language sql security definer set search_path = public as $$
 update empire_resources set amount = least(amount + p_g, coalesce((select v2_cap(p_empire, 'gold')), amount + p_g)) where empire_id = p_empire and res_code = 'gold' $$;
create or replace function public.v2_tour_claim(p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; g numeric;
begin
 select * into uid, eid, cached from v2_fin_idem('tour_claim', p_idem); if cached is not null then return cached; end if;
 g := v2_tour_collect(eid); if g <= 0 then raise exception 'NOTHING_TO_CLAIM'; end if;
 out := jsonb_build_object('ok', true, 'gold', g); insert into v2_idem values (uid, 'tour_claim', p_idem, out); return out;
end $$;

-- ===== الدوري الرياضي =====
create or replace function public.v2_sport_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid; v_wk text := to_char(now(), 'IYYY-IW'); sp v2_sport;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 insert into v2_sport (empire_id) values (eid) on conflict do nothing; select * into sp from v2_sport where empire_id = eid; select server_id into sv from empires where id = eid;
 return jsonb_build_object('wk', v_wk, 'stadium', sp.stadium, 'academy', sp.academy, 'strength', 10 + sp.stadium * 4 + sp.academy * 6 + coalesce((select sum(level) from v2_rsch where empire_id = eid and track = 'education'), 0) * 2,
  'cost', v2_num('v2.sport_cost', 1500), 'up_cost', jsonb_build_object('stadium', ceil(v2_num('v2.sport_up_base', 5000) * power(1.5, sp.stadium)), 'academy', ceil(v2_num('v2.sport_up_base', 5000) * power(1.5, sp.academy))),
  'today', (select count(*) from v2_sport_log where a = eid and at > now() - interval '24 hours'), 'day_max', v2_num('v2.sport_day_max', 4),
  'cd_left', greatest(0, ceil(extract(epoch from (sp.last_play + make_interval(mins => v2_num('v2.sport_cd_min', 180)::int) - now())) / 60)),
  'mine', (select jsonb_build_object('pts', coalesce(pts, 0), 'played', coalesce(played, 0), 'wins', coalesce(wins, 0)) from (select 1) z left join v2_sport_pts p on p.empire_id = eid and p.wk = v_wk),
  'table', (select coalesce(jsonb_agg(jsonb_build_object('rank', x.r, 'id', x.empire_id, 'name', x.name, 'pts', x.pts, 'wins', x.wins, 'played', x.played, 'me', x.empire_id = eid) order by x.r), '[]')
     from (select p.empire_id, e.name, p.pts, p.wins, p.played, rank() over (order by p.pts desc, p.wins desc) r from v2_sport_pts p join empires e on e.id = p.empire_id where p.wk = v_wk and e.server_id = sv order by p.pts desc, p.wins desc limit 10) x),
  'rivals', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name)), '[]') from (select * from empires where server_id = sv and id <> eid limit 30) e));
end $$;
create or replace function public.v2_sport_up(p_kind text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; sp v2_sport; lvl int;
begin
 select * into uid, eid, cached from v2_fin_idem('sport_up', p_idem); if cached is not null then return cached; end if;
 if p_kind not in ('stadium','academy') then raise exception 'KIND_INVALID'; end if;
 insert into v2_sport (empire_id) values (eid) on conflict do nothing; select * into sp from v2_sport where empire_id = eid for update;
 lvl := case p_kind when 'stadium' then sp.stadium else sp.academy end; if lvl >= 10 then raise exception 'MAX_LEVEL'; end if;
 perform v2_gov_pay(eid, ceil(v2_num('v2.sport_up_base', 5000) * power(1.5, lvl)));
 execute format('update v2_sport set %I = %I + 1 where empire_id = $1', p_kind, p_kind) using eid;
 if p_kind = 'stadium' then perform v2_ind_add(eid, 'satisfaction', 2); end if;
 out := jsonb_build_object('ok', true, 'level', lvl + 1); insert into v2_idem values (uid, 'sport_up', p_idem, out); return out;
end $$;
create or replace function public.v2_sport_play(p_opp uuid, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; sa v2_sport; sb v2_sport; pa numeric; pb numeric; win boolean; ga int; gb int; v_wk text := to_char(now(), 'IYYY-IW'); prize numeric := v2_num('v2.sport_prize', 2500);
begin
 select * into uid, eid, cached from v2_fin_idem('sport_play', p_idem); if cached is not null then return cached; end if;
 if p_opp = eid then raise exception 'SELF_ATTACK'; end if;
 if (select server_id from empires where id = p_opp) is distinct from (select server_id from empires where id = eid) then raise exception 'TARGET_INVALID'; end if;
 if v2_rel_of(eid, p_opp) < -60 then raise exception 'RELATIONS_TOO_LOW'; end if;
 insert into v2_sport (empire_id) values (eid), (p_opp) on conflict do nothing; select * into sa from v2_sport where empire_id = eid for update; select * into sb from v2_sport where empire_id = p_opp;
 if sa.last_play is not null and sa.last_play > now() - make_interval(mins => v2_num('v2.sport_cd_min', 180)::int) then raise exception 'COOLDOWN'; end if;
 if (select count(*) from v2_sport_log where a = eid and at > now() - interval '24 hours') >= v2_num('v2.sport_day_max', 4) then raise exception 'DAILY_LIMIT'; end if;
 perform v2_gov_pay(eid, v2_num('v2.sport_cost', 1500));
 pa := 10 + sa.stadium * 4 + sa.academy * 6 + coalesce((select sum(level) from v2_rsch where empire_id = eid and track = 'education'), 0) * 2;
 pb := 10 + sb.stadium * 4 + sb.academy * 6 + coalesce((select sum(level) from v2_rsch where empire_id = p_opp and track = 'education'), 0) * 2;
 win := random() < pa / (pa + pb); ga := case when win then 1 + floor(random() * 3)::int else floor(random() * 2)::int end; gb := case when win then floor(random() * ga)::int else ga + 1 + floor(random() * 2)::int end;
 update v2_sport set last_play = now() where empire_id = eid;
 insert into v2_sport_log (a, b, win, sa, sb) values (eid, p_opp, win, ga, gb);
 insert into v2_sport_pts (empire_id, wk, pts, played, wins) values (eid, v_wk, case when win then 3 else 0 end, 1, case when win then 1 else 0 end) on conflict (empire_id, wk) do update set pts = v2_sport_pts.pts + (case when win then 3 else 0 end), played = v2_sport_pts.played + 1, wins = v2_sport_pts.wins + (case when win then 1 else 0 end);
 insert into v2_sport_pts (empire_id, wk, pts, played, wins) values (p_opp, v_wk, case when win then 0 else 3 end, 1, case when win then 0 else 1 end) on conflict (empire_id, wk) do update set pts = v2_sport_pts.pts + (case when win then 0 else 3 end), played = v2_sport_pts.played + 1, wins = v2_sport_pts.wins + (case when win then 0 else 1 end);
 if win then perform v2_ind_add(eid, 'satisfaction', 3); perform v2_ind_gold(eid, prize); perform v2_rep_add(eid, 0.5); perform v2_ind_add(p_opp, 'satisfaction', -1);
 else perform v2_ind_add(eid, 'satisfaction', -1); perform v2_ind_add(p_opp, 'satisfaction', 2); end if;
 perform v2_rel_add(eid, p_opp, 3);
 out := jsonb_build_object('ok', true, 'win', win, 'score', jsonb_build_array(ga, gb), 'prize', case when win then prize else 0 end); insert into v2_idem values (uid, 'sport_play', p_idem, out); return out;
end $$;
do $$ declare f text; begin
 foreach f in array array['v2_rank_score(uuid,text)','v2_tour_rate(uuid)','v2_tour_collect(uuid)','v2_ind_gold(uuid,numeric)'] loop execute format('revoke all on function public.%s from public, anon, authenticated', f); end loop;
 foreach f in array array['v2_rank_state(text)','v2_tour_state()','v2_lm_up(text,text)','v2_tour_claim(text)','v2_sport_state()','v2_sport_up(text,text)','v2_sport_play(uuid,text)'] loop execute format('revoke all on function public.%s from public, anon', f); execute format('grant execute on function public.%s to authenticated', f); end loop;
end $$;
commit;
