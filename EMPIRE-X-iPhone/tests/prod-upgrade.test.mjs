// محاكاة قاعدة Production الحالية (مخطط main = 0001–0004 مع لاعبين وبيانات) ثم: فحص مسبق، ترقية ذرّية، تكرار، توافق الواجهة القديمة والجديدة، تراجع، إعادة ترقية
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const P='../supabase/prod/',MAIN=fs.readFileSync(P+'_baseline_production_0001_0004.sql','utf8');
const PRE=fs.readFileSync(P+'01_preflight.sql','utf8'),UP=fs.readFileSync(P+'02_upgrade_0005_0009.sql','utf8'),RB=fs.readFileSync(P+'03_rollback_to_0004.sql','utf8');
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
await db.exec(MAIN);ok(true,'مخطط الإنتاج الحالي (main) مطبّق');
const as=async(u,sql,p)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
const mk=async e=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,'{"name":"لاعب"}') returning id`,[e])).rows[0].id;
// لاعبون حقيقيون بالواجهة القديمة: انضمام، حفظ (بأسهم محلية قديمة)، دردشة
const SV=(await db.query(`select id from public.servers order by created_at limit 1`)).rows[0].id;
const users=[];for(let i=0;i<6;i++){const u=await mk(`p${i}@x.com`);users.push(u);const cc=['sa','eg','ae','kw','qa','om'][i];
 let r=await as(u,`select public.join_server('${SV}','${cc}')`);if(r.e)console.log(r.e);
 r=await as(u,`select public.save_state('${SV}',$1::jsonb,0,0)`,[JSON.stringify({start:Date.now(),last:Date.now(),res:{gold:500+i,food:900},sh:i%2?{jp:3+i}:{},shc:i%2?{jp:400}:{},lv:{wh:2},st2:{dia:20}})]);if(r.e)console.log('save',r.e)}
await db.exec(`update public.server_players set state=jsonb_set(state,'{res,gold}','25000')`);
await as(users[0],`select public.send_message('pub:${SV}','مرحبا')`).catch(()=>0);
const snap=async()=>({u:(await db.query(`select count(*)::int c from auth.users`)).rows[0].c,p:(await db.query(`select count(*)::int c from public.profiles`)).rows[0].c,sp:(await db.query(`select count(*)::int c from public.server_players`)).rows[0].c,
 st:(await db.query(`select string_agg(md5(state::text),',' order by id) h from public.server_players`)).rows[0].h,msg:(await db.query(`select count(*)::int c from public.messages`)).rows[0].c});
const S0=await snap();ok(S0.sp==6&&S0.u==6,'بيانات تجريبية: 6 لاعبين');
// ١) الفحص المسبق
const pf=(await db.query(PRE)).rows;const g=k=>pf.find(x=>x.k==k)?.v;
ok(g('0004 (save_state rejected)')=='true'&&g('0005 (capacity check 1..174)')=='false'&&g('0006 (econ_ledger)')=='false','الفحص المسبق يكتشف: 0004 موجودة و0005+ غائبة');
// ٢) ذرّية: فشل في المنتصف لا يغيّر شيئًا
const broken=UP.replace('-- ===== تحقق نهائي','select 1/0;\n-- ===== تحقق نهائي');let e=null;try{await db.exec(broken)}catch(x){e=x.message}await db.exec('rollback').catch(()=>0);
ok(e&&/division/.test(e)&&(await db.query(`select to_regclass('public.econ_ledger') r`)).rows[0].r==null,'فشل أثناء الترقية: لا تغيير جزئي (المعاملة أُلغيت)');
ok(JSON.stringify(await snap())==JSON.stringify(S0),'البيانات كما هي بعد الفشل');
// ٣) الترقية
let out;try{out=await db.exec(UP);e=null}catch(x){e=x.message}ok(!e,'الترقية نجحت '+(e||''));
const res=out&&out.at(-1).rows[0];ok(res&&res.result=='UPGRADE OK'&&res.players==6,'نتيجة الترقية: '+JSON.stringify(res));
ok(JSON.stringify(await snap())==JSON.stringify(S0),'كل الحسابات والحالات والرسائل محفوظة حرفيًا');
ok(String((await db.query(`select value from public.game_settings where key='econ_enforce_shares'`)).rows[0].value)=='0','الإنفاذ = 0');
// ٤) تكرار الترقية
try{await db.exec(UP);e=null}catch(x){e=x.message}ok(!e&&JSON.stringify(await snap())==JSON.stringify(S0),'إعادة تشغيل الترقية آمنة '+(e||''));
// ٥) الواجهة الجديدة تعمل مع الحسابات القديمة
const A=users[1];let r=await as(A,`select public.load_state('${SV}') s`);ok(!r.e&&r.r[0].s.state.res.gold==25000,'load_state لحساب قديم');
const sym=(await db.query(`select sym from public.stock_catalog where kind='foreign' order by sym limit 1`)).rows[0].sym;
r=await as(A,`select public.quote_stock('${SV}','${sym}',2,'buy') q`);ok(!r.e&&r.r[0].q.price>0,'عرض سعر');
r=await as(A,`select public.trade_stock('${SV}','op-prod-0001','${sym}',2,'buy',null,null) t`);ok(!r.e&&r.r[0].t,'شراء عبر الخادم لحساب قديم '+(r.e||''));
r=await as(A,`select public.trade_stock('${SV}','op-prod-0001','${sym}',2,'buy',null,null) t`);ok(!r.e&&r.r[0].t.duplicate===true,'منع التكرار');
const v=(await db.query(`select state_version v,state from public.server_players where user_id='${A}'`)).rows[0];
r=await as(A,`select public.save_state('${SV}',$1::jsonb,${v.v},0) s`,[JSON.stringify(v.state)]);ok(!r.e&&!r.r[0].s.rejected,'حفظ بعد التداول '+(r.e||JSON.stringify(r.r&&r.r[0].s)));
// ٦) الواجهة القديمة (main) ما زالت تعمل مع القاعدة المرقّاة (لأن الإنتاج سيبقى بالواجهة القديمة لدقائق بين الترقية والنشر)
const oldRpcs=['claim_gift','get_roster','join_server','list_servers','load_state','log_error','my_profile','pending_gifts','save_state','set_display_name','taken_countries'];
const ex=(await db.query(`select proname from pg_proc where pronamespace='public'::regnamespace and has_function_privilege('authenticated',oid,'execute')`)).rows.map(x=>x.proname);
ok(oldRpcs.every(n=>ex.includes(n)),'كل دوال الواجهة القديمة متاحة: '+oldRpcs.filter(n=>!ex.includes(n)));
const B=users[2];const vb=(await db.query(`select state_version v,state from public.server_players where user_id='${B}'`)).rows[0];
r=await as(B,`select public.save_state('${SV}',$1::jsonb,${vb.v},0) s`,[JSON.stringify({...vb.state,res:{...vb.state.res,gold:vb.state.res.gold+100}})]);ok(!r.e&&!r.r[0].s.rejected,'حفظ بالواجهة القديمة بعد الترقية');
r=await as(B,`select public.list_servers() l`);ok(!r.e,'list_servers للواجهة القديمة '+(r.e||''));
// ٧) التراجع
const S1=await snap();const L1=(await db.query(`select count(*)::int c from public.econ_ledger`)).rows[0].c;
try{out=await db.exec(RB);e=null}catch(x){e=x.message}ok(!e,'التراجع نجح '+(e||'').slice(0,200));
ok(JSON.stringify(await snap())==JSON.stringify(S1)&&(await db.query(`select count(*)::int c from public.econ_ledger`)).rows[0].c==L1,'التراجع لا يحذف أي بيانات (الحسابات، الحالات، سجل التداول)');
r=await as(A,`select public.trade_stock('${SV}','op-prod-0002','${sym}',1,'buy',null,null) t`);ok(r.e&&/permission denied/.test(r.e),'بعد التراجع: التداول الخادمي متوقف');
const vb2=(await db.query(`select state_version v,state from public.server_players where user_id='${B}'`)).rows[0];
r=await as(B,`select public.save_state('${SV}',$1::jsonb,${vb2.v},0) s`,[JSON.stringify(vb2.state)]);ok(!r.e,'بعد التراجع: الحفظ بالواجهة القديمة يعمل');
// ٨) إعادة الترقية بعد التراجع
try{await db.exec(UP);e=null}catch(x){e=x.message}ok(!e,'إعادة الترقية بعد التراجع '+(e||''));
r=await as(A,`select public.trade_stock('${SV}','op-prod-0003','${sym}',1,'buy',null,null) t`);ok(!r.e,'التداول يعود بعد إعادة الترقية '+(r.e||''));
// ٩) حماية: قاعدة بدون 0004 ترفض الترقية دون أي تغيير
{const d2=new PGlite();await d2.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');create function auth.uid() returns uuid language sql stable as $$ select null::uuid $$;create role anon nologin; create role authenticated nologin; create role service_role nologin;create publication supabase_realtime;`);
 for(const f of['0001_init','0002_infra_checks','0003_social'])await d2.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
 let e2=null;try{await d2.exec(UP)}catch(x){e2=x.message}ok(e2&&/PRECHECK/.test(e2)&&(await d2.query(`select to_regclass('public.econ_ledger') r`).catch(()=>({rows:[{r:null}]}))).rows[0].r==null,'قاعدة بلا 0004: توقف مبكر دون تغيير')}
console.log(`PROD-UPGRADE: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
