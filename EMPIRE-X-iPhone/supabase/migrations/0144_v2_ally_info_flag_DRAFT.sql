-- 0144 (مسودة محلية — لا تُطبَّق دون موافقة المالك). يجعل تنبيه مغادرة التحالف يعكس حالة العلم الفعلية:
-- v2_ally_info تُغلَّف وتُضاف إليها ally_attack_cd_h = قيمة v2.guard_ally_cooldown_h إن كان v2.guard_ally_cooldown_on=1، وإلا 0. لا أثر على أي بيانات.
begin;
do $$ begin
  if to_regprocedure('public.v2_ally_info_core()') is null then alter function public.v2_ally_info() rename to v2_ally_info_core; end if;
end $$;
revoke all on function public.v2_ally_info_core() from public, anon, authenticated;
create or replace function public.v2_ally_info() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin
  return v2_ally_info_core() || jsonb_build_object('ally_attack_cd_h',
    case when v2_num('v2.guard_ally_cooldown_on',0) = 1 then v2_num('v2.guard_ally_cooldown_h',72) else 0 end);
end $$;
revoke all on function public.v2_ally_info() from public, anon; grant execute on function public.v2_ally_info() to authenticated;
commit;
