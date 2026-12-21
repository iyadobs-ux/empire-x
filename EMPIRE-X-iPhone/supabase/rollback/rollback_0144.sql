-- rollback_0144: يعيد v2_ally_info الأصلية (النواة) باسمها.
begin;
drop function if exists public.v2_ally_info();
alter function public.v2_ally_info_core() rename to v2_ally_info;
revoke all on function public.v2_ally_info() from public, anon; grant execute on function public.v2_ally_info() to authenticated;
commit;
