-- تراجع 0020: يعيد السعة القصوى إلى 174 (لا يُنفذ إن كان سيرفر يضم 175 لاعبًا).
begin;
do $$ begin if exists(select 1 from public.servers s where (select count(*) from public.server_players p where p.server_id=s.id)>174) then raise exception 'server with 175 players — cannot roll back'; end if; end $$;
update public.servers set max_players=174 where max_players=175;
alter table public.servers drop constraint if exists servers_max_players_check;
alter table public.servers add constraint servers_max_players_check check (max_players between 1 and 174);
alter table public.servers alter column max_players set default 174;
do $$
declare f record;
begin
  for f in select p.oid from pg_proc p join pg_namespace s on s.oid=p.pronamespace
           where s.nspname='public' and p.prosrc like '%175%'
             and p.proname in ('admin_create_server','admin_set_server','admin_server_save','admin_dashboard','_validate_target','_admin_dashboard_core')
  loop execute replace(pg_get_functiondef(f.oid),'175','174'); end loop;
end $$;
commit;
