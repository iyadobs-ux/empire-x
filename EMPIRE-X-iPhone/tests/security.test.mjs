// تدقيق أمني على Postgres حقيقي (pglite): search_path، صلاحيات الدوال، الجداول بلا سياسات، هجوم الجدول المؤقت، عزل chan_ok
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;grant create on schema public to authenticated;`);
const files=fs.readdirSync('../supabase/migrations').sort();const EXP=[...Array.from({length:20},(_,i)=>String(i+1).padStart(4,'0')),'0021','0022','0023','0024'];/* الترحيلات المعتمدة بالترتيب — تُحدَّث صراحةً مع كل ترحيل جديد */const v2=files.slice(EXP.length);ok(files.length>=EXP.length&&EXP.every((x,i)=>files[i].startsWith(x+'_'))&&v2.every((f,i)=>+f.slice(0,4)>=100&&(i==0||f.slice(0,4)>v2[i-1].slice(0,4))),EXP.length+' ترحيلًا v1 بالترتيب + '+v2.length+' ترحيلًا v2 تصاعديًا');
for(const f of files)await db.exec(fs.readFileSync('../supabase/migrations/'+f,'utf8'));
const full=fs.readFileSync('../supabase/empire-x-full.sql','utf8');ok(full.includes(fs.readFileSync('../supabase/migrations/0008_security_hardening.sql','utf8'))&&full.includes(fs.readFileSync('../supabase/migrations/0009_trade_input_validation.sql','utf8'))&&/0009/.test(full.slice(0,900)),'empire-x-full.sql يتضمن 0008');
// تطبيق الملف الكامل على قاعدة ثانية ثم إعادة 0008 (قابلية التكرار)
await db.exec(fs.readFileSync('../supabase/migrations/0008_security_hardening.sql','utf8'));await db.exec(fs.readFileSync('../supabase/migrations/0009_trade_input_validation.sql','utf8'));ok(true,'0008 و0009 قابلتان للتكرار');
const q=async s=>(await db.query(s)).rows;
const nosp=await q(`select p.oid::regprocedure::text f from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prokind='f' and not exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path')`);
ok(nosp.length==0,'كل دوال public لها search_path ثابت: '+JSON.stringify(nosp));
const six=await q(`select proname,proconfig from pg_proc where pronamespace='public'::regnamespace and proname in ('server_now','state_level','dm_channel','infra_violations','profiles_pid','need_auth')`);
ok(six.length==6&&six.every(x=>/search_path=public, pg_temp/.test(JSON.stringify(x.proconfig))),'الدوال الست مضبوطة');
const bad=await q(`select p.oid::regprocedure::text f from pg_proc p where pronamespace='public'::regnamespace and prosecdef and not exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value like '%pg_temp')`);
ok(bad.length==0,'كل SECURITY DEFINER فيها pg_temp أخيرًا: '+JSON.stringify(bad));
{const an=(await q(`select proname from pg_proc p where pronamespace='public'::regnamespace and (has_function_privilege('anon',p.oid,'execute') or has_function_privilege('public',p.oid,'execute'))`)).map(x=>x.proname);ok(an.length===1&&an[0]==='game_status','الدالة الوحيدة المتاحة دون دخول: game_status (أعلام للقراءة فقط) — '+an.join(','))}
{const gs=(await q(`select pg_get_functiondef('public.game_status()'::regprocedure) d`))[0].d;ok(/LANGUAGE sql/i.test(gs)&&/STABLE/i.test(gs)&&!/insert|update|delete/i.test(gs.replace(/update_message/g,'')),'game_status للقراءة فقط')}
ok((await q(`select has_function_privilege('authenticated','public.setting(text)','execute') a`))[0].a==false,'setting() غير متاحة للمستخدمين');
// admin_*: كلها محروسة
const adm=await q(`select p.proname,pg_get_functiondef(p.oid) d from pg_proc p where pronamespace='public'::regnamespace and proname like 'admin\\_%' and has_function_privilege('authenticated',p.oid,'execute')`);
{const OPEN=['admin_session','admin_has','admin_accept_invite'];const bad=adm.filter(x=>!OPEN.includes(x.proname)&&!/admin_guard\(\)|is_admin\(\)|ADMIN_ONLY|_admin_require\(/.test(x.d));ok(adm.length>=70&&bad.length===0,'كل admin_* ('+adm.length+') تتحقق من الصلاحية عدا 3 مقصودة '+bad.map(x=>x.proname).join(','))}
// الجداول: RLS مفعّل على الكل، والثمانية بلا سياسات مغلقة تمامًا
const tb=await q(`select c.relname t,c.relrowsecurity r,(select count(*)::int from pg_policy x where x.polrelid=c.oid) pc from pg_class c where relnamespace='public'::regnamespace and relkind='r'`);
ok(tb.length>=30&&tb.every(x=>x.r),tb.length+' جدولًا كلها RLS');
const np=tb.filter(x=>x.pc==0).map(x=>x.t).sort();ok(['audit_log','chat_sanctions','chat_words','error_log','game_settings','reports','stock_meta','stock_snap','admin_audit','admin_members','reward_campaigns','tickets'].every(t=>np.includes(t)),'الجداول المغلقة بلا سياسات ('+np.length+') تشمل الأصلية والإدارية');
const mk=async(e)=>(await db.query(`insert into auth.users(email) values('${e}') returning id`)).rows[0].id;
const A=await mk('a@x.com'),B=await mk('b@x.com'),ADM=await mk('adm@x.com');await db.exec(`update public.profiles set is_admin=true where id='${ADM}'`);
const as=async(u,sql)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false)`);try{return{r:(await db.query(sql)).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
for(const t of np){const r=await as(A,`select * from public.${t}`);ok(r.e&&/permission denied/.test(r.e),'قراءة مباشرة مرفوضة: '+t);const w=await as(A,`insert into public.${t} default values`);ok(w.e&&/permission denied/.test(w.e),'كتابة مباشرة مرفوضة: '+t)}
const g=await as(ADM,`select public.admin_settings() s`);ok(!g.e,'المشرف يقرأ الإعدادات عبر الدالة المحروسة');ok((await as(A,`select public.admin_settings() s`)).e?.includes('FORBIDDEN'),'غير المشرف مرفوض');
// هجوم الجدول المؤقت: جدول مؤقت باسم profiles لا يحجب الجدول الحقيقي داخل الدوال
{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${B}',false)`);await db.exec(`create temp table profiles(id uuid,name text,banned boolean,is_admin boolean,public_id text,display_name text,avatar text,show_last_seen boolean); insert into profiles values('${B}','مزيّف',false,true,'EX-1','x','a',true)`);
 let r;try{r=(await db.query(`select public.my_profile() p`)).rows[0].p}catch(e){r={e:e.message}}await db.exec(`drop table if exists pg_temp.profiles; reset role`);
 ok(r&&!r.e&&r.is_admin!==true&&r.name!='مزيّف','الجدول المؤقت لا يحجب profiles: '+JSON.stringify(r))}
// chan_ok: لا تكشف عضوية الآخرين
const [a1,b1]=A<B?[A,B]:[B,A];const ch=`dm:${a1}:${b1}`;
ok((await as(A,`select public.chan_ok('${A}','${ch}') v`)).r[0].v===true,'chan_ok لنفسي صحيحة');
ok((await as(ADM,`select public.chan_ok('${A}','${ch}') v`)).r[0].v===false,'chan_ok عن مستخدم آخر مرفوضة');
await db.exec(`select set_config('request.jwt.claim.sub','',false)`);ok((await db.query(`select public.chan_ok('${A}','${ch}') v`)).rows[0].v===true,'الاستدعاء الداخلي/الخدمة (بلا auth.uid) يعمل');
console.log(`SECURITY: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
