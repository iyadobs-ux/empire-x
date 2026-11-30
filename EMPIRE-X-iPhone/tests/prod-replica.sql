-- يطابق صلاحيات Production الفعلية (مأخوذة بقراءة فقط من pg_default_acl وrole_table_grants في 2026-11-30)
-- ١) الصلاحيات الإضافية الموجودة حاليًا على جداول الإنتاج
do $$ declare t text; begin
  foreach t in array array['alliance_members','alliances','blocks','channel_prefs','chat_group_members','chat_groups','chat_sanctions','chat_words','deliveries','friendships','messages','offers','reports','treaties'] loop
    execute format('grant references, trigger, truncate on public.%I to anon, authenticated', t); end loop;
  foreach t in array array['alliance_members','alliances','blocks','channel_prefs','chat_group_members','chat_groups','deliveries','friendships','messages','offers','treaties'] loop
    execute format('grant select on public.%I to authenticated', t); end loop;
end $$;
-- ٢) الصلاحيات الافتراضية للكائنات الجديدة كما في الإنتاج (تختلف عن Staging):
--    الجداول: anon/authenticated/service_role يحصلون على TRUNCATE/REFERENCES/TRIGGER فقط (بلا SELECT)
--    الدوال: لا تنفيذ لأي دور عام (ولا service_role) إلا بمنح صريح؛ التسلسلات: لا شيء
alter default privileges for role postgres in schema public revoke all on tables from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema public grant references, trigger, truncate on tables to anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke execute on functions from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on sequences from public, anon, authenticated, service_role;
