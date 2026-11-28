-- EMPIRE X — 0005: سعة السيرفرات = عدد الدول (174، لاعب واحد لكل دولة) + تحقق مدخلات الإدارة
-- تحديث تدريجي آمن: لا يحذف جداول ولا بيانات لاعبين. يمكن تشغيله أكثر من مرة.

update public.servers set max_players=174 where max_players>174;
alter table public.servers alter column max_players set default 174;
alter table public.servers drop constraint if exists servers_max_players_check;
alter table public.servers add constraint servers_max_players_check check (max_players between 1 and 174);

create or replace function public.admin_create_server(p_name text,p_max int,p_private boolean,p_code text default null) returns uuid language plpgsql security definer set search_path=public as $$
declare i uuid; nm text:=btrim(coalesce(p_name,''));
begin perform public.admin_guard();
  if char_length(nm) not between 2 and 60 then raise exception 'BAD_NAME'; end if;
  if p_max is null or p_max<1 or p_max>174 then raise exception 'BAD_CAPACITY'; end if;
  if p_private and char_length(coalesce(p_code,''))<4 then raise exception 'BAD_CODE'; end if;
  insert into public.servers(name,max_players,is_private,join_code) values(nm,p_max,p_private,case when p_private then p_code end) returning id into i;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'create_server',jsonb_build_object('id',i,'name',nm,'max',p_max,'private',p_private));
  return i;
end $$;

create or replace function public.admin_set_server(p_server uuid,p_status text,p_max int) returns void language plpgsql security definer set search_path=public as $$
declare n int;
begin perform public.admin_guard();
  if p_max is null or p_max<1 or p_max>174 then raise exception 'BAD_CAPACITY'; end if;
  select count(*) into n from public.server_players where server_id=p_server;
  if p_max<n then raise exception 'CAPACITY_BELOW_PLAYERS'; end if;
  update public.servers set status=p_status,max_players=p_max where id=p_server;
  if not found then raise exception 'NO_SERVER'; end if;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_server',jsonb_build_object('id',p_server,'status',p_status,'max',p_max));
end $$;

revoke execute on function public.admin_create_server(text,int,boolean,text), public.admin_set_server(uuid,text,int) from public, anon;
grant execute on function public.admin_create_server(text,int,boolean,text), public.admin_set_server(uuid,text,int) to authenticated, service_role;
