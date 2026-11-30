-- EMPIRE X — لوحة الإدارة الرسمية: ٥) التراجع الكامل (0017 ثم 0014–0015 ثم 0010–0013) — معاملة واحدة
-- مُولَّد آليًا بواسطة tools/build_prod_admin.py. لا يحذف أي جدول أو صف أو عمود أو حساب.
-- الأثر: تتوقف لوحة الإدارة الجديدة، وتعود اللعبة لما كانت عليه (heartbeat() القديمة تبقى تعمل).
begin;
set local lock_timeout = '10s';

-- ======================== rollback_0019.sql (sha256:fdcdf7af072b) ========================
-- EMPIRE X — تراجع عن 0019 (بوابة التسجيل، صيانة الدخول، توقيت المهام، سجل الأخطاء المفصّل) — لا يحذف بيانات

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

-- ======================== rollback_0018.sql (sha256:2be46b8e5085) ========================
-- EMPIRE X — تراجع عن 0018 (حجب المالية): يعيد الدوال الأصلية كما كانت. لا يحذف بيانات.

do $$ declare f record; begin
  for f in select * from (values ('admin_analytics','integer'),('admin_players_search','jsonb'),('admin_player','uuid')) v(n,a) loop
    if to_regprocedure(format('public.%I(%s)','_'||f.n||'_core',f.a)) is not null then
      execute format('drop function if exists public.%I(%s)',f.n,f.a);
      execute format('alter function public.%I(%s) rename to %I','_'||f.n||'_core',f.a,f.n);
      execute format('revoke execute on function public.%I(%s) from public, anon',f.n,f.a);
      execute format('grant execute on function public.%I(%s) to authenticated',f.n,f.a);
    end if; end loop; end $$;
drop function if exists public._admin_wrap_core(text,text);

-- ======================== rollback_0017.sql (sha256:aefb421692fd) ========================
-- EMPIRE X — تراجع عن 0017 (عدادات الحسابات) — لا يحذف أي جدول أو صف

drop trigger if exists admin_live_auth_confirm on auth.users;
drop trigger if exists join_gate on public.server_players;      -- بوابة الانضمام (الصيانة/إغلاق التسجيل)   -- المشغّل الوحيد الذي أضافه 0017 على auth.users
revoke execute on function public.admin_live_stats() from authenticated;

-- تحقق (يجب أن يرجع 0): select count(*) from pg_trigger where tgname in ('admin_live_auth_confirm','join_gate');

-- ======================== rollback_0014_0015.sql (sha256:d2ffaef547da) ========================
-- EMPIRE X — تراجع آمن عن 0015 (التحديث المستمر) وأجزاء 0014 الإضافية — لا يحذف أي جدول أو صف أو عمود
-- يُبقي عمدًا:
--   * heartbeat(p_server,p_state) بقيم افتراضية: يقبل الاستدعاء القديم بلا معاملات، فاللعبة تعمل قبل/بعد التراجع.
--   * إصلاح القراءة فقط (الدوال الإدارية VOLATILE + حارس الصلاحيات): التراجع عنه يعيد فشل صفحات اللوحة.
--   * جدول admin_live_signals والأعمدة الجديدة (presence_off, last_server): بيانات صغيرة غير ضارة.

-- 1) إيقاف كل مشغّلات الإشارات (لا كتابة إضافية على أي عملية للاعبين)
do $$ declare r record; begin
  for r in select c.relname from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace
           where n.nspname='public' and t.tgname='live_bump' loop
    execute format('drop trigger if exists live_bump on public.%I',r.relname);
  end loop; end $$;
-- 2) إخراج جدول الإشارات من Realtime
do $$ begin alter publication supabase_realtime drop table public.admin_live_signals; exception when others then null; end $$;
-- 3) سحب تنفيذ الدوال الجديدة من المسجّلين (تعود الواجهة للتحديث اليدوي)
revoke execute on function public.admin_live_stats() from authenticated;
revoke execute on function public.admin_errors(text,int) from authenticated;
revoke execute on function public.admin_name_maps() from authenticated;

-- تحقق (يجب أن يرجع 0): select count(*) from pg_trigger where tgname='live_bump';

-- ======================== rollback_0010_0013.sql (sha256:671316b99d52) ========================
-- EMPIRE X — تراجع آمن عن 0010–0013 (لا يحذف أي جدول أو صف أو عمود)
-- الأثر: تعطيل لوحة الإدارة الجديدة ومحتوى اللاعبين الجديد، وإعادة حارس الإدارة القديم (is_admin).
-- يُبقي: كل البيانات (سجل التدقيق، التذاكر، الحملات، الأحداث، النشاط...) لإعادة التفعيل لاحقًا بإعادة تشغيل 0010–0013.

-- 1) حارس الإدارة كما في 0001 (مع search_path المحصّن من 0008)
create or replace function public.admin_guard() returns void language plpgsql stable security definer set search_path=public, pg_temp as $$
begin if not public.is_admin() then raise exception 'FORBIDDEN'; end if; end $$;
-- 2) إيقاف تتبّع النشاط (المشغّل الوحيد على جدول قديم)
drop trigger if exists track_activity on public.server_players;
-- 3) سحب صلاحية تنفيذ كل الدوال الجديدة من العموم والمسجّلين والزوار
do $$ declare f record; begin
  for f in select p.oid::regprocedure sig from pg_proc p join pg_namespace n on n.oid=p.pronamespace
           where n.nspname='public' and p.proname = any(array['_activate_due_events','_admin_aal','_admin_audit','_admin_ip','_admin_member','_admin_perms','_admin_rank','_admin_rate','_admin_reason','_admin_require','_admin_target_ok','_apply_server_schedule','_audience_match','_claim_campaign','_cond_value','_econ_totals','_event_norm','_event_status','_event_window','_grant_bundle','_lift_expired_suspensions','_mask_email','_mission_period','_mission_period_start','_mission_progress','_notify','_res_keys','_target_match','_track_activity','_tracking_since','_validate_audience','_validate_bundle','_validate_choices','_validate_conditions','_validate_effects','_validate_target','admin_accept_invite','admin_access_list','admin_add_note','admin_adjust_resources','admin_analytics','admin_audit_immutable','admin_audit_list','admin_ban_player','admin_bootstrap_owner','admin_cancel_notification','admin_chat_lift','admin_chat_restrict','admin_countries','admin_country_save','admin_dashboard','admin_econ_preview','admin_econ_set','admin_economy','admin_event_preview','admin_event_save','admin_event_state','admin_events','admin_finance','admin_game_state','admin_grant_player','admin_has','admin_invite','admin_message_player','admin_mission_save','admin_mission_state','admin_missions','admin_notifications','admin_notify','admin_player','admin_players_search','admin_refund_decide','admin_review_flag','admin_revoke_invite','admin_reward_code','admin_reward_preview','admin_reward_save','admin_reward_state','admin_rewards','admin_server','admin_server_notify','admin_server_save','admin_servers','admin_session','admin_set_flag','admin_set_member','admin_set_override','admin_store','admin_store_promo','admin_store_save','admin_suspend_player','admin_team','admin_ticket_reply','admin_ticket_update','admin_tickets','admin_warn_player','game_status','mark_notifications_read','my_notifications','player_content','player_event_respond','player_lift_suspension','player_mission_claim','player_redeem_code','player_reward_claim','player_ticket_create','player_ticket_reply','player_tickets','set_notification_prefs']) loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
  end loop; end $$;
-- 4) حالة 'scheduled' للسيرفرات: تتحول إلى closed حتى لا يراها الإصدار القديم كحالة مجهولة (القيد الموسّع يبقى ولا يضر)
update public.servers set status='closed' where status='scheduled';

-- تحقق بعد التنفيذ (يجب أن يرجع 0):
-- select count(*) from information_schema.routine_privileges where routine_schema='public' and grantee in ('anon','authenticated') and routine_name = any(array['_activate_due_events','_admin_aal','_admin_audit','_admin_ip','_admin_member','_admin_perms','_admin_rank','_admin_rate','_admin_reason','_admin_require','_admin_target_ok','_apply_server_schedule','_audience_match','_claim_campaign','_cond_value','_econ_totals','_event_norm','_event_status','_event_window','_grant_bundle','_lift_expired_suspensions','_mask_email','_mission_period','_mission_period_start','_mission_progress','_notify','_res_keys','_target_match','_track_activity','_tracking_since','_validate_audience','_validate_bundle','_validate_choices','_validate_conditions','_validate_effects','_validate_target','admin_accept_invite','admin_access_list','admin_add_note','admin_adjust_resources','admin_analytics','admin_audit_immutable','admin_audit_list','admin_ban_player','admin_bootstrap_owner','admin_cancel_notification','admin_chat_lift','admin_chat_restrict','admin_countries','admin_country_save','admin_dashboard','admin_econ_preview','admin_econ_set','admin_economy','admin_event_preview','admin_event_save','admin_event_state','admin_events','admin_finance','admin_game_state','admin_grant_player','admin_has','admin_invite','admin_message_player','admin_mission_save','admin_mission_state','admin_missions','admin_notifications','admin_notify','admin_player','admin_players_search','admin_refund_decide','admin_review_flag','admin_revoke_invite','admin_reward_code','admin_reward_preview','admin_reward_save','admin_reward_state','admin_rewards','admin_server','admin_server_notify','admin_server_save','admin_servers','admin_session','admin_set_flag','admin_set_member','admin_set_override','admin_store','admin_store_promo','admin_store_save','admin_suspend_player','admin_team','admin_ticket_reply','admin_ticket_update','admin_tickets','admin_warn_player','game_status','mark_notifications_read','my_notifications','player_content','player_event_respond','player_lift_suspension','player_mission_claim','player_redeem_code','player_reward_claim','player_ticket_create','player_ticket_reply','player_tickets','set_notification_prefs']);

commit;
select 'ADMIN ROLLBACK OK' as result, (select count(*) from auth.users) accounts, (select count(*) from public.server_players) players,
  (select count(*) from pg_trigger where tgname in ('live_bump','track_activity','admin_live_auth_confirm','join_gate','registration_gate','mission_daily_guard')) remaining_triggers;
