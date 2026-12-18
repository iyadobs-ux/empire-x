-- 0139: (1) سحب SELECT من anon عن 4 جداول اجتماعية (RLS يعيد صفرًا لـanon أصلًا؛ ولا اعتماد وظيفي — انظر docs/v2/BATCH13_0139_AUDIT.md)
--       (2) تحويل v2_b8_acl_backup.fn من regprocedure إلى text (تحذير advisor: unsupported_reg_types).
-- كل شيء داخل معاملة واحدة مع تحقق داخلي يُفشل المعاملة (لا نجاح جزئي).
begin;
do $$
declare t text; n_before int; n_after int;
begin
  if exists (select 1 from pg_attribute a where a.attrelid='public.v2_b8_acl_backup'::regclass and a.attname='fn' and a.atttypid='regprocedure'::regtype) then
    select count(*) into n_before from public.v2_b8_acl_backup;
    alter table public.v2_b8_acl_backup alter column fn type text using fn::text;
    select count(*) into n_after from public.v2_b8_acl_backup;
    if n_before<>n_after then raise exception '0139: row count changed % -> %', n_before, n_after; end if;
  end if;
  if (select atttypid from pg_attribute where attrelid='public.v2_b8_acl_backup'::regclass and attname='fn')<>'text'::regtype then
    raise exception '0139: fn is not text after migration';
  end if;
  execute 'revoke select on public.friendships, public.messages, public.offers, public.deliveries from anon';
  -- تحقق: لا صلاحية متبقية لـanon (مباشرة أو عبر PUBLIC) ولا تغيّر لـauthenticated
  foreach t in array array['friendships','messages','offers','deliveries'] loop
    if has_table_privilege('anon','public.'||t,'SELECT') then raise exception '0139: anon still has SELECT on %', t; end if;
    if not has_table_privilege('authenticated','public.'||t,'SELECT') then raise exception '0139: authenticated lost SELECT on %', t; end if;
  end loop;
end $$;
commit;
