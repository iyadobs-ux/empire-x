// الجلسة والدخول: فشل مغلق، عدم الدخول دون مصادقة، تبديل الحساب، عدم الخلط بين Local Storage وحسابات Supabase
import {JSDOM} from 'jsdom';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const html0=fs.readFileSync('../deploy/public/index.html','utf8'),cloud=fs.readFileSync('../deploy/public/cloud.js','utf8');
const wait=ms=>new Promise(r=>setTimeout(r,ms));const SV='00000000-0000-0000-0000-0000000000a1';
function stub(o){const calls=[];const store={s:o.session||null};
 const c={auth:{getSession:async()=>({data:{session:store.s}}),getUser:async()=>o.getUserErr?({data:{user:null},error:{message:'JWT expired'}}):(store.s?{data:{user:store.s.user},error:null}:{data:{user:null},error:{message:'Auth session missing!'}}),
  signOut:async()=>{calls.push('signOut');store.s=null;return{}},onAuthStateChange:()=>{},signUp:async()=>({data:{},error:null}),signInWithPassword:async()=>({data:{},error:{message:'Invalid login credentials'}}),signInWithOAuth:async()=>({}),resetPasswordForEmail:async()=>({}),updateUser:async()=>({})},
  rpc:async(n,a)=>{calls.push(n);const uid=store.s&&store.s.user.id;if(!uid)return{data:null,error:{message:'AUTH_REQUIRED'}};
   if(n=='my_profile')return{data:{id:uid,name:'لاعب',banned:false,is_admin:false},error:null};
   if(n=='list_servers')return{data:[{id:SV,name:'سيرفر 1',players:1,max_players:174,status:'open',is_private:false}],error:null};
   if(n=='load_state'){const j=(o.joined||{})[uid];if(j&&a.p_server==SV)return{data:{version:1,now:new Date().toISOString(),state:j.state,country_id:j.country,name:'لاعب',flagged:false},error:null};return{data:null,error:{message:'NOT_JOINED'}}}
   if(n=='save_state')return{data:{version:(a.p_version||0)+1,dia:20},error:null};if(n=='taken_countries')return{data:[],error:null};return{data:null,error:null}},
  channel:()=>({on(){return this},subscribe(){return this}}),from:()=>({select:async()=>({data:[]})})};return{c,calls,store}}
function page(o){const st=stub(o);const url=o.url||'https://empirexgame.com/';
 const cfg=o.noCfg?'{}':'{SUPABASE_URL:"http://x",SUPABASE_ANON_KEY:"k"}';
 const html=html0.replace('<script src="config.js"></script>',`<script>window.GAME_CONFIG=${cfg}</script>`).replace('<script src="vendor/supabase.js"></script>','').replace('<script src="cloud.js"></script>',`<script>${cloud.replace(/<\/script>/g,'<\\/script>')}</script>`).replace(/<script>if\("serviceWorker"[^]*?<\/script>/,'');
 const d=new JSDOM(html,{runScripts:'dangerously',pretendToBeVisual:true,url,beforeParse(w){if(!o.noLib)w.supabase={createClient:()=>st.c};w.prompt=()=>null;w.alert=()=>{};if(o.ls)for(const k in o.ls)w.localStorage.setItem(k,o.ls[k])}});return{w:d.window,st}}
const $=(w,i)=>{const o=w.document.getElementById('cloudov');return(o&&o.querySelector('#'+i))||w.document.getElementById(i)};
const started=w=>w.eval('typeof S==="object"&&!!S&&!!S.res');
const U1={user:{id:'11111111-1111-1111-1111-111111111111',email:'alice@example.com'}},U2={user:{id:'22222222-2222-2222-2222-222222222222',email:'bob@example.com'}};
const GOOD={res:{gold:4321},start:Date.now(),last:Date.now()};
// 1) فشل مغلق
let t=page({noLib:true});await wait(800);ok($(t.w,'fc_r')&&!started(t.w),'الدومين الرسمي + المكتبة لم تُحمَّل: شاشة خطأ ولا دخول للعبة');
t=page({noCfg:true});await wait(800);ok($(t.w,'fc_r')&&!started(t.w),'الدومين الرسمي بلا إعدادات: فشل مغلق (لا وضع محلي)');
t=page({noLib:true,url:'http://localhost:3000/'});await wait(800);ok($(t.w,'fc_r')&&!started(t.w),'إعدادات موجودة + مكتبة مفقودة على localhost: فشل مغلق أيضًا');
t=page({noCfg:true,url:'http://localhost:3000/'});await wait(1500);ok(started(t.w),'بدون إعدادات على localhost فقط: الوضع المحلي للتطوير');
// 2) بلا جلسة: شاشة التسجيل
t=page({});await wait(900);ok($(t.w,'em')&&$(t.w,'pw')&&!started(t.w),'بلا جلسة: شاشة تسجيل الدخول ولا دخول للعبة');
// 3) جلسة غير صالحة (انتهت/أُلغيت)
t=page({session:U1,getUserErr:true,ls:{wk2:JSON.stringify({res:{gold:777}}),wk2_owner:U1.user.id}});await wait(1200);
ok($(t.w,'em')&&!started(t.w)&&/انتهت جلستك/.test($(t.w,'cer').textContent),'جلسة غير صالحة: شاشة الدخول مع رسالة، ولا دخول');
ok(t.w.localStorage.getItem('wk2')==null&&JSON.parse(t.w.localStorage.getItem('wk2_bak_'+U1.user.id)).res.gold==777,'تقدم الجهاز لا يُحذف: نسخة احتياطية ثم تنظيف');ok(t.st.calls.includes('signOut'),'الجلسة المنتهية تُنهى محليًا');
// 4) جلسة صالحة + سيرفر محفوظ لنفس الحساب: استئناف
const joined={[U1.user.id]:{country:'eg',state:GOOD},[U2.user.id]:{country:'de',state:{res:{gold:99},start:Date.now(),last:Date.now()}}};
t=page({session:U1,joined,ls:{['wk_server_'+U1.user.id]:SV}});await wait(2500);
ok(started(t.w)&&t.w.eval('S.res.gold')>=4321,'جلسة صالحة: استئناف التقدم من الخادم');ok(t.w.localStorage.getItem('wk2_owner')==U1.user.id,'wk2 موسوم بمالكه');
// 5) نفس الجهاز لحساب آخر: لا استئناف بمفتاح حساب غيره
t=page({session:U2,joined:{},ls:{['wk_server_'+U1.user.id]:SV}});await wait(1500);
ok(!started(t.w)&&$(t.w,'sl'),'حساب جديد على جهاز حساب آخر: قائمة السيرفرات لا استئناف تلقائي');
// 6) لاعب جديد: هوية ظاهرة (بريد مقنّع) + تبديل الحساب + اختيار السيرفر ثم الدولة
const sv=t.w.document.getElementById('cloudov').textContent;ok(/bob|•••/.test(sv)&&!/bob@example\.com/.test(sv),'البريد مقنّع في شاشة السيرفرات');
ok($(t.w,'sw_acc')&&$(t.w,'lo'),'أزرار تبديل الحساب وتسجيل الخروج ظاهرة');
await wait(400);const pick=t.w.document.querySelector('.pick');ok(!!pick,'السيرفر في القائمة');pick&&pick.click();await wait(800);ok($(t.w,'cs')&&$(t.w,'jn'),'بعد السيرفر: اختيار الدولة');
// 7) تقدم محلي قديم لحساب آخر لا يُنقل
t=page({session:U2,joined:{},ls:{wk2:JSON.stringify({res:{gold:99999}}),wk2_owner:U1.user.id,['wk_server_'+U2.user.id]:SV}});await wait(1800);
ok(!started(t.w)&&t.w.localStorage.getItem('wk2')==null,'تقدم حساب آخر لا يدخل حساب جديد (لا ترحيل)');
// 8) تسجيل الخروج وتبديل الحساب
t=page({session:U1,joined,ls:{['wk_server_'+U1.user.id]:SV}});await wait(2500);
t.w.document.getElementById('acbtn').click();await wait(900);const sw=t.w.document.querySelector('#ac_sw');ok(!!sw&&!!t.w.document.querySelector('#ac_o'),'قائمة الحساب: تبديل الحساب وتسجيل الخروج');
ok(!/alice@example\.com/.test(t.w.document.body.textContent)&&!t.w.document.body.textContent.includes(U1.user.id),'لا بريد كامل ولا معرّف مستخدم ظاهر');
sw&&sw.click();await wait(1200);ok(t.st.calls.includes('signOut'),'تبديل الحساب ينهي الجلسة');
ok(t.w.localStorage.getItem('wk2')==null&&!!t.w.localStorage.getItem('wk2_bak_'+U1.user.id),'عند الخروج: wk2 يُزال مع نسخة احتياطية (لا فقدان تقدم غير مزامَن)');
console.log(`SESSION: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
