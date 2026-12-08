-- تراجع 0024: يزيل الجدولة ودالة الحذف. يُبقي player_ux_daily (إحصاءات مجمّعة مجهولة) لتجنب فقد البيانات؛ احذفه يدويًا عند الحاجة.
do $$ begin
  if exists(select 1 from pg_extension where extname='pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname='ux_events_purge';
  end if;
end $$;
drop function if exists public.purge_ux_events(int);
