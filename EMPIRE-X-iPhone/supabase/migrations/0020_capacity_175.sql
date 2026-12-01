-- EMPIRE X — 0020: سعة السيرفر = 175 (عدد الدول بعد إضافة البحرين). Staging أولًا؛ Production بعد اعتماد مستقل.
-- لا يمس بيانات اللاعبين. يرفع سعة السيرفرات التي كانت على السعة الكاملة (174) فقط.
begin;
alter table public.servers drop constraint if exists servers_max_players_check;
alter table public.servers add constraint servers_max_players_check check (max_players between 1 and 175);
alter table public.servers alter column max_players set default 175;
update public.servers set max_players=175 where max_players=174;
-- كل الدوال التي تحمل حد السعة 174 (التحقق، القيمة الافتراضية، لوحة الإدارة) — تعديل نصي محصور ومتحقق منه
do $$
declare f record; src text; n int;
begin
  for f in select p.oid, p.proname from pg_proc p join pg_namespace s on s.oid=p.pronamespace
           where s.nspname='public' and p.prosrc like '%174%'
             and p.proname in ('admin_create_server','admin_set_server','admin_server_save','admin_dashboard','_validate_target','_admin_dashboard_core')
  loop
    src:=pg_get_functiondef(f.oid);
    -- يجب ألا يظهر 174 إلا في سياقات السعة المعروفة
    n:=(length(src)-length(replace(src,'174','')))/3;
    if src ~ '[0-9]174|174[0-9]' then raise exception 'unexpected 174 context in %',f.proname; end if;
    execute replace(src,'174','175');
    raise notice '0020: % (% occurrences)',f.proname,n;
  end loop;
end $$;
do $$ begin
  if exists(select 1 from pg_proc p join pg_namespace s on s.oid=p.pronamespace where s.nspname='public' and p.prosrc like '%174%'
            and p.proname in ('admin_create_server','admin_set_server','admin_server_save','admin_dashboard','_validate_target','_admin_dashboard_core')) then
    raise exception '0020: 174 still present'; end if;
end $$;
commit;
