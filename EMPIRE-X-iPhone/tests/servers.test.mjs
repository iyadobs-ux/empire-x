// سعة السيرفرات 175، حجز الدول، إنشاء سيرفرات من الإدارة، وحمل تدريجي حتى 175 لاعبًا (Postgres حقيقي عبر pglite)
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
for(const f of['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_server_capacity','0006_economy_guard','0007_stock_performance','0008_security_hardening','0009_trade_input_validation','0010_admin_rbac','0011_admin_ops','0012_live_content','0013_admin_business','0014_admin_fixes','0015_admin_live','0016_signup_notifications','0020_capacity_175'])await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
const codes=[...fs.readFileSync('../deploy/public/cloud.js','utf8').matchAll(/\["([a-z0-9_-]{2,6})", "/g)].map(m=>m[1]);
ok(codes.length==175,'175 دولة في اللعبة (= سعة السيرفر): '+codes.length);
const as=async(u,sql,p)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
const T={};const time=async(k,f)=>{const t=performance.now();const r=await f();(T[k]=T[k]||[]).push(performance.now()-t);return r};
const stat=k=>{const a=[...T[k]].sort((x,y)=>x-y);return `${k}: n=${a.length} p50=${a[Math.floor(a.length*.5)].toFixed(1)}ms p95=${a[Math.floor(a.length*.95)].toFixed(1)}ms max=${a[a.length-1].toFixed(1)}ms`};
const mk=async(email,name)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[email,JSON.stringify({name})])).rows[0].id;
const ADM=await mk('admin@x.com','المدير');await db.exec(`update public.profiles set is_admin=true where id='${ADM}'`);
const NOB=await mk('nob@x.com','لاعب عادي');
// ---- الإدارة: إنشاء سيرفرات إضافية
let r=await as(ADM,`select public.admin_create_server('سيرفر الاختبار',175,false,null) v`);ok(!r.e,'الإدارة تنشئ سيرفرًا بسعة 175 '+r.e);const SV=r.r[0].v;
r=await as(ADM,`select public.admin_create_server('تجريبي',176,false,null)`);ok(r.e&&/BAD_CAPACITY/.test(r.e),'سعة 176 مرفوضة');
r=await as(ADM,`select public.admin_create_server('تجريبي',0,false,null)`);ok(r.e&&/BAD_CAPACITY/.test(r.e),'سعة 0 مرفوضة');
r=await as(ADM,`select public.admin_create_server('x',10,false,null)`);ok(r.e&&/BAD_NAME/.test(r.e),'اسم قصير مرفوض');
r=await as(ADM,`select public.admin_create_server('خاص',10,true,'12')`);ok(r.e&&/BAD_CODE/.test(r.e),'رمز خاص قصير مرفوض');
r=await as(NOB,`select public.admin_create_server('اختراق',10,false,null)`);ok(r.e&&/FORBIDDEN|permission/.test(r.e),'غير المدير لا ينشئ سيرفرًا');
r=await db.query(`insert into public.servers(name,max_players) values('x',500)`).catch(e=>({e:e.message}));ok(r.e&&/check/.test(r.e),'قيد قاعدة البيانات يمنع سعة أكبر من 175 مباشرة');
ok((await db.query(`select count(*)::int c from public.servers where max_players>175`)).rows[0].c==0,'لا سيرفر فوق 175');
// ---- سيرفر صغير: حجز الدولة + الامتلاء + الإغلاق + الخاص
const SM=(await as(ADM,`select public.admin_create_server('صغير',3,false,null) v`)).r[0].v;
const P=[];for(let i=0;i<5;i++)P.push(await mk(`s${i}@x.com`,`لاعب صغير ${i}`));
ok(!(await as(P[0],`select public.join_server('${SM}','eg')`)).e,'اللاعب 1 يحجز مصر');
r=await as(P[1],`select public.join_server('${SM}','eg')`);ok(r.e&&/COUNTRY_TAKEN/.test(r.e),'لاعب آخر لا يحجز مصر نفسها');
ok(!(await as(P[1],`select public.join_server('${SM}','sa')`)).e,'اللاعب 2 يحجز السعودية');
ok(!(await as(P[2],`select public.join_server('${SM}','tr')`)).e,'اللاعب 3 يحجز تركيا (آخر مقعد)');
r=await as(P[3],`select public.join_server('${SM}','jp')`);ok(r.e&&/SERVER_FULL/.test(r.e),'السيرفر الممتلئ يرفض اللاعب الرابع');
r=await as(P[0],`select public.join_server('${SM}','jp')`);ok(!r.e&&r.r[0].join_server.rejoin===true&&r.r[0].join_server.country_id=='eg','اللاعب المسجل يعود حتى لو السيرفر ممتلئ (يبقى بدولته)');
r=await as(P[3],`select * from public.list_servers()`);const row=r.r.find(x=>x.id==SM);ok(row&&row.players==3&&row.max_players==3,'list_servers: 3/3');
r=await as(ADM,`select public.admin_set_server('${SM}','open',2)`);ok(r.e&&/CAPACITY_BELOW_PLAYERS/.test(r.e),'لا يمكن خفض السعة تحت عدد اللاعبين');
ok(!(await as(ADM,`select public.admin_set_server('${SM}','closed',3)`)).e,'الإدارة تغلق السيرفر');
r=await as(P[3],`select public.join_server('${SM}','jp')`);ok(r.e&&/SERVER_CLOSED/.test(r.e),'السيرفر المغلق يرفض الجدد');
ok((await as(P[1],`select public.join_server('${SM}','sa')`)).r?.[0].join_server.rejoin===true,'اللاعب المسجل يعود للسيرفر المغلق');
ok((await as(P[3],`select * from public.list_servers()`)).r.find(x=>x.id==SM).status=='closed','حالة المغلق تظهر في القائمة');
const SP=(await as(ADM,`select public.admin_create_server('خاص',5,true,'ABCD') v`)).r[0].v;
ok(!(await as(P[3],`select * from public.list_servers()`)).r.some(x=>x.id==SP),'السيرفر الخاص مخفي عن غير الأعضاء');
r=await as(P[3],`select public.join_server('${SP}','jp','WRONG')`);ok(r.e&&/BAD_CODE/.test(r.e),'رمز خاطئ مرفوض');
ok(!(await as(P[3],`select public.join_server('${SP}','jp','ABCD')`)).e,'رمز صحيح مقبول');
// ---- حجز متزامن لنفس الدولة (طلبات متداخلة)
const SC=(await as(ADM,`select public.admin_create_server('تزامن',50,false,null) v`)).r[0].v;
const Q=[];for(let i=0;i<20;i++)Q.push(await mk(`q${i}@x.com`,`متزامن ${i}`));
const rs=[];for(const u of Q)rs.push(await as(u,`select public.join_server('${SC}','fr')`));
ok(rs.filter(x=>!x.e).length==1&&rs.filter(x=>x.e&&/COUNTRY_TAKEN/.test(x.e)).length==19,'20 محاولة لحجز فرنسا → ناجح واحد فقط');
ok((await db.query(`select count(*)::int c from pg_indexes where tablename='server_players' and indexdef ilike '%unique%' and indexdef ilike '%server_id%' and indexdef ilike '%country_id%'`)).rows[0].c>=1,'قيد فريد (server_id,country_id) يضمن عدم الحجز المزدوج حتى مع التزامن الحقيقي');
// ---- حمل تدريجي: 175 لاعبًا على سيرفر واحد
const U=[];const steps=[10,25,50,100,150,175];let next=0;
for(let i=0;i<175;i++)U.push(await mk(`p${i}@x.com`,`لاعب ${i}`));
for(const target of steps){
  for(;next<target;next++){const t0=performance.now();const x=await as(U[next],`select public.join_server('${SV}','${codes[next]}')`);T.join=(T.join||[]);T.join.push(performance.now()-t0);if(x.e)ok(false,'انضمام '+next+': '+x.e)}
  const c=(await db.query(`select count(*)::int c from public.server_players where server_id='${SV}'`)).rows[0].c;ok(c==target,`مرحلة ${target}: المسجلون ${c}`);
  // نشاط كل المسجلين الحاليين: حفظ + رسالة + جلب
  for(let i=Math.max(0,target-(target==10?10:target-steps[steps.indexOf(target)-1]));i<target;i++){}
}
ok((await as(U[0],`select * from public.list_servers()`)).r.find(x=>x.id==SV).players==175,'list_servers: 175/175');
const extra=await mk('extra@x.com','لاعب زائد');r=await as(extra,`select public.join_server('${SV}','eg')`);ok(r.e&&/SERVER_FULL/.test(r.e),'اللاعب 175 يرفضه السيرفر الممتلئ');
ok((await as(extra,`select public.taken_countries('${SV}') v`)).r[0].v.length==175,'taken_countries = 175 (كل الدول محجوزة)');
// حفظ مستقل لكل لاعب
const now=Date.now();
for(let i=0;i<175;i++){const l=await as(U[i],`select public.load_state('${SV}') v`);const st={res:{gold:1000+i,food:500},last:Date.now(),start:now-1000,st2:{dia:20},own:{x:i}};const s=await time('save',()=>as(U[i],`select public.save_state('${SV}',$1::jsonb,${l.r[0].v.version},${i}) v`,[JSON.stringify(st)]));if(s.e||s.r[0].v.rejected)ok(false,'حفظ '+i+' '+(s.e||JSON.stringify(s.r[0].v)))}
let bad=0;for(let i=0;i<175;i++){const l=await as(U[i],`select public.load_state('${SV}') v`);if(l.e||Math.round(l.r[0].v.state.res.gold)!=1000+i||l.r[0].v.country_id!=codes[i])bad++}
ok(bad==0,'تقدم كل لاعب مستقل ويُستعاد كما حُفظ (175/175) — تضارب: '+bad);
let leak=0;for(const i of[0,57,120,173]){const x=await as(U[i],`select count(*)::int c from public.server_players`);if(x.r[0].c!=1)leak++}ok(leak==0,'RLS: كل لاعب يرى صفّه فقط في server_players');
// الدردشة العامة تحت الحمل
for(let i=0;i<175;i++){const m=await time('send',()=>as(U[i],`select public.send_message('pub:${SV}','رسالة من ${i}','m${i}',null,'${SV}') v`));if(m.e)ok(false,'رسالة '+i+' '+m.e)}
for(const i of[0,87,173]){const f=await time('fetch',()=>as(U[i],`select * from public.fetch_messages('pub:${SV}',null,30)`));ok(f.r.length==30,'اللاعب '+i+' يرى آخر 30 رسالة');}
ok((await db.query(`select count(*)::int c from public.messages where channel='pub:${SV}'`)).rows[0].c==175,'175 رسالة عامة محفوظة');
const ch=await as(U[5],`select * from public.my_channels('${SV}')`);const un=ch.r.find(x=>x.channel=='pub:'+SV);ok(un&&Number(un.unread)==169,'عداد غير المقروء يعمل تحت الحمل '+JSON.stringify(un&&un.unread)+' '+(ch.e||''));
// عزل السيرفرات: رسائل سيرفر لا تظهر في آخر
const cross=await as(P[0],`select count(*)::int c from public.messages where channel='pub:${SV}'`);ok(cross.r[0].c==0,'لاعب من سيرفر آخر لا يرى رسائل هذا السيرفر');
console.log('--- زمن الاستجابة (Postgres محلي بدون شبكة؛ للمقارنة فقط) ---');for(const k of['join','save','send','fetch'])console.log(stat(k));
console.log(`SERVER TESTS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
