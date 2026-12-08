// تسجيل الخروج وتبديل الحساب في Chrome حقيقي بمحاكاة Android (Pixel 7) و iPhone 14، مع Postgres حقيقي خلف خادم مصادقة تجريبي
process.argv[3]='lib';
const {ok,port,b,srv,db}=await import('./browser.test.mjs');
import {createRequire} from 'module';const {devices}=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/')('playwright');
const url=`http://localhost:${port}/`,C='#cloudov ';
async function dev(name){const ctx=await b.newContext({...devices[name],serviceWorkers:'block'});await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:`window.GAME_CONFIG={SUPABASE_URL:"http://localhost:${port}",SUPABASE_ANON_KEY:"anon",GOOGLE:false};`}));const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));return{ctx,p,errs}}
async function signup(p,email,name,cc){await p.goto(url);await p.waitForTimeout(1200);await p.click(C+'#sw');await p.fill(C+'#em',email);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn',name);await p.click(C+'#go');await p.waitForTimeout(1200);await p.click(C+'.pick');await p.waitForTimeout(600);await p.selectOption(C+'#cs',cc);await p.click(C+'#jn');await p.waitForTimeout(3000);await cm(p)}
async function login(p,email){await p.fill(C+'#em',email);await p.fill(C+'#pw','secret1');await p.click(C+'#go');await p.waitForTimeout(2500)}
const cm=p=>p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});
const inView=(p,sel)=>p.evaluate(s=>{const e=document.querySelector(s);if(!e)return'missing';const r=e.getBoundingClientRect();return r.width>=1&&r.height>=1&&r.left>=0&&r.right<=innerWidth+1&&r.top>=0&&r.bottom<=innerHeight+1?'ok':`off ${Math.round(r.left)},${Math.round(r.top)} ${Math.round(r.width)}x${Math.round(r.height)} vw=${innerWidth}`},sel);
const goldOf=async email=>Number((await db.query(`select (sp.state->'res'->>'gold') g from public.server_players sp join auth.users u on u.id=sp.user_id where u.email=$1`,[email])).rows[0]?.g);
let n=0;
for(const D of['Pixel 7','iPhone 14']){n++;const tag=D=='Pixel 7'?'Android':'iOS';const A=`a${n}@x.com`,B=`b${n}@x.com`;
 const {ctx,p,errs}=await dev(D);const seenBox=[];await p.exposeFunction('__rec',t=>seenBox.push(t));await signup(p,A,'أحمد'+n,n==1?'eg':'ma');
 ok(await p.evaluate(()=>typeof S=='object'&&!!S.res),tag+': دخول اللعبة');
 // زر «حسابي» ظاهر داخل الشاشة
 ok((await inView(p,'#acbtn'))=='ok','زر «👤 حسابي» ظاهر داخل الشاشة على '+tag+': '+await inView(p,'#acbtn'));
 // الإعدادات: بطاقة الحساب بأزرار حقيقية، بلا النص القديم وبلا «مسح التقدم»
 await p.evaluate(()=>{S.tab='set';nav();view()});await p.waitForTimeout(400);
 const st=await p.evaluate(()=>document.getElementById('main').innerText);
 ok(/الحساب/.test(st)&&!!(await p.$('#st_lo'))&&!!(await p.$('#st_sw'))&&!!(await p.$('#st_sync')),tag+': بطاقة الحساب في الإعدادات (خروج/تبديل/حفظ)');
 ok(!/غير مفعّلة بعد/.test(st)&&!/إياد الطيار/.test(st)&&!(await p.$('button[onclick="resetGame()"]')),tag+': لا نص «غير مفعّلة» ولا اسم ثابت ولا زر مسح التقدم');
 ok(!/@x\.com/.test(st)&&/•••/.test(st),tag+': البريد مقنّع');
 await p.$eval('#st_lo',e=>e.scrollIntoView({block:'center'}));const box=await (await p.$('#st_lo')).boundingBox();ok(box&&box.height>=44,tag+': زر الخروج بحجم لمس مناسب ('+(box&&box.height)+'px)');
 // تقدم جديد ثم خروج من الإعدادات بلمس حقيقي: يُحفظ على الخادم أولًا
 const target=600+n*111;await p.evaluate(g=>{S.res.gold=g;save()},target);
 await p.evaluate(()=>new MutationObserver(()=>{const e=document.getElementById('exitbox');if(e)window.__rec(e.innerText)}).observe(document.body,{childList:true,subtree:true,characterData:true}));
 await p.tap('#st_lo');await p.waitForTimeout(400);
 const seen=seenBox.join(' | ');ok(/جارٍ حفظ تقدمك/.test(seen)&&/تم حفظ تقدمك/.test(seen),tag+': رسائل الحالة: «جارٍ الحفظ» ثم «تم حفظ تقدمك» — '+seen.replace(/\n/g,' ').slice(0,120));
 await p.waitForTimeout(2500);
 ok(Math.abs((await goldOf(A))-target)<5,tag+': آخر تقدم حُفظ على الخادم قبل الخروج ('+(await goldOf(A))+')');
 ok(!!(await p.$(C+'#em'))&&!(await p.evaluate(()=>typeof S=='object'&&!!S&&!!S.res)),tag+': العودة لشاشة تسجيل الدخول');
 const ls=await p.evaluate(()=>Object.keys(localStorage));ok(!ls.includes('wk2')&&!ls.some(k=>/^sb-.*-auth-token/.test(k)),tag+': لا جلسة ولا تقدم نشط في التخزين بعد الخروج');
 ok(ls.some(k=>k.startsWith('wk2_bak_')),tag+': نسخة احتياطية محلية محفوظة (لا حذف)');
 await p.reload();await p.waitForTimeout(1500);ok(!!(await p.$(C+'#em')),tag+': بعد إعادة التحميل تبقى شاشة الدخول (الجلسة منتهية)');
 // حساب B على نفس الجهاز: لا يرى شيئًا من A
 await p.click(C+'#sw');await p.fill(C+'#em',B);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','بدر'+n);await p.click(C+'#go');await p.waitForTimeout(1500);
 ok(!!(await p.$(C+'.pick'))&&!(await p.evaluate(()=>typeof S=='object'&&!!S&&!!S.res)),tag+': B لا يدخل تقدم A تلقائيًا');
 await p.click(C+'.pick');await p.waitForTimeout(600);await p.selectOption(C+'#cs',n==1?'de':'fr');await p.click(C+'#jn');await p.waitForTimeout(3000);await cm(p);
 ok(await p.evaluate(t=>S.res.gold!=t,target),tag+': B يبدأ بتقدمه الخاص لا بتقدم A');
 // تبديل الحساب من قائمة «حسابي»
 await p.evaluate(g=>{S.res.gold=g;save()},target+7);await p.tap('#acbtn');await p.waitForTimeout(900);ok((await inView(p,'#ac_sw'))=='ok'||!!(await p.$('#ac_sw')),tag+': زر تبديل الحساب في قائمة الحساب');
 await p.$eval('#ac_sw',e=>e.scrollIntoView({block:'center'}));await p.tap('#ac_sw');await p.waitForTimeout(3000);
 ok(Math.abs((await goldOf(B))-(target+7))<5,tag+': تبديل الحساب يحفظ تقدم B أولًا');
 ok(!!(await p.$(C+'#em'))&&/الحساب الآخر/.test(await p.evaluate(()=>document.getElementById('cloudov').innerText)),tag+': شاشة الدخول مع «سجّل الدخول بالحساب الآخر»');
 await login(p,A);await p.waitForFunction(()=>typeof S=='object'&&S&&S.res&&getComputedStyle(document.getElementById('cloudov')).display=='none'||!document.querySelector('#cloudov #em:not([disabled])')?.offsetParent,null,{timeout:30000}).catch(()=>0);await p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:30000});await cm(p);
 {const g=await p.evaluate(()=>S.res.gold);ok(Math.abs(g-target)<5,tag+': العودة إلى A تستعيد تقدم A فقط ('+g+')');ok(Math.abs(g-(target+7))>=5,tag+': لا يظهر تقدم B في حساب A')}
 ok(Math.abs((await goldOf(B))-(target+7))<5&&Math.abs((await goldOf(A))-target)<5,tag+': لا اختلاط على الخادم');
 // فشل الحفظ (انقطاع الشبكة): لا خروج صامت، خيارات واضحة
 await ctx.route('**/rest/v1/rpc/save_state',r=>r.abort());await p.evaluate(()=>{S.res.gold+=3;save();S.tab='set';nav();view()});await p.waitForTimeout(300);
 await p.tap('#st_lo');await p.waitForTimeout(2500);
 const fb=await p.evaluate(()=>document.getElementById('exitbox')?.innerText||'');ok(/لم يكتمل الحفظ/.test(fb)&&!!(await p.$('#xb_r'))&&!!(await p.$('#xb_c')),tag+': انقطاع الشبكة: «لم يكتمل الحفظ» مع إعادة المحاولة/إلغاء');
 await p.tap('#xb_c');await p.waitForTimeout(300);ok(await p.evaluate(()=>typeof S=='object'&&!!S.res&&!document.getElementById('exitbox')),tag+': إلغاء يعيد للعبة دون خروج');
 await ctx.unroute('**/rest/v1/rpc/save_state');await p.tap('#st_lo');await p.waitForTimeout(3000);ok(!!(await p.$(C+'#em')),tag+': بعد عودة الشبكة يتم الخروج بنجاح');
 await p.screenshot({path:`/tmp/logout_${tag}.png`});
 ok(!errs.length,tag+': بلا أخطاء JavaScript '+errs.join('|'));await ctx.close()}
console.log('LOGOUT: '+globalThis.__sum());await b.close();srv.close();process.exit(0)
