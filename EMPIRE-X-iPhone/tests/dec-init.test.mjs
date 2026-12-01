// P0: تشغيل اللعبة مع قرارات معلّقة من كل أجزاء الكتالوج (بيانات قديمة وجديدة) — متصفح جديد/خفي، Android وiPhone والكمبيوتر
process.argv[3]='lib';
const {ok,mk,port,db,b,srv}=await import('./browser.test.mjs');
import {createRequire} from 'module';const {devices}=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/')('playwright');
import fs from 'fs';
const C='#cloudov ';const base=`http://localhost:${port}`;
const html=fs.readFileSync('../deploy/public/index.html','utf8');
// كل معرّفات القرارات حسب موضع تعريفها (المبكرة والمتأخرة)
const ids=[...html.matchAll(/\{id:"([a-z_0-9]+)",(?:urgent|t:|crisis|secret|intl)/g)].map(m=>m[1]);
const late=['leak','bank_failure','blackout','power_crisis','water_crisis','infra_disaster','host_overrun'].filter(x=>ids.includes(x));
ok(late.length>=5,'قرارات معرّفة لاحقًا في الملف موجودة للاختبار: '+late.join(','));
async function signupJoin(email){const {ctx,p,errs}=await mk({width:1280,height:800});await p.goto(base+'/');await p.waitForSelector(C+'#sw');await p.click(C+'#sw');await p.fill(C+'#em',email);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','لاعب');await p.click(C+'#go');
 await p.waitForSelector(C+'.pick',{timeout:15000}).catch(async e=>{console.log('SIGNUP-DBG',email,(await p.evaluate(()=>document.body.innerText)).slice(0,400));throw e});await p.click(C+'.pick');await p.waitForSelector(C+'#cs');{const v=await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].find(o=>!o.disabled&&o.value)?.value);await p.selectOption(C+'#cs',v)}await p.click(C+'#jn');await p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:30000});
 await p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}window.__cloudSave&&window.__cloudSave()});await p.waitForTimeout(1200);await ctx.close();return (await db.query(`select id from auth.users where email=$1`,[email])).rows[0].id}
async function login(email,dev){const {ctx,p,errs}=await mk(dev?undefined:{width:1280,height:800});if(dev){await ctx.close();}
 const c2=dev?await b.newContext({...dev,serviceWorkers:'block'}):ctx;const pg=dev?await c2.newPage():p;const e2=dev?[]:errs;
 if(dev){pg.on('pageerror',e=>e2.push(e.message));await pg.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:'window.GAME_CONFIG={SUPABASE_URL:"http://localhost:'+port+'",SUPABASE_ANON_KEY:"anon",GOOGLE:false};'}))}
 await pg.goto(base+'/');await pg.waitForSelector(C+'#em');await pg.fill(C+'#em',email);await pg.fill(C+'#pw','secret1');await pg.click(C+'#go');await pg.waitForSelector(C+'.pick',{timeout:15000});await pg.click(C+'.pick');
 await pg.waitForFunction(()=>(typeof S=='object'&&S&&S.res&&document.getElementById('nm'))||document.getElementById('gpanel'),null,{timeout:30000}).catch(()=>{});await pg.waitForTimeout(2500);
 const st=await pg.evaluate(()=>({panel:!!document.getElementById('gpanel'),errs:(window.__guard&&__guard.errs)||[],dec:(typeof S!='undefined'&&S&&S.dec||[]).map(x=>x.id),main:(document.getElementById('main')||{innerText:''}).innerText.length}));return {ctx:c2,p:pg,errs:e2,st}}
// 1) لاعب بقرار معلّق متأخر التعريف وآخر توليد قبل أكثر من 5 دقائق (حالة اللاعب العائد)
for(const [i,id] of late.entries()){const email=`p${i}@x.com`;const uid=await signupJoin(email);
 await db.query(`update public.server_players set state=jsonb_set(jsonb_set(state,'{dec}',$2::jsonb),'{decLast}',to_jsonb((extract(epoch from now())*1000-3600000)::bigint)) where user_id=$1`,[uid,JSON.stringify([{id,ts:Date.now()-60000}])]);
 const r=await login(email);ok(!r.st.panel&&!r.st.errs.length&&!r.errs.length,`قرار «${id}» معلّق: اللعبة تعمل بلا أخطاء `+JSON.stringify(r.st.errs.concat(r.errs)).slice(0,200));
 ok(r.st.dec.includes(id),`قرار «${id}» يبقى محفوظًا ويظهر للاعب`);ok(r.st.main>50,`الواجهة معروضة (${id})`);await r.ctx.close()}
// 2) بيانات قديمة/غير معروفة: معرّف غير موجود + عناصر تالفة — لا انهيار، ويُتجاهل غير المعروف
{const uid=await signupJoin('legacy@x.com');await db.query(`update public.server_players set state=jsonb_set(jsonb_set(state,'{dec}',$2::jsonb),'{decLast}','1') where user_id=$1`,[uid,JSON.stringify([{id:'removed_old_decision',ts:Date.now()},null,{ts:Date.now()},{id:'leak',ts:Date.now()},{id:'protest',ts:Date.now()}])]);
 const r=await login('legacy@x.com');ok(!r.st.panel&&!r.st.errs.length&&!r.errs.length,'بيانات قديمة/تالفة في القرارات: اللعبة تعمل '+JSON.stringify(r.st.errs.concat(r.errs)).slice(0,200));
 ok(r.st.dec.includes('leak')&&r.st.dec.includes('protest')&&!r.st.dec.includes('removed_old_decision'),'المعروف يبقى وغير المعروف يُتجاهل: '+r.st.dec.join(','));
 await r.p.evaluate(()=>{S.tab='dec';view()});await r.p.waitForTimeout(500);const t=await r.p.evaluate(()=>document.getElementById('main').innerText);ok(/تسريب إعلامي/.test(t),'شاشة القرارات تعرض القرار المتأخر');
 const ok2=await r.p.evaluate(()=>{try{for(let i=0;i<20;i++){decGen(0);pushDec('bank_failure')}riskTick();return true}catch(e){return e.message}});ok(ok2===true,'توليد القرارات والأزمات بعد التشغيل بلا أخطاء '+ok2);await r.ctx.close()}

// 2ب) بيانات قديمة لأنظمة أخرى تُقرأ عند التشغيل: ثيم محذوف، أحداث عالمية غير معروفة ومتأخرة التعريف
{const uid=await signupJoin('legacy2@x.com');const wevLate=[...html.matchAll(/WEV\.push\(\s*\{id:"([a-z_0-9]+)"/g)].map(m=>m[1]).pop()||'oil';
 await db.query(`update public.server_players set state=state||$2::jsonb where user_id=$1`,[uid,JSON.stringify({theme:'removed_theme',themes:['navy','removed_theme'],wev:[{id:'removed_world_event',until:Date.now()+3600000,ts:Date.now(),aff:['sa']},{id:wevLate,until:Date.now()+3600000,ts:Date.now(),aff:['sa']},null],dec:[{id:'bank_failure',ts:Date.now()}],decLast:1})]);
 const r=await login('legacy2@x.com');ok(!r.st.panel&&!r.st.errs.filter(e=>!/save rejected/.test(e)).length&&!r.errs.length,'ثيم محذوف + أحداث عالمية غير معروفة: اللعبة تعمل '+JSON.stringify(r.st.errs.concat(r.errs)).slice(0,200));
 const tabs=await r.p.evaluate(()=>{const out=[];for(const t of ['map','dec','eco','wev','events','home']){try{S.tab=t;view();out.push(t+':ok')}catch(e){out.push(t+':'+e.message)}}return out});ok(tabs.every(x=>/:ok$/.test(x)),'الشاشات الرئيسية تُعرض بلا أخطاء: '+tabs.join(' '));await r.ctx.close()}
// 3) Android وiPhone: لاعب عائد بقرار متأخر
for(const dn of ['Pixel 7','iPhone 14']){const email=dn.replace(/\W/g,'')+'@x.com';const uid=await signupJoin(email);await db.query(`update public.server_players set state=jsonb_set(jsonb_set(state,'{dec}',$2::jsonb),'{decLast}','1') where user_id=$1`,[uid,JSON.stringify([{id:'blackout',ts:Date.now()}])]);
 const r=await login(email,devices[dn]);ok(!r.st.panel&&!r.st.errs.length&&!r.errs.length,dn+': اللعبة تعمل مع قرار متأخر '+JSON.stringify(r.st.errs.concat(r.errs)).slice(0,200));await r.ctx.close()}
console.log('DEC-INIT: '+globalThis.__sum?.()||'');await b.close();srv.close();process.exit(0)
