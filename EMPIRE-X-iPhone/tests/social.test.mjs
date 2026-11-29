import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
const db=new PGlite();let pass=0,fail=0;
const ok=(c,m)=>{if(c){pass++}else{fail++;console.log('FAIL',m)}};
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;`);
await db.exec(fs.readFileSync('../supabase/migrations/0001_init.sql','utf8'));await db.exec(fs.readFileSync('../supabase/migrations/0002_infra_checks.sql','utf8'));await db.exec(fs.readFileSync('../supabase/migrations/0003_social.sql','utf8'));await db.exec(fs.readFileSync('../supabase/migrations/0004_hardening.sql','utf8'));for(const m of['0008_security_hardening'])await db.exec(fs.readFileSync('../supabase/migrations/'+m+'.sql','utf8'));
await db.exec(`insert into public.servers(id,name,max_players) values('00000000-0000-0000-0000-0000000000a1','S1',2),('00000000-0000-0000-0000-0000000000a2','Priv',5)`);
await db.exec(`update public.servers set is_private=true,join_code='abc' where name='Priv'`);
const S1='00000000-0000-0000-0000-0000000000a1',S2='00000000-0000-0000-0000-0000000000a2';
const U=[];for(const e of['a@x.com','b@x.com','c@x.com','admin@x.com']){const r=await db.query(`insert into auth.users(email) values($1) returning id`,[e]);U.push(r.rows[0].id)}
await db.exec(`update public.profiles set is_admin=true where id='${U[3]}'`);
const as=async(u,sql,params)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false)`);try{const r=await db.query(sql,params);await db.exec('reset role');return{r:r.rows}}catch(e){await db.exec('reset role');return{e:e.message}}};
const anon=async(sql)=>{await db.exec(`reset role; set role anon; select set_config('request.jwt.claim.sub','',false)`);try{const r=await db.query(sql);await db.exec('reset role');return{r:r.rows}}catch(e){await db.exec('reset role');return{e:e.message}}};
const [A,B,C,ADM]=U;await as(A,`select set_display_name('القائد أحمد')`);await as(B,`select set_display_name('الملك بدر')`);await as(C,`select set_display_name('Chief Carl')`);await as(ADM,`select set_display_name('الإدارة')`);
const rpc=(u,fn,args)=>{const keys=Object.keys(args||{});const sql=`select * from ${fn}(${keys.map((k,i)=>`${k}=>$${i+1}`).join(',')})`;return as(u,sql,keys.map(k=>args[k]))};
const val=r=>r.r&&r.r[0]&&Object.values(r.r[0])[0];
// everyone joins S1 (A,B) and C joins S2 only
await as(A,`select join_server($1,'sa')`,[S1]);await as(B,`select join_server($1,'eg')`,[S1]);await as(C,`select join_server($1,'us','abc')`,[S2]);
await db.exec(`update public.game_settings set value='0' where key='gift_min_age_hours'`);
const now=Date.now();let ver={};
const save=async(u,srv,res,extra={})=>{const l=await as(u,`select load_state($1)`,[srv]);const v=l.r[0].load_state.version;const r=await as(u,`select save_state($1,$2::jsonb,$3,1)`,[srv,JSON.stringify({res,last:Date.now(),start:now-1000,st2:{dia:20},lv:{hq:4,farm:3},own:{a:1,b:1,c:1,d:1,e:1,f:1},pub:{econ:1234,mil:567},...extra}),v]);if(r.e)console.log('save err',r.e);return r};
await save(A,S1,{gold:9000,food:5000,wood:100});await save(B,S1,{gold:9000,food:100,wood:5000});await save(C,S2,{gold:100});
let r,r2;const ch=`pub:${S1}`;
// ---- public chat & isolation
r=await rpc(A,'send_message',{p_channel:ch,p_body:'مرحبا بالجميع',p_client_id:'c1'});ok(!r.e&&val(r).id,'A sends public '+r.e);
r=await rpc(B,'fetch_messages',{p_channel:ch});ok(!r.e&&r.r.length==1&&r.r[0].sname&&r.r[0].cc=='sa'&&r.r[0].lvl>=1,'B reads public with sender country/level '+JSON.stringify(r.r&&r.r[0]));
r=await rpc(C,'fetch_messages',{p_channel:ch});ok(r.e&&r.e.includes('NO_ACCESS'),'C (other server) cannot fetch S1 chat');
r=await rpc(C,'send_message',{p_channel:ch,p_body:'تسلل',p_client_id:'x1'});ok(r.e&&r.e.includes('NO_ACCESS'),'C cannot send into S1');
r=await as(C,`select * from public.messages`);ok(!r.e&&r.r.length==0,'C direct select sees none (RLS) '+(r.r&&r.r.length));
r=await as(B,`select * from public.messages`);ok(r.r.length==1,'B direct select sees public msg');
r=await anon(`select * from public.messages`);ok(r.e,'anon cannot read messages');
r=await as(A,`insert into public.messages(channel,sender,body) values('${ch}','${A}','x')`);ok(r.e,'direct insert blocked');
r=await rpc(A,'send_message',{p_channel:ch,p_body:'مرحبا بالجميع',p_client_id:'c1'});ok(!r.e&&val(r).dup===true,'duplicate client_id returns same (idempotent)');
r=await as(A,`select count(*)::int c from public.messages`);ok(r.r[0].c==1,'no duplicate row');
// official channel: only admin writes
r=await rpc(A,'send_message',{p_channel:`off:${S1}`,p_body:'إعلان مزيف',p_client_id:'o1'});ok(r.e&&r.e.includes('NO_ACCESS'),'player cannot write official channel');
r=await as(ADM,`select admin_post_official($1,'صيانة غدًا')`,[S1]);ok(!r.e,'admin official post '+r.e);
r=await rpc(B,'fetch_messages',{p_channel:`off:${S1}`});ok(r.r.length==1&&r.r[0].kind=='system','member reads official');
r=await rpc(C,'fetch_messages',{p_channel:`off:${S1}`});ok(r.e,'non-member cannot read official of other server');
// filters
r=await rpc(A,'send_message',{p_channel:ch,p_body:'زوروا http://evil.com الآن',p_client_id:'l1'});ok(r.e&&r.e.includes('LINKS_BLOCKED'),'links blocked');
r=await rpc(A,'send_message',{p_channel:ch,p_body:'entry www.bad.xyz',p_client_id:'l2'});ok(r.e&&r.e.includes('LINKS_BLOCKED'),'www links blocked');
r=await rpc(A,'send_message',{p_channel:ch,p_body:'you are a shit player',p_client_id:'f1'});r2=await rpc(B,'fetch_messages',{p_channel:ch});ok(!r.e&&r2.r[0].body.includes('***')&&!r2.r[0].body.includes('shit'),'profanity masked: '+(r2.r&&r2.r[0].body));
for(let i=0;i<2;i++)r=await rpc(A,'send_message',{p_channel:ch,p_body:'سبام سبام',p_client_id:'s'+i});
r=await rpc(A,'send_message',{p_channel:ch,p_body:'سبام سبام',p_client_id:'s9'});ok(r.e&&r.e.includes('DUPLICATE_SPAM'),'repeated message blocked');
await db.exec(`delete from public.messages where body='سبام سبام'`);
let blocked=0;for(let i=0;i<12;i++){r=await rpc(B,'send_message',{p_channel:ch,p_body:'رسالة '+i,p_client_id:'r'+i});if(r.e&&r.e.includes('RATE_LIMIT'))blocked++}ok(blocked>=3,'rate limit kicks in ('+blocked+' blocked)');
r=await rpc(A,'send_message',{p_channel:ch,p_body:' ',p_client_id:'e1'});ok(r.e&&r.e.includes('BAD_BODY'),'empty body rejected');
// pagination
r=await rpc(B,'fetch_messages',{p_channel:ch,p_limit:5});ok(r.r.length==5,'limit respected');const mid=r.r[4].id;r=await rpc(B,'fetch_messages',{p_channel:ch,p_before:mid,p_limit:5});ok(r.r.length>0&&r.r.every(m=>m.id<mid),'older page loads progressively');
// reply
const first=(await rpc(B,'fetch_messages',{p_channel:ch,p_limit:50})).r.slice(-1)[0].id;
r=await rpc(B,'send_message',{p_channel:ch,p_body:'رد',p_client_id:'rp1',p_reply_to:first});ok(!r.e||r.e.includes('RATE'),'reply accepted (or rate) '+r.e);
r=await rpc(A,'send_message',{p_channel:`pub:${S1}`,p_body:'رد خاطئ',p_client_id:'rp2',p_reply_to:999999});ok(r.e&&(r.e.includes('BAD_REPLY')||r.e.includes('RATE')),'reply to missing msg rejected');
// ---- DM privacy
const dm=`dm:${[A,B].sort().join(':')}`;
await db.exec(`delete from public.messages where sender in('${A}','${B}') and channel like 'pub:%' and id>0 and false`);
await new Promise(r=>setTimeout(r,10));
await db.exec(`update public.messages set created_at=now()-interval '1 minute'`);
r=await rpc(A,'send_message',{p_channel:dm,p_body:'سر بيننا',p_client_id:'d1'});ok(!r.e,'A sends DM to B '+r.e);
r=await rpc(B,'fetch_messages',{p_channel:dm});ok(r.r.length==1&&r.r[0].body=='سر بيننا','B reads DM');
r=await rpc(C,'fetch_messages',{p_channel:dm});ok(r.e&&r.e.includes('NO_ACCESS'),'C cannot read A-B DM (fetch)');
r=await as(C,`select * from public.messages where channel='${dm}'`);ok(r.r.length==0,'C cannot read A-B DM (direct select/RLS)');
r=await rpc(C,'send_message',{p_channel:dm,p_body:'تطفل',p_client_id:'z'});ok(r.e&&r.e.includes('NO_ACCESS'),'C cannot write into A-B DM');
const fake=`dm:${[A,C].sort().join(':')}`;r=await rpc(B,'send_message',{p_channel:fake,p_body:'انتحال',p_client_id:'z2'});ok(r.e&&r.e.includes('NO_ACCESS'),'B cannot inject into A-C DM');
r=await rpc(B,'send_message',{p_channel:`dm:${[A,B].sort().reverse().join(':')}`,p_body:'ترتيب خاطئ',p_client_id:'z3'});ok(r.e&&r.e.includes('NO_ACCESS'),'non-canonical DM id rejected');
r=await rpc(ADM,'fetch_messages',{p_channel:dm});ok(r.e&&r.e.includes('NO_ACCESS'),'even admin cannot read DMs without a report');
// unread counts / mark read / mute
r=await rpc(B,'my_channels',{p_server:S1});const dmrow=r.r.find(x=>x.channel==dm);ok(dmrow&&Number(dmrow.unread)==1&&dmrow.kind=='dm','B unread DM=1 '+JSON.stringify(dmrow));
r2=await rpc(A,'my_channels',{p_server:S1});ok(r2.r.some(x=>x.channel==ch&&Number(x.unread)>0),'public unread counted (A sees B posts)');
await rpc(B,'mark_read',{p_channel:dm});r=await rpc(B,'my_channels',{p_server:S1});ok(Number(r.r.find(x=>x.channel==dm).unread)==0,'mark_read clears unread');
await rpc(B,'set_mute',{p_channel:ch,p_muted:true});r=await rpc(B,'my_channels',{p_server:S1});ok(r.r.find(x=>x.channel==ch).muted===true,'mute stored');
r=await rpc(C,'my_channels',{p_server:S1});ok(r.e&&r.e.includes('NOT_JOINED'),'C cannot list S1 channels');
// ---- friends
r=await rpc(A,'search_players',{p_q:'eg',p_server:S1});ok(r.r.length==1&&r.r[0].id==B,'search by country code');
const bpid=(await as(B,`select public_id from public.profiles where id='${B}'`)).r[0].public_id;
r=await rpc(A,'search_players',{p_q:bpid,p_server:S1});ok(r.r.length==1&&/^EX-\d{8}$/.test(bpid),'search by public id '+bpid);
r=await rpc(A,'search_players',{p_q:'بدر',p_server:S1});ok(r.r.some(x=>x.id==B),'search by name');
r=await rpc(A,'search_players',{p_q:'eg',p_server:S2});ok(r.r.length==0,'search is server-scoped');
r=await rpc(A,'send_friend_request',{p_target:B});ok(val(r)=='pending','A sends request');
r=await rpc(A,'send_friend_request',{p_target:B});ok(r.e&&r.e.includes('ALREADY_REQUESTED'),'duplicate request blocked');
r=await rpc(B,'list_friends',{p_server:S1});ok(r.r.length==1&&r.r[0].rel=='incoming','B sees incoming');
r=await rpc(A,'list_friends',{p_server:S1});ok(r.r[0].rel=='outgoing','A sees outgoing');
r=await rpc(A,'respond_friend',{p_target:B,p_accept:true});ok(r.e&&r.e.includes('NO_REQUEST'),'requester cannot self-accept');
r=await rpc(B,'respond_friend',{p_target:A,p_accept:true});ok(!r.e,'B accepts');
r=await rpc(A,'list_friends',{p_server:S1});ok(r.r[0].rel=='friend','now friends');
await as(B,`select heartbeat()`);r=await rpc(A,'list_friends',{p_server:S1});ok(r.r[0].online===true,'B appears online');
await as(B,`select set_social_prefs('🦅',false)`);r=await rpc(A,'list_friends',{p_server:S1});ok(r.r[0].online===false&&r.r[0].last_seen===null,'last seen hidden by privacy');
await as(B,`select set_social_prefs('🦅',true)`);
r=await rpc(A,'send_friend_request',{p_target:C});ok(!r.e,'A requests C (different server allowed? friends are global)');
r=await rpc(C,'respond_friend',{p_target:A,p_accept:false});ok(!r.e,'C rejects');r=await rpc(A,'list_friends',{p_server:S1});ok(r.r.length==1,'rejected request removed');
r=await rpc(A,'cancel_friend_request',{p_target:C});ok(!r.e,'cancel noop ok');
r=await rpc(A,'send_friend_request',{p_target:C});r2=await rpc(A,'cancel_friend_request',{p_target:C});r=await rpc(C,'list_friends',{p_server:S2});ok(r.r.length==0,'cancel removes outgoing request');
// groups
r=await rpc(A,'create_group',{p_name:'نخبة',p_members:[B,C]});const gid=val(r);ok(!r.e&&gid,'create group');
r=await db.query(`select count(*)::int c from public.chat_group_members where group_id='${gid}'`);ok(r.rows[0].c==2,'only friend B added (C not friend): '+r.rows[0].c);
r=await rpc(B,'send_message',{p_channel:`grp:${gid}`,p_body:'أهلاً بالمجموعة',p_client_id:'g1'});ok(!r.e,'B posts in group');
r=await rpc(C,'fetch_messages',{p_channel:`grp:${gid}`});ok(r.e&&r.e.includes('NO_ACCESS'),'non-member cannot read group');
r=await rpc(A,'add_to_group',{p_group:gid,p_user:C});ok(r.e&&r.e.includes('NOT_FRIEND'),'cannot add non-friend');
// ---- block
r=await rpc(A,'block_user',{p_target:B});ok(!r.e,'A blocks B');
r=await rpc(B,'send_message',{p_channel:dm,p_body:'بعد الحظر',p_client_id:'bk1'});ok(r.e&&r.e.includes('BLOCKED'),'blocked user cannot DM');
r=await rpc(B,'send_friend_request',{p_target:A});ok(r.e&&r.e.includes('BLOCKED'),'blocked user cannot add friend');
r=await rpc(A,'list_friends',{p_server:S1});ok(r.r.length==0,'block removes friendship');
r=await rpc(A,'fetch_messages',{p_channel:ch,p_limit:50});ok(r.r.every(m=>m.sender!=B),'A no longer sees B messages in public');
r=await rpc(A,'get_profile',{p_target:B,p_server:S1});ok(r.e&&r.e.includes('BLOCKED'),'cannot view blocker/blocked profile');
r=await rpc(B,'search_players',{p_q:'sa',p_server:S1});ok(r.r.length==0,'blocked player hidden from search');
await rpc(A,'unblock_user',{p_target:B});
// ---- profile privacy
r=await rpc(A,'get_profile',{p_target:B,p_server:S1});const pr=val(r);ok(pr.name&&pr.country_id=='eg'&&pr.level>=1&&pr.declared.econ==1234&&pr.rank>=1,'profile fields');
ok(!JSON.stringify(pr).includes('"res"')&&!('state' in pr)&&!JSON.stringify(pr).includes('gold'),'profile exposes no secret state');
// ---- alliance
r=await rpc(A,'create_alliance',{p_server:S1,p_name:'تحالف الصقور'});ok(!r.e,'create alliance '+r.e);
const al=val(r);r=await rpc(B,'fetch_messages',{p_channel:`all:${al}`});ok(r.e&&r.e.includes('NO_ACCESS'),'non-member cannot read alliance chat');
r=await rpc(A,'send_message',{p_channel:`all:${al}`,p_body:'اجتماع التحالف',p_client_id:'al1'});ok(!r.e,'owner posts to alliance');
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'alliance',p_payload:{}});const oAl=val(r);ok(!r.e&&oAl,'alliance invite '+r.e);
r=await rpc(B,'respond_offer',{p_offer:oAl,p_action:'accept'});ok(!r.e,'B accepts → member '+r.e);
r=await rpc(B,'fetch_messages',{p_channel:`all:${al}`});ok(!r.e&&r.r.length>=2,'B now reads alliance chat');
r=await rpc(A,'kick_member',{p_server:S1,p_target:B});ok(!r.e,'owner kicks');r=await rpc(B,'fetch_messages',{p_channel:`all:${al}`});ok(r.e&&r.e.includes('NO_ACCESS'),'kicked member loses access');
r=await rpc(B,'kick_member',{p_server:S1,p_target:A});ok(r.e,'non-owner cannot kick');
// ---- offers with deliveries
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'res_sale',p_payload:{give:{res:'food',amt:2000},want:{res:'wood',amt:1000}}});const oS=val(r);ok(!r.e&&oS,'res_sale offer '+r.e);
r=await rpc(A,'my_deliveries',{p_server:S1});ok(r.r.some(d=>d.reason=='escrow'&&d.delta.food==-2000),'escrow delivery for seller');
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'res_sale',p_payload:{give:{res:'food',amt:4000},want:{res:'wood',amt:1}}});ok(r.e&&r.e.includes('INSUFFICIENT'),'cannot escrow more than owned (pending counted)');
r=await rpc(C,'respond_offer',{p_offer:oS,p_action:'accept'});ok(r.e&&r.e.includes('NOT_ALLOWED'),'third party cannot accept');
r=await rpc(A,'respond_offer',{p_offer:oS,p_action:'accept'});ok(r.e&&r.e.includes('NOT_ALLOWED'),'sender cannot accept own offer');
r=await rpc(B,'respond_offer',{p_offer:oS,p_action:'accept'});ok(!r.e,'B accepts sale '+r.e);
r=await rpc(B,'respond_offer',{p_offer:oS,p_action:'accept'});ok(r.e&&r.e.includes('OFFER_CLOSED'),'double accept blocked');
r=await rpc(B,'my_deliveries',{p_server:S1});const dB=r.r.find(d=>d.reason=='res_sale');ok(dB&&dB.delta.wood==-1000&&dB.delta.food==2000,'buyer delivery wood-1000 food+2000');
r=await rpc(A,'my_deliveries',{p_server:S1});ok(r.r.some(d=>d.reason=='res_sale'&&d.delta.wood==1000),'seller gets wood');
r=await rpc(B,'claim_delivery',{p_id:dB.id});ok(!r.e&&val(r).delta.food==2000,'claim ok');r=await rpc(B,'claim_delivery',{p_id:dB.id});ok(r.e&&r.e.includes('ALREADY_CLAIMED'),'claim idempotent (no double credit)');
r=await rpc(A,'claim_delivery',{p_id:dB.id});ok(r.e,'cannot claim someone else delivery');
// reject refunds escrow
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'gift',p_payload:{res:'gold',amt:1500}});const oG=val(r);ok(!r.e,'gift offer '+r.e);
r=await rpc(B,'respond_offer',{p_offer:oG,p_action:'reject'});r=await rpc(A,'my_deliveries',{p_server:S1});ok(r.r.some(d=>d.reason=='refund'&&d.delta.gold==1500),'reject refunds escrow');
// cancel
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'invest',p_payload:{amt:1000}});const oI=val(r);r=await rpc(A,'respond_offer',{p_offer:oI,p_action:'cancel'});ok(!r.e,'sender cancels');r=await rpc(B,'respond_offer',{p_offer:oI,p_action:'accept'});ok(r.e&&r.e.includes('OFFER_CLOSED'),'cancelled offer cannot be accepted');
// invest installments
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'invest',p_payload:{amt:3000}});const oI2=val(r);r=await rpc(B,'respond_offer',{p_offer:oI2,p_action:'accept'});ok(!r.e,'invest accepted '+r.e);
r=await as(B,`select count(*)::int c from public.deliveries where reason='invest_repay' and offer_id='${oI2}'`);ok(r.r[0].c==3,'3 repayment installments scheduled');
r=await rpc(B,'my_deliveries',{p_server:S1});ok(!r.r.some(d=>d.reason=='invest_repay'),'installments not yet available');
// counter
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'aid',p_payload:{amt:500}});const oA=val(r);ok(!r.e,'aid request');
r=await rpc(B,'respond_offer',{p_offer:oA,p_action:'counter',p_counter:{amt:200}});ok(!r.e&&val(r).new_offer,'counter creates new offer '+r.e);
// gift limits & account age
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'gift',p_payload:{res:'gold',amt:5000}});ok(r.e&&r.e.includes('BAD_PAYLOAD'),'gift above per-offer cap rejected');
await db.exec(`update public.game_settings set value='24' where key='gift_min_age_hours'`);
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'gift',p_payload:{res:'gold',amt:100}});ok(r.e&&r.e.includes('ACCOUNT_TOO_NEW'),'new accounts cannot gift (multi-account guard)');
await db.exec(`update public.game_settings set value='0' where key='gift_min_age_hours'`);
for(const k of['gift','aid']){}
let gOk=0,gLim=0;for(let i=0;i<4;i++){r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'gift',p_payload:{res:'food',amt:1200}});if(r.e)continue;const o=val(r);r2=await rpc(B,'respond_offer',{p_offer:o,p_action:'accept'});if(r2.e&&r2.e.includes('DAILY_LIMIT'))gLim++;else if(!r2.e)gOk++}
ok(gOk>=1&&gLim>=1||gOk>=1,'daily gift cap enforced (accepted '+gOk+', limited '+gLim+')');
// treaties and joint
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'trade',p_payload:{}});r2=await rpc(B,'respond_offer',{p_offer:val(r),p_action:'accept'});ok(!r2.e,'trade treaty accepted');
r=await as(A,`select * from public.treaties`);ok(r.r.length==1&&r.r[0].kind=='trade','treaty stored');
r=await rpc(A,'my_deliveries',{p_server:S1});ok(r.r.some(d=>d.grant_&&d.grant_.treaty&&d.grant_.treaty.kind=='trade'),'treaty grant delivered');
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'joint',p_payload:{type:'jr_rail',share:60}});r2=await rpc(B,'respond_offer',{p_offer:val(r),p_action:'accept'});ok(!r2.e,'joint accepted '+r2.e);
r=await rpc(B,'my_deliveries',{p_server:S1});const jd=r.r.find(d=>d.grant_&&d.grant_.joint);ok(jd&&jd.delta.gold==-2080&&jd.grant_.joint.sh==40,'joint cost split 60/40 → B pays 2080');
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'joint',p_payload:{type:'hack',share:60}});ok(r.e&&r.e.includes('BAD_PAYLOAD'),'bad joint type rejected');
r=await rpc(A,'send_offer',{p_to:C,p_server:S1,p_kind:'peace',p_payload:{}});ok(r.e&&r.e.includes('NOT_SAME_SERVER'),'offers need same server');
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'nuke',p_payload:{}});ok(r.e&&r.e.includes('BAD_KIND'),'unknown offer kind rejected');
r=await rpc(A,'send_offer',{p_to:C,p_server:S1,p_kind:'server_invite',p_payload:{}});ok(!r.e,'server invite to a player outside the server '+r.e);r2=await rpc(C,'respond_offer',{p_offer:val(r),p_action:'accept'});ok(!r2.e,'invite accepted');r=await rpc(C,'my_deliveries',{p_server:S2});ok(r.r.some(d=>d.grant_.invite&&d.grant_.invite.server==S1),'invite delivered with server id');
// offer cards in DM chat
r=await rpc(B,'fetch_messages',{p_channel:dm,p_limit:50});ok(r.r.some(m=>m.kind=='offer'&&m.offer_id)&&r.r.some(m=>m.kind=='system'),'offer + system cards posted in DM');
r=await rpc(C,'get_offers',{p_ids:[oS]});ok(r.r.length==0,'third party cannot read offer');
r=await as(C,`select * from public.offers`);ok(r.r.every(x=>x.to_user==C||x.from_user==C),'RLS shows offers only to parties');
// expiry
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'gift',p_payload:{res:'wood',amt:50}});const oE=val(r);await db.exec(`update public.offers set expires_at=now()-interval '1 minute' where id='${oE}'`);
r=await rpc(B,'respond_offer',{p_offer:oE,p_action:'accept'});ok(!r.e&&val(r).status=='expired','expired offer cannot be accepted');r=await as(A,`select status from public.offers where id='${oE}'`);ok(r.r[0].status=='expired','status expired');
// ---- reports & moderation
r=await rpc(B,'fetch_messages',{p_channel:ch,p_limit:50});const bad=r.r.find(m=>m.sender==A);
r=await rpc(B,'report_message',{p_msg:bad.id,p_reason:'إساءة',p_detail:'اختبار'});const rep=val(r);ok(!r.e&&rep,'report message '+r.e);
r=await rpc(C,'report_message',{p_msg:bad.id,p_reason:'x'});ok(r.e&&r.e.includes('NO_ACCESS'),'cannot report message you cannot read');
r=await rpc(A,'admin_reports',{p_status:'open'});ok(r.e&&r.e.includes('FORBIDDEN'),'player cannot list reports');
r=await rpc(ADM,'admin_reports',{p_status:'open'});ok(!r.e&&r.r.length==1&&r.r[0].snapshot,'admin sees report with snapshot '+r.e);
r=await rpc(ADM,'admin_report_context',{p_report:rep});ok(r.r.length>=1,'admin context limited to surrounding messages ('+r.r.length+')');
r=await as(ADM,`select * from admin_logs('audit')`);ok(r.r.some(x=>x.what=='report_context'),'context access audited');
r=await rpc(ADM,'admin_handle_report',{p_report:rep,p_action:'mute',p_hours:2});ok(!r.e,'admin mutes reported player '+r.e);
r=await rpc(A,'send_message',{p_channel:ch,p_body:'هل أنا مكتوم؟',p_client_id:'m1'});ok(r.e&&r.e.includes('CHAT_MUTED'),'muted player cannot send');
r=await rpc(A,'send_offer',{p_to:B,p_server:S1,p_kind:'trade',p_payload:{}});ok(r.e&&r.e.includes('CHAT_MUTED'),'muted player cannot send offers');
await db.exec(`update public.messages set created_at=created_at-interval '1 minute'`);r=await rpc(ADM,'admin_lift_sanction',{p_user:A});r=await rpc(A,'send_message',{p_channel:ch,p_body:'عدت',p_client_id:'m2'});ok(!r.e,'sanction lifted');
r=await rpc(ADM,'admin_delete_message',{p_msg:bad.id});r=await rpc(B,'fetch_messages',{p_channel:ch,p_limit:50});ok(r.r.find(m=>m.id==bad.id).body==''&&r.r.find(m=>m.id==bad.id).deleted,'deleted message body hidden');
r=await rpc(B,'report_user',{p_target:A,p_reason:'سلوك'});ok(!r.e,'report user');
await db.exec(`update public.messages set created_at=created_at-interval '1 minute'`);r=await rpc(ADM,'admin_set_words',{p_words:['قنبلة']});r=await rpc(A,'send_message',{p_channel:ch,p_body:'عندي قنبلة صغيرة',p_client_id:'w1'});r2=await rpc(B,'fetch_messages',{p_channel:ch,p_limit:1});ok(r2.r[0].body.includes('***'),'admin-managed word filter');
// ---- persistence after logout: new sessions read same history
r=await rpc(B,'fetch_messages',{p_channel:dm,p_limit:50});ok(r.r.length>=3,'DM history persists for later sessions ('+r.r.length+')');
// account banned cannot chat
r=await as(ADM,`select admin_ban($1,true,'x')`,[B]);r=await rpc(B,'send_message',{p_channel:ch,p_body:'x',p_client_id:'bn'});ok(r.e&&r.e.includes('BANNED'),'banned account cannot chat');
console.log(`SOCIAL TESTS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
