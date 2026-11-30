-- EMPIRE X — 0014: إصلاحات لوحة الإدارة بعد اختبار Staging (إضافي، آمن للتكرار، لا يغيّر بيانات)
-- السبب الجذري: PostgREST ينفّذ الدوال STABLE داخل معاملة للقراءة فقط، بينما _admin_require يحدّث
-- admin_members.last_seen_at ⇒ «cannot execute UPDATE in a read-only transaction» في 17 دالة إدارية
-- (صفحات اللاعبين، الفريق، التدقيق، المهام، الجوائز، الإشعارات، الدول، المتجر، الدعم، التحليلات، المعاينات).

-- 1) فحص الصلاحية لا يكتب أبدًا داخل معاملة قراءة فقط (دفاع إضافي)
create or replace function public._admin_require(p_perm text) returns public.admin_members language plpgsql security definer set search_path=public, pg_temp as $$
declare m public.admin_members; raw public.admin_members;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into raw from public.admin_members where user_id=auth.uid();
  if not found or not raw.active then raise exception 'ADMIN_ONLY'; end if;
  m:=public._admin_member();
  if m.user_id is null then if raw.mfa_required and public.setting('admin_require_mfa')=1 and public._admin_aal()<>'aal2' then raise exception 'MFA_REQUIRED'; end if; raise exception 'ADMIN_ONLY'; end if;
  if not (p_perm = any(public._admin_perms(m.user_id))) then raise exception 'FORBIDDEN:%',p_perm; end if;
  if current_setting('transaction_read_only',true) is distinct from 'on' then
    update public.admin_members set last_seen_at=now() where user_id=m.user_id and (last_seen_at is null or last_seen_at<now()-interval '1 minute');
  end if;
  return m;
end $$;

-- 2) كل دالة إدارية قابلة للاستدعاء تصبح VOLATILE (معاملة قراءة/كتابة عادية في PostgREST)
do $$ declare f record; begin
  for f in select p.oid::regprocedure sig from pg_proc p join pg_namespace n on n.oid=p.pronamespace
           where n.nspname='public' and p.proname like 'admin\_%' and p.provolatile in ('s','i') and p.proname not in ('admin_has','admin_guard') loop
    execute format('alter function %s volatile', f.sig);
  end loop; end $$;

-- 3) أخطاء بمعرّف مرجعي: عرض المرجع والمصدر في حالة اللعبة + بحث بالمرجع (بلا بيانات حساسة: الرسالة مقصوصة ومنقّاة من الواجهة)
create or replace function public.admin_errors(p_ref text default null, p_limit int default 50) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('game.view');
  return (select coalesce(jsonb_agg(q),'[]') from (
    select e.id,e.created_at at,coalesce(e.context->>'ref','') ref,coalesce(e.context->>'src','game') src,coalesce(e.context->>'rpc','') rpc,coalesce(e.context->>'code','') code,
           coalesce(e.context->>'page','') page,left(e.message,200) message,(select public_id from public.profiles where id=e.user_id) player
    from public.error_log e where p_ref is null or e.context->>'ref'=upper(btrim(p_ref)) order by e.id desc limit least(greatest(coalesce(p_limit,50),1),200)) q);
end $$;
revoke execute on function public.admin_errors(text,int) from public, anon;
grant execute on function public.admin_errors(text,int) to authenticated;

-- 4) أسماء الشركات للأسهم (للعرض بدل الرموز) — قراءة فقط من الكتالوج الموجود
create or replace function public.admin_name_maps() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('dashboard.view');
  return jsonb_build_object(
    'countries',(select coalesce(jsonb_object_agg(code,jsonb_build_object('ar',name_ar,'en',name_en,'flag',flag)),'{}') from public.game_countries),
    'stocks',(select coalesce(jsonb_object_agg(sym,to_jsonb(c)-'sym'),'{}') from public.stock_catalog c),
    'servers',(select coalesce(jsonb_object_agg(id::text,name),'{}') from public.servers));
end $$;
revoke execute on function public.admin_name_maps() from public, anon;
grant execute on function public.admin_name_maps() to authenticated;
