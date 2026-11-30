// لوحة الإدارة — اختبارات الخادم على Postgres حقيقي (pglite): الصلاحيات، MFA، منع التصعيد، التدقيق، العمليات، المحتوى الحي، الجوائز، الإشعارات، الدعم، الاقتصاد، المؤشرات
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,encrypted_password text default 'SECRET_HASH',raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',last_sign_in_at timestamptz default now(),created_at timestamptz default now());
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
for(const f of fs.readdirSync('../supabase/migrations').sort())await db.exec(fs.readFileSync('../supabase/migrations/'+f,'utf8'));
const as=async(u,sql,p,aal='aal2')=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u||''}',false), set_config('request.jwt.claims','${JSON.stringify({sub:u,aal})}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec(`reset role; select set_config('request.jwt.claim.sub','',false), set_config('request.jwt.claims','',false)`)}};
const v=(r,k='v')=>r.r?.[0]?.[k];const err=(r,re)=>!!r.e&&re.test(r.e);
const mk=async(email,name)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[email,JSON.stringify({name})])).rows[0].id;
const OWNER=await mk('owner@x.com','المالك'),GM=await mk('gm@x.com','مدير'),SUP=await mk('support@x.com','دعم'),CM=await mk('content@x.com','محتوى'),FIN=await mk('fin@x.com','مالية');
const P1=await mk('p1@x.com','لاعب1'),P2=await mk('p2@x.com','لاعب2'),P3=await mk('p3@x.com','لاعب3'),LEG=await mk('legacy@x.com','قديم');
await db.exec(`insert into public.servers(name,max_players) values('سيرفر 1',174),('سيرفر 2',174)`);
const [S1,S2]=(await db.query(`select id from public.servers order by name limit 2`)).rows.map(r=>r.id);
for(const [u,s,c] of [[P1,S1,'sa'],[P2,S1,'eg'],[P3,S2,'jo']]){await as(u,`select public.join_server('${s}','${c}')`);await as(u,`select public.save_state('${s}',$1::jsonb,0,0)`,[JSON.stringify({start:Date.now(),last:Date.now(),res:{gold:600,food:900},lv:{hq:1},sh:{},st2:{dia:20}})])}
await db.exec(`update public.server_players set state=jsonb_set(state,'{res,gold}','20000')`);

// ===== 1) لاعب عادي لا يصل لأي دالة إدارية (مسح شامل لكل دوال admin_ عبر API)
let r=await as(P1,`select public.admin_session() v`);ok(v(r).ok===false&&v(r).reason==='NOT_ADMIN','لاعب: admin_session يرفض NOT_ADMIN');
ok((await db.query(`select count(*)::int c from public.admin_access_log where user_id='${P1}' and event='not_admin'`)).rows[0].c===1,'محاولة الدخول المرفوضة مُسجّلة');
const fns=(await db.query(`select p.proname n,p.pronargs a,p.oid::regprocedure::text sig from pg_proc p where pronamespace='public'::regnamespace and proname like 'admin\\_%' and has_function_privilege('authenticated',p.oid,'execute') and proname not in ('admin_session','admin_has','admin_accept_invite')`)).rows;
let leaked=[];for(const f of fns){const args=Array(f.a).fill('null').join(',');const x=await as(P1,`select public.${f.n}(${args})`);if(!x.e||!/ADMIN_ONLY|FORBIDDEN|AUTH_REQUIRED|REASON_REQUIRED|MFA/.test(x.e))leaked.push(f.sig+' → '+(x.e||'SUCCESS'))}
ok(fns.length>=50&&leaked.length===0,`مسح ${fns.length} دالة إدارية كلاعب عادي: كلها مرفوضة `+leaked.slice(0,3).join(' | '));
r=await as(P1,`select public.admin_has('players.view') v`);ok(v(r)===false,'admin_has=false للاعب');
for(const t of ['admin_members','admin_audit','admin_notes','notifications','reward_campaigns','live_events','missions','tickets','game_countries','admin_invites']){r=await as(P1,`select * from public.${t} limit 1`);ok(err(r,/permission denied/),'قراءة مباشرة ممنوعة: '+t)}
r=await as(null,`select public.game_status() v`);ok(!r.e&&v(r).maintenance_mode===false,'game_status متاح (للقراءة) لشاشة الدخول');

// ===== 2) المالك الأول: من SQL Editor فقط
r=await as(OWNER,`select public.admin_bootstrap_owner('owner@x.com') v`);ok(err(r,/permission denied/),'المستخدم لا يستطيع تعيين نفسه مالكًا عبر API');
ok((await db.query(`select public.admin_bootstrap_owner('owner@x.com') v`)).rows[0].v.ok===true,'تعيين المالك من SQL Editor');
let e2=null;try{await db.query(`select public.admin_bootstrap_owner('gm@x.com')`)}catch(x){e2=x.message}ok(/OWNER_EXISTS/.test(e2||''),'لا مالك ثانٍ عبر نفس الطريق');

// ===== 3) MFA
r=await as(OWNER,`select public.admin_session() v`,[],'aal1');ok(v(r).ok===false&&v(r).reason==='MFA_REQUIRED','بلا MFA (aal1): MFA_REQUIRED');
r=await as(OWNER,`select public.admin_dashboard(7) v`,[],'aal1');ok(err(r,/MFA_REQUIRED/),'الدوال ترفض بلا MFA');
r=await as(OWNER,`select public.admin_session() v`);ok(v(r).ok&&v(r).role==='super_admin'&&v(r).perms.length>=60,'مع MFA (aal2): جلسة المالك وكل الصلاحيات');

// ===== 4) الدعوات والأدوار ومنع التصعيد
const inv=async(by,email,role)=>as(by,`select public.admin_invite($1,$2,24) v`,[email,role]);
r=await inv(OWNER,'gm@x.com','super_admin');ok(err(r,/ESCALATION/),'لا دعوة بدور مساوٍ للمالك');
r=await inv(OWNER,'gm@x.com','general_manager');const gmTok=v(r).token;ok(gmTok&&gmTok.length>=40,'دعوة المدير العام (الرمز يظهر مرة واحدة)');
ok((await db.query(`select count(*)::int c from public.admin_invites where token_hash='${gmTok}'`)).rows[0].c===0,'الرمز لا يُخزَّن كنص صريح');
r=await as(P1,`select public.admin_accept_invite($1) v`,[gmTok]);ok(err(r,/INVITE_EMAIL_MISMATCH/),'حساب ببريد مختلف لا يقبل الدعوة');
r=await as(GM,`select public.admin_accept_invite($1) v`,[gmTok]);ok(v(r).ok,'المدير العام يقبل الدعوة');
r=await as(GM,`select public.admin_accept_invite($1) v`,[gmTok]);ok(err(r,/BAD_INVITE/),'الدعوة لا تُستخدم مرتين');
r=await inv(GM,'x@x.com','general_manager');ok(err(r,/ESCALATION/),'المدير العام لا يدعو بدور مساوٍ');
for(const [em,ro,u] of [['support@x.com','customer_support',SUP],['content@x.com','content_manager',CM],['fin@x.com','finance_manager',FIN]]){r=await inv(GM,em,ro);r=await as(u,`select public.admin_accept_invite($1) v`,[v(r).token]);ok(v(r)?.ok,'قبول دعوة '+ro)}
r=await as(SUP,`select public.admin_invite('a@b.co','read_only',24) v`);ok(err(r,/FORBIDDEN/),'خدمة العملاء لا تدير الفريق');
r=await as(GM,`select public.admin_set_member($1,'read_only',null,'تجربة') v`,[OWNER]);ok(err(r,/ESCALATION/),'المدير العام لا يعدّل المالك');
r=await as(GM,`select public.admin_set_member($1,'super_admin',null,'تجربة') v`,[GM]);ok(err(r,/SELF_CHANGE/),'لا أحد يرقّي نفسه');
r=await as(GM,`select public.admin_set_member($1,'general_manager',null,'تجربة') v`,[SUP]);ok(err(r,/ESCALATION/),'لا ترقية لدور مساوٍ للمانح');
r=await as(SUP,`select public.admin_set_override($1,'players.balance',true,'تجربة') v`,[SUP]);ok(err(r,/FORBIDDEN|SELF/),'لا تخصيص ذاتي');
r=await as(GM,`select public.admin_set_override($1,'team.manage',true,'محاولة') v`,[SUP]);ok(err(r,/ESCALATION/),'لا منح team.manage عبر التخصيص');
r=await as(GM,`select public.admin_set_override($1,'players.pii',false,'تقليل') v`,[SUP]);ok(!r.e,'منع صلاحية فردية (deny)');
r=await as(SUP,`select public.admin_has('players.pii') v`);ok(v(r)===false,'الصلاحية الممنوعة لم تعد متاحة');
r=await as(SUP,`select public.admin_adjust_resources($1,$2,'gold',100,'سبب كافٍ','op-sup-0001') v`,[P1,S1]);ok(err(r,/FORBIDDEN:players.balance/),'خدمة العملاء لا تعدّل الأرصدة');
r=await as(SUP,`select public.admin_audit_list() v`);ok(err(r,/FORBIDDEN/),'خدمة العملاء لا ترى سجل التدقيق');
r=await as(CM,`select public.admin_players_search('{}'::jsonb) v`);ok(err(r,/FORBIDDEN/),'مدير المحتوى لا يرى قائمة اللاعبين');

// ===== 5) إيقاف مسؤول أثناء جلسته
r=await as(SUP,`select public.admin_players_search('{}'::jsonb) v`);ok(!r.e,'خدمة العملاء: البحث يعمل قبل الإيقاف');
r=await as(GM,`select public.admin_set_member($1,null,false,'إيقاف للاختبار') v`,[SUP]);ok(!r.e,'إيقاف عضو الدعم');
r=await as(SUP,`select public.admin_players_search('{}'::jsonb) v`);ok(err(r,/ADMIN_ONLY/),'الطلب التالي من الجلسة المفتوحة يُرفض فورًا');
r=await as(SUP,`select public.admin_session() v`);ok(v(r).reason==='SUSPENDED','الجلسة تعرض: موقوف');
await as(GM,`select public.admin_set_member($1,null,true,'إعادة التفعيل') v`,[SUP]);

// ===== 6) سجل التدقيق غير قابل للتعديل
let e3=null;try{await db.query(`update public.admin_audit set reason='x'`)}catch(x){e3=x.message}ok(/AUDIT_IMMUTABLE/.test(e3||''),'لا تعديل على السجل حتى من مالك القاعدة دون تعطيل المشغل');
e3=null;try{await db.query(`delete from public.admin_audit`)}catch(x){e3=x.message}ok(/AUDIT_IMMUTABLE/.test(e3||''),'لا حذف من السجل');
r=await as(GM,`select public.admin_audit_list('team.') v`);ok(v(r).length>=6&&v(r).every(a=>a.actor_role||a.action==='team.bootstrap_owner'),'السجل يعرض عمليات الفريق مع الدور');

// ===== 7) التوافق مع الدوال القديمة
await db.exec(`update public.profiles set is_admin=true where id='${LEG}'`);
r=await as(LEG,`select public.admin_stats() v`);ok(!r.e,'علامة is_admin القديمة تعمل ما دام legacy_admin_flag=1');
await db.exec(`update public.game_settings set value='0' where key='legacy_admin_flag'`);
r=await as(LEG,`select public.admin_stats() v`);ok(err(r,/FORBIDDEN/),'بعد إطفاء المفتاح: العلامة القديمة لا تكفي');
r=await as(GM,`select public.admin_stats() v`);ok(!r.e,'المدير العام (legacy.full) يستخدم الدوال القديمة');
r=await as(SUP,`select public.admin_stats() v`);ok(err(r,/FORBIDDEN/),'خدمة العملاء لا تستخدم الدوال القديمة');

// ===== 8) إجراءات اللاعبين
r=await as(SUP,`select public.admin_warn_player($1,'لغة مسيئة','يرجى الالتزام') v`,[P1]);ok(v(r)===1,'تحذير: warnings=1');
r=await as(P1,`select public.my_notifications($1) v`,[S1]);ok(v(r).some(n=>n.kind==='warning'),'اللاعب يرى التحذير');
r=await as(SUP,`select public.admin_warn_player($1,'محاولة','x') v`,[GM]);ok(err(r,/ESCALATION/),'لا إجراء عقابي على مسؤول أعلى');
r=await as(GM,`select public.admin_suspend_player($1,24,'مخالفة متكررة') v`,[P2]);ok(!r.e,'إيقاف مؤقت 24 ساعة');
r=await as(P2,`select public.save_state($1,$2::jsonb,1,0) v`,[S1,JSON.stringify({res:{gold:1}})]);ok(err(r,/BANNED|VERSION/),'الموقوف لا يحفظ');
await db.exec(`update public.profiles set suspended_until=now()-interval '1 minute' where id='${P2}'`);
r=await as(P2,`select public.player_lift_suspension() v`);ok(v(r)===true,'رفع الإيقاف المنتهي تلقائيًا عند الدخول');
r=await as(GM,`select public.admin_ban_player($1,true,'غش مثبت') v`,[P3]);ok(!r.e&&(await db.query(`select banned from public.profiles where id='${P3}'`)).rows[0].banned,'حظر');
r=await as(GM,`select public.admin_ban_player($1,false,'استئناف مقبول') v`,[P3]);ok(!(await db.query(`select banned from public.profiles where id='${P3}'`)).rows[0].banned,'رفع الحظر');
r=await as(SUP,`select public.admin_chat_restrict($1,'mute',60,'سبام') v`,[P1]);ok(!r.e,'تقييد المحادثة');
r=await as(SUP,`select public.admin_add_note($1,'تواصل اللاعب بخصوص مشكلة') v`,[P1]);ok(!r.e,'ملاحظة داخلية');
e3=null;try{await db.query(`update public.admin_notes set body='x'`)}catch(x){e3=x.message}ok(/AUDIT_IMMUTABLE/.test(e3||''),'الملاحظات غير قابلة للتعديل');
// تصحيح الأرصدة
const ver0=(await db.query(`select state_version v from public.server_players where user_id='${P1}'`)).rows[0].v;
r=await as(GM,`select public.admin_adjust_resources($1,$2,'gold',-500,'تعويض خطأ سابق','op-adj-0001') v`,[P1,S1]);ok(v(r).before==20000&&v(r).after==19500,'تصحيح: قبل/بعد');
r=await as(GM,`select public.admin_adjust_resources($1,$2,'gold',-500,'تعويض خطأ سابق','op-adj-0001') v`,[P1,S1]);ok(v(r).duplicate===true&&(await db.query(`select (state->'res'->>'gold')::int g from public.server_players where user_id='${P1}'`)).rows[0].g===19500,'نفس العملية لا تتكرر');
r=await as(GM,`select public.admin_adjust_resources($1,$2,'gold',60000,'كبير جدًا','op-adj-0002') v`,[P1,S1]);ok(err(r,/OUT_OF_RANGE/),'المدير العام: فوق الحد مرفوض');
r=await as(OWNER,`select public.admin_adjust_resources($1,$2,'diamonds',60000,'تعويض كبير موثق','op-adj-0003') v`,[P1,S1]);ok(!r.e,'المالك: فوق الحد (ضمن الحد المطلق) مسموح');
r=await as(GM,`select public.admin_adjust_resources($1,$2,'password',1,'x x x','op-adj-0004') v`,[P1,S1]);ok(err(r,/BAD_RESOURCE/),'مورد غير معروف مرفوض');
ok((await db.query(`select state_version v from public.server_players where user_id='${P1}'`)).rows[0].v===ver0+1,'إصدار الحفظ ارتفع (عميل اللاعب يعيد التحميل)');
r=await as(P1,`select public.save_state($1,$2::jsonb,${ver0},0) v`,[S1,JSON.stringify({res:{gold:99999}})]);ok(err(r,/VERSION_CONFLICT/),'حفظ قديم من العميل يُرفض ولا يمحو التصحيح');
ok((await db.query(`select count(*)::int c from public.admin_audit where action='player.adjust_balance' and before is not null and after is not null and reason is not null`)).rows[0].c===2,'التدقيق: القيمة قبل/بعد والسبب');
r=await as(GM,`select public.admin_review_flag($1,$2,'clear','مراجعة يدوية') v`,[P1,S1]);ok(!r.e,'مراجعة الاشتباه');

// ===== 9) السيرفرات
r=await as(GM,`select public.admin_server_save(null,'سيرفر تجريبي',200,false,null,'open',null,'افتتاح') v`);ok(err(r,/BAD_CAPACITY/),'السعة > 174 مرفوضة');
r=await as(GM,`select public.admin_server_save(null,'سيرفر الخليج',100,false,null,'maintenance',null,'افتتاح بعد الصيانة') v`);const S3=v(r);ok(!!S3,'إنشاء سيرفر');
r=await as(P3,`select public.join_server($1,'kw') v`,[S3]);ok(err(r,/SERVER_CLOSED/),'سيرفر تحت الصيانة لا يقبل لاعبين جدد');
r=await as(SUP,`select public.admin_server_save($1,null,null,null,null,'open',null,'فتح') v`,[S3]);ok(err(r,/FORBIDDEN/),'تغيير الحالة يتطلب servers.maintenance');
r=await as(GM,`select public.admin_server_save($1,null,null,null,null,'scheduled',now()+interval '1 hour','افتتاح مجدول') v`,[S3]);ok(!r.e,'جدولة الافتتاح');
await db.exec(`update public.servers set opens_at=now()-interval '1 second' where id='${S3}'`);
r=await as(GM,`select public.admin_servers() v`);ok(v(r).find(s=>s.id===S3).status==='open','الافتتاح المجدول يفتح تلقائيًا');
r=await as(GM,`select public.admin_server_save($1,null,1,null,null,null,null,'تقليص') v`,[S1]);ok(err(r,/CAPACITY_BELOW_PLAYERS/),'لا تقليص تحت عدد اللاعبين');

// ===== 10) الأحداث
const ev=(o)=>JSON.stringify({title_ar:'أزمة طاقة',desc_ar:'ارتفاع أسعار النفط',category:'energy',importance:3,starts_at:new Date(Date.now()-60000).toISOString(),ends_at:new Date(Date.now()+3600e3).toISOString(),
  target:{servers:[S1]},effects:[{type:'stock',sector:'foreign',pct:10},{type:'news',text:'أزمة طاقة عالمية'}],choices:[{id:'save',label_ar:'ترشيد',effects:[{type:'resource',resource:'oil',amount:500}]},{id:'buy',label_ar:'استيراد',effects:[{type:'resource',resource:'gold',amount:-1000}]}],...o});
for(const [bad,re,n] of [[{effects:[{type:'sql',q:'drop table x'}]},/BAD_EFFECT/,'نوع أثر غير مسموح (SQL)'],[{effects:[{type:'resource',resource:'gold',amount:99999999}]},/BAD_EFFECT/,'أثر ضخم'],
  [{banner:'javascript:alert(1)'},/BAD_BANNER/,'رابط بنر جافاسكربت'],[{choices:[{id:'a;drop',label_ar:'x'}]},/BAD_CHOICE/,'معرّف خيار غير آمن'],[{ends_at:new Date(Date.now()-1e6).toISOString()},/BAD_DATE/,'تاريخ نهاية قبل البداية']]){
  r=await as(CM,`select public.admin_event_save(null,$1::jsonb) v`,[ev(bad)]);ok(err(r,re),'حدث مرفوض: '+n)}
r=await as(CM,`select public.admin_event_preview($1::jsonb) v`,[ev({})]);ok(v(r).audience===2,'معاينة الجمهور: لاعبان في السيرفر 1');
r=await as(CM,`select public.admin_event_save(null,$1::jsonb) v`,[ev({})]);const E1=v(r);ok(!!E1,'إنشاء حدث (مسودة)');
r=await as(P1,`select public.player_content($1) v`,[S1]);ok(v(r).events.length===0,'المسودة لا تظهر للاعب');
const perf0=(await db.query(`select avg(perf)::float p from public.stock_state ss join public.stock_catalog c using(sym) where ss.server_id='${S1}' and c.kind='foreign'`)).rows[0].p;
r=await as(CM,`select public.admin_event_state($1,'published','إطلاق') v`,[E1]);ok(v(r)==='active','نشر: الحالة نشط');
r=await as(P1,`select public.player_content($1) v`,[S1]);ok(v(r).events.length===1&&v(r).events[0].choices.length===2,'الحدث يظهر داخل اللعبة بخياراته');
r=await as(P3,`select public.player_content($1) v`,[S2]);ok(v(r).events.length===0,'الحدث لا يظهر في سيرفر غير مستهدف');
await as(P2,`select public.player_content($1) v`,[S1]);await as(CM,`select public.admin_events() v`);
const perf1=(await db.query(`select avg(perf)::float p from public.stock_state ss join public.stock_catalog c using(sym) where ss.server_id='${S1}' and c.kind='foreign'`)).rows[0].p;
ok(Math.abs(perf1/(perf0||1)-1.1)<0.02||perf0===null,'أثر الأسهم طُبّق مرة واحدة فقط (+10%) رغم تكرار التفعيل '+perf0+'→'+perf1);
ok((await db.query(`select count(*)::int c from public.server_feed where body like '%أزمة طاقة عالمية%'`)).rows[0].c===1,'خبر الحدث نُشر مرة واحدة');
const oil0=(await db.query(`select coalesce((state->'res'->>'oil')::int,0) o from public.server_players where user_id='${P1}'`)).rows[0].o;
r=await as(P1,`select public.player_event_respond($1,$2,'save') v`,[E1,S1]);ok(v(r).applied.oil===500,'الاستجابة: الأثر طُبّق على الخادم');
r=await as(P1,`select public.player_event_respond($1,$2,'buy') v`,[E1,S1]);ok(err(r,/ALREADY_RESPONDED/),'لا استجابة ثانية');
ok((await db.query(`select (state->'res'->>'oil')::int o from public.server_players where user_id='${P1}'`)).rows[0].o===oil0+500,'الموارد تغيّرت مرة واحدة');
r=await as(CM,`select public.admin_event_save(null,$1::jsonb) v`,[ev({title_ar:'حدث قادم',starts_at:new Date(Date.now()+86400e3).toISOString(),ends_at:new Date(Date.now()+2*86400e3).toISOString()})]);const E2=v(r);
await as(CM,`select public.admin_event_state($1,'published','جدولة') v`,[E2]);r=await as(CM,`select public.admin_events() v`);ok(v(r).find(e=>e.id===E2).status==='scheduled','الحدث المستقبلي: مجدول ولا يظهر');
await db.exec(`update public.live_events set starts_at=now()-interval '2 hours',ends_at=now()-interval '1 hour' where id='${E2}'`);r=await as(CM,`select public.admin_events() v`);ok(v(r).find(e=>e.id===E2).status==='ended','انتهاء تلقائي بعد وقت النهاية');
r=await as(CM,`select public.admin_event_save($1,$2::jsonb) v`,[E1,ev({effects:[]})]);ok(err(r,/LOCKED_WHILE_ACTIVE/),'لا تغيير لآثار حدث نشط');

// ===== 11) المهام (إنجاز من حالة الخادم)
const ms={name_ar:'مدير البورصة',category:'economic',conditions:[{type:'building_level',key:'hq',target:2},{type:'stock_buys',target:1}],reward:{gold:1500,diamonds:5},repeat:'none'};
r=await as(CM,`select public.admin_mission_save(null,$1::jsonb) v`,[JSON.stringify({...ms,reward:{gold:-5}})]);ok(err(r,/BAD_AMOUNT/),'لا جوائز سالبة (لا عقاب)');
r=await as(CM,`select public.admin_mission_save(null,$1::jsonb) v`,[JSON.stringify({...ms,conditions:[{type:'eval',target:1}]})]);ok(err(r,/BAD_CONDITION/),'شرط غير معروف مرفوض');
r=await as(CM,`select public.admin_mission_save(null,$1::jsonb) v`,[JSON.stringify(ms)]);const M1=v(r);await as(CM,`select public.admin_mission_state($1,'published','نشر') v`,[M1]);
r=await as(P1,`select public.player_content($1) v`,[S1]);let mm=v(r).missions.find(m=>m.id===M1);ok(mm&&mm.progress.pct===25&&!mm.progress.complete,'المهمة تظهر بتقدم جزئي محسوب من حالة الخادم (25%)');
r=await as(P1,`select public.player_mission_claim($1,$2) v`,[M1,S1]);ok(err(r,/NOT_COMPLETE/),'ادعاء الإكمال من المتصفح مرفوض');
const sv=(await db.query(`select state,state_version v from public.server_players where user_id='${P1}'`)).rows[0];
r=await as(P1,`select public.save_state($1,$2::jsonb,$3,0) v`,[S1,JSON.stringify({...sv.state,last:Date.now(),lv:{...sv.state.lv,hq:2}}),sv.v]);ok(!r.e&&!v(r).rejected,'تطوير المبنى عبر الحفظ المعتمد');
r=await as(P1,`select public.player_content($1) v`,[S1]);mm=v(r).missions.find(m=>m.id===M1);ok(mm.progress.pct===50,'التقدم 50% بعد تحقق شرط واحد');
const sym=(await db.query(`select sym from public.stock_catalog where kind='foreign' and sym<>'sa' order by sym limit 1`)).rows[0].sym;
r=await as(P1,`select public.trade_stock($1,'op-ms-buy-001',$2,1,'buy',null,null) v`,[S1,sym]);ok(!r.e,'شراء سهم (عملية خادم)');
const g0=(await db.query(`select (state->'res'->>'gold')::numeric g from public.server_players where user_id='${P1}'`)).rows[0].g;
r=await as(P1,`select public.player_mission_claim($1,$2) v`,[M1,S1]);ok(!r.e&&v(r).applied.gold===1500,'استلام المهمة بعد التحقق على الخادم');
r=await as(P1,`select public.player_mission_claim($1,$2) v`,[M1,S1]);ok(err(r,/ALREADY_CLAIMED/),'لا استلام مرتين');
ok(Number((await db.query(`select (state->'res'->>'gold')::numeric g from public.server_players where user_id='${P1}'`)).rows[0].g)===Number(g0)+1500,'الجائزة أُضيفت مرة واحدة');
r=await as(CM,`select public.admin_mission_save(null,$1::jsonb) v`,[JSON.stringify({name_ar:'الخطوة التالية',category:'economic',conditions:[{type:'player_level',target:1}],reward:{food:100},prereq:M1})]);const M2=v(r);await as(CM,`select public.admin_mission_state($1,'published','نشر') v`,[M2]);
r=await as(P2,`select public.player_mission_claim($1,$2) v`,[M2,S1]);ok(err(r,/PREREQ_REQUIRED/),'سلسلة: لا تُفتح قبل المهمة السابقة');
r=await as(P1,`select public.player_mission_claim($1,$2) v`,[M2,S1]);ok(!r.e,'سلسلة: تُفتح بعد إكمال السابقة');

// ===== 12) الجوائز
const camp={name:'تعويض انقطاع',kind:'compensation',bundle:{gold:1000,diamonds:10},reason:'تعويض عن انقطاع الخدمة',audience:{type:'server',servers:[S1]},max_recipients:2,budget:{gold:2000,diamonds:20}};
r=await as(CM,`select public.admin_reward_save(null,$1::jsonb) v`,[JSON.stringify({...camp,bundle:{gold:9999999}})]);ok(err(r,/AMOUNT_TOO_LARGE/),'جائزة فوق الحد مرفوضة');
r=await as(CM,`select public.admin_reward_preview($1::jsonb,$2::jsonb) v`,[JSON.stringify(camp.audience),JSON.stringify(camp.bundle)]);ok(v(r).recipients===2&&v(r).total.gold===2000,'معاينة المستفيدين والتكلفة');
r=await as(CM,`select public.admin_reward_save(null,$1::jsonb) v`,[JSON.stringify(camp)]);const R1=v(r);
r=await as(CM,`select public.admin_reward_state($1,'active','إطلاق') v`,[R1]);ok(err(r,/FORBIDDEN|NOT_APPROVED/),'لا إطلاق دون اعتماد');
await db.exec(`update public.game_settings set value='1' where key='reward_two_person'`);
r=await as(GM,`select public.admin_reward_save(null,$1::jsonb) v`,[JSON.stringify({...camp,name:'حملة المدير'})]);const R2=v(r);r=await as(GM,`select public.admin_reward_state($1,'approved','اعتماد') v`,[R2]);ok(err(r,/SECOND_APPROVER/),'اعتماد شخصين: المنشئ لا يعتمد حملته');
r=await as(FIN,`select public.admin_reward_state($1,'approved','مراجعة مالية') v`,[R1]);ok(!r.e,'المالية تعتمد');
r=await as(FIN,`select public.admin_reward_state($1,'active','إطلاق') v`,[R1]);ok(err(r,/FORBIDDEN/),'الاعتماد لا يعني صلاحية الإطلاق');
r=await as(GM,`select public.admin_reward_state($1,'active','إطلاق') v`,[R1]);ok(!r.e,'إطلاق التوزيع');
r=await as(P1,`select public.player_content($1) v`,[S1]);ok(v(r).rewards.some(x=>x.id===R1),'الجائزة تظهر للاعب المستهدف');
r=await as(P3,`select public.player_content($1) v`,[S2]);ok(!v(r).rewards.some(x=>x.id===R1),'لا تظهر في سيرفر آخر');
r=await as(P1,`select public.player_reward_claim($1,$2) v`,[R1,S1]);ok(v(r).applied.gold===1000,'استلام');
r=await as(P1,`select public.player_reward_claim($1,$2) v`,[R1,S1]);ok(err(r,/ALREADY_CLAIMED/),'ضغط متكرر: مرة واحدة');
r=await as(P3,`select public.player_reward_claim($1,$2) v`,[R1,S2]);ok(err(r,/NOT_ELIGIBLE/),'غير المستهدف لا يستلم عبر API');
r=await as(P2,`select public.player_reward_claim($1,$2) v`,[R1,S1]);ok(!r.e,'اللاعب الثاني يستلم');
await db.exec(`update public.reward_campaigns set audience='{"type":"all"}' where id='${R1}'`);
r=await as(P3,`select public.player_reward_claim($1,$2) v`,[R1,S2]);ok(err(r,/REWARD_EXHAUSTED|BUDGET_EXHAUSTED/),'الحد الأقصى للمستفيدين/الميزانية يمنع الثالث');
ok((await db.query(`select recipients,spent from public.reward_campaigns where id='${R1}'`)).rows[0].spent.gold===2000,'الميزانية المصروفة دقيقة');
await db.exec(`update public.game_settings set value='0' where key='reward_two_person'`);
r=await as(CM,`select public.admin_reward_save(null,$1::jsonb) v`,[JSON.stringify({name:'هدية ترحيب',bundle:{food:300},reason:'ترحيب باللاعبين الجدد',audience:{type:'new_players',new_days:30},auto_claim:true})]);const R3=v(r);
await as(GM,`select public.admin_reward_state($1,'approved','ok ok') v`,[R3]);await as(GM,`select public.admin_reward_state($1,'active','ok ok') v`,[R3]);
r=await as(P3,`select public.player_content($1) v`,[S2]);ok(v(r).auto_rewards.length===1,'الاستلام التلقائي عند فتح اللعبة');
r=await as(P3,`select public.player_content($1) v`,[S2]);ok(v(r).auto_rewards.length===0,'التلقائي لا يتكرر');
r=await as(CM,`select public.admin_reward_save(null,$1::jsonb) v`,[JSON.stringify({name:'كود الإطلاق',kind:'promo',bundle:{diamonds:20},reason:'حملة الإطلاق',audience:{type:'all'}})]);const R4=v(r);
await as(GM,`select public.admin_reward_state($1,'approved','ok ok') v`,[R4]);await as(GM,`select public.admin_reward_state($1,'active','ok ok') v`,[R4]);
r=await as(CM,`select public.admin_reward_code($1,'LAUNCH-2026',2,null) v`,[R4]);ok(err(r,/FORBIDDEN/),'مدير المحتوى لا ينشئ أكوادًا');
r=await as(OWNER,`select public.admin_reward_code($1,'LAUNCH-2026',2,null) v`,[R4]);ok(v(r).code==='LAUNCH-2026','إنشاء كود');
r=await as(P1,`select public.player_redeem_code('launch-2026',$1) v`,[S1]);ok(v(r).applied?.diamonds===20,'استبدال الكود');
r=await as(P1,`select public.player_redeem_code('LAUNCH-2026',$1) v`,[S1]);ok(err(r,/ALREADY_CLAIMED/),'الكود مرة واحدة لكل لاعب');
for(let i=0;i<10;i++)await as(P2,`select public.player_redeem_code('WRONG-${i}xx',$1) v`,[S1]);r=await as(P2,`select public.player_redeem_code('LAUNCH-2026',$1) v`,[S1]);ok(err(r,/RATE_LIMIT/),'تخمين الأكواد محدود');
r=await as(GM,`select public.admin_grant_player($1,$2,'{"gold":250}'::jsonb,'هدية تعويضية','gift-op-0001') v`,[P2,S1]);ok(v(r).applied.gold===250,'هدية مباشرة');
r=await as(GM,`select public.admin_grant_player($1,$2,'{"gold":250}'::jsonb,'هدية تعويضية','gift-op-0001') v`,[P2,S1]);ok(v(r).duplicate===true,'الهدية المباشرة لا تتكرر');

// ===== 13) الإشعارات والموافقة
r=await as(CM,`select public.admin_notify('all',null,null,null,'system','تحديث','نص') v`);ok(err(r,/FORBIDDEN:notify.broadcast/),'إشعار الجميع يتطلب notify.broadcast');
r=await as(GM,`select public.admin_notify('all',null,null,null,'marketing','عرض','عرض خاص') v`);ok(!r.e,'إشعار تسويقي');
r=await as(P1,`select public.my_notifications($1) v`,[S1]);ok(!v(r).some(n=>n.kind==='marketing'),'التسويقي لا يظهر دون موافقة');
await as(P1,`select public.set_notification_prefs(true)`);r=await as(P1,`select public.my_notifications($1) v`,[S1]);ok(v(r).some(n=>n.kind==='marketing'),'يظهر بعد الموافقة');
await as(GM,`select public.admin_notify('all',null,null,null,'marketing','عرض2','x x') v`);r=await as(GM,`select public.admin_notify('all',null,null,null,'marketing','عرض3','x x') v`);ok(err(r,/MARKETING_LIMIT/),'حد التسويق الأسبوعي');
r=await as(GM,`select public.admin_notify('server',null,$1,null,'maintenance','صيانة','صيانة مجدولة',now()+interval '1 hour') v`,[S1]);const N1=v(r);
r=await as(P1,`select public.my_notifications($1) v`,[S1]);ok(!v(r).some(n=>n.id==N1),'المجدول لا يظهر قبل وقته');
r=await as(GM,`select public.admin_cancel_notification($1,'تأجيل') v`,[N1]);r=await as(GM,`select public.admin_notifications() v`);ok(v(r).find(n=>n.id==N1).status==='canceled','الإلغاء وسجل الإرسال');

// ===== 14) الدعم
r=await as(P2,`select public.player_ticket_create('purchase','لم تصلني الماسات','دفعت ولم يصل الرصيد',$1) v`,[S1]);const T1=v(r);ok(/^EX-T-\d{6}$/.test(T1.ref),'رقم مرجعي للتذكرة');
r=await as(SUP,`select public.admin_ticket_reply($1,'ملاحظة داخلية: تحقق من المزود',true) v`,[T1.id]);r=await as(SUP,`select public.admin_ticket_reply($1,'نراجع طلبك',false) v`,[T1.id]);
r=await as(P2,`select public.player_tickets() v`);ok(v(r)[0].messages.length===2&&!JSON.stringify(v(r)).includes('داخلية'),'اللاعب لا يرى الملاحظات الداخلية');
r=await as(SUP,`select public.admin_ticket_update($1,'closed',null,null) v`,[T1.id]);ok(err(r,/FORBIDDEN/),'الإغلاق يتطلب support.manage');
r=await as(SUP,`select public.admin_tickets() v`);ok(v(r).report.avg_first_response_min!==undefined&&v(r).tickets[0].first_response_at,'زمن الاستجابة الأولى يُحسب');

// ===== 15) الاقتصاد والمتجر والمالية
r=await as(GM,`select public.admin_econ_set('econ_enforce_shares',1,'محاولة') v`);ok(err(r,/REQUIRES_SEPARATE_APPROVAL/),'الإنفاذ الاقتصادي لا يُفعَّل من اللوحة');
r=await as(GM,`select public.admin_econ_set('stock_daily_vol',99999999,'كبير') v`);ok(err(r,/OUT_OF_RANGE/),'خارج الحدود الآمنة مرفوض');
r=await as(GM,`select public.admin_econ_preview('stock_daily_vol',300000) v`);ok(v(r).change_pct===20,'معاينة الأثر (+20%)');
r=await as(GM,`select public.admin_econ_set('stock_daily_vol',300000,'رفع الحد بعد المراجعة') v`);ok(!r.e,'تعديل ضمن الحدود');
ok(String((await db.query(`select value from public.game_settings where key='econ_enforce_shares'`)).rows[0].value)==='0','econ_enforce_shares ما زال 0');
r=await as(GM,`select public.admin_economy() v`);ok(v(r).servers.length>=2&&v(r).enforcement.editable===false,'لوحة الاقتصاد');
r=await as(CM,`select public.admin_store_save($1::jsonb) v`,[JSON.stringify({id:'dia_100',name_ar:'100 ماسة',kind:'diamonds',price_sar:4.99,diamonds:100,active:true})]);ok(err(r,/FORBIDDEN/),'مدير المحتوى لا يدير المتجر');
r=await as(FIN,`select public.admin_store_save($1::jsonb) v`,[JSON.stringify({id:'dia_100',name_ar:'100 ماسة',kind:'diamonds',price_sar:4.99,diamonds:100,active:true})]);ok(!r.e,'المالية تضيف منتجًا');
await db.exec(`insert into public.purchases(user_id,server_id,product_id,amount_sar,diamonds,provider,provider_ref) values('${P1}','${S1}','dia_100',4.99,100,'test','ref-1')`);
const PU=(await db.query(`select id from public.purchases limit 1`)).rows[0].id;await db.exec(`insert into public.refund_requests(purchase_id,user_id,reason) values('${PU}','${P1}','شراء بالخطأ')`);
r=await as(FIN,`select public.admin_finance(30) v`);ok(Number(v(r).totals.revenue)===4.99&&v(r).refunds.length===1,'التقارير المالية من السجلات الفعلية');
const RF=v(r).refunds[0].id;r=await as(FIN,`select public.admin_refund_decide($1,true,'مسترد عبر المزود') v`,[RF]);ok(!r.e,'قرار الاسترداد يُسجَّل');

// ===== 16) المؤشرات والقراءة
r=await as(GM,`select public.admin_dashboard(30) v`);const D=v(r);
ok(D.accounts.total===(await db.query(`select count(*)::int c from public.profiles`)).rows[0].c,'إجمالي الحسابات صحيح');
ok(D.economy.trades_total===(await db.query(`select count(*)::int c from public.econ_ledger where kind in ('stock_buy','stock_sell')`)).rows[0].c,'إجمالي التداولات صحيح');
ok(Number(D.finance.revenue_total)===4.99&&D.content.events_active===1&&D.countries.taken===3,'الإيرادات والأحداث والدول صحيحة');
ok(D.series.signups.length===31&&D.series.active.filter(x=>x.v!==null).length>=1,'السلاسل الزمنية؛ النشاط متاح منذ بدء التتبع فقط');
ok(D.activity.dau>=2&&D.tracking_since,'DAU من الحفظ الفعلي');
r=await as(SUP,`select public.admin_players_search($1::jsonb) v`,[JSON.stringify({q:'p1@x.com'})]);ok(v(r).total===0,'بلا صلاحية البريد: البحث بالبريد لا يعمل');
r=await as(GM,`select public.admin_players_search($1::jsonb) v`,[JSON.stringify({q:'p1@x.com'})]);ok(v(r).total===1&&v(r).rows[0].email==='p1@x.com','بصلاحية البريد: يظهر كاملًا');
r=await as(SUP,`select public.admin_players_search($1::jsonb) v`,[JSON.stringify({server:S1,sort:'level',dir:'desc'})]);ok(v(r).total===2&&v(r).rows.every(x=>/•••/.test(x.email)),'تصفية بالسيرفر + البريد مقنّع');
r=await as(GM,`select public.admin_player($1) v`,[P1]);const PD=JSON.stringify(v(r));
ok(!/SECRET_HASH|encrypted_password|refresh_token/.test(PD),'ملف اللاعب لا يحتوي كلمات مرور أو رموز');
ok(v(r).trades.length>=1&&v(r).missions.length>=2&&v(r).rewards.length>=1&&v(r).admin_actions.length>=4&&v(r).notes.length===1&&v(r).sessions.count>=1,'ملف اللاعب: تداولات، مهام، جوائز، إجراءات، ملاحظات، جلسات');
r=await as(GM,`select public.admin_server($1) v`,[S1]);ok(v(r).countries.taken.length===2&&v(r).countries.available.length===172,'الدول المحجوزة/المتاحة في السيرفر');
r=await as(GM,`select public.admin_analytics(30) v`);ok(v(r).acquisition===null&&v(r).funnel.registered>0&&('d1' in v(r).retention),'التحليلات: غير المتوفر null لا صفر');
r=await as(CM,`select public.admin_country_save('sa',$1::jsonb,'تحديث') v`,[JSON.stringify({government:'ملكية',population:35000000})]);ok(!r.e,'تعديل بيانات دولة');
r=await as(CM,`select public.admin_country_save('sa',$1::jsonb) v`,[JSON.stringify({owner:'x'})]);ok(err(r,/UNKNOWN_KEY/),'حقول غير معروفة مرفوضة');
ok((await db.query(`select count(*)::int c from public.server_players where country_id='sa'`)).rows[0].c===1,'تعديل الدولة لا يمس تقدم اللاعب');
r=await as(SUP,`select public.admin_set_flag('maintenance_mode','true'::jsonb,'صيانة') v`);ok(err(r,/FORBIDDEN/),'الصيانة تتطلب game.maintenance');
r=await as(GM,`select public.admin_set_flag('maintenance_mode','"yes"'::jsonb,'صيانة') v`);ok(err(r,/BAD_VALUE/),'نوع قيمة خاطئ مرفوض');
r=await as(GM,`select public.admin_game_state() v`);ok(v(r).db.size_mb>0&&v(r).flags.length>=9,'حالة اللعبة وقاعدة البيانات');

// ===== 17) اللعب الحالي لم يتأثر
const s2=(await db.query(`select state,state_version v from public.server_players where user_id='${P2}'`)).rows[0];
r=await as(P2,`select public.save_state($1,$2::jsonb,$3,0) v`,[S1,JSON.stringify({...s2.state,last:Date.now()}),s2.v]);ok(!r.e&&!v(r).rejected,'الحفظ يعمل');
r=await as(P2,`select public.trade_stock($1,'op-p2-trade-01',$2,1,'buy',null,null) v`,[S1,sym]);ok(!r.e,'التداول يعمل');
ok((await db.query(`select count(*)::int c from public.player_activity`)).rows[0].c>=3&&(await db.query(`select count(*)::int c from public.player_sessions`)).rows[0].c>=3,'تتبع النشاط والجلسات يعمل');
r=await as(P1,`select public.player_content($1) v`,[S2]);ok(err(r,/NOT_JOINED/),'لا وصول لمحتوى سيرفر غير منضم');
ok((await db.query(`select count(*)::int c from public.admin_audit`)).rows[0].c>=40,'كل العمليات مُسجّلة في التدقيق ('+(await db.query(`select count(*)::int c from public.admin_audit`)).rows[0].c+')');

// ===== 0015: التحديث المستمر — Heartbeat، قاعدة 90 ثانية، الإشارات، العدادات، توقيت السعودية
{const S1=(await db.query(`select id from public.servers order by created_at limit 1`)).rows[0].id,S2=(await db.query(`select id from public.servers order by created_at offset 1 limit 1`)).rows[0].id;
 const HB=await mk('hb@x.com','نبض');await db.query(`insert into public.server_players(server_id,user_id,country_id,state) values($1,$2,'jo','{"res":{"gold":1}}')`,[S1,HB]);
 const q1=async(sql,p)=>(await db.query(sql,p||[])).rows[0];
 let r=await as(null,`select public.heartbeat() v`);ok(err(r,/permission denied/)||v(r)==null,'الزائر لا يرسل نبضًا');
 r=await as(HB,`select public.heartbeat() v`);ok(!r.e&&v(r).interval_sec===30&&v(r).offline_after_sec===90,'الاستدعاء القديم بلا معاملات يعمل ويعيد الإعدادات (30/90)');
 r=await as(HB,`select public.heartbeat($1,'online') v`,[S1]);let p=await q1(`select last_seen,presence_off,last_server from public.profiles where id=$1`,[HB]);
 ok(p.last_server===S1&&!p.presence_off&&p.last_seen,'النبض يسجل آخر ظهور والسيرفر');
 r=await as(HB,`select public.heartbeat($1,'online') v`,[S2]);ok((await q1(`select last_server from public.profiles where id=$1`,[HB])).last_server===S1,'سيرفر لا ينتمي له اللاعب لا يُسجَّل');
 ok((await q1(`select count(*)::int c from public.player_activity where user_id=$1 and day=public._sa_today()`,[HB])).c===1,'النبض يسجل نشاط اليوم (يوم سعودي)');
 ok((await q1(`select public._sa_today()=(now() at time zone 'Asia/Riyadh')::date v`)).v,'اليوم بتوقيت السعودية');
 const ls0=(await q1(`select last_seen from public.profiles where id=$1`,[HB])).last_seen;await as(HB,`select public.heartbeat($1) v`,[S1]);ok(+(await q1(`select last_seen from public.profiles where id=$1`,[HB])).last_seen===+ls0,'تخفيف الكتابة: لا تحديث خلال 15 ثانية');
 ok((await q1(`select public._online_count(null) c`)).c>=1&&(await q1(`select public._online_count($1) c`,[S1])).c===1,'المتصلون: الإجمالي ولكل سيرفر');
 await db.query(`update public.profiles set last_seen=now()-interval '89 seconds' where id=$1`,[HB]);ok((await q1(`select public._online_count($1) c`,[S1])).c===1,'89 ثانية: ما زال متصلًا');
 await db.query(`update public.profiles set last_seen=now()-interval '91 seconds' where id=$1`,[HB]);ok((await q1(`select public._online_count($1) c`,[S1])).c===0,'91 ثانية بلا نبض: غير متصل');
 await as(HB,`select public.heartbeat($1) v`,[S1]);ok((await q1(`select public._online_count($1) c`,[S1])).c===1,'العودة: متصل فورًا');
 await as(HB,`select public.heartbeat($1,'offline') v`,[S1]);ok((await q1(`select public._online_count($1) c`,[S1])).c===0,'تسجيل الخروج: غير متصل فورًا');
 await as(HB,`select public.heartbeat($1) v`,[S1]);ok((await q1(`select public._online_count($1) c`,[S1])).c===1,'جهاز آخر نشط: يعود متصلًا');
 // الإشارات: بلا بيانات حساسة، للمسؤولين فقط، لا تتحرك مع النبض
 const ver=async t=>Number((await q1(`select ver from public.admin_live_signals where topic=$1`,[t])).ver);
 await db.query(`update public.admin_live_signals set at=now()-interval '1 minute'`);let v0=await ver('players');await mk('new1@x.com','جديد');ok(await ver('players')===v0+1,'تسجيل لاعب جديد يرفع إشارة اللاعبين');
 await db.query(`update public.admin_live_signals set at=now()-interval '1 minute'`);v0=await ver('players');await db.query(`update public.profiles set last_seen=now()-interval '20 seconds' where id=$1`,[HB]);await as(HB,`select public.heartbeat($1) v`,[S1]);ok(await ver('players')===v0,'النبض أثناء الاتصال لا يرفع الإشارات (لا ضجيج)');
 await db.query(`update public.admin_live_signals set at=now()-interval '1 minute'`);v0=await ver('players');await db.query(`update public.profiles set last_seen=now()-interval '5 minutes' where id=$1`,[HB]);await as(HB,`select public.heartbeat($1) v`,[S1]);ok(await ver('players')===v0+1,'الانتقال إلى متصل يرفع إشارة واحدة');
 await db.query(`update public.admin_live_signals set at=now()-interval '1 minute'`);v0=await ver('players');await as(HB,`select public.heartbeat($1,'offline') v`,[S1]);ok(await ver('players')===v0+1,'الانتقال إلى غير متصل يرفع إشارة واحدة');await as(HB,`select public.heartbeat($1) v`,[S1]);
 await db.query(`update public.admin_live_signals set at=now()-interval '1 minute'`);v0=await ver('support');await db.query(`insert into public.tickets(ref,user_id,subject,category) values('EX-T-LIVE1',$1,'x','bug')`,[HB]);ok(await ver('support')===v0+1,'تذكرة جديدة ترفع إشارة الدعم');
 v0=await ver('support');await db.query(`insert into public.tickets(ref,user_id,subject,category) values('EX-T-LIVE2',$1,'x','bug')`,[HB]);ok(await ver('support')===v0,'تخفيف: إشارة واحدة كل ثانيتين على الأكثر');
 await db.query(`update public.admin_live_signals set at=now()-interval '1 minute'`);v0=await ver('servers');await db.query(`update public.servers set note=note where false`);ok(await ver('servers')===v0,'تحديث بلا صفوف لا يرفع إشارة (منع الحلقة)');
 v0=await ver('team');await db.query(`update public.admin_members set last_seen_at=now()-interval '5 minutes'`);await as(OWNER,`select public.admin_live_stats() v`);ok(await ver('team')===v0,'فحص الصلاحيات (آخر ظهور المسؤول) لا يرفع إشارة الفريق');
 const cols=(await db.query(`select string_agg(column_name,',' order by column_name) c from information_schema.columns where table_name='admin_live_signals'`)).rows[0].c;ok(cols==='at,topic,ver','جدول الإشارات: موضوع ورقم إصدار ووقت فقط');
 r=await as(HB,`select count(*)::int v from public.admin_live_signals`);ok(v(r)===0,'اللاعب لا يرى الإشارات (RLS)');
 r=await as(OWNER,`select count(*)::int v from public.admin_live_signals`,[],'aal1');ok(v(r)===0,'المسؤول بلا MFA لا يرى الإشارات');
 r=await as(OWNER,`select count(*)::int v from public.admin_live_signals`);ok(v(r)>=9,'المسؤول مع MFA يرى الإشارات');
 r=await as(OWNER,`insert into public.admin_live_signals(topic) values('x') returning 1 v`);ok(!!r.e,'لا كتابة مباشرة على الإشارات');
 ok((await q1(`select count(*)::int c from pg_publication_tables where pubname='supabase_realtime' and tablename='admin_live_signals'`)).c===1,'جدول الإشارات منشور في Realtime');
 // العدادات الخفيفة
 r=await as(HB,`select public.admin_live_stats() v`);ok(err(r,/ADMIN_ONLY/),'اللاعب لا يصل للعدادات');
 r=await as(OWNER,`select public.admin_live_stats() v`);const L=v(r);ok(L&&L.online>=1&&L.tz==='Asia/Riyadh'&&L.servers.find(x=>x.id===S1).online===1&&L.servers.find(x=>x.id===S1).players>=1&&L.signals.players>=1,'العدادات: متصلون ولكل سيرفر وإشارات');
 ok(L.store&&L.store.revenue_today!=null,'المالك يرى إيرادات اليوم');
 r=await as(SUP,`select public.admin_live_stats() v`);ok(!r.e&&v(r).store===null,'خدمة العملاء: الإيرادات محجوبة على الخادم');
 r=await as(SUP,`select public.admin_dashboard(7) v`);ok(!r.e&&v(r).finance===null,'لوحة المؤشرات: المالية محجوبة على الخادم لمن لا يملك finance.view');
 r=await as(OWNER,`select public.admin_dashboard(7) v`);ok(v(r).finance&&v(r).activity.online_now>=1&&v(r).tz==='Asia/Riyadh','لوحة المؤشرات: المتصلون بقاعدة 90 ثانية');
 r=await as(OWNER,`select public.admin_players_search('{"online":true}'::jsonb) v`);ok(v(r).rows.some(x=>x.user_id===HB&&x.online===true),'بحث اللاعبين: فلتر المتصلين بقاعدة 90 ثانية');
 ok((await q1(`select count(*)::int c from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'admin\\_%' and p.provolatile<>'v' and p.proname not in ('admin_has','admin_guard')`)).c===0,'لا دالة إدارية STABLE (تعمل داخل PostgREST للقراءة والكتابة)');
}
console.log(`ADMIN: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
