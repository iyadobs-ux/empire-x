-- rollback 0107: يعيد v2_quest_met (0101) ويحذف الأحداث/المهام الدورية/الموسم. لا يمس بيانات لاعبين قائمة سوى عمودين جديدين فارغين.
begin;
drop function if exists public.v2_world_hub(), public.v2_checkin(), public.v2_season_info(), public.v2_event_join(bigint), public.v2_periodic_claim(text), public.v2_period_start(text), public.v2_period_key(text);
delete from public.v2_quest_progress where quest_code like 'ach\_%';
delete from public.v2_quest_defs where code like 'ach\_%';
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
drop function if exists public.v2_metric(uuid,text,timestamptz);
drop table if exists public.v2_periodic_claims, public.v2_periodic_defs, public.v2_event_claims, public.v2_events;
alter table public.empire_state drop column if exists last_seen_at, drop column if exists return_claimed_at;
delete from public.game_settings where key in ('v2.season_days','v2.server_days','v2.return_hours','v2.return_cooldown_days');
commit;
