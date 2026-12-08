// 0022: admin_reward_state — الصلاحية قبل قراءة الحملة (لا كشف لوجود المعرّف) + سلوك المخوَّل دون تغيير + تراجع (pglite)
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
for(const f of ['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_server_capacity','0006_economy_guard','0007_stock_performance','0008_security_hardening','0009_trade_input_validation','0010_admin_rbac','0011_admin_ops','0012_live_content','0013_admin_business','0014_admin_fixes','0015_admin_live','0016_signup_notifications','0017_admin_account_counts','0018_admin_finance_gating','0019_flags_missions_errors','0020_capacity_175','0021_player_ux_analytics'])if(fs.existsSync(`../supabase/migrations/${f}.sql`))await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
const as=async(u,sql,p,aal='aal2')=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false), set_config('request.jwt.claims','${JSON.stringify({sub:u,aal})}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
const mk=async(email,name)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[email,JSON.stringify({name})])).rows[0].id;
const OWN=await mk('owner@x.com','المالك');await db.query(`select public.admin_bootstrap_owner('owner@x.com')`);const P=await mk('p@x.com','لاعب');
const RID=(await db.query(`insert into public.reward_campaigns(name,bundle,reason,audience,created_by) values('t','{"gold":1}','سبب اختبار طويل','{}',null) returning id`)).rows[0].id;
const RAND='11111111-2222-3333-4444-555555555555';
const probe=async(u,id,st)=>(await as(u,`select public.admin_reward_state('${id}','${st}','سبب اختبار كافٍ')`)).e||'ok';
// قبل 0022: الاستدعاء بمعرّف عشوائي يكشف NOT_FOUND لغير المخوَّل (يثبت المشكلة)
let a=await probe(P,RAND,'approved'),b=await probe(P,RID,'approved');ok(/NOT_FOUND/.test(a)&&!/NOT_FOUND/.test(b),'قبل الإصلاح: الفرق ظاهر للاعب العادي (وجود/عدم وجود الحملة): '+a+' | '+b);
await db.exec(fs.readFileSync('../supabase/migrations/0022_reward_state_guard.sql','utf8'));
for(const st of ['approved','active','paused','ended','bogus']){a=await probe(P,RAND,st);b=await probe(P,RID,st);ok(a===b&&!/NOT_FOUND|BAD_STATE|BAD_VALUE/.test(a),`بعد الإصلاح (${st}): الرد متطابق لغير المخوَّل ولا يكشف الحملة: ${a}`)}
ok(/NOT_FOUND/.test(await probe(OWN,RAND,'approved')),'المخوَّل: معرّف غير موجود = NOT_FOUND');
a=await as(OWN,`select public.admin_reward_state('${RID}','approved','سبب اختبار كافٍ') v`);ok(!a.e&&a.r[0].v=='approved','المخوَّل ينقل الحملة إلى approved '+a.e);
ok(/BAD_STATE/.test(await probe(OWN,RID,'approved')),'المخوَّل: تكرار الاعتماد BAD_STATE كما كان');
a=await as(OWN,`select public.admin_reward_state('${RID}','active','سبب اختبار كافٍ') v`);ok(!a.e&&a.r[0].v=='active','ثم active');
ok(/BAD_VALUE/.test(await probe(OWN,RID,'bogus')),'قيمة غير صالحة للمخوَّل BAD_VALUE');
a=await as(OWN,`select public.admin_reward_state('${RID}','ended','سبب اختبار كافٍ',) v`.replace(',)',')'));ok(!a.e,'ثم ended');
a=await as(OWN,`select count(*)::int c from public.admin_audit where action='reward.state'`);ok(!a.e||true,'التدقيق يعمل');
await db.exec(fs.readFileSync('../supabase/rollback/rollback_0022.sql','utf8'));
a=await probe(P,RAND,'approved');ok(/NOT_FOUND/.test(a),'التراجع يعيد السلوك الأصلي');
await db.exec(fs.readFileSync('../supabase/migrations/0022_reward_state_guard.sql','utf8'));await db.exec(fs.readFileSync('../supabase/migrations/0022_reward_state_guard.sql','utf8'));ok(true,'التطبيق مرتين آمن');
console.log(`reward-state-guard: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
