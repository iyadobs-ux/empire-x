// اختبار في متصفح Chrome حقيقي عبر خادم ويب، مع Postgres حقيقي (pglite) خلف عميل Supabase تجريبي
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';import http from 'http';import path from 'path';
import {createRequire} from 'module';const require=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/');const {chromium}=require('playwright');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};globalThis.__sum=()=>pass+' passed, '+fail+' failed';
const ROOT=process.argv[2]||'../deploy/public';
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,password text,raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',created_at timestamptz default now(),last_sign_in_at timestamptz);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;`);
for(const f of['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_server_capacity','0006_economy_guard','0007_stock_performance','0008_security_hardening','0009_trade_input_validation','0010_admin_rbac','0011_admin_ops','0012_live_content','0013_admin_business','0014_admin_fixes','0015_admin_live','0016_signup_notifications','0017_admin_account_counts','0018_admin_finance_gating','0019_flags_missions_errors','0020_capacity_175'])await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
await db.exec(`insert into public.servers(id,name,max_players) values('00000000-0000-0000-0000-0000000000a1','سيرفر 1',50)`);
const SETS=new Set(['list_servers','get_roster','pending_gifts','my_channels','fetch_messages','admin_reports','admin_players','admin_settings','admin_purchases','admin_logs','admin_server_countries','admin_sanctions','list_friends','list_blocks','search_players','get_offers','my_deliveries','my_offers']);
let q=Promise.resolve();const serial=f=>{const p=q.then(f,f);q=p.catch(()=>{});return p};
const mt={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.svg':'image/svg+xml','.png':'image/png','.webmanifest':'application/manifest+json'};
const b64=o=>Buffer.from(JSON.stringify(o)).toString('base64url');
const jwt=(id,aal)=>b64({alg:'none',typ:'JWT'})+'.'+b64({sub:id,role:'authenticated',aud:'authenticated',aal:aal||'aal1',amr:[{method:aal==='aal2'?'totp':'password',timestamp:Math.floor(Date.now()/1000)}],session_id:'s-'+id,exp:Math.floor(Date.now()/1000)+3600})+'.x';
const SESS_BY_ID=new Map();const sess=(id,email,meta,aal)=>(SESS_BY_ID.set(id,[email,meta,aal]),{access_token:jwt(id,aal),token_type:'bearer',expires_in:3600,expires_at:Math.floor(Date.now()/1000)+3600,refresh_token:'r'+id,user:{id,aud:'authenticated',role:'authenticated',email,user_metadata:meta||{},app_metadata:{},created_at:new Date().toISOString()}});
const aalOf=rq=>{try{return JSON.parse(Buffer.from((rq.headers.authorization||'').replace('Bearer ','').split('.')[1],'base64url').toString()).aal||'aal1'}catch(e){return 'aal1'}};
const uidOf=rq=>{try{return JSON.parse(Buffer.from((rq.headers.authorization||'').replace('Bearer ','').split('.')[1],'base64url').toString()).sub}catch(e){return null}};
const J=(rs,code,o)=>{rs.writeHead(code,{'content-type':'application/json','access-control-allow-origin':'*'});rs.end(JSON.stringify(o))};
const rpcCalls={n:0};const FAKE={factors:{},mfaEnrolls:[],confirm:false,google:false,autoconfirm:true,confirmed:new Set(),recover:[],authorize:[],pwUpdates:[]};globalThis.__FAKE=FAKE;
const srv=http.createServer(async(rq,rs)=>{const url=new URL(rq.url,'http://x');let u=decodeURIComponent(url.pathname);
 if(u.startsWith('/auth/v1/')||u.startsWith('/rest/v1/')){let body='';for await(const c of rq)body+=c;const bj=body?JSON.parse(body):{};
  if(rq.method=='OPTIONS'){rs.writeHead(204,{'access-control-allow-origin':'*','access-control-allow-headers':'*','access-control-allow-methods':'*'});return rs.end()}
  if(u=='/auth/v1/settings')return J(rs,200,{external:{email:true,google:FAKE.google},disable_signup:false,mailer_autoconfirm:!FAKE.confirm});
  if(u=='/auth/v1/signup'){const r=await node('signup',bj.email,bj.password,bj.data);if(r.error)return J(rs,422,{code:422,msg:'User already registered'});if(FAKE.confirm)return J(rs,200,{...sess(r.id,bj.email,bj.data).user,identities:[{id:r.id}]});FAKE.confirmed.add(bj.email);return J(rs,200,sess(r.id,bj.email,bj.data))}
  if(u=='/auth/v1/token'){if(bj&&bj.grant_type=='refresh_token'||/grant_type=refresh_token/.test(rq.url||'')){const id=String(bj&&bj.refresh_token||'').slice(1),x=SESS_BY_ID.get(id);if(x)return J(rs,200,sess(id,x[0],x[1],x[2]));return J(rs,400,{error:'invalid_grant',error_description:'Invalid Refresh Token'})}const r=await node('signin',bj.email,bj.password);if(r.error)return J(rs,400,{error:'invalid_grant',error_description:'Invalid login credentials'});if(FAKE.confirm&&!FAKE.confirmed.has(bj.email))return J(rs,400,{error:'invalid_grant',error_code:'email_not_confirmed',error_description:'Email not confirmed',msg:'Email not confirmed'});return J(rs,200,sess(r.id,bj.email))}
  if(u=='/auth/v1/recover'){FAKE.recover.push(bj.email);return J(rs,200,{})}
  if(u=='/auth/v1/user'&&rq.method=='PUT'){const id=uidOf(rq);if(bj.password){await db.query(`update auth.users set password=$1 where id=$2`,[bj.password,id]);FAKE.pwUpdates.push(id)}return J(rs,200,sess(id,'x').user)}
  if(u=='/auth/v1/factors'&&rq.method=='POST'){const id=uidOf(rq);FAKE.issuers=(FAKE.issuers||[]);FAKE.issuers.push(bj.issuer||'');if((FAKE.factors[id]||[]).some(f=>f.friendly_name===bj.friendly_name))return J(rs,422,{code:422,error_code:'mfa_factor_name_conflict',msg:'A factor with the friendly name "'+bj.friendly_name+'" for this user already exists'});const f={id:'f-'+id.slice(0,8)+'-'+((FAKE.factors[id]||[]).length+1),factor_type:'totp',friendly_name:bj.friendly_name,status:'unverified',created_at:new Date().toISOString(),updated_at:new Date().toISOString()};
   (FAKE.factors[id]=FAKE.factors[id]||[]).push(f);FAKE.mfaEnrolls.push(id);return J(rs,200,{...f,type:'totp',totp:{qr_code:'data:image/svg+xml;utf-8,'+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><rect width="10" height="10"/></svg>'),secret:'JBSWY3DPEHPK3PXP',uri:'otpauth://totp/EMPIRE%20X?secret=JBSWY3DPEHPK3PXP'}})}
  {const dm=u.match(/^\/auth\/v1\/factors\/([^/]+)$/);if(dm&&rq.method=='DELETE'){const id=uidOf(rq);FAKE.unenrolls=(FAKE.unenrolls||0)+1;FAKE.factors[id]=(FAKE.factors[id]||[]).filter(f=>f.id!==dm[1]);return J(rs,200,{id:dm[1]})}}
  let mm=u.match(/^\/auth\/v1\/factors\/([^/]+)\/(challenge|verify)$/);
  if(mm&&mm[2]=='challenge')return J(rs,200,{id:'ch-'+Date.now(),type:'totp',expires_at:Math.floor(Date.now()/1000)+300});
  if(mm&&mm[2]=='verify'){const id=uidOf(rq);if(bj.code!=='123456')return J(rs,422,{code:422,error_code:'mfa_verification_failed',msg:'Invalid TOTP code entered'});(FAKE.factors[id]||[]).forEach(f=>{if(f.id===mm[1])f.status='verified'});return J(rs,200,sess(id,'x',{},'aal2'))}
  if(u=='/auth/v1/user'){const id=uidOf(rq);return J(rs,200,{...sess(id,'x').user,factors:FAKE.factors[id]||[]})}
  if(u=='/auth/v1/logout'){rs.writeHead(204);return rs.end()}
  if(u.startsWith('/rest/v1/rpc/')){rpcCalls.n++;const r=await node('rpc',u.split('/').pop(),bj,uidOf(rq),aalOf(rq));if(r.error)return J(rs,400,{message:r.error.message,code:'P0001',details:null,hint:null});return J(rs,200,r.data===undefined?null:r.data)}
  if(u=='/rest/v1/servers'&&rq.method=='GET'){const id=uidOf(rq);const rr=await node('rpc','__select_servers',{},id);return J(rs,200,rr.data||[])}
  if(u=='/auth/v1/authorize'){FAKE.authorize.push(url.search);rs.writeHead(200,{'content-type':'text/html'});return rs.end('<h1>google</h1>')}
  return J(rs,200,[])}
 if(u.endsWith('/'))u+='index.html';const f=path.resolve(ROOT+u);if(!fs.existsSync(f)||fs.statSync(f).isDirectory()){rs.writeHead(404);return rs.end('nf')}rs.writeHead(200,{'content-type':mt[path.extname(f)]||'application/octet-stream'});fs.createReadStream(f).pipe(rs)}).listen(0);
const port=srv.address().port;
const MOCK=`window.supabase={createClient:function(){var R=function(n,a){return window.__node('rpc',n,a,(JSON.parse(localStorage.getItem('mock_sess')||'null')||{user:{}}).user.id)};
return{auth:{getSession:async function(){return{data:{session:JSON.parse(localStorage.getItem('mock_sess')||'null')}}},
signUp:async function(o){var r=await window.__node('signup',o.email,o.password,o.options&&o.options.data);if(r.error)return{error:r.error};localStorage.setItem('mock_sess',JSON.stringify({user:{id:r.id}}));return{data:{session:{user:{id:r.id}}}}},
signInWithPassword:async function(o){var r=await window.__node('signin',o.email,o.password);if(r.error)return{error:r.error};localStorage.setItem('mock_sess',JSON.stringify({user:{id:r.id}}));return{data:{}}},
signOut:async function(){localStorage.removeItem('mock_sess');return{}},onAuthStateChange:function(){},updateUser:async function(){return{}},resetPasswordForEmail:async function(){return{}},signInWithOAuth:async function(){return{}}},
rpc:function(n,a){return R(n,a)},channel:function(){var c={on:function(){return c},subscribe:function(){return c}};return c},from:function(){return{select:async function(){return{data:[]}}}}}}};`;
async function node(kind,a,b,c,d){return serial(async()=>{
 if(kind=='signup'){try{const r=await db.query(`insert into auth.users(email,password,raw_user_meta_data) values($1,$2,$3) returning id`,[a,b,JSON.stringify(c||{})]);return{id:r.rows[0].id}}catch(e){return{error:{message:'User already registered'}}}}
 if(kind=='signin'){const r=await db.query(`select id from auth.users where email=$1 and password=$2`,[a,b]);return r.rows.length?{id:r.rows[0].id}:{error:{message:'Invalid login credentials'}}}
 if(a=='__select_servers'){try{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${c||''}',false)`);const r=await db.query(`select id,name,max_players,is_private,status,season,created_at from public.servers order by created_at`);await db.exec('reset role');return{data:r.rows}}catch(e){await db.exec('reset role');return{data:[]}}}
 const name=a,args=b||{},uid=c;await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${uid||''}',false), set_config('request.jwt.claims','${JSON.stringify({sub:uid||null,aal:d||'aal1'})}',false)`);const keys=Object.keys(args);const call=`${name}(${keys.map((k,i)=>`${k} => $${i+1}${['p_state','p_payload','p_counter'].includes(k)&&args[k]!==null&&typeof args[k]==='object'?'::jsonb':''}`).join(',')})`;const vals=keys.map(k=>(args[k]!==null&&typeof args[k]==='object')?JSON.stringify(args[k]):args[k]);
 // مثل PostgREST: الدوال STABLE/IMMUTABLE تُنفَّذ في معاملة للقراءة فقط
 const vol=(await db.query(`select provolatile v from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname=$1 limit 1`,[name])).rows[0]?.v;const ro=vol==='s'||vol==='i';
 try{if(ro)await db.exec('begin transaction read only');const r=SETS.has(name)?await db.query(`select * from ${call}`,vals):await db.query(`select ${call} as v`,vals);if(ro)await db.exec('commit');await db.exec('reset role');return{data:SETS.has(name)?r.rows:r.rows[0].v,error:null}}catch(e){if(ro)await db.exec('rollback').catch(()=>{});await db.exec('reset role');return{data:null,error:{message:e.message}}}})}
// ===== Realtime تجريبي (بروتوكول Phoenix 2.0.0): انضمام + نبض + postgres_changes لجدول الإشارات مع فحص RLS لكل مشترك
FAKE.realtime=false;FAKE.rtJoins=[];
{const {WebSocketServer}=(await import('module')).createRequire(import.meta.url)('ws');const wss=new WebSocketServer({noServer:true});const subs=new Set();
 srv.on('upgrade',(rq,sock,head)=>{if(!FAKE.realtime||!rq.url.startsWith('/realtime/v1/websocket')){sock.destroy();return}wss.handleUpgrade(rq,sock,head,ws=>wss.emit('connection',ws))});
 const dec=t=>{try{return JSON.parse(Buffer.from(String(t).split('.')[1],'base64url').toString())}catch(e){return {}}};
 wss.on('connection',ws=>{ws.on('message',raw=>{let m;try{m=JSON.parse(String(raw))}catch(e){return}const [jr,ref,topic,ev,pl]=m;const reply=(r)=>ws.send(JSON.stringify([jr,ref,topic,'phx_reply',{status:'ok',response:r||{}}]));
  if(topic==='phoenix'&&ev==='heartbeat')return reply();
  if(ev==='phx_join'){const pc=((pl&&pl.config&&pl.config.postgres_changes)||[]).map((c,i)=>({id:1000+i+Math.floor(Math.random()*1e6),...c}));const sub={ws,jr,topic,pc,claims:dec(pl&&pl.access_token)};subs.add(sub);FAKE.rtJoins.push(topic);(FAKE.rtClaims=FAKE.rtClaims||[]).push(topic+':'+(sub.claims.aal||'none'));ws.on('close',()=>subs.delete(sub));return reply({postgres_changes:pc})}
  if(ev==='access_token'){for(const x of subs)if(x.ws===ws&&x.topic===topic)x.claims=dec(pl&&pl.access_token);return}
  if(ev==='phx_leave'){for(const x of [...subs])if(x.ws===ws&&x.topic===topic)subs.delete(x);return reply()}})});
 let last=null;FAKE.rtSent=0;
 setInterval(async()=>{if(!FAKE.realtime)return;let rows;try{rows=await serial(async()=>(await db.query(`select topic,ver,at from public.admin_live_signals`)).rows)}catch(e){return}
  const cur=Object.fromEntries(rows.map(r=>[r.topic,String(r.ver)]));if(last){for(const r of rows){if(last[r.topic]===String(r.ver))continue;
   for(const x of subs){const hit=x.pc.filter(c=>c.table==='admin_live_signals');if(!hit.length||x.ws.readyState!==1)continue;
    // RLS: هل يرى هذا المشترك الصف؟ (بنفس صلاحيات رمزه)
    let can=false;await serial(async()=>{try{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${x.claims.sub||''}',false), set_config('request.jwt.claims','${JSON.stringify({sub:x.claims.sub||null,aal:x.claims.aal||'aal1'})}',false)`);can=(await db.query(`select 1 from public.admin_live_signals where topic=$1`,[r.topic])).rows.length>0}catch(e){}finally{await db.exec('reset role')}});
    if(!can)continue;FAKE.rtSent++;x.ws.send(JSON.stringify([null,null,x.topic,'postgres_changes',{ids:hit.map(c=>c.id),data:{schema:'public',table:'admin_live_signals',commit_timestamp:new Date().toISOString(),eventType:'UPDATE',type:'UPDATE',new:{topic:r.topic,ver:Number(r.ver),at:r.at},old:{},columns:[],errors:null}}]))}}}last=cur},400);
 FAKE.rtKick=()=>{for(const c of wss.clients)c.terminate()}}
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
async function mk(vp,cfg=true){const ctx=await b.newContext({viewport:vp||{width:390,height:844},serviceWorkers:'block'});const p=await ctx.newPage();const errs=[],bad=[];
 p.on('pageerror',e=>errs.push(e.message));p.on('console',m=>{if(m.type()=='error'&&!/WebSocket|realtime|404|status of 400/i.test(m.text()))errs.push('console:'+m.text())});p.on('response',r=>{if(r.status()>=400&&!/realtime/.test(r.url()))bad.push(r.status()+' '+r.url())});
 if(cfg){await p.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:'window.GAME_CONFIG={SUPABASE_URL:"http://localhost:'+port+'",SUPABASE_ANON_KEY:"anon",GOOGLE:false};'}))}
 return{ctx,p,errs,bad}}
const stat=p=>p.evaluate(()=>{const m=document.getElementById('main')||document.querySelector('main')||document.body;return{len:(document.getElementById('v')||m).innerText.length,title:document.title,body:document.body.innerText.length,sv:typeof S}});
const blank=async p=>{return p.evaluate(()=>{const c=[...document.body.children].filter(e=>e.id!='cloudov'&&e.offsetHeight>0);return c.map(e=>e.id+':'+e.offsetHeight).join(',')})};
export{ok,mk,stat,blank,port,db,node,b,srv};
if(process.argv[3]!='lib'){
 
 const url=`http://localhost:${port}/`;
 const C='#cloudov ';
 async function signup(p,email,name,cc){await p.goto(url);await p.waitForTimeout(1200);await p.click(C+'#sw');await p.fill(C+'#em',email);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn',name);await p.click(C+'#go');await p.waitForTimeout(1200);await p.click(C+'.pick');await p.waitForTimeout(600);await p.selectOption(C+'#cs',cc);await p.click(C+'#jn');await p.waitForTimeout(3000)}
 const health=async(p,tag)=>{const r=await p.evaluate(()=>{const v=document.getElementById('v')||document.getElementById('main');return{tab:S.tab,len:v?v.innerText.length:-1,sv:typeof S,fab:!!document.getElementById('sc-fab'),ov:getComputedStyle(document.getElementById('cloudov')).display}});return r};
 // 1) حساب جديد
 let {ctx,p,errs,bad}=await mk();await signup(p,'new@x.com','فيصل','eg');
 let h=await health(p);ok(!errs.length&&h.len>200&&h.fab,'حساب جديد: المحتوى ظاهر ('+JSON.stringify(h)+') '+errs.join('|'));
 // 2) تجول في كل الشاشات
 const tabs=await p.evaluate(()=>[...document.querySelectorAll('.tab,[data-tab],nav button,#tabs button,.nav button')].length);
 const names=await p.evaluate(()=>{try{return typeof TABS!="undefined"?TABS.map(t=>t[0]||t.id):[]}catch(e){return[]}});console.log('tabs',tabs,names.slice(0,40));
 await p.evaluate(()=>{S.res.gold=5000;save()});await p.waitForTimeout(500);
 // حفظ سحابي ثم إعادة تحميل = حساب سابق
 await p.evaluate(()=>window.__cloudSave());await p.evaluate(()=>document.getElementById('acbtn').click());await p.waitForTimeout(800);await p.click('#ac_s').catch(()=>{});await p.waitForTimeout(1200);
 console.log('saved rows',JSON.stringify((await db.query(`select state_version version,(state->'res'->>'gold') g from public.server_players`)).rows));
 await p.screenshot({path:'/tmp/b_a.png'});
 await p.reload();await p.waitForTimeout(3000);h=await health(p);console.log('RELOAD',JSON.stringify(h),errs);
 ok(h.len>200&&h.fab&&!errs.length,'حساب سابق بعد إعادة التحميل: المحتوى ظاهر');
 // محاولة تلاعب: موارد خيالية تُرفض ويُسجَّل الرفض ولا تنهار اللعبة
 await p.evaluate(()=>{S.start=5;S.res.gold=-5;save()});await p.evaluate(()=>document.getElementById('acbtn').click());await p.waitForTimeout(500);await p.click('#ac_s').catch(()=>0);await p.waitForTimeout(1500);
 const vv=(await db.query(`select violations,(state->'res'->>'gold')::numeric g from public.server_players`)).rows[0];
 ok(vv.violations>=1&&vv.g>=0,'تلاعب بالموارد: رُفض وسُجّلت المخالفة والحالة المحفوظة سليمة '+JSON.stringify(vv));
 ok((await db.query(`select count(*)::int c from public.audit_log where action='save_rejected'`)).rows[0].c>=1,'سجل التدقيق يحتفظ بمحاولة الغش');
 ok(await p.evaluate(()=>document.getElementById('main').innerText.length>200),'اللعبة تستمر بعد الرفض');
 await p.screenshot({path:'/tmp/b_b.png'});
 await ctx.close();
 console.log(`BROWSER: ${pass} passed, ${fail} failed`);await b.close();srv.close();process.exit(0)}
