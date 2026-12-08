// التحديث المستمر للوحة الإدارة في Chrome حقيقي: Realtime + تحديث دوري 30 ثانية + Heartbeat 30/90 + تعدد الأجهزة + انقطاع الاتصال
process.argv[3]='lib';
const {ok,port,b,srv,db,node}=await import('./browser.test.mjs');
import {createRequire} from 'module';const {devices}=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/')('playwright');
globalThis.__FAKE.realtime=true;const FAKE=globalThis.__FAKE,base=`http://localhost:${port}`,C='#cloudov ';
const CFG=`window.GAME_CONFIG={SUPABASE_URL:"http://localhost:${port}",SUPABASE_ANON_KEY:"anon",GOOGLE:false};`;
const N=x=>Number(String(x).replace(/[^\d.-]/g,''));const q1=async(sql,p)=>(await db.query(sql,p||[])).rows[0];const sleep=ms=>new Promise(r=>setTimeout(r,ms));
async function ctxOf(dev,o){const ctx=await b.newContext({...(dev||{viewport:{width:1366,height:820}}),serviceWorkers:'block',...(o||{})});await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:CFG}));
 const p=await ctx.newPage();const errs=[],rpc={};p.on('pageerror',e=>errs.push(e.message));p.on('request',r=>{const m=r.url().match(/\/rest\/v1\/rpc\/(\w+)/);if(m){rpc[m[1]]=(rpc[m[1]]||0)+1;if(m[1]==='heartbeat')(rpc.hbBodies=rpc.hbBodies||[]).push(r.postData()||'')}});return {ctx,p,errs,rpc}}
async function signupJoin(email,dev){const G=await ctxOf(dev);const p=G.p;await p.goto(base+'/');await p.waitForSelector(C+'#sw');await p.click(C+'#sw');await p.fill(C+'#em',email);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','لاعب '+email.split('@')[0]);await p.click(C+'#go');
 await p.waitForSelector(C+'.pick',{timeout:15000});await p.click(C+'.pick');await p.waitForSelector(C+'#cs');{const v=await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].find(o=>!o.disabled&&o.value)?.value);await p.selectOption(C+'#cs',v)}await p.click(C+'#jn');
 await p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:30000});await p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});return G}
async function loginGame(email,dev){const G=await ctxOf(dev);const p=G.p;await p.goto(base+'/');await p.waitForSelector(C+'#em');await p.fill(C+'#em',email);await p.fill(C+'#pw','secret1');await p.click(C+'#go');await p.waitForSelector(C+'.pick',{timeout:15000});await p.click(C+'.pick');
 await p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:30000});return G}
const kpi=async(p,label)=>p.evaluate(l=>{const c=[...document.querySelectorAll('.kpi')].find(x=>x.querySelector('.l')?.textContent===l);return c?c.querySelector('.v').textContent:null},label);
const mode=p=>p.evaluate(()=>document.querySelector('.livebar')?.getAttribute('data-mode'));
// ---- مالك + دخول اللوحة (MFA)
await node('signup','owner@x.com','secret1',{name:'المالك'});await db.query(`select public.admin_bootstrap_owner('owner@x.com')`);
const A=await ctxOf(null,{timezoneId:'America/New_York'});await A.p.goto(base+'/admin/');await A.p.waitForSelector('input[type=email]');await A.p.fill('input[type=email]','owner@x.com');await A.p.fill('input[type=password]','secret1');await A.p.click('.login .btn');
await A.p.waitForSelector('input[autocomplete=one-time-code]',{timeout:15000});await A.p.fill('input[autocomplete=one-time-code]','123456');await A.p.click('.login .btn:not(.s)');
await A.p.waitForSelector('.livebar',{timeout:20000});await A.p.waitForFunction(()=>/الحسابات المسجلة/.test(document.getElementById('main').innerText)&&!document.querySelector('#main .spin'),null,{timeout:20000});
await A.p.evaluate(()=>{window.__noReload=1});
// 1) Realtime متصل + شريط الحالة
await A.p.waitForFunction(()=>document.querySelector('.livebar')?.getAttribute('data-mode')==='live',null,{timeout:10000}).catch(()=>{});
ok(await mode(A.p)==='live','Realtime: الحالة «مباشر»');ok(FAKE.rtJoins.filter(t=>t==='realtime:exa-live').length===1,'اشتراك Realtime واحد للجلسة');
const bar=await A.p.innerText('.livebar');ok(/LOCAL|STAGING|PRODUCTION/.test(bar)&&/آخر تحديث/.test(bar)&&/التالي خلال \d+ث/.test(bar)&&/توقيت السعودية/.test(bar),'شريط الحالة: البيئة + آخر تحديث + العد التنازلي + التوقيت: '+bar.replace(/\n/g,' | '));
const riyadh=new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Riyadh',hour:'2-digit',hour12:false}).format(new Date()).padStart(2,'0');
ok(new RegExp('آخر تحديث: \\u2066?'+riyadh+':').test(bar),'الوقت بتوقيت السعودية حتى على جهاز بتوقيت نيويورك ('+riyadh+')');
// 2) تسجيل لاعب جديد يظهر تلقائيًا بلا إعادة تحميل
const tot0=N(await kpi(A.p,'الحسابات المسجلة')),new0=N(await kpi(A.p,'تسجيلات اليوم')),on0=N(await kpi(A.p,'المتصلون الآن'));
const P1=await signupJoin('p1@x.com');const t1=Date.now();
await A.p.waitForFunction(n=>{const c=[...document.querySelectorAll('.kpi')].find(x=>x.querySelector('.l')?.textContent==='الحسابات المسجلة');return c&&Number(c.querySelector('.v').textContent.replace(/[^\d]/g,''))>n},tot0,{timeout:15000});
ok(Date.now()-t1<15000,'لاعب جديد: الحسابات تتحدث تلقائيًا عبر Realtime خلال '+((Date.now()-t1)/1000).toFixed(1)+'ث');
ok(N(await kpi(A.p,'تسجيلات اليوم'))===new0+1,'تسجيلات اليوم +1');ok(await A.p.evaluate(()=>window.__noReload===1),'بلا إعادة تحميل للصفحة');
await A.p.waitForFunction(n=>{const c=[...document.querySelectorAll('.kpi')].find(x=>x.querySelector('.l')?.textContent==='المتصلون الآن');return c&&Number(c.querySelector('.v').textContent.replace(/[^\d]/g,''))>n},on0,{timeout:15000}).catch(()=>{});
ok(N(await kpi(A.p,'المتصلون الآن'))===on0+1,'اللاعب الجديد يظهر «متصل الآن»');
ok((P1.rpc.hbBodies||[]).some(x=>/p_server/.test(x)),'اللعبة ترسل Heartbeat مع السيرفر');
// 3) Heartbeat كل 30 ثانية + التحديث الدوري كل 30 ثانية (انتظار حقيقي)
await sleep(4000);const hb0=P1.rpc.heartbeat||0,ls0=A.rpc.admin_live_stats||0,dh0=A.rpc.admin_dashboard||0;await sleep(27500);
ok((P1.rpc.heartbeat||0)-hb0<=1&&(P1.rpc.heartbeat||0)>=2,'Heartbeat واحد كل 30 ثانية ('+((P1.rpc.heartbeat||0)-hb0)+')');
ok((A.rpc.admin_live_stats||0)-ls0===1,'تحديث دوري واحد كل 30 ثانية بلا تكرار ('+((A.rpc.admin_live_stats||0)-ls0)+')');
ok((A.rpc.admin_dashboard||0)===dh0,'لا إعادة تشغيل للاستعلام الثقيل دون تغيير خلال 30 ثانية ('+((A.rpc.admin_dashboard||0)-dh0)+')');
// 4) زر التحديث اليدوي
const lsM=A.rpc.admin_live_stats;await A.p.click('.lv-btn');await A.p.waitForTimeout(1500);ok(A.rpc.admin_live_stats===lsM+1&&A.rpc.admin_dashboard>=2,'التحديث اليدوي: عدادات + إعادة رسم الصفحة');
// 5) الخروج من اللعبة: غير متصل فورًا
const P1id=(await q1(`select id from auth.users where email='p1@x.com'`)).id;
await P1.p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});await P1.p.click('#acbtn');await P1.p.waitForSelector('#ac_o');await P1.p.click('#ac_o');
await P1.p.waitForFunction(()=>!!document.querySelector('#cloudov #em')||/تسجيل الدخول/.test(document.body.innerText),null,{timeout:20000}).catch(()=>{});
const off=await q1(`select presence_off from public.profiles where id=$1`,[P1id]);ok(off.presence_off===true,'الخروج: تسجيل عدم الاتصال على الخادم');
await A.p.click('.lv-btn');await A.p.waitForTimeout(1200);ok(N(await kpi(A.p,'المتصلون الآن'))===on0,'لوحة الإدارة: اللاعب غير متصل بعد الخروج');await P1.ctx.close();
// 6) 90 ثانية بلا إشارة = غير متصل (إغلاق التبويب/انقطاع الشبكة)
const P2=await signupJoin('p2@x.com',devices['Pixel 7']);const P2id=(await q1(`select id from auth.users where email='p2@x.com'`)).id;await sleep(1500);
await A.p.click('.lv-btn');await A.p.waitForTimeout(1200);const onP2=N(await kpi(A.p,'المتصلون الآن'));ok(onP2===on0+1,'Android: متصل');
await P2.ctx.setOffline(true);await db.query(`update public.profiles set last_seen=now()-interval '91 seconds' where id=$1`,[P2id]);
await A.p.click('.lv-btn');await A.p.waitForTimeout(1200);ok(N(await kpi(A.p,'المتصلون الآن'))===on0,'انقطاع الشبكة: غير متصل بعد 90 ثانية بلا إشارة');
await P2.ctx.setOffline(false);await P2.p.evaluate(()=>{Object.defineProperty(document,'visibilityState',{value:'visible',configurable:true});document.dispatchEvent(new Event('visibilitychange'))});await sleep(1500);
await A.p.click('.lv-btn');await A.p.waitForTimeout(1200);ok(N(await kpi(A.p,'المتصلون الآن'))===on0+1,'عودة الاتصال: متصل فورًا');
// 7) تعدد الأجهزة: نفس الحساب على iPhone، الخروج من جهاز لا يُخفي الجهاز الآخر طويلًا
const P2b=await loginGame('p2@x.com',devices['iPhone 14']);await sleep(1000);
await P2b.p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});await P2b.p.tap('#acbtn');await P2b.p.waitForSelector('#ac_o');await P2b.p.tap('#ac_o');await sleep(4000);ok(await q1(`select presence_off v from public.profiles where id=$1`,[P2id]).then(r=>r.v===true),'iPhone: الخروج يسجل عدم الاتصال');
await P2.p.evaluate(()=>{document.dispatchEvent(new Event('visibilitychange'))});await sleep(1500);
ok(await q1(`select public.is_online(last_seen,presence_off) v from public.profiles where id=$1`,[P2id]).then(r=>r.v),'تعدد الأجهزة: الجهاز الآخر النشط يبقي اللاعب متصلًا');await P2b.ctx.close();
// 8) الصفحة المخفية: إيقاف التحديث والاشتراك ثم الاستئناف
await A.p.evaluate(()=>{Object.defineProperty(document,'visibilityState',{value:'hidden',configurable:true});document.dispatchEvent(new Event('visibilitychange'))});await A.p.waitForTimeout(500);
ok(await mode(A.p)==='pause','الصفحة مخفية: «متوقف مؤقتًا»');const lsH=A.rpc.admin_live_stats;await sleep(4000);ok(A.rpc.admin_live_stats===lsH,'لا استعلامات أثناء الإخفاء');
await A.p.evaluate(()=>{Object.defineProperty(document,'visibilityState',{value:'visible',configurable:true});document.dispatchEvent(new Event('visibilitychange'))});await A.p.waitForTimeout(1500);
ok(A.rpc.admin_live_stats===lsH+1,'العودة: تحديث فوري واحد');await A.p.waitForFunction(()=>document.querySelector('.livebar')?.getAttribute('data-mode')==='live',null,{timeout:8000}).catch(()=>{});ok(await mode(A.p)==='live','العودة: Realtime يعود');
ok(FAKE.rtJoins.filter(t=>t==='realtime:exa-live').length===2,'إعادة اشتراك واحدة فقط بعد العودة');
// 9) فشل الاستعلام: لا أصفار، تبقى آخر بيانات ناجحة
const totF=await kpi(A.p,'الحسابات المسجلة');await A.ctx.route('**/rest/v1/rpc/admin_live_stats',r=>r.fulfill({status:500,contentType:'application/json',body:'{"message":"boom"}'}));
await A.p.click('.lv-btn');await A.p.waitForTimeout(1500);ok(await mode(A.p)==='err','فشل الاستعلام: الحالة «فشل التحديث»');ok(await kpi(A.p,'الحسابات المسجلة')===totF&&N(totF)>0,'القيم السابقة تبقى (لا صفر): '+totF);
ok(/فشل التحديث — تُعرض آخر بيانات ناجحة/.test(await A.p.innerText('.livebar')),'رسالة واضحة');await A.ctx.unroute('**/rest/v1/rpc/admin_live_stats');await A.p.click('.lv-btn');await A.p.waitForTimeout(1500);ok(await mode(A.p)!=='err','التعافي بعد عودة الخادم');
// 10) انقطاع Realtime: الانتقال للتحديث الدوري ويستمر وصول التغييرات
FAKE.realtime=false;FAKE.rtKick();await A.p.waitForFunction(()=>document.querySelector('.livebar')?.getAttribute('data-mode')==='poll',null,{timeout:10000}).catch(()=>{});
ok(await mode(A.p)==='poll','انقطاع Realtime: «تحديث دوري»');const totR=N(await kpi(A.p,'الحسابات المسجلة'));await node('signup','p3@x.com','secret1',{name:'ثالث'});
await A.p.waitForFunction(n=>{const c=[...document.querySelectorAll('.kpi')].find(x=>x.querySelector('.l')?.textContent==='الحسابات المسجلة');return c&&Number(c.querySelector('.v').textContent.replace(/[^\d]/g,''))>n},totR,{timeout:34000}).catch(()=>{});
ok(N(await kpi(A.p,'الحسابات المسجلة'))===totR+1,'بلا Realtime: اللاعب الجديد يظهر عبر التحديث الدوري خلال 30 ثانية');FAKE.realtime=true;
// 11) صفحة اللاعبين: التحديث يحافظ على الفلاتر
await A.p.goto(base+'/admin/#/players');await A.p.waitForFunction(()=>/نتيجة/.test(document.getElementById('main').innerText),null,{timeout:15000});
await A.p.selectOption('#main select[aria-label=online]','true');await A.p.click('#main .card .btn:has-text("بحث")');await A.p.waitForTimeout(1000);const c1=N((await A.p.innerText('#main')).match(/(\d+) نتيجة/)[1]);
const P4=await signupJoin('p4@x.com');await A.p.waitForFunction(n=>{const m=document.getElementById('main').innerText.match(/(\d+) نتيجة/);return m&&Number(m[1])>n},c1,{timeout:15000}).catch(()=>{});
ok(N((await A.p.innerText('#main')).match(/(\d+) نتيجة/)[1])===c1+1,'صفحة اللاعبين: المتصل الجديد يظهر تلقائيًا');ok(await A.p.inputValue('#main select[aria-label=online]')==='true','الفلتر محفوظ بعد التحديث');await P4.ctx.close();
// 12) التنقل بين الأقسام: لا اشتراكات أو مؤقتات مكررة
for(const s of ['servers','events','missions','rewards','support','dashboard']){await A.p.goto(base+'/admin/#/'+s);await A.p.waitForTimeout(400)}
ok(FAKE.rtJoins.filter(t=>t==='realtime:exa-live').length===3,'التنقل: لا اشتراكات Realtime جديدة (3 = بداية + عودة + بعد الانقطاع)');
const lsN=A.rpc.admin_live_stats;await sleep(31000);ok(A.rpc.admin_live_stats-lsN===1,'التنقل: مؤقت تحديث واحد فقط ('+(A.rpc.admin_live_stats-lsN)+')');
// 13) السيرفرات: عمود المتصلين الآن
await A.p.goto(base+'/admin/#/servers');await A.p.waitForFunction(()=>document.querySelector('#main [data-live^="srv_online:"]'),null,{timeout:10000});ok(/^\d+$/.test(await A.p.textContent('#main [data-live^="srv_online:"]')),'السيرفرات: عدد المتصلين لكل سيرفر');
// 14) شارة البيئة: Staging واضحة في كل الصفحات (قبل الدخول أيضًا)
{const S=await b.newContext({serviceWorkers:'block'});await S.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:'window.GAME_CONFIG={SUPABASE_URL:"https://mcsnjftcjagrlfnwxlqs.supabase.co",SUPABASE_ANON_KEY:"anon"};'}));await S.route('https://mcsnjftcjagrlfnwxlqs.supabase.co/**',r=>r.abort());
 const sp=await S.newPage();await sp.goto(base+'/admin/');await sp.waitForSelector('#stgbar');const st=await sp.evaluate(()=>{const b=document.getElementById('stgbar');return{t:b.textContent,pos:getComputedStyle(b).position,top:b.getBoundingClientRect().top}});
 ok(/STAGING/.test(st.t)&&st.pos==='fixed'&&st.top===0,'Staging: شريط ثابت أعلى الصفحة');ok(/\[STAGING\]/.test(await sp.title()),'Staging في عنوان التبويب');await S.close()}
ok(!A.errs.length,'بلا أخطاء JS في اللوحة '+A.errs.join('|'));ok(!P2.errs.length,'بلا أخطاء JS في اللعبة '+P2.errs.join('|'));
console.log('ADMIN-LIVE: '+globalThis.__sum());await b.close();srv.close();process.exit(0)
