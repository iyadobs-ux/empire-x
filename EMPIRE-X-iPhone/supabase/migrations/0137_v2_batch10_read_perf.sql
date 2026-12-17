-- 0137 (الدفعة 10): أداء القراءة. (1) v2_snapshot بلا تسوية كاملة عند تكرار الاستدعاء خلال 3 ثوان. (2) v2_targets بحد أعلى 200 صف. لا تغيير في الاقتصاد. لم يُطبَّق على أي بيئة خارجية.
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
  -- الدفعة 10: قراءة اللقطة لا تُجري تسوية كاملة (كتابة + قفل) إن كانت آخر تسوية أحدث من v2.snapshot_settle_min_s (افتراضي 3 ثوان).
  -- كل RPC يغيّر الأرصدة يسوّي بنفسه، فلا أثر على صحة الأرصدة؛ فقط تأخير عرض ≤ 3 ثوان في الأرقام.
  if (select now() - last_settled_at from empire_state where empire_id = eid) >= make_interval(secs => v2_num('v2.snapshot_settle_min_s', 3)) then
    perform 1 from empire_state where empire_id = eid for update;
    perform v2_settle_at(eid, now());
  end if;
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

create or replace function public.v2_targets() returns jsonb language sql stable security definer set search_path = public as $$
  with me as materialized (select e.id, e.server_id from empires e where e.id = (select v2_my_empire()))
  select coalesce(jsonb_agg(x.j order by x.pw desc), '[]') from (
    select jsonb_build_object('id', e.id, 'name', e.name, 'flag', e.flag, 'power', s.power, 'hq', s.hq_level, 'protected', s.protection_state in ('active','expiring')) j, s.power pw
    from me join empires e on e.server_id = me.server_id and e.id <> me.id join empire_state s on s.empire_id = e.id
    order by s.power desc limit 200) x $$;
revoke execute on function public.v2_targets() from public, anon; grant execute on function public.v2_targets() to authenticated, service_role;
revoke execute on function public.v2_snapshot() from public, anon; grant execute on function public.v2_snapshot() to authenticated, service_role;
