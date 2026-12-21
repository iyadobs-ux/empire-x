-- 0146_v2_final_acl_closure_DRAFT — مسودة (غير مطبّقة). لا تُطبَّق دون موافقة المالك. معاملة واحدة، idempotent. بعد 0142 (وبعد 0143–0145 إن طُبّقت).
-- هدفها صلاحيات فقط: لا تغيير في أي منطق أو بيانات.
begin;
-- (1) أي دالة في public ما زالت قابلة للتنفيذ من PUBLIC (الدوال الجديدة تُنشأ هكذا افتراضيًا): تُغلق. game_status مستثناة (anon يحتاجها صراحة).
do $$ declare r record; begin
  for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind in ('f','p') and p.proname<>'game_status'
           and (p.proacl is null or exists (select 1 from unnest(p.proacl) a where a::text like '=%')) loop
    execute format('revoke execute on function %s from public', r.f); end loop; end $$;
-- (2) الدوال الثلاث من 0142: مدقّقات داخلية لا يستدعيها العميل
revoke all on function public.v2_shop_defs_chk() from public, anon, authenticated, service_role;
revoke all on function public.v2_purchases_receipt() from public, anon, authenticated, service_role;
revoke all on function public.v2_grant_ok(jsonb) from public, anon, authenticated;   -- service_role يبقى (يستدعيها المشغّل عند إدراج v2_shop_defs بمفتاح الخدمة)
-- (3) مساعدات داخلية لا تُستدعى إلا من دوال DEFINER (يملكها postgres): تُغلق عن service_role أيضًا (v2_econ_cancel_open_offers مقصودة لـservice_role فتبقى)
do $$ declare r record; begin
  for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f'
           and (p.proname ~ '^v2_guard_' or p.proname in ('v2_econ_settle','v2_econ_defeats_recent','v2_ally_cooldown','v2_ally_history_trg','v2_settle_at','v2_ally_info_core')) loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', r.f); end loop; end $$;
-- (4) الدوال المستقبلية التي ينشئها postgres: لا تنفيذ لـPUBLIC افتراضيًا. بصيغة عامة عمدًا: إلغاء PUBLIC المضمّن لا يعمل بصيغة in schema. (0142 كانت تسحب anon فقط عبر in schema فلم تمنع PUBLIC.)
-- أثره: كل دالة جديدة ينشئها postgres تحتاج grant صريحًا (ترحيلاتنا تفعل ذلك دائمًا).
alter default privileges for role postgres revoke execute on functions from public;
-- (5) تحقق داخلي: لا PUBLIC ولا anon على أي دالة إلا game_status، ولا authenticated/anon على *_core؛ وإلا تُلغى المعاملة كلها
do $$ declare n int; begin
  select count(*) into n from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind in ('f','p') and p.proname<>'game_status'
    and (p.proacl is null or exists (select 1 from unnest(p.proacl) a where a::text like '=%' or a::text like 'anon=%'));
  if n>0 then raise exception '0146: % دالة ما زالت مفتوحة لـPUBLIC/anon', n; end if;
  select count(*) into n from pg_proc p where p.pronamespace='public'::regnamespace and p.proname ~ '_core$' and exists (select 1 from unnest(p.proacl) a where a::text ~ '^(authenticated|anon|service_role)=');
  if n>0 then raise exception '0146: % نواة مفتوحة', n; end if;
end $$;
commit;
