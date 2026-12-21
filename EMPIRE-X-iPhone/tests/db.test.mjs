import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
const db=new PGlite();let pass=0,fail=0;
const ok=(c,m)=>{if(c){pass++}else{fail++;console.log('FAIL',m)}};
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;`);
await db.exec(fs.readFileSync('../supabase/migrations/0001_init.sql','utf8'));await db.exec(fs.readFileSync('../supabase/migrations/0002_infra_checks.sql','utf8'));await db.exec(fs.readFileSync('../supabase/migrations/0003_social.sql','utf8'));await db.exec(fs.readFileSync('../supabase/migrations/0004_hardening.sql','utf8'));for(const m of['0005_server_capacity','0006_economy_guard','0007_stock_performance','0008_security_hardening','0009_trade_input_validation','0010_admin_rbac','0011_admin_ops','0012_live_content','0013_admin_business','0014_admin_fixes','0015_admin_live','0016_signup_notifications'])await db.exec(fs.readFileSync('../supabase/migrations/'+m+'.sql','utf8'));
await db.exec(`insert into public.servers(id,name,max_players) values('00000000-0000-0000-0000-0000000000a1','S1',2),('00000000-0000-0000-0000-0000000000a2','Priv',5)`);
await db.exec(`update public.servers set is_private=true,join_code='abc' where name='Priv'`);
const S1='00000000-0000-0000-0000-0000000000a1',S2='00000000-0000-0000-0000-0000000000a2';
const U=[];for(const e of['a@x.com','b@x.com','c@x.com','admin@x.com']){const r=await db.query(`insert into auth.users(email) values($1) returning id`,[e]);U.push(r.rows[0].id)}
await db.exec(`update public.profiles set is_admin=true where id='${U[3]}'`);
const as=async(u,sql,params)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false)`);try{const r=await db.query(sql,params);await db.exec('reset role');return{r:r.rows}}catch(e){await db.exec('reset role');return{e:e.message}}};
const anon=async(sql)=>{await db.exec(`reset role; set role anon; select set_config('request.jwt.claim.sub','',false)`);try{const r=await db.query(sql);await db.exec('reset role');return{r:r.rows}}catch(e){await db.exec('reset role');return{e:e.message}}};
// ملاحظة (0142/F4): admin_set_setting صارت بثلاثة وسائط (مفتاح، قيمة، سبب≥3 أحرف) ومفاتيحها من قائمة معتمدة (KEY_NOT_ALLOWED بدل UNKNOWN_SETTING).
// هذا الاختبار يعمل على مخطط قديم (pglite) لا يضم 0142؛ لذلك الدالة المساعدة تكتشف عدد الوسائط وتنادي العقد المناسب. العقد اللاحق مغطّى كاملًا في tests/v2-sec-hardening.pg16.sh.
const setSql=async(k,v)=>{const n=(await db.query("select coalesce(max(pronargs),2)::int n from pg_proc where proname='admin_set_setting'")).rows[0].n;return n>=3?`select public.admin_set_setting('${k}','${v}'::jsonb,'اختبار آلي')`:`select public.admin_set_setting('${k}','${v}'::jsonb)`};
// profiles created by trigger
ok((await db.query('select count(*)::int c from public.profiles')).rows[0].c==4,'trigger profiles');
// join & uniqueness
let r=await as(U[0],`select join_server($1,'sa')`,[S1]);ok(!r.e,'join a '+r.e);
r=await as(U[1],`select join_server($1,'sa')`,[S1]);ok(r.e&&r.e.includes('COUNTRY_TAKEN'),'country unique: '+JSON.stringify(r));
r=await as(U[1],`select join_server($1,'eg')`,[S1]);ok(!r.e,'join b '+r.e);
r=await as(U[2],`select join_server($1,'us')`,[S1]);ok(r.e&&r.e.includes('SERVER_FULL'),'capacity');
r=await as(U[2],`select join_server($1,'us','bad')`,[S2]);ok(r.e&&r.e.includes('BAD_CODE'),'private code');
r=await as(U[2],`select join_server($1,'us','abc')`,[S2]);ok(!r.e,'private ok '+r.e);
r=await as(U[0],`select join_server($1,'sa')`,[S1]);ok(r.r&&r.r[0].join_server.rejoin===true,'rejoin');
r=await as(U[3],`select join_server($1,'U1','abc')`,[S2]);ok(r.e&&r.e.includes('BAD_COUNTRY'),'bad country '+JSON.stringify(r));
r=await as(U[0],`select taken_countries($1)`,[S1]);ok(r.r[0].taken_countries.length==2,'taken');
r=await anon(`select * from public.server_players`);ok(r.e,'anon cannot read players');
r=await anon(`select join_code from public.servers`);ok(r.e,'anon cannot read join_code');
r=await as(U[0],`select join_code from public.servers`);ok(r.e,'user cannot read join_code');r=await as(U[0],`select id,name from public.servers`);ok(!r.e&&r.r.length==1,'user can read public columns '+JSON.stringify(r));
// private server listing hidden
r=await as(U[0],`select * from list_servers()`);ok(r.r.length==1,'private hidden from non-members');
r=await as(U[2],`select * from list_servers()`);ok(r.r.length==2,'private visible to member');
// direct writes blocked
r=await as(U[0],`update public.server_players set diamonds=99999`);ok(r.e,'direct update blocked');
r=await as(U[0],`update public.profiles set is_admin=true where id='${U[0]}'`);ok(r.e,'self-promote blocked');
r=await as(U[0],`insert into public.servers(name) values('x')`);ok(r.e,'user create server blocked');
r=await as(U[0],`select * from public.audit_log`);ok(r.e,'audit hidden');
// load / save
r=await as(U[0],`select load_state($1)`,[S1]);ok(r.r[0].load_state.version==0&&r.r[0].load_state.dia==20,'load new');
const now=Date.now(),st=(g,dia,extra={})=>({res:{gold:g,food:500},last:Date.now(),start:now-1000,st2:{dia},...extra});
r=await as(U[0],`select save_state($1,$2::jsonb,0,10)`,[S1,JSON.stringify(st(600,20))]);ok(!r.e,'first save '+r.e);
r=await as(U[0],`select save_state($1,$2::jsonb,0,10)`,[S1,JSON.stringify(st(600,20))]);ok(r.e&&r.e.includes('VERSION_CONFLICT'),'stale version');
r=await as(U[0],`select save_state($1,$2::jsonb,1,11)`,[S1,JSON.stringify(st(9e9,20))]);ok((r.r&&r.r[0].save_state.rejected===true&&JSON.stringify(r.r[0].save_state.violations).includes('res_gold')),'resource cheat rejected (returns rejected, not exception)');
r=await as(U[0],`select save_state($1,$2::jsonb,1,11)`,[S1,JSON.stringify(st(20000,20))]);ok(!r.e,'normal growth ok '+r.e);
r=await as(U[0],`select save_state($1,$2::jsonb,2,11)`,[S1,JSON.stringify({...st(20000,20),last:Date.now()-3*3600*1000})]);ok((r.r&&r.r[0].save_state.rejected===true&&JSON.stringify(r.r[0].save_state.violations).includes('clock_skew')),'clock rewind '+JSON.stringify(r));
r=await as(U[0],`select save_state($1,$2::jsonb,2,11)`,[S1,JSON.stringify({...st(20000,20),start:5})]);ok((r.r&&r.r[0].save_state.rejected===true&&JSON.stringify(r.r[0].save_state.violations).includes('start_changed')),'start changed');
r=await as(U[0],`select save_state($1,$2::jsonb,2,11)`,[S1,JSON.stringify(st(-5,20))]);ok((r.r&&r.r[0].save_state.rejected===true&&JSON.stringify(r.r[0].save_state.violations).includes('bad_gold')),'negative');
// 0004: المخالفات تُحفظ فعلًا ويُسجَّل التدقيق، وتُعلَّم الحسابات بعد 5 مخالفات
{const v=(await db.query(`select violations,flagged from public.server_players where user_id='${U[0]}'`)).rows[0];ok(v.violations==4,'violations persisted (4 rejected saves): '+JSON.stringify(v));
const a=(await db.query(`select count(*)::int c from public.audit_log where action='save_rejected'`)).rows[0].c;ok(a==4,'audit_log kept rejected saves: '+a);
r=await as(U[0],`select save_state($1,$2::jsonb,2,11)`,[S1,JSON.stringify(st(9e9,20))]);const v2=(await db.query(`select violations,flagged from public.server_players where user_id='${U[0]}'`)).rows[0];ok(v2.violations==5&&v2.flagged===true&&r.r[0].save_state.flagged===true,'flagged after 5 violations');
await db.query(`update public.server_players set violations=0,flagged=false where user_id='${U[0]}'`);
ok((await db.query(`select count(*)::int c from public.servers where max_players>174`)).rows[0].c==0,'server capacity <= 174 countries')}
// diamonds: free daily cap 600
r=await as(U[0],`select save_state($1,$2::jsonb,2,11)`,[S1,JSON.stringify(st(20000,9999))]);ok(!r.e&&r.r[0].save_state.dia==620,'dia capped to 620: '+JSON.stringify(r));
r=await as(U[0],`select save_state($1,$2::jsonb,3,11)`,[S1,JSON.stringify(st(20000,5000))]);ok(!r.e&&r.r[0].save_state.dia==620,'dia no more free today: '+JSON.stringify(r));
r=await as(U[0],`select save_state($1,$2::jsonb,4,11)`,[S1,JSON.stringify(st(20000,520))]);ok(r.r[0].save_state.dia==520,'dia spend');
// purchases (service only) + idempotency
r=await as(U[0],`select credit_purchase('ref1','${U[0]}',null,'d100',3.99,100,'moyasar')`);ok(r.e,'user cannot credit purchases');
await db.exec('reset role; set role service_role');
let c1=(await db.query(`select credit_purchase('ref1','${U[0]}',null,'d100',3.99,100,'moyasar') v`)).rows[0].v;
let c2=(await db.query(`select credit_purchase('ref1','${U[0]}',null,'d100',3.99,100,'moyasar') v`)).rows[0].v;await db.exec('reset role');
ok(c1===true&&c2===false,'purchase idempotent');
r=await as(U[0],`select save_state($1,$2::jsonb,5,11)`,[S1,JSON.stringify(st(20000,520))]);ok(r.r[0].save_state.dia==620,'purchase kept after save (client stale dia): '+JSON.stringify(r));
// gifts
await as(U[3],`select admin_send_gift($1,$2,'هدية','{"dia":50,"gold":100}'::jsonb)`,[U[0],S1]);
r=await as(U[0],`select * from pending_gifts($1)`,[S1]);ok(r.r.length==1,'gift pending');
const gid=r.r[0].id;r=await as(U[0],`select claim_gift($1)`,[gid]);ok(!r.e,'claim');
r=await as(U[0],`select claim_gift($1)`,[gid]);ok(r.e&&r.e.includes('ALREADY'),'double claim blocked');
r=await as(U[1],`select claim_gift($1)`,[gid]);ok(r.e,'other user cannot claim');
// admin
r=await as(U[0],`select admin_stats()`);ok(r.e&&r.e.includes('FORBIDDEN'),'non-admin forbidden');
r=await as(U[3],`select admin_stats()`);ok(!r.e&&r.r[0].admin_stats.players==4,'admin stats '+JSON.stringify(r));
r=await as(U[3],`select admin_ban($1,true,'غش')`,[U[1]]);ok(!r.e,'ban');
r=await as(U[1],`select load_state($1)`,[S1]);ok(r.e&&r.e.includes('BANNED'),'banned cannot load');
r=await as(U[1],`select save_state($1,$2::jsonb,0,1)`,[S1,JSON.stringify(st(1,1))]);ok(r.e&&r.e.includes('BANNED'),'banned cannot save');
await as(U[3],`select admin_ban($1,false)`,[U[1]]);
r=await as(U[3],`select admin_create_server('S3',50,false,null)`);ok(!r.e,'create server');
r=await as(U[3],`select admin_post_feed($1,'اختبار')`,[S1]);ok(!r.e,'feed');
r=await as(U[0],`select * from server_feed where server_id='${S1}'`);ok(r.r.length>=3,'member sees feed '+r.r.length);
r=await as(U[2],`select * from server_feed where server_id='${S1}'`);ok(r.r.length==0,'non-member no feed');
r=await as(U[3],`select admin_create_event($1,'مهرجان',null,24)`,[S1]);ok(!r.e,'event');
r=await as(U[3],await setSql('res_max_hourly','1'));ok(!r.e,'setting');
r=await as(U[3],`select * from admin_logs('audit')`);ok(r.r.length>=5,'audit entries '+r.r.length);
r=await as(U[3],`select * from admin_players('')`);ok(r.r.length==4,'players list');
r=await as(U[0],`select get_roster($1)`,[S1]);ok(!r.e,'roster '+r.e);
r=await as(U[0],`select set_display_name('x')`);ok(r.e,'name length');
r=await as(U[0],`select set_display_name('القائد')`);ok(!r.e,'name ok');
// ===== infra checks (0002)
{let ver=(await as(U[0],`select load_state($1)`,[S1])).r[0].load_state.version;
const ST=(inf,gold=20000)=>({res:{gold,food:500},last:Date.now(),start:now-1000,st2:{dia:520},inf});
const P=(id,lv,eff=100,extra={})=>({c:'c0',id,lv,eff,share:100,op:'gov',st:1,inv:0,...extra});
const sv=async(inf,gold)=>{const x=await as(U[0],`select save_state($1,$2::jsonb,$3,11)`,[S1,JSON.stringify(ST(inf,gold)),ver]);if(x.r&&x.r[0].save_state.rejected)return{e:'REJECTED:'+x.r[0].save_state.violations.join(',')};if(!x.e)ver++;return x};
r=await sv({done:1,q:[],J:[],co:[],mb:1,P:{'c0|pow_gas':P('pow_gas',1,100,{inv:2000})}});ok(!r.e,'infra valid state saved '+r.e);
r=await sv({done:1,P:{'c0|pow_gas':P('pow_gas',11)}});ok(r.e&&r.e.includes('inf_level_range'),'level 11 rejected '+r.e);
r=await sv({done:1,P:{'c0|pow_gas':P('pow_gas',1,150)}});ok(r.e&&r.e.includes('inf_eff_range'),'eff 150 rejected');
r=await sv({done:1,P:{'c0|zzz':P('zzz',1)}});ok(r.e&&r.e.includes('inf_unknown_project'),'unknown project rejected');
r=await sv({done:1,P:{'c0|pow_gas':P('pow_gas',9,100,{inv:2000})}});ok(r.e&&r.e.includes('inf_levels_free'),'free levels without completions rejected '+r.e);
r=await sv({done:0,P:{'c0|pow_gas':P('pow_gas',1,100,{inv:2000})}});ok(r.e&&r.e.includes('inf_done_back'),'completed counter cannot go back');
r=await sv({done:50,P:{'c0|pow_gas':P('pow_gas',1,100,{inv:2000})}});ok(r.e&&r.e.includes('inf_done_jump'),'completed counter jump rejected');
r=await sv({done:1,J:[{sh:5}],P:{'c0|pow_gas':P('pow_gas',1,100,{inv:2000})}});ok(r.e&&r.e.includes('inf_joint_share'),'joint share out of range rejected');
r=await sv({done:1,q:[1,2,3,4,5],P:{'c0|pow_gas':P('pow_gas',1,100,{inv:2000})}});ok(r.e&&r.e.includes('inf_queue_len'),'queue length rejected');
r=await sv({done:1,ct:{a:{r:500}},P:{'c0|pow_gas':P('pow_gas',1,100,{inv:2000})}});ok(r.e&&r.e.includes('inf_rating'),'contractor rating range');
r=await sv({done:3,q:[],P:{'c0|pow_gas':P('pow_gas',2,100,{inv:4000}),'c1|road_hw':P('road_hw',1,95,{inv:1200,c:'c1'})}});ok(!r.e,'legit growth (+2 levels, +2 done) ok '+r.e);
r=await sv({done:4,P:{'c0|pow_gas':P('pow_gas',2,100,{inv:4000}),'c1|road_hw':P('road_hw',2,95,{inv:99999999,c:'c1'})}},5000);ok(r.e&&r.e.includes('inf_invest_exceeds'),'investment beyond resource limits rejected '+r.e);
r=await sv({done:3,P:{'c0|pow_gas':P('pow_gas',1,60,{inv:4000}),'c1|road_hw':P('road_hw',1,95,{inv:1200,c:'c1'})}});ok(!r.e,'downsize and decay allowed '+r.e);
}
console.log(`DB TESTS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
