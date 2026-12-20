// حارس عزل البيئة وقت التشغيل (api.js) + تشديد write-config.py: كل التركيبات بما فيها شيم localhost
import fs from 'fs';import os from 'os';import path from 'path';import {spawnSync} from 'child_process';import {createRequire} from 'module';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const PR='rjkytwrgtxrnpwkalfyv',ST='mcsnjftcjagrlfnwxlqs',PRU=`https://${PR}.supabase.co`,STU=`https://${ST}.supabase.co`,KEY='sb_publishable_x';
globalThis.window={GAME_CONFIG:{}};globalThis.location={hostname:'x.test'};
const g=createRequire(import.meta.url)('../deploy/public/v2/api.js').envGuard;
const T=(h,u,exp,m)=>ok(g(h,u)===exp,`${m} [${h} ${u}] got ${g(h,u)}`);
T('empirexgame.com',PRU,null,'إنتاج→إنتاج يمر');T('www.empirexgame.com',PRU,null,'www');
T('empirexgame.com',STU,'NON_PROD_ON_PROD_HOST','إنتاج→Staging مرفوض');
T('empire-x-git-x.vercel.app',STU,null,'Preview→Staging يمر');
T('empire-x-git-x.vercel.app',PRU,'PROD_ON_NON_PROD_HOST','Preview→إنتاج مرفوض');
T('empire-x-git-x.vercel.app',`https://evil.com/?${PR}`,'PROD_ON_NON_PROD_HOST','مرجع الإنتاج في أي مكان');
T('empire-x-git-x.vercel.app',`https://${ST}.supabase.co.evil.com`,'NOT_STAGING','نطاق مخادع');
T('empire-x-git-x.vercel.app','https://other.supabase.co','NOT_STAGING','مشروع آخر');
T('empire-x-git-x.vercel.app','http://mcsnjftcjagrlfnwxlqs.supabase.co','NOT_STAGING','http مرفوض');
T('empirexgame.com.evil.app',PRU,'PROD_ON_NON_PROD_HOST','نطاق شبيه بالإنتاج');
T('admin.empirexgame.com',PRU,'PROD_ON_NON_PROD_HOST','مضيف فرعي غير مدرج');
T('localhost','http://localhost:54321',null,'شيم محلي localhost');T('127.0.0.1','http://127.0.0.1:8000',null,'شيم 127');T('localhost',STU,null,'localhost→Staging');
T('localhost',PRU,'PROD_ON_NON_PROD_HOST','localhost→إنتاج مرفوض');T('localhost','http://evil.com','UNKNOWN_BACKEND','localhost→مضيف غريب');
T('a.localhost','http://127.0.0.1:1',null,'*.localhost');
T('EmpireXGame.com',PRU,null,'حالة الأحرف');T('x.vercel.app','',null,'بلا إعداد: لا حظر (اللعبة تتوقف آمنة)');
// تشغيل فعلي: المضيف غير مسموح => A.fatal وraw ترفض قبل fetch
const src=fs.readFileSync('../deploy/public/v2/api.js','utf8');let fetched=0;
async function boot(host,url){const w={GAME_CONFIG:{SUPABASE_URL:url,SUPABASE_ANON_KEY:KEY},};const f=new Function('window','location','document','localStorage','fetch','console','module',src);f(w,{hostname:host},{addEventListener(){},createElement(){return{style:{},setAttribute(){}}},body:{appendChild(){}}},{getItem(){return null}},()=>{fetched++;return Promise.reject(new Error('net'))},{error(){}},undefined);return w.API}
let A=await boot('x.vercel.app',PRU);let e;try{await A.login('a@b.c','x')}catch(x){e=x}ok(A.fatal==='PROD_ON_NON_PROD_HOST'&&e&&e.guard&&fetched===0,'مضيف معاينة + إنتاج: لا fetch');
try{await A.login('a@b.c','x')}catch(x){e=x}ok(fetched===0,'login لا يرسل أي طلب');
A=await boot('x.vercel.app',STU);ok(A.fatal==null&&A.ready===true,'Preview+Staging: يعمل');
// write-config.py
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'wc-'));fs.mkdirSync(path.join(tmp,'public'));for(const f of['write-config.py','config.production.js','config.staging.js'])fs.copyFileSync('../deploy/'+f,path.join(tmp,f));
const wc=env=>{const r=spawnSync('python3',[path.join(tmp,'write-config.py')],{env:{PATH:process.env.PATH,...env},encoding:'utf8'});return r.status};
ok(wc({VERCEL_ENV:'preview',SUPABASE_URL:'https://mcsnjftcjagrlfnwxlqs.supabase.co.evil.com',SUPABASE_PUBLISHABLE_KEY:KEY})!==0,'preview: نطاق مخادع يفشل');
ok(wc({VERCEL_ENV:'preview',SUPABASE_URL:'https://otherref123.supabase.co',SUPABASE_PUBLISHABLE_KEY:KEY})!==0,'preview: ref غير Staging يفشل');
ok(wc({VERCEL_ENV:'development',SUPABASE_URL:'http://localhost:54321',SUPABASE_PUBLISHABLE_KEY:KEY})!==0,'development: عنوان غير Staging يفشل');
ok(wc({VERCEL_ENV:'preview',SUPABASE_URL:STU,SUPABASE_PUBLISHABLE_KEY:KEY})===0,'preview: Staging يمر');
ok(wc({SUPABASE_URL:PRU,SUPABASE_PUBLISHABLE_KEY:KEY})!==0,'بناء بلا VERCEL_ENV + إنتاج يفشل');
ok(wc({VERCEL_ENV:'production',SUPABASE_URL:PRU,SUPABASE_PUBLISHABLE_KEY:KEY})===0,'production يمر');
console.log(`ENVGUARD: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
