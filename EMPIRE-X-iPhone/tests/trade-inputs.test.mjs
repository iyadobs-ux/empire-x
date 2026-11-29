// حسابان مختلفان: مدخلات التداول والسعر، منع تكرار العمليات، التلاعب بالأرصدة عبر الحفظ، العزل بين الحسابين (Postgres حقيقي عبر pglite)
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
for(const f of fs.readdirSync('../supabase/migrations').sort())await db.exec(fs.readFileSync(`../supabase/migrations/${f}`,'utf8'));
const as=async(u,sql,p)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u||''}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
const mk=async(email)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,'{"name":"x"}') returning id`,[email])).rows[0].id;
const ADM=await mk('adm@x.com');await db.exec(`update public.profiles set is_admin=true where id='${ADM}'`);
const A=await mk('a@x.com'),B=await mk('b@x.com'),C=await mk('c@x.com');
const SV=(await as(ADM,`select public.admin_create_server('تداول',50,false,null) v`)).r[0].v;
const SV2=(await as(ADM,`select public.admin_create_server('آخر',50,false,null) v`)).r[0].v;
await as(A,`select public.join_server('${SV}','sa')`);await as(B,`select public.join_server('${SV}','de')`);await as(C,`select public.join_server('${SV2}','fr')`);
const st=(gold)=>({start:Date.now(),last:Date.now(),res:{gold,food:1000},sh:{},shc:{},comp:{},st2:{dia:20}});
const save=async(u,s,v,sv=SV)=>as(u,`select save_state('${sv}',$1::jsonb,${v},0) s`,[JSON.stringify(s)]);
for(const [u,sv] of [[A,SV],[B,SV],[C,SV2]])await save(u,st(600),0,sv);
await db.exec(`update public.server_players set state=jsonb_set(state,'{res,gold}','100000')`);await db.exec(`update public.game_settings set value='50000000' where key='stock_daily_vol'`);
const row=async u=>(await db.query(`select state,state_version v from public.server_players where user_id='${u}'`)).rows[0];
const sym=(await db.query(`select sym from public.stock_catalog where kind='foreign' order by sym limit 1`)).rows[0].sym;
const T=(u,op,s,q,side,v,ex,sv=SV)=>as(u,`select public.trade_stock('${sv}',$1,$2,$3,$4,$5,$6) t`,[op,s,q,side,v??null,ex??null]);
const Q=(u,s,q,side,sv=SV)=>as(u,`select public.quote_stock('${sv}',$1,$2,$3) q`,[s,q,side]);
// ---- مدخلات التداول
const bad=[['op فارغ',null,sym,1,'buy',/BAD_OP/],['op قصير','x',sym,1,'buy',/BAD_OP/],['op بمحارف خطرة',"abcdefgh'; drop table x;--",sym,1,'buy',/BAD_OP/],['op طويل','a'.repeat(70),sym,1,'buy',/BAD_OP/],
 ['رمز فارغ','op-000001',null,1,'buy',/UNKNOWN_SYMBOL/],['رمز SQL','op-000002',"x' or '1'='1",1,'buy',/UNKNOWN_SYMBOL/],['رمز غير موجود','op-000003','ZZZZ',1,'buy',/UNKNOWN_SYMBOL/],
 ['جانب فارغ','op-000004',sym,1,null,/BAD_SIDE/],['جانب غريب','op-000005',sym,1,'short',/BAD_SIDE/],['كمية 0','op-000006',sym,0,'buy',/BAD_QTY/],['كمية سالبة','op-000007',sym,-5,'buy',/BAD_QTY/],['كمية فارغة','op-000008',sym,null,'buy',/BAD_QTY/],['كمية ضخمة','op-000009',sym,2147483647,'buy',/BAD_QTY/]];
for(const [n,op,s,q,side,re] of bad){const g0=(await row(A)).state.res.gold;const r=await T(A,op,s,q,side);ok(r.e&&re.test(r.e),'رفض: '+n+' → '+(r.e||JSON.stringify(r.r)));ok((await row(A)).state.res.gold==g0,'الرصيد لم يتغير: '+n)}
let r=await T(A,'op-exp-0001',sym,1,'buy',null,-5);ok(r.e&&/BAD_VALUE/.test(r.e),'السعر المتوقع السالب مرفوض');r=await T(A,'op-exp-0002',sym,1,'buy',null,0);ok(r.e&&/BAD_VALUE/.test(r.e),'السعر المتوقع صفر مرفوض (لا يتجاوز فحص الانزلاق)');
r=await T(A,'op-exp-0003',sym,1,'buy',null,0.0001);ok(r.e&&/PRICE_MOVED/.test(r.e),'سعر متوقع بعيد: PRICE_MOVED');
r=await T(null,'op-anon-001',sym,1,'buy');ok(r.e&&/AUTH_REQUIRED/.test(r.e),'بلا هوية: مرفوض');
// ---- عرض السعر
for(const [n,s,q,side,re] of [['جانب غريب',sym,1,'x',/BAD_SIDE/],['كمية سالبة',sym,-1,'buy',/BAD_QTY/],['كمية ضخمة',sym,2147483647,'buy',/BAD_QTY/],['رمز مجهول','NOPE',1,'buy',/UNKNOWN_SYMBOL/],['كمية فارغة',sym,null,'buy',/BAD_QTY/]]){r=await Q(A,s,q,side);ok(r.e&&re.test(r.e),'عرض السعر يرفض: '+n+' → '+(r.e||''))}
r=await Q(C,sym,1,'buy',SV);ok(r.e&&/NOT_JOINED/.test(r.e),'عرض سعر لسيرفر غير منضم: مرفوض');
r=await Q(A,sym,5,'buy');ok(!r.e&&r.r[0].q.price>0&&r.r[0].q.amount>0,'عرض سعر صحيح');
// ---- منع التكرار
const g1=(await row(A)).state.res.gold;r=await T(A,'op-dup-0001',sym,3,'buy');ok(!r.e&&!r.r[0].t.duplicate,'شراء أول');const g2=(await row(A)).state.res.gold;ok(g2<g1,'خُصم الثمن');
for(let i=0;i<5;i++){r=await T(A,'op-dup-0001',sym,3,'buy');ok(!r.e&&r.r[0].t.duplicate===true,'تكرار نفس العملية يُعيد النتيجة السابقة')}
ok((await row(A)).state.res.gold==g2&&(await row(A)).state.sh[sym]==3,'التكرار لم يُخصم ولم يضف أسهمًا');
r=await T(A,'op-dup-0001',sym,50,'buy');ok(!r.e&&r.r[0].t.duplicate===true&&(await row(A)).state.sh[sym]==3,'نفس المعرّف بكمية مختلفة: لا أثر');
ok((await db.query(`select count(*)::int c from public.econ_ledger where user_id='${A}' and op_id='op-dup-0001'`)).rows[0].c==1,'صف واحد في دفتر العمليات');
// ---- العزل بين الحسابين
r=await T(B,'op-dup-0001',sym,1,'buy');ok(!r.e&&!r.r[0].t.duplicate&&(await row(B)).state.sh[sym]==1,'معرّف عملية A لا يؤثر على B (مفاتيح لكل مستخدم)');
ok((await row(A)).state.sh[sym]==3,'حيازة A لم تتغير بتداول B');
r=await T(C,'op-c-0000001',sym,1,'buy',null,null,SV);ok(r.e&&/NOT_JOINED/.test(r.e),'C غير منضم لسيرفر A/B: لا يتداول عليه');
r=await as(A,`select state from public.server_players where user_id='${B}'`);ok(!r.e&&r.r.length==0,'A لا يرى حالة B (RLS)');
r=await as(A,`update public.server_players set state=jsonb_set(state,'{res,gold}','999999999') where user_id='${A}'`);ok(r.e&&/permission denied/.test(r.e),'تعديل الرصيد مباشرة مرفوض');
r=await as(A,`insert into public.econ_ledger(user_id,server_id,op_id,kind,detail,result) values('${A}','${SV}','forged-op-01','stock_sell','{}','{}')`);ok(r.e&&/permission denied/.test(r.e),'تزوير دفتر العمليات مرفوض');
r=await as(A,`select * from public.econ_ledger`);ok(!r.e&&r.r.every(x=>x.user_id==A),'A يرى سجلاته فقط');
// ---- التلاعب عبر الحفظ
{const R=await row(A);const s=JSON.parse(JSON.stringify(R.state));s.res.gold+=5e7;let x=await save(A,s,R.v);ok(!x.e&&x.r[0].s.rejected===true,'رفع الذهب بالحفظ: رفض');
 ok((await row(A)).state.res.gold<1e6,'الذهب في القاعدة لم يتغير');
 const s2=JSON.parse(JSON.stringify(R.state));s2.res.gold=-5;x=await save(A,s2,R.v);ok(!x.e&&x.r[0].s.rejected===true,'رصيد سالب: رفض');
 const s3=JSON.parse(JSON.stringify(R.state));s3.res.gold='abc';x=await save(A,s3,R.v);ok(!x.e&&x.r[0].s.rejected===true,'رصيد نصي: رفض');
 x=await save(A,s,R.v-1);ok(x.e&&/VERSION_CONFLICT/.test(x.e),'نسخة قديمة: تعارض إصدار');
 x=await save(A,[1,2],R.v);ok(x.e&&/BAD_STATE/.test(x.e),'حالة ليست كائنًا: رفض');
 x=await save(A,{...R.state,pad:'x'.repeat(3200000)},R.v);ok(x.e&&/STATE_TOO_LARGE/.test(x.e),'حجم ضخم: رفض')}
// ---- بيع كامل ثم لا بيع على المكشوف
r=await T(A,'op-sell-0001',sym,3,'sell');ok(r.e&&/HOLD_PERIOD|INSUFFICIENT_SHARES/.test(r.e)||!r.e,'بيع ضمن الحيازة');
r=await T(A,'op-sell-0002',sym,500,'sell');ok(r.e&&/INSUFFICIENT_SHARES/.test(r.e),'بيع على المكشوف مرفوض');
// ---- مستخدم محظور
await db.exec(`update public.profiles set banned=true where id='${B}'`);r=await T(B,'op-ban-00001',sym,1,'buy');ok(r.e&&/BANNED/.test(r.e),'المحظور لا يتداول');r=await Q(B,sym,1,'buy');ok(r.e&&/BANNED/.test(r.e),'المحظور لا يطلب عرض سعر');
// ---- الدالة الداخلية غير متاحة للمستخدمين
r=await as(A,`select public._trade_stock_core('${SV}','op-core-0001','${sym}',1,'buy',null,null)`);ok(r.e&&/permission denied/.test(r.e),'الدالة الداخلية غير قابلة للاستدعاء مباشرة');
ok((await db.query(`select value from public.game_settings where key='econ_enforce_shares'`)).rows[0].value==0||String((await db.query(`select value from public.game_settings where key='econ_enforce_shares'`)).rows[0].value)=='0','الإنفاذ الاقتصادي ما زال معطلًا (0)');
console.log(`TRADE-INPUTS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
