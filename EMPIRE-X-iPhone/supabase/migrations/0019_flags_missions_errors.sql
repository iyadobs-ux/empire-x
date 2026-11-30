-- EMPIRE X — 0019: تطبيق مفاتيح الصيانة والتسجيل وفق غرضها، إعادة المهام اليومية بتوقيت السعودية، سجل أخطاء مفصّل للوحة الإدارة
-- إضافي، آمن للتكرار، لا يحذف ولا يعدّل بيانات لاعبين. الحفظ لا يُمنع أبدًا (لا ضياع تقدم).

-- ===== ١) إغلاق التسجيل = لا حسابات جديدة (البريد وGoogle) + لا انضمام جديد (join_gate في 0017)
--     يُطبَّق على auth.users قبل الإدراج. لا يمس الحسابات الحالية ولا تسجيل الدخول. القراءة الآمنة: أي خطأ في القراءة = مفتوح.
create or replace function public._registration_gate() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
declare closed boolean:=false;
begin
  begin
    closed:=exists(select 1 from public.game_flags where key='registration_open') and not public._flag_on('registration_open');
  exception when others then closed:=false; end;
  if closed then raise exception 'REGISTRATION_CLOSED' using hint='التسجيل مغلق مؤقتًا من إدارة اللعبة'; end if;
  return new;
end $$;
revoke execute on function public._registration_gate() from public, anon, authenticated;
drop trigger if exists registration_gate on auth.users;
create trigger registration_gate before insert on auth.users for each row execute function public._registration_gate();

-- ===== ٢) وضع الصيانة = لا دخول للعبة لغير فريق الإدارة (load_state)، ولا انضمام جديد (join_gate)
--     الحفظ (save_state) يستمر لمن كان داخل اللعبة حتى لا يضيع تقدمه. الواجهة تعرض شاشة الصيانة (game_status).
select public._admin_wrap_core('load_state','uuid');
create or replace function public.load_state(p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin
  if public._flag_on('maintenance_mode') and not exists(select 1 from public.admin_members m where m.user_id=auth.uid() and m.active) then
    raise exception 'MAINTENANCE'; end if;
  return public._load_state_core(p_server);
end $$;
revoke execute on function public.load_state(uuid) from public, anon;
grant execute on function public.load_state(uuid) to authenticated, service_role;

-- ===== ٣) المهام اليومية تُعاد عند منتصف الليل بتوقيت السعودية (الأسبوعية/الشهرية بلا تغيير)
create or replace function public._mission_period(m public.missions,p_at timestamptz default now()) returns text language sql stable set search_path=public, pg_temp as $$
  select case m.repeat when 'daily' then to_char(p_at at time zone 'Asia/Riyadh','YYYY-MM-DD') when 'weekly' then to_char(p_at at time zone 'utc','IYYY-"W"IW') when 'monthly' then to_char(p_at at time zone 'utc','YYYY-MM') else 'once' end $$;
create or replace function public._mission_period_start(m public.missions,p_at timestamptz default now()) returns timestamptz language sql stable set search_path=public, pg_temp as $$
  select greatest(m.starts_at,case m.repeat when 'daily' then date_trunc('day',p_at at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh' when 'weekly' then date_trunc('week',p_at at time zone 'utc') at time zone 'utc'
    when 'monthly' then date_trunc('month',p_at at time zone 'utc') at time zone 'utc' else m.starts_at end) $$;
-- منع المكافأة المزدوجة يوم الانتقال (ودائمًا): لا استلام ثانٍ لمهمة يومية في اليوم السعودي نفسه مهما كان مفتاح الفترة القديم
create or replace function public._mission_daily_guard() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
begin
  if exists(select 1 from public.missions m where m.id=new.mission_id and m.repeat='daily')
     and exists(select 1 from public.mission_claims c where c.mission_id=new.mission_id and c.user_id=new.user_id and c.server_id=new.server_id
                and c.claimed_at>=date_trunc('day',now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh') then
    raise exception 'ALREADY_CLAIMED'; end if;
  return new;
end $$;
revoke execute on function public._mission_daily_guard() from public, anon, authenticated;
drop trigger if exists mission_daily_guard on public.mission_claims;
create trigger mission_daily_guard before insert on public.mission_claims for each row execute function public._mission_daily_guard();

-- ===== ٤) سجل الأخطاء في لوحة الإدارة: الوقت، الخطورة، نوع الجهاز، النظام، المتصفح، إصدار اللعبة — بلا بيانات شخصية
--     (لا يُعاد نص user-agent الخام، ولا البريد، ولا معرّف الحساب الداخلي؛ فقط المعرّف العام للاعب لمن يملك players.view)
create or replace function public._ua_parse(ua text) returns jsonb language sql immutable set search_path=public, pg_temp as $$
  select jsonb_build_object(
    'device',case when ua is null or ua='' then null when ua ~* 'ipad|tablet' then 'tablet' when ua ~* 'mobi|android|iphone' then 'mobile' else 'desktop' end,
    'os',case when ua ~* 'android' then 'Android' when ua ~* 'iphone|ipad|ipod' then 'iOS' when ua ~* 'windows' then 'Windows' when ua ~* 'mac os' then 'macOS' when ua ~* 'linux' then 'Linux' else null end,
    'browser',case when ua ~* 'samsungbrowser' then 'Samsung Internet' when ua ~* 'edg/' then 'Edge' when ua ~* 'firefox|fxios' then 'Firefox' when ua ~* 'crios|chrome' then 'Chrome' when ua ~* 'safari' then 'Safari' else null end) $$;
revoke execute on function public._ua_parse(text) from public, anon, authenticated;
create or replace function public.admin_errors(p_ref text default null, p_limit int default 50) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare pv boolean:=public.admin_has('players.view');
begin perform public._admin_require('game.view');
  return (select coalesce(jsonb_agg(q),'[]') from (
    select e.id,e.created_at at,coalesce(e.context->>'ref','') ref,coalesce(e.context->>'src','game') src,coalesce(e.context->>'rpc','') rpc,coalesce(e.context->>'code','') code,
           coalesce(e.context->>'page','') page,left(e.message,200) message,
           case when e.message ~ '^(PANEL|failClosed)' then 'critical' when e.message ~ '^وعد مرفوض' or e.context->>'rpc' is not null then 'warning' else 'error' end severity,
           nullif(e.context->>'build','') build, public._ua_parse(e.context->>'ua') client, (e.context->>'online')::boolean online,
           case when pv then (select public_id from public.profiles where id=e.user_id) end player
    from public.error_log e where p_ref is null or e.context->>'ref'=upper(btrim(p_ref)) order by e.id desc limit least(greatest(coalesce(p_limit,50),1),200)) q);
end $$;
revoke execute on function public.admin_errors(text,int) from public, anon;
grant execute on function public.admin_errors(text,int) to authenticated;
