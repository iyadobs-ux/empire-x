-- تراجع 0135: إعادة التنفيذ لـPUBLIC للدوال المسجّلة فقط، ثم إزالة جدول النسخة.
do $$ declare r record; begin
  if to_regclass('public.v2_b8_acl_backup') is not null then
    for r in select fn from public.v2_b8_acl_backup loop execute format('grant execute on function %s to public', r.fn); end loop;
    drop table public.v2_b8_acl_backup;
  end if;
end $$;
