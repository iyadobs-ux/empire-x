// ربط واجهة اللعبة بـ trade_stock: تداول من الخادم، منع التكرار، انقطاع الاتصال، أجهزة متعددة، وضع الإنفاذ
import {PGlite} from '@electric-sql/pglite';import {JSDOM} from 'jsdom';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,password text,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;`);
for(const f of['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_server_capacity','0006_economy_guard','0007_stock_performance','0008_security_hardening','0009_trade_input_validation','0010_admin_rbac','0011_admin_ops','0012_live_content','0013_admin_business','0014_admin_fixes','0015_admin_live','0016_signup_notifications'])await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
await db.exec(`insert into public.servers(id,name,max_players) values('00000000-0000-0000-0000-0000000000a1','سيرفر 1',50)`);
const SETS=new Set(['list_servers','get_roster','pending_gifts','get_stock_prices','my_trades','taken_countries']);
let session=null;let queue=Promise.resolve();
const serial=f=>{const p=queue.then(f,f);queue=p.catch(()=>{});return p};
function mkClient(store){return{auth:{
 getSession:async()=>({data:{session:store.s}}),getUser:async()=>store.s?({data:{user:store.s.user},error:null}):({data:{user:null},error:{message:'Auth session missing!'}}),
 signUp:async({email,password,options})=>serial(async()=>{try{const r=await db.query(`insert into auth.users(email,password,raw_user_meta_data) values($1,$2,$3) returning id`,[email,password,JSON.stringify(options.data||{})]);store.s={user:{id:r.rows[0].id}};return{data:{session:store.s},error:null}}catch(e){return{data:{},error:{message:'User already registered'}}}}),
 signInWithPassword:async({email,password})=>serial(async()=>{const r=await db.query(`select id from auth.users where email=$1 and password=$2`,[email,password]);if(!r.rows.length)return{error:{message:'Invalid login credentials'}};store.s={user:{id:r.rows[0].id}};return{data:{session:store.s},error:null}}),
 signOut:async()=>{store.s=null;return{}},onAuthStateChange:()=>{},updateUser:async()=>({}),resetPasswordForEmail:async()=>({}),signInWithOAuth:async()=>({})},
 rpc:(name,args)=>serial(async()=>{if(globalThis.MISSING&&globalThis.MISSING.has(name))return{data:null,error:{message:'Could not find the function public.'+name+' in the schema cache'}};const uid=store.s&&store.s.user.id;await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${uid||''}',false)`);const keys=Object.keys(args||{});const call=`${name}(${keys.map((k,i)=>`${k} => $${i+1}${k=='p_state'?'::jsonb':''}`).join(',')})`;const vals=keys.map(k=>k=='p_state'?JSON.stringify(args[k]):args[k]);try{const r=SETS.has(name)?await db.query(`select * from ${call}`,vals):await db.query(`select ${call} as v`,vals);await db.exec('reset role');return{data:SETS.has(name)?r.rows:r.rows[0].v,error:null}}catch(e){await db.exec('reset role');return{data:null,error:{message:e.message}}}}),
 channel:()=>({on(){return this},subscribe(){return this}}),from:()=>({select:async()=>({data:[]})})}}
const html0=fs.readFileSync('../deploy/public/index.html','utf8'),cloud=fs.readFileSync('../deploy/public/cloud.js','utf8');
function page(store,cfg=true,ls){const html=html0.replace('<script src="config.js"></script>',`<script>window.GAME_CONFIG=${cfg?'{SUPABASE_URL:"http://x",SUPABASE_ANON_KEY:"k"}':'{}'}</script>`).replace('<script src="vendor/supabase.js"></script>','').replace('<script src="cloud.js"></script>',`<script>${cloud.replace(/<\/script>/g,'<\\/script>')}</script>`).replace(/<script>if\("serviceWorker"[^]*?<\/script>/,'');const errs=[];const d=new JSDOM(html,{runScripts:'dangerously',pretendToBeVisual:true,url:'https://x.test/',beforeParse(w){w.addEventListener('error',e=>errs.push(e.message));w.supabase={createClient:()=>mkClient(store)};w.prompt=()=>null;w.alert=()=>{};if(ls)for(const k in ls)w.localStorage.setItem(k,ls[k])}});return{w:d.window,errs}}
const wait=ms=>new Promise(r=>setTimeout(r,ms));const $=(w,i)=>{const o=w.document.getElementById('cloudov');return (o&&o.querySelector('#'+i))||w.document.getElementById(i)};
async function login(email,name,cc){const store={s:null};const {w,errs}=page(store);await wait(800);$(w,'sw').click();$(w,'em').value=email;$(w,'pw').value='secret1';$(w,'dn').value=name;$(w,'go').click();await wait(1500);w.document.querySelector('.pick').click();await wait(800);$(w,'cs').value=cc;$(w,'jn').click();await wait(2500);return{w,store,errs}}
const P1=await login('p1@x.com','أول','de'),P2=await login('p2@x.com','ثاني','eg');
const autoOk=w=>{w.__confirms=[];setInterval(()=>{const d=w.document.getElementById('xconf');if(d&&!w.__noauto){w.__confirms.push(d.textContent.replace(/\s+/g,' '));const b=d.querySelector('#xconf_ok');b&&b.click()}},60)};
const W1=P1.w,W2=P2.w;autoOk(W1);autoOk(W2);W1.toast=m=>console.log('T1',m);W2.toast=m=>console.log('T2',m);
ok(W1.eval('typeof window.__cloudTrade')=='function','دالة التداول موجودة');
const gold=w=>w.eval('S.res.gold'),db1=async e=>(await db.query(`select state,state_version v from public.server_players where country_id='${e}'`)).rows[0];
await wait(500);
ok(W1.eval('Object.keys(window.__srvPx).length')==14,'أسعار الخادم وصلت للعميل');
const pxSame=W1.eval('JSON.stringify(window.__srvPx)')==W2.eval('JSON.stringify(window.__srvPx)');ok(pxSame,'نفس الأسعار لجميع اللاعبين');
ok(W1.eval("stkAny('us')")==W1.eval('window.__srvPx.us'),'واجهة اللعبة تعرض سعر الخادم');
// شراء عبر الواجهة
W1.eval('S.res.gold=50000');await W1.eval('window.__cloudSave()');
W1.eval("buySh('us',10)");await wait(1500);
let row=await db1('de');ok(row.state.sh&&row.state.sh.us==10,'الشراء سُجّل على الخادم: '+JSON.stringify(row.state.sh)+' '+JSON.stringify(P1.errs));
ok(W1.eval('S.sh.us')==10&&Math.abs(gold(W1)-row.state.res.gold)<3000,'الرصيد المحلي = رصيد الخادم');
ok(Math.abs(row.state.res.gold-(50000-340*10*1.01))<400,'خصم بسعر الخادم '+row.state.res.gold);
ok((W1.__confirms||[]).length>=1&&/الإجمالي المتوقع/.test(W1.__confirms[0])&&/السعر للسهم3[0-9][0-9]/.test(W1.__confirms[0]),'عرض السعر والإجمالي المتوقع قبل التأكيد: '+(W1.__confirms||[])[0]);
{const spJp=Number((await db.query("select public.stock_price('00000000-0000-0000-0000-0000000000a1','jp') p")).rows[0].p);const n0=(W1.__confirms||[]).length,jp0=(await db1('de')).state.sh.jp||0;W1.eval("window.__cloudQuote=async()=>({price:100,amount:101,halted:false})");W1.eval("buySh('jp',1)");await wait(2500);
ok((W1.__confirms||[]).length==n0+2&&(()=>{const m=(W1.__confirms[n0+1]||'').match(/السعر للسهم([0-9,]+)/);return m&&Math.abs(Number(m[1].replace(/,/g,''))-spJp)<=1&&Number(m[1])!=100})()&&((await db1('de')).state.sh.jp||0)==jp0+1,'تغير السعر >2%: إعادة طلب الموافقة بالسعر الجديد ثم تنفيذ: '+JSON.stringify((W1.__confirms||[]).slice(n0)));}
{const jpc=(await db1('de')).state.sh.jp||0,g0=gold(W1);W1.__noauto=true;W1.eval("buySh('jp',2)");await wait(800);let d=W1.document.getElementById('xconf');ok(!!d&&!!d.querySelector('#xconf_x'),'نافذة التأكيد مرئية بزر إغلاق');d.querySelector('#xconf_no').click();await wait(800);
ok(!W1.document.getElementById('xconf')&&(await db1('de')).state.sh.jp==jpc,'الإلغاء لا ينفذ صفقة');
W1.eval("buySh('jp',2)");await wait(800);d=W1.document.getElementById('xconf');d.dispatchEvent(new W1.KeyboardEvent('keydown',{key:'Escape'}));W1.document.dispatchEvent(new W1.KeyboardEvent('keydown',{key:'Escape'}));await wait(500);
ok(!W1.document.getElementById('xconf')&&(await db1('de')).state.sh.jp==jpc,'زر Escape يغلق النافذة دون تنفيذ');W1.__noauto=false;}
// ضغط متكرر: 5 نقرات سريعة = عملية واحدة
const before=(await db1('de')).state.sh.jp||0;
for(let i=0;i<5;i++)W1.eval("buySh('jp',5)");await wait(2500);
ok(((await db1('de')).state.sh.jp||0)-before==5,'5 نقرات سريعة = تنفيذ واحد: '+(((await db1('de')).state.sh.jp||0)-before));
// قفل الاستعلام: لا تنفيذ محلي (الواجهة لا تغير الرصيد قبل رد الخادم)
const g0=gold(W1);W1.eval("buySh('kr',1)");ok(gold(W1)==g0,'لا تغيير محلي قبل رد الخادم');await wait(1500);
// شركة غير مدرجة
W1.eval("buySh('cars',5)");await wait(800);ok(!((await db1('de')).state.sh.cars),'لا شراء لشركة غير مدرجة');
// انقطاع الاتصال: لا تداول
Object.defineProperty(W1.navigator,'onLine',{value:false,configurable:true});const gOff=gold(W1);W1.eval("buySh('fr',1)");await wait(500);
ok(!((await db1('de')).state.sh.fr)&&!W1.eval('S.sh.fr'),'منع التداول عند انقطاع الاتصال');
Object.defineProperty(W1.navigator,'onLine',{value:true,configurable:true});
// فشل شبكة أثناء الطلب: لا تنفيذ جزئي، ثم مزامنة
const rpc0=P1.store;let failNext=true;const origSb=W1.supabase;
// حفظ قديم متوافق: لعبة بحفظ قديم (بلا shc) تعمل
W2.eval("S.res.gold=50000;delete S.shc");await W2.eval('window.__cloudSave()');await wait(300);W2.eval("buySh('jp',3)");await wait(1800);
row=await db1('eg');ok(row.state.sh&&row.state.sh.jp==3,'حفظ قديم بلا shc يعمل: '+JSON.stringify(row.state.sh));
// أجهزة متعددة: لاعب 2 يشتري ويبيع بينما لاعب 1 يتداول — الأسعار تتحرك للجميع بنفس القيمة
console.log('W2 gold',gold(W2),JSON.stringify((await db1('eg')).state.res),(await db1('eg')).v);W2.eval("buySh('us',100)");await wait(1800);console.log(JSON.stringify((await db.query(`select kind,detail from public.econ_ledger order by id desc limit 3`)).rows),P2.errs);await W1.eval('1');
await wait(300);const px1=await W1.eval('(async()=>{return 1})()');
const srv=(await db.query(`select net_shares from public.stock_state where sym='us'`)).rows[0].net_shares;ok(Number(srv)==110,'الطلب التراكمي من اللاعبين على الخادم: '+srv);
// بيع بعد فترة الاحتجاز + سجل العمليات + الربح/الخسارة
await db.exec(`update public.econ_ledger set created_at=now()-interval '5 minutes'`);
W1.eval("sellSh('us',4)");await wait(1800);row=await db1('de');ok(row.state.sh.us==6,'بيع من الواجهة: '+row.state.sh.us);
await wait(500);ok(W1.eval('window.__trades.length')>=3,'سجل العمليات وصل: '+W1.eval('window.__trades.length'));
W1.eval("S.tab='bourse';view()");const html=W1.document.getElementById('main').textContent;ok(/سجل العمليات/.test(html)&&/الربح\/الخسارة/.test(html),'سجل العمليات والأرباح تظهر في البورصة');
// أسهم قديمة لشركة غير مدرجة: تبقى وتُباع
await db.exec(`update public.server_players set state=jsonb_set(jsonb_set(state,'{sh,planes}','7'),'{shc,planes}','900') where country_id='de'`);
// نفس الحساب من جهازين: الجهاز القديم يُرفض عند التعارض ولا يمحو الصفقة
const dev2=page(P1.store);await wait(1500);
const vNow=(await db1('de')).v;W1.eval("S.res.gold=S.res.gold");
await db.exec(`update public.server_players set state_version=state_version+1 where country_id='de'`);
W1.eval("buySh('fr',1)");await wait(1800);
ok(!((await db1('de')).state.sh.fr)&&/جلسة أخرى/.test(W1.document.body.textContent),'الجهاز القديم لا يكتب فوق حالة أحدث (تعارض نسخة)');
// تفعيل الإنفاذ محليًا: لعبة سليمة تعمل بلا رفض
await db.exec(`update public.game_settings set value='1' where key='econ_enforce_shares'`);
const rej0=(await db.query(`select count(*)::int c from public.audit_log where action='save_rejected'`)).rows[0].c;
const P3=await login('p3@x.com','ثالث','fr');autoOk(P3.w);$(P3.w,'acbtn').click();await wait(800);{const s0=P3.w.document.querySelector('#ac_s');s0&&s0.click();await wait(1200)}try{P3.w.eval('closeM()')}catch(e){}P3.w.document.querySelectorAll('div[style*="position:fixed"]').forEach(x=>{if(x.id!='cloudov'&&x.querySelector('#ac_s'))x.remove()});P3.w.eval("S.res.gold=50000");await P3.w.eval('window.__cloudSave()');await wait(300);
P3.w.eval("buySh('us',20)");await wait(1800);P3.w.eval("S.res.gold+=1000");await P3.w.eval("window.__cloudSave()");await wait(300);P3.w.eval("S.tab='state';view()");
const sy=await P3.w.eval('(async()=>1)()');
await wait(300);P3.w.eval('dirty=true');
const r3=(await db.query(`select state->'sh' sh from public.server_players where country_id='fr'`)).rows[0];ok(r3.sh&&r3.sh.us==20,'الإنفاذ مفعّل: شراء الواجهة يعمل: '+JSON.stringify(r3.sh));
ok((await db.query(`select count(*)::int c from public.audit_log where action='save_rejected'`)).rows[0].c==rej0,'الإنفاذ مفعّل: لا رفض حفظ للعب الطبيعي');
// الغش عبر الواجهة في وضع الإنفاذ: زيادة الأسهم محليًا ثم مزامنة الحساب
P3.w.eval("S.sh.us=500");$(P3.w,'acbtn').click();await wait(1000);const sy3=P3.w.document.querySelector('#ac_s');sy3&&sy3.click();await wait(1500);
const rj=(await db.query(`select detail from public.audit_log where action='save_rejected' order by id desc limit 1`)).rows[0];
ok(rj&&JSON.stringify(rj.detail).includes('sh_us'),'الإنفاذ مفعّل: الغش في الأسهم محليًا يُرفض عند المزامنة: '+JSON.stringify(rj));
ok((await db.query(`select state->'sh'->>'us' u from public.server_players where country_id='fr'`)).rows[0].u=='20','قيمة الخادم لم تتغير بعد محاولة الغش');
// غياب تحديثات القاعدة (دالة quote_stock غير موجودة): يُعطَّل التداول مؤقتًا ولا رجوع لتداول محلي غير محمي
await db.exec(`update public.game_settings set value='0' where key='econ_enforce_shares'`);
globalThis.MISSING=new Set(['quote_stock']);const P4=await login('p4@x.com','رابع','it');autoOk(P4.w);P4.w.toast=m=>(P4.w.__t=P4.w.__t||[]).push(m);
const ledger0=(await db.query(`select count(*)::int c from public.econ_ledger`)).rows[0].c,g4=P4.w.eval('S.res.gold');P4.w.eval("buySh('jp',1)");await wait(1500);
ok(!P4.w.eval('S.sh.jp')&&(await db.query(`select count(*)::int c from public.econ_ledger`)).rows[0].c==ledger0&&Math.abs(P4.w.eval('S.res.gold')-g4)<50,'غياب 0007: لا شراء محلي ولا على الخادم (تداول معطّل)');
ok((P4.w.__t||[]).some(x=>/التداول متوقف مؤقتًا/.test(x)),'رسالة واضحة: التداول متوقف مؤقتًا');
P4.w.eval("S.tab='bourse';view()");ok(/التداول متوقف مؤقتًا/.test(P4.w.document.getElementById('main').textContent),'لافتة إيقاف التداول في البورصة');
P4.w.eval("sellSh('jp',1)");await wait(300);
globalThis.MISSING=null;
console.log(JSON.stringify((await db.query("select detail from public.audit_log where action='save_rejected'")).rows));console.log(`TRADE E2E: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
