// اختبار الضغط والمراجحة: 174 لاعبًا على سيرفر واحد، ثوابت الأموال والأسهم، ومحاولات الربح غير المحدود (Postgres حقيقي عبر pglite)
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
for(const f of['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_server_capacity','0006_economy_guard','0007_stock_performance','0008_security_hardening','0009_trade_input_validation','0010_admin_rbac','0011_admin_ops','0012_live_content','0013_admin_business','0014_admin_fixes','0015_admin_live','0016_signup_notifications'])await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
const as=async(u,sql,p)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
const mk=async(email,name)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[email,JSON.stringify({name})])).rows[0].id;
const ADM=await mk('admin@x.com','م');await db.exec(`update public.profiles set is_admin=true where id='${ADM}'`);
const codes=[...fs.readFileSync('../deploy/public/cloud.js','utf8').matchAll(/\["([a-z0-9_-]{2,6})", "/g)].map(m=>m[1]);ok(codes.length==175,'175 دولة (السعة 174)');
const SV=(await as(ADM,`select public.admin_create_server('ضغط',174,false,null) v`)).r[0].v;
const U=[];for(let i=0;i<174;i++){const u=await mk(`u${i}@x.com`,`لاعب ${i}`);U.push(u);const j=await as(u,`select public.join_server('${SV}','${codes[i]}')`);if(j.e)console.log('join',j.e)}
ok((await db.query(`select count(*)::int c from public.server_players where server_id='${SV}'`)).rows[0].c==174,'174 لاعبًا في السيرفر');
const st=g=>({start:Date.now(),last:Date.now(),res:{gold:g,food:1000},sh:{},shc:{},comp:{},st2:{dia:20}});
const T=[];const time=async f=>{const t=performance.now();const r=await f();T.push(performance.now()-t);return r};
for(const u of U){const r=await as(u,`select save_state('${SV}',$1::jsonb,0,0) s`,[JSON.stringify(st(600))]);if(r.e||r.r[0].s.rejected)console.log('save',r.e||JSON.stringify(r.r[0].s))}
await db.exec(`update public.server_players set state=jsonb_set(state,'{res,gold}','40000') where server_id='${SV}'`);
const gold0=Number((await db.query(`select sum((state->'res'->>'gold')::numeric) s from public.server_players where server_id='${SV}'`)).rows[0].s);
// بذرة حتمية
let seed=12345;const rnd=()=>(seed=(seed*1664525+1013904223)%4294967296)/4294967296;
const SY=['us','jp','cn','de','kr','fr'];let okOps=0,errs={},dups=0,ops=0;const hold={};
const t0=performance.now();
for(let round=0;round<15;round++){
  for(let i=0;i<174;i++){
    const u=U[i];if(codes[i]==='jp'||codes[i]==='cn'||codes[i]==='de'||codes[i]==='us'||codes[i]==='kr'||codes[i]==='fr'){}
    const sym=SY[Math.floor(rnd()*SY.length)],side=rnd()<0.6?'buy':'sell',qty=1+Math.floor(rnd()*50),op=`op-${i}-${round}-${Math.floor(rnd()*1e6)}`;
    ops++;const r=await time(()=>as(u,`select public.trade_stock('${SV}','${op}','${sym}',${qty},'${side}') t`));
    if(r.e){const k=(r.e.match(/[A-Z_]{5,}/)||['OTHER'])[0];errs[k]=(errs[k]||0)+1}else{okOps++;
      if(rnd()<0.2){const d=await as(u,`select public.trade_stock('${SV}','${op}','${sym}',${qty},'${side}') t`);if(d.r&&d.r[0].t.duplicate)dups++}}
  }
  if(round%5==4)await db.exec(`update public.econ_ledger set created_at=created_at-interval '10 minutes'`);
}
const wall=(performance.now()-t0)/1000;const a=[...T].sort((x,y)=>x-y);
console.log(`ops=${ops} ok=${okOps} dups_replayed=${dups} errs=${JSON.stringify(errs)} wall=${wall.toFixed(1)}s p50=${a[Math.floor(a.length*.5)].toFixed(1)}ms p95=${a[Math.floor(a.length*.95)].toFixed(1)}ms max=${a[a.length-1].toFixed(1)}ms`);
ok(okOps>1000,'آلاف العمليات نجحت: '+okOps);ok(dups>0,'التكرارات أُعيدت دون تنفيذ ('+dups+')');
// ---- الثوابت
const bad=(await db.query(`select count(*)::int c from public.server_players where server_id='${SV}' and (state->'res'->>'gold')::numeric<0`)).rows[0].c;ok(bad==0,'لا رصيد سالب لأي لاعب');
for(const s of SY){const h=Number((await db.query(`select coalesce(sum((state->'sh'->>'${s}')::numeric),0) s from public.server_players where server_id='${SV}'`)).rows[0].s);const n=Number((await db.query(`select coalesce(net_shares,0) n from public.stock_state where server_id='${SV}' and sym='${s}'`)).rows[0]?.n||0);ok(h==n,`ثابت الأسهم ${s}: مجموع الحيازات = صافي الخادم (${h}=${n})`)}
const L=(await db.query(`select kind,sum((detail->>'amount')::numeric) a,count(*)::int n from public.econ_ledger where server_id='${SV}' group by kind`)).rows;
const buy=Number(L.find(x=>x.kind=='stock_buy')?.a||0),sell=Number(L.find(x=>x.kind=='stock_sell')?.a||0);
const gold1=Number((await db.query(`select sum((state->'res'->>'gold')::numeric) s from public.server_players where server_id='${SV}'`)).rows[0].s);
ok(Math.abs((gold1-gold0)-(sell-buy))<1,`حفظ الأموال: تغير مجموع الذهب = مبيعات − مشتريات (${(gold1-gold0).toFixed(2)} ≈ ${(sell-buy).toFixed(2)})`);
ok((await db.query(`select count(*)::int c from public.econ_ledger where server_id='${SV}'`)).rows[0].c==okOps,'عدد صفوف الدفتر = العمليات الناجحة الفريدة');
ok((await db.query(`select count(*)::int c from (select op_id from public.econ_ledger group by user_id,op_id having count(*)>1) x`)).rows[0].c==0,'لا مفاتيح عمليات مكررة');
const f=(await db.query(`select min(perf) a,max(perf) b from public.stock_state where server_id='${SV}'`)).rows[0];ok(f.a>=0.3&&f.b<=3,'perf ضمن النطاق: '+f.a+'–'+f.b);
ok(a[Math.floor(a.length*.95)]<250,'p95 زمن الصفقة أقل من 250ms (محلي)');
// ---- مراجعة مفتوحة: حساب واحد يكرر الشراء والبيع 100 مرة
const R=U[0];await db.exec(`update public.server_players set state=jsonb_set(state,'{res,gold}','40000') where user_id='${R}'`);const g0=Number((await db.query(`select (state->'res'->>'gold')::numeric g from public.server_players where user_id='${R}'`)).rows[0].g);
let rt=0,blocked={};for(let i=0;i<100;i++){
  await db.exec(`update public.stock_meta set refreshed_at='epoch'`);await db.exec(`update public.server_players set state=jsonb_set(state,'{res,gold}',to_jsonb(greatest((state->'res'->>'gold')::numeric,40000))) where user_id='${R}'`);
  const b=await as(R,`select public.trade_stock('${SV}','rt-b-${i}-xxxxx','us',100,'buy') t`);if(b.e){blocked[(b.e.match(/[A-Z_]{5,}/)||['O'])[0]]=(blocked[(b.e.match(/[A-Z_]{5,}/)||['O'])[0]]||0)+1;continue}
  const imm=await as(R,`select public.trade_stock('${SV}','rt-s0-${i}-xxxx','us',100,'sell') t`);if(imm.e&&/HOLD_PERIOD/.test(imm.e))blocked.HOLD_PERIOD=(blocked.HOLD_PERIOD||0)+1;
  await db.exec(`update public.econ_ledger set created_at=created_at-interval '2 minutes' where user_id='${R}'`);
  const s=await as(R,`select public.trade_stock('${SV}','rt-s-${i}-xxxxx','us',100,'sell') t`);if(s.e){blocked[(s.e.match(/[A-Z_]{5,}/)||['O'])[0]]=(blocked[(s.e.match(/[A-Z_]{5,}/)||['O'])[0]]||0)+1}else rt++}
const g1=Number((await db.query(`select (state->'res'->>'gold')::numeric g from public.server_players where user_id='${R}'`)).rows[0].g);
console.log(`مراجحة: جولات مكتملة=${rt} حظر=${JSON.stringify(blocked)} ذهب ${g0.toFixed(0)} → ${g1.toFixed(0)} (${(g1-g0).toFixed(0)})`);
ok(blocked.HOLD_PERIOD>0,'البيع الفوري بعد الشراء محظور');
{const cf=(await db.query(`select kind,sum((detail->>'amount')::numeric) a from public.econ_ledger where user_id='${R}' and op_id like 'rt-%' group by kind`)).rows;const sb=Number(cf.find(x=>x.kind=='stock_sell')?.a||0)-Number(cf.find(x=>x.kind=='stock_buy')?.a||0);ok(sb<=0,'تدفق نقدي صافٍ لحلقة شراء/بيع متكررة ≤ 0 (لا ربح): '+sb.toFixed(0))}
const vol=Number((await db.query(`select coalesce(sum((detail->>'amount')::numeric),0) v from public.econ_ledger where user_id='${R}' and kind='stock_buy' and created_at>now()-interval '24 hours'`)).rows[0].v);
ok(vol<=250000*1.02&&blocked.DAILY_LIMIT>0,'الحد اليومي لحجم الشراء فعّال '+vol.toFixed(0)+' حظر يومي='+(blocked.DAILY_LIMIT||0));
// ---- حساب مراجح "ذكي": يشتري عند انخفاض perf ويبيع عند ارتفاعه (أسوأ سيناريو)
const Q=U[1];await db.exec(`update public.server_players set state=jsonb_set(state,'{res,gold}','40000') where user_id='${Q}'`);await db.exec(`delete from public.econ_ledger where user_id='${Q}'`);await db.exec(`update public.server_players set state=jsonb_set(jsonb_set(state,'{sh}','{}'),'{shc}','{}') where user_id='${Q}'`);
const q0=Number((await db.query(`select (state->'res'->>'gold')::numeric g from public.server_players where user_id='${Q}'`)).rows[0].g);let qi=0;
const hist=[];for(let i=0;i<300;i++){await db.exec(`update public.stock_meta set refreshed_at='epoch'`);const pr=Number((await as(Q,`select price from public.get_stock_prices('${SV}') where sym='kr'`)).r[0].price);hist.push(pr);
  const avg=hist.slice(-8).reduce((a,b)=>a+b,0)/Math.min(8,hist.length);const h=Number((await db.query(`select coalesce((state->'sh'->>'kr')::numeric,0) h from public.server_players where user_id='${Q}'`)).rows[0].h);
  await db.exec(`update public.econ_ledger set created_at=created_at-interval '2 minutes' where user_id='${Q}'`);
  if(hist.length>3&&pr<avg*0.995&&h==0)await as(Q,`select public.trade_stock('${SV}','sm-b-${i}-xxxxx','kr',300,'buy')`);else if(pr>avg*1.005&&h>0)await as(Q,`select public.trade_stock('${SV}','sm-s-${i}-xxxxx','kr',${h},'sell')`);qi++}
const q1=Number((await db.query(`select (state->'res'->>'gold')::numeric g from public.server_players where user_id='${Q}'`)).rows[0].g);
const nTr=(await db.query(`select count(*)::int c from public.econ_ledger where user_id='${Q}'`)).rows[0].c;console.log(`مراجح ذكي: صفقات=${nTr} ذهب ${q0.toFixed(0)} → ${q1.toFixed(0)} (${(q1-q0).toFixed(0)})`);
ok(q1-q0<0.05*250000&&q1-q0<4000,'المراجح الذكي (يعرف perf) يبقى ربحه محدودًا بسقف يومي وحد حيازة: '+(q1-q0).toFixed(0));
console.log(`STRESS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
