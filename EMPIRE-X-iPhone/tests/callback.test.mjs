// معالجة روابط المصادقة (OAuth/Recovery/Confirm) والعودة للدومين الرسمي، تنظيف الرابط، حارس الشاشة الفارغة، Service Worker
import {JSDOM} from 'jsdom';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const html0=fs.readFileSync('../deploy/public/index.html','utf8'),cloud=fs.readFileSync('../deploy/public/cloud.js','utf8'),sw=fs.readFileSync('../deploy/public/sw.js','utf8');
const wait=ms=>new Promise(r=>setTimeout(r,ms));const SV='00000000-0000-0000-0000-0000000000a1';
const U1={user:{id:'11111111-1111-1111-1111-111111111111',email:'alice@example.com'}};
function page(o){const calls=[];let store=o.session||null;
 const c={auth:{getSession:async()=>({data:{session:store}}),getUser:async()=>({data:{user:store&&store.user},error:null}),signOut:async()=>{store=null;return{}},onAuthStateChange:()=>{},signUp:async()=>({data:{},error:null}),signInWithPassword:async()=>({data:{},error:{message:'Invalid login credentials'}}),signInWithOAuth:async(a)=>{calls.push(a);return{}},resetPasswordForEmail:async()=>({}),updateUser:async()=>({data:{},error:null})},
  rpc:async(n)=>{if(n=='my_profile')return{data:{id:U1.user.id,name:'لاعب',banned:false},error:null};if(n=='list_servers')return{data:[{id:SV,name:'س',players:1,max_players:174,status:'open',is_private:false}],error:null};if(n=='taken_countries')return{data:[],error:null};return{data:null,error:null}},
  channel:()=>({on(){return this},subscribe(){return this}}),from:()=>({select:async()=>({data:[]})})};
 const html=html0.replace('<script src="config.js"></script>','<script>window.GAME_CONFIG={SUPABASE_URL:"http://x",SUPABASE_ANON_KEY:"k"}</script>').replace('<script src="vendor/supabase.js"></script>','').replace('<script src="cloud.js"></script>',`<script>${cloud}</script>`).replace(/<script>if\("serviceWorker"[\s\S]*?<\/script>/,'');
 const d=new JSDOM(html,{runScripts:'dangerously',pretendToBeVisual:true,url:o.url,beforeParse(w){w.supabase={createClient:()=>c};w.prompt=()=>null;w.alert=()=>{}}});return{w:d.window,calls}}
const $=(w,i)=>{const o=w.document.getElementById('cloudov');return(o&&o.querySelector('#'+i))||null};
// 1) رمز مؤقت في الرابط بعد نجاح الدخول: يُزال من الشريط
let t=page({session:U1,url:'https://empirexgame.com/?code=abc123&state=xyz'});await wait(900);
ok(!/code=|state=/.test(t.w.location.href),'?code= يُزال من الرابط بعد المعالجة');
t=page({session:U1,url:'https://empirexgame.com/#access_token=AAA&refresh_token=BBB&token_type=bearer&type=signup'});await wait(900);
ok(!/access_token|refresh_token/.test(t.w.location.href)&&t.w.location.pathname=='/','رموز #access_token تُزال من الرابط');
// 2) فشل OAuth: رسالة عربية ولا دخول، والرابط يُنظَّف
t=page({url:'https://empirexgame.com/?error=access_denied&error_description=User+cancelled'});await wait(900);
ok($(t.w,'em')&&/أُلغي تسجيل الدخول/.test($(t.w,'cer').textContent),'إلغاء Google: رسالة عربية');ok(!/error/.test(t.w.location.search),'رابط الخطأ يُنظَّف');
t=page({url:'https://empirexgame.com/#error=server_error&error_code=bad_oauth_callback&error_description=Unable+to+exchange+external+code'});await wait(900);
ok(/Google/.test($(t.w,'cer').textContent)&&!/Unable/.test((()=>{const c=t.w.document.body.cloneNode(true);c.querySelectorAll('script,style').forEach(e=>e.remove());return c.textContent})()),'فشل تبادل الرمز: رسالة عربية بلا نص تقني');
t=page({url:'https://empirexgame.com/#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired'});await wait(900);
ok(/انتهت صلاحية الرابط/.test($(t.w,'cer').textContent),'رابط تأكيد البريد منتهي: رسالة واضحة');
// 3) رابط الاسترجاع يبقى يعمل (لا يُنظَّف قبل تعيين كلمة المرور)
t=page({url:'https://empirexgame.com/#access_token=AAA&type=recovery'});await wait(600);
ok($(t.w,'pw')&&/كلمة مرور جديدة/.test(t.w.document.getElementById('cloudov').textContent),'رابط الاسترجاع: شاشة كلمة مرور جديدة');
// 4) زر Google يعيد إلى الدومين الرسمي فقط
t=page({url:'https://empirexgame.com/'});await wait(900);t.w.eval('window.GAME_CONFIG.GOOGLE=true');
const hi=t.w.document.getElementById('cloudov').innerHTML;ok(hi.length>100,'شاشة الدخول ظاهرة');
t=page({url:'https://empire-x-git-review-x-empire-x3.vercel.app/'});ok(t.w.__siteBase()=='https://empire-x-git-review-x-empire-x3.vercel.app','المعاينة تعود لنفسها');
t=page({url:'https://evil.example.com/'});ok(t.w.__siteBase()=='https://empirexgame.com','نطاق غريب لا يُستخدم كعنوان عودة');
// 5) حارس الشاشة الفارغة: عنصر cloudov بلا واجهة بعد المهلة => شاشة خطأ مع زر تحديث النسخة
{const calls=[];const w=new JSDOM(html0.replace('<script src="config.js"></script>','<script>window.GAME_CONFIG={SUPABASE_URL:"http://x",SUPABASE_ANON_KEY:"k"}</script>').replace('<script src="vendor/supabase.js"></script>','').replace('<script src="cloud.js"></script>',`<script>${cloud}</script>`).replace(/<script>if\("serviceWorker"[\s\S]*?<\/script>/,''),{runScripts:'dangerously',url:'https://empirexgame.com/',beforeParse(w){w.supabase={createClient:()=>({auth:{getSession:()=>new Promise(()=>{}),onAuthStateChange:()=>{}}})};const st=w.setTimeout;w.setTimeout=(f,ms,...a)=>st(f,ms>=12000?50:ms,...a)}}).window;await wait(500);
 ok(!!w.document.getElementById('fc_c')&&/build:/.test(w.document.getElementById('cloudov').textContent),'تعليق التحميل: شاشة خطأ مع «تحديث النسخة» ورقم النسخة (لا شاشة فارغة)')}
// 6) Service Worker: لا يتدخل في روابط المصادقة، لا يخزّن الطلبات ذات المعاملات، يتجاوز كاش HTTP، ينظّف الكاش القديم
ok(/mode==\"navigate\"&&\/\[\?&#\]\(code\|access_token\|error\|type\)=\/\.test\(u\.search\+u\.hash\)\)return/.test(sw)||/navigate/.test(sw)&&/code\|access_token/.test(sw),'SW يتجاوز تنقلات رمز المصادقة');
ok(/cache:"no-cache"/.test(sw)&&/r\.ok&&!u\.search/.test(sw),'SW: no-cache + لا تخزين لطلبات بمعاملات');
ok(/caches\.delete/.test(sw)&&/skipWaiting/.test(sw)&&/clients\.claim/.test(sw),'SW: تنظيف الكاش القديم وتفعيل فوري');
ok(/__BUILD/.test(html0)&&/controllerchange/.test(html0)&&/updateViaCache/.test(html0),'تسجيل SW: رقم نسخة + إعادة تحميل واحدة عند تغيّر الإصدار');
ok(!/localStorage|wk2/.test(sw),'SW لا يلمس localStorage أو تقدم اللاعب');
console.log(`CALLBACK: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
