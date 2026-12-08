-- 0024: احتفاظ تحليلات تجربة اللاعب — البيانات الخام ≤ 90 يومًا، ثم تجميع مجهول الهوية وحذف تلقائي.
-- تكميلية لـ 0021 (لا تعدّلها). لا بريد ولا IP ولا محتوى دردشة ولا رموز؛ الجدول المجمّع بلا user_id ولا sess.
create table if not exists public.player_ux_daily(
  day date not null,
  name text not null,
  tab text not null default '',
  device text not null default '',
  lang text not null default '',
  events bigint not null default 0,
  users int not null default 0,
  primary key(day,name,tab,device,lang)
);
alter table public.player_ux_daily enable row level security;
revoke all on public.player_ux_daily from public, anon, authenticated;

create or replace function public.purge_ux_events(p_keep_days int default 90)
returns int language plpgsql security definer set search_path=public as $$
declare cut timestamptz; n int;
begin
  -- لا يُسمح بمدة أطول من 90 يومًا ولا أقصر من يوم
  cut:=date_trunc('day',now())-make_interval(days=>least(greatest(coalesce(p_keep_days,90),1),90));
  insert into public.player_ux_daily(day,name,tab,device,lang,events,users)
    select created_at::date,name,coalesce(tab,''),coalesce(device,''),coalesce(lang,''),count(*),count(distinct user_id)
    from public.player_ux_events where created_at<cut
    group by 1,2,3,4,5
  on conflict(day,name,tab,device,lang) do update
    set events=player_ux_daily.events+excluded.events, users=greatest(player_ux_daily.users,excluded.users);
  delete from public.player_ux_events where created_at<cut;
  get diagnostics n=row_count;
  return n;
end $$;
revoke execute on function public.purge_ux_events(int) from public, anon, authenticated;

-- جدولة يومية عند توفر pg_cron (03:17 UTC)؛ تُتخطى بأمان إن لم يتوفر
do $$ begin
  if exists(select 1 from pg_extension where extname='pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname='ux_events_purge';
    perform cron.schedule('ux_events_purge','17 3 * * *','select public.purge_ux_events(90)');
  end if;
end $$;
