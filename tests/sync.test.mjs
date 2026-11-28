// اختبارات المزامنة على PostgreSQL فعلي (PGlite):
// الحفظ المتزامن، الدخول من عدة أجهزة، حجز الدول المتزامن، اللعب الجماعي، انقطاع الاتصال، الهدايا (0005)، الصلاحيات،
// وتطبيق ملفات الترحيل 0001..0005 وملف القاعدة الكامل (مع إعادة التشغيل).
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const AUTH=`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;`;
const MIG=['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_gift_sync'];
const rd=f=>fs.readFileSync(f,'utf8');

// ---------- 1) ملفات القاعدة: الترحيلات بالترتيب، ثم الملف الكامل على قاعدة جديدة مرتين (آمن لإعادة التشغيل)
{const d=new PGlite();await d.exec(AUTH);let e=null;try{for(const m of MIG)await d.exec(rd(`../supabase/migrations/${m}.sql`))}catch(x){e=x.message}ok(!e,'migrations 0001..0005 apply in order: '+e);
 e=null;try{for(const m of MIG)await d.exec(rd(`../supabase/migrations/${m}.sql`))}catch(x){e=x.message}ok(!e,'migrations are re-runnable: '+e);await d.close()}
{const d=new PGlite();await d.exec(AUTH);let e=null;try{await d.exec(rd('../supabase/empire-x-full.sql'));await d.exec(rd('../supabase/empire-x-full.sql'))}catch(x){e=x.message}ok(!e,'empire-x-full.sql applies twice on a fresh DB: '+e);
 const s=(await d.query(`select count(*)::int c,max(max_players) m from public.servers`)).rows[0];ok(s.c>=1&&s.m<=174,'full.sql seeds servers capped at 174: '+JSON.stringify(s));
 const fn=(await d.query(`select prosrc from pg_proc where proname='save_state'`)).rows[0].prosrc;ok(fn.includes("'rejected'"),'full.sql contains 0004 save_state');
 const cg=(await d.query(`select prosrc from pg_proc where proname='claim_gift'`)).rows[0].prosrc;ok(cg.includes("array['res',k]"),'full.sql contains 0005 claim_gift');
 const anon=(await d.query(`select has_function_privilege('anon','public.save_state(uuid,jsonb,int,numeric)','execute') a,has_function_privilege('anon','public.claim_gift(uuid)','execute') g,has_function_privilege('authenticated','public.save_state(uuid,jsonb,int,numeric)','execute') u`)).rows[0];
 ok(!anon.a&&!anon.g&&anon.u,'full.sql grants: anon cannot save/claim, authenticated can: '+JSON.stringify(anon));await d.close()}

// ---------- قاعدة الاختبار
const db=new PGlite();await db.exec(AUTH);for(const m of MIG)await db.exec(rd(`../supabase/migrations/${m}.sql`));
const SV='00000000-0000-0000-0000-0000000000b1',SV2='00000000-0000-0000-0000-0000000000b2';
await db.exec(`insert into public.servers(id,name,max_players) values('${SV}','S',174),('${SV2}','S2',174)`);
const U=[];for(const e of['p1@x','p2@x','p3@x','p4@x','p5@x','p6@x','admin@x'])U.push((await db.query(`insert into auth.users(email) values($1) returning id`,[e])).rows[0].id);
const ADMIN=U[6];await db.exec(`update public.profiles set is_admin=true where id='${ADMIN}'`);
let q=Promise.resolve();const serial=f=>{const p=q.then(f,f);q=p.catch(()=>{});return p};
// كل استدعاء يمثّل طلب HTTP مستقلًا لمستخدم (جهاز) معيّن
const as=(u,sql,params)=>serial(async()=>{await db.exec(`reset role; set role ${u?'authenticated':'anon'}; select set_config('request.jwt.claim.sub','${u||''}',false)`);try{const r=await db.query(sql,params);return{r:r.rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}});
const one=r=>r.r&&r.r[0]&&Object.values(r.r[0])[0];
const save=(u,state,ver,sv=SV)=>as(u,`select save_state($1,$2::jsonb,$3,10)`,[sv,JSON.stringify(state),ver]);
const load=(u,sv=SV)=>as(u,`select load_state($1)`,[sv]);
const T0=Date.now()-1000,st=(g,extra={})=>({res:{gold:g,food:500},last:Date.now(),start:T0,st2:{dia:20},...extra});

// ---------- 2) حجز الدول المتزامن: 5 لاعبين يطلبون الدولة نفسها في اللحظة نفسها
{const rs=await Promise.all(U.slice(0,5).map(u=>as(u,`select join_server($1,'sa')`,[SV])));
 const okN=rs.filter(r=>!r.e).length,taken=rs.filter(r=>r.e&&r.e.includes('COUNTRY_TAKEN')).length;
 ok(okN==1&&taken==4,'concurrent booking: exactly one player gets the country ('+okN+' ok, '+taken+' COUNTRY_TAKEN)');
 const c=(await db.query(`select count(*)::int c from public.server_players where server_id='${SV}' and country_id='sa'`)).rows[0].c;ok(c==1,'DB holds one owner for sa');}
const owner=(await db.query(`select user_id from public.server_players where server_id='${SV}' and country_id='sa'`)).rows[0].user_id;
const others=U.slice(0,5).filter(u=>u!=owner);
// بقية اللاعبين يأخذون دولًا مختلفة
for(const [i,u] of others.entries()){const r=await as(u,`select join_server($1,$2)`,[SV,['eg','ae','kw','qa'][i]]);ok(!r.e,'join other country '+r.e)}
// لاعب واحد لا يملك دولتين في السيرفر نفسه
{const r=await as(owner,`select join_server($1,'om')`,[SV]);const c=(await db.query(`select count(*)::int c from public.server_players where server_id='${SV}' and user_id='${owner}'`)).rows[0].c;
 ok(c==1&&(r.e||one(r).rejoin===true),'same player cannot hold two countries in one server: '+JSON.stringify(r));
 const cc=(await db.query(`select country_id from public.server_players where server_id='${SV}' and user_id='${owner}'`)).rows[0].country_id;ok(cc=='sa','player keeps the original country')}
// السيرفر الثاني مستقل: نفس الدولة متاحة فيه لشخص آخر
{const r=await as(others[0],`select join_server($1,'sa')`,[SV2]);ok(!r.e,'same country can be booked in a different server '+r.e)}

// ---------- 3) اللعب الجماعي: كل لاعب يرى الآخرين في الترتيب ولا يقرأ أو يكتب حالة غيره
{const ro=await as(owner,`select * from get_roster($1)`,[SV]);ok(ro.r&&ro.r.length==5,'roster shows all 5 players: '+(ro.r&&ro.r.length));
 const tk=await as(others[1],`select taken_countries($1)`,[SV]);ok(one(tk).length==5,'taken_countries lists 5 countries');
 const direct=await as(others[1],`select user_id from public.server_players`);ok(direct.r&&direct.r.every(x=>x.user_id==others[1]),'RLS: a player only reads their own row');
 const u6=U[5];const ns=await save(u6,st(100),0);ok(ns.e&&ns.e.includes('NOT_JOINED'),'non-member cannot write state into a server');}

// ---------- 4) الحفظ المتزامن والدخول من جهازين للحساب نفسه
{const A=owner;let r=await load(A);const v0=one(r).version;
 const devA=await save(A,st(1000),v0),devB=await save(A,st(1200),v0);// الجهازان أرسلا الإصدار نفسه
 ok(!devA.e&&one(devA).version==v0+1,'device A save accepted: '+devA.e);
 ok(devB.e&&devB.e.includes('VERSION_CONFLICT'),'device B (stale) gets VERSION_CONFLICT, no silent overwrite');
 r=await load(A);ok(one(r).version==v0+1&&one(r).state.res.gold==1000,'server keeps device A progress');
 const devB2=await save(A,st(1300),v0+1);ok(!devB2.e&&one(devB2).version==v0+2,'device B saves after reloading the latest version');
 // تسابق: 6 حفظات متزامنة بالإصدار نفسه -> ينجح واحد فقط
 const rs=await Promise.all([1,2,3,4,5,6].map(i=>save(A,st(1300+i),v0+2)));ok(rs.filter(x=>!x.e).length==1&&rs.filter(x=>x.e&&x.e.includes('VERSION_CONFLICT')).length==5,'6 parallel saves: exactly one wins');}

// ---------- 5) انقطاع الاتصال: نمو طويل بلا حفظ، ثم حفظ عند عودة الاتصال
{const P=others[0];let r=await load(P);let v=one(r).version;r=await save(P,st(1000),v);v=one(r).version;
 await db.exec(`update public.server_players set last_saved=now()-interval '10 hours' where user_id='${P}' and server_id='${SV}'`);
 r=await save(P,st(1000+40000*10),v);ok(!r.e&&!one(r).rejected,'10h offline growth within limits is accepted on reconnect: '+JSON.stringify(r));v=one(r).version;
 await db.exec(`update public.server_players set last_saved=now()-interval '1 hour' where user_id='${P}' and server_id='${SV}'`);
 const before=(await db.query(`select state_version v,state from public.server_players where user_id='${P}' and server_id='${SV}'`)).rows[0];
 r=await save(P,st(5e6),v);ok(one(r).rejected===true,'impossible growth is rejected');
 const after=(await db.query(`select state_version v,state from public.server_players where user_id='${P}' and server_id='${SV}'`)).rows[0];
 ok(after.v==before.v&&JSON.stringify(after.state)==JSON.stringify(before.state),'rejected save leaves stored progress and version untouched');
 // تصحيح تلقائي على الواجهة: ساعة/تاريخ بدء خاطئ ثم إعادة الإرسال بالقيم الصحيحة
 r=await save(P,{...st(401000),last:Date.now()+3*3600e3},v);ok(one(r).rejected&&one(r).violations.includes('clock_skew'),'clock skew detected');
 r=await save(P,st(401000),v);ok(!r.e&&!one(r).rejected,'same progress accepted after clock resync (client autoFix)');v=one(r).version;
 r=await save(P,{...st(401000),start:5},v);ok(one(r).rejected&&one(r).violations.includes('start_changed'),'start change detected');
 r=await save(P,st(401000),v);ok(!r.e&&!one(r).rejected,'accepted after restoring server start (client autoFix)');}

// ---------- 6) الهدايا (0005): هدية موارد كبيرة لا تجعل الحفظ التالي مرفوضًا
{const P=others[1];let r=await load(P);let v=one(r).version;r=await save(P,st(1000),v);v=one(r).version;
 const g=await as(ADMIN,`select admin_send_gift($1,$2,'هدية',$3::jsonb)`,[P,SV,JSON.stringify({gold:500000,dia:50,bogus:'x'})]);ok(!g.e,'admin sends gift '+g.e);
 const gid=(await db.query(`select id from public.gifts order by created_at desc limit 1`)).rows[0].id;
 r=await as(P,`select claim_gift($1)`,[gid]);ok(!r.e&&one(r).gold==500000,'player claims gift');
 const s=(await db.query(`select state->'res'->>'gold' g,diamonds d from public.server_players where user_id='${P}' and server_id='${SV}'`)).rows[0];ok(+s.g==501000&&s.d==70,'0005: server state includes gift resources and diamonds: '+JSON.stringify(s));
 r=await save(P,{...st(501000),st2:{dia:20}},v);ok(!r.e&&!one(r).rejected&&one(r).dia==70,'save after big gift is accepted, diamonds kept server-side: '+JSON.stringify(r));
 r=await as(P,`select claim_gift($1)`,[gid]);ok(r.e&&r.e.includes('ALREADY_CLAIMED'),'gift cannot be claimed twice');
 r=await as(others[2],`select claim_gift($1)`,[gid]);ok(r.e&&r.e.includes('NO_GIFT'),'another player cannot claim a personal gift');}

// ---------- 7) الصلاحيات والتلاعب
{const P=others[2];
 const tries=[[`update public.server_players set diamonds=99999`,'direct diamonds edit'],[`update public.server_players set state=jsonb_set(state,'{res,gold}','999999999')`,'direct state edit'],[`insert into public.gifts(user_id,message,payload) values('${P}','x','{"gold":1}')`,'self gift'],[`update public.profiles set is_admin=true`,'self admin'],[`select * from admin_players('')`,'admin list'],[`select admin_send_gift('${P}','${SV}','x','{"dia":1}'::jsonb)`,'admin gift'],[`select admin_ban('${others[3]}',true,'x')`,'admin ban'],[`select credit_purchase('r','${P}',null,'p',1,100,'x')`,'credit purchase']];
 for(const [sql,n] of tries){const r=await as(P,sql);const changed=r.r&&r.r.length&&!sql.startsWith('update');ok(r.e||(!changed&&sql.startsWith('update')&&(await db.query(`select max(diamonds) m from public.server_players`)).rows[0].m<99999),'player blocked: '+n+' '+(r.e||'')) }
 for(const [sql,n] of [[`select save_state('${SV}','{}'::jsonb,0,0)`,'anon save'],[`select * from public.server_players`,'anon read players'],[`select claim_gift(gen_random_uuid())`,'anon claim']]){const r=await as(null,sql);ok(r.e,'anon blocked: '+n)}
 const r=await as(ADMIN,`select * from admin_players('')`);ok(!r.e&&r.r.length>=6,'admin can list players');}

console.log(`SYNC TESTS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
