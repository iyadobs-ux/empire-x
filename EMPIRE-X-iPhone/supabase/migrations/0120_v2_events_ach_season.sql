-- EMPIRE X 2.0 — 0120: أحداث عالمية (اقتصادية/سياسية/عسكرية) + مهام شهرية متنوعة + إنجازات وأوسمة + جوائز المواسم دون تصفير + تنبيهات ذكية + تفضيلات + أدوات إدارة.
-- لا حذف بيانات لاعبين. التراجع: rollback/rollback_0120.sql
begin;
-- ===== الأحداث العالمية =====
create table if not exists public.v2_wev_defs (code text primary key, kind text not null check (kind in ('eco','pol','mil')), icon text, name_ar text not null, name_en text not null, desc_ar text not null,
  target text not null check (target in ('mod.prod_mult','mod.tax_mult')), value numeric not null check (value between -0.1 and 0.1), hours int not null default 24 check (hours between 1 and 168),
  resp_gold numeric not null default 3000, resp_ar text not null default 'استجابة', ind_col text check (ind_col in ('satisfaction','stability','army_loyalty','prosperity')), ind_delta numeric not null default 0, weight numeric not null default 1 check (weight > 0), enabled boolean not null default true);
create table if not exists public.v2_wev (id bigserial primary key, server_id uuid not null, code text not null references public.v2_wev_defs(code), started_at timestamptz not null default now(), ends_at timestamptz not null);
create table if not exists public.v2_wev_resp (wev_id bigint not null references public.v2_wev(id) on delete cascade, empire_id uuid not null references public.empires(id) on delete cascade, at timestamptz not null default now(), primary key (wev_id, empire_id));
-- ===== الإنجازات والأوسمة =====
create table if not exists public.v2_ach_defs (code text primary key, ord int, icon text, name_ar text not null, name_en text not null, metric text not null, tiers jsonb not null, rewards jsonb not null, enabled boolean not null default true);
create table if not exists public.v2_ach (empire_id uuid not null references public.empires(id) on delete cascade, code text not null references public.v2_ach_defs(code), tier int not null check (tier between 1 and 3), at timestamptz not null default now(), primary key (empire_id, code, tier));
-- ===== جوائز المواسم =====
create table if not exists public.v2_season_awards (server_id uuid not null, season int not null, cat text not null, rank int not null check (rank between 1 and 3), empire_id uuid not null references public.empires(id) on delete cascade, reward numeric not null, at timestamptz not null default now(), primary key (server_id, season, cat, rank));
create table if not exists public.v2_prefs (user_id uuid primary key, prefs jsonb not null default '{}', updated_at timestamptz not null default now());
do $$ declare t text; begin
 foreach t in array array['v2_wev_defs','v2_wev','v2_wev_resp','v2_ach_defs','v2_ach','v2_season_awards','v2_prefs'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); execute format('grant select on public.%I to authenticated', t); end loop;
 create policy v2_wd_r on public.v2_wev_defs for select to authenticated using (true);
 create policy v2_we_r on public.v2_wev for select to authenticated using (true);
 create policy v2_wr_r on public.v2_wev_resp for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_ad_r on public.v2_ach_defs for select to authenticated using (true);
 create policy v2_ac_r on public.v2_ach for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_sa_r on public.v2_season_awards for select to authenticated using (true);
 create policy v2_pf_r on public.v2_prefs for select to authenticated using (user_id = auth.uid());
end $$;
insert into public.v2_wev_defs (code, kind, icon, name_ar, name_en, desc_ar, target, value, hours, resp_gold, resp_ar, ind_col, ind_delta, weight) values
 ('boom','eco','📈','ازدهار اقتصادي عالمي','Global boom','الأسواق في صعود: ضرائب أعلى لجميع الدول.','mod.tax_mult',0.04,24,2500,'استثمر في الفرصة','prosperity',1,1.2),
 ('recession','eco','📉','ركود اقتصادي','Recession','انكماش عالمي يخفض الضرائب. حزمة تحفيز تخفف الأثر.','mod.tax_mult',-0.04,24,4000,'حزمة تحفيز','satisfaction',1,1),
 ('harvest','eco','🌾','موسم حصاد وفير','Bumper harvest','إنتاج أعلى لجميع الدول.','mod.prod_mult',0.04,24,2000,'حفل الحصاد','satisfaction',2,1.2),
 ('oilshock','eco','🛢️','صدمة طاقة','Energy shock','ارتفاع أسعار الطاقة يخفض الإنتاج.','mod.prod_mult',-0.04,24,4500,'دعم الطاقة','prosperity',1,0.9),
 ('summit','pol','🕊️','قمة دولية','Global summit','انفراج دبلوماسي يرفع الضرائب والثقة.','mod.tax_mult',0.03,24,2000,'شارك بوفد رفيع','stability',1,1),
 ('scandal','pol','📰','فضيحة سياسية دولية','Political scandal','هزّت الثقة بالأنظمة: ضرائب أقل. توضيح رسمي يحدّ الضرر.','mod.tax_mult',-0.03,24,3000,'بيان توضيحي','stability',2,0.9),
 ('festival','pol','🎉','مهرجان عالمي','World festival','فرحة عامة ترفع الإنتاج والرضا.','mod.prod_mult',0.03,12,1500,'شارك في المهرجان','satisfaction',3,1),
 ('tension','mil','⚔️','توتر حدودي عالمي','Border tensions','تعبئة عامة تثقل الإنتاج. رفع الجاهزية يخفف الأثر.','mod.prod_mult',-0.03,24,3500,'رفع الجاهزية','army_loyalty',3,1),
 ('armsrace','mil','🚀','سباق تسلح','Arms race','تمويل التسلح يضغط الاقتصاد، والاستجابة تعزز الولاء.','mod.tax_mult',-0.03,24,3500,'عقد دفاعي','army_loyalty',2,0.8),
 ('peace','mil','🕯️','هدنة عالمية','Global truce','هدوء عسكري يرفع الإنتاج.','mod.prod_mult',0.03,24,2000,'احتفال بالسلام','stability',2,1)
on conflict (code) do nothing;
insert into public.v2_ach_defs (code, ord, icon, name_ar, name_en, metric, tiers, rewards) values
 ('builder',1,'🏗️','المعمّر','Builder','buildings_total','[10,50,200]','[2000,8000,30000]'),
 ('general',2,'🎖️','القائد العام','General','troops_trained','[500,5000,50000]','[2000,8000,30000]'),
 ('conqueror',3,'⚔️','الفاتح','Conqueror','battles_won','[1,10,50]','[3000,12000,40000]'),
 ('merchant',4,'💰','التاجر','Merchant','trades','[3,20,100]','[2000,8000,30000]'),
 ('diplomat',5,'🤝','الدبلوماسي','Diplomat','aid','[3,15,60]','[2000,8000,30000]'),
 ('tourist',6,'🗼','سفير السياحة','Tourism ambassador','lm_levels','[3,15,40]','[2500,10000,35000]'),
 ('industrialist',7,'🏭','الصناعي','Industrialist','fac_levels','[5,25,70]','[2500,10000,35000]'),
 ('scholar',8,'🔬','العالم','Scholar','rsch_levels','[5,25,60]','[2500,10000,35000]'),
 ('champion',9,'🏆','بطل الدوري','League champion','sport_wins','[1,10,40]','[2000,8000,30000]'),
 ('spymaster',10,'🕵️','سيّد الجواسيس','Spymaster','spy_ops','[1,10,40]','[2000,8000,30000]'),
 ('statesman',11,'🏛️','رجل الدولة','Statesman','wev_resp','[1,8,30]','[2000,8000,30000]'),
 ('laureate',12,'🥇','صاحب الأوسمة','Medal laureate','season_medals','[1,3,8]','[5000,20000,60000]')
on conflict (code) do nothing;
-- مهام: شهرية + أنواع جديدة (إضافة فقط)
alter table public.v2_periodic_defs drop constraint if exists v2_periodic_defs_kind_check;
alter table public.v2_periodic_defs add constraint v2_periodic_defs_kind_check check (kind in ('daily','weekly','monthly'));
insert into public.v2_periodic_defs (code, kind, metric, gte, name_ar, name_en, reward) values
 ('d_sport','daily','sport_played',1,'العب مباراة ودية','Play a friendly','{"gold":1500,"speedup_min":5}'),
 ('d_wev','daily','wev_resp',1,'استجب لحدث عالمي','Respond to a world event','{"gold":2000,"speedup_min":10}'),
 ('w_sport','weekly','sport_wins',2,'افز بمباراتين','Win 2 matches','{"gold":8000,"wood":3000}'),
 ('w_spy','weekly','spy_ops',3,'نفّذ 3 عمليات استخباراتية','3 intel ops','{"gold":9000,"iron":2000}'),
 ('w_wev','weekly','wev_resp',3,'استجب لـ3 أحداث','Respond to 3 events','{"gold":9000,"gems":5}'),
 ('m_build','monthly','buildings_total',30,'أنجز 30 بناءً هذا الشهر','Finish 30 builds','{"gold":40000,"gems":25}'),
 ('m_train','monthly','troops_trained',3000,'درّب 3000 جندي','Train 3000 troops','{"gold":40000,"iron":10000}'),
 ('m_war','monthly','battles_won',8,'انتصر في 8 معارك','Win 8 battles','{"gold":50000,"gems":30}'),
 ('m_trade','monthly','trades',20,'أتمّ 20 صفقة','20 trades','{"gold":40000,"wood":10000}'),
 ('m_sport','monthly','sport_wins',8,'افز بـ8 مباريات','Win 8 matches','{"gold":35000,"gems":20}'),
 ('m_wev','monthly','wev_resp',10,'استجب لـ10 أحداث','Respond to 10 events','{"gold":45000,"gems":25}')
on conflict (code) do nothing;
insert into public.game_settings (key, value) values ('v2.wev_gap_h','2'),('v2.season_award_1','20000'),('v2.season_award_2','10000'),('v2.season_award_3','5000'),('v2.alert_tour_pct','0.8') on conflict (key) do nothing;

-- فترات: إضافة الشهري
create or replace function public.v2_period_key(p_kind text) returns text language sql stable as $$ select case p_kind when 'daily' then to_char(now() at time zone 'UTC','YYYY-MM-DD') when 'monthly' then to_char(now() at time zone 'UTC','YYYY-MM') else to_char(now() at time zone 'UTC','IYYY-"W"IW') end $$;
create or replace function public.v2_period_start(p_kind text) returns timestamptz language sql stable as $$ select case p_kind when 'daily' then date_trunc('day', now() at time zone 'UTC') at time zone 'UTC' when 'monthly' then date_trunc('month', now() at time zone 'UTC') at time zone 'UTC' else date_trunc('week', now() at time zone 'UTC') at time zone 'UTC' end $$;
-- مقاييس: كل القديمة + الجديدة
create or replace function public.v2_metric(p_empire uuid, p_metric text, p_since timestamptz) returns numeric language sql stable security definer set search_path = public as $$
  select case p_metric
    when 'buildings_total' then (select count(*) from build_queue where empire_id = p_empire and state = 'done' and completed_at >= p_since)
    when 'troops_trained' then (select coalesce(sum(n),0) from v2_train_queue where empire_id = p_empire and ends_at >= p_since and ends_at <= now())
    when 'trades' then (select count(*) from v2_trade_offers where (seller = p_empire or buyer = p_empire) and status = 'sold' and closed_at >= p_since)
    when 'battles' then (select count(*) from v2_battles where (attacker = p_empire or defender = p_empire) and at >= p_since)
    when 'battles_won' then (select count(*) from v2_battles where attacker = p_empire and win and at >= p_since)
    when 'aid' then (select count(*) from v2_aid_log where from_empire = p_empire and at >= p_since)
    when 'in_alliance' then (select count(*) from v2_alliance_members where empire_id = p_empire)
    when 'sport_played' then (select count(*) from v2_sport_log where a = p_empire and at >= p_since)
    when 'sport_wins' then (select count(*) from v2_sport_log where a = p_empire and win and at >= p_since)
    when 'spy_ops' then (select count(*) from v2_ops where attacker = p_empire and at >= p_since)
    when 'wev_resp' then (select count(*) from v2_wev_resp where empire_id = p_empire and at >= p_since)
    when 'lm_levels' then (select coalesce(sum(level),0) from v2_lm where empire_id = p_empire)
    when 'fac_levels' then (select coalesce(sum(level),0) from v2_factories where empire_id = p_empire)
    when 'rsch_levels' then (select coalesce(sum(level),0) from v2_rsch where empire_id = p_empire)
    when 'season_medals' then (select count(*) from v2_season_awards where empire_id = p_empire)
    else 0 end $$;
revoke all on function public.v2_metric(uuid, text, timestamptz) from public, anon, authenticated;

-- ===== إشعارات =====
create or replace function public.v2_notify(p_empire uuid, p_kind text, p_title text, p_body text, p_ref text) returns void language plpgsql security definer set search_path = public as $$
begin insert into notifications (target, user_id, kind, title, body, ref_type, ref_id) select 'player', e.user_id, p_kind, p_title, p_body, 'v2', p_ref from empires e where e.id = p_empire; end $$;

-- ===== الأحداث العالمية =====
create or replace function public.v2_wev_spawn(p_server uuid, p_code text) returns bigint language plpgsql security definer set search_path = public as $$
declare d v2_wev_defs; wid bigint; e record;
begin
 select * into d from v2_wev_defs where code = p_code and enabled; if not found then raise exception 'EVENT_NOT_FOUND'; end if;
 insert into v2_wev (server_id, code, ends_at) values (p_server, p_code, now() + make_interval(hours => d.hours)) returning id into wid;
 for e in select id from empires where server_id = p_server loop
  if d.value >= 0 or not v2_is_protected(e.id) then perform v2_fx_put(e.id, d.target, d.value, 'wev:' || wid, now() + make_interval(hours => d.hours)); end if;
 end loop;
 insert into notifications (target, server_id, kind, title, body, ref_type, ref_id, expires_at) values ('server', p_server, 'event', d.icon || ' ' || d.name_ar, d.desc_ar || ' (' || d.hours || ' ساعة)', 'v2_wev', wid::text, now() + make_interval(hours => d.hours));
 return wid;
end $$;
create or replace function public.v2_wev_lazy(p_server uuid) returns void language plpgsql security definer set search_path = public as $$
declare last_end timestamptz; c text; lastc text;
begin
 perform pg_advisory_xact_lock(hashtext('wev' || p_server::text));
 if exists (select 1 from v2_wev where server_id = p_server and ends_at > now()) then return; end if;
 select max(ends_at), (array_agg(code order by id desc))[1] into last_end, lastc from v2_wev where server_id = p_server;
 if last_end is not null and last_end > now() - make_interval(hours => v2_num('v2.wev_gap_h', 2)::int) then return; end if;
 select code into c from v2_wev_defs where enabled and code is distinct from lastc order by -ln(random()) / weight limit 1; if c is null then return; end if;
 perform v2_wev_spawn(p_server, c);
end $$;
create or replace function public.v2_wev_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 select server_id into sv from empires where id = eid; perform v2_wev_lazy(sv);
 return jsonb_build_object('active', (select jsonb_build_object('id', w.id, 'code', d.code, 'kind', d.kind, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar, 'target', d.target, 'value', d.value, 'ends_at', w.ends_at,
     'resp_gold', d.resp_gold, 'resp_ar', d.resp_ar, 'responded', exists (select 1 from v2_wev_resp r where r.wev_id = w.id and r.empire_id = eid), 'shielded', d.value < 0 and v2_is_protected(eid))
    from v2_wev w join v2_wev_defs d on d.code = w.code where w.server_id = sv and w.ends_at > now() order by w.id desc limit 1),
  'history', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'at', w.started_at, 'value', d.value) order by w.id desc), '[]') from (select * from v2_wev where server_id = sv and ends_at <= now() order by id desc limit 6) w join v2_wev_defs d on d.code = w.code));
end $$;
create or replace function public.v2_wev_respond(p_id bigint, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; w v2_wev; d v2_wev_defs;
begin
 select * into uid, eid, cached from v2_fin_idem('wev_respond', p_idem); if cached is not null then return cached; end if;
 select * into w from v2_wev where id = p_id and ends_at > now() and server_id = (select server_id from empires where id = eid); if not found then raise exception 'EVENT_NOT_ACTIVE'; end if;
 if exists (select 1 from v2_wev_resp where wev_id = p_id and empire_id = eid) then raise exception 'ALREADY_CLAIMED'; end if;
 select * into d from v2_wev_defs where code = w.code;
 perform v2_gov_pay(eid, d.resp_gold);
 insert into v2_wev_resp (wev_id, empire_id) values (p_id, eid);
 perform v2_fx_put(eid, d.target, abs(d.value) * 0.5, 'wevr:' || p_id, w.ends_at);
 if d.ind_col is not null then perform v2_ind_add(eid, d.ind_col, d.ind_delta); end if;
 if d.kind = 'pol' then perform v2_rep_add(eid, 0.5); end if;
 out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'wev_respond', p_idem, out); return out;
end $$;

-- ===== الإنجازات والأوسمة =====
create or replace function public.v2_ach_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire();
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 return jsonb_build_object('items', (select jsonb_agg(jsonb_build_object('code', d.code, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'cur', v2_metric(eid, d.metric, '-infinity'), 'tiers', d.tiers, 'rewards', d.rewards,
    'claimed', coalesce((select max(tier) from v2_ach a where a.empire_id = eid and a.code = d.code), 0)) order by d.ord) from v2_ach_defs d where d.enabled),
  'medals', (select count(*) from v2_season_awards where empire_id = eid), 'total_tiers', (select count(*) from v2_ach where empire_id = eid));
end $$;
create or replace function public.v2_ach_claim(p_code text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; d v2_ach_defs; got int; nt int; need numeric; rw numeric;
begin
 select * into uid, eid, cached from v2_fin_idem('ach_claim', p_idem); if cached is not null then return cached; end if;
 select * into d from v2_ach_defs where code = p_code and enabled; if not found then raise exception 'QUEST_NOT_FOUND'; end if;
 select coalesce(max(tier), 0) into got from v2_ach where empire_id = eid and code = p_code; nt := got + 1; if nt > 3 then raise exception 'ALREADY_CLAIMED'; end if;
 need := (d.tiers ->> (nt - 1))::numeric; rw := (d.rewards ->> (nt - 1))::numeric;
 if v2_metric(eid, d.metric, '-infinity') < need then raise exception 'QUEST_NOT_MET'; end if;
 insert into v2_ach (empire_id, code, tier) values (eid, p_code, nt); perform v2_ind_gold(eid, rw);
 if nt = 3 then perform v2_rep_add(eid, 0.5); end if;
 out := jsonb_build_object('ok', true, 'tier', nt, 'gold', rw); insert into v2_idem values (uid, 'ach_claim', p_idem, out); return out;
end $$;

-- ===== المواسم: جوائز عند نهاية كل موسم دون تصفير أي تقدم =====
create or replace function public.v2_season_close(p_server uuid) returns int language plpgsql security definer set search_path = public as $$
declare created timestamptz; sd int := v2_num('v2.season_days', 90)::int; cur int; s int; c text; r record; n int := 0; rw numeric;
begin
 perform pg_advisory_xact_lock(hashtext('season' || p_server::text));
 select created_at into created from servers where id = p_server; if created is null then return 0; end if;
 cur := floor(extract(epoch from (now() - created)) / 86400)::int / sd + 1;
 for s in 1..(cur - 1) loop
  if exists (select 1 from v2_season_awards where server_id = p_server and season = s) then continue; end if;
  foreach c in array array['mil','eco','pol','ind','tech'] loop
   for r in select e.id, row_number() over (order by v2_rank_score(e.id, c) desc, e.created_at) rk from empires e where e.server_id = p_server order by 2 limit 3 loop
    rw := v2_num('v2.season_award_' || r.rk, 5000);
    insert into v2_season_awards (server_id, season, cat, rank, empire_id, reward) values (p_server, s, c, r.rk, r.id, rw) on conflict do nothing;
    perform v2_ind_gold(r.id, rw); perform v2_rep_add(r.id, case r.rk when 1 then 2 when 2 then 1 else 0.5 end);
    perform v2_notify(r.id, 'reward', '🏅 وسام الموسم ' || s, 'المركز ' || r.rk || ' في تصنيف ' || c || ' (+' || rw || ' ذهب). تقدمك محفوظ بالكامل.', 'season:' || s); n := n + 1;
   end loop;
  end loop;
 end loop;
 return n;
end $$;
create or replace function public.v2_season_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 select server_id into sv from empires where id = eid; perform v2_season_close(sv);
 return jsonb_build_object('info', v2_season_info(), 'mine', (select coalesce(jsonb_agg(jsonb_build_object('season', season, 'cat', cat, 'rank', rank, 'reward', reward) order by season desc, cat), '[]') from v2_season_awards where empire_id = eid),
  'last', (select coalesce(jsonb_agg(jsonb_build_object('season', a.season, 'cat', a.cat, 'rank', a.rank, 'name', e.name) order by a.season desc, a.cat, a.rank), '[]') from (select * from v2_season_awards where server_id = sv order by season desc, cat, rank limit 15) a join empires e on e.id = a.empire_id));
end $$;

-- ===== تنبيهات ذكية (فرص ومخاطر) =====
create or replace function public.v2_alerts() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid; a jsonb := '[]'; n int; sx v2_secx; s empire_state; pend numeric; cap numeric := v2_num('v2.tour_cap_h', 12);
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 select server_id into sv from empires where id = eid; perform v2_wev_lazy(sv); select * into s from empire_state where empire_id = eid; select * into sx from v2_secx where empire_id = eid;
 if exists (select 1 from v2_wev w where w.server_id = sv and w.ends_at > now()) and not exists (select 1 from v2_wev_resp r join v2_wev w on w.id = r.wev_id where r.empire_id = eid and w.ends_at > now()) then a := a || jsonb_build_array(jsonb_build_object('sev', 'opp', 'icon', '🌍', 'ar', 'حدث عالمي نشط — استجب لتحصل على مكافأة', 'en', 'World event active — respond for a bonus', 'go', 'wev')); end if;
 pend := floor(v2_tour_rate(eid) * least(cap, extract(epoch from (now() - coalesce((select last_claim from v2_tour where empire_id = eid), now()))) / 3600));
 if pend > 0 and extract(epoch from (now() - (select last_claim from v2_tour where empire_id = eid))) / 3600 >= cap * v2_num('v2.alert_tour_pct', 0.8) then a := a || jsonb_build_array(jsonb_build_object('sev', 'opp', 'icon', '🗼', 'ar', 'إيراد سياحي يوشك أن يمتلئ — اطلبه الآن', 'en', 'Tourism income almost capped — claim it', 'go', 'tour')); end if;
 select count(*) into n from v2_periodic_defs d where d.enabled and v2_metric(eid, d.metric, v2_period_start(d.kind)) >= d.gte and not exists (select 1 from v2_periodic_claims c where c.empire_id = eid and c.code = d.code and c.period_key = v2_period_key(d.kind));
 if n > 0 then a := a || jsonb_build_array(jsonb_build_object('sev', 'opp', 'icon', '🎯', 'ar', n || ' مهمة جاهزة للاستلام', 'en', n || ' missions ready', 'go', 'hub')); end if;
 select count(*) into n from (select d.metric, d.tiers, (select coalesce(max(tier), 0) from v2_ach a where a.empire_id = eid and a.code = d.code) g from v2_ach_defs d where d.enabled) x where x.g < 3 and v2_metric(eid, x.metric, '-infinity') >= (x.tiers ->> x.g)::numeric;
 if n > 0 then a := a || jsonb_build_array(jsonb_build_object('sev', 'opp', 'icon', '🏅', 'ar', n || ' إنجاز جاهز للاستلام', 'en', n || ' achievements ready', 'go', 'ach')); end if;
 if sx.unrest is not null and sx.unrest > 50 then a := a || jsonb_build_array(jsonb_build_object('sev', 'risk', 'icon', '🔥', 'ar', 'اضطراب داخلي مرتفع (' || round(sx.unrest) || '%)', 'en', 'High unrest', 'go', 'sec')); end if;
 if exists (select 1 from v2_threats where empire_id = eid and at > now() - interval '24 hours' and kind in ('sabotage','spy_caught','spy_unknown')) then a := a || jsonb_build_array(jsonb_build_object('sev', 'risk', 'icon', '🕵️', 'ar', 'نشاط استخباراتي معادٍ خلال 24 ساعة', 'en', 'Hostile intel activity', 'go', 'sec')); end if;
 if (select arrears from v2_fin where empire_id = eid) > 0 then a := a || jsonb_build_array(jsonb_build_object('sev', 'risk', 'icon', '💳', 'ar', 'متأخرات ديون تضر بالتصنيف', 'en', 'Debt arrears', 'go', 'fin')); end if;
 if exists (select 1 from v2_morale where empire_id = eid and unpaid) then a := a || jsonb_build_array(jsonb_build_object('sev', 'risk', 'icon', '🪖', 'ar', 'رواتب الجيش غير مدفوعة — المعنويات تنهار', 'en', 'Army unpaid', 'go', 'army')); end if;
 if s.protection_state = 'expiring' then a := a || jsonb_build_array(jsonb_build_object('sev', 'risk', 'icon', '🛡️', 'ar', 'حماية المبتدئين توشك على الانتهاء', 'en', 'Protection expiring', 'go', 'def')); end if;
 return a;
end $$;

-- ===== تفضيلات اللاعب (خادمية) =====
create or replace function public.v2_prefs_get() returns jsonb language sql security definer set search_path = public as $$ select coalesce((select prefs from v2_prefs where user_id = auth.uid()), '{}'::jsonb) $$;
create or replace function public.v2_prefs_set(p_prefs jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k text; clean jsonb := '{}'; v jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 for k, v in select * from jsonb_each(p_prefs) loop
  if k in ('sound','music','compact','n_events','n_alerts','n_season','n_missions') and jsonb_typeof(v) = 'boolean' then clean := clean || jsonb_build_object(k, v);
  elsif k = 'quality' and v in ('"auto"','"low"','"mid"','"high"') then clean := clean || jsonb_build_object(k, v);
  elsif k = 'lang' and v in ('"ar"','"en"') then clean := clean || jsonb_build_object(k, v);
  else raise exception 'KIND_INVALID'; end if;
 end loop;
 insert into v2_prefs (user_id, prefs) values (auth.uid(), clean) on conflict (user_id) do update set prefs = v2_prefs.prefs || clean, updated_at = now();
 return (select prefs from v2_prefs where user_id = auth.uid());
end $$;

-- ===== إدارة بلا تعديل كود =====
create or replace function public.v2_admin_content_set(p_table text, p_key text, p_patch jsonb, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; cols text[]; kcol text; k text; v jsonb; sets text[] := '{}'; n int; before jsonb;
begin
 m := _admin_require(case when p_table in ('v2_wev_defs','v2_ach_defs','v2_periodic_defs') then 'events.edit' else 'economy.settings' end); perform _admin_reason(p_reason);
 cols := case p_table
  when 'v2_wev_defs' then array['name_ar','name_en','desc_ar','value','hours','resp_gold','weight','enabled','ind_delta']
  when 'v2_ach_defs' then array['name_ar','name_en','tiers','rewards','enabled']
  when 'v2_periodic_defs' then array['name_ar','name_en','gte','reward','enabled']
  when 'v2_lm_defs' then array['name_ar','name_en','desc_ar','base_cost','hq_min','inc_h']
  when 'v2_org_defs' then array['name_ar','name_en','desc_ar','fee']
  else null end;
 if cols is null then raise exception 'KIND_INVALID'; end if; kcol := 'code';
 for k, v in select * from jsonb_each(p_patch) loop
  if not (k = any (cols)) then raise exception 'COLUMN_NOT_ALLOWED'; end if;
  sets := sets || format('%I = (select (jsonb_populate_record(null::public.%I, jsonb_build_object(%L, %L::jsonb))).%I)', k, p_table, k, v::text, k);
 end loop;
 if array_length(sets, 1) is null then raise exception 'KIND_INVALID'; end if;
 execute format('select to_jsonb(t) from public.%I t where code = $1', p_table) into before using p_key; if before is null then raise exception 'NOT_FOUND'; end if;
 execute format('update public.%I set %s where code = $1', p_table, array_to_string(sets, ', ')) using p_key; get diagnostics n = row_count;
 perform _admin_audit('v2.content.set', p_table, p_key, before, p_patch, p_reason); return jsonb_build_object('ok', true, 'rows', n);
end $$;
create or replace function public.v2_admin_wev_spawn(p_server uuid, p_code text, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; id bigint;
begin m := _admin_require('events.create'); perform _admin_reason(p_reason);
 if not exists (select 1 from servers where id = p_server) then raise exception 'NOT_FOUND'; end if;
 update v2_wev set ends_at = now() where server_id = p_server and ends_at > now();
 id := v2_wev_spawn(p_server, p_code); perform _admin_audit('v2.wev.spawn', 'server', p_server::text, null, jsonb_build_object('code', p_code, 'id', id), p_reason); return jsonb_build_object('id', id); end $$;
create or replace function public.v2_admin_overview() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members;
begin m := _admin_require('economy.settings');
 return jsonb_build_object('empires', (select count(*) from empires), 'wev_active', (select count(*) from v2_wev where ends_at > now()), 'wev_total', (select count(*) from v2_wev), 'wev_resp', (select count(*) from v2_wev_resp),
  'sport_today', (select count(*) from v2_sport_log where at > now() - interval '24 hours'), 'ops_today', (select count(*) from v2_ops where at > now() - interval '24 hours'), 'sanctions_active', (select count(*) from v2_sanctions where active and expires_at > now()),
  'org_members', (select count(*) from v2_org_members), 'motions_open', (select count(*) from v2_org_motions where status = 'open'), 'ach_claims', (select count(*) from v2_ach), 'season_awards', (select count(*) from v2_season_awards),
  'landmark_levels', (select coalesce(sum(level), 0) from v2_lm), 'riots', (select count(*) from v2_secx where unrest > 60), 'wev_defs', (select coalesce(jsonb_agg(to_jsonb(d) order by d.code), '[]') from v2_wev_defs d)); end $$;

do $$ declare f text; begin
 foreach f in array array['v2_notify(uuid,text,text,text,text)','v2_wev_spawn(uuid,text)','v2_wev_lazy(uuid)','v2_season_close(uuid)'] loop execute format('revoke all on function public.%s from public, anon, authenticated', f); end loop;
 foreach f in array array['v2_wev_state()','v2_wev_respond(bigint,text)','v2_ach_state()','v2_ach_claim(text,text)','v2_season_state()','v2_alerts()','v2_prefs_get()','v2_prefs_set(jsonb)','v2_admin_content_set(text,text,jsonb,text)','v2_admin_wev_spawn(uuid,text,text)','v2_admin_overview()'] loop
  execute format('revoke all on function public.%s from public, anon', f); execute format('grant execute on function public.%s to authenticated', f); end loop;
end $$;
commit;
