-- EMPIRE X — 0021: تحليلات تجربة اللاعب (Staging أولًا؛ Production بعد اعتماد مستقل).
-- إضافي وآمن للتكرار. لا يمس بيانات اللاعبين ولا الأرصدة ولا المعادلات. لا يخزّن بيانات شخصية: معرّف الحساب + اسم حدث من قائمة بيضاء + خصائص صغيرة.
-- الكتابة عبر الدالة log_ux_events فقط (معدل محدود)، والقراءة عبر admin_ux_metrics لمن يملك analytics.view.
begin;

create table if not exists public.player_ux_events(
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  server_id uuid,
  sess text not null,
  name text not null check (name ~ '^[a-z][a-z0-9_]{1,39}$'),
  tab text,
  props jsonb not null default '{}'::jsonb,
  lang text,
  device text,
  client_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists player_ux_events_user_at_idx on public.player_ux_events(user_id, created_at);
create index if not exists player_ux_events_name_at_idx on public.player_ux_events(name, created_at);
create index if not exists player_ux_events_sess_idx on public.player_ux_events(sess, created_at);
alter table public.player_ux_events enable row level security;
revoke all on public.player_ux_events from public, anon, authenticated;

-- ===== كتابة الأحداث (دفعات حتى 50، 300 حدث/دقيقة/لاعب، أسماء من القائمة البيضاء فقط)
create or replace function public.log_ux_events(p_events jsonb, p_session text default null, p_meta jsonb default null)
returns int language plpgsql security definer set search_path=public, pg_temp as $$
declare me uuid:=auth.uid(); e jsonb; n int:=0; nm text; pr jsonb; sv uuid; sess text; allowed text[];
begin
  if me is null then return 0; end if;
  if p_events is null or jsonb_typeof(p_events)<>'array' then return 0; end if;
  if (select count(*) from public.player_ux_events where user_id=me and created_at>now()-interval '1 minute')>=300 then return 0; end if;
  allowed:=array['session_start','tutorial_step','tutorial_skip','tutorial_complete','goal_step','goal_done','stage_done','decision',
                 'advisor_click','advisor_view','achievement','away_report_open','country_pick','screen_view','lang_change','error_seen'];
  sess:=left(regexp_replace(coalesce(p_session,'-'),'[^A-Za-z0-9_-]','','g'),24); if sess='' then sess:='-'; end if;
  begin sv:=nullif(p_meta->>'server','')::uuid; exception when others then sv:=null; end;
  for e in select value from jsonb_array_elements(p_events) limit 50 loop
    nm:=e->>'n';
    if nm is null or not (nm=any(allowed)) then continue; end if;
    pr:=case when jsonb_typeof(e->'p')='object' and length((e->'p')::text)<=500 then e->'p' else '{}'::jsonb end;
    insert into public.player_ux_events(user_id,server_id,sess,name,tab,props,lang,device,client_at)
    values(me,sv,sess,nm,left(e->>'tab',24),pr,
           case when p_meta->>'lang' in ('ar','en') then p_meta->>'lang' end,
           case when p_meta->>'device' in ('mobile','tablet','desktop') then p_meta->>'device' end,
           case when (e->>'t') ~ '^[0-9]{10,14}$' then to_timestamp(((e->>'t')::numeric)/1000.0) end);
    n:=n+1;
  end loop;
  return n;
end $$;
revoke execute on function public.log_ux_events(jsonb,text,jsonb) from public, anon;
grant execute on function public.log_ux_events(jsonb,text,jsonb) to authenticated, service_role;

-- ===== مؤشرات الإدارة (قراءة فقط). الفترة 1–365 يومًا.
create or replace function public.admin_ux_metrics(p_days int default 30)
returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare d int:=least(greatest(coalesce(p_days,30),1),365); since timestamptz; r jsonb;
begin
  perform public._admin_require('analytics.view');
  since:=now()-make_interval(days=>d);
  with ev as (select * from public.player_ux_events where created_at>=since),
  first_ev as (select user_id,min(created_at)::date d0 from public.player_ux_events group by user_id),
  cohort as (select user_id,d0 from first_ev where d0>=since::date),
  act as (select distinct user_id,created_at::date d from public.player_ux_events),
  ret as (select c.user_id,c.d0,
            exists(select 1 from act a where a.user_id=c.user_id and a.d=c.d0+1) d1,
            exists(select 1 from act a where a.user_id=c.user_id and a.d=c.d0+7) d7,
            exists(select 1 from act a where a.user_id=c.user_id and a.d=c.d0+30) d30 from cohort c),
  gdone as (select user_id,min((props->>'sec')::numeric) sec from ev where name='goal_done' and props->>'sec' ~ '^[0-9]+(\.[0-9]+)?$' group by user_id),
  sess_last as (select distinct on (sess) sess,user_id,tab,created_at from ev order by sess,created_at desc),
  tut as (select
      count(distinct user_id) filter (where name='tutorial_step') started,
      count(distinct user_id) filter (where name='tutorial_complete') completed,
      count(distinct user_id) filter (where name='tutorial_skip') skipped from ev)
  select jsonb_build_object(
    'days',d,'since',since,
    'tracking_since',(select min(created_at) from public.player_ux_events),
    'events',(select count(*) from ev),
    'players_tracked',(select count(distinct user_id) from ev),
    'sessions',(select count(distinct sess) from ev),
    'new_players',(select count(*) from cohort),
    'tutorial',(select jsonb_build_object('started',started,'completed',completed,'skipped',skipped,
        'completion_pct',case when started>0 then round(completed*100.0/started,1) end) from tut),
    'first_goal',jsonb_build_object('done_players',(select count(*) from gdone),
        'done_pct',case when (select count(*) from cohort)>0 then round((select count(*) from gdone g join cohort c using(user_id))*100.0/(select count(*) from cohort),1) end,
        'median_sec',(select percentile_cont(0.5) within group (order by sec) from gdone)),
    'first_decision',jsonb_build_object('players',(select count(distinct user_id) from ev where name='decision'),
        'median_sec_from_first_event',(select percentile_cont(0.5) within group (order by extract(epoch from (x.t-f.d0::timestamptz)))
            from (select user_id,min(created_at) t from ev where name='decision' group by user_id) x join first_ev f using(user_id))),
    'first_achievement',jsonb_build_object('players',(select count(distinct user_id) from ev where name in ('achievement','stage_done'))),
    'advisor',jsonb_build_object('clicks',(select count(*) from ev where name='advisor_click'),
        'players',(select count(distinct user_id) from ev where name='advisor_click'),
        'players_pct',case when (select count(distinct user_id) from ev)>0 then round((select count(distinct user_id) from ev where name='advisor_click')*100.0/(select count(distinct user_id) from ev),1) end),
    'retention',jsonb_build_object(
        'cohort',(select count(*) from ret),
        'd1_pct',(select round(100.0*count(*) filter (where d1)/nullif(count(*) filter (where d0<=current_date-1),0),1) from ret),
        'd7_pct',(select round(100.0*count(*) filter (where d7)/nullif(count(*) filter (where d0<=current_date-7),0),1) from ret),
        'd30_pct',(select round(100.0*count(*) filter (where d30)/nullif(count(*) filter (where d0<=current_date-30),0),1) from ret)),
    'errors',jsonb_build_object('total',(select count(*) from public.error_log where created_at>=since),
        'players',(select count(distinct user_id) from public.error_log where created_at>=since),
        'clean_sessions_pct',case when (select count(distinct sess) from ev)>0 then round(100.0*(1-(select count(distinct sess) from ev where name='error_seen')::numeric/(select count(distinct sess) from ev)),1) end),
    'leave_points',(select coalesce(jsonb_agg(x order by x->>'n' desc),'[]') from (
        select jsonb_build_object('tab',coalesce(tab,'-'),'n',count(*)) x from sess_last where created_at<now()-interval '30 minutes' group by tab order by count(*) desc limit 10) q),
    'lang',(select coalesce(jsonb_object_agg(coalesce(lang,'-'),n),'{}') from (select lang,count(distinct user_id) n from ev group by lang) q),
    'device',(select coalesce(jsonb_object_agg(coalesce(device,'-'),n),'{}') from (select device,count(distinct user_id) n from ev group by device) q)
  ) into r;
  return r;
end $$;
revoke execute on function public.admin_ux_metrics(int) from public, anon;
grant execute on function public.admin_ux_metrics(int) to authenticated, service_role;

do $$ begin
  if to_regclass('public.player_ux_events') is null then raise exception '0021: table missing'; end if;
  if not has_function_privilege('authenticated','public.log_ux_events(jsonb,text,jsonb)','execute') then raise exception '0021: log_ux_events not granted'; end if;
  if has_function_privilege('anon','public.log_ux_events(jsonb,text,jsonb)','execute') then raise exception '0021: anon can log'; end if;
  if has_table_privilege('authenticated','public.player_ux_events','select') then raise exception '0021: direct table read'; end if;
end $$;
commit;
