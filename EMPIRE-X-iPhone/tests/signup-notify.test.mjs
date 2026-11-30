// إشعارات التسجيل: قاعدة حقيقية (pglite) + منطق الوظيفة الفعلي مع Resend وهمي
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
import {handle} from '../supabase/functions/signup-notifications/handler.ts';
import {renderSignup,riyadhTime} from '../supabase/functions/signup-notifications/email.ts';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const EXTRA=process.argv[2]||'';  // مسار هجرات إضافية (0010–0015) لاختبار التوافق
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',created_at timestamptz default now(),last_sign_in_at timestamptz);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role; create publication supabase_realtime;
create schema vault; create table vault.secrets(id uuid primary key default gen_random_uuid(),name text unique,secret text,description text);
create view vault.decrypted_secrets as select id,name,secret decrypted_secret from vault.secrets;
create function vault.create_secret(s text,n text,d text) returns uuid language sql as $$ insert into vault.secrets(name,secret,description) values(n,s,d) returning id $$;
create schema net; create table net.calls(id serial,url text,body jsonb,headers jsonb);
create function net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds int) returns bigint language sql as $$ insert into net.calls(url,body,headers) values(url,body,headers) returning id $$;
grant usage on schema vault to service_role;`);
for(const f of fs.readdirSync('../supabase/migrations').sort())await db.exec(fs.readFileSync('../supabase/migrations/'+f,'utf8'));
if(EXTRA){for(const f of fs.readdirSync(EXTRA).sort().filter(f=>/^001[0-5]/.test(f)))await db.exec(fs.readFileSync(EXTRA+'/'+f,'utf8'));await db.exec(fs.readFileSync('../supabase/migrations/0016_signup_notifications.sql','utf8'))}
const q1=async(s,p)=>(await db.query(s,p||[])).rows[0];
const mkUser=async(email,meta,app)=>(await db.query(`insert into auth.users(email,raw_user_meta_data,raw_app_meta_data) values($1,$2,$3) returning id`,[email,JSON.stringify(meta||{}),JSON.stringify(app||{provider:'email'})])).rows[0].id;
const as=async(role,uid,sql,p)=>{await db.exec(`reset role; set role ${role}; select set_config('request.jwt.claim.sub','${uid||''}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
// ---- قبل التفعيل
const OLD=await mkUser('old@x.com',{name:'قديم'});
ok((await q1(`select count(*)::int c from public.signup_notify_queue`)).c===0,'معطّل افتراضيًا: لا شيء في الطابور');
const sec=(await q1(`select decrypted_secret s from vault.decrypted_secrets where name='signup_notify_cron_secret'`)).s;ok(/^[a-f0-9]{64}$/.test(sec),'سر الجدولة يُولَّد داخل Vault (64 حرفًا)');
// ---- صلاحيات: اللاعبون والزوار لا يصلون لأي دالة
for(const fn of ["signup_notify_claim(null)","signup_notify_auth('x')","signup_notify_configure(null,true)","signup_notify_status()","_signup_notify_tick()","signup_notify_result(gen_random_uuid(),true,null,200,null,false)"]){
 const a=await as('authenticated',OLD,`select public.${fn} v`);const b=await as('anon',null,`select public.${fn} v`);ok(/permission denied/.test(a.e||'')&&/permission denied/.test(b.e||''),'لاعب/زائر ممنوع: '+fn)}
for(const t of ['signup_notify_queue','notify_email_log','signup_notify_config']){const a=await as('authenticated',OLD,`select count(*) from public.${t}`);ok(/permission denied/.test(a.e||''),'لا قراءة مباشرة: '+t)}
ok((await as('service_role',null,`select public.signup_notify_claim(null) v`)).r?.[0].v.enabled===false,'service_role يصل؛ النظام معطّل');
// ---- التفعيل
let r=await db.query(`select public.signup_notify_configure('https://evil.example.com/x',true) v`).catch(e=>({e:e.message}));ok(/BAD_URL/.test(r.e||''),'رابط غير مسموح يُرفض');
r=(await q1(`select public.signup_notify_configure('https://rjkytwrgtxrnpwkalfyv.supabase.co/functions/v1/signup-notifications',true) v`)).v;ok(r.enabled&&r.activated_at,'التفعيل يضبط لحظة البدء');
ok((await q1(`select public._signup_notify_tick() v`)).v==='idle','الجدولة خاملة بلا عمل (لا استدعاء للوظيفة)');ok((await q1(`select count(*)::int c from net.calls`)).c===0,'لا طلبات HTTP بلا داعٍ');
await db.query(`update public.signup_notify_config set activated_at=now()-interval '1 second'`);
// ---- تسجيلات جديدة: بريد وGoogle
const U1=await mkUser('a@x.com',{name:'أحمد'},{provider:'email'}),U2=await mkUser('g@x.com',{full_name:'Sara G'},{provider:'google',providers:['google']});
ok((await q1(`select count(*)::int c from public.signup_notify_queue`)).c===2,'كل حساب جديد يدخل الطابور (بريد + Google)');
ok((await q1(`select provider from public.signup_notify_queue where user_id=$1`,[U2])).provider==='google','طريقة التسجيل Google محفوظة');
ok(!(await q1(`select 1 x from public.signup_notify_queue where user_id=$1`,[OLD])),'الحساب القديم لا يُشعَر');
// إعادة تسجيل الدخول = تحديث auth.users (لا إدراج): لا تكرار
await db.query(`update auth.users set last_sign_in_at=now() where id=$1`,[U1]);ok((await q1(`select count(*)::int c from public.signup_notify_queue where user_id=$1`,[U1])).c===1,'إعادة الدخول لا تضيف إشعارًا');
// المشغّل لا يكسر التسجيل حتى لو انكسر الطابور
await db.exec(`alter table public.signup_notify_queue rename to signup_notify_queue_x`);let broke=null;try{await mkUser('z@x.com')}catch(e){broke=e.message}ok(!broke,'تعطل الإشعار لا يمنع التسجيل');await db.exec(`alter table public.signup_notify_queue_x rename to signup_notify_queue`);
await db.query(`delete from auth.users where email='z@x.com'`);
// الجدولة: يوجد عمل ⇒ استدعاء واحد بالسر من Vault
ok((await q1(`select public._signup_notify_tick() v`)).v==='called','الجدولة تستدعي الوظيفة عند وجود عمل');
const call=await q1(`select * from net.calls order by id desc limit 1`);ok(call.headers['x-cron-secret']===sec&&call.url.endsWith('/functions/v1/signup-notifications')&&call.body.mode==='cron','الاستدعاء يحمل سر Vault ورابط الوظيفة');
// ---- الوظيفة الفعلية مع Resend وهمي
const sent=[];let mode='ok';
const fakeFetch=async(url,init)=>{const h=init.headers;const b=JSON.parse(init.body);sent.push({url,idem:h['Idempotency-Key'],auth:h.Authorization,b});
 if(mode==='429')return new Response(JSON.stringify({name:'rate_limit_exceeded',message:'Too many requests'}),{status:429});
 if(mode==='500')return new Response('{}',{status:500});
 if(mode==='422')return new Response(JSON.stringify({name:'validation_error',message:'bad'}),{status:422});
 if(mode==='timeout'){const e=new Error('x');e.name='AbortError';throw e}
 return new Response(JSON.stringify({id:'re_'+Math.random().toString(36).slice(2,12)}),{status:200})};
const ENV={RESEND_API_KEY:'re_TESTKEY_never_logged_123456',NOTIFY_TO:'owner@example.test',SITE_URL:'https://empirexgame.com'};
const SVC=async(fn,args)=>{const keys=Object.keys(args);const r=await as('service_role',null,`select public.${fn}(${keys.map((k,i)=>`${k}=>$${i+1}`).join(',')}) v`,keys.map(k=>args[k]));return r.e?{data:null,error:{message:r.e}}:{data:r.r[0].v,error:null}};
const USERS={'jwt-admin':null,'jwt-player':U1};
const deps=(env=ENV)=>({env:k=>env[k],rpc:SVC,getUser:async j=>USERS[j]!==undefined&&USERS[j]?{id:USERS[j]}:null,totalAccounts:async()=>(await q1(`select count(*)::int c from public.profiles`)).c,fetch:fakeFetch,sleep:async()=>{},now:()=>Date.now()});
const call2=async(body,headers,env)=>{const res=await handle(new Request('https://x/functions/v1/signup-notifications',{method:'POST',headers:{'content-type':'application/json',...(headers||{})},body:JSON.stringify(body)}),deps(env));return {s:res.status,j:await res.json()}};
// مصادقة
ok((await call2({mode:'cron'},{})).s===401,'بلا سر: 401');ok((await call2({mode:'cron'},{'x-cron-secret':'a'.repeat(64)})).s===401,'سر خاطئ: 401');
ok((await call2({mode:'test'},{})).s===401,'اختبار بلا جلسة: 401');ok((await call2({mode:'test'},{authorization:'Bearer jwt-player'})).s===403,'لاعب عادي لا يرسل رسالة اختبار: 403');
ok((await call2({mode:'bogus'},{'x-cron-secret':sec})).s===400,'وضع غير معروف: 400');ok(sent.length===0,'لا إرسال من أي طلب غير مصرح');
let res=await handle(new Request('https://x',{method:'GET'}),deps());ok(res.status===405,'GET: 405');
// إرسال ناجح
res=await call2({mode:'cron'},{'x-cron-secret':sec});ok(res.s===200&&res.j.sent===2&&res.j.processed===2,'الجدولة: إرسال إشعارين '+JSON.stringify(res.j));
ok(sent.every(x=>x.url==='https://api.resend.com/emails'&&/^signup-[0-9a-f-]{36}$/.test(x.idem)),'مفتاح Idempotency فريد لكل حساب');
ok(new Set(sent.map(x=>x.idem)).size===2,'مفتاحان مختلفان لحسابين');
const m=sent.find(x=>x.idem==='signup-'+U2).b;ok(m.subject==='🎉 تسجيل لاعب جديد | EMPIRE X','العنوان مطابق');
ok(m.from==='EMPIRE X | امباير اكس <notifications@empirexgame.com>'&&m.to[0]==='owner@example.test','المرسل والمستلم (من الإعدادات)');
ok(/Google/.test(m.html)&&/طريقة التسجيل/.test(m.html)&&/توقيت السعودية/.test(m.html)&&/إجمالي الحسابات/.test(m.html)&&/https:\/\/empirexgame.com/.test(m.html)&&/#f5b73a/.test(m.html)&&/dir="rtl"/.test(m.html),'المحتوى: الطريقة/الوقت/الإجمالي/الرابط/ذهبي/RTL');
ok(!/لوحة الإدارة/.test(m.html),'رابط لوحة الإدارة لا يظهر ما لم تُفعَّل');ok(!/re_TESTKEY/.test(JSON.stringify(m)),'المفتاح لا يظهر في محتوى الرسالة');
ok((await q1(`select count(*)::int c from public.signup_notify_queue where status='sent' and resend_id like 're_%'`)).c===2,'الطابور: تم الإرسال مع معرّف Resend');
ok((await q1(`select count(*)::int c from public.notify_email_log where ok and kind='signup'`)).c===2,'سجل المحاولات الناجحة');
res=await call2({mode:'cron'},{'x-cron-secret':sec});ok(res.j.processed===0&&sent.length===2,'استدعاء ثانٍ: لا إعادة إرسال');
ok((await q1(`select public._signup_notify_tick() v`)).v==='idle','بعد الإرسال: الجدولة خاملة');
// إعادة المحاولة: 429 ثم 500 ثم نجاح بنفس المفتاح ونفس المحتوى
const U3=await mkUser('r@x.com',{name:'معاد'});mode='429';res=await call2({mode:'cron'},{'x-cron-secret':sec});ok(res.j.retry===1,'429: إعادة لاحقًا');
let qq=await q1(`select status,attempts,next_attempt_at>now() later,last_error from public.signup_notify_queue where user_id=$1`,[U3]);ok(qq.status==='pending'&&qq.attempts===1&&qq.later&&/429/.test(qq.last_error),'تراجع زمني بعد الخطأ المؤقت');
await db.query(`update public.signup_notify_queue set next_attempt_at=now() where user_id=$1`,[U3]);await db.query(`insert into auth.users(email) values('bump@x.com')`);
mode='500';res=await call2({mode:'cron'},{'x-cron-secret':sec});await db.query(`update public.signup_notify_queue set next_attempt_at=now()`);mode='ok';res=await call2({mode:'cron'},{'x-cron-secret':sec});
const tries=sent.filter(x=>x.idem==='signup-'+U3);ok(tries.length===3&&tries.every(t=>t.b.html===tries[0].b.html),'كل المحاولات بنفس المفتاح ونفس المحتوى (مجمّد) رغم تغيّر إجمالي الحسابات');
ok((await q1(`select status from public.signup_notify_queue where user_id=$1`,[U3])).status==='sent','نجاح بعد إعادة المحاولة');
ok((await q1(`select count(*)::int c from public.notify_email_log where user_id=$1 and not ok`,[U3])).c===2,'سجل المحاولات الفاشلة');
// خطأ دائم: 422 ⇒ فشل بلا إعادة؛ انتهاء المهلة ⇒ إعادة؛ الحد الأقصى للمحاولات
const U4=await mkUser('p@x.com');mode='422';await db.query(`update public.signup_notify_queue set next_attempt_at=now()`);res=await call2({mode:'cron'},{'x-cron-secret':sec});
ok((await q1(`select status from public.signup_notify_queue where user_id=$1`,[U4])).status==='failed','422 خطأ دائم: فشل بلا إعادة');
const U5=await mkUser('t@x.com');mode='timeout';for(let i=0;i<6;i++){await db.query(`update public.signup_notify_queue set next_attempt_at=now() where user_id=$1`,[U5]);await call2({mode:'cron'},{'x-cron-secret':sec})}
qq=await q1(`select status,attempts from public.signup_notify_queue where user_id=$1`,[U5]);ok(qq.status==='failed'&&qq.attempts===5,'انتهاء المهلة: إعادة حتى 5 محاولات ثم فشل ('+qq.attempts+')');
// لا مفاتيح في السجلات
ok(!(await q1(`select count(*)::int c from public.notify_email_log where error ~ 're_TESTKEY|Bearer'`)).c,'لا مفاتيح في السجل');
await SVC('signup_notify_result',{p_user:U5,p_ok:false,p_resend_id:null,p_http:500,p_error:'Bearer re_abcdefghijklmnop leaked',p_retryable:false});
ok(!(await q1(`select count(*)::int c from public.notify_email_log where error ~ 're_abcdefgh|Bearer re'`)).c,'تنقية أي مفتاح يظهر في رسالة خطأ');
// الحد اليومي يحمي حصة Resend المجانية (رسائل التأكيد)
mode='ok';await db.query(`update public.signup_notify_config set daily_cap=(select count(*) from public.notify_email_log where ok and kind='signup')`);const U6=await mkUser('cap@x.com');
res=await call2({mode:'cron'},{'x-cron-secret':sec});ok(res.j.processed===0&&res.j.held_by_cap>=1,'بلوغ الحد اليومي: يبقى في الطابور لليوم التالي');
ok((await q1(`select status from public.signup_notify_queue where user_id=$1`,[U6])).status==='pending','لا يضيع الإشعار عند بلوغ الحد');await db.query(`update public.signup_notify_config set daily_cap=30`);
// التقاط حساب فات المشغّل (احتياط)
await db.exec(`alter table auth.users disable trigger signup_notify_enqueue`);const U7=await mkUser('miss@x.com');await db.exec(`alter table auth.users enable trigger signup_notify_enqueue`);
await db.query(`update public.signup_notify_config set activated_at=now()-interval '60 seconds'`);await db.query(`update auth.users set created_at=now()-interval '2 hours' where email='old@x.com'`);await db.query(`update auth.users set created_at=now()-interval '30 seconds' where id=$1`,[U7]);res=await call2({mode:'cron'},{'x-cron-secret':sec});ok(sent.some(x=>x.idem==='signup-'+U7),'حساب فات المشغّل يُلتقط في الفحص الدوري');ok(!sent.some(x=>x.idem==='signup-'+OLD),'الفحص الدوري لا يلتقط الحسابات الأقدم من التفعيل');
// قفل التزامن: استدعاءان متزامنان لا يرسلان مرتين
const U8=await mkUser('cc@x.com');await db.query(`update public.signup_notify_queue set next_attempt_at=now()`);const before=sent.length;
await Promise.all([call2({mode:'cron'},{'x-cron-secret':sec}),call2({mode:'cron'},{'x-cron-secret':sec})]);ok(sent.filter(x=>x.idem==='signup-'+U8).length===1,'استدعاءان متزامنان: إرسال واحد فقط');
// رسالة اختبار من مسؤول
await db.query(`update public.profiles set is_admin=true where id=$1`,[OLD]);USERS['jwt-admin']=OLD;
res=await call2({mode:'test'},{authorization:'Bearer jwt-admin'});ok(res.s===200&&/^re_/.test(res.j.resend_id),'مسؤول: رسالة اختبار');const tm=sent[sent.length-1];
ok(/^\[اختبار\]/.test(tm.b.subject)&&/^test-/.test(tm.idem),'رسالة الاختبار موسومة');ok((await q1(`select count(*)::int c from public.notify_email_log where kind='test' and ok`)).c>=1,'سجل رسالة الاختبار');
res=await call2({mode:'test'},{'x-cron-secret':sec});ok(res.s===200&&/^test-db-/.test(sent[sent.length-1].idem),'رسالة اختبار من قاعدة البيانات بسر Vault');
res=await call2({mode:'test'},{'x-cron-secret':'b'.repeat(64)});ok(res.s===401,'رسالة اختبار بسر خاطئ: 401');
res=await call2({mode:'test'},{'x-cron-secret':sec,authorization:'Bearer jwt-player'});ok(res.s===200,'السر يكفي (لا يعتمد على الجلسة)');
// إعدادات ناقصة: لا انهيار ولا إعادة لانهائية
res=await call2({mode:'test'},{authorization:'Bearer jwt-admin'},{...ENV,NOTIFY_TO:''});ok(res.s===502&&res.j.error==='NOTIFY_TO_NOT_CONFIGURED','بلا مستلم: رفض واضح');
res=await call2({mode:'test'},{authorization:'Bearer jwt-admin'},{...ENV,RESEND_API_KEY:''});ok(res.j.error==='RESEND_NOT_CONFIGURED','بلا مفتاح: رفض واضح');
// القالب
const h=renderSignup({name:'<script>x</script>',public_id:'EX-1',provider:'google',created_at:'2026-11-30T03:41:00Z',total_accounts:1234},{siteUrl:'https://empirexgame.com',adminUrl:'https://admin.empirexgame.com'});
ok(!/<script>x/.test(h.html)&&/&lt;script&gt;/.test(h.html),'الاسم يُهرَّب (منع حقن HTML)');ok(/لوحة الإدارة/.test(h.html)&&/1,234/.test(h.html),'رابط اللوحة عند تفعيله + تنسيق الإجمالي');
ok(riyadhTime('2026-11-30T03:41:00Z')==='الإثنين 2026/11/30 — 06:41 ص (توقيت السعودية)','الوقت بتوقيت السعودية: '+riyadhTime('2026-11-30T03:41:00Z'));
// الحالة
const st=(await as('service_role',null,`select public.signup_notify_status() v`)).r[0].v;ok(st.config.enabled&&st.cron_secret_in_vault===true&&st.queue.sent>=4,'حالة النظام');
// التعطيل يوقف كل شيء
await db.query(`select public.signup_notify_configure(null,false)`);const U9=await mkUser('off@x.com');ok(!(await q1(`select 1 x from public.signup_notify_queue where user_id=$1`,[U9])),'التعطيل: لا إشعارات جديدة');
// التراجع: يزيل عناصر الإشعارات فقط، والحسابات/التقدم سليمة، والتسجيل يعمل
{const before=await q1(`select (select count(*) from auth.users)::int u,(select count(*) from public.profiles)::int p`);
 await db.exec(fs.readFileSync('../supabase/rollback/rollback_0016.sql','utf8'));
 const after=await q1(`select (select count(*) from auth.users)::int u,(select count(*) from public.profiles)::int p`);ok(after.u===before.u&&after.p===before.p,'التراجع: الحسابات والملفات سليمة ('+after.u+')');
 ok(!(await q1(`select to_regclass('public.signup_notify_queue') t`)).t&&(await q1(`select count(*)::int c from pg_trigger where tgname='signup_notify_enqueue'`)).c===0,'التراجع: أُزيلت عناصر الإشعارات');
 ok((await q1(`select count(*)::int c from pg_trigger where tgname='on_auth_user_created'`)).c===1,'التراجع: مشغّل إنشاء الملف الأصلي باقٍ');
 const nu=await mkUser('after-rollback@x.com',{name:'بعد'});ok(!!(await q1(`select 1 x from public.profiles where id=$1`,[nu])),'التسجيل يعمل بعد التراجع');
 ok(!(await q1(`select count(*)::int c from vault.secrets where name like 'signup_notify%'`)).c,'التراجع: أُزيل سر Vault');
 await db.exec(fs.readFileSync('../supabase/migrations/0016_signup_notifications.sql','utf8'));ok(!!(await q1(`select to_regclass('public.signup_notify_queue') t`)).t,'إعادة التطبيق بعد التراجع تعمل')}
console.log(`SIGNUP-NOTIFY${EXTRA?' (+0010–0015)':''}: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
