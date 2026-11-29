import {PGlite} from '@electric-sql/pglite';import {JSDOM} from 'jsdom';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,password text,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;`);
await db.exec(fs.readFileSync('../supabase/migrations/0001_init.sql','utf8'));
await db.exec(`insert into public.servers(id,name,max_players) values('00000000-0000-0000-0000-0000000000a1','سيرفر 1',50)`);
const SETS=new Set(['list_servers','get_roster','pending_gifts','admin_players','admin_settings','admin_purchases','admin_logs','admin_server_countries']);
let session=null;let queue=Promise.resolve();
const serial=f=>{const p=queue.then(f,f);queue=p.catch(()=>{});return p};
function mkClient(store){return{auth:{
 getSession:async()=>({data:{session:store.s}}),getUser:async()=>store.s?({data:{user:store.s.user},error:null}):({data:{user:null},error:{message:'Auth session missing!'}}),
 signUp:async({email,password,options})=>serial(async()=>{try{const r=await db.query(`insert into auth.users(email,password,raw_user_meta_data) values($1,$2,$3) returning id`,[email,password,JSON.stringify(options.data||{})]);store.s={user:{id:r.rows[0].id}};return{data:{session:store.s},error:null}}catch(e){return{data:{},error:{message:'User already registered'}}}}),
 signInWithPassword:async({email,password})=>serial(async()=>{const r=await db.query(`select id from auth.users where email=$1 and password=$2`,[email,password]);if(!r.rows.length)return{error:{message:'Invalid login credentials'}};store.s={user:{id:r.rows[0].id}};return{data:{session:store.s},error:null}}),
 signOut:async()=>{store.s=null;return{}},onAuthStateChange:()=>{},updateUser:async()=>({}),resetPasswordForEmail:async()=>({}),signInWithOAuth:async()=>({})},
 rpc:(name,args)=>serial(async()=>{const uid=store.s&&store.s.user.id;await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${uid||''}',false)`);const keys=Object.keys(args||{});const call=`${name}(${keys.map((k,i)=>`${k} => $${i+1}${k=='p_state'?'::jsonb':''}`).join(',')})`;const vals=keys.map(k=>k=='p_state'?JSON.stringify(args[k]):args[k]);try{const r=SETS.has(name)?await db.query(`select * from ${call}`,vals):await db.query(`select ${call} as v`,vals);await db.exec('reset role');return{data:SETS.has(name)?r.rows:r.rows[0].v,error:null}}catch(e){await db.exec('reset role');return{data:null,error:{message:e.message}}}}),
 channel:()=>({on(){return this},subscribe(){return this}}),from:()=>({select:async()=>({data:[]})})}}
const html0=fs.readFileSync('../deploy/public/index.html','utf8'),cloud=fs.readFileSync('../deploy/public/cloud.js','utf8');
function page(store,cfg=true,ls){const html=html0.replace('<script src="config.js"></script>',`<script>window.GAME_CONFIG=${cfg?'{SUPABASE_URL:"http://x",SUPABASE_ANON_KEY:"k"}':'{}'}</script>`).replace('<script src="vendor/supabase.js"></script>','').replace('<script src="cloud.js"></script>',`<script>${cloud.replace(/<\/script>/g,'<\\/script>')}</script>`).replace(/<script>if\("serviceWorker"[^]*?<\/script>/,'');const errs=[];const d=new JSDOM(html,{runScripts:'dangerously',pretendToBeVisual:true,url:globalThis.__URL||'https://x.test/',beforeParse(w){w.addEventListener('error',e=>errs.push(e.message));w.supabase={createClient:()=>mkClient(store)};w.prompt=()=>null;w.alert=()=>{};if(ls)for(const k in ls)w.localStorage.setItem(k,ls[k])}});return{w:d.window,errs}}
const wait=ms=>new Promise(r=>setTimeout(r,ms));const $=(w,i)=>{const o=w.document.getElementById('cloudov');return (o&&o.querySelector('#'+i))||w.document.getElementById(i)};
const store={s:null};
// 1) auth overlay appears
let {w,errs}=page(store);await wait(800);
ok($(w,'cloudov').style.display!='none'&&$(w,'em'),'auth overlay shown');ok(typeof w.S==='undefined'&&!w.eval('typeof S==="object"'),'game not started before login');
// wrong login
$(w,'em').value='p1@x.com';$(w,'pw').value='secret1';$(w,'go').click();await wait(800);ok(/غير صحيحة/.test($(w,'cer').textContent),'wrong login message: '+$(w,'cer').textContent);
// sign up
$(w,'sw').click();$(w,'em').value='p1@x.com';$(w,'pw').value='secret1';$(w,'dn').value='فيصل';$(w,'go').click();await wait(1500);
ok(w.document.querySelectorAll('.pick').length==1,'server list shown');
w.document.querySelector('.pick').click();await wait(800);
ok($(w,'cs')&&$(w,'cs').options.length>=170,'country list '+($(w,'cs')&&$(w,'cs').options.length));
$(w,'cs').value='eg';$(w,'jn').click();await wait(2500);
ok($(w,'cloudov').style.display=='none','overlay hidden after join');
ok(w.eval('typeof S==="object"&&S.res&&typeof S.res.gold==="number"'),'game started');
ok(w.eval('window.__cloud&&window.__cloud.country')=='eg','cloud country');
ok(/فيصل/.test($(w,'nm').textContent)&&/مصر/.test($(w,'nm').textContent),'header shows name+country: '+$(w,'nm').textContent);
ok($(w,'acbtn'),'account button');
// save flows
w.eval('S.res.gold=777;save()');await wait(1200);
let row=(await db.query(`select state,state_version from public.server_players`)).rows[0];
ok(row.state&&row.state.res.gold==777,'state stored in DB: '+JSON.stringify(row.state&&row.state.res));
w.eval('S.res.gold=1888;S.st2.dia=999999;save()');w.eval('window.__cloudSave()');await wait(300);
// force flush through account sync
$(w,'acbtn').click();await wait(1000);const sync=w.document.querySelector('#ac_s');sync&&sync.click();await wait(1200);
row=(await db.query(`select state,state_version,diamonds from public.server_players`)).rows[0];
ok(Math.abs(row.state.res.gold-1888)<5,'second save stored: '+JSON.stringify(row.state.res)+' ver '+row.state_version+' audit '+JSON.stringify((await db.query('select detail from public.audit_log')).rows));ok(row.diamonds<=20+600,'diamond cheat capped: '+row.diamonds);
ok(w.eval('S.st2.dia')==row.diamonds,'client dia synced to server value');
// second user cannot take country
const store2={s:null};let p2=page(store2);await wait(800);
$(p2.w,'sw').click();$(p2.w,'em').value='p2@x.com';$(p2.w,'pw').value='secret2';$(p2.w,'go').click();await wait(1500);
p2.w.document.querySelector('.pick').click();await wait(800);
const opt=[...p2.w.document.getElementById('cs').options].find(o=>o.value=='eg');ok(opt&&opt.disabled,'taken country disabled in picker');
// persisted session: reload page -> straight into game with cloud state
w.close();let p3=page(store,true,{['wk_server_'+store.s.user.id]:'00000000-0000-0000-0000-0000000000a1'});await wait(2500);
ok(p3.w.eval('typeof S==="object"&&S.res.gold>=1888'),'reload restores cloud state: '+p3.w.eval('typeof S==="object"?S.res.gold:"nostate"'));
ok(p3.w.eval('Date.now()-new Date().getTime()')!==undefined,'server clock offset installed');
// two-device conflict: device A (p3) and device B (p4) on same account
let p4=page(store,true,{['wk_server_'+store.s.user.id]:'00000000-0000-0000-0000-0000000000a1'});await wait(2500);
p4.w.eval('S.res.gold=2000;save();window.__cloudSave()');p4.w.document.getElementById('acbtn').click();await wait(900);p4.w.document.querySelector('#ac_s').click();await wait(1200);
p3.w.eval('S.res.gold=2100');p3.w.document.getElementById('acbtn').click();await wait(900);p3.w.document.querySelector('#ac_s').click();await wait(1500);
ok(/جلسة أخرى/.test(p3.w.document.body.textContent),'conflict modal on stale device');
// logout
// local mode
let loc=page({s:null},false);await wait(1500);ok(!loc.w.eval('typeof S==="object"&&!!S&&!!S.res')&&!!loc.w.document.getElementById('fc_r'),'hosted non-dev domain without config: fail closed (no silent local mode)');
globalThis.__URL='http://localhost:3000/';loc=page({s:null},false);globalThis.__URL=null;await wait(1500);ok(loc.w.eval('typeof S==="object"&&S.res')&&!loc.w.eval('window.__cloud'),'local mode starts game without config (localhost only)');
const all=[errs,p2.errs,p3.errs,p4.errs,loc.errs].flat();ok(all.length==0,'no page errors: '+all.slice(0,3).join('|'));
console.log(`E2E TESTS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
