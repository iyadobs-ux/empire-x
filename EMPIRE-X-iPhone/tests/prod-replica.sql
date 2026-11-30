-- يطابق صلاحيات Production الفعلية (مأخوذة بقراءة فقط من pg_default_acl وrole_table_grants)
-- 2026-11-30 مساءً: بعد سحب TRUNCATE/TRIGGER/REFERENCES/MAINTAIN من anon/authenticated على Production وStaging (بموافقة المالك)
-- الصلاحيات الافتراضية للكائنات الجديدة كما في الإنتاج (تختلف عن Staging):
--   الجداول: لا شيء لـanon/authenticated (ولا SELECT) — service_role: TRUNCATE/REFERENCES/TRIGGER فقط
--   الدوال: التنفيذ الافتراضي العام (PUBLIC) قائم عالميًا، والترحيلات تسحبه صراحة
alter default privileges for role postgres in schema public revoke all on tables from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema public grant references, trigger, truncate on tables to service_role;
alter default privileges for role postgres in schema public revoke all on sequences from public, anon, authenticated, service_role;
