// تعريب رسائل الأخطاء: لا تظهر رسالة إنجليزية خام للاعب
import {JSDOM} from 'jsdom';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const html0=fs.readFileSync('../deploy/public/index.html','utf8'),cloud=fs.readFileSync('../deploy/public/cloud.js','utf8');
const html=html0.replace('<script src="config.js"></script>','<script>window.GAME_CONFIG={SUPABASE_URL:"http://x",SUPABASE_ANON_KEY:"k"}</script>').replace('<script src="vendor/supabase.js"></script>','').replace('<script src="cloud.js"></script>',`<script>${cloud.replace(/<\/script>/g,'<\\/script>')}</script>`).replace(/<script>if\("serviceWorker"[^]*?<\/script>/,'');
const d=new JSDOM(html,{runScripts:'dangerously',pretendToBeVisual:true,url:'https://x.test/',beforeParse(w){w.supabase={createClient:()=>({auth:{getSession:async()=>({data:{session:null}}),onAuthStateChange:()=>{}},rpc:async()=>({data:null}),channel:()=>({on(){return this},subscribe(){return this}}),from:()=>({select:async()=>({data:[]})})})}}});
await new Promise(r=>setTimeout(r,600));const w=d.window;
const cases=['Invalid login credentials','User already registered','Password should be at least 6 characters.','Email not confirmed','email rate limit exceeded','For security purposes, you can only request this after 42 seconds.','Unable to validate email address: invalid format','Signups not allowed for this instance','Token has expired or is invalid','New password should be different from the old password.','Password is known to be weak and easy to guess','Auth session missing!','JWT expired','TypeError: Failed to fetch','Error sending confirmation email','Database error saving new user','permission denied for table x','VERSION_CONFLICT:3','NOT_JOINED','something totally unexpected happened','500 Internal Server Error'];
ok(typeof w.__msg=='function','__msg متاح');
for(const c of cases){const r=w.__msg({message:c});ok(/[؀-ۿ]/.test(r)&&!/[A-Za-z]{4,}/.test(r.replace(/EMPIRE/g,'')),`معرّب: ${c} → ${r}`)}
console.log(`ERRORS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
