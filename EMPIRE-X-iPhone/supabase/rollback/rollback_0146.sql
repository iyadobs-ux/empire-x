-- rollback_0146 — يعيد ما أغلقته 0146 فقط: service_role على المساعدات الداخلية وعلى الدوال الثلاث، والافتراضي القديم للدوال المستقبلية.
-- لا يعيد PUBLIC على الدوال (ثغرة غير مقصودة)؛ لاستعادته حرفيًا استخدم لقطة ما قبل 0146.
begin;
do $$ declare r record; begin
  for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f'
           and (p.proname ~ '^v2_guard_' or p.proname in ('v2_econ_settle','v2_econ_defeats_recent','v2_ally_cooldown','v2_ally_history_trg','v2_settle_at','v2_shop_defs_chk','v2_purchases_receipt','v2_grant_ok')) loop
    execute format('grant execute on function %s to service_role', r.f); end loop; end $$;
alter default privileges for role postgres grant execute on functions to public;
commit;
