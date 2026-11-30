-- EMPIRE X — تراجع عن 0019 (بوابة التسجيل، صيانة الدخول، توقيت المهام، سجل الأخطاء المفصّل) — لا يحذف بيانات
begin;
drop trigger if exists registration_gate on auth.users;
drop trigger if exists mission_daily_guard on public.mission_claims;
do $$ begin
  if to_regprocedure('public._load_state_core(uuid)') is not null then
    drop function if exists public.load_state(uuid);
    alter function public._load_state_core(uuid) rename to load_state;
    revoke execute on function public.load_state(uuid) from public, anon;
    grant execute on function public.load_state(uuid) to authenticated, service_role;
  end if; end $$;
-- توقيت المهام كما في 0012 (UTC)
create or replace function public._mission_period(m public.missions,p_at timestamptz default now()) returns text language sql stable set search_path=public, pg_temp as $$
  select case m.repeat when 'daily' then to_char(p_at at time zone 'utc','YYYY-MM-DD') when 'weekly' then to_char(p_at at time zone 'utc','IYYY-"W"IW') when 'monthly' then to_char(p_at at time zone 'utc','YYYY-MM') else 'once' end $$;
create or replace function public._mission_period_start(m public.missions,p_at timestamptz default now()) returns timestamptz language sql stable set search_path=public, pg_temp as $$
  select greatest(m.starts_at,case m.repeat when 'daily' then date_trunc('day',p_at at time zone 'utc') at time zone 'utc' when 'weekly' then date_trunc('week',p_at at time zone 'utc') at time zone 'utc'
    when 'monthly' then date_trunc('month',p_at at time zone 'utc') at time zone 'utc' else m.starts_at end) $$;
commit;
