// احتفاظ تحليلات اللاعب 0024: حذف تلقائي بعد 90 يومًا، تجميع مجهول، صلاحيات، تراجع
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
for(const f of ['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_server_capacity','0006_economy_guard','0007_stock_performance','0008_security_hardening','0009_trade_input_validation','0010_admin_rbac','0011_admin_ops','0012_live_content','0013_admin_business','0014_admin_fixes','0015_admin_live','0016_signup_notifications','0017_admin_account_counts','0018_admin_finance_gating','0019_flags_missions_errors','0020_capacity_175','0021_player_ux_analytics','0024_ux_analytics_retention'])await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
const as=async(u,sql,p,aal='aal2')=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false), set_config('request.jwt.claims','${JSON.stringify({sub:u,aal})}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
const mk=async(email,name)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[email,JSON.stringify({name})])).rows[0].id;
const ADM=await mk('admin@x.com','المدير');await db.query(`select public.admin_bootstrap_owner('admin@x.com')`);
// ---- بيانات: أحداث قديمة (120 و95 يومًا) وحديثة (10 أيام)
const A=await mk('a@x.com','أ'),B=await mk('b@x.com','ب');
const ins=(u,n,d)=>db.query(`insert into public.player_ux_events(user_id,sess,name,tab,device,lang,props,created_at) values($1,'s',$2,'country','mobile','ar','{}',now()-make_interval(days=>$3))`,[u,n,d]);
await ins(A,'screen_view',120);await ins(B,'screen_view',120);await ins(A,'decision',95);await ins(A,'screen_view',10);await ins(B,'goal_done',1);
// ---- الصلاحيات
for(const [who,u] of [['لاعب',A],['مدير',ADM]]){
  let r=await as(u,`select public.purge_ux_events(90) v`);ok(r.e,`${who}: لا يستطيع استدعاء دالة الحذف مباشرة`);
  r=await as(u,`select count(*) from public.player_ux_daily`);ok(r.e,`${who}: لا قراءة مباشرة للجدول المجمّع`);
  r=await as(u,`insert into public.player_ux_daily(day,name) values(current_date,'x')`);ok(r.e,`${who}: لا كتابة مباشرة للجدول المجمّع`);
}
await db.exec(`reset role; set role anon`);let e=null;try{await db.query(`select public.purge_ux_events(90)`)}catch(x){e=x.message}await db.exec('reset role');ok(e,'anon: لا يستطيع استدعاء دالة الحذف');
let r=(await db.query(`select column_name from information_schema.columns where table_name='player_ux_daily'`)).rows.map(x=>x.column_name);
ok(!r.some(c=>/^(user_id|sess|email|ip|ip_addr|token|props|server_id)$/.test(c))&&r.join()=="day,name,tab,device,lang,events,users",'الجدول المجمّع بلا أي معرف شخصي: '+r.join(','));
// ---- الحذف التلقائي
r=(await db.query(`select public.purge_ux_events(90) v`)).rows[0].v;ok(r==3,'يحذف الأحداث الأقدم من 90 يومًا فقط: '+r);
r=(await db.query(`select count(*)::int c, min(created_at)>now()-interval '91 days' f from public.player_ux_events`)).rows[0];ok(r.c==2&&r.f,'تبقى الأحداث الحديثة فقط');
r=(await db.query(`select name,events::int e,users from public.player_ux_daily order by name`)).rows;
ok(r.length==2&&r.find(x=>x.name=='screen_view').e==2&&r.find(x=>x.name=='screen_view').users==2&&r.find(x=>x.name=='decision').e==1,'التجميع قبل الحذف صحيح: '+JSON.stringify(r));
r=(await db.query(`select public.purge_ux_events(90) v`)).rows[0].v;ok(r==0,'التشغيل الثاني لا يحذف شيئًا (متكرر آمن)');
r=(await db.query(`select sum(events)::int s from public.player_ux_daily`)).rows[0].s;ok(r==3,'لا تكرار في التجميع');
r=(await db.query(`select public.purge_ux_events(5000) v`)).rows[0].v;r=(await db.query(`select count(*)::int c from public.player_ux_events`)).rows[0].c;ok(r==2,'مدة أطول من 90 تُقصّ إلى 90');
// ---- مؤشرات الإدارة تبقى تعمل
r=await as(ADM,`select public.admin_ux_metrics(30) v`);ok(!r.e,'admin_ux_metrics يعمل بعد 0024: '+(r.e||'ok'));
// ---- إعادة التطبيق والتراجع
await db.exec(fs.readFileSync('../supabase/migrations/0024_ux_analytics_retention.sql','utf8'));ok(true,'0024 متكرر آمن');
await db.exec(fs.readFileSync('../supabase/rollback/rollback_0024.sql','utf8'));
r=(await db.query(`select count(*)::int c from pg_proc where proname='purge_ux_events'`)).rows[0].c;ok(r==0,'التراجع يزيل الدالة');
r=(await db.query(`select count(*)::int c from public.player_ux_daily`)).rows[0].c;ok(r==2,'التراجع لا يحذف الإحصاءات المجمّعة');
console.log(`ux-retention: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
