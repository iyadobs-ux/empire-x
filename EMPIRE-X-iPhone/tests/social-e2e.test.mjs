import {PGlite} from '@electric-sql/pglite';import {JSDOM} from 'jsdom';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,password text,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;`);
for(const f of['0001_init','0002_infra_checks','0003_social','0004_hardening','0008_security_hardening'])await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
const S1='00000000-0000-0000-0000-0000000000a1';
await db.exec(`insert into public.servers(id,name,max_players) values('${S1}','سيرفر 1',50)`);
const SETS=new Set(['list_servers','get_roster','pending_gifts','admin_players','admin_settings','admin_purchases','admin_logs','admin_server_countries','my_channels','fetch_messages','list_friends','list_blocks','search_players','get_offers','my_deliveries','my_offers','admin_reports','admin_report_context','admin_sanctions']);
let queue=Promise.resolve();const serial=f=>{const p=queue.then(f,f);queue=p.catch(()=>{});return p};
const hub=[];
async function asUser(uid,sql,vals){await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${uid}',false)`);try{return await db.query(sql,vals||[])}finally{await db.exec('reset role')}}
function mkClient(store){return{auth:{getSession:async()=>({data:{session:store.s}}),getUser:async()=>store.s?({data:{user:store.s.user},error:null}):({data:{user:null},error:{message:'Auth session missing!'}}),signOut:async()=>{store.s=null;return{}},onAuthStateChange:()=>{}},
 rpc:(name,args)=>serial(async()=>{const uid=store.s&&store.s.user.id;await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${uid||''}',false)`);const keys=Object.keys(args||{});const call=`${name}(${keys.map((k,i)=>`${k} => $${i+1}${k=='p_state'?'::jsonb':k=='p_payload'||k=='p_counter'?'::jsonb':''}`).join(',')})`;const vals=keys.map(k=>(k=='p_state'||k=='p_payload'||k=='p_counter')?JSON.stringify(args[k]):args[k]);try{const r=SETS.has(name)?await db.query(`select * from ${call}`,vals):await db.query(`select ${call} as v`,vals);await db.exec('reset role');return{data:SETS.has(name)?r.rows:r.rows[0].v,error:null}}catch(e){await db.exec('reset role');return{data:null,error:{message:e.message}}}}),
 channel:()=>{const h=[];const ch={on(t,cfg,cb){h.push({cfg,cb});return ch},subscribe(cb){hub.push({uid:store.s.user.id,h,seen:{m:0,o:{},f:{},d:new Set()},init:false});cb&&cb('SUBSCRIBED');return ch}};return ch},from:()=>({select:async()=>({data:[]})})}}
// emulated Realtime: pushes only rows the subscriber can see through RLS
async function pump(){for(const e of hub){await serial(async()=>{const emit=(table,type,row)=>e.h.filter(x=>x.cfg.table==table&&(x.cfg.event=='*'||x.cfg.event==type)).forEach(x=>x.cb({new:row,eventType:type}));
 const m=(await asUser(e.uid,`select * from public.messages where id>$1 order by id`,[e.seen.m])).rows;for(const r of m){e.seen.m=r.id;if(e.init)emit('messages','INSERT',r)}
 const o=(await asUser(e.uid,`select * from public.offers`)).rows;for(const r of o){const prev=e.seen.o[r.id];if(prev!==r.status){e.seen.o[r.id]=r.status;if(e.init)emit('offers',prev===undefined?'INSERT':'UPDATE',r)}}
 const f=(await asUser(e.uid,`select * from public.friendships`)).rows;for(const r of f){const k=r.a+r.b;if(e.seen.f[k]!==r.status){const pr=e.seen.f[k];e.seen.f[k]=r.status;if(e.init)emit('friendships',pr===undefined?'INSERT':'UPDATE',r)}}
 const d=(await asUser(e.uid,`select * from public.deliveries where claimed_at is null`)).rows;for(const r of d){if(!e.seen.d.has(r.id)){e.seen.d.add(r.id);if(e.init)emit('deliveries','INSERT',r)}}
 e.init=true})}}
setInterval(()=>pump().catch(()=>{}),120);
const html0=fs.readFileSync('../deploy/public/index.html','utf8'),cloud=fs.readFileSync('../deploy/public/cloud.js','utf8'),social=fs.readFileSync('../deploy/public/social.js','utf8');
const esc=s=>s.replace(/<\/script>/g,'<\\/script>');
function page(store,ls){const html=html0.replace('<script src="config.js"></script>',`<script>window.GAME_CONFIG={SUPABASE_URL:"http://x",SUPABASE_ANON_KEY:"k"}</script>`).replace('<script src="vendor/supabase.js"></script>','').replace('<script src="cloud.js"></script>',`<script>${esc(cloud)}</script>`).replace('<script src="social.js"></script>',`<script>${esc(social)}</script>`).replace(/<script>if\("serviceWorker"[^]*?<\/script>/,'');const errs=[],toasts=[];const d=new JSDOM(html,{runScripts:'dangerously',pretendToBeVisual:true,url:'https://x.test/',beforeParse(w){w.addEventListener('error',e=>errs.push(e.message+' '+(e.error&&e.error.stack?e.error.stack.split('\n').slice(0,3).join('/'):'')));w.supabase={createClient:()=>mkClient(store)};w.prompt=()=>null;w.alert=()=>{};w.confirm=()=>true;for(const k in ls)w.localStorage.setItem(k,ls[k])}});return{w:d.window,errs,toasts}}
const wait=ms=>new Promise(r=>setTimeout(r,ms));
// ---- seed 3 real accounts (auth.users) who joined the server and saved state
const U=[];for(const [e,n,c] of[['u1@x.com','فيصل','sa'],['u2@x.com','منى','eg'],['u3@x.com','سالم','ae'],['adm@x.com','الإدارة','sa']]){const r=await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[e,JSON.stringify({name:n})]);U.push({id:r.rows[0].id,c,n})}
await db.exec(`update public.profiles set is_admin=true where id='${U[3].id}'`);
for(const u of U.slice(0,3)){await asUser(u.id,`select join_server($1,$2)`,[S1,u.c])}
await db.exec(`update public.game_settings set value='0' where key='gift_min_age_hours'`);
const stores=U.map(u=>({s:{user:{id:u.id}}}));
const boot=async i=>{const p=page(stores[i],{['wk_server_'+stores[i].s.user.id]:S1});await wait(2200);p.w.toast=t=>p.toasts.push(t);return p};
let P=[await boot(0),await boot(1),await boot(2)];
const $=(p,i)=>p.w.document.getElementById(i);const q=(p,s)=>p.w.document.querySelector(s);const qa=(p,s)=>[...p.w.document.querySelectorAll(s)];
const click=async(p,s,ms=400)=>{const e=q(p,s);if(!e){if(s=='[data-a=back]'){await wait(ms);return}throw new Error('missing '+s)}e.dispatchEvent(new p.w.MouseEvent('click',{bubbles:true}));await wait(ms)};
const say=async(p,t,ms=500)=>{$(p,'sc-in').value=t;await click(p,'[data-a=send]',ms)};
const save=async(i,res)=>{await P[i].w.eval(`Object.assign(S.res,${JSON.stringify(res)});save()`);await P[i].w.eval('window.__cloudSave()');await wait(100);await P[i].w.eval('(async()=>{})()')};
for(const [i,r] of[[0,{gold:9000,food:5000,wood:100}],[1,{gold:9000,food:100,wood:5000}],[2,{gold:500}]]){P[i].w.eval(`Object.assign(S.res,${JSON.stringify(r)});S.pub&&0;save();`)}
// force cloud flush via account sync button
for(let i=0;i<3;i++){await click(P[i],'#acbtn',900);const s=q(P[i],'#ac_s');if(s)await click(P[i],'#ac_s',900)}
ok(P.every(p=>$(p,'sc-fab')),'chat icon present for all three players');
ok(P.every(p=>p.errs.length==0),'no JS errors at boot: '+P.map(p=>p.errs.join('|')).join(' ; '));
ok(P.every(p=>p.w.eval('typeof socApply==="function"&&typeof socMod==="function"')),'game hooks installed');
// ---- public chat realtime
await click(P[0],'#sc-fab');ok($(P[0],'sc-p').className=='on','panel opens');ok($(P[0],'sc-p').getAttribute('dir')=='rtl','RTL panel');
const rows=qa(P[0],'.sc-row[data-a=open]');ok(rows.length>=4,'channel list: public/trade/diplomacy/official ('+rows.length+')');
await click(P[0],'.sc-row[data-a=open][data-ch^="pub:"]',700);
await say(P[0],'السلام عليكم يا ملوك');
ok(q(P[0],'.sc-m.me .bd')&&/السلام عليكم/.test(q(P[0],'.sc-m.me .bd').textContent),'sender sees own message');ok(qa(P[0],'.sc-m').length==1,'message appears once (no duplicate after realtime echo)');
await wait(500);
ok($(P[1],'sc-bg').style.display!='none'&&$(P[1],'sc-bg').textContent=='1','unread badge on player 2 (realtime): '+$(P[1],'sc-bg').textContent);
ok($(P[2],'sc-bg').textContent=='1','unread badge on player 3');
ok(P[1].toasts.some(t=>/السلام/.test(t)),'player 2 got instant notification');
await click(P[1],'#sc-fab');await click(P[1],'.sc-row[data-a=open][data-ch^="pub:"]',700);
let mm=q(P[1],'.sc-m:not(.me)');ok(mm&&/فيصل/.test(mm.textContent)&&/السعودية/.test(mm.textContent)&&/🇸🇦/.test(mm.textContent)&&/م\d|Lv/.test(mm.textContent)&&/[\d٠-٩]{2}:[\d٠-٩]{2}/.test(mm.textContent),'message shows name, flag, country, level, time: '+(mm&&mm.querySelector('.mt').textContent));
ok($(P[1],'sc-bg').style.display=='none'||$(P[1],'sc-bg').textContent=='0','badge cleared after reading');
await say(P[0],'رسالة ثانية مباشرة');await wait(700);
ok(qa(P[1],'.sc-m').length==2&&/ثانية مباشرة/.test(P[1].w.document.getElementById('sc-b').textContent),'open chat updates live on player 2');
// reply
await click(P[1],'#sc-b .sc-m:not(.me) [data-a=reply]');await say(P[1],'وعليكم السلام ورحمة الله');await wait(500);
ok(/↩︎/.test(P[1].w.document.getElementById('sc-b').innerHTML)&&(await db.query(`select count(*)::int c from public.messages where reply_to is not null`)).rows[0].c==1,'reply stored and shown');
// links / filter feedback
await say(P[1],'زوروا http://x.com');ok(P[1].toasts.some(t=>/الروابط/.test(t)),'link rejection explained to user');
// translation hidden without service
ok(!q(P[1],'[data-a=tr]'),'translate button hidden when no translation service is configured');
// mute: player 3 mutes public → no toast, no counted badge
await click(P[2],'#sc-fab');await click(P[2],'.sc-row[data-a=open][data-ch^="pub:"]',600);await click(P[2],'[data-a=mute]');await click(P[2],'[data-a=back]',500);
const t3=P[2].toasts.length;await say(P[0],'بعد الكتم').catch(()=>{});
// player 0 is on public chat view? ensure open
await wait(500);
// ---- profile sheet and DM
await click(P[0],'[data-a=back]');await click(P[0],'.sc-row[data-a=open][data-ch^="pub:"]',600);
await click(P[0],'.sc-m:not(.me) .nm',700);
const sheet=q(P[0],'.sc-md');ok(sheet&&/منى/.test(sheet.textContent)&&/مصر/.test(sheet.textContent)&&/EX-\d{8}/.test(sheet.textContent),'profile sheet: name, country, public id');
ok(/القوة المعلنة/.test(sheet.textContent)&&!/9000|5000|gold/.test(sheet.textContent),'profile shows declared power only (no secret resources)');
for(const a of['dm','fadd','oform','oinv','visit','blk','repu'])ok(q(P[0],`.sc-md [data-a=${a}]`),'profile action present: '+a);
await click(P[0],'.sc-md [data-a=dm]',900);
ok(/✉️/.test(q(P[0],'#sc-h b').textContent),'DM chat opens');
await say(P[0],'رسالة خاصة جدًا',700);
await wait(400);
ok($(P[1],'sc-bg').textContent>='1'&&P[1].toasts.some(t=>/خاصة جدًا/.test(t)),'player 2 notified of private message');
console.log('T3',JSON.stringify(P[2].toasts.slice(t3)),P[2].w.eval('JSON.stringify(__social._ui.chans.map(c=>[c.channel.slice(0,4),c.muted]))'));ok(P[2].toasts.length==t3&&!P[2].w.eval('JSON.stringify(__social._ui.chans)').includes('dm:'),'player 3 sees nothing of the private chat and muted channel gave no toast');
ok((await asUser(U[2].id,`select count(*)::int c from public.messages where channel like 'dm:%'`)).rows[0].c==0,'player 3 cannot even select DM rows (RLS)');
// ---- friend request via profile
await click(P[0],'[data-a=back]');await click(P[0],'.sc-row[data-a=open][data-ch^="pub:"]',600);
await click(P[2],'#sc-fab');await click(P[2],'.sc-row[data-a=open][data-ch^="pub:"]',600);await say(P[2],'أهلًا من سالم',600);
await click(P[0],'.sc-m:not(.me) .nm',200).catch(()=>{});
const nms=qa(P[0],'.sc-m .nm').filter(e=>/سالم/.test(e.textContent));await wait(600);
const nm2=qa(P[0],'.sc-m .nm').filter(e=>/سالم/.test(e.textContent))[0];ok(!!nm2,'player 1 sees player 3 message live');
nm2.dispatchEvent(new P[0].w.MouseEvent('click',{bubbles:true}));await wait(700);
await click(P[0],'.sc-md [data-a=fadd]',900);
await wait(500);
ok(P[2].toasts.some(t=>/طلب صداقة/.test(t))&&P[2].w.eval('__social._ui.friends.some(f=>f.rel==="incoming")'),'player 3 got instant friend-request notification');
await click(P[2],'[data-a=back]',500);await click(P[2],'[data-a=tab][data-t=friends]',700);
ok(qa(P[2],'[data-a=facc]').length==1,'incoming request shown with accept button');
await click(P[2],'[data-a=facc]',900);await wait(400);
ok((await db.query(`select status from public.friendships`)).rows.some(r=>r.status=='accepted'),'friendship accepted in DB');
await click(P[0],'[data-a=back]',500);await click(P[0],'[data-a=tab][data-t=friends]',800);
ok(/سالم/.test($(P[0],'sc-b').textContent)&&/<span class="sc-dot/.test($(P[0],'sc-b').innerHTML),'player 1 friends list shows friend with presence dot');
// search
$(P[0],'sc-q').value='eg';await click(P[0],'[data-a=search]',700);ok(/منى/.test($(P[0],'sc-res').textContent),'search by country finds player');
// ---- interactive offer wired into game state
const f0=P[0].w.eval('S.res.food'),w0=P[0].w.eval('S.res.wood'),f1=P[1].w.eval('S.res.food'),w1=P[1].w.eval('S.res.wood');
await click(P[0],'[data-a=tab][data-t=chats]');await click(P[0],`.sc-row[data-a=open][data-ch^="dm:"]`,800);
await click(P[0],'[data-a=offer]',400);const kk=q(P[0],'#of-k');kk.value='res_sale';kk.dispatchEvent(new P[0].w.Event('change'));
q(P[0],'#o-gr').value='food';q(P[0],'#o-ga').value='2000';q(P[0],'#o-wr').value='wood';q(P[0],'#o-wa').value='1000';
await click(P[0],'.sc-md [data-a=osend]',1200);
ok((await db.query(`select status from public.offers where kind='res_sale'`)).rows[0]?.status=='pending','offer stored pending');
await wait(600);
ok(P[1].toasts.some(t=>/عرض جديد/.test(t)),'recipient notified of the offer');
await click(P[1],'[data-a=back]',300).catch(()=>{});await click(P[1],'[data-a=close]',200).catch(()=>{});await click(P[1],'#sc-fab');
await click(P[1],'.sc-row[data-a=open][data-ch^="dm:"]',900);
ok(q(P[1],'[data-a=oa]')&&q(P[1],'[data-a=or]')&&q(P[1],'[data-a=oc]'),'interactive card with accept / reject / negotiate buttons');
await click(P[1],'[data-a=oa]',1500);await wait(900);
ok((await db.query(`select status from public.offers where kind='res_sale'`)).rows[0].status=='accepted','offer accepted in DB');
const f1b=P[1].w.eval('S.res.food'),w1b=P[1].w.eval('S.res.wood'),f0b=P[0].w.eval('S.res.food'),w0b=P[0].w.eval('S.res.wood');
ok(Math.abs(f1b-f1-2000)<150&&Math.abs(w1-w1b-1000)<150,`buyer state updated by real game logic: food ${f1}->${f1b}, wood ${w1}->${w1b}`);
ok(Math.abs(f0-f0b-2000)<150&&Math.abs(w0b-w0-1000)<150,`seller state updated (escrow + payment): food ${f0}->${f0b}, wood ${w0}->${w0b}`);
ok(/✅/.test($(P[1],'sc-b').textContent),'card shows accepted state');
// double click safety: cannot accept twice
const dcount=(await db.query(`select count(*)::int c from public.deliveries where reason='res_sale'`)).rows[0].c;
await P[1].w.eval(`__social._R("respond_offer",{p_offer:"${(await db.query(`select id from public.offers where kind='res_sale'`)).rows[0].id}",p_action:"accept"}).catch(()=>{})`);await wait(300);
ok((await db.query(`select count(*)::int c from public.deliveries where reason='res_sale'`)).rows[0].c==dcount,'second accept creates no extra deliveries');
// ---- treaty links into game
await click(P[0],'[data-a=offer]',400);const k2=q(P[0],'#of-k');k2.value='trade';k2.dispatchEvent(new P[0].w.Event('change'));await click(P[0],'.sc-md [data-a=osend]',1200);
await wait(600);await click(P[1],'[data-a=oa]',1500).catch(()=>{});await wait(900);
ok(P[1].w.eval('socN("trade")')==1&&P[0].w.eval('socN("trade")')==1,'trade agreement applied in both game states');
ok(P[1].w.eval('socMod("exp")')>1&&P[1].w.eval('wmod("exp")')>0,'treaty affects economy modifier: exp x'+P[1].w.eval('socMod("exp").toFixed(3)'));
// ---- block
await click(P[1],'[data-a=back]',500);await click(P[1],'.sc-row[data-a=open][data-ch^="pub:"]',700);
const nm1=qa(P[1],'.sc-m:not(.me) .nm').filter(e=>/فيصل/.test(e.textContent))[0];nm1.dispatchEvent(new P[1].w.MouseEvent('click',{bubbles:true}));await wait(700);
await click(P[1],'.sc-md [data-a=blk]',1000);
ok((await db.query(`select count(*)::int c from public.blocks`)).rows[0].c==1,'block stored');
const tt=P[0].toasts.length;await click(P[0],'[data-a=back]',300);await click(P[0],`.sc-row[data-a=open][data-ch^="dm:"]`,700).catch(()=>{});await say(P[0],'هل تسمعني؟',700);
ok(P[0].toasts.slice(tt).some(t=>/لا يمكن التواصل/.test(t)),'blocked sender gets clear error');
// ---- report
await click(P[2],'[data-a=back]',300);await click(P[2],'[data-a=tab][data-t=chats]',500);await click(P[2],'.sc-row[data-a=open][data-ch^="pub:"]',700);P[2].w.prompt=()=>'إساءة';
await click(P[2],'#sc-b .sc-m:not(.me) [data-a=rep]',900);
ok((await db.query(`select count(*)::int c from public.reports`)).rows[0].c==1,'report reaches DB');
// ---- language toggle
await click(P[2],'[data-a=back]',300);await click(P[2],'[data-a=tab][data-t=me]',900);await click(P[2],'[data-a=lang]',400);
ok($(P[2],'sc-p').getAttribute('dir')=='ltr'&&/Chats|Social hub/.test($(P[2],'sc-p').textContent),'English / LTR mode');await click(P[2],'[data-a=lang]',300);
// ---- persistence: player 2 logs out (window closed) and returns later
P[1].w.close();await wait(200);P[1]=await boot(1);await click(P[1],'#sc-fab');await click(P[1],'.sc-row[data-a=open][data-ch^="pub:"]',900);
ok(qa(P[1],'.sc-m').length>=2&&/وعليكم السلام/.test($(P[1],'sc-b').textContent)&&/أهلًا من سالم/.test($(P[1],'sc-b').textContent)&&!/السلام عليكم يا ملوك/.test($(P[1],'sc-b').textContent),'history persists after re-login; blocked sender stays hidden ('+qa(P[1],'.sc-m').length+' msgs)');
// ---- pagination
await db.exec(`insert into public.messages(channel,server_id,sender,sname,cc,lvl,body,client_id) select 'pub:${S1}','${S1}','${U[2].id}','سالم','ae',3,'قديمة '||g,'bulk'||g from generate_series(1,60) g`);
await click(P[1],'[data-a=back]',400);await click(P[1],'.sc-row[data-a=open][data-ch^="pub:"]',900);
ok(qa(P[1],'.sc-m').length<=31&&q(P[1],'[data-a=older]'),'loads only the latest page first ('+qa(P[1],'.sc-m').length+')');
await click(P[1],'[data-a=older]',900);ok(qa(P[1],'.sc-m').length>40,'older page loaded on demand ('+qa(P[1],'.sc-m').length+')');
ok(P.every(p=>p.errs.length==0),'no JS errors during the whole run: '+P.map(p=>p.errs.join('|')).join(' ; '));
console.log(`SOCIAL E2E: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
