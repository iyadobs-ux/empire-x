// P0 (Android Chrome): «لم تظهر شاشة اللعبة خلال المهلة المتوقعة» على الشبكات البطيئة.
// السبب: طبقة الحسابات تبقى فارغة أثناء استعادة الجلسة، فيعتبرها حارس التشغيل فشلًا عند 3.5 ثانية ويغطي الشاشة حتى بعد بدء اللعبة.
process.argv[3]='lib';
const {ok,mk,port,db,b}=await import('./browser.test.mjs');
import {createRequire} from 'module';const {devices}=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/')('playwright');
const C='#cloudov ';const base=`http://localhost:${port}`;
const delayRoute=(ctx,ms,hang)=>ctx.route(/\/(auth|rest)\/v1\//,async r=>{if(hang)return;if(ms)await new Promise(x=>setTimeout(x,ms));r.continue()});
const state=p=>p.evaluate(()=>({panel:!!document.getElementById('gpanel'),started:window.__guard.started,ovShown:(document.getElementById('cloudov')||{style:{}}).style.display!='none',ovTxt:(document.getElementById('cloudov')||{innerText:''}).innerText,main:(document.getElementById('main')||{innerText:''}).innerText.length,errs:window.__guard.errs.slice()}));
async function ctxFor(dev){const c=await b.newContext({...(dev||{viewport:{width:412,height:915}}),serviceWorkers:'block'});await c.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:'window.GAME_CONFIG={SUPABASE_URL:"http://localhost:'+port+'",SUPABASE_ANON_KEY:"anon",GOOGLE:false};'}));return c}
// لاعب سابق: إنشاء + انضمام بلا تأخير ثم استخدام نفس التخزين
let st;{const c=await ctxFor();const p=await c.newPage();await p.goto(base+'/');await p.waitForSelector(C+'#sw');await p.click(C+'#sw');await p.fill(C+'#em','slow-ret@x.com');await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','لاعب');await p.click(C+'#go');await p.waitForSelector(C+'.pick',{timeout:15000});await p.click(C+'.pick');await p.waitForSelector(C+'#cs');{const v=await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].find(o=>!o.disabled&&o.value)?.value);await p.selectOption(C+'#cs',v)}await p.click(C+'#jn');await p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:30000});await p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}window.__cloudSave&&window.__cloudSave()});await p.waitForTimeout(1500);st=await c.storageState();await c.close()}
const inject=async c=>c.addInitScript(s=>{if(!sessionStorage.__i){for(const o of s.origins)for(const it of o.localStorage)localStorage.setItem(it.name,it.value);sessionStorage.__i=1}},st);
const AND=devices['Pixel 7']||devices['Pixel 5'];
for(const [label,dev] of [['Android Chrome',AND],['iPhone Safari',devices['iPhone 13']],['Desktop',null]])for(const url of ['/','/?utm_source=ig&utm_medium=social&utm_campaign=launch'])for(const ms of [1500,3000]){
  const c=await ctxFor(dev);await inject(c);await delayRoute(c,ms);const p=await c.newPage();await p.goto(base+url);
  await p.waitForTimeout(1000);let s=await state(p);ok(s.ovShown&&/جارٍ الاتصال/.test(s.ovTxt),`${label} ${url.length>1?'UTM':'بلا UTM'} تأخير ${ms}ms: شاشة "جارٍ الاتصال" فورًا (لا شاشة فارغة) ${JSON.stringify([s.ovShown,s.ovTxt.slice(0,70)])}`);
  await p.waitForTimeout(4000);s=await state(p);ok(!s.panel,`${label} ${url.length>1?'UTM':'بلا UTM'} ${ms}ms: لا لوحة فشل عند 5 ثوانٍ`);
  await p.waitForFunction(()=>window.__guard.started&&document.getElementById('main').innerText.length>200,null,{timeout:40000}).catch(()=>0);s=await state(p);
  ok(s.started&&s.main>200&&!s.panel&&!s.errs.length,`${label} ${url.length>1?'UTM':'بلا UTM'} ${ms}ms: لاعب سابق يدخل اللعبة ${JSON.stringify({started:s.started,main:s.main,panel:s.panel,errs:s.errs})}`);
  if(url.length>1)await c.close()}
// حساب جديد على Android مع تأخير
{const c=await ctxFor(AND);await delayRoute(c,1500);const p=await c.newPage();await p.goto(base+'/?utm_source=x');await p.waitForSelector(C+'#sw',{timeout:20000});ok(!(await state(p)).panel,'Android حساب جديد: شاشة الدخول بلا لوحة فشل');
 await p.click(C+'#sw');await p.fill(C+'#em','slow-new@x.com');await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','جديد');await p.click(C+'#go');await p.waitForSelector(C+'.pick',{timeout:30000});await p.click(C+'.pick');await p.waitForSelector(C+'#cs');{const v=await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].find(o=>!o.disabled&&o.value)?.value);await p.selectOption(C+'#cs',v)}await p.click(C+'#jn');
 await p.waitForFunction(()=>typeof S=='object'&&S&&S.res&&document.getElementById('main').innerText.length>200,null,{timeout:40000}).catch(()=>0);const s=await state(p);ok(s.started&&!s.panel&&!s.errs.length,'Android حساب جديد مع شبكة بطيئة: يبدأ اللعب '+JSON.stringify({started:s.started,panel:s.panel,errs:s.errs}));await c.close()}
// الحالات الحقيقية ما زالت تُكتشف: خادم لا يستجيب أبدًا ← رسالة واضحة (لا شاشة فارغة إلى الأبد)
{const c=await ctxFor(AND);await inject(c);await delayRoute(c,0,true);const p=await c.newPage();await p.goto(base+'/');await p.waitForTimeout(14000);const s=await state(p);
 ok(s.ovShown&&/تعذّر/.test(s.ovTxt)||s.panel,'خادم لا يستجيب: رسالة فشل واضحة خلال 14 ثانية '+JSON.stringify(s.ovTxt.slice(0,80)));await c.close()}
// خطأ برمجي فعلي داخل سكربت اللعبة يبقى يُظهر لوحة الفشل (الحارس لم يُضعَف)
{await db.query('delete from public.error_log');const c=await ctxFor(AND);await inject(c);await c.route(u=>new URL(u).pathname=='/',async r=>{const res=await r.fetch();let t=await res.text();t=t.replace('<script id="gamejs" type="text/plain">','<script id="gamejs" type="text/plain">throw new Error("boom-test");');r.fulfill({response:res,body:t})});const p=await c.newPage();await p.goto(base+'/');await p.waitForTimeout(9000);const s=await state(p);ok(s.panel&&s.errs.some(e=>/boom-test/.test(e)),'خطأ برمجي حقيقي: لوحة الفشل ما زالت تظهر '+JSON.stringify(s.errs));await p.waitForTimeout(1500);
 const rows=(await db.query(`select message,context from public.error_log order by id`)).rows;
 ok(rows.some(r=>/boom-test/.test(r.message)&&r.context&&r.context.src=='client'&&r.context.path=='/'&&!/[?#]/.test(r.context.path)),'مراقبة: الخطأ وصل إلى error_log على الخادم (بلا معاملات الرابط)');
 ok(rows.some(r=>/^PANEL: error/.test(r.message)),'مراقبة: ظهور لوحة الفشل مسجّل على الخادم');
 ok(rows.length<=6,'مراقبة: حد أقصى 6 رسائل لكل تحميل ('+rows.length+')');await c.close()}
const sum=globalThis.__sum();console.log('SLOW-NET: '+sum);process.exit(/ 0 failed/.test(sum)?0:1)
