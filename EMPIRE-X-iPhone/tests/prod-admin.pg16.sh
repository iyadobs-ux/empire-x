#!/usr/bin/env bash
# اختبار حزمة لوحة الإدارة الرسمية على نسخة طبق الأصل من مخطط Production (بلا أي بيانات حقيقية):
#  المخطط: baseline 0001–0004 + ترقية 0005–0009 (نفس ما طُبّق على الإنتاج) + صلاحيات الإنتاج الفعلية (tests/prod-replica.sql)
#  تحقق البصمة: الأعمدة/القيود/الفهارس/السياسات/RLS/المشغلات/الصلاحيات/الإعدادات مطابقة لبصمة Production المأخوذة بقراءة فقط.
#  البيانات: حسابات اصطناعية بنفس شكل الإنتاج (8 مسجلة، 7 مؤكدة، 6 منضمة، 2 تسجيل اليوم بتوقيت السعودية منها 1 فقط بتوقيت UTC).
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=prodadm
PK=supabase/prod/admin
P(){ PGOPTIONS='-c client_min_messages=warning' psql -X -q -v ON_ERROR_STOP=1 -d $DB "$@"; }; V(){ psql -X -qtA -d $DB -c "$1" 2>&1; }
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false), set_config('request.jwt.claims','{\"sub\":\"$1\",\"aal\":\"${3:-aal1}\",\"role\":\"authenticated\"}',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
anon(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role anon" -c "$1" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
python3 tools/build_prod_admin.py --check >/dev/null; ok $? 0 "الحزمة مولّدة من ملفات الهجرة الحالية (لا اختلاف)"

# ===== النسخة الطبق الأصل
dropdb --if-exists $DB 2>/dev/null; createdb $DB
P >/dev/null 2>&1 <<'SQL'
do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;
do $$ begin create role service_role nologin; exception when duplicate_object then null; end $$;
create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,encrypted_password text default 'X',raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',last_sign_in_at timestamptz,email_confirmed_at timestamptz,created_at timestamptz default now());
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
grant usage on schema public,auth to anon,authenticated,service_role; create publication supabase_realtime;
SQL
P -f supabase/prod/_baseline_production_0001_0004.sql >/dev/null 2>&1 && P -f supabase/prod/02_upgrade_0005_0009.sql >/dev/null 2>&1 && P -f tests/prod-replica.sql >/dev/null 2>&1
ok $? 0 "بناء نسخة مخطط Production"
FP=$(sed "s/select k||chr(9)||n||chr(9)||h line from f order by 1/select k||'='||md5(string_agg(n||':'||h, ',' order by n)) from f group by k order by k/" tests/prod-fingerprint.sql | psql -X -qtA -d $DB | paste -sd' ')
# بصمة Production (قراءة فقط، 2026-11-30): متطابقة في كل الفئات؛ الدوال متطابقة بعد تجاهل المسافات/نهايات الأسطر (CRLF) فقط
for k in con=5f906d0def374a1d22928285104c3f18 idx=52e48faead005b14845f4ced36a327ce pol=e97db74e7f83f26157c906f67e824513 rls=bf5e3a9ea57e54541e90f997e72114f3 setting=cd847add0311c30961ab7b14aea48127 tgrant=cf1c971c8e334801a29aacfd70f8cc36 trg=3106cd3cf1364142a7cf9c1b0d66b50c; do
  case " $FP " in *" $k "*) ok 1 1 x;; *) ok "$(echo " $FP " | grep -o " ${k%%=*}=[a-f0-9]*")" " $k" "بصمة ${k%%=*} مطابقة للإنتاج";; esac; done
ok "$(V "select md5(string_agg(proname||':'||md5(regexp_replace(prosrc,'\s','','g')), ' ' order by proname, pg_get_function_identity_arguments(oid))) from pg_proc where pronamespace='public'::regnamespace")" f35f7bcc771203680933752b0c608a42 "بصمة الدوال (97) مطابقة للإنتاج"

# ===== بيانات اصطناعية بشكل الإنتاج
P >/dev/null <<'SQL'
insert into public.servers(name,status,max_players) select 'S2','open',174 where (select count(*) from public.servers)<2;
insert into auth.users(email,raw_user_meta_data,email_confirmed_at,created_at)
 select 'p'||i||'@example.test', jsonb_build_object('name','لاعب '||i), case when i<=7 then now()-interval '1 day' end,
        case when i=7 then (date_trunc('day',now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh')+interval '1 minute' when i=8 then now()-interval '1 minute' else now()-make_interval(days=>10+i) end
 from generate_series(1,8) i;
SQL
SV1=$(V "select id from public.servers order by created_at limit 1"); SV2=$(V "select id from public.servers order by created_at offset 1 limit 1")
U(){ V "select id from auth.users where email='p$1@example.test'"; }
CC=(x sa eg ae kw qa om)
for i in 1 2 3 4 5 6; do s=$SV1; [ $i -gt 3 ] && s=$SV2; r=$(as $(U $i) "select public.join_server('$s','${CC[$i]}',null)"); case "$r" in *ERROR*) echo "join $i: $r";; esac; done
P -c "update public.profiles p set created_at=u.created_at from auth.users u where u.id=p.id" >/dev/null
P -c "update public.server_players set state=jsonb_build_object('res',jsonb_build_object('gold',500),'start',1), diamonds=20" >/dev/null
P -c "update public.profiles set last_seen=now() where id='$(U 1)'" >/dev/null
P -c "update public.profiles set last_seen=now()-interval '10 minutes' where id='$(U 2)'" >/dev/null
as $(U 1) "select public.send_message('pub:$SV1','مرحبا','c-seed-1',null,'$SV1')" >/dev/null
ok "$(V "select (select count(*) from auth.users)||'/'||(select count(*) from auth.users where email_confirmed_at is not null)||'/'||(select count(distinct user_id) from public.server_players)||'/'||(select count(*) from public.profiles)")" "8/7/6/8" "البيانات الاصطناعية: 8 مسجلة / 7 مؤكدة / 6 منضمة"

# ===== ١) الفحص المسبق
PF=$(psql -X -qtA -F'|' -d $DB -f $PK/10_preflight_admin.sql)
g(){ echo "$PF" | awk -F'|' -v k="$1" '$1==k{print $2}'; }
ok "$(g '0009 present (_trade_stock_core)')/$(g '0010 present (admin_members)')/$(g '0016 present (signup_notify_queue)')/$(g 'legacy is_admin accounts')" "true/false/false/0" "الفحص المسبق يطابق الإنتاج الحالي"
ok "$(g 'new today (Riyadh)')" 2 "الفحص المسبق: تسجيلات اليوم بتوقيت السعودية = 2"
ok "$(V "select count(*) from auth.users where created_at>=date_trunc('day',now() at time zone 'utc') at time zone 'utc'")" 1 "(للمقارنة: بتوقيت UTC = 1 — وهذا سبب اعتماد توقيت السعودية)"
SNAP="select md5(string_agg(x,'|')) from (select string_agg(id::text||email||coalesce(email_confirmed_at::text,''),',' order by id) x from auth.users union all select string_agg(id::text||display_name||banned::text||is_admin::text||coalesce(public_id,''),',' order by id) from public.profiles union all select string_agg(id::text||md5(state::text)||diamonds::text||state_version::text,',' order by id) from public.server_players union all select string_agg(id::text,',' order by id) from public.messages union all select string_agg(id::text||name,',' order by id) from public.servers) t"
S0=$(V "$SNAP")

# ===== ٢) الذرّية: فشل قبل الالتزام لا يغيّر شيئًا
sed 's/^commit;$/select 1\/0;\ncommit;/' $PK/11_upgrade_admin_0010_0019.sql > /tmp/broken_admin.sql
P -f /tmp/broken_admin.sql >/dev/null 2>&1; ok $? 3 "ترقية معطوبة عمدًا تفشل"
ok "$(V "select to_regclass('public.admin_members') is null and to_regprocedure('public.heartbeat(uuid,text)') is null")" t "بعد الفشل: لا تغيير جزئي في المخطط"
ok "$(V "$SNAP")" "$S0" "بعد الفشل: البيانات كما هي"

# ===== ٣) الترقية
OUT=$(P -f $PK/11_upgrade_admin_0010_0019.sql 2>&1); ok $? 0 "الترقية نجحت ${OUT:0:300}"
ok "$(echo "$OUT" | grep -c 'ADMIN UPGRADE OK')" 1 "نتيجة الترقية ADMIN UPGRADE OK"
ok "$(V "$SNAP")" "$S0" "كل الحسابات والملفات والحالات والرسائل محفوظة حرفيًا"
ok "$(V "select count(*) from public.admin_members")" 0 "لا أعضاء إدارة بعد الترقية (لا نقل لحسابات Staging)"
ok "$(V "select value::text from public.game_settings where key='econ_enforce_shares'")" 0 "الإنفاذ الاقتصادي = 0"
P -f $PK/11_upgrade_admin_0010_0019.sql >/dev/null 2>&1; ok $? 0 "إعادة تشغيل الترقية آمنة"
ok "$(V "$SNAP")" "$S0" "البيانات كما هي بعد التكرار"

# ===== ٤) الأمان قبل تعيين المالك
P1=$(U 1); P3=$(U 3)
r=$(as $P1 "select public.admin_live_stats()" aal2); case "$r" in *ERROR*) ok 1 1 x;; *) ok "$r" ERROR "لاعب عادي (حتى مع MFA) مرفوض من admin_live_stats";; esac
r=$(as $P1 "select public.admin_dashboard(30)" aal2); case "$r" in *ERROR*) ok 1 1 x;; *) ok "$r" ERROR "لاعب عادي مرفوض من admin_dashboard";; esac
r=$(anon "select public.admin_session()"); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" "permission denied" "الزائر مرفوض من admin_session";; esac
r=$(anon "select public.admin_live_stats()"); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" "permission denied" "الزائر مرفوض من admin_live_stats";; esac
r=$(as $P1 "select public.admin_bootstrap_owner('p1@example.test')"); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" "permission denied" "لاعب لا يستطيع تعيين نفسه مالكًا";; esac
r=$(as $P1 "select public._account_counts()"); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" "permission denied" "_account_counts داخلية";; esac
ok "$(as $P1 "select count(*) from public.admin_live_signals" aal2)" 0 "لاعب لا يرى إشارات Realtime الإدارية (RLS)"
r=$(anon "select count(*) from public.admin_live_signals"); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" "permission denied" "الزائر لا يقرأ الإشارات";; esac
r=$(as $P1 "update public.profiles set is_admin=true where id=auth.uid()"); case "$r" in *"permission denied"*|"UPDATE 0") ok 1 1 x;; *) ok "$r" "denied" "لاعب لا يرفع نفسه إلى is_admin";; esac
r=$(as $P1 "truncate public.messages"); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" "permission denied" "TRUNCATE مسحوبة من المسجّلين";; esac
r=$(anon "truncate public.reports"); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" "permission denied" "TRUNCATE مسحوبة من الزوار";; esac
for t in admin_members admin_audit tickets player_activity notifications reward_codes store_promos; do
  r=$(as $P1 "select count(*) from public.$t" aal2); case "$r" in *"permission denied"*|0) ok 1 1 x;; *) ok "$r" "denied/0" "جدول $t غير مقروء مباشرة للاعب";; esac; done
ok "$(V "select count(*) from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and has_function_privilege('anon',p.oid,'execute') and proname<>'game_status'")" 0 "لا دالة قابلة للتنفيذ للزوار (سوى game_status)"
ok "$(V "select count(*) from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity")" 0 "كل الجداول (القديمة والجديدة) عليها RLS"
ok "$(V "select count(*) from pg_proc p where pronamespace='public'::regnamespace and proname like 'admin\_%' and provolatile<>'v' and proname not in ('admin_has','admin_guard')")" 0 "كل الدوال الإدارية VOLATILE (لا فشل قراءة فقط عبر PostgREST)"

# ===== ٥) توافق واجهة اللعبة الحالية في الإنتاج (a7d139d) مع القاعدة المرقّاة
ok "$(as $P3 "select (public.heartbeat())->>'ok'")" true "heartbeat() القديمة بلا معاملات تعمل"
ok "$(V "select public._online_count(null)")" 2 "اللاعب يظهر متصلًا بعد heartbeat (2 = p1 + p3)"
V0=$(V "select state_version from public.server_players where user_id='$P3'")
r=$(as $P3 "select (public.save_state('$SV1',(select state from public.server_players where user_id=auth.uid()),$V0,0))->>'rejected'"); ok "${r:-null}" "null" "save_state للواجهة الحالية يعمل (غير مرفوض)"
ok "$(V "select count(*) from public.player_activity where user_id='$P3'")" 1 "تتبع النشاط يسجّل الحفظ (يوم سعودي)"
r=$(as $P3 "select count(*) from public.list_servers()"); ok "$r" 2 "list_servers للواجهة الحالية"

r=$(as $P3 "select public.send_message('pub:$SV1','اختبار','c-test-1',null,'$SV1') is not null"); ok "$r" t "الدردشة تعمل"
r=$(as $(U 7) "select (public.join_server('$SV2','jo',null)) is not null"); ok "$r" t "انضمام لاعب جديد يعمل"

# ===== ٦) تعيين المالك + MFA + العدادات الفعلية
r=$(V "select (public.admin_bootstrap_owner('p8@example.test'))->>'ok'"); ok "$r" true "تعيين المالك الأول (SQL Editor فقط)"
O=$(U 8)
r=$(V "select public.admin_bootstrap_owner('p2@example.test')"); case "$r" in *OWNER_EXISTS*) ok 1 1 x;; *) ok "$r" OWNER_EXISTS "لا يمكن تعيين مالك ثانٍ";; esac
r=$(as $O "select public.admin_live_stats()" aal1); case "$r" in *ERROR*) ok 1 1 x;; *) ok "$r" "ERROR(mfa)" "المالك بدون MFA (aal1) مرفوض";; esac
L=$(as $O "select public.admin_live_stats()::text" aal2)
j(){ echo "$L" | python3 -c "import json,sys;d=json.load(sys.stdin);print(eval('d'+sys.argv[1]))" "$1" 2>/dev/null; }
ok "$(j "['accounts']['total']")/$(j "['accounts']['confirmed']")/$(j "['accounts']['joined']")/$(j "['online']")/$(j "['accounts']['new_today']")" "8/7/7/2/2" "العدادات: مسجلة 8 / مؤكدة 7 / منضمة 7 / متصلة 2 / اليوم 2"
ok "$(j "['accounts']['unconfirmed']")/$(j "['accounts']['not_joined']")/$(j "['tz']")" "1/1/Asia/Riyadh" "غير مؤكدة 1 / غير منضمة 1 / توقيت السعودية"
ok "$(as $O "select count(*) from public.admin_live_signals" aal2)" 9 "المالك (MFA) يقرأ إشارات Realtime"
ok "$(V "select has_table_privilege('authenticated','public.admin_live_signals','select')")" t "صلاحية SELECT لازمة لـRealtime موجودة رغم اختلاف صلاحيات الإنتاج الافتراضية"
ok "$(V "select count(*) from pg_publication_tables where pubname='supabase_realtime' and tablename='admin_live_signals'")" 1 "جدول الإشارات ضمن Realtime"
D=$(as $O "select (public.admin_dashboard(30))->'accounts'->>'new_today'" aal2); ok "$D" 2 "admin_dashboard: تسجيلات اليوم بتوقيت السعودية"
# كل دوال القراءة التي تستدعيها الواجهة (المعاملات كلها اختيارية) تعمل للمالك
FAILS=$(psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$O',false), set_config('request.jwt.claims','{\"sub\":\"$O\",\"aal\":\"aal2\"}',false)" -c "
do \$\$ declare f record; bad text:=''; n int:=0; begin
 for f in select p.proname from pg_proc p where pronamespace='public'::regnamespace and pronargs=pronargdefaults and proname in ('admin_session','admin_live_stats','admin_dashboard','admin_servers','admin_tickets','admin_team','admin_store','admin_rewards','admin_players_search','admin_notifications','admin_name_maps','admin_missions','admin_game_state','admin_finance','admin_events','admin_economy','admin_countries','admin_audit_list','admin_analytics','admin_access_list','admin_errors','admin_reports','admin_settings','admin_stats') loop
  n:=n+1; begin execute format('select public.%I()', f.proname); exception when others then bad:=bad||f.proname||':'||sqlerrm||'; '; end; end loop;
 raise notice 'N=% BAD=%', n, bad; end \$\$;" 2>&1 | grep -o 'N=.*')
ok "$FAILS" "N=23 BAD=" "كل صفحات اللوحة (23 دالة قراءة بلا معاملات) تعمل للمالك"
ok "$(as $O "select jsonb_typeof(public.admin_players_search('{}'::jsonb))" aal2)" object "صفحة اللاعبين (admin_players_search) تعمل للمالك"
ok "$(V "select count(*) from public.admin_audit where action='team.bootstrap_owner'")" 1 "تعيين المالك مسجّل في سجل التدقيق"

# ===== ٦ب) الصيانة وإغلاق التسجيل مطبّقان على الخادم
U9=$(V "insert into auth.users(email,email_confirmed_at) values('gate@example.test',now()) returning id" | head -1)
P -c "update public.game_flags set value='false' where key='registration_open'" >/dev/null
r=$(psql -X -qtA -d $DB -c "insert into auth.users(email) values('closed@example.test')" 2>&1); case "$r" in *REGISTRATION_CLOSED*) ok 1 1 x;; *) ok "$r" REGISTRATION_CLOSED "إغلاق التسجيل يمنع إنشاء حسابات جديدة (البريد وGoogle) على الخادم";; esac
r=$(as $P3 "select (public.load_state('$SV1'))->>'version' is not null"); ok "$r" t "إغلاق التسجيل لا يمنع دخول اللاعبين الحاليين"
r=$(as $U9 "select public.join_server('$SV1','om',null)"); case "$r" in *REGISTRATION_CLOSED*) ok 1 1 x;; *) ok "$r" REGISTRATION_CLOSED "إغلاق التسجيل يمنع الانضمام الجديد على الخادم";; esac
V0=$(V "select state_version from public.server_players where user_id='$P3'")
r=$(as $P3 "select (public.save_state('$SV1',(select state from public.server_players where user_id=auth.uid()),$V0,0))->>'rejected'"); ok "${r:-null}" "null" "إغلاق التسجيل لا يمس حفظ اللاعبين الحاليين"
P -c "update public.game_flags set value='true' where key='registration_open'; update public.game_flags set value='true' where key='maintenance_mode'" >/dev/null
r=$(as $U9 "select public.join_server('$SV1','om',null)"); case "$r" in *MAINTENANCE*) ok 1 1 x;; *) ok "$r" MAINTENANCE "وضع الصيانة يمنع الانضمام الجديد";; esac
r=$(as $P3 "select public.load_state('$SV1')"); case "$r" in *MAINTENANCE*) ok 1 1 x;; *) ok "$r" MAINTENANCE "وضع الصيانة يمنع دخول اللعبة لغير فريق الإدارة";; esac
V0=$(V "select state_version from public.server_players where user_id='$P3'")
r=$(as $P3 "select (public.save_state('$SV1',(select state from public.server_players where user_id=auth.uid()),$V0,0))->>'rejected'"); ok "${r:-null}" "null" "وضع الصيانة لا يمنع حفظ من كان داخل اللعبة (لا ضياع تقدم)"
r=$(psql -X -qtA -d $DB -c "insert into auth.users(email) values('maint-signup@example.test') returning 1" 2>&1 | head -1); ok "$r" 1 "وضع الصيانة وحده لا يمنع إنشاء حساب (فقط الدخول)"
P -c "update public.game_flags set value='false' where key='maintenance_mode'" >/dev/null
r=$(as $U9 "select (public.join_server('$SV1','om',null)) is not null"); ok "$r" t "بعد إعادة الفتح: الانضمام يعمل"
ok "$(as $P3 "select (public.load_state('$SV1'))->>'version' is not null")" t "بعد إنهاء الصيانة: الدخول يعمل"
P -c "delete from public.server_players where user_id='$U9'; delete from public.profiles where id in ('$U9',(select id from auth.users where email='maint-signup@example.test')); delete from auth.users where id='$U9' or email='maint-signup@example.test'" >/dev/null
# المهام اليومية بتوقيت السعودية + منع الاستلام المزدوج يوم الانتقال
MID=$(V "insert into public.missions(name_ar,category,conditions,reward,repeat,starts_at,state) values('مهمة يومية','daily','[]','{\"gold\":10}','daily','2026-11-01'::timestamptz,'published') returning id" | head -1)
ok "$(V "select public._mission_period(m,'2026-12-01 01:00+03') from public.missions m where id='$MID'")" "2026-12-01" "مفتاح المهمة اليومية بتوقيت السعودية (01:00 الرياض = يوم 1 ديسمبر، وليس 30 نوفمبر UTC)"
ok "$(V "select public._mission_period_start(m,'2026-12-01 01:00+03') at time zone 'Asia/Riyadh' from public.missions m where id='$MID'")" "2026-12-01 00:00:00" "بداية اليوم = منتصف الليل بتوقيت السعودية"
P -c "insert into public.mission_claims(mission_id,user_id,server_id,period,claimed_at) values('$MID','$P3','$SV1','legacy-utc-key',now())" >/dev/null
r=$(psql -X -qtA -d $DB -c "insert into public.mission_claims(mission_id,user_id,server_id,period) values('$MID','$P3','$SV1',to_char(now() at time zone 'Asia/Riyadh','YYYY-MM-DD'))" 2>&1); case "$r" in *ALREADY_CLAIMED*) ok 1 1 x;; *) ok "$r" ALREADY_CLAIMED "لا استلام مزدوج لمهمة يومية في اليوم السعودي نفسه (يوم الانتقال)";; esac
P -c "delete from public.mission_claims where mission_id='$MID'; delete from public.missions where id='$MID'" >/dev/null
# سجل الأخطاء المفصّل
P -c "insert into public.error_log(user_id,message,context) values('$P3','PANEL: timeout','{\"src\":\"client\",\"build\":\"b123\",\"ua\":\"Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 Chrome/131.0 Mobile Safari/537.36\",\"online\":true}')" >/dev/null
E=$(as $O "select (public.admin_errors(null,1))->0" aal2)
ok "$(echo "$E" | python3 -c "import json,sys;d=json.load(sys.stdin);print(d['severity'],d['build'],d['client']['device'],d['client']['os'],d['client']['browser'],'ua' in json.dumps(d).lower() and 'Mozilla' in json.dumps(d))")" "critical b123 mobile Android Chrome False" "سجل الأخطاء: الخطورة والإصدار والجهاز والنظام والمتصفح، بلا نص user-agent الخام"

# ===== ٧) التحديث الفوري (إشارات)
ver(){ V "select ver from public.admin_live_signals where topic='players'"; }; old(){ P -c "update public.admin_live_signals set at=now()-interval '1 minute'" >/dev/null; }
old; a=$(ver); P -c "insert into auth.users(email,raw_user_meta_data) values('p9@example.test','{\"name\":\"جديد\"}')" >/dev/null; b=$(ver); ok "$([ "$b" -gt "$a" ] && echo y)" y "تسجيل جديد ← إشارة فورية"
old; a=$(ver); P -c "update auth.users set email_confirmed_at=now() where email='p9@example.test'" >/dev/null; b=$(ver); ok "$([ "$b" -gt "$a" ] && echo y)" y "تأكيد البريد ← إشارة فورية (مشغّل 0017)"
old; a=$(ver); as $(U 4) "select public.heartbeat()" >/dev/null; b=$(ver); ok "$([ "$b" -gt "$a" ] && echo y)" y "اتصال لاعب ← إشارة فورية"
old; a=$(ver); P -c "update auth.users set last_sign_in_at=now() where email='p9@example.test'" >/dev/null; b=$(ver); ok "$b" "$a" "تسجيل الدخول (بلا تغيير تأكيد) لا يرسل إشارة زائدة"
# المشغّل لا يُفشل المصادقة أبدًا حتى لو تعطّلت الإشارات
P -c "alter table public.admin_live_signals rename to admin_live_signals_x" >/dev/null
P -c "update auth.users set email_confirmed_at=null where email='p9@example.test'" >/dev/null 2>&1; ok $? 0 "تعطل جدول الإشارات لا يُفشل تحديث auth.users"
P -c "alter table public.admin_live_signals_x rename to admin_live_signals" >/dev/null
L=$(as $O "select public.admin_live_stats()::text" aal2); ok "$(j "['accounts']['total']")/$(j "['accounts']['confirmed']")" "9/7" "العدادات تتبع التغييرات فورًا (9 مسجلة، 7 مؤكدة)"

# ===== ٨) التحقق بعد النشر (قراءة فقط)
VO=$(psql -X -qtA -F'|' -d $DB -f $PK/13_verify_admin.sql 2>&1)
ok "$(echo "$VO" | grep -c '|FAIL')" 0 "سكربت التحقق: لا فشل $(echo "$VO" | grep '|FAIL' | head -3 | tr '\n' ' ')"
ok "$(echo "$VO" | grep -c '|PASS')" "$(echo "$VO" | grep -c '|')" "سكربت التحقق: كل البنود PASS"

# ===== ٩) التراجع الكامل ثم إعادة الترقية
S1=$(V "$SNAP"); AU=$(V "select count(*) from public.admin_audit")
OUT=$(P -f $PK/14_rollback_admin.sql 2>&1); ok $? 0 "التراجع نجح ${OUT:0:200}"
ok "$(V "$SNAP")" "$S1" "التراجع لا يحذف أو يعدّل أي بيانات لاعبين"
ok "$(V "select count(*) from public.admin_audit")" "$AU" "سجل التدقيق محفوظ بعد التراجع"
ok "$(V "select count(*) from pg_trigger where tgname in ('live_bump','track_activity','admin_live_auth_confirm','join_gate')")" 0 "كل المشغّلات الجديدة أُزيلت (بما فيها مشغّل auth.users)"
ok "$(as $P3 "select (public.heartbeat())->>'ok'")" true "بعد التراجع: heartbeat() للواجهة الحالية تعمل"
V0=$(V "select state_version from public.server_players where user_id='$P3'")
r=$(as $P3 "select (public.save_state('$SV1',(select state from public.server_players where user_id=auth.uid()),$V0,0))->>'rejected'"); ok "${r:-null}" "null" "بعد التراجع: الحفظ يعمل (غير مرفوض)"
r=$(as $O "select public.admin_live_stats()" aal2); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" "permission denied" "بعد التراجع: اللوحة الجديدة متوقفة";; esac
ok "$(V "select count(*) from auth.users")" 9 "بعد التراجع: كل الحسابات باقية"
P -f $PK/11_upgrade_admin_0010_0019.sql >/dev/null 2>&1; r=$?
ok $r 0 "إعادة الترقية بعد التراجع"
ok "$(as $O "select (public.admin_live_stats())->'accounts'->>'total'" aal2)" 9 "بعد إعادة الترقية: المالك والعدادات تعمل"
echo "PROD-ADMIN-PG16: $pass passed, $fail failed"; [ $fail = 0 ]
