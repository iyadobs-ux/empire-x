-- لقطة صلاحيات مخطط public كـ«سكربت استعادة» قابل للتنفيذ (قراءة فقط عند توليده).
-- التوليد: psql -X -qtA -d DB -f privs_snapshot.sql > privs_restore.sql   (أو عبر execute_sql على Staging)
-- كل كائن: revoke all من public/anon/authenticated/service_role ثم grant لما كان موجودًا (فتُستعاد الحالة الأصلية بالضبط). يشمل الجداول/العروض/التسلسلات/الدوال + الصلاحيات الافتراضية لـpostgres في public.
with rel as (
  select c.oid, c.oid::regclass::text nm, c.relkind, c.relacl, c.relowner from pg_class c where c.relnamespace='public'::regnamespace and c.relkind in ('r','p','v','m','S')
), rg as (
  select r.nm, r.relkind, a.grantee, string_agg(a.privilege_type, ', ' order by a.privilege_type) p
  from rel r, lateral aclexplode(r.relacl) a where a.grantee <> r.relowner group by 1,2,3
), fn as (
  select p.oid, p.oid::regprocedure::text sg, p.proacl, p.proowner from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind in ('f','p')
), fg as (
  select f.sg, a.grantee from fn f, lateral aclexplode(f.proacl) a where a.grantee <> f.proowner and a.privilege_type='EXECUTE' group by 1,2
)
select s from (
  select 1 o, nm k, format('revoke all on %s %s from public, anon, authenticated, service_role;', case when relkind='S' then 'sequence' else 'table' end, nm) s from rel
  union all select 2, nm||grantee::text, format('grant %s on %s %s to %s;', p, case when relkind='S' then 'sequence' else 'table' end, nm, case when grantee=0 then 'public' else quote_ident(pg_get_userbyid(grantee)) end) from rg
  union all select 3, sg, format('revoke all on function %s from public, anon, authenticated, service_role;', sg) from fn
  union all select 4, sg||grantee::text, format('grant execute on function %s to %s;', sg, case when grantee=0 then 'public' else quote_ident(pg_get_userbyid(grantee)) end) from fg
  union all select 4, sg, format('grant execute on function %s to public;', sg) from fn where proacl is null
  union all select 5, d.defaclobjtype::text||a.grantee::text, format('alter default privileges for role postgres in schema public grant %s on %s to %s;',
      (select string_agg(x.privilege_type, ', ') from aclexplode(d.defaclacl) x where x.grantee=a.grantee),
      case d.defaclobjtype when 'r' then 'tables' when 'S' then 'sequences' else 'functions' end, quote_ident(pg_get_userbyid(a.grantee)))
    from pg_default_acl d, lateral (select distinct grantee from aclexplode(d.defaclacl)) a
    where d.defaclrole = 'postgres'::regrole and d.defaclnamespace = 'public'::regnamespace and a.grantee <> 'postgres'::regrole
) z order by o, k;
