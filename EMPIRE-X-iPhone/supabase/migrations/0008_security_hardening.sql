-- 0008: تحصين أمني (يُطبَّق بعد 0007). آمن للتكرار. لا يمسّ أي بيانات.
-- 1) search_path ثابت للدوال الست التي حذّر منها Supabase Linter
alter function public.server_now() set search_path = public, pg_temp;
alter function public.state_level(jsonb) set search_path = public, pg_temp;
alter function public.dm_channel(uuid,uuid) set search_path = public, pg_temp;
alter function public.infra_violations(jsonb,jsonb,numeric,numeric) set search_path = public, pg_temp;
alter function public.profiles_pid() set search_path = public, pg_temp;
alter function public.need_auth() set search_path = public, pg_temp;

-- 2) كل دالة في public كان search_path فيها 'public' فقط: أضف pg_temp في النهاية صراحةً
--    (وإلا يُبحث في المخطط المؤقت أولًا ويمكن لمستخدم إنشاء جدول مؤقت يحجب جدولًا حقيقيًا)
do $$ declare r record; begin
 for r in select p.oid::regprocedure as f from pg_proc p join pg_namespace n on n.oid=p.pronamespace
   where n.nspname='public' and p.prokind='f' and exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value in ('public','"public"'))
 loop execute format('alter function %s set search_path = public, pg_temp', r.f); end loop; end $$;

-- 3) setting(text): تكشف عتبات الحماية لأي مستخدم ولا تستخدمها الواجهة. تبقى متاحة للدوال الداخلية وللخدمة فقط
revoke execute on function public.setting(text) from public, anon, authenticated;
grant execute on function public.setting(text) to service_role;

-- 4) chan_ok(u,...): لا تُجيب عن عضوية مستخدم آخر لمن يستدعيها مباشرة (تبقى سياسات RLS والدوال تعمل لأن u = auth.uid())
create or replace function public.chan_ok(u uuid,ch text,w boolean default false) returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
declare k text:=split_part(ch,':',1); a text:=split_part(ch,':',2); b text:=split_part(ch,':',3); uu text:='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
begin
  if u is null or ch is null then return false; end if;
  if auth.uid() is not null and u is distinct from auth.uid() then return false; end if;
  if k in('pub','trd','dip','off') then
    if a !~ uu then return false; end if;
    if k='off' and w then return exists(select 1 from public.profiles where id=u and is_admin); end if;
    return exists(select 1 from public.server_players where server_id=a::uuid and user_id=u);
  elsif k='all' then
    if a !~ uu then return false; end if;
    return exists(select 1 from public.alliance_members where alliance_id=a::uuid and user_id=u);
  elsif k='dm' then
    if a !~ uu or b !~ uu or not (a<b) then return false; end if;
    return a::uuid=u or b::uuid=u;
  elsif k='grp' then
    if a !~ uu then return false; end if;
    return exists(select 1 from public.chat_group_members where group_id=a::uuid and user_id=u);
  end if;
  return false;
end $$;
revoke execute on function public.chan_ok(uuid,text,boolean) from public, anon;
grant execute on function public.chan_ok(uuid,text,boolean) to authenticated, service_role;
