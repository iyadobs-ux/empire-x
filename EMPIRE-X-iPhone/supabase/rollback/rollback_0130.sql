begin;
update public.building_defs d set g_out = b.g_out from public.v2_balance_backup_0130 b where d.code = b.code;
commit;
