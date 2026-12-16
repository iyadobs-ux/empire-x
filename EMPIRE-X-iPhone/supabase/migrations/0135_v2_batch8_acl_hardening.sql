-- 0135 (الدفعة 8): إغلاق تنفيذ الدوال لـanon/PUBLIC (ما عدا game_status) مع الإبقاء على authenticated/service_role كما كانت.
-- لا تغيير في المنطق أو الاقتصاد. يسجّل القائمة المتأثرة للتراجع. لم يُطبَّق على أي بيئة بعد.
create table if not exists public.v2_b8_acl_backup(fn regprocedure primary key, taken_at timestamptz default now());
alter table public.v2_b8_acl_backup enable row level security;
revoke all on public.v2_b8_acl_backup from anon, authenticated, public;
do $$ declare r record; begin
  for r in select p.oid::regprocedure as fn from pg_proc p
           where p.pronamespace='public'::regnamespace and p.prokind='f' and p.proname<>'game_status'
             and (has_function_privilege('anon',p.oid,'execute') or has_function_privilege('public',p.oid,'execute'))
  loop
    insert into public.v2_b8_acl_backup(fn) values (r.fn) on conflict do nothing;
    execute format('revoke execute on function %s from public, anon', r.fn);
    execute format('grant execute on function %s to authenticated, service_role', r.fn);
  end loop;
end $$;
