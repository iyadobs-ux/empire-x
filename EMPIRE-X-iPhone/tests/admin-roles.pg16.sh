#!/usr/bin/env bash
# مصفوفة صلاحيات الإدارة على الخادم: كل دور إداري × كل دالة إدارية قابلة للتنفيذ (لا الاكتفاء بإخفاء الواجهة)
#  - يُبنى من قاعدة prodadm التي يتركها tests/prod-admin.pg16.sh (نسخة Production + الترقية الكاملة).
#  - كل دالة admin_* تُستدعى بمعاملات NULL لكل دور (MFA aal2). المتوقع:
#      الدور لا يملك الصلاحية المعلنة في الدالة ⇒ FORBIDDEN (لا بيانات ولا تنفيذ)
#      الدور يملكها ⇒ أي نتيجة غير FORBIDDEN لتلك الصلاحية (أخطاء التحقق من المدخلات مقبولة)
#  - البيانات المالية: محجوبة على الخادم عن كل دور بلا finance.view (analytics / players_search / player).
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=adminroles
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
dropdb --if-exists $DB 2>/dev/null; createdb -T prodadm $DB || { echo "شغّل tests/prod-admin.pg16.sh أولًا"; exit 1; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
psql -X -q -v ON_ERROR_STOP=1 -d $DB >/dev/null <<'SQL'
insert into public.purchases(user_id,product_id,amount_sar,diamonds,status,provider,provider_ref)
  select id,'pack_s',19.99,100,'paid','test','ref-'||id from auth.users where email='p3@example.test' on conflict do nothing;
-- عضو اختبار لكل دور (MFA مطلوب)
insert into auth.users(email,email_confirmed_at) select 'role-'||role||'@example.test',now() from public.admin_roles on conflict do nothing;
insert into public.admin_members(user_id,role,active,mfa_required)
  select u.id,r.role,true,true from public.admin_roles r join auth.users u on u.email='role-'||r.role||'@example.test' on conflict (user_id) do update set role=excluded.role,active=true;
create table if not exists public._t_matrix(role text,fn text,need text,has boolean,outcome text);
truncate public._t_matrix;
SQL
ok "$(V "select count(*) from public.admin_members m join auth.users u on u.id=m.user_id where u.email like 'role-%'")" "$(V "select count(*) from public.admin_roles")" "عضو اختبار لكل الأدوار الإدارية ($(V "select count(*) from public.admin_roles"))"

psql -X -q -d $DB >/dev/null 2>&1 <<'SQL'
do $$ declare r record; f record; uid uuid; call text; need text; has boolean; outcome text; perms text[]; begin
 for r in select m.role, m.user_id from public.admin_members m join auth.users u on u.id=m.user_id where u.email like 'role-%' loop
  perms:=public._admin_perms(r.user_id);
  for f in select p.oid, p.proname, p.prosrc, (select string_agg('null::'||format_type(t,null),',' order by o) from unnest(p.proargtypes) with ordinality a(t,o)) args,
             (select string_agg(case
                when coalesce(p.proargnames[o],'') like '%reason%' or coalesce(p.proargnames[o],'') like '%note%' then quote_literal('اختبار مصفوفة الصلاحيات الإدارية')||'::'||format_type(t,null)
                when coalesce(p.proargnames[o],'') like '%state%' then quote_literal('published')||'::'||format_type(t,null)
                when format_type(t,null) in ('text','character varying') then quote_literal('اختبار')
                when format_type(t,null)='uuid' then quote_literal(gen_random_uuid()::text)||'::uuid'
                when format_type(t,null) in ('integer','bigint','numeric','smallint') then '1::'||format_type(t,null)
                when format_type(t,null)='boolean' then 'false'
                when format_type(t,null)='jsonb' then quote_literal('{}')||'::jsonb'
                when format_type(t,null) like '%[]' then quote_literal('{}')||'::'||format_type(t,null)
                when format_type(t,null) like 'timestamp%' then 'now()'
                else 'null::'||format_type(t,null) end,',' order by o) from unnest(p.proargtypes) with ordinality a(t,o)) dargs
           from pg_proc p where p.pronamespace='public'::regnamespace and p.proname like 'admin\_%' and has_function_privilege('authenticated',p.oid,'execute') loop
    need:=substring(f.prosrc from $re$_admin_require\('([a-z_.]+)'\)$re$);
    if need is null and position('admin_guard()' in f.prosrc)>0 then need:='legacy.full'; end if;
    if need is null and f.prosrc ~ 'is_admin\)' then need:='legacy.is_admin'; end if;
    if f.proname in ('admin_notify','admin_server_notify','admin_reward_state') then continue; end if;  -- صلاحيات مشروطة بالقيم: تُختبر صراحة أدناه
    if need is null then continue; end if;   -- دوال بلا شرط صلاحية (admin_has/admin_accept_invite...) تُفحص منفصلة
    has:= need = any(perms) or (need='legacy.full' and 'legacy.full'=any(perms));
    outcome:=null;
    foreach call in array array[format('select public.%I(%s)', f.proname, coalesce(f.args,'')), format('select public.%I(%s)', f.proname, coalesce(f.dargs,''))] loop
    begin
      execute 'set local role authenticated';
      perform set_config('request.jwt.claim.sub', r.user_id::text, true);
      perform set_config('request.jwt.claims', json_build_object('sub',r.user_id,'aal','aal2','role','authenticated')::text, true);
      execute call; outcome:='OK';
      raise exception 'ROLLBACK_SUB';   -- لا نُبقي أي أثر لاستدعاء ناجح
    exception when others then
      outcome:=case when sqlerrm='ROLLBACK_SUB' then 'OK' else left(sqlerrm,120) end;
    end;
    execute 'reset role';
    -- تمريرتان (NULL ثم قيم صالحة الشكل): نتيجة الرفض بالصلاحية في أي منهما هي الحاسمة
    exit when outcome like 'FORBIDDEN%' or outcome in ('ADMIN_ONLY','MFA_REQUIRED');
    end loop;
    insert into public._t_matrix values(r.role,f.proname,need,has,outcome);
  end loop; end loop; end $$;
SQL
TOT=$(V "select count(*) from public._t_matrix")
ok "$([ "$TOT" -gt 500 ] && echo y)" y "مصفوفة الصلاحيات نُفذت ($TOT استدعاء = أدوار × دوال)"
ok "$(V "select count(*) from public._t_matrix where not has and outcome not like 'FORBIDDEN%' and not (need='legacy.is_admin' and outcome='ADMIN_ONLY')")" 0 "لا دالة تعمل لدور لا يملك صلاحيتها $(V "select string_agg(role||':'||fn||'('||need||')→'||outcome,' | ') from (select * from public._t_matrix where not has and outcome not like 'FORBIDDEN%' and not (need='legacy.is_admin' and outcome='ADMIN_ONLY') limit 8) x")"
ok "$(V "select count(*) from public._t_matrix where has and outcome like 'FORBIDDEN:'||need||'%'")" 0 "لا رفض خاطئ لدور يملك الصلاحية $(V "select string_agg(role||':'||fn,' | ') from (select * from public._t_matrix where has and outcome like 'FORBIDDEN:'||need||'%' limit 5) x")"
ok "$(V "select count(*) from public._t_matrix where outcome in ('ADMIN_ONLY','MFA_REQUIRED','AUTH_REQUIRED') and need<>'legacy.is_admin'")" 0 "كل الأعضاء معترف بهم مع MFA"
ok "$(( $(V "select count(distinct fn) from public._t_matrix") + 3 ))" "$(V "select count(*) from pg_proc p where pronamespace='public'::regnamespace and proname like 'admin\_%' and has_function_privilege('authenticated',p.oid,'execute') and (prosrc like '%_admin_require(%' or prosrc like '%admin_guard()%' or prosrc ~ 'is_admin\\)')")" "كل الدوال الإدارية المحمية دخلت المصفوفة"
NOREQ=$(V "select string_agg(proname,',' order by proname) from pg_proc p where pronamespace='public'::regnamespace and proname like 'admin\_%' and has_function_privilege('authenticated',p.oid,'execute') and prosrc not like '%_admin_require(%' and prosrc not like '%admin_guard()%' and prosrc !~ 'is_admin\\)'")
ok "$NOREQ" "admin_accept_invite,admin_has,admin_session" "الدوال الإدارية بلا شرط صلاحية مقتصرة على: قبول دعوة، فحص صلاحية الذات، الجلسة"
# دوال بلا شرط: لاعب عادي لا يحصل منها على شيء
P1=$(V "select id from auth.users where email='p1@example.test'")
asP(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$P1',false), set_config('request.jwt.claims','{\"sub\":\"$P1\",\"aal\":\"aal2\"}',false)" -c "$1" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
ok "$(asP "select public.admin_has('players.view')")" f "لاعب: admin_has=false"
r=$(asP "select public.admin_session()"); case "$r" in *ERROR*|*'"ok": false'*|*'"ok":false'*|*not_admin*) ok 1 1 x;; *) ok "$r" "not admin" "لاعب: admin_session لا تمنح جلسة";; esac
r=$(asP "select public.admin_accept_invite('00000000-0000-0000-0000-000000000000')"); case "$r" in *ERROR*) ok 1 1 x;; *) ok "$r" ERROR "لاعب: قبول دعوة غير موجودة مرفوض";; esac

asR(){ local u; u=$(V "select id from auth.users where email='role-$1@example.test'"); psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$u',false), set_config('request.jwt.claims','{\"sub\":\"$u\",\"aal\":\"aal2\"}',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
# ===== الدوال ذات الصلاحيات المشروطة
psql -X -q -d $DB -c "insert into public.reward_campaigns(name,bundle,reason,audience) values('اختبار','{\"gold\":1}','اختبار المصفوفة','{}')" >/dev/null
RC=$(V "select id from public.reward_campaigns order by created_at desc limit 1")
for role in $(V "select string_agg(role,' ') from public.admin_roles"); do
  hp(){ V "select '$1'=any(public._admin_perms(id)) from auth.users where email='role-$role@example.test'"; }
  b=$(hp notify.broadcast); n=$(hp notify.send); sn=$(hp servers.notify); ra=$(hp rewards.approve)
  r=$(asR $role "select public.admin_notify('all',null,null,null,'system','اختبار','نص اختبار للصلاحيات',null,null)" 2>&1); [ "$b" = t ] && { case "$r" in *FORBIDDEN*) ok "$r" allowed "$role: بث للجميع مسموح لمن يملك notify.broadcast";; *) ok 1 1 x;; esac; } || { case "$r" in *FORBIDDEN:notify.broadcast*) ok 1 1 x;; *) ok "$r" FORBIDDEN "$role: بث للجميع مرفوض بلا notify.broadcast";; esac; }
  r=$(asR $role "select public.admin_server_notify(gen_random_uuid(),'system','اختبار','نص',null)"); if [ "$sn" = f ] && [ "$n" = f ]; then case "$r" in *FORBIDDEN*) ok 1 1 x;; *) ok "$r" FORBIDDEN "$role: إشعار سيرفر مرفوض بلا servers.notify/notify.send";; esac; else case "$r" in *FORBIDDEN*) ok "$r" allowed "$role: إشعار سيرفر مسموح";; *) ok 1 1 x;; esac; fi
  r=$(asR $role "select public.admin_reward_state('$RC','approved','اختبار مصفوفة الصلاحيات الإدارية')"); if [ "$ra" = f ]; then case "$r" in *FORBIDDEN:rewards.approve*) ok 1 1 x;; *) ok "$r" FORBIDDEN "$role: اعتماد حملة مرفوض بلا rewards.approve";; esac; fi
done
# ===== المالية: محجوبة على الخادم
P3=$(V "select id from auth.users where email='p3@example.test'")
for role in $(V "select string_agg(role,' ') from public.admin_roles"); do
  fin=$(V "select 'finance.view'=any(public._admin_perms(id)) from auth.users where email='role-$role@example.test'")
  an=$(V "select 'analytics.view'=any(public._admin_perms(id)) from auth.users where email='role-$role@example.test'")
  pv=$(V "select 'players.view'=any(public._admin_perms(id)) from auth.users where email='role-$role@example.test'")
  dv=$(V "select 'dashboard.view'=any(public._admin_perms(id)) from auth.users where email='role-$role@example.test'")
  if [ "$dv" = t ]; then
    d=$(asR $role "select jsonb_typeof((public.admin_dashboard(30))->'finance')"); ok "$d" "$([ "$fin" = t ] && echo object || echo null)" "$role: إيرادات لوحة المؤشرات فقط مع finance.view"
    d=$(asR $role "select jsonb_typeof((public.admin_live_stats())->'store')"); ok "$d" "$([ "$fin" = t ] && echo object || echo null)" "$role: إيرادات اليوم (التحديث المباشر) فقط مع finance.view"
  fi
  if [ "$an" = t ]; then m=$(asR $role "select (public.admin_analytics(30))->'monetization' is not null and jsonb_typeof((public.admin_analytics(30))->'monetization')='object'"); ok "$m" "$fin" "$role: إيرادات التحليلات تظهر فقط مع finance.view (finance=$fin)"; fi
  if [ "$pv" = t ]; then
    s=$(asR $role "select bool_or(x ? 'spent') from jsonb_array_elements((public.admin_players_search('{}'::jsonb))->'rows') x"); ok "$s" "$fin" "$role: عمود الإنفاق في البحث فقط مع finance.view"
    r=$(asR $role "select (public.admin_players_search('{\"sort\":\"spent\"}'::jsonb))->>'total'"); if [ "$fin" = t ]; then case "$r" in *ERROR*) ok "$r" ok "$role: الفرز بالإنفاق متاح للمالية";; *) ok 1 1 x;; esac; else case "$r" in *FINANCE_PERMISSION_REQUIRED*) ok 1 1 x;; *) ok "$r" FINANCE_PERMISSION_REQUIRED "$role: الفرز بالإنفاق مرفوض بلا صلاحية مالية";; esac; fi
    r=$(asR $role "select (public.admin_players_search('{\"buyers\":true}'::jsonb))->>'total'"); if [ "$fin" = t ]; then ok "$r" 1 "$role: تصفية المشترين للمالية (1 مشترٍ)"; else case "$r" in *FINANCE_PERMISSION_REQUIRED*) ok 1 1 x;; *) ok "$r" FINANCE_PERMISSION_REQUIRED "$role: تصفية المشترين مرفوضة بلا صلاحية مالية";; esac; fi
    p=$(asR $role "select jsonb_typeof((public.admin_player('$P3'))->'purchases')"); ok "$p" "$([ "$fin" = t ] && echo array || echo null)" "$role: سجل مشتريات اللاعب فقط مع finance.view"
  fi
done
ok "$(V "select count(*) from pg_proc where proname in ('_admin_analytics_core','_admin_players_search_core','_admin_player_core') and (has_function_privilege('authenticated',oid,'execute') or has_function_privilege('anon',oid,'execute'))")" 0 "الدوال الأساسية (_core) غير قابلة للاستدعاء مباشرة"
echo "ADMIN-ROLES-PG16: $pass passed, $fail failed"; [ $fail = 0 ]
