-- EMPIRE X — 0017: عدادات الحسابات الدقيقة للوحة الإدارة الرسمية (إضافي، آمن للتكرار، لا يحذف ولا يعدّل بيانات)
-- يُطبَّق بعد 0015. لا يعتمد على 0016 (الإشعارات) ولا يغيّر أي دالة يستدعيها اللاعبون.
--  1) يميّز بين: الحسابات المسجلة (auth.users) / المؤكدة / المنضمة لسيرفر (لاعبون فعليون) / المتصلة الآن.
--  2) تسجيلات اليوم تُحسب من auth.users منذ منتصف الليل بتوقيت السعودية.
--  3) إشارة Realtime فورية عند تأكيد البريد (مشغّل آمن على auth.users لا يمكن أن يُفشل المصادقة أبدًا).

-- ===== عدادات الحسابات (داخلية: غير قابلة للتنفيذ من أي دور عام)
create or replace function public._account_counts() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare midnight timestamptz:=public._sa_midnight(now()); r jsonb;
begin
  -- to_jsonb يجعل الدالة تعمل حتى لو اختلفت أعمدة auth.users بين البيئات (الأعمدة الاختيارية تُقرأ إن وُجدت)
  select jsonb_build_object(
    'total',count(*),
    'confirmed',count(*) filter (where to_jsonb(u)->>'email_confirmed_at' is not null),
    'new_today',count(*) filter (where (to_jsonb(u)->>'created_at')::timestamptz>=midnight))
  into r from auth.users u;
  return r||jsonb_build_object(
    'unconfirmed',(r->>'total')::bigint-(r->>'confirmed')::bigint,
    'joined',(select count(distinct sp.user_id) from public.server_players sp),
    'profiles',(select count(*) from public.profiles));
end $$;
revoke execute on function public._account_counts() from public, anon, authenticated;

-- ===== admin_live_stats: نفس 0015 مع تفصيل الحسابات (المفاتيح القديمة total/new_today باقية بنفس المعنى المحسّن)
create or replace function public.admin_live_stats() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare midnight timestamptz:=public._sa_midnight(now()); fin boolean:=public.admin_has('finance.view'); ac jsonb; onl int;
begin perform public._admin_require('dashboard.view'); ac:=public._account_counts(); onl:=public._online_count(null);
  return jsonb_build_object('generated_at',now(),'tz','Asia/Riyadh','today',public._sa_today(),'heartbeat_sec',30,'online_window_sec',90,
   'online',onl,
   'accounts',ac||jsonb_build_object('not_joined',greatest((ac->>'total')::bigint-(ac->>'joined')::bigint,0),'online',onl),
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

-- ===== إشارة فورية عند التسجيل أو تأكيد البريد (لا تُفشل المصادقة أبدًا: أي خطأ يُتجاهل)
create or replace function public._live_auth_bump() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
begin begin perform public._live_signal('players'); exception when others then null; end; return null; end $$;
revoke execute on function public._live_auth_bump() from public, anon, authenticated;
do $do$ begin
  if exists(select 1 from information_schema.columns where table_schema='auth' and table_name='users' and column_name='email_confirmed_at') then
    drop trigger if exists admin_live_auth_confirm on auth.users;
    create trigger admin_live_auth_confirm after update of email_confirmed_at on auth.users for each row
      when (old.email_confirmed_at is distinct from new.email_confirmed_at) execute function public._live_auth_bump();
  end if;
end $do$;

-- ===== تطبيق «إغلاق التسجيل» و«وضع الصيانة» على الخادم (كانا علامتين في لوحة الإدارة لا يطبقهما شيء)
-- يمنع فقط الانضمام الجديد لسيرفر (اختيار دولة). لا يمس اللاعبين المنضمين ولا الحفظ ولا الحسابات. المسؤولون مستثنون.
create or replace function public._flag_on(p_key text) returns boolean language sql stable security definer set search_path=public, pg_temp as $$
  select coalesce((select value in ('true'::jsonb,'"true"'::jsonb,'1'::jsonb,'"1"'::jsonb) from public.game_flags where key=p_key),false) $$;
revoke execute on function public._flag_on(text) from public, anon, authenticated;
create or replace function public._join_gate() returns trigger language plpgsql security definer set search_path=public, pg_temp as $$
begin
  if exists(select 1 from public.admin_members m where m.user_id=new.user_id and m.active) then return new; end if;
  if public._flag_on('maintenance_mode') then raise exception 'MAINTENANCE'; end if;
  if exists(select 1 from public.game_flags where key='registration_open') and not public._flag_on('registration_open') then raise exception 'REGISTRATION_CLOSED'; end if;
  return new;
end $$;
revoke execute on function public._join_gate() from public, anon, authenticated;
drop trigger if exists join_gate on public.server_players;
create trigger join_gate before insert on public.server_players for each row execute function public._join_gate();
