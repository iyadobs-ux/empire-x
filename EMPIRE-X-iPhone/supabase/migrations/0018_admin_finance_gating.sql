-- EMPIRE X — 0018: حجب البيانات المالية على الخادم عمّن لا يملك finance.view (إضافي، آمن للتكرار، لا يحذف بيانات)
-- قبل هذا الترحيل كان كل من يملك analytics.view أو players.view يرى:
--   admin_analytics: الإيرادات/ARPU/ARPPU/التحول/الإيرادات الشهرية
--   admin_players_search: مبلغ إنفاق كل لاعب + الفرز حسب الإنفاق + تصفية «مشترون/غير مشترين» (تكشف الإنفاق حتى لو حُجب العمود)
--   admin_player: سجل مشتريات اللاعب بالمبالغ
-- الأسلوب: الدالة الأصلية تُعاد تسميتها إلى _core (غير قابلة للتنفيذ لأي دور عام) وتُستبدل بغلاف يتحقق من الصلاحية على الخادم.
-- الغلاف آمن للتكرار: إن أعادت ترحيلات سابقة إنشاء الدالة الكاملة، يستبدل الغلاف النسخة الأساسية القديمة بالجديدة.

create or replace function public._admin_wrap_core(p_name text, p_args text) returns void language plpgsql set search_path=public, pg_temp as $$
declare full_sig text:=format('public.%I(%s)',p_name,p_args); core_name text:='_'||p_name||'_core'; core_sig text:=format('public.%I(%s)',core_name,p_args); src text;
begin
  if to_regprocedure(full_sig) is null then return; end if;
  select prosrc into src from pg_proc where oid=to_regprocedure(full_sig);
  if position(core_name in src)>0 then return; end if;                 -- الغلاف مركّب مسبقًا
  if to_regprocedure(core_sig) is not null then execute 'drop function '||core_sig; end if;  -- نسخة أساسية قديمة: تُستبدل بالأحدث
  execute format('alter function %s rename to %I', full_sig, core_name);
  execute format('revoke execute on function %s from public, anon, authenticated', core_sig);
end $$;
revoke execute on function public._admin_wrap_core(text,text) from public, anon, authenticated;

select public._admin_wrap_core('admin_analytics','integer');
select public._admin_wrap_core('admin_players_search','jsonb');
select public._admin_wrap_core('admin_player','uuid');

-- ===== admin_analytics: مؤشرات الاستخدام لمن يملك analytics.view، والمالية فقط مع finance.view
create or replace function public.admin_analytics(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r jsonb;
begin perform public._admin_require('analytics.view');
  r:=public._admin_analytics_core(p_days);
  if not public.admin_has('finance.view') then r:=jsonb_set(r,'{monetization}','null'::jsonb)||jsonb_build_object('finance_hidden',true); end if;
  return r;
end $$;

-- ===== admin_players_search: لا عمود إنفاق ولا فرز ولا تصفية مالية بدون finance.view (رفض صريح بدل تجاهل صامت)
create or replace function public.admin_players_search(p jsonb) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r jsonb; fin boolean;
begin perform public._admin_require('players.view');
  fin:=public.admin_has('finance.view');
  if not fin and (coalesce(p->>'sort','')='spent' or (p ? 'buyers' and jsonb_typeof(p->'buyers')<>'null')) then raise exception 'FINANCE_PERMISSION_REQUIRED'; end if;
  r:=public._admin_players_search_core(p);
  if not fin then
    r:=jsonb_set(r,'{rows}',(select coalesce(jsonb_agg(x-'spent'),'[]') from jsonb_array_elements(coalesce(r->'rows','[]')) x))||jsonb_build_object('finance_hidden',true);
  end if;
  return r;
end $$;

-- ===== admin_player: سجل المشتريات بالمبالغ فقط مع finance.view
create or replace function public.admin_player(p_user uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r jsonb;
begin perform public._admin_require('players.view');
  r:=public._admin_player_core(p_user);
  if not public.admin_has('finance.view') then r:=jsonb_set(r,'{purchases}','null'::jsonb)||jsonb_build_object('finance_hidden',true); end if;
  return r;
end $$;

revoke execute on function public.admin_analytics(int), public.admin_players_search(jsonb), public.admin_player(uuid) from public, anon;
grant execute on function public.admin_analytics(int), public.admin_players_search(jsonb), public.admin_player(uuid) to authenticated;
