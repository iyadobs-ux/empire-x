-- EMPIRE X — 0015: التحديث المستمر للوحة الإدارة (إضافي، آمن للتكرار، لا يحذف بيانات)
-- يُطبَّق بعد 0014. يعتمد على الموجود: profiles.last_seen + heartbeat() + player_activity + الدوال الإدارية.
--  1) Heartbeat كل 30 ثانية (نفس الدالة heartbeat مع معاملات اختيارية)، واللاعب غير متصل بعد 90 ثانية أو عند تسجيل الخروج.
--  2) جدول إشارات صغير admin_live_signals (موضوع + رقم إصدار فقط) تحدّثه مشغّلات على مستوى الجملة؛ يُبث عبر Realtime
--     للمسؤولين النشطين ذوي MFA فقط (RLS)، ثم تُجلب البيانات عبر الدوال الإدارية المحمية كما هي.
--  3) admin_live_stats(): عدادات خفيفة للتحديث الدوري كل 30 ثانية بدل إعادة تشغيل الاستعلامات الثقيلة.
--  4) التقارير اليومية بتوقيت السعودية (Asia/Riyadh) — بلا تغيير لتوقيت إعادة تعيين المهام اليومية.
--  5) الإيرادات في لوحة المؤشرات تُحجب على الخادم عمّن لا يملك finance.view.

-- ===== مساعدات الوقت والاتصال
create or replace function public._sa_today() returns date language sql stable set search_path=public, pg_temp as $$ select (now() at time zone 'Asia/Riyadh')::date $$;
create or replace function public._sa_midnight(t timestamptz) returns timestamptz language sql immutable set search_path=public, pg_temp as $$ select date_trunc('day', t at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh' $$;
alter table public.profiles add column if not exists presence_off boolean not null default false;
alter table public.profiles add column if not exists last_server uuid;
create index if not exists profiles_last_seen_idx on public.profiles(last_seen);
create or replace function public.is_online(p_last timestamptz, p_off boolean) returns boolean language sql stable set search_path=public, pg_temp as $$
  select p_last is not null and not coalesce(p_off,false) and p_last > now()-interval '90 seconds' $$;
create or replace function public._online_count(p_server uuid) returns int language sql stable security definer set search_path=public, pg_temp as $$
  select count(*)::int from public.profiles where last_seen > now()-interval '90 seconds' and not presence_off and (p_server is null or last_server=p_server) $$;

create table if not exists public.admin_live_signals(topic text primary key, ver bigint not null default 0, at timestamptz not null default now());
create or replace function public._live_signal(p_topic text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
begin update public.admin_live_signals set ver=ver+1,at=clock_timestamp() where topic=p_topic and at<clock_timestamp()-interval '2 seconds'; exception when others then null; end $$;
revoke execute on function public._live_signal(text) from public, anon, authenticated;
-- ===== Heartbeat: نفس الدالة الموجودة مع معاملات اختيارية (الاستدعاء القديم بلا معاملات يبقى يعمل)
drop function if exists public.heartbeat();
create or replace function public.heartbeat(p_server uuid default null, p_state text default 'online') returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare me uuid:=auth.uid(); srv uuid; was boolean;
begin
  if me is null then return null; end if;
  if p_server is not null and exists(select 1 from public.server_players where user_id=me and server_id=p_server) then srv:=p_server; end if;
  select public.is_online(last_seen,presence_off) into was from public.profiles where id=me;
  if p_state='offline' then
    update public.profiles set presence_off=true where id=me and not presence_off;
    if coalesce(was,false) then perform public._live_signal('players'); end if;   -- انتقال إلى غير متصل
  else
    -- تخفيف الكتابة: تحديث واحد كل 15 ثانية على الأكثر لكل لاعب
    update public.profiles set last_seen=now(),presence_off=false,last_server=coalesce(srv,last_server)
      where id=me and (last_seen is null or last_seen<now()-interval '15 seconds' or presence_off or (srv is not null and last_server is distinct from srv));
    if found and srv is not null then
      insert into public.player_activity(user_id,server_id,day,saves) values(me,srv,public._sa_today(),0)
        on conflict(user_id,server_id,day) do update set last_at=now();
    end if;
    if not coalesce(was,false) then perform public._live_signal('players'); end if;  -- انتقال إلى متصل فقط (لا ضجيج مع كل نبضة)
  end if;
  return jsonb_build_object('ok',true,'interval_sec',30,'offline_after_sec',90,'server_time',now());
end $$;
revoke execute on function public.heartbeat(uuid,text) from public, anon;
grant execute on function public.heartbeat(uuid,text) to authenticated;

-- ===== إشارات التغيير (بلا بيانات حساسة: موضوع + رقم إصدار + وقت)
create table if not exists public.admin_live_signals(topic text primary key, ver bigint not null default 0, at timestamptz not null default now());
insert into public.admin_live_signals(topic) values ('players'),('servers'),('store'),('events'),('missions'),('rewards'),('support'),('notify'),('team') on conflict do nothing;
alter table public.admin_live_signals enable row level security;
revoke all on public.admin_live_signals from anon, authenticated;
grant select on public.admin_live_signals to authenticated;
create or replace function public._admin_live_ok() returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
declare m public.admin_members; begin m:=public._admin_member(); return m.user_id is not null; exception when others then return false; end $$;
revoke execute on function public._admin_live_ok() from public, anon;
grant execute on function public._admin_live_ok() to authenticated;
drop policy if exists admin_live_read on public.admin_live_signals;
create policy admin_live_read on public.admin_live_signals for select to authenticated using (public._admin_live_ok());
do $$ begin alter publication supabase_realtime add table public.admin_live_signals; exception when duplicate_object then null; when undefined_object then null; end $$;
-- مشغّل على مستوى الصف (يعمل فقط عند تغيّر صف فعلًا — لا عند UPDATE بلا صفوف) ومخفف: إصدار جديد كل ثانيتين على الأكثر لكل موضوع.
-- عند التخفيف لا كتابة إطلاقًا (شرط WHERE لا يطابق)، فتكلفة الصف الإضافي قراءة واحدة.
create or replace function public._live_bump() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
begin
  begin
    perform public._live_signal(tg_argv[0]);
  exception when others then null;  -- الإشارة لا تُفشل عملية اللاعب أبدًا
  end;
  return null;
end $$;
do $$ declare r record; begin
  for r in select * from (values
    ('profiles','players','insert or update of banned,suspended_until,warnings,display_name or delete'),
    ('server_players','players','insert or update of flagged,violations or delete'),
    ('servers','servers','insert or update or delete'),
    ('purchases','store','insert or update or delete'),
    ('refund_requests','store','insert or update'),
    ('live_events','events','insert or update or delete'),
    ('live_event_responses','events','insert'),
    ('missions','missions','insert or update or delete'),
    ('mission_claims','missions','insert'),
    ('reward_campaigns','rewards','insert or update or delete'),
    ('reward_claims','rewards','insert'),
    ('gift_claims','rewards','insert'),
    ('reports','support','insert or update'),
    ('tickets','support','insert or update'),
    ('ticket_messages','support','insert'),
    ('notifications','notify','insert or update'),
    ('admin_members','team','insert or update of role,active,mfa_required or delete')) v(tbl,topic,ev)
  loop
    execute format('drop trigger if exists live_bump on public.%I',r.tbl);
    execute format('create trigger live_bump after %s on public.%I for each row execute function public._live_bump(%L)',r.ev,r.tbl,r.topic);
  end loop; end $$;

-- ===== عدادات خفيفة للتحديث الدوري (30 ثانية)
create or replace function public.admin_live_stats() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare midnight timestamptz:=public._sa_midnight(now()); fin boolean:=public.admin_has('finance.view');
begin perform public._admin_require('dashboard.view');
  return jsonb_build_object('generated_at',now(),'tz','Asia/Riyadh','today',public._sa_today(),'heartbeat_sec',30,'online_window_sec',90,
   'online',public._online_count(null),
   'accounts',jsonb_build_object('total',(select count(*) from public.profiles),'new_today',(select count(*) from public.profiles where created_at>=midnight)),
   'servers',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'status',s.status,'capacity',s.max_players,
        'players',(select count(*) from public.server_players sp where sp.server_id=s.id),'online',public._online_count(s.id)) order by s.created_at),'[]') from public.servers s),
   'support',jsonb_build_object('reports_open',(select count(*) from public.reports where status='open'),'tickets_open',(select count(*) from public.tickets where status in ('open','pending'))),
   'content',jsonb_build_object('events_active',(select count(*) from public.live_events e where e.state='published' and public._event_status(e)='active'),
        'event_responses_today',(select count(*) from public.live_event_responses where created_at>=midnight),
        'mission_claims_today',(select count(*) from public.mission_claims where claimed_at>=midnight),
        'reward_claims_today',(select count(*) from public.reward_claims where claimed_at>=midnight)+(select count(*) from public.gift_claims where claimed_at>=midnight)),
   'store',case when fin then jsonb_build_object('purchases_today',(select count(*) from public.purchases where status='paid' and created_at>=midnight),
        'revenue_today',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=midnight)) else null end,
   'errors_1h',(select count(*) from public.error_log where created_at>now()-interval '1 hour'),
   'signals',(select coalesce(jsonb_object_agg(topic,ver),'{}') from public.admin_live_signals));
end $$;
revoke execute on function public.admin_live_stats() from public, anon;
grant execute on function public.admin_live_stats() to authenticated;

-- ===== الدوال المعاد تعريفها (نفس منطق 0011/0013 + يوم سعودي + قاعدة الاتصال 90 ثانية + بلا STABLE)
create or replace function public._track_activity() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
declare s public.player_sessions;
begin
  begin
    if tg_op='UPDATE' and new.last_saved is not distinct from old.last_saved then return new; end if;
    insert into public.player_activity(user_id,server_id,day,saves) values(new.user_id,new.server_id,public._sa_today(),1)
      on conflict(user_id,server_id,day) do update set saves=public.player_activity.saves+1,last_at=now();
    select * into s from public.player_sessions where user_id=new.user_id and server_id=new.server_id order by last_at desc limit 1;
    if found and s.last_at>now()-interval '30 minutes' then update public.player_sessions set last_at=now(),saves=saves+1 where id=s.id;
    else insert into public.player_sessions(user_id,server_id) values(new.user_id,new.server_id); end if;
  exception when others then null;  -- التتبع لا يُفشل حفظ اللاعب أبدًا
  end;
  return new;
end $$;

create or replace function public.admin_dashboard(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare d int:=least(greatest(coalesce(p_days,30),1),365); since timestamptz:=now()-make_interval(days=>d); prev timestamptz:=since-make_interval(days=>d); ts date;
begin perform public._admin_require('dashboard.view'); perform public._lift_expired_suspensions(); perform public._apply_server_schedule(); perform public._activate_due_events();
  ts:=public._tracking_since();
  return jsonb_build_object('days',d,'generated_at',now(),'tz','Asia/Riyadh','online_window_sec',90,'tracking_since',ts,
   'accounts',jsonb_build_object('total',(select count(*) from public.profiles),
      'new_today',(select count(*) from public.profiles where created_at>=public._sa_midnight(now())),'new_7d',(select count(*) from public.profiles where created_at>now()-interval '7 days'),
      'new_30d',(select count(*) from public.profiles where created_at>now()-interval '30 days'),
      'new_period',(select count(*) from public.profiles where created_at>=since),'new_prev_period',(select count(*) from public.profiles where created_at>=prev and created_at<since)),
   'activity',jsonb_build_object(
      'online_now',public._online_count(null),
      'dau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '1 day'),
      'wau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '7 days'),
      'mau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '30 days'),
      'inactive_30d',(select count(*) from public.profiles p where not exists(select 1 from public.server_players sp where sp.user_id=p.id and sp.last_saved>now()-interval '30 days')),
      'avg_session_min',(select round(avg(extract(epoch from last_at-started_at)/60)::numeric,1) from public.player_sessions where started_at>=since and saves>1),
      'sessions_period',(select count(*) from public.player_sessions where started_at>=since)),
   'moderation',jsonb_build_object('banned',(select count(*) from public.profiles where banned and suspended_until is null),'suspended',(select count(*) from public.profiles where banned and suspended_until is not null),
      'flagged',(select count(*) from public.server_players where flagged),'reports_open',(select count(*) from public.reports where status='open'),'tickets_open',(select count(*) from public.tickets where status in ('open','pending'))),
   'servers',(select jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'status',s.status,'capacity',s.max_players,'players',(select count(*) from public.server_players sp where sp.server_id=s.id),
      'active_24h',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.last_saved>now()-interval '1 day')) order by s.created_at) from public.servers s),
   'countries',jsonb_build_object('per_server',174,'taken',(select count(*) from public.server_players),'capacity_total',(select coalesce(sum(least(max_players,174)),0) from public.servers)),
   'avg_level',(select round(avg(public.state_level(state))::numeric,1) from public.server_players where state is not null),
   'economy',jsonb_build_object('trades_total',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell')),'trades_period',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=since),
      'trades_prev_period',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=prev and created_at<since)),
   'finance',case when not public.admin_has('finance.view') then null else jsonb_build_object('purchases_total',(select count(*) from public.purchases where status='paid'),'revenue_total',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid'),
      'revenue_period',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=since),'revenue_prev_period',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=prev and created_at<since)) end,
   'content',jsonb_build_object('events_active',(select count(*) from public.live_events e where public._event_status(e)='active'),'events_scheduled',(select count(*) from public.live_events e where public._event_status(e)='scheduled'),
      'missions_live',(select count(*) from public.missions where state='published' and starts_at<=now() and (ends_at is null or ends_at>now())),
      'rewards_claimed',(select count(*) from public.reward_claims)+(select count(*) from public.gift_claims),'rewards_claimed_period',(select count(*) from public.reward_claims where claimed_at>=since),'missions_claimed_period',(select count(*) from public.mission_claims where claimed_at>=since)),
   'system',jsonb_build_object('db_size_mb',round(pg_database_size(current_database())/1048576.0,1),'errors_24h',(select count(*) from public.error_log where created_at>now()-interval '1 day'),
      'save_rejected_24h',(select count(*) from public.audit_log where action='save_rejected' and created_at>now()-interval '1 day'),'maintenance',(select value from public.game_flags where key='maintenance_mode'),
      'econ_enforce_shares',(select value from public.game_settings where key='econ_enforce_shares')),
   'series',jsonb_build_object(
      'signups',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',(select count(*) from public.profiles where created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(public._sa_midnight(since),public._sa_midnight(now()),interval '1 day') g),
      'active',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',case when ts is null or (g at time zone 'Asia/Riyadh')::date<ts then null else (select count(distinct user_id) from public.player_activity a where a.day=(g at time zone 'Asia/Riyadh')::date) end) order by g),'[]') from generate_series(public._sa_midnight(since),public._sa_midnight(now()),interval '1 day') g),
      'trades',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(public._sa_midnight(since),public._sa_midnight(now()),interval '1 day') g),
      'revenue',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(public._sa_midnight(since),public._sa_midnight(now()),interval '1 day') g)));
end $$;

create or replace function public.admin_players_search(p jsonb) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare pii boolean:=public.admin_has('players.pii'); q text:=nullif(btrim(coalesce(p->>'q','')),''); lim int:=least(greatest(coalesce((p->>'limit')::int,50),1),200); off int:=greatest(coalesce((p->>'offset')::int,0),0);
  srt text:=coalesce(p->>'sort','created_at'); dir text:=case when lower(coalesce(p->>'dir','desc'))='asc' then 'asc' else 'desc' end; res jsonb; tot int;
begin perform public._admin_require('players.view');
  if srt not in ('created_at','last_active','level','name','violations','spent') then srt:='created_at'; end if;
  with base as (
    select pr.id user_id,pr.display_name name,pr.public_id,pr.banned,pr.suspended_until,pr.warnings,pr.created_at,pr.last_seen,u.email,sp.server_id,s.name server_name,sp.country_id,
      sp.last_saved,sp.violations,sp.flagged,public.state_level(coalesce(sp.state,'{}')) level,
      (select coalesce(sum(amount_sar),0) from public.purchases pu where pu.user_id=pr.id and pu.status='paid') spent,
      greatest(pr.last_seen,sp.last_saved) last_active,public.is_online(pr.last_seen,pr.presence_off) online
    from public.profiles pr left join auth.users u on u.id=pr.id left join public.server_players sp on sp.user_id=pr.id left join public.servers s on s.id=sp.server_id),
  f as (select * from base b where
      (q is null or b.name ilike '%'||q||'%' or b.public_id ilike q||'%' or b.user_id::text=q or (pii and b.email ilike '%'||q||'%'))
      and (p->>'server' is null or b.server_id::text=p->>'server') and (p->>'country' is null or b.country_id=p->>'country')
      and (p->>'level_min' is null or b.level>=(p->>'level_min')::int) and (p->>'level_max' is null or b.level<=(p->>'level_max')::int)
      and (p->>'reg_from' is null or b.created_at>=(p->>'reg_from')::timestamptz) and (p->>'reg_to' is null or b.created_at<(p->>'reg_to')::timestamptz)
      and (p->>'active_within_days' is null or b.last_active>now()-make_interval(days=>(p->>'active_within_days')::int))
      and (p->>'status' is null or (p->>'status'='banned' and b.banned and b.suspended_until is null) or (p->>'status'='suspended' and b.banned and b.suspended_until is not null) or (p->>'status'='active' and not b.banned))
      and (p->>'online' is null or ((p->>'online')::boolean = b.online))
      and (p->>'flagged' is null or b.flagged=(p->>'flagged')::boolean) and (p->>'min_violations' is null or b.violations>=(p->>'min_violations')::int)
      and (p->>'buyers' is null or ((p->>'buyers')::boolean = (b.spent>0))))
  select (select count(*) from f),(select coalesce(jsonb_agg(jsonb_build_object('user_id',user_id,'name',name,'public_id',public_id,'email',case when pii then email else public._mask_email(email) end,
      'server_id',server_id,'server',server_name,'country',country_id,'level',level,'created_at',created_at,'last_active',last_active,'online',online,
      'status',case when banned and suspended_until is null then 'banned' when banned then 'suspended' else 'active' end,'violations',coalesce(violations,0),'flagged',coalesce(flagged,false),'warnings',warnings,'spent',spent)),'[]')
    from (select * from f order by
      case when srt='created_at' and dir='desc' then extract(epoch from created_at) end desc nulls last, case when srt='created_at' and dir='asc' then extract(epoch from created_at) end asc nulls last,
      case when srt='last_active' and dir='desc' then extract(epoch from last_active) end desc nulls last, case when srt='last_active' and dir='asc' then extract(epoch from last_active) end asc nulls last,
      case when srt='level' and dir='desc' then level end desc nulls last, case when srt='level' and dir='asc' then level end asc nulls last,
      case when srt='violations' and dir='desc' then violations end desc nulls last, case when srt='spent' and dir='desc' then spent end desc nulls last,
      case when srt='name' and dir='asc' then name end asc, case when srt='name' and dir='desc' then name end desc
      limit lim offset off) x) into tot,res;
  return jsonb_build_object('total',tot,'rows',res,'pii',pii);
end $$;

create or replace function public.admin_server(p_id uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('servers.view');
  if not exists(select 1 from public.servers where id=p_id) then raise exception 'NO_SERVER'; end if;
  return jsonb_build_object('server',(select to_jsonb(s)-'join_code' from public.servers s where id=p_id),
   'players',(select coalesce(jsonb_agg(jsonb_build_object('user_id',sp.user_id,'name',p.display_name,'country',sp.country_id,'level',public.state_level(coalesce(sp.state,'{}')),'last_saved',sp.last_saved,'flagged',sp.flagged) order by sp.last_saved desc nulls last),'[]')
      from public.server_players sp left join public.profiles p on p.id=sp.user_id where sp.server_id=p_id),
   'countries',jsonb_build_object('taken',(select coalesce(jsonb_agg(country_id),'[]') from public.server_players where server_id=p_id),
      'available',(select coalesce(jsonb_agg(code order by name_ar),'[]') from public.game_countries c where c.enabled and not exists(select 1 from public.server_players sp where sp.server_id=p_id and sp.country_id=c.code))),
   'activity_14d',(select coalesce(jsonb_agg(jsonb_build_object('d',(g at time zone 'Asia/Riyadh')::date,'v',(select count(distinct user_id) from public.player_activity a where a.server_id=p_id and a.day=(g at time zone 'Asia/Riyadh')::date)) order by g),'[]') from generate_series(public._sa_midnight(now()-interval '13 days'),public._sa_midnight(now()),interval '1 day') g),
   'economy',jsonb_build_object('totals',public._econ_totals(p_id),'ledger_7d',(select coalesce(jsonb_object_agg(kind,c),'{}') from (select kind,count(*) c from public.econ_ledger where server_id=p_id and created_at>now()-interval '7 days' group by kind) q),
      'stocks',(select coalesce(jsonb_agg(jsonb_build_object('sym',ss.sym,'perf',ss.perf,'net',ss.net_shares,'halted',public.stock_halted(ss.server_id,ss.sym))),'[]') from public.stock_state ss where ss.server_id=p_id)),
   'events',(select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'title',e.title_ar,'status',public._event_status(e))),'[]') from public.live_events e where e.target->'servers' ? p_id::text),
   'errors',(select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'message',left(e.message,200))),'[]') from (select * from public.error_log e where exists(select 1 from public.server_players sp where sp.server_id=p_id and sp.user_id=e.user_id) order by id desc limit 30) e),
   'notifications',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'kind',kind,'at',scheduled_at,'canceled',canceled_at is not null) order by id desc),'[]') from (select * from public.notifications where server_id=p_id order by id desc limit 20) n)); end $$;

create or replace function public.admin_analytics(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare d int:=least(greatest(coalesce(p_days,30),7),365); ts date:=public._tracking_since(); since date:=(now() at time zone 'Asia/Riyadh')::date-d; users int; payers int; rev numeric;
begin perform public._admin_require('analytics.view');
  select count(*) into users from public.profiles; select count(distinct user_id),coalesce(sum(amount_sar),0) into payers,rev from public.purchases where status='paid' and created_at>=since;
  return jsonb_build_object('days',d,'tracking_since',ts,
   'dau_wau_mau',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,
      'dau',case when ts is null or g::date<ts then null else (select count(distinct user_id) from public.player_activity a where a.day=g::date) end,
      'wau',case when ts is null or g::date-6<ts then null else (select count(distinct user_id) from public.player_activity a where a.day between g::date-6 and g::date) end,
      'mau',case when ts is null or g::date-29<ts then null else (select count(distinct user_id) from public.player_activity a where a.day between g::date-29 and g::date) end) order by g),'[]')
      from generate_series(since::timestamp,(now() at time zone 'Asia/Riyadh')::date::timestamp,interval '1 day') g),
   'retention',(select jsonb_object_agg('d'||k,case when ts is null then null else (select case when count(*)=0 then null else round(100.0*count(*) filter (where exists(select 1 from public.player_activity a where a.user_id=p.id and a.day=(p.created_at at time zone 'Asia/Riyadh')::date+k))/count(*),1) end
        from public.profiles p where (p.created_at at time zone 'Asia/Riyadh')::date>=ts and (p.created_at at time zone 'Asia/Riyadh')::date+k<=(now() at time zone 'Asia/Riyadh')::date and (p.created_at at time zone 'Asia/Riyadh')::date>=since-30) end) from unnest(array[1,3,7,30]) k),
   'churn_pct',(select case when count(*)=0 then null else round(100.0*count(*) filter (where last_active<now()-interval '14 days')/count(*),1) end from (select max(last_saved) last_active from public.server_players group by user_id) q),
   'sessions',jsonb_build_object('avg_min',(select round(avg(extract(epoch from last_at-started_at)/60)::numeric,1) from public.player_sessions where started_at>=since and saves>1),
      'per_player',(select round(count(*)::numeric/nullif(count(distinct user_id),0),2) from public.player_sessions where started_at>=since),'note','المدة تقديرية بين أول وآخر حفظ في الجلسة'),
   'funnel',jsonb_build_object('registered',users,'joined_server',(select count(distinct user_id) from public.server_players),'saved_progress',(select count(distinct user_id) from public.server_players where state is not null),
      'tutorial_done',(select count(distinct user_id) from public.server_players where coalesce((state->>'tutDone')::boolean,false))),
   'top_countries',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select country_id,(select name_ar from public.game_countries where code=country_id) name,count(*) n from public.server_players group by 1 order by 3 desc limit 10) q),
   'top_servers',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select a.server_id,s.name,count(distinct a.user_id) n from public.player_activity a join public.servers s on s.id=a.server_id where a.day>=(now() at time zone 'Asia/Riyadh')::date-7 group by 1,2) q),
   'top_missions',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select m.name_ar,count(*) n from public.mission_claims c join public.missions m on m.id=c.mission_id where c.claimed_at>=since group by 1 order by 2 desc limit 10) q),
   'top_events',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select e.title_ar,count(*) n from public.live_event_responses r join public.live_events e on e.id=r.event_id where r.created_at>=since group by 1 order by 2 desc limit 10) q),
   'monetization',jsonb_build_object('revenue',rev,'payers',payers,'conversion_pct',case when users=0 then null else round(100.0*payers/users,2) end,'arpu',case when users=0 then null else round(rev/users,2) end,'arppu',case when payers=0 then null else round(rev/payers,2) end,
      'revenue_by_month',(select coalesce(jsonb_agg(q order by q.m),'[]') from (select to_char(created_at,'YYYY-MM') m,sum(amount_sar) revenue from public.purchases where status='paid' group by 1) q)),
   'acquisition',null,'acquisition_note','لا تتوفر بيانات مصادر اكتساب موثوقة حاليًا');
end $$;

create or replace function public.admin_finance(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare since timestamptz:=now()-make_interval(days=>least(greatest(p_days,1),365));
begin perform public._admin_require('finance.view');
  return jsonb_build_object('days',p_days,
   'totals',(select jsonb_build_object('revenue',coalesce(sum(amount_sar) filter (where status='paid'),0),'paid',count(*) filter (where status='paid'),'failed',count(*) filter (where status<>'paid'),'payers',count(distinct user_id) filter (where status='paid')) from public.purchases where created_at>=since),
   'prev_revenue',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=since-(now()-since) and created_at<since),
   'by_day',(select coalesce(jsonb_agg(q order by q.d),'[]') from (select (created_at at time zone 'Asia/Riyadh')::date d,sum(amount_sar) filter (where status='paid') revenue,count(*) n from public.purchases where created_at>=since group by 1) q),
   'by_product',(select coalesce(jsonb_agg(q order by q.revenue desc nulls last),'[]') from (select product_id,sum(amount_sar) filter (where status='paid') revenue,count(*) n from public.purchases where created_at>=since group by 1) q),
   'by_server',(select coalesce(jsonb_agg(q),'[]') from (select p.server_id,s.name,sum(p.amount_sar) filter (where p.status='paid') revenue,count(*) n from public.purchases p left join public.servers s on s.id=p.server_id where p.created_at>=since group by 1,2) q),
   'recent',(select coalesce(jsonb_agg(q),'[]') from (select p.id,p.created_at,p.user_id,pr.display_name,p.product_id,p.amount_sar,p.diamonds,p.provider,p.status from public.purchases p left join public.profiles pr on pr.id=p.user_id order by p.created_at desc limit 100) q),
   'refunds',(select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]') from public.refund_requests r)); end $$;

revoke execute on function public._sa_today(), public._sa_midnight(timestamptz), public.is_online(timestamptz,boolean), public._online_count(uuid), public._live_bump() from public, anon;
grant execute on function public.admin_dashboard(int), public.admin_players_search(jsonb), public.admin_server(uuid), public.admin_analytics(int), public.admin_finance(int) to authenticated;
