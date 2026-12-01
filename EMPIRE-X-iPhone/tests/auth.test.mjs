// فحص تسجيل الدخول واللعب الجماعي في Chrome حقيقي عبر مكتبة Supabase الحقيقية وخادم محاكٍ فوق Postgres
process.argv[3]='lib';
const {ok,port,b,srv,db}=await import('./browser.test.mjs');
import {createRequire} from 'module';const require=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/');
const FAKE=globalThis.__FAKE;const url=`http://localhost:${port}/`;const C='#cloudov ';
const cfg=(over)=>`window.GAME_CONFIG=${JSON.stringify({SUPABASE_URL:`http://localhost:${port}`,SUPABASE_ANON_KEY:'sb_publishable_test',...over})};`;
async function ctxOf(over){const ctx=await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'});await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:cfg(over)}));const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));return{ctx,p,errs}}
const txt=(p,s)=>p.textContent(s).catch(()=>'');
const SQL=async(q)=>(await db.query(q)).rows;
async function signup(p,email,name,pw='secret1'){await p.fill(C+'#em',email);await p.fill(C+'#pw',pw);await p.click(C+'#sw');await p.fill(C+'#em',email);await p.fill(C+'#pw',pw);await p.fill(C+'#dn',name);await p.click(C+'#go');await p.waitForTimeout(1500)}
// ================= A) تأكيد البريد
FAKE.confirm=true;
{const {ctx,p,errs}=await ctxOf();await p.goto(url);await p.waitForTimeout(1500);
 await p.click(C+'#sw');await p.fill(C+'#em','conf@x.com');await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','مؤكد');await p.click(C+'#go');await p.waitForTimeout(1500);
 ok(/رسالة تأكيد/.test(await txt(p,C+'#cer')),'إنشاء حساب مع تأكيد البريد: تظهر رسالة «أرسلنا رسالة تأكيد»: '+await txt(p,C+'#cer'));
 ok(!(await p.$(C+'.pick')),'لا دخول قبل التأكيد');
 await p.click(C+'#sw');await p.fill(C+'#em','conf@x.com');await p.fill(C+'#pw','secret1');await p.click(C+'#go');await p.waitForTimeout(1200);
 ok(/أكّد بريدك/.test(await txt(p,C+'#cer')),'الدخول قبل التأكيد مرفوض برسالة عربية: '+await txt(p,C+'#cer'));
 FAKE.confirmed.add('conf@x.com');await p.click(C+'#go');await p.waitForTimeout(1500);
 ok(await p.$(C+'.pick'),'بعد التأكيد يدخل المستخدم ويرى السيرفرات');await ctx.close()}
FAKE.confirm=false;
// ================= B) Google
for(const g of[false,true]){FAKE.google=g;const {ctx,p}=await ctxOf();await p.goto(url);await p.waitForTimeout(1800);
 const btn=await p.$(C+'#gg');ok(!!btn===g,'زر Google '+(g?'يظهر عند تفعيله في Supabase (كشف تلقائي)':'مخفي عندما يكون غير مفعّل'));
 if(g){await p.click(C+'#gg');await p.waitForTimeout(1200);const a=FAKE.authorize.pop()||'';ok(/provider=google/.test(a)&&decodeURIComponent(a).includes('redirect_to=http://localhost:'+port),'الزر يوجّه إلى Supabase OAuth مع redirect_to الصحيح: '+decodeURIComponent(a).slice(0,90))}
 await ctx.close()}
FAKE.google=false;
// ================= C) استعادة كلمة المرور
{const {ctx,p,errs}=await ctxOf();await p.goto(url);await p.waitForTimeout(1500);await signup(p,'rec@x.com','مستعيد','oldpass1');
 await p.evaluate(()=>{localStorage.clear()});await p.goto(url);await p.waitForTimeout(1200);
 await p.fill(C+'#em','rec@x.com');await p.click(C+'#fp');await p.waitForTimeout(1000);
 ok(FAKE.recover.includes('rec@x.com')&&/رابط استعادة/.test(await txt(p,C+'#cer')),'طلب استعادة كلمة المرور يصل إلى Supabase ويظهر تأكيد للمستخدم');
 // محاكاة فتح رابط الاستعادة (وصول مع type=recovery)
 const uid=(await SQL(`select id from auth.users where email='rec@x.com'`))[0].id;
 const b64=o=>Buffer.from(JSON.stringify(o)).toString('base64url');const tok=b64({alg:'none'})+'.'+b64({sub:uid,role:'authenticated',exp:Math.floor(Date.now()/1000)+3600})+'.x';
 await p.evaluate(()=>localStorage.clear());await p.goto('about:blank');await p.goto(url+'#access_token='+tok+'&refresh_token=r&expires_in=3600&token_type=bearer&type=recovery');await p.waitForTimeout(2500);
 ok(/كلمة مرور جديدة/.test(await txt(p,C)),'رابط الاستعادة يفتح شاشة «كلمة مرور جديدة»');
 await p.fill(C+'#pw','newpass9');await p.click(C+'#go');await p.waitForTimeout(1800);
 ok(FAKE.pwUpdates.includes(uid),'كلمة المرور الجديدة حُفظت في المصادقة');
 await ctx.close();
 const n=await ctxOf();await n.p.goto(url);await n.p.waitForTimeout(1500);await n.p.fill(C+'#em','rec@x.com');await n.p.fill(C+'#pw','newpass9');await n.p.click(C+'#go');await n.p.waitForTimeout(1500);ok(await n.p.$(C+'.pick'),'الدخول بكلمة المرور الجديدة ينجح');
 await n.p.evaluate(()=>localStorage.clear());await n.p.goto(url);await n.p.waitForTimeout(1200);await n.p.fill(C+'#em','rec@x.com');await n.p.fill(C+'#pw','oldpass1');await n.p.click(C+'#go');await n.p.waitForTimeout(1200);ok(/غير صحيحة/.test(await txt(n.p,C+'#cer')),'كلمة المرور القديمة لم تعد تعمل');await n.ctx.close()}
// ================= D) السيرفرات والمقاعد لحظيًا + E) الدول لحظيًا
const ADM=(await SQL(`insert into auth.users(email,password,raw_user_meta_data) values('adm@x.com','admpass1','{"name":"المدير"}') returning id`))[0].id;await db.exec(`update public.profiles set is_admin=true where id='${ADM}'`);
await db.exec(`insert into public.servers(name,max_players) values('السيرفر الثاني',5)`);await db.exec(`update public.servers set max_players=174 where name='سيرفر 1'`);
const S1=(await SQL(`select id from public.servers order by created_at limit 1`))[0].id,S2=(await SQL(`select id from public.servers where name like 'السيرفر الثاني%'`))[0].id;
const mk=async(e,n)=>(await SQL(`insert into auth.users(email,password,raw_user_meta_data) values('${e}','pw123456','{"name":"${n}"}') returning id`))[0].id;
const as=async(u,s,pr)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false)`);try{return(await db.query(s,pr||[])).rows}finally{await db.exec('reset role')}};
{const {ctx,p,errs}=await ctxOf();await p.goto(url);await p.waitForTimeout(1200);await signup(p,'live@x.com','مراقب');
 const cards=await p.$$eval(C+'.cd',e=>e.map(x=>x.innerText));ok(cards.length>=2&&cards.some(c=>/المقاعد المتبقية 174/.test(c))&&cards.some(c=>/المقاعد المتبقية 5/.test(c)),'قائمة السيرفرات تعرض المسجلين والمقاعد المتبقية وحالة كل سيرفر: '+cards.map(c=>c.replace(/\s+/g,' ').slice(0,70)).join(' | '));
 ok(cards.every(c=>/🟢 مفتوح/.test(c)),'الحالة «مفتوح» تظهر');
 // لاعبون آخرون يملؤون مقاعد السيرفر الثاني أثناء المشاهدة
 const others=[];for(let i=0;i<5;i++)others.push(await mk(`o${i}@x.com`,`لاعب ${i}`));
 for(let i=0;i<3;i++)await as(others[i],`select public.join_server('${S2}','${['eg','sa','tr'][i]}')`);
 await p.waitForTimeout(9500);let t=await p.$$eval(C+'.cd',e=>e.map(x=>x.innerText.replace(/\s+/g,' ')));ok(t.some(c=>/3 \/ 5/.test(c)&&/المقاعد المتبقية 2/.test(c)),'العداد يتحدّث لحظيًا (3/5، متبقٍ 2) دون إعادة تحميل: '+t.map(c=>c.slice(0,60)).join('|'));
 await as(others[3],`select public.join_server('${S2}','fr')`);await as(others[4],`select public.join_server('${S2}','de')`);
 await p.waitForTimeout(9500);t=await p.$$eval(C+'.cd',e=>e.map(x=>x.innerText.replace(/\s+/g,' ')));ok(t.some(c=>/5 \/ 5/.test(c)&&/🟠 ممتلئ/.test(c)),'السيرفر الممتلئ يظهر «ممتلئ» (5/5)');
 await db.exec(`update public.servers set status='closed' where id='${S2}'`);await p.waitForTimeout(9500);t=await p.$$eval(C+'.cd',e=>e.map(x=>x.innerText.replace(/\s+/g,' ')));ok(t.some(c=>/🔴 مغلق/.test(c)),'السيرفر المغلق يظهر «مغلق»');
 await db.exec(`update public.servers set status='open',max_players=174 where id='${S2}'`);
 // E) شاشة الدول: تحديث حي للمحجوز
 await p.click(C+'.pick >> nth=0');await p.waitForTimeout(800);
 const s0=await txt(p,C+'#cst');ok(/المتاح 175 دولة/.test(s0),'شاشة الدول تعرض المتاح والمحجوز: '+s0);
 await p.selectOption(C+'#cs','jp');const j=await mk('jp@x.com','ياباني');await as(j,`select public.join_server('${S1}','jp')`);
 await p.waitForTimeout(7500);const opt=await p.$eval(C+'#cs option[value=jp]',o=>({d:o.disabled,t:o.textContent}));ok(opt.d&&/محجوزة/.test(opt.t),'اليابان صارت «محجوزة» أثناء المشاهدة دون إعادة تحميل');
 ok(/حُجزت هذه الدولة للتو/.test(await txt(p,C+'#cer')),'تنبيه للاعب بأن دولته المختارة حُجزت للتو');
 ok(/المحجوز 1 من 175/.test(await txt(p,C+'#cst')),'العداد: '+await txt(p,C+'#cst'));
 // محاولة حجز دولة محجوزة عبر الواجهة (سباق): نحجزها خارج الصفحة ثم نضغط انضمام
 await p.selectOption(C+'#cs','br');const k=await mk('br@x.com','برازيلي');await as(k,`select public.join_server('${S1}','br')`);
 await p.click(C+'#jn');await p.waitForTimeout(1200);ok(/محجوزة|حُجزت/.test(await txt(p,C+'#cer')),'الانضمام لدولة حُجزت قبل لحظات يُرفض برسالة واضحة: '+await txt(p,C+'#cer'));
 await p.selectOption(C+'#cs','kr');await p.click(C+'#jn');await p.waitForTimeout(3500);
 ok(await p.evaluate(()=>window.__cloud&&window.__cloud.country)=='kr'&&await p.evaluate(()=>document.getElementById('main').innerText.length)>200,'الانضمام بدولة متاحة ينجح وتبدأ اللعبة');
 ok((await SQL(`select count(*)::int c from public.server_players where server_id='${S1}' and country_id in ('kr','jp','br')`))[0].c==3,'كل دولة محجوزة للاعب واحد فقط في قاعدة البيانات');
 ok(!errs.length,'بلا أخطاء JS: '+errs.join('|'));
 // F) حفظ التقدم + استعادته من جهاز آخر
 await p.evaluate(()=>{S.res.gold=4242;S.res.food=777;save()});await p.evaluate(()=>document.getElementById('acbtn').click());await p.waitForTimeout(600);await p.click('#ac_s');await p.waitForTimeout(1500);
 const row=(await SQL(`select (state->'res'->>'gold')::numeric g from public.server_players where country_id='kr' and server_id='${S1}'`))[0];ok(Math.round(row.g)==4242,'التقدم محفوظ في قاعدة البيانات لهذا اللاعب: '+row.g);
 await ctx.close();
 // جهاز آخر (سياق جديد بلا تخزين)
 const d2=await ctxOf();await d2.p.goto(url);await d2.p.waitForTimeout(1200);await d2.p.fill(C+'#em','live@x.com');await d2.p.fill(C+'#pw','secret1');await d2.p.click(C+'#go');await d2.p.waitForTimeout(1500);
 await d2.p.click(C+'.pick >> nth=0');await d2.p.waitForTimeout(3500);
 const g2=await d2.p.evaluate(()=>({c:window.__cloud&&window.__cloud.country,g:Math.round(S.res.gold),f:Math.round(S.res.food),len:document.getElementById('main').innerText.length}));
 ok(g2.c=='kr'&&g2.g>=4242&&g2.g<4300&&g2.len>200,'جهاز آخر: يدخل مباشرة بدولته نفسها ويستعيد تقدمه (ذهب '+g2.g+') — '+JSON.stringify(g2));
 // تقدم لاعب آخر مستقل
 const other=(await SQL(`select (state->'res'->>'gold') g from public.server_players where server_id='${S1}' and country_id='jp'`))[0];ok(other&&other.g==null,'تقدم لاعبين آخرين لم يتأثر');
 ok(!d2.errs.length,'بلا أخطاء JS في الجهاز الثاني');await d2.ctx.close()}
// ================= G) لوحة الإدارة: إنشاء سيرفرات إضافية
{const {ctx,p}=await ctxOf();await p.goto(url+'admin.html');await p.waitForTimeout(1200);
 await p.fill('#em','adm@x.com');await p.fill('#pw','admpass1');await p.click('#go');await p.waitForTimeout(1800);
 await p.click('button:has-text("السيرفرات")');await p.waitForTimeout(1200);
 ok(await p.$('#mk'),'لوحة الإدارة: تبويب السيرفرات يفتح');
 ok((await p.$eval('#m',e=>e.max))=='175','حقل السعة محدود بـ 175');
 await p.fill('#n','سيرفر الموسم الجديد');await p.fill('#m','174');await p.click('#mk');await p.waitForTimeout(1500);
 ok((await SQL(`select max_players from public.servers where name='سيرفر الموسم الجديد'`))[0]?.max_players==174,'الإدارة أنشأت سيرفرًا جديدًا بسعة 174');
 await p.fill('#n','سيرفر كبير');await p.fill('#m','500');await p.click('#mk');await p.waitForTimeout(1200);
 ok(/بين 1 و175/.test(await txt(p,'#er')),'سعة 500 مرفوضة برسالة عربية: '+await txt(p,'#er'));
 ok((await SQL(`select count(*)::int c from public.servers where name='سيرفر كبير'`))[0].c==0,'لم يُنشأ سيرفر بسعة غير مسموحة');
 await ctx.close();
 // غير المدير لا يدخل
 const n=await ctxOf();await n.p.goto(url+'admin.html');await n.p.waitForTimeout(1000);await n.p.fill('#em','live@x.com');await n.p.fill('#pw','secret1');await n.p.click('#go');await n.p.waitForTimeout(1800);
 ok(!(await n.p.$('#mk'))&&!(await n.p.$('button:has-text("السيرفرات")')),'لاعب عادي لا يرى لوحة الإدارة');await n.ctx.close();
 // السيرفر الجديد يظهر للاعبين
 const q=await ctxOf();await q.p.goto(url);await q.p.waitForTimeout(1200);await q.p.fill(C+'#em','live@x.com');await q.p.fill(C+'#pw','secret1');await q.p.click(C+'#go');await q.p.waitForTimeout(2000);
 ok((await q.p.$$eval(C+'.cd',e=>e.map(x=>x.innerText))).some(c=>/سيرفر الموسم الجديد/.test(c)),'السيرفر الجديد يظهر في قائمة اللاعبين');await q.ctx.close()}
// ================= H) لاعبان حقيقيان في متصفحين: دردشة عامة وخاصة وصداقة
{const A=await ctxOf(),B=await ctxOf();
 for(const [x,e,n,c] of[[A,'chatA@x.com','أحمد','ae'],[B,'chatB@x.com','بدر','ma']]){await x.p.goto(url);await x.p.waitForTimeout(1200);await signup(x.p,e,n);await x.p.click(C+'.pick >> nth=0');await x.p.waitForTimeout(700);await x.p.selectOption(C+'#cs',c);await x.p.click(C+'#jn');await x.p.waitForTimeout(3500)}
 for(const x of[A,B]){await x.p.evaluate(()=>{try{closeM()}catch(e){}});await x.p.waitForTimeout(150);await x.p.evaluate(()=>{try{UXO.skip()}catch(e){}});await x.p.click('#sc-fab');await x.p.waitForTimeout(500);await x.p.click('.sc-row[data-ch^="pub:"]');await x.p.waitForTimeout(800)}
 await A.p.fill('#sc-in','مرحبا من أحمد');await A.p.click('[data-a=send]');await A.p.waitForTimeout(10500);
 ok(/مرحبا من أحمد/.test(await B.p.textContent('#sc-b')),'الرسالة العامة تصل للاعب الثاني في متصفح آخر (عبر الاستطلاع لأن WebSocket غير متاح في الاختبار)');
 ok(!A.errs.length&&!B.errs.length,'بلا أخطاء JS في اللاعبين: '+A.errs.concat(B.errs).join('|'));
 await A.ctx.close();await B.ctx.close()}
console.log('AUTH/MULTIPLAYER: '+globalThis.__sum());await b.close();srv.close();process.exit(0);
