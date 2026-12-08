-- تراجع 0022: يعيد admin_reward_state إلى تعريف 0012 الأصلي.
begin;
create or replace function public.admin_reward_state(p_id uuid,p_state text,p_reason text) returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare c public.reward_campaigns; rs text:=public._admin_reason(p_reason);
begin select * into c from public.reward_campaigns where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if p_state='approved' then perform public._admin_require('rewards.approve'); if c.state<>'draft' then raise exception 'BAD_STATE'; end if;
    if public.setting('reward_two_person')=1 and c.created_by=auth.uid() then raise exception 'SECOND_APPROVER_REQUIRED'; end if;
    update public.reward_campaigns set state='approved',approved_by=auth.uid(),approved_at=now() where id=p_id;
  elsif p_state='active' then perform public._admin_require('rewards.distribute'); if c.state not in ('approved','paused') then raise exception 'NOT_APPROVED'; end if;
    update public.reward_campaigns set state='active',activated_by=auth.uid(),activated_at=coalesce(activated_at,now()) where id=p_id;
  elsif p_state in ('paused','ended') then perform public._admin_require('rewards.distribute'); if c.state not in ('active','approved','paused') then raise exception 'BAD_STATE'; end if;
    update public.reward_campaigns set state=p_state where id=p_id;
  else raise exception 'BAD_VALUE'; end if;
  perform public._admin_audit('reward.state','reward',p_id::text,jsonb_build_object('state',c.state),jsonb_build_object('state',p_state),rs); return p_state; end $$;
commit;
