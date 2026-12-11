-- rollback 0105: يعيد v2_settle_at الأصلية ويحذف نظام الجيوش (جداول جديدة فقط)
begin;
drop function if exists public.v2_targets(), public.v2_attack(uuid,jsonb,text), public.v2_military(), public.v2_train(text,int,text), public.v2_military_settle(uuid);
drop table if exists public.v2_battles, public.v2_train_queue, public.v2_troops, public.v2_troop_defs;
delete from public.game_settings where key in ('v2.protection_hard_days','v2.protection_extend_days','v2.attack_cooldown_min','v2.loot_pct','v2.loot_min_ratio','v2.max_train_batch');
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
commit;
