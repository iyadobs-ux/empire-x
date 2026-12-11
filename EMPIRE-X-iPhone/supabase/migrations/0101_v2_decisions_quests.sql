-- EMPIRE X 2.0 — 0101: محرك القرارات + المهام + تجربة أول خمس دقائق (إضافي؛ يعتمد على 0100)
-- التراجع: supabase/rollback/rollback_0101.sql
begin;

alter table public.empire_state add column if not exists ftue_welcomed boolean not null default false;

create table if not exists public.v2_decision_defs (
  id text primary key, sector text not null, name_ar text not null, name_en text not null, desc_ar text not null default '',
  cooldown_s int,                      -- null = مرة واحدة فقط
  ftue boolean not null default false, enabled boolean not null default true, options jsonb not null
);
create table if not exists public.v2_decision_log (
  id bigserial primary key, empire_id uuid not null references public.empires(id) on delete cascade,
  decision_id text not null, option_id text not null, applied jsonb not null, created_at timestamptz not null default now()
);
create index if not exists v2_decision_log_idx on public.v2_decision_log (empire_id, decision_id, created_at desc);
create table if not exists public.v2_quest_defs (
  code text primary key, ord int not null, kind text not null default 'ftue', name_ar text not null, name_en text not null,
  desc_ar text not null, desc_en text not null, cond jsonb not null, reward jsonb not null, enabled boolean not null default true
);
create table if not exists public.v2_quest_progress (
  empire_id uuid not null references public.empires(id) on delete cascade, quest_code text not null references public.v2_quest_defs(code),
  claimed_at timestamptz not null default now(), reward jsonb, primary key (empire_id, quest_code)
);

do $$ declare t text; begin
  foreach t in array array['v2_decision_defs','v2_decision_log','v2_quest_defs','v2_quest_progress'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;
grant select on public.v2_decision_defs, public.v2_quest_defs to authenticated;
create policy v2_decision_defs_read on public.v2_decision_defs for select to authenticated using (enabled);
create policy v2_quest_defs_read on public.v2_quest_defs for select to authenticated using (enabled);
grant select on public.v2_decision_log, public.v2_quest_progress to authenticated;
create policy v2_decision_log_own on public.v2_decision_log for select to authenticated
  using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()));
create policy v2_quest_progress_own on public.v2_quest_progress for select to authenticated
  using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()));

-- ===== تعريفات القرارات (معاينة + تطبيق من نفس الدالة) =====
insert into public.v2_decision_defs (id, sector, name_ar, name_en, desc_ar, cooldown_s, ftue, options) values
('ftue_direction','governance','توجّه الدولة','State direction','اختر الاتجاه الذي ستسير عليه دولتك. لكل توجّه ميزة مختلفة.',null,true,
 '[{"id":"economic","label_ar":"اقتصادي","label_en":"Economic","dir":"economic","effects":[{"t":"res.gold","v":4000},{"t":"ind.prosperity","v":5}]},
   {"id":"industrial","label_ar":"صناعي","label_en":"Industrial","dir":"industrial","effects":[{"t":"res.wood","v":3000},{"t":"res.iron","v":2000},{"t":"mod.prod_mult","v":0.05,"dur_h":24}]},
   {"id":"military","label_ar":"عسكري","label_en":"Military","dir":"military","effects":[{"t":"ind.army_loyalty","v":8},{"t":"res.iron","v":2500}]},
   {"id":"developmental","label_ar":"تنموي","label_en":"Developmental","dir":"developmental","effects":[{"t":"ind.satisfaction","v":6},{"t":"ind.stability","v":4}]}]'),
('tax_raise','economy','رفع الضرائب','Raise taxes','يزيد الإيرادات لكنه يخفض رضا الشعب.',21600,false,
 '[{"id":"p3","label_ar":"+3%","label_en":"+3%","effects":[{"t":"ind.tax_rate","v":0.03},{"t":"ind.satisfaction","v":-4}]},
   {"id":"p5","label_ar":"+5%","label_en":"+5%","effects":[{"t":"ind.tax_rate","v":0.05},{"t":"ind.satisfaction","v":-7},{"t":"ind.stability","v":-2}]}]'),
('tax_cut','economy','خفض الضرائب','Cut taxes','ينشّط الاقتصاد ويقلل الإيراد المباشر.',21600,false,
 '[{"id":"m3","label_ar":"-3%","label_en":"-3%","effects":[{"t":"ind.tax_rate","v":-0.03},{"t":"ind.satisfaction","v":3},{"t":"ind.prosperity","v":2}]}]'),
('invest_education','development','الاستثمار في التعليم','Invest in education','رفع تدريجي للإنتاجية خلال 7 أيام.',86400,false,
 '[{"id":"std","label_ar":"استثمار قياسي","label_en":"Standard","cost":{"gold":8000},"effects":[{"t":"mod.prod_mult","v":0.03,"dur_h":168},{"t":"ind.satisfaction","v":2}]}]'),
('military_spending','defense','رفع الإنفاق العسكري','Boost military spending','يرفع ولاء الجيش ويضغط على الميزانية.',43200,false,
 '[{"id":"std","label_ar":"زيادة قياسية","label_en":"Standard","cost":{"gold":6000},"effects":[{"t":"ind.army_loyalty","v":6},{"t":"ind.satisfaction","v":-1}]}]'),
('public_festival','governance','مهرجان وطني','National festival','يرفع الرضا والاستقرار مقابل تكلفة.',86400,false,
 '[{"id":"std","label_ar":"إقامة المهرجان","label_en":"Hold festival","cost":{"gold":3000,"food":2000},"effects":[{"t":"ind.satisfaction","v":8},{"t":"ind.stability","v":2}]}]')
on conflict (id) do nothing;

insert into public.v2_quest_defs (code, ord, kind, name_ar, name_en, desc_ar, desc_en, cond, reward) values
('ftue_q1',1,'ftue','طوّر القصر','Upgrade the palace','طوّر القصر إلى المستوى 2 لفتح مبانٍ جديدة.','Upgrade the palace to level 2.',
 '{"all":[{"type":"hq_level","gte":2}]}','{"gold":5000,"gems":20,"speedup_min":30}'),
('ftue_q2',2,'ftue','أسّس اقتصادك','Start your economy','ابنِ أول منشأة إنتاجية ثم اختر توجّه الدولة.','Build a production facility and choose a direction.',
 '{"all":[{"type":"producer","gte":1},{"type":"direction"}]}','{"gold":8000,"wood":4000,"gems":30,"speedup_min":30}')
on conflict (code) do nothing;

-- ===== مساعدات =====
create or replace function public.v2_quest_met(p_empire uuid, p_cond jsonb) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare c jsonb; ok boolean := true; s empire_state;
begin
  select * into s from empire_state where empire_id = p_empire;
  for c in select * from jsonb_array_elements(p_cond -> 'all') loop
    case c ->> 'type'
      when 'hq_level' then ok := ok and s.hq_level >= (c ->> 'gte')::int;
      when 'producer' then ok := ok and (select count(*) from buildings b join building_defs d on d.code = b.code
                                         where b.empire_id = p_empire and b.level >= 1 and d.kind = 'producer') >= (c ->> 'gte')::int;
      when 'direction' then ok := ok and s.direction is not null;
      else ok := false;
    end case;
  end loop;
  return ok;
end $$;
revoke all on function public.v2_quest_met(uuid, jsonb) from public, anon, authenticated;

create or replace function public.v2_ftue_sync(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
declare s empire_state; q1 boolean; q2 boolean; prod boolean; step int := 1;
begin
  select * into s from empire_state where empire_id = p_empire;
  q1 := exists (select 1 from v2_quest_progress where empire_id = p_empire and quest_code = 'ftue_q1');
  q2 := exists (select 1 from v2_quest_progress where empire_id = p_empire and quest_code = 'ftue_q2');
  prod := v2_quest_met(p_empire, '{"all":[{"type":"producer","gte":1}]}');
  if s.ftue_welcomed then step := 2; end if;
  if q1 then step := 3; end if;
  if q1 and prod then step := 4; end if;
  if q1 and prod and s.direction is not null then step := 5; end if;
  if q2 then step := 6; end if;
  if step > s.onboarding_step then
    update empire_state set onboarding_step = step, ftue_completed_at = case when step = 6 then now() else ftue_completed_at end where empire_id = p_empire;
  end if;
end $$;
revoke all on function public.v2_ftue_sync(uuid) from public, anon, authenticated;

-- ===== محرك القرارات =====
create or replace function public.v2_decision_run(p_empire uuid, p_decision text, p_option text, p_apply boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d v2_decision_defs; o jsonb; e jsonb; s empire_state; last_at timestamptz; k text; v numeric; t text; val numeric; cur numeric; nxt numeric;
        preview jsonb := '[]'; cost jsonb; cap numeric; dur numeric; dir text;
begin
  select * into d from v2_decision_defs where id = p_decision and enabled;
  if not found then raise exception 'DECISION_UNKNOWN'; end if;
  select x into o from jsonb_array_elements(d.options) x where x ->> 'id' = p_option;
  if o is null then raise exception 'OPTION_UNKNOWN'; end if;
  select * into s from empire_state where empire_id = p_empire;
  select max(created_at) into last_at from v2_decision_log where empire_id = p_empire and decision_id = p_decision;
  if last_at is not null and (d.cooldown_s is null or now() < last_at + make_interval(secs => d.cooldown_s)) then raise exception 'COOLDOWN'; end if;
  if s.protection_state = 'revoked' then raise exception 'NOT_ALLOWED'; end if;
  cost := coalesce(o -> 'cost', '{}');
  for k, v in select key, value::numeric from jsonb_each_text(cost) loop
    if (select amount from empire_resources where empire_id = p_empire and res_code = k) < v then raise exception 'INSUFFICIENT_%', upper(k); end if;
    preview := preview || jsonb_build_object('t', 'res.' || k, 'before', (select floor(amount) from empire_resources where empire_id = p_empire and res_code = k), 'delta', -v);
    if p_apply then update empire_resources set amount = amount - v where empire_id = p_empire and res_code = k; end if;
  end loop;
  for e in select * from jsonb_array_elements(o -> 'effects') loop
    t := e ->> 't'; val := (e ->> 'v')::numeric;
    if t like 'ind.%' then
      k := substr(t, 5);
      if k = 'tax_rate' then
        cur := s.tax_rate; nxt := least(0.35, greatest(0.05, cur + val));
        if p_apply then update empire_state set tax_rate = nxt where empire_id = p_empire; end if;
      elsif k in ('satisfaction','stability','army_loyalty','prosperity') then
        execute format('select %I from empire_state where empire_id = $1', k) into cur using p_empire;
        nxt := least(100, greatest(0, cur + least(15, greatest(-15, val))));
        if p_apply then execute format('update empire_state set %I = $2 where empire_id = $1', k) using p_empire, nxt; end if;
      else raise exception 'EFFECT_TARGET_INVALID'; end if;
      preview := preview || jsonb_build_object('t', t, 'before', cur, 'after', nxt);
    elsif t like 'res.%' then
      k := substr(t, 5);
      select amount into cur from empire_resources where empire_id = p_empire and res_code = k;
      cap := v2_cap(p_empire, k);
      nxt := case when cap is null then cur + val else greatest(0, case when val > 0 then greatest(cur, least(cap, cur + val)) else cur + val end) end;
      if p_apply then update empire_resources set amount = nxt where empire_id = p_empire and res_code = k; end if;
      preview := preview || jsonb_build_object('t', t, 'before', floor(cur), 'after', floor(nxt));
    elsif t in ('mod.prod_mult','mod.tax_mult') then
      dur := coalesce((e ->> 'dur_h')::numeric, 24);
      if p_apply then insert into v2_effect_instances (empire_id, target, value, source, expires_at)
        values (p_empire, t, val, 'decision:' || p_decision, now() + make_interval(hours => dur::int)); end if;
      preview := preview || jsonb_build_object('t', t, 'value', val, 'hours', dur);
    else raise exception 'EFFECT_TARGET_INVALID'; end if;
  end loop;
  dir := o ->> 'dir';
  if p_apply then
    if dir is not null then update empire_state set direction = dir where empire_id = p_empire; end if;
    insert into v2_decision_log (empire_id, decision_id, option_id, applied) values (p_empire, p_decision, p_option, preview);
  end if;
  return jsonb_build_object('decision', p_decision, 'option', p_option, 'effects', preview);
end $$;
revoke all on function public.v2_decision_run(uuid, text, text, boolean) from public, anon, authenticated;

create or replace function public.v2_preview_decision(p_decision text, p_option text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); out jsonb;
begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  perform v2_settle_at(eid, now());
  out := v2_decision_run(eid, p_decision, p_option, false);
  return out || jsonb_build_object('preview', true);
end $$;

create or replace function public.v2_apply_decision(p_decision text, p_option text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); out jsonb;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select response into out from v2_idem where user_id = uid and fn = 'decision' and key = p_idem;
  if found then return out; end if;
  perform v2_settle_at(eid, now());
  out := v2_decision_run(eid, p_decision, p_option, true);
  insert into audit_log (actor, action, detail) values (uid, 'v2.decision', jsonb_build_object('empire', eid, 'decision', p_decision, 'option', p_option));
  perform v2_ftue_sync(eid);
  insert into v2_idem values (uid, 'decision', p_idem, out);
  return out;
end $$;

-- ===== المهام =====
create or replace function public.v2_quest_claim(p_code text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); qd v2_quest_defs; out jsonb; k text; v numeric; cap numeric;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select response into out from v2_idem where user_id = uid and fn = 'quest' and key = p_idem;
  if found then return out; end if;
  perform v2_settle_at(eid, now());
  select * into qd from v2_quest_defs where code = p_code and enabled;
  if not found then raise exception 'QUEST_UNKNOWN'; end if;
  if exists (select 1 from v2_quest_progress where empire_id = eid and quest_code = p_code) then raise exception 'ALREADY_CLAIMED'; end if;
  if not v2_quest_met(eid, qd.cond) then raise exception 'NOT_COMPLETED'; end if;
  insert into v2_quest_progress (empire_id, quest_code, reward) values (eid, p_code, qd.reward);
  for k, v in select key, value::numeric from jsonb_each_text(qd.reward) loop
    cap := v2_cap(eid, k);
    update empire_resources set amount = case when cap is null then amount + v else greatest(amount, least(cap, amount + v)) end where empire_id = eid and res_code = k;
  end loop;
  insert into audit_log (actor, action, detail) values (uid, 'v2.quest_claim', jsonb_build_object('empire', eid, 'quest', p_code));
  perform v2_ftue_sync(eid);
  out := jsonb_build_object('ok', true, 'reward', qd.reward, 'step', (select onboarding_step from empire_state where empire_id = eid));
  insert into v2_idem values (uid, 'quest', p_idem, out);
  return out;
end $$;

-- ===== FTUE: حالة + المستشار + تخطي =====
create or replace function public.v2_ftue_welcome() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire();
begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  update empire_state set ftue_welcomed = true where empire_id = eid;
  perform v2_ftue_sync(eid);
  return jsonb_build_object('ok', true, 'step', (select onboarding_step from empire_state where empire_id = eid));
end $$;

create or replace function public.v2_ftue_skip(p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); out jsonb;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select response into out from v2_idem where user_id = uid and fn = 'ftue_skip' and key = p_idem;
  if found then return out; end if;
  update empire_state set onboarding_step = 6, ftue_welcomed = true, ftue_completed_at = coalesce(ftue_completed_at, now()) where empire_id = eid;
  out := jsonb_build_object('ok', true, 'step', 6, 'skipped', true);
  insert into v2_idem values (uid, 'ftue_skip', p_idem, out);
  return out;
end $$;

create or replace function public.v2_advisor() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); s empire_state; r jsonb; msgs jsonb := '[]'; busy boolean; food numeric;
begin
  if eid is null then return '[]'; end if;
  select * into s from empire_state where empire_id = eid;
  select exists (select 1 from build_queue where empire_id = eid and state = 'active') into busy;
  select amount into food from empire_resources where empire_id = eid and res_code = 'food';
  if s.onboarding_step = 1 then msgs := msgs || jsonb_build_object('key','welcome','p',1,'ar','مرحبًا بك يا مولاي! دولتك جاهزة. لنبدأ بتطوير القصر.','en','Welcome, my lord! Your state is ready. Let us start by upgrading the palace.');
  elsif s.onboarding_step = 2 then msgs := msgs || jsonb_build_object('key','upgrade_hq','p',1,'ar','اضغط على القصر وطوّره للمستوى 2.','en','Tap the palace and upgrade it to level 2.','target','hq');
  elsif s.onboarding_step = 3 then msgs := msgs || jsonb_build_object('key','build_producer','p',1,'ar','ابنِ مزرعة أو معسكر أخشاب لبدء الإنتاج.','en','Build a farm or lumberyard to start production.','target','farm');
  elsif s.onboarding_step = 4 then msgs := msgs || jsonb_build_object('key','direction','p',1,'ar','حان وقت أول قرار استراتيجي: اختر توجّه الدولة.','en','Time for your first strategic decision: choose a direction.','target','decision:ftue_direction');
  elsif s.onboarding_step = 5 then msgs := msgs || jsonb_build_object('key','claim_q2','p',1,'ar','أحسنت! استلم مكافأة مهمتك الثانية.','en','Well done! Claim your second mission reward.','target','quest:ftue_q2'); end if;
  if s.protection_state = 'expiring' then msgs := msgs || jsonb_build_object('key','protection_expiring','p',0,'ar','تقترب نهاية حمايتك. استعد للدفاع.','en','Your protection is ending soon.'); end if;
  if food <= 0 then msgs := msgs || jsonb_build_object('key','food_shortage','p',0,'ar','نفد الغذاء! ابنِ مزارع قبل أن ينخفض الرضا.','en','Food has run out! Build farms.'); end if;
  if s.onboarding_step >= 6 and not busy then msgs := msgs || jsonb_build_object('key','queue_idle','p',2,'ar','طابور البناء فارغ. طوّر مبنى الآن.','en','Your build queue is idle.'); end if;
  if s.stability < 30 then msgs := msgs || jsonb_build_object('key','low_stability','p',0,'ar','الاستقرار منخفض جدًا. فكّر في مهرجان أو خفض الضرائب.','en','Stability is very low.'); end if;
  return msgs;
end $$;

create or replace function public.v2_ftue_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); s empire_state; q jsonb; d jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if eid is null then return jsonb_build_object('empire', false); end if;
  perform 1 from empire_state where empire_id = eid for update;
  perform v2_settle_at(eid, now()); perform v2_ftue_sync(eid);
  select * into s from empire_state where empire_id = eid;
  select jsonb_agg(jsonb_build_object('code', qd.code, 'name_ar', qd.name_ar, 'name_en', qd.name_en, 'desc_ar', qd.desc_ar, 'desc_en', qd.desc_en,
      'reward', qd.reward, 'met', v2_quest_met(eid, qd.cond), 'claimed', exists (select 1 from v2_quest_progress p where p.empire_id = eid and p.quest_code = qd.code)) order by qd.ord)
    into q from v2_quest_defs qd where qd.enabled;
  select jsonb_agg(jsonb_build_object('id', x.id, 'sector', x.sector, 'name_ar', x.name_ar, 'name_en', x.name_en, 'desc_ar', x.desc_ar, 'ftue', x.ftue, 'options', x.options,
      'ready', not exists (select 1 from v2_decision_log l where l.empire_id = eid and l.decision_id = x.id
                           and (x.cooldown_s is null or now() < l.created_at + make_interval(secs => x.cooldown_s))))
      order by x.ftue desc, x.id) into d from v2_decision_defs x where x.enabled;
  return jsonb_build_object('empire', true, 'step', s.onboarding_step, 'completed', s.ftue_completed_at is not null, 'direction', s.direction,
    'quests', coalesce(q, '[]'), 'decisions', coalesce(d, '[]'), 'advisor', v2_advisor(),
    'indicators', jsonb_build_object('satisfaction', round(s.satisfaction, 1), 'stability', round(s.stability, 1), 'army_loyalty', round(s.army_loyalty, 1),
                                      'prosperity', round(s.prosperity, 1), 'tax_rate', s.tax_rate, 'pop', floor(s.pop)));
end $$;

revoke all on function public.v2_preview_decision(text,text), public.v2_apply_decision(text,text,text), public.v2_quest_claim(text,text),
  public.v2_ftue_welcome(), public.v2_ftue_skip(text), public.v2_advisor(), public.v2_ftue_state() from public, anon;
grant execute on function public.v2_preview_decision(text,text), public.v2_apply_decision(text,text,text), public.v2_quest_claim(text,text),
  public.v2_ftue_welcome(), public.v2_ftue_skip(text), public.v2_advisor(), public.v2_ftue_state() to authenticated;
commit;
