process.argv[3]='lib';
const {ok,mk,port,b,srv,db}=await import('./browser.test.mjs');
import {createRequire} from 'module';const require=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/');const {devices}=require('playwright');
const url=`http://localhost:${port}/`;const C='#cloudov ';let fails=0;
const mainLen=p=>p.evaluate(()=>{const m=document.getElementById('main');return m?m.innerText.length:-1});
const panel=p=>p.evaluate(()=>{const d=document.getElementById('gpanel');return d?d.textContent:null});
async function plain(opts,cfgBody,routes){const ctx=await b.newContext(opts||{viewport:{width:390,height:844},serviceWorkers:'block'});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
 await p.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:cfgBody||'window.GAME_CONFIG={SUPABASE_URL:"",SUPABASE_ANON_KEY:""};'}));
 if(routes)await routes(p);return{ctx,p,errs}}
// 1) cloud.js مفقود (404): لا شاشة فارغة، رسالة واضحة، والتشغيل المحلي يعمل
{const {ctx,p}=await plain(null,null,async p=>{await p.route('**/cloud.js',r=>r.fulfill({status:404,body:'nf'}))});await p.goto(url);await p.waitForTimeout(5500);
 const t=await panel(p);ok(t&&/cloud\.js/.test(t),'cloud.js مفقود: تظهر رسالة تذكر الملف: '+(t||'').slice(0,90));
 ok(await p.$('#gpanel [data-g=l]'),'زر التشغيل المحلي موجود');await p.click('#gpanel [data-g=l]');await p.waitForTimeout(2500);
 ok(await mainLen(p)>200&&!(await panel(p)),'التشغيل المحلي يعرض اللعبة بعد الفشل ('+await mainLen(p)+')');await ctx.close()}
// 2) إعدادات Supabase خاطئة
{const {ctx,p}=await plain(null,'window.GAME_CONFIG={SUPABASE_URL:"not a url",SUPABASE_ANON_KEY:"x"};');await p.goto(url);await p.waitForTimeout(4500);
 ok(await p.$('#cloudov #fc_r'),'رابط Supabase غير صالح: شاشة خطأ واضحة بزر إعادة المحاولة (فشل مغلق، لا دخول محلي)');ok(await mainLen(p)<200,'اللعبة لم تبدأ دون مصادقة ('+await mainLen(p)+')');await ctx.close()}
// 3) خطأ برمجي أثناء بدء اللعبة
{const {ctx,p}=await plain(null,null,async p=>{await p.route(u=>u.pathname=='/'||u.pathname=='/index.html',async r=>{const resp=await r.fetch();let t=await resp.text();t=t.replace('let S={res:','throw new Error("boom-test");let S={res:');await r.fulfill({response:resp,body:t})})});await p.goto(url);await p.waitForTimeout(5500);
 const t=await panel(p);ok(t&&/boom-test/.test(t)&&/تعذّر تشغيل اللعبة/.test(t),'خطأ بدء اللعبة: رسالة واضحة بالتفاصيل');
 await p.evaluate(()=>localStorage.setItem('wk2','{"res":{"gold":5}}'));p.once('dialog',d=>d.accept());await p.click('#gpanel [data-g=f]');await p.waitForTimeout(1500);
 ok(await p.evaluate(()=>!localStorage.getItem('wk2')&&Object.keys(localStorage).some(k=>k.startsWith('wk2_backup_'))),'إصلاح الحفظ يأخذ نسخة احتياطية ثم يمسح الحفظ');await ctx.close()}
// 4) حفظ محلي تالف بأشكال مختلفة
for(const bad of['null','{}','[1,2]','{bad json','"str"','{"res":{"gold":null,"food":"x","wood":NaN}}','{"res":{"gold":1e999},"last":"x","own":5,"lv":7,"army":null,"tab":3}']){
 const {ctx,p,errs}=await plain();await p.addInitScript(s=>{if(!sessionStorage.getItem('i')){localStorage.setItem('wk2',s);sessionStorage.setItem('i','1')}},bad);await p.goto(url);await p.waitForTimeout(3200);
 const okm=await mainLen(p)>200&&!(await panel(p));ok(okm,'حفظ تالف '+bad.slice(0,30)+' → اللعبة تعمل ('+await mainLen(p)+') أخطاء:'+errs.join('|').slice(0,100));
 for(const t of['state','map','city','army','more']){const r=await p.evaluate(t=>{try{closeM();S.tab=t;view();return document.getElementById('main').innerText.length}catch(e){return -1}},t);if(r<50)ok(false,'شاشة '+t+' فارغة بعد حفظ تالف '+bad.slice(0,20))}
 await ctx.close()}
// 5) انهيار شاشة واحدة لا يسقط اللعبة
{const {ctx,p}=await plain();await p.goto(url);await p.waitForTimeout(2500);await p.evaluate(()=>{S.tab='city';S.lv=null});await p.evaluate(()=>{try{view()}catch(e){}});await p.waitForTimeout(500);
 const t=await p.evaluate(()=>document.getElementById('main').innerText);ok(/تعذّر عرض هذه الشاشة/.test(t),'خطأ داخل شاشة → بطاقة رسالة بدل الفراغ');
 await p.click('#main button:has-text("الرجوع للخريطة")').catch(()=>0);await ctx.close()}
// 6) أجهزة الجوال (محرك Chromium بمقاسات iPhone وAndroid) مع حساب جديد وسابق عبر عميل supabase الحقيقي
for(const [name,dev] of[['iPhone 13',devices['iPhone 13']],['Pixel 5',devices['Pixel 5']]]){
 const ctx=await b.newContext({...dev,serviceWorkers:'block'});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
 await p.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:'window.GAME_CONFIG={SUPABASE_URL:"http://localhost:'+port+'",SUPABASE_ANON_KEY:"anon"};'}));
 const em=name.replace(' ','')+'@x.com';await p.goto(url);await p.waitForTimeout(1200);
 await p.tap(C+'#sw');await p.fill(C+'#em',em);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','لاعب');await p.tap(C+'#go');await p.waitForTimeout(1500);
 const nSv=await p.$$eval(C+'.pick',e=>e.length);await p.tap(C+'.pick');await p.waitForTimeout(700);await p.selectOption(C+'#cs',name=='Pixel 5'?'tr':'jp');await p.tap(C+'#jn');await p.waitForTimeout(3500);
 ok(nSv>=1&&await mainLen(p)>200&&await p.$('#sc-fab')&&!errs.length,name+': حساب جديد → اللعبة والدردشة تظهران ('+await mainLen(p)+') '+errs.join('|'));
 await p.evaluate(()=>{S.res.gold=4321;save()});await p.evaluate(()=>window.__cloudSave());await p.evaluate(()=>document.getElementById('acbtn').click());await p.waitForTimeout(600);await p.tap('#ac_s');await p.waitForTimeout(1500);
 await p.evaluate(()=>localStorage.removeItem('wk2'));await p.reload();await p.waitForTimeout(3200);
 ok(await mainLen(p)>200&&Math.round(await p.evaluate(()=>S.res.gold))>=4000&&!errs.length,name+': حساب سابق بعد إعادة التحميل يستعيد التقدم من الخادم (ذهب≈'+Math.round(await p.evaluate(()=>S.res.gold))+')');
 // تجول سريع في كل التبويبات
 for(const t of['state','map','city','army','more','infra']){const r=await p.evaluate(t=>{try{closeM();S.tab=t;view();return document.getElementById('main').innerText.length}catch(e){return -1}},t);ok(r>50,name+' شاشة '+t)}
 await ctx.close()}
// 7) الدخول بكلمة مرور خاطئة وحساب مكرر
{const {ctx,p}=await plain(null,'window.GAME_CONFIG={SUPABASE_URL:"http://localhost:'+port+'",SUPABASE_ANON_KEY:"anon"};');await p.goto(url);await p.waitForTimeout(1200);
 await p.fill(C+'#em','nobody@x.com');await p.fill(C+'#pw','zzzzzz');await p.click(C+'#go');await p.waitForTimeout(1200);
 ok(/غير صحيحة/.test(await p.textContent(C+'#cer')),'كلمة مرور خاطئة: رسالة عربية');
 await p.fill(C+'#pw','');await p.click(C+'#go');await p.waitForTimeout(300);ok(/أدخل/.test(await p.textContent(C+'#cer')),'حقول فارغة: رسالة');await ctx.close()}
console.log('RESILIENCE: '+globalThis.__sum());
await b.close();srv.close();process.exit(0);
