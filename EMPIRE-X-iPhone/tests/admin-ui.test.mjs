// لوحة الإدارة + اللعبة معًا في Chrome حقيقي (خادم مصادقة تجريبي مع MFA + Postgres حقيقي)
process.argv[3]='lib';
const {ok,port,b,srv,db,node}=await import('./browser.test.mjs');
import {createRequire} from 'module';const {devices}=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/')('playwright');
const FAKE=globalThis.__FAKE,base=`http://localhost:${port}`,C='#cloudov ';
const CFG=`window.GAME_CONFIG={SUPABASE_URL:"http://localhost:${port}",SUPABASE_ANON_KEY:"anon",GOOGLE:false};`;
async function ctxOf(dev){const ctx=await b.newContext({...(dev||{viewport:{width:1366,height:820}}),serviceWorkers:'block'});await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:CFG}));
 const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push('pageerror:'+e.message));p.on('console',m=>{const x=m.text();if(/Content Security Policy|Refused to/i.test(x)||(m.type()=='error'&&!/WebSocket|realtime|status of 4\d\d|Failed to load resource/i.test(x)))errs.push('console:'+x)});return {ctx,p,errs}}
const N=x=>String(x).replace(/[٠-٩]/g,d=>'٠١٢٣٤٥٦٧٨٩'.indexOf(d));const q1=async(sql,p)=>(await db.query(sql,p||[])).rows[0];
async function adminLogin(p,email,code){await p.goto(base+'/admin/');await p.waitForSelector('input[type=email]');await p.fill('input[type=email]',email);await p.fill('input[type=password]','secret1');await p.click('.login .btn');
 if(code){await p.waitForSelector('input[autocomplete=one-time-code]',{timeout:15000});await p.fill('input[autocomplete=one-time-code]',code);await p.click('.login .btn:not(.s)')}}
const waitMain=async(p,re)=>p.waitForFunction(r=>{const m=document.getElementById('main');return m&&new RegExp(r).test(m.innerText)&&!m.querySelector('.spin')},re.source,{timeout:20000});
// ---- إعداد: لاعب حقيقي عبر واجهة اللعبة، مالك عبر SQL Editor
const G=await ctxOf();
await G.p.goto(base+'/');await G.p.waitForSelector(C+'#sw');await G.p.click(C+'#sw');await G.p.fill(C+'#em','hero@x.com');await G.p.fill(C+'#pw','secret1');await G.p.fill(C+'#dn','البطل');await G.p.click(C+'#go');
await G.p.waitForSelector(C+'.pick',{timeout:15000});await G.p.click(C+'.pick');await G.p.waitForSelector(C+'#cs');await G.p.selectOption(C+'#cs','sa');await G.p.click(C+'#jn');
await G.p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:30000});await G.p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});
await G.p.evaluate(()=>{window.__cloudSave&&window.__cloudSave()});await G.p.waitForTimeout(1500);
const HERO=(await q1(`select id from auth.users where email='hero@x.com'`)).id;
await node('signup','owner@x.com','secret1',{name:'المالك'});await db.query(`select public.admin_bootstrap_owner('owner@x.com')`);
await node('signup','staff@x.com','secret1',{name:'موظف'});
// ---- 1) لاعب عادي لا يدخل اللوحة
let A=await ctxOf();await adminLogin(A.p,'hero@x.com');await A.p.waitForFunction(()=>/ليس من فريق الإدارة/.test(document.body.innerText),null,{timeout:15000});
ok(true,'لاعب عادي: «ليس من فريق الإدارة»');ok(!(await A.p.$('nav.side')),'لا قائمة ولا بيانات للاعب العادي');
ok((await q1(`select count(*)::int c from public.admin_access_log where user_id=$1 and event='not_admin'`,[HERO])).c>=1,'محاولة الدخول مسجّلة');
ok(!A.errs.length,'بلا أخطاء JS/CSP '+A.errs.join('|'));await A.ctx.close();
// ---- 2) المالك: MFA إلزامي
const O=await ctxOf();await adminLogin(O.p,'owner@x.com');await O.p.waitForSelector('input[autocomplete=one-time-code]',{timeout:15000});
ok(await O.p.$('img[alt=QR]'),'تسجيل MFA: رمز QR يظهر لأول مرة');
await O.p.fill('input[autocomplete=one-time-code]','000000');await O.p.click('.login .btn:not(.s)');await O.p.waitForTimeout(800);
ok(/رمز غير صحيح/.test(await O.p.innerText('.login')),'رمز خاطئ: رفض');
// إعادة التحميل بعد إعداد غير مكتمل: لا تعارض اسم ولا رسالة «A»، يُحذف الإعداد القديم ويظهر QR جديد
await O.p.reload();await O.p.waitForSelector('input[autocomplete=one-time-code]',{timeout:15000});
{const tx=await O.p.innerText('.login');ok(await O.p.$('img[alt=QR]')&&!/already exists|⚠️ A\b/.test(tx)&&/EMPIRE X Admin/.test(tx),'إعادة الإعداد بعد محاولة غير مكتملة: QR جديد بلا خطأ تعارض');
 ok((FAKE.unenrolls||0)>=1,'الإعداد السابق غير المكتمل أُلغي ('+(FAKE.unenrolls||0)+')');ok((FAKE.issuers||[]).every(x=>/^EMPIRE X Admin (Production|Staging)$/.test(x)),'اسم المُصدِر يميّز البيئة: '+JSON.stringify(FAKE.issuers))}
await O.p.fill('input[autocomplete=one-time-code]','12');await O.p.click('.login .btn:not(.s)');ok(/6 أرقام/.test(await O.p.innerText('.login')),'رمز ناقص: رسالة واضحة');
await O.p.fill('input[autocomplete=one-time-code]','123 456');await O.p.click('.login .btn:not(.s)');
await O.p.waitForSelector('nav.side',{timeout:20000});ok(true,'رمز بمسافة («123 456») يُقبل بعد التنظيف');

await waitMain(O.p,/الحسابات المسجلة/);ok(true,'بعد MFA: لوحة المؤشرات');
const total=(await q1(`select count(*)::int c from public.profiles`)).c;
const kpi=await O.p.evaluate(()=>{const c=[...document.querySelectorAll('.kpi')].find(x=>/الحسابات المسجلة/.test(x.innerText));return c&&c.querySelector('.v').innerText});
ok(kpi&&Number(kpi.replace(/[^\d٠-٩]/g,'').replace(/[٠-٩]/g,d=>'٠١٢٣٤٥٦٧٨٩'.indexOf(d)))===total,'المؤشر = قاعدة البيانات ('+kpi+' / '+total+')');
const secs=await O.p.$$eval('nav.side a',a=>a.map(x=>x.dataset.id));const V1=['dashboard','players','servers','events','missions','rewards','notify','countries','economy','store','support','analytics','team','audit','errors','game'];ok(V1.every(x=>secs.includes(x))&&secs.length===V1.length+secs.filter(x=>x.startsWith('v2_')).length,'المالك يرى الأقسام الـ16 كاملة + أقسام v2 ('+secs.length+'): '+secs.join(','));
// ---- 3) البحث عن لاعب + ملف + تحذير
await O.p.fill('header input.search','البطل');await O.p.press('header input.search','Enter');await waitMain(O.p,/نتيجة/);
await O.p.click('#main tbody tr');await O.p.waitForSelector('aside.drawer .tabs',{timeout:12000});ok(/hero@x.com/.test(await O.p.innerText('aside.drawer')),'ملف اللاعب: البريد ظاهر للمالك');
for(const tab of ['prog','trade','sess','log'])await O.p.click(`aside.drawer .tabs button[data-id=${tab}]`);ok(true,'تبويبات الملف تعمل');
await O.p.click('aside.drawer button:has-text("تحذير")');await O.p.waitForSelector('.modal textarea');const tas=await O.p.$$('.modal textarea');await tas[0].fill('يرجى الالتزام');await tas[1].fill('سلوك مخالف في المحادثة');await O.p.click('.modal .mf .btn:not(.s)');
await O.p.waitForFunction(()=>/تحذيرات\s*1/.test(document.querySelector('aside.drawer')?.innerText||''),null,{timeout:10000}).catch(()=>{});
ok((await q1(`select warnings from public.profiles where id=$1`,[HERO])).warnings===1,'التحذير طُبّق');ok((await q1(`select count(*)::int c from public.admin_audit where action='player.warn' and reason is not null`)).c===1,'التحذير في سجل التدقيق مع السبب');
await O.p.click('aside.drawer button[aria-label=إغلاق]');
// ---- 4) إنشاء حدث من المحرر + معاينة + نشر
await O.p.goto(base+'/admin/#/events');await waitMain(O.p,/حدث جديد|لا توجد بيانات/);await O.p.click('#main .btn:has-text("حدث جديد")');await O.p.waitForSelector('.modal');
const mi=await O.p.$$('.modal .form input');await mi[0].fill('مؤتمر الطاقة العالمي');
await O.p.click('.modal button:has-text("خيار")');const ch=await O.p.$('.modal .card');const ci=await ch.$$('input');await ci[0].fill('join');await ci[1].fill('المشاركة');await ci[3].fill('شاركت في المؤتمر');
const bi=await ch.$$('input[type=number]');await bi[0].fill('300');
await O.p.click('.modal button:has-text("معاينة")');await O.p.waitForSelector('.modal .preview-card',{timeout:10000});
ok(/مؤتمر الطاقة العالمي/.test(await O.p.innerText('.modal .preview-card'))&&/المشاركة/.test(await O.p.innerText('.modal .preview-card')),'معاينة الحدث كما يراه اللاعب');
ok(/الجمهور المستهدف الآن: 1/.test(N(await O.p.innerText('.modal'))),'معاينة الجمهور');
await O.p.click('.modal .mf .btn:not(.s)');await waitMain(O.p,/مؤتمر الطاقة العالمي/);
await O.p.click('#main button:has-text("نشر")');await O.p.fill('.modal textarea','إطلاق الحدث');await O.p.click('.modal .mf .btn:not(.s)');await waitMain(O.p,/نشط/);ok(true,'نشر الحدث: نشط');
// ---- 5) الحدث داخل اللعبة والاستجابة على الخادم
await G.p.reload();await G.p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:30000});await G.p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});
await G.p.waitForFunction(()=>/🎯\s*\d/.test(document.getElementById('pcbtn')?.textContent||''),null,{timeout:15000});ok(true,'زر المحتوى في اللعبة مع عدّاد');
const g0=await G.p.evaluate(()=>S.res.gold);await G.p.click('#pcbtn');await G.p.waitForSelector('#pcview .pc_ev');ok(/مؤتمر الطاقة العالمي/.test(await G.p.innerText('#pcview')),'الحدث يظهر داخل اللعبة');
await G.p.click('#pcview .pc_ev');await G.p.waitForFunction(g=>S.res.gold>=g+299,g0,{timeout:15000});const g1=await G.p.evaluate(()=>S.res.gold);
ok(Math.round(g1-g0)===300,'الأثر طُبّق على الخادم ثم انعكس في اللعبة (+300)');
await G.p.waitForSelector('#pcview');ok(/تمت الاستجابة/.test(await G.p.innerText('#pcview')),'لا استجابة ثانية');
ok((await q1(`select count(*)::int c from public.econ_ledger where user_id=$1 and kind='event'`,[HERO])).c===1,'سجل اقتصادي واحد للحدث');
await G.p.click('#pcview #pc_x');
// ---- 6) حملة جوائز من المحرر: معاينة → حفظ → اعتماد → إطلاق → استلام مرة واحدة رغم الضغط المزدوج
await O.p.goto(base+'/admin/#/rewards');await waitMain(O.p,/حملة جوائز|لا توجد بيانات/);await O.p.click('#main .btn:has-text("حملة جوائز")');await O.p.waitForSelector('.modal');
const ri=await O.p.$$('.modal .form input');await ri[0].fill('هدية الافتتاح');await O.p.fill('.modal label:has-text("السبب") input','احتفال بافتتاح السيرفر');
const rb=await O.p.$$('.modal input[type=number]');for(const x of rb){const v=await x.inputValue();if(v==='1000'){await x.fill('500');break}}
await O.p.click('.modal button:has-text("معاينة المستفيدين")');await O.p.waitForFunction(()=>/المستفيدون الآن/.test(document.querySelector('.modal')?.innerText||''),null,{timeout:10000});ok(/المستفيدون الآن: 1/.test(N(await O.p.innerText('.modal'))),'معاينة عدد المستفيدين قبل الاعتماد');
await O.p.click('.modal .mf .btn:not(.s)');await waitMain(O.p,/هدية الافتتاح/);
await O.p.click('#main button:has-text("اعتماد")');await O.p.fill('.modal textarea','مراجعة الميزانية');await O.p.click('.modal .mf .btn:not(.s)');await waitMain(O.p,/معتمد/);
await O.p.click('#main button:has-text("إطلاق")');await O.p.fill('.modal textarea','بدء التوزيع');await O.p.fill('.modal input:not([type])','LAUNCH');await O.p.click('.modal .mf .btn:not(.s)');await waitMain(O.p,/نشط/);ok(true,'حملة: مسودة ← اعتماد ← إطلاق (بكلمة تأكيد)');
const gr0=await G.p.evaluate(()=>S.res.gold);await G.p.click('#pcbtn');await G.p.waitForSelector('#pcview .pc_rw');
await G.p.evaluate(()=>{const b=document.querySelector('#pcview .pc_rw');b.click();b.disabled=false;b.click()});await G.p.waitForTimeout(3500);
ok((await q1(`select count(*)::int c from public.reward_claims where user_id=$1`,[HERO])).c===1,'ضغط مزدوج: استلام واحد فقط');
{const dg=(await G.p.evaluate(()=>S.res.gold))-gr0;ok(dg>=500&&dg<560,'الجائزة +500 انعكست في اللعبة مرة واحدة (فرق '+dg.toFixed(1)+' يشمل الدخل السلبي)')}ok((await q1(`select count(*)::int c from public.econ_ledger where user_id=$1 and kind='reward'`,[HERO])).c===1,'سجل اقتصادي واحد للجائزة');
// ---- 7) الفريق: دعوة → قبول → MFA → صلاحيات محدودة → إيقاف فوري
await O.p.goto(base+'/admin/#/team');await waitMain(O.p,/مصفوفة الأدوار/);await O.p.click('#main .btn:has-text("دعوة عضو")');await O.p.fill('.modal input[type=email]','staff@x.com');await O.p.selectOption('.modal select','customer_support');
await O.p.click('.modal .mf .btn');await O.p.waitForSelector('.modal input[readonly]');const link=await O.p.inputValue('.modal input[readonly]');ok(/#invite=[a-f0-9]{40,}/.test(link),'رابط دعوة يظهر مرة واحدة');await O.p.click('.modal .icon-btn');
const S=await ctxOf();await S.p.goto(link.replace(/^https?:\/\/[^/]+/,base));await S.p.waitForSelector('input[type=email]');await S.p.fill('input[type=email]','staff@x.com');await S.p.fill('input[type=password]','secret1');await S.p.click('.login .btn');
await S.p.waitForSelector('input[autocomplete=one-time-code]',{timeout:15000});ok(true,'العضو الجديد: الدعوة قُبلت ثم طُلب MFA');await S.p.fill('input[autocomplete=one-time-code]','123456');await S.p.click('.login .btn:not(.s)');
await S.p.waitForSelector('nav.side',{timeout:20000});const ss=await S.p.$$eval('nav.side a',a=>a.map(x=>x.dataset.id));
ok(ss.includes('players')&&ss.includes('support')&&!ss.includes('team')&&!ss.includes('audit')&&!ss.includes('economy')&&!ss.includes('store'),'خدمة العملاء: أقسام محدودة فقط: '+ss.join(','));
const staffId=(await q1(`select id from auth.users where email='staff@x.com'`)).id;
await O.p.goto(base+'/admin/#/team');await O.p.reload();await waitMain(O.p,/موظف/);await O.p.click('#main tr:has-text("موظف") button:has-text("إيقاف فوري")');await O.p.fill('.modal textarea','انتهاء العقد');await O.p.click('.modal .mf .btn:not(.s)');await O.p.waitForTimeout(800);
ok((await q1(`select active from public.admin_members where user_id=$1`,[staffId])).active===false,'الإيقاف طُبّق');
await S.p.click('nav.side a[data-id=support]');await S.p.waitForFunction(()=>/موقوفة/.test(document.body.innerText),null,{timeout:15000}).catch(()=>{});ok(!(await S.p.$('nav.side')),'الجلسة المفتوحة للعضو الموقوف تُغلق عند أول طلب');
ok(!S.errs.length,'بلا أخطاء (العضو) '+S.errs.join('|'));await S.ctx.close();
// ---- 8) اللغة والوضع والتصدير
await O.p.click('header button:has-text("English")');ok(await O.p.evaluate(()=>document.documentElement.dir==='ltr'&&/Team & Roles/.test(document.body.innerText)),'التبديل إلى الإنجليزية + LTR');
await O.p.click('header button[aria-label=Theme]');ok(await O.p.evaluate(()=>document.documentElement.getAttribute('data-theme')==='light'),'الوضع النهاري');
await O.p.click('header button:has-text("العربية")');ok(await O.p.evaluate(()=>document.documentElement.dir==='rtl'),'العودة للعربية + RTL');
await O.p.goto(base+'/admin/#/audit');await waitMain(O.p,/تحذير · لاعب/);const dl=O.p.waitForEvent('download');await O.p.click('#main .btn:has-text("CSV")');const f=await dl;ok(/audit\.csv$/.test(f.suggestedFilename()),'تصدير سجل التدقيق CSV');
ok(!O.errs.length,'بلا أخطاء JS/CSP (المالك) '+O.errs.join('|'));ok(!G.errs.length,'بلا أخطاء في اللعبة '+G.errs.join('|'));
// ---- 9) الجوال: Android و iPhone
for(const dn of ['Pixel 7','iPhone 14']){const M=await ctxOf(devices[dn]);await adminLogin(M.p,'owner@x.com','123456');await M.p.waitForSelector('nav.side',{timeout:20000});await waitMain(M.p,/الحسابات المسجلة/);
 const ov=await M.p.evaluate(()=>document.documentElement.scrollWidth-innerWidth);ok(ov<=2,dn+': بلا تمرير أفقي ('+ov+')');
 ok(await M.p.evaluate(()=>getComputedStyle(document.querySelector('nav.side')).transform!=='none'),dn+': القائمة الجانبية مخفية افتراضيًا');
 await M.p.tap('header .burger');await M.p.waitForTimeout(300);await M.p.tap('nav.side a[data-id=players]');await waitMain(M.p,/نتيجة/);await M.p.waitForTimeout(400);ok(await M.p.evaluate(()=>{const r=document.querySelector('nav.side').getBoundingClientRect();return r.left>=innerWidth-1||r.right<=1}),dn+': القائمة تعمل وتُغلق بعد التنقل للاعبين');ok(await M.p.evaluate(()=>{const b=document.querySelector('.brand').getBoundingClientRect(),x=document.querySelector('.brand b').getBoundingClientRect();return x.left>=b.left-1&&x.right<=b.right+1}),dn+': شعار EMPIRE X كامل في الشريط العلوي');
 await M.p.screenshot({path:`/tmp/admin_${dn.replace(/\s/g,'_')}.png`});ok(!M.errs.length,dn+': بلا أخطاء '+M.errs.join('|'));await M.ctx.close()}
await O.p.goto(base+'/admin/#/dashboard');await waitMain(O.p,/الحسابات المسجلة/);await O.p.screenshot({path:'/tmp/admin_desktop.png',fullPage:false});
// سجل الأخطاء في اللوحة: الوقت والخطورة والجهاز والمتصفح والإصدار — بلا بيانات شخصية
await db.query(`insert into public.error_log(user_id,message,context) values($1,'PANEL: timeout',$2)`,[HERO,JSON.stringify({src:'client',build:'b777',ua:'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Version/17.0 Mobile/15E148 Safari/604.1',online:true})]);
await O.p.goto(base+'/admin/#/errors');await waitMain(O.p,/PANEL: timeout/);
{const tx=await O.p.innerText('#main');ok(/حرج/.test(tx)&&/جوال · iOS/.test(tx)&&/Safari/.test(tx)&&/b777/.test(tx),'سجل الأخطاء: الخطورة والجهاز والنظام والمتصفح والإصدار');ok(!/Mozilla|AppleWebKit|hero@x\.com/.test(tx),'سجل الأخطاء: لا نص متصفح خام ولا بريد')}
console.log('ADMIN-UI: '+globalThis.__sum());await b.close();srv.close();process.exit(0)
