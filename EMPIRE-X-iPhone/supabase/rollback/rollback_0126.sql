create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void language plpgsql security definer set search_path = public as $$
begin perform v2_settle_core(p_empire, p_now); perform v2_ind_settle(p_empire); perform v2_mil_upkeep(p_empire); perform v2_secx_settle(p_empire); end $$;
drop function if exists public.v2_treasury_sink(uuid); drop table if exists public.v2_sink_state;
delete from public.game_settings where key like 'v2.sink\_%';
