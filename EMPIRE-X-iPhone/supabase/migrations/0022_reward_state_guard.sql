-- EMPIRE X — 0022: admin_reward_state يتحقق من الصلاحية قبل قراءة الحملة (P3: كان يُرجع NOT_FOUND لغير المخوَّل فيكشف وجود المعرّف).
-- لا يغيّر أي منطق للحالات ولا الصلاحيات المطلوبة ولا التدقيق. آمن للتكرار. Staging أولًا؛ Production باعتماد مستقل.
begin;
create or replace function public.admin_reward_state(p_id uuid,p_state text,p_reason text) returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare c public.reward_campaigns; rs text:=public._admin_reason(p_reason);
begin
  -- الصلاحية أولًا (قبل أي قراءة للحملة): لا كشف لوجود حملة لغير المخوَّل
  perform public._admin_require(case when p_state='approved' then 'rewards.approve' when p_state in ('active','paused','ended') then 'rewards.distribute' else 'rewards.view' end);
  select * into c from public.reward_campaigns where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if p_state='approved' then perform public._admin_require('rewards.approve'); if c.state<>'draft' then raise exception 'BAD_STATE'; end if;
    if public.setting('reward_two_person')=1 and c.created_by=auth.uid() then raise exception 'SECOND_APPROVER_REQUIRED'; end if;
    update public.reward_campaigns set state='approved',approved_by=auth.uid(),approved_at=now() where id=p_id;
  elsif p_state='active' then perform public._admin_require('rewards.distribute'); if c.state not in ('approved','paused') then raise exception 'NOT_APPROVED'; end if;
    update public.reward_campaigns set state='active',activated_by=auth.uid(),activated_at=coalesce(activated_at,now()) where id=p_id;
  elsif p_state in ('paused','ended') then perform public._admin_require('rewards.distribute'); if c.state not in ('active','approved','paused') then raise exception 'BAD_STATE'; end if;
    update public.reward_campaigns set state=p_state where id=p_id;
  else raise exception 'BAD_VALUE'; end if;
  perform public._admin_audit('reward.state','reward',p_id::text,jsonb_build_object('state',c.state),jsonb_build_object('state',p_state),rs); return p_state; end $$;
do $$ begin if position('_admin_require(case when p_state' in pg_get_functiondef('public.admin_reward_state(uuid,text,text)'::regprocedure))=0 then raise exception '0022: guard missing'; end if; end $$;
commit;
