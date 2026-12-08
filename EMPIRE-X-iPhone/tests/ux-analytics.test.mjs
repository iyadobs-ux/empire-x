// تحليلات تجربة اللاعب 0021 (Postgres حقيقي عبر pglite): كتابة آمنة، قائمة بيضاء، معدل محدود، عزل، مؤشرات الإدارة، تراجع
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
for(const f of ['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_server_capacity','0006_economy_guard','0007_stock_performance','0008_security_hardening','0009_trade_input_validation','0010_admin_rbac','0011_admin_ops','0012_live_content','0013_admin_business','0014_admin_fixes','0015_admin_live','0016_signup_notifications','0017_admin_account_counts','0018_admin_finance_gating','0019_flags_missions_errors','0020_capacity_175','0021_player_ux_analytics'])await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
const as=async(u,sql,p,aal='aal2')=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false), set_config('request.jwt.claims','${JSON.stringify({sub:u,aal})}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
const mk=async(email,name)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[email,JSON.stringify({name})])).rows[0].id;
const ADM=await mk('admin@x.com','المدير');await db.query(`select public.admin_bootstrap_owner('admin@x.com')`);
const A=await mk('a@x.com','أ'),B=await mk('b@x.com','ب');
const ev=(n,p,t)=>({n,p:p||{},t:t||Date.now(),tab:'country'});
// ---- الكتابة
let r=await as(A,`select public.log_ux_events($1::jsonb,'s1',$2::jsonb) v`,[JSON.stringify([ev('session_start'),ev('tutorial_step',{i:1}),ev('tutorial_complete'),ev('goal_done',{sec:240}),ev('decision',{id:'x'}),ev('advisor_click',{id:'a'}),ev('hack_me'),ev('Bad-Name')]),JSON.stringify({lang:'en',device:'mobile'})]);
ok(!r.e&&r.r[0].v==6,'6 أحداث مقبولة والبقية (خارج القائمة البيضاء) مرفوضة: '+(r.e||r.r[0].v));
r=await db.query(`select count(*)::int c from public.player_ux_events where name in ('hack_me','Bad-Name')`);ok(r.rows[0].c==0,'لا أسماء خارج القائمة');
r=await as(A,`select public.log_ux_events($1::jsonb,'s1') v`,[JSON.stringify([ev('screen_view',{big:'x'.repeat(600)})])]);ok(r.r[0].v==1,'الحدث ذو الخصائص الكبيرة يُسجَّل');
r=await db.query(`select props from public.player_ux_events where name='screen_view'`);ok(JSON.stringify(r.rows[0].props)=='{}','خصائص >500 حرف تُفرَّغ');
r=await as(A,`select public.log_ux_events('{"a":1}'::jsonb,'s1') v`);ok(!r.e&&r.r[0].v==0,'مدخل غير مصفوفة لا يكتب');
r=await as(A,`select public.log_ux_events($1::jsonb,'s1') v`,[JSON.stringify(Array.from({length:80},()=>ev('screen_view')))]);ok(r.r[0].v==50,'حد 50 حدثًا للدفعة');
for(let i=0;i<6;i++)await as(A,`select public.log_ux_events($1::jsonb,'s1')`,[JSON.stringify(Array.from({length:50},()=>ev('screen_view')))]);
r=await as(A,`select public.log_ux_events($1::jsonb,'s1') v`,[JSON.stringify([ev('screen_view')])]);ok(r.r[0].v==0,'تجاوز 300/دقيقة يُرفض بصمت');
r=await as(B,`select public.log_ux_events($1::jsonb,'s2',$2::jsonb) v`,[JSON.stringify([ev('session_start'),ev('tutorial_step'),ev('tutorial_skip')]),JSON.stringify({lang:'ar',device:'desktop'})]);ok(r.r[0].v==3,'لاعب آخر غير متأثر بحد الأول');
// ---- العزل والصلاحيات
r=await as(A,`select * from public.player_ux_events`);ok(r.e&&/permission/.test(r.e),'اللاعب لا يقرأ الجدول مباشرة');
r=await as(A,`insert into public.player_ux_events(user_id,sess,name) values('${A}','x','decision')`);ok(r.e&&/permission/.test(r.e),'اللاعب لا يكتب مباشرة');
r=await as(A,`select public.admin_ux_metrics(30)`);ok(!!r.e,'اللاعب العادي لا يرى المؤشرات: '+r.e);
r=await as(ADM,`select public.admin_ux_metrics(30)`,[],'aal1');ok(r.e&&/MFA_REQUIRED/.test(r.e),'الإدارة بلا MFA ترفض: '+r.e);
await db.exec(`reset role; set role anon`);let ra=await db.query(`select public.log_ux_events('[]'::jsonb)`).then(()=>({}),e=>({e:e.message}));await db.exec('reset role');ok(ra.e&&/permission/.test(ra.e),'الزائر غير المسجل لا يكتب');
// ---- المؤشرات
r=await as(ADM,`select public.admin_ux_metrics(30) m`);ok(!r.e,'الإدارة تقرأ المؤشرات '+r.e);const M=(r.r&&r.r[0].m)||{tutorial:{},first_goal:{},advisor:{},lang:{},device:{},retention:{}};
ok(M.players_tracked==2,'لاعبان متتبَّعان: '+M.players_tracked);
ok(M.tutorial.started==2&&M.tutorial.completed==1&&M.tutorial.skipped==1&&M.tutorial.completion_pct==50,'الجولة: بدأ 2، أكمل 1، تخطّى 1 = 50%: '+JSON.stringify(M.tutorial));
ok(M.first_goal.done_players==1&&M.first_goal.median_sec==240,'أول هدف: 1 لاعب، الوسيط 240 ث');
ok(M.first_decision&&M.first_decision.players==1,'أول قرار: لاعب واحد');
ok(M.advisor.clicks==1&&M.advisor.players==1&&M.advisor.players_pct==50,'المستشار: نقرة، لاعب، 50%');
ok(M.lang.en==1&&M.lang.ar==1&&M.device.mobile==1&&M.device.desktop==1,'اللغة والجهاز');
ok(M.retention.cohort==2&&M.retention.d1_pct===null,'D1 لا يُحسب قبل مرور يوم (لا نسبة مضللة)');
ok(Array.isArray(M.leave_points),'نقاط المغادرة مصفوفة');
// ---- محاكاة D1/D7/D30: لاعب بدأ قبل 8 أيام وعاد يوم 1 و7
const C=await mk('c@x.com','ج');
for(const d of [8,7,1])await db.exec(`insert into public.player_ux_events(user_id,sess,name,created_at) values('${C}','c${d}','session_start',now()-interval '${d} days')`);
r=await as(ADM,`select public.admin_ux_metrics(30) m`);if(r.e)console.log("ERR",r.e);const M2=r.r[0].m;
ok(M2.retention.d1_pct!==null&&M2.retention.d7_pct!==null&&M2.retention.d30_pct===null,'D1/D7 تُحسب لمن مرّ عليهم، D30 لا: '+JSON.stringify(M2.retention));
// ---- لا مساس بالجداول القائمة + التراجع
const pc=(await db.query(`select count(*)::int c from public.profiles`)).rows[0].c;
await db.exec(fs.readFileSync('../supabase/rollback/rollback_0021.sql','utf8'));
ok((await db.query(`select to_regclass('public.player_ux_events') t`)).rows[0].t===null,'التراجع يحذف الجدول');
ok((await db.query(`select count(*)::int c from public.profiles`)).rows[0].c==pc,'التراجع لا يمس اللاعبين');
await db.exec(fs.readFileSync('../supabase/migrations/0021_player_ux_analytics.sql','utf8'));ok(true,'إعادة التطبيق بعد التراجع تنجح');
await db.exec(fs.readFileSync('../supabase/migrations/0021_player_ux_analytics.sql','utf8'));ok(true,'التطبيق مرتين آمن');
console.log(`ux-analytics: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
