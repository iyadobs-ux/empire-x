// تدقيق أمني نشط على المخطط الكامل (0001–0016) بأدوار حقيقية: اللاعب A يهاجم بيانات اللاعب B والإدارة
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',created_at timestamptz default now(),last_sign_in_at timestamptz);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role; create publication supabase_realtime;
create schema vault; create table vault.secrets(id uuid primary key default gen_random_uuid(),name text unique,secret text,description text); create view vault.decrypted_secrets as select id,name,secret decrypted_secret from vault.secrets;
create function vault.create_secret(s text,n text,d text) returns uuid language sql as $$ insert into vault.secrets(name,secret,description) values(n,s,d) returning id $$; revoke all on schema vault from public;`);
for(const f of fs.readdirSync('../supabase/migrations').sort())await db.exec(fs.readFileSync('../supabase/migrations/'+f,'utf8'));
const mk=async(e,n)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[e,JSON.stringify({name:n})])).rows[0].id;
const as=async(u,sql,p,aal='aal1')=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u||''}',false), set_config('request.jwt.claims','${JSON.stringify({sub:u,aal})}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec(`reset role; select set_config('request.jwt.claim.sub','',false)`)}};
const anon=async(sql)=>{await db.exec('reset role; set role anon');try{return{r:(await db.query(sql)).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
const denied=r=>!!r.e||(r.r&&r.r[0]&&(r.r[0].n===0||r.r[0].n==='0'));
const q1=async(s,p)=>(await db.query(s,p||[])).rows[0];
await db.exec(`insert into public.servers(name,max_players) values('S',174)`);const S=(await q1(`select id from public.servers limit 1`)).id;
const A=await mk('a@x.com','A'),B=await mk('b@x.com','B'),C=await mk('c@x.com','C');
await db.query(`insert into public.server_players(server_id,user_id,country_id,state) values($1,$2,'sa','{"res":{"gold":100,"food":100,"wood":100,"stone":100,"iron":100}}'),($1,$3,'jo','{"res":{"gold":999,"food":100,"wood":100,"stone":100,"iron":100}}')`,[S,A,B]);
// --- عزل البيانات
ok((await as(A,`select count(*)::int n from public.server_players where user_id=$1`,[B])).r?.[0]?.n===0||(await as(A,`select count(*)::int n from public.server_players where user_id=$1`,[B])).e,'T1 لا قراءة تقدم لاعب آخر');
let r=await as(A,`update public.server_players set state=jsonb_set(state,'{res,gold}','99999999') where user_id=$1`,[A]);ok(!!r.e,'T2 لا تعديل مباشر للرصيد: '+(r.e||'').slice(0,40));
r=await as(A,`update public.profiles set is_admin=true where id=$1`,[A]);ok(!!r.e,'T3 لا ترقية ذاتية إلى مسؤول');
r=await as(A,`update public.profiles set display_name='hacked' where id=$1 returning 1`,[B]);ok(!!r.e||!r.r.length,'T19 لا تعديل اسم لاعب آخر');
r=await as(A,`update public.profiles set banned=false,warnings=0 where id=$1`,[A]);ok(!!r.e,'T21 لا رفع حظر ذاتي');
r=await as(A,`insert into public.purchases(user_id,product_id,amount_sar,status) values($1,'x',1,'paid')`,[A]);ok(!!r.e,'T20 لا شراء مزيف');
for(const t of ['admin_members','admin_audit','notify_email_log','signup_notify_queue','error_log','audit_log','game_settings','purchases','econ_ledger']){r=await as(A,`select count(*)::int n from public.${t}`);ok(!!r.e||r.r[0].n===0,'T14 لا قراءة جدول حساس: '+t)}
r=await as(A,`select count(*)::int n from vault.decrypted_secrets`);ok(!!r.e,'T17 لا قراءة Vault');
r=await as(A,`select count(*)::int n from public.admin_live_signals`);ok(!!r.e||r.r[0].n===0,'T18 الإشارات للمسؤولين فقط');
// --- الإدارة
for(const f of ['admin_dashboard(7)','admin_stats()','admin_players(\'\')',`admin_send_gift('${A}','${S}','x','{"gold":1000000}'::jsonb)`,`admin_adjust_resources('${A}','${S}','gold',100000,'x','op1')`,'admin_live_stats()','admin_errors(null,10)','admin_name_maps()',`admin_set_setting('econ_enforce_shares','1'::jsonb)`]){r=await as(A,`select public.${f} v`);ok(!!r.e,'T4 دالة إدارية مرفوضة للاعب: '+f.split('(')[0])}
r=await as(A,`select public.signup_notify_claim(null) v`);ok(/permission denied/.test(r.e||''),'T16 دوال الإشعار مرفوضة');
r=await as(A,`select public.admin_bootstrap_owner('a@x.com') v`);ok(/permission denied/.test(r.e||''),'لا تعيين مالك عبر API');
// --- الحفظ والاقتصاد
r=await as(A,`select public.save_state($1,'{"res":{"gold":1e12,"food":100,"wood":100,"stone":100,"iron":100}}'::jsonb,1,0) v`,[S]);
const g=(await q1(`select (state->'res'->>'gold')::numeric g from public.server_players where user_id=$1`,[A])).g;ok(Number(g)<1e9,'T7 حفظ رصيد غير منطقي يُرفض أو يُقص ('+(r.e?'رفض':JSON.stringify(r.r[0].v).slice(0,80))+') الرصيد='+g);
r=await as(A,`select public.save_state($1,'{"res":{"gold":"NaN","food":-5,"wood":100,"stone":100,"iron":100}}'::jsonb,2,0) v`,[S]);const st=(await q1(`select state from public.server_players where user_id=$1`,[A])).state;ok(st.res.gold!=='NaN'&&Number(st.res.food)>=0,'NaN/قيم سالبة لا تُخزَّن');
r=await as(A,`select public.save_state($1,'{"res":{"gold":100}}'::jsonb,99,0) v`,[B]);ok(!!r.e||(r.r[0].v&&r.r[0].v.ok===false),'لا حفظ في سيرفر لم ينضم إليه/لحساب آخر');
ok((await q1(`select (state->'res'->>'gold')::numeric g from public.server_players where user_id=$1`,[B])).g==999,'رصيد B لم يتأثر');
r=await as(A,`select public.join_server($1,'jo',null) v`,[S]);{const cc=await q1(`select string_agg(user_id::text||':'||country_id,',') x, count(*) filter (where country_id='jo')::int jo from public.server_players where server_id=$1`,[S]);ok(cc.jo===1&&(await q1(`select country_id c from public.server_players where user_id=$1`,[A])).c==='sa','T12 لاعب منضم لا يستولي على دولة محجوزة (دولته باقية، والدولة المحجوزة لصاحبها)')}
r=await as(C,`select public.join_server($1,'jo',null) v`,[S]);ok(!!r.e,'T12b لاعب جديد لا يحجز دولة محجوزة: '+(r.e||'').slice(0,40));
r=await as(A,`select public.trade_stock($1,'t1','cars',-5,'buy',1,null) v`,[S]);ok(!!r.e||r.r[0].v?.ok===false,'T13 لا كمية سالبة في التداول');
r=await as(A,`select public.trade_stock($1,'t2','cars',2147483647,'buy',1,null) v`,[S]);ok(!!r.e||r.r[0].v?.ok===false,'كمية ضخمة مرفوضة');
r=await as(A,`select public.claim_gift(gen_random_uuid()) v`);ok(!!r.e||r.r[0].v?.ok===false,'لا استلام هدية غير موجودة');
// --- الخصوصية وIDOR
r=await as(A,`select public.get_profile($1,$2) v`,[B,S]);ok(!r.e&&!JSON.stringify(r.r[0].v).includes('@'),'T8 ملف لاعب آخر بلا بريد');
r=await as(A,`select * from public.search_players('B',$1)`,[S]);ok(!r.e&&!JSON.stringify(r.r).includes('@x.com'),'T9 البحث بلا بريد');
r=await as(A,`select count(*)::int n from public.search_players($1,null)`,["''; drop table public.profiles; --"]);ok(!!(await q1(`select to_regclass('public.profiles') t`)).t,'T10 حقن SQL لا يؤثر (الجداول سليمة)');
r=await as(A,`select public.chan_ok($1,'dm:'||$1||':'||$2,false) v`,[B,C]);ok(!!r.e||r.r[0].v===false,'T11 chan_ok لا يكشف صلاحيات لاعب آخر');
r=await as(C,`select public.chan_ok($1,'pub:'||$2,false) v`,[B,S]);ok(!!r.e||r.r[0].v===false,'T11b chan_ok لا يكشف عضوية لاعب آخر في سيرفر (لاعب خارج السيرفر يسأل) ');
r=await as(A,`select public.kick_member($1,$2) v`,[S,B]);ok(!!r.e,'لا طرد من تحالف بلا صلاحية');
r=await as(A,`select public.respond_offer(gen_random_uuid(),'accept',null) v`);ok(!!r.e||r.r[0].v?.ok===false,'لا رد على عرض لا يخصه');
r=await as(A,`select public.add_to_group(gen_random_uuid(),$1) v`,[C]);ok(!!r.e,'لا إضافة لمجموعة لا يملكها');
r=await as(A,`select public.fetch_messages('dm:'||least($1::text,$2::text)||':'||greatest($1::text,$2::text),null,10) v`,[B,C]);ok(!!r.e||!(r.r[0].v||[]).length,'لا قراءة محادثة خاصة بين لاعبين آخرين');
// --- الزائر
for(const f of ['load_state(null)','save_state(null,\'{}\'::jsonb,1,0)','list_servers()','admin_live_stats()','heartbeat()','my_notifications(null)']){r=await anon(`select public.${f}`);ok(!!r.e,'الزائر مرفوض: '+f.split('(')[0])}
r=await anon(`select public.game_status() v`);ok(!r.e,'الزائر: حالة اللعبة فقط (عامة)');
// --- XSS: الأسماء تُخزَّن كنص وتُعرض عبر textContent/esc في الواجهة (فحص ثابت)
const game=fs.readFileSync('../deploy/public/social.js','utf8');ok(/function esc\(/.test(game)&&!/innerHTML\s*=\s*[^;]*\.(body|name)\b(?![^;]*esc\()/.test(game.replace(/esc\([^)]*\)/g,'')),'XSS: المحادثة والأسماء تمر عبر esc()');
console.log(`AUDIT-SECURITY: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
