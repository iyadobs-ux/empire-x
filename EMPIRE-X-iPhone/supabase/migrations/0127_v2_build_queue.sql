-- 0127: طابور بناء متعدد (نشط + منتظرون): خانة ثانية عند قصر ≥4 وثالثة عند ≥8. تُخصم التكلفة عند الإدراج، يبدأ المنتظر لحظة انتهاء السابق (تسلسل صارم)، إلغاء المنتظر يردّ التكلفة كاملة. لا تغيير على عنصر نشط؛ حدّ الخانات 0 = السلوك السابق تمامًا.
insert into public.game_settings (key,value) values ('v2.queue_slot2_hq','4'),('v2.queue_slot3_hq','8') on conflict (key) do nothing;
alter table public.build_queue add column if not exists dur_s numeric;
alter table public.build_queue drop constraint if exists build_queue_state_check;
alter table public.build_queue add constraint build_queue_state_check check (state in ('active','queued','done','cancelled'));

CREATE OR REPLACE FUNCTION public.v2_settle_core(p_empire uuid, p_now timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s empire_state; t0 timestamptz; q record; seg numeric; max_h numeric := v2_num('v2.max_offline_h', 12);
        drift numeric; tsat numeric; tst numeric; food numeric; pw numeric; hq int; ended text;
begin
  select * into s from empire_state where empire_id = p_empire for update;
  if not found then return; end if;
  if p_now <= s.last_settled_at then return; end if;
  t0 := greatest(s.last_settled_at, p_now - make_interval(secs => max_h * 3600));
  loop
    select * into q from build_queue where empire_id = p_empire and state = 'active' and ends_at <= p_now order by ends_at limit 1;
    exit when not found;
    seg := greatest(0, extract(epoch from (least(q.ends_at, p_now) - t0)) / 3600);
    perform v2_accrue(p_empire, seg, least(q.ends_at, p_now));
    t0 := greatest(t0, q.ends_at);
    update buildings set level = q.to_level where empire_id = p_empire and code = q.building_code;
    update build_queue set state = 'done', completed_at = q.ends_at where id = q.id;
    if q.building_code = 'hq' then update empire_state set hq_level = q.to_level where empire_id = p_empire; end if;
    -- ترقية أول عنصر منتظر ليبدأ لحظة انتهاء السابق (تسلسل صارم، لا فجوات ولا تداخل)
    update build_queue set state = 'active', started_at = q.ends_at, ends_at = q.ends_at + make_interval(secs => greatest(2, coalesce(dur_s, 2)))
      where id = (select id from build_queue where empire_id = p_empire and state = 'queued' order by started_at, id limit 1);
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
end $function$;

CREATE OR REPLACE FUNCTION public.v2_snapshot()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare qd jsonb; eid uuid := v2_my_empire(); s empire_state; e empires; res jsonb; bl jsonb; qu jsonb; eff numeric;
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
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'code', building_code, 'to_level', to_level, 'dur_s', dur_s, 'cost', cost) order by started_at, id), '[]')
    into qd from build_queue where empire_id = eid and state = 'queued';
  return jsonb_build_object('server_time', now(), 'empire', to_jsonb(e) - 'user_id', 'cell', (select jsonb_build_object('q', q, 'r', r, 'terrain', terrain, 'resource', resource_type) from land_cells where id = e.cell_id),
    'state', to_jsonb(s) - 'empire_id', 'resources', res, 'buildings', bl, 'queue', qu, 'queued', qd, 'qslots', (case when s.hq_level >= v2_num('v2.queue_slot2_hq',4) then 1 else 0 end + case when s.hq_level >= v2_num('v2.queue_slot3_hq',8) then 1 else 0 end),
    'protection', jsonb_build_object('state', s.protection_state, 'ends_at', s.protection_ends_at, 'reason', s.protection_ended_reason,
      'need_hq', v2_num('v2.protection_hq', 8), 'need_power', v2_num('v2.protection_power', 10000), 'hq', s.hq_level, 'power', s.power, 'ftue_done', s.ftue_completed_at is not null));
end $function$;

CREATE OR REPLACE FUNCTION public.v2_build_start(p_code text, p_idem text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare qslots int; nq int; last_end timestamptz; queued boolean := false; uid uuid := auth.uid(); eid uuid := v2_my_empire(); s empire_state; d building_defs; lvl int; tgt int; cost jsonb; k text; v numeric;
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
  select coalesce(max(to_level), lvl) into lvl from build_queue where empire_id = eid and building_code = p_code and state in ('active','queued');
  tgt := lvl + 1;
  if tgt > d.max_level then raise exception 'MAX_LEVEL'; end if;
  if d.unlock_hq > s.hq_level then raise exception 'LOCKED_BY_HQ'; end if;
  if p_code <> 'hq' and tgt > s.hq_level + 0 then raise exception 'EXCEEDS_HQ'; end if;
  queued := exists (select 1 from build_queue where empire_id = eid and state = 'active');
  if queued then
    qslots := (case when s.hq_level >= v2_num('v2.queue_slot2_hq',4) then 1 else 0 end) + (case when s.hq_level >= v2_num('v2.queue_slot3_hq',8) then 1 else 0 end);
    select count(*) into nq from build_queue where empire_id = eid and state = 'queued';
    if nq >= qslots then raise exception 'QUEUE_BUSY'; end if;
  end if;
  cost := v2_build_cost(p_code, tgt);
  for k, v in select key, value::numeric from jsonb_each_text(cost) loop
    if (select amount from empire_resources where empire_id = eid and res_code = k) < v then raise exception 'INSUFFICIENT_%', upper(k); end if;
  end loop;
  for k, v in select key, value::numeric from jsonb_each_text(cost) loop
    update empire_resources set amount = amount - v where empire_id = eid and res_code = k;
  end loop;
  secs := d.base_time_s * power(d.g_time, tgt - 1) * case when s.onboarding_step < 6 then v2_num('v2.ftue_time_factor', 0.02) else 1 end;
  if queued then
    select max(ends_at) into last_end from build_queue where empire_id = eid and state in ('active','queued');
    insert into build_queue (empire_id, building_code, from_level, to_level, ends_at, cost, state, dur_s)
    values (eid, p_code, lvl, tgt, last_end + make_interval(secs => greatest(2, secs)), cost, 'queued', greatest(2, secs)) returning * into q;
  else
    insert into build_queue (empire_id, building_code, from_level, to_level, ends_at, cost, dur_s)
    values (eid, p_code, lvl, tgt, now() + make_interval(secs => greatest(2, secs)), cost, greatest(2, secs)) returning * into q;
  end if;
  insert into audit_log (actor, action, detail) values (uid, 'v2.build_start', jsonb_build_object('empire', eid, 'code', p_code, 'to', tgt, 'queued', queued));
  out := jsonb_build_object('ok', true, 'queue_id', q.id, 'ends_at', q.ends_at, 'to_level', tgt, 'cost', cost, 'queued', queued);
  insert into v2_idem values (uid, 'build', p_idem, out);
  return out;
end $function$;

create or replace function public.v2_build_cancel(p_queue uuid, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); q build_queue; k text; v numeric; out jsonb;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select response into out from v2_idem where user_id = uid and fn = 'build_cancel' and key = p_idem;
  if found then return out; end if;
  perform v2_settle_at(eid, now());
  select * into q from build_queue where id = p_queue and empire_id = eid and state = 'queued' for update;
  if not found then raise exception 'QUEUE_NOT_QUEUED'; end if;
  update build_queue set state = 'cancelled', completed_at = now() where id = q.id;
  for k, v in select key, value::numeric from jsonb_each_text(q.cost) loop
    update empire_resources set amount = amount + v where empire_id = eid and res_code = k;  -- ردّ كامل (لا ربح: يعود ما دُفع فقط)
  end loop;
  insert into audit_log (actor, action, detail) values (uid, 'v2.build_cancel', jsonb_build_object('empire', eid, 'code', q.building_code, 'to', q.to_level));
  out := jsonb_build_object('ok', true, 'refunded', q.cost);
  insert into v2_idem values (uid, 'build_cancel', p_idem, out);
  return out;
end $$;
revoke all on function public.v2_build_cancel(uuid,text) from public, anon;
grant execute on function public.v2_build_cancel(uuid,text) to authenticated;
