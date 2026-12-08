// ربط البيئة: Preview/Staging لا تصل لقاعدة الإنتاج، الإنتاج لا يصل لغير قاعدته، مؤشر STAGING، روابط المصادقة، SW لا يخزّن config.js
import {JSDOM} from 'jsdom';import fs from 'fs';import os from 'os';import path from 'path';import {spawnSync} from 'child_process';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const PR='rjkytwrgtxrnpwkalfyv',ST='mcsnjftcjagrlfnwxlqs',PRU=`https://${PR}.supabase.co`,STU=`https://${ST}.supabase.co`,KEY='sb_publishable_testkey123';
// ---- 1) سكربت البناء write-config.py
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'wc-'));fs.mkdirSync(path.join(tmp,'public'));
for(const f of['write-config.py','config.production.js','config.staging.js'])fs.copyFileSync('../deploy/'+f,path.join(tmp,f));
const wc=env=>{const e={PATH:process.env.PATH};for(const k in env)if(env[k]!=null)e[k]=env[k];const r=spawnSync('python3',[path.join(tmp,'write-config.py')],{env:e,encoding:'utf8'});const cfg=fs.existsSync(path.join(tmp,'public/config.js'))?fs.readFileSync(path.join(tmp,'public/config.js'),'utf8'):'';fs.rmSync(path.join(tmp,'public/config.js'),{force:true});return{code:r.status,out:r.stdout+r.stderr,cfg}};
let r=wc({VERCEL_ENV:'preview',SUPABASE_URL:PRU,SUPABASE_PUBLISHABLE_KEY:KEY});ok(r.code!==0&&/قاعدة الإنتاج/.test(r.out)&&!r.cfg,'Preview + رابط الإنتاج: يفشل البناء');
r=wc({VERCEL_ENV:'development',SUPABASE_URL:PRU,SUPABASE_PUBLISHABLE_KEY:KEY});ok(r.code!==0,'Development + الإنتاج: يفشل');
r=wc({VERCEL_ENV:'preview',NEXT_PUBLIC_SUPABASE_URL:STU,NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:KEY});ok(r.code==0&&r.cfg.includes(ST)&&/"ENV": ?"staging"/.test(r.cfg),'Preview + Staging: يُكتب ENV=staging');
r=wc({VERCEL_ENV:'preview'});ok(r.code==0&&r.cfg.includes('mcsnjftcjagrlfnwxlqs')&&/"ENV": ?"staging"/.test(r.cfg)&&!r.cfg.includes(PR),'Preview بلا متغيرات: يُربط بـStaging (config.staging.js)، لا رجوع للإنتاج أبدًا');
r=wc({VERCEL_ENV:'development'});ok(r.code==0&&r.cfg.includes('mcsnjftcjagrlfnwxlqs')&&!r.cfg.includes(PR),'Development بلا متغيرات: Staging');
r=wc({});ok(r.code==0&&r.cfg.trim()=='window.GAME_CONFIG={};','بناء بلا بيئة Vercel: إعداد فارغ');
r=wc({VERCEL_ENV:'production'});ok(r.code==0&&r.cfg.includes(PR)&&/"ENV": ?"production"/.test(r.cfg),'Production بلا متغيرات: إعدادات الإنتاج المعتمدة');
r=wc({VERCEL_ENV:'production',SUPABASE_URL:STU,SUPABASE_PUBLISHABLE_KEY:KEY});ok(r.code!==0&&/غير الإنتاج/.test(r.out),'Production + Staging: يفشل البناء');
r=wc({VERCEL_ENV:'production',SUPABASE_URL:PRU,SUPABASE_PUBLISHABLE_KEY:KEY});ok(r.code==0&&r.cfg.includes(PR),'Production + الإنتاج: يمر');
r=wc({VERCEL_ENV:'preview',SUPABASE_URL:STU,SUPABASE_ANON_KEY:'sb_secret_abc'});ok(r.code!==0&&/مفتاح سري/.test(r.out),'مفتاح سري مرفوض');
ok(!/sb_secret_[A-Za-z0-9]/.test(fs.readFileSync('../deploy/config.production.js','utf8')+fs.readFileSync('../deploy/public/config.js','utf8')),'لا مفاتيح سرية في ملفات الإعداد');
ok(fs.readFileSync('../deploy/public/config.js','utf8').trim()=='window.GAME_CONFIG={};','config.js المرفوع فارغ (لا إعدادات إنتاج ضمنية في المعاينات)');
ok(fs.readFileSync('../deploy/write-config.py','utf8').includes(`PRODREF='${PR}'`)&&fs.readFileSync('../deploy/public/cloud.js','utf8').includes(`PRODREF="${PR}"`)&&fs.readFileSync('../deploy/public/cloud.js','utf8').includes(`STGREF="${ST}"`),'ثوابت مشاريع Supabase متطابقة في البناء والواجهة');
// ---- 2) حارس التشغيل في المتصفح
const html0=fs.readFileSync('../deploy/public/index.html','utf8'),cloud=fs.readFileSync('../deploy/public/cloud.js','utf8'),sw=fs.readFileSync('../deploy/public/sw.js','utf8');
const wait=ms=>new Promise(r=>setTimeout(r,ms));
function page(o){const calls={create:0,oauth:[],reset:[],signup:[]};
 const c={auth:{getSession:async()=>({data:{session:null}}),getUser:async()=>({data:{user:null}}),signOut:async()=>({}),onAuthStateChange:()=>{},signUp:async(a)=>{calls.signup.push(a);return{data:{user:{}},error:null}},signInWithPassword:async()=>({data:{},error:{message:'Invalid login credentials'}}),signInWithOAuth:async(a)=>{calls.oauth.push(a);return{}},resetPasswordForEmail:async(e,a)=>{calls.reset.push(a);return{}},updateUser:async()=>({data:{},error:null})},rpc:async()=>({data:null,error:null}),channel:()=>({on(){return this},subscribe(){return this}}),from:()=>({select:async()=>({data:[]})})};
 const cfg=o.cfg===undefined?`{SUPABASE_URL:"${o.db}",SUPABASE_ANON_KEY:"k",GOOGLE:true,ENV:"${o.env||''}"}`:o.cfg;
 const html=html0.replace('<script src="config.js"></script>',`<script>window.GAME_CONFIG=${cfg}</script>`).replace('<script src="vendor/supabase.js"></script>','').replace('<script src="cloud.js"></script>',`<script>${cloud}</script>`).replace(/<script>if\("serviceWorker"[\s\S]*?<\/script>/,'');
 const d=new JSDOM(html,{runScripts:'dangerously',pretendToBeVisual:true,url:o.url,beforeParse(w){w.supabase={createClient:()=>{calls.create++;return c}};w.prompt=()=>null;w.alert=()=>{}}});return{w:d.window,calls}}
const $=(w,i)=>{const o=w.document.getElementById('cloudov');return(o&&o.querySelector('#'+i))||null};
const started=w=>w.eval('typeof S==="object"&&!!S&&!!S.res');
const PREV='https://empire-x-git-review-auth-multiplayer-check-empire-x3.vercel.app/';
let t=page({url:PREV,db:STU,env:'staging'});await wait(900);
ok(!!t.w.document.getElementById('stagingbar')&&/STAGING/.test(t.w.document.title)&&$(t.w,'em')&&t.calls.create==1,'معاينة + Staging: شريط STAGING + عنوان + شاشة دخول');
t=page({url:PREV,db:PRU});await wait(700);ok(t.calls.create==0&&$(t.w,'fc_r')&&/الإنتاج/.test(t.w.document.getElementById('cloudov').textContent)&&!started(t.w),'معاينة + قاعدة الإنتاج: إيقاف ولا اتصال');
t=page({url:'http://localhost:3000/',db:PRU});await wait(700);ok(t.calls.create==0&&$(t.w,'fc_r'),'localhost + قاعدة الإنتاج: إيقاف');
t=page({url:'https://empirexgame.com/',db:STU});await wait(700);ok(t.calls.create==0&&$(t.w,'fc_r')&&/غير صحيحة/.test(t.w.document.getElementById('cloudov').textContent),'الدومين الرسمي + Staging: إيقاف');
t=page({url:'https://empirexgame.com/',db:'https://zzzzzzzzzzzzzzzzzzzz.supabase.co'});await wait(700);ok(t.calls.create==0&&$(t.w,'fc_r'),'الدومين الرسمي + مشروع مجهول: إيقاف');
t=page({url:'https://empirexgame.com/',db:PRU,env:'production'});await wait(900);ok(t.calls.create==1&&$(t.w,'em')&&!t.w.document.getElementById('stagingbar')&&!/STAGING/.test(t.w.document.title),'الدومين الرسمي + الإنتاج: يعمل بلا شريط STAGING');
t=page({url:'https://empirexgame.com/',db:'http://x'});await wait(700);ok(t.calls.create==1,'خادم غير سحابي (اختبارات/تطوير) لا يُحظر');
t=page({url:PREV,cfg:'{}'});await wait(800);ok($(t.w,'fc_r')&&!started(t.w)&&t.calls.create==0,'معاينة بلا إعدادات: فشل مغلق، لا وضع محلي');
t=page({url:'https://staging.empirexgame.com/',cfg:'{}'});await wait(800);ok($(t.w,'fc_r')&&!started(t.w),'نطاق staging فرعي بلا إعدادات: فشل مغلق');
t=page({url:'http://localhost:3000/',cfg:'{}'});await wait(1500);ok(started(t.w),'localhost بلا إعدادات: وضع التطوير المحلي فقط');
// نطاق staging فرعي: لا يُعامل كإنتاج ولا يُحوَّل للدومين الرسمي
t=page({url:'https://staging.empirexgame.com/',db:STU,env:'staging'});await wait(900);ok(t.w.__siteBase()=='https://staging.empirexgame.com'&&!!t.w.document.getElementById('stagingbar')&&$(t.w,'em'),'staging.empirexgame.com: يبقى على نفسه + شريط STAGING');
t=page({url:'https://staging.empirexgame.com/',db:PRU});await wait(700);ok($(t.w,'fc_r')&&t.calls.create==0,'staging.empirexgame.com + قاعدة الإنتاج: إيقاف');
// روابط المصادقة تبقى على نطاق Staging
for(const url of[PREV,'https://staging.empirexgame.com/']){t=page({url,db:STU,env:'staging'});await wait(900);
 $(t.w,'gg').click();ok(t.calls.oauth.length==1&&t.calls.oauth[0].options.redirectTo.startsWith(url.replace(/\/$/,'')),'Google يعود إلى '+url);
 t.w.eval('1');$(t.w,'em').value='a@b.com';$(t.w,'fp').click();await wait(200);ok(t.calls.reset.length==1&&t.calls.reset[0].redirectTo.startsWith(url.replace(/\/$/,'')),'إعادة التعيين تعود إلى '+url);
 ok(!/empirexgame\.com\/?$/.test(String(t.calls.oauth[0]&&t.calls.oauth[0].options.redirectTo))||url.includes('staging'),'لا انتقال للدومين الرسمي');}
t=page({url:PREV,db:STU,env:'staging'});await wait(900);const sgn=t.w.document.querySelector('#cloudov');
t.w.document.getElementById('cloudov').querySelector('#sg')?.click?.();
// التسجيل: emailRedirectTo
{const h=t.w.document.getElementById('cloudov').innerHTML;ok(/siteBase\(\)/.test(cloud)&&/emailRedirectTo:siteBase\(\)/.test(cloud),'تأكيد البريد يستخدم siteBase()')}
// ---- 3) Service Worker لا يخزّن config.js
ok(/config\\\.js\$\/\.test\(u\.pathname\)\)return/.test(sw)&&!/SHELL=\[[^\]]*config\.js/.test(sw),'SW: config.js خارج التخزين ولا يمر عبر SW');
const vj=JSON.parse(fs.readFileSync('../deploy/vercel.json','utf8'));ok(vj.headers.some(h=>h.source=='/config.js'&&h.headers.some(x=>x.key=='Cache-Control'&&/no-store/.test(x.value))),'ترويسة no-store لـ config.js');
// ---- 4) diag
const dg=fs.readFileSync('../deploy/public/diag.html','utf8');ok(/⛔ نسخة غير رسمية مربوطة بقاعدة الإنتاج/.test(dg)&&/slice\(0,4\)/.test(dg)&&!/add\("in","المشروع",U\)/.test(dg),'diag: يعرض البيئة ويخفي جزءًا من معرّف المشروع، ولا يطبع الرابط الكامل');
ok(!/ANON_KEY\s*\+|K\.slice|add\([^)]*,K\)/.test(dg),'diag لا يطبع المفتاح');
console.log(`ENVBIND: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
