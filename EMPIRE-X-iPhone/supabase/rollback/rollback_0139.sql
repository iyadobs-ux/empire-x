-- تراجع 0139 — صارم: أي فشل يُلغي المعاملة كاملة (لا تجاهل صامت لفشل regprocedure).
-- الحالة الأصلية على Staging (مقاسة قبل 0139): relacl = {postgres=arwdDxtm/postgres,anon=r/postgres,authenticated=r/postgres,service_role=arwdDxtm/postgres}
begin;
do $$
declare t text; n_before int; n_after int; bad int;
begin
  -- (1) استعادة نوع العمود أولًا؛ إن فشل أي cast تفشل المعاملة
  if (select atttypid from pg_attribute where attrelid='public.v2_b8_acl_backup'::regclass and attname='fn')='text'::regtype then
    select count(*) into n_before from public.v2_b8_acl_backup;
    alter table public.v2_b8_acl_backup alter column fn type regprocedure using fn::regprocedure;
    select count(*) into n_after from public.v2_b8_acl_backup;
    if n_before<>n_after then raise exception 'rollback_0139: row count changed % -> %', n_before, n_after; end if;
  end if;
  if (select atttypid from pg_attribute where attrelid='public.v2_b8_acl_backup'::regclass and attname='fn')<>'regprocedure'::regtype then
    raise exception 'rollback_0139: fn is not regprocedure';
  end if;
  -- (2) استعادة صلاحية anon كما كانت (SELECT فقط، بمانح postgres)
  execute 'grant select on public.friendships, public.messages, public.offers, public.deliveries to anon';
  -- (3) تحقق دقيق: anon=r فقط (لا مزيد)، authenticated=r، ولا منح PUBLIC
  foreach t in array array['friendships','messages','offers','deliveries'] loop
    select count(*) into bad from pg_class c, aclexplode(c.relacl) a
      where c.oid=('public.'||t)::regclass and a.grantee=0;   -- PUBLIC
    if bad>0 then raise exception 'rollback_0139: unexpected PUBLIC grant on %', t; end if;
    if not exists (select 1 from pg_class c, aclexplode(c.relacl) a where c.oid=('public.'||t)::regclass and a.grantee=(select oid from pg_roles where rolname='anon') and a.privilege_type='SELECT') then
      raise exception 'rollback_0139: anon SELECT not restored on %', t; end if;
    if (select count(*) from pg_class c, aclexplode(c.relacl) a where c.oid=('public.'||t)::regclass and a.grantee=(select oid from pg_roles where rolname='anon'))<>1 then
      raise exception 'rollback_0139: anon has privileges other than SELECT on %', t; end if;
    if not has_table_privilege('authenticated','public.'||t,'SELECT') then raise exception 'rollback_0139: authenticated lost SELECT on %', t; end if;
  end loop;
end $$;
commit;
