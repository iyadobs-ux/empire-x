// حماية الاقتصاد: دفتر العمليات، أسعار موحدة، تداول ذرّي، منع التكرار والتلاعب (Postgres حقيقي عبر pglite)
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
for(const f of['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_server_capacity','0006_economy_guard','0007_stock_performance','0008_security_hardening','0009_trade_input_validation','0010_admin_rbac','0011_admin_ops','0012_live_content','0013_admin_business','0014_admin_fixes','0015_admin_live','0016_signup_notifications'])await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
const as=async(u,sql,p)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
// ملاحظة (0142/F4): admin_set_setting صارت بثلاثة وسائط (مفتاح، قيمة، سبب≥3 أحرف) ومفاتيحها من قائمة معتمدة (KEY_NOT_ALLOWED بدل UNKNOWN_SETTING).
// هذا الاختبار يعمل على مخطط قديم (pglite) لا يضم 0142؛ لذلك الدالة المساعدة تكتشف عدد الوسائط وتنادي العقد المناسب. العقد اللاحق مغطّى كاملًا في tests/v2-sec-hardening.pg16.sh.
const setSql=async(k,v)=>{const n=(await db.query("select coalesce(max(pronargs),2)::int n from pg_proc where proname='admin_set_setting'")).rows[0].n;return n>=3?`select public.admin_set_setting('${k}','${v}'::jsonb,'اختبار آلي')`:`select public.admin_set_setting('${k}','${v}'::jsonb)`};
const mk=async(email,name)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[email,JSON.stringify({name})])).rows[0].id;
const ADM=await mk('admin@x.com','م');await db.exec(`update public.profiles set is_admin=true where id='${ADM}'`);
await db.exec(`update public.game_settings set value='50000000' where key='stock_daily_vol'`);
const A=await mk('a@x.com','أ'),B=await mk('b@x.com','ب');
const SV=(await as(ADM,`select public.admin_create_server('اقتصاد',50,false,null) v`)).r[0].v;
await as(A,`select public.join_server('${SV}','sa')`);await as(B,`select public.join_server('${SV}','de')`);
const st=(gold,extra)=>({start:Date.now(),last:Date.now(),res:{gold,food:1000},sh:{},shc:{},comp:{},st2:{dia:20},...(extra||{})});
const save=async(u,s,v)=>(await as(u,`select save_state('${SV}',$1::jsonb,${v},0) s`,[JSON.stringify(s)]));
const gs=async u=>(await db.query(`select state,state_version v from public.server_players where user_id='${u}'`)).rows[0];
let r=await save(A,st(600),0);ok(!r.e&&!r.r[0].s.rejected,'حفظ أولي A '+JSON.stringify(r));
r=await save(B,st(600),0);ok(!r.e,'حفظ أولي B');
await db.exec(`update public.server_players set state=jsonb_set(state,'{res,gold}','100000') where server_id='${SV}'`);
const G=await gs(A);let vA=G.v;

// ---- أسعار موحدة
const pa=(await as(A,`select * from public.get_stock_prices('${SV}')`)).r,pb=(await as(B,`select * from public.get_stock_prices('${SV}')`)).r;
ok(pa.length==14&&JSON.stringify(pa)==JSON.stringify(pb),'سعر موحد لكل اللاعبين على السيرفر');
ok((await as(A,`select public.stock_price('${SV}','us')`)).e,'stock_price غير قابلة للاستدعاء مباشرة');
// ---- حظر شراء شركة غير مدرجة من الخادم
r=await as(A,`select public.trade_stock('${SV}','op-unlisted-1','cars',10,'buy')`);ok(r.e&&/NOT_LISTED/.test(r.e),'الخادم يمنع شراء شركة غير مدرجة');
r=await as(A,`select public.trade_stock('${SV}','op-own-001','jp',10,'buy')`);ok(!r.e,'شراء شركة أجنبية مسموح '+r.e);
r=await as(B,`select public.trade_stock('${SV}','op-own-002','de',10,'buy')`);ok(r.e&&/OWN_COUNTRY/.test(r.e),'لا يشتري شركة دولته كأجنبية');
r=await as(A,`select public.trade_stock('${SV}','op-bad-sym-1','zz',1,'buy')`);ok(r.e&&/UNKNOWN_SYMBOL/.test(r.e),'رمز غير معروف');
r=await as(A,`select public.trade_stock('${SV}','op-qty-0001','us',0,'buy')`);ok(r.e&&/BAD_QTY/.test(r.e),'كمية صفر مرفوضة');
r=await as(A,`select public.trade_stock('${SV}','op-qty-9999','us',99999,'buy')`);ok(r.e&&/BAD_QTY/.test(r.e),'كمية ضخمة مرفوضة');
r=await as(A,`select public.trade_stock('${SV}','op-side-001','us',1,'steal')`);ok(r.e&&/BAD_SIDE/.test(r.e),'اتجاه غير صالح');
r=await as(A,`select public.trade_stock('${SV}','short','us',1,'buy')`);ok(r.e,'مفتاح عملية قصير مرفوض');
// ---- الرصيد يخصم بسعر الخادم، والدفتر يُسجَّل
let g=(await gs(A)).state;const px=pa.find(x=>x.sym=='jp').price;
ok(Math.abs(g.res.gold-(100000-px*10*1.01))<0.02&&g.sh.jp==10,'الرصيد والأسهم حسب سعر الخادم');
ok((await db.query(`select count(*)::int c from public.econ_ledger where user_id='${A}' and kind='stock_buy'`)).rows[0].c==1,'عملية واحدة في الدفتر');
// ---- منع التكرار (idempotency)
const before=(await gs(A)).state.res.gold;
r=await as(A,`select public.trade_stock('${SV}','op-own-001','jp',10,'buy') t`);ok(!r.e&&r.r[0].t.duplicate===true,'تكرار نفس العملية يُعاد بلا تنفيذ');
ok((await gs(A)).state.res.gold==before&&(await gs(A)).state.sh.jp==10,'التكرار لا يخصم ولا يضيف');
for(let i=0;i<5;i++)await as(A,`select public.trade_stock('${SV}','op-own-001','jp',10,'buy')`);
ok((await gs(A)).state.sh.jp==10,'5 تكرارات إضافية: لا أثر');
// ---- فترة الاحتجاز: لا بيع فوري بعد الشراء
r=await as(A,`select public.trade_stock('${SV}','op-sell-0001','jp',10,'sell')`);ok(r.e&&/HOLD_PERIOD/.test(r.e),'منع الشراء ثم البيع الفوري');
await db.exec(`update public.econ_ledger set created_at=now()-interval '2 minutes'`);
// ---- بيع أكثر مما يملك
r=await as(A,`select public.trade_stock('${SV}','op-sell-0002','jp',11,'sell')`);ok(r.e&&/INSUFFICIENT_SHARES/.test(r.e),'لا يبيع أكثر مما يملك');
r=await as(A,`select public.trade_stock('${SV}','op-sell-0003','jp',10,'sell') t`);ok(!r.e&&r.r[0].t.ok,'بيع سليم '+r.e);
ok(!(await gs(A)).state.sh.jp,'الأسهم صفر بعد البيع');
await save(A,{...(await gs(A)).state},(await gs(A)).v);
// ---- رصيد غير كافٍ
r=await as(B,`select public.trade_stock('${SV}','op-poor-0001','us',300,'buy')`);ok(!r.e||/INSUFFICIENT_FUNDS/.test(r.e),'شراء كبير: إما ينجح بالرصيد أو يُرفض');
await as(B,`select public.trade_stock('${SV}','op-poor-0002','us',1000,'buy')`);r=await as(B,`select public.trade_stock('${SV}','op-poor-0003','us',1000,'buy')`);ok(r.e&&/INSUFFICIENT_FUNDS/.test(r.e),'الرصيد الناقص مرفوض');
ok((await gs(B)).state.res.gold>=0,'الرصيد لا يصير سالبًا أبدًا');
// ---- الطلب والعرض يحرك السعر للجميع
r=await as(A,`select public.trade_stock('${SV}','op-demand-01','us',200,'buy')`);ok(!r.e,'شراء كبير '+r.e);
const usBefore=Number(pa.find(x=>x.sym=='us').price);const us1=(await as(A,`select price from public.get_stock_prices('${SV}') where sym='us'`)).r[0].price;
ok(Number(us1)>usBefore*0.99,'الشراء الكبير لا يخفض السعر (طلب): '+usBefore+' → '+us1);
const us2=(await as(B,`select price from public.get_stock_prices('${SV}') where sym='us'`)).r[0].price;ok(us1==us2,'اللاعب الآخر يرى نفس السعر');
// ---- الأداء (perf) بيد الإدارة فقط
r=await as(A,`select public.admin_set_stock_perf('${SV}','us',3,'اختبار صلاحيات')`);ok(r.e&&/ADMIN_ONLY/.test(r.e),'غير المدير لا يغير الأداء');
r=await as(ADM,`select public.admin_set_stock_perf('${SV}','us',0.5,'اختبار انخفاض الأداء')`);ok(!r.e,'المدير يغير الأداء');
ok(Number((await as(A,`select price from public.get_stock_prices('${SV}') where sym='us'`)).r[0].price)<us1,'انخفاض الأداء يخفض السعر');
r=await as(ADM,`select public.admin_set_stock_perf('${SV}','us',99,'قيمة خارج النطاق')`);ok(r.e,'أداء خارج النطاق مرفوض');
// ---- شركة غير مدرجة: بيع الأسهم القديمة يبقى ممكنًا ولا تحويل قسري
await db.exec(`update public.server_players set state=jsonb_set(jsonb_set(state,'{sh,cars}','5'),'{shc,cars}','600') where user_id='${A}'`);
r=await as(A,`select public.trade_stock('${SV}','op-old-0001','cars',5,'sell') t`);ok(!r.e&&r.r[0].t.ok,'بيع أسهم قديمة لشركة غير مدرجة ممكن بسعر الخادم '+r.e);
// ---- تلاعب بالرصيد عبر save_state
let cur=await gs(A);
r=await save(A,{...cur.state,res:{...cur.state.res,gold:9e9}},cur.v);ok(r.r[0].s.rejected&&JSON.stringify(r.r[0].s.violations).includes('res_gold'),'رفع الرصيد مباشرة مرفوض');
cur=await gs(A);
// تكرار الدفعة الاستثنائية: كل حفظ يزيد 50k (أقل من حد الدفعة 60k) — لا يُسمح إلا بمجموع ساعة واحدة
let acc=cur.state.res.gold,rej=0;for(let i=0;i<4;i++){cur=await gs(A);acc=cur.state.res.gold+50000;const x=await save(A,{...cur.state,res:{...cur.state.res,gold:acc}},cur.v);if(x.r[0].s.rejected)rej++}
ok(rej>=3,'ثغرة تكرار الدفعة مغلقة: رُفضت '+rej+' من 4');
// ---- حراسة الأسهم: وضع المراقبة ثم الإنفاذ
cur=await gs(A);r=await save(A,{...cur.state,sh:{...cur.state.sh,us:5000}},cur.v);
ok(!r.r[0].s.rejected,'وضع المراقبة: لا رفض (حتى يربط العميل الـ RPC)');
ok((await db.query(`select count(*)::int c from public.audit_log where action='econ_monitor'`)).rows[0].c>=1,'التلاعب بالأسهم مسجل في audit_log');
await db.exec(`update public.game_settings set value='1' where key='econ_enforce_shares'`);
cur=await gs(A);r=await save(A,{...cur.state,sh:{...cur.state.sh,us:9999}},cur.v);ok(r.r[0].s.rejected&&JSON.stringify(r.r[0].s.violations).includes('sh_us'),'وضع الإنفاذ: زيادة الأسهم عبر الحفظ مرفوضة');
cur=await gs(A);r=await save(A,{...cur.state,comp:{...cur.state.comp,cars:1}},cur.v);ok(r.r[0].s.rejected&&JSON.stringify(r.r[0].s.violations).includes('comp_cars'),'إدراج شركة بالتحايل مرفوض');
cur=await gs(A);const sh2={...cur.state.sh};delete sh2.us;r=await save(A,{...cur.state,sh:sh2},cur.v);ok(!r.r[0].s.rejected,'تقليل الأسهم بالحفظ مسموح');
// ---- تعارض نسخة: العميل القديم لا يكتب فوق صفقة الخادم
r=await as(A,`select public.trade_stock('${SV}','op-flag-0001','kr',1,'buy')`);ok(r.e&&/ACCOUNT_UNDER_REVIEW/.test(r.e),'الحساب المعلَّم (flagged) لا يتداول');
await db.exec(`update public.server_players set flagged=false,violations=0 where user_id='${A}'`);
cur=await gs(A);await as(A,`select public.trade_stock('${SV}','op-ver-0001','kr',1,'buy')`);r=await save(A,cur.state,cur.v);ok(r.e&&/VERSION_CONFLICT/.test(r.e),'حفظ بنسخة قديمة بعد صفقة يُرفض (لا محو للصفقة)');
cur=await gs(A);r=await as(A,`select public.trade_stock('${SV}','op-ver-0002','kr',1,'buy',${cur.v-1})`);ok(r.e&&/VERSION_CONFLICT/.test(r.e),'تداول بنسخة قديمة مرفوض (جهاز قديم)');
r=await as(A,`select public.trade_stock('${SV}','op-ver-0003','kr',1,'buy',${cur.v}) t`);ok(!r.e&&r.r[0].t.version==cur.v+1,'تداول بنسخة حالية ينجح ويرفع النسخة '+r.e);
await db.exec(`update public.game_settings set value='1000' where key='stock_daily_vol'`);
r=await as(B,`select public.trade_stock('${SV}','op-day-0001','fr',100,'buy')`);ok(r.e&&/DAILY_LIMIT/.test(r.e),'الحد اليومي لحجم الشراء');
await db.exec(`update public.game_settings set value='50000000' where key='stock_daily_vol'`);
// ---- إعدادات المالك: الحد اليومي قابل للتعديل بحدود وتسجيل
r=await as(A,await setSql('stock_daily_vol','300000'));ok(r.e,'غير المدير لا يعدّل الإعدادات');
r=await as(ADM,await setSql('stock_daily_vol','300000'));ok(!r.e&&Number((await db.query(`select value#>>'{}' v from public.game_settings where key='stock_daily_vol'`)).rows[0].v)==300000,'المدير يعدّل الحد اليومي '+r.e);
r=await as(ADM,await setSql('stock_daily_vol','5'));ok(r.e&&/OUT_OF_RANGE/.test(r.e),'قيمة خارج الحدود مرفوضة');
r=await as(ADM,await setSql('stock_daily_vol','"abc"'));ok(r.e&&/BAD_VALUE/.test(r.e),'قيمة غير رقمية مرفوضة');
r=await as(ADM,await setSql('no_such_key','1'));ok(r.e&&/UNKNOWN_SETTING|KEY_NOT_ALLOWED/.test(r.e),'مفتاح غير معروف مرفوض');
ok((await db.query(`select count(*)::int c from public.audit_log where action='set_setting' and detail ? 'before' and detail->>'key'='stock_daily_vol'`)).rows[0].c==1,'تعديل الإعداد مسجل before/after');
await db.exec(`update public.game_settings set value='50000000' where key='stock_daily_vol'`);
// ---- صلاحيات الدفتر
r=await as(B,`select count(*)::int c from public.econ_ledger where user_id='${A}'`);ok(r.r[0].c==0,'RLS: لا يرى دفتر غيره');
r=await as(A,`insert into public.econ_ledger(user_id,server_id,op_id,kind) values('${A}','${SV}','forged-op-1','x')`);ok(r.e,'لا كتابة مباشرة في الدفتر');
r=await as(A,`update public.stock_state set perf=3`);ok(r.e,'لا تعديل مباشر لحالة الأسهم');
// ---- طلبات متتابعة سريعة (تسلسلية داخل pglite لأن الجلسة واحدة): نفس المفتاح 20 مرة
let okc=0,dup=0;for(let i=0;i<20;i++){const x=await as(B,`select public.trade_stock('${SV}','op-burst-0001','fr',1,'buy') t`);if(x.r){x.r[0].t.duplicate?dup++:okc++}}
ok(okc<=1&&dup>=19||okc==0,'20 طلبًا بنفس المفتاح: تنفيذ واحد فقط ('+okc+'/'+dup+')');

// ================= 0007 =================
const SV2=(await as(ADM,`select public.admin_create_server('أداء',50,false,null) v`)).r[0].v;
const C=await mk('c@x.com','ج'),D=await mk('d@x.com','د');
await as(C,`select public.join_server('${SV2}','jp')`);await as(D,`select public.join_server('${SV2}','sa')`);
const save2=(u,s,v)=>as(u,`select save_state('${SV2}',$1::jsonb,${v},0) s`,[JSON.stringify(s)]);
// أول حفظ: حالة مضخمة مرفوضة (منع نقل أرصدة النسخة المستقلة / إنشاء حساب بثروة)
r=await save2(C,st(5e6),0);ok(r.r[0].s.rejected&&JSON.stringify(r.r[0].s.violations).includes('first_gold'),'أول حفظ بذهب مضخم مرفوض');
r=await save2(C,st(600,{sh:{us:1000}}),0);ok(r.r[0].s.rejected&&JSON.stringify(r.r[0].s.violations).includes('first_sh'),'أول حفظ بأسهم جاهزة مرفوض');
r=await save2(C,st(600,{comp:{cars:1}}),0);ok(r.r[0].s.rejected&&JSON.stringify(r.r[0].s.violations).includes('first_comp'),'أول حفظ بشركات مدرجة جاهزة مرفوض');
await db.exec(`update public.server_players set violations=0,flagged=false`);
r=await save2(C,st(600),0);ok(!r.r[0].s.rejected,'أول حفظ طبيعي مقبول');r=await save2(D,st(600),0);ok(!r.r[0].s.rejected,'أول حفظ طبيعي D');
await db.exec(`update public.server_players set state=jsonb_set(state,'{res,gold}','1000000') where server_id='${SV2}'`);
// المؤشرات: لكل شركة حركتها
r=await as(C,`select * from public.get_stock_prices('${SV2}')`);const P0=r.r;ok(P0.length==14&&P0[0].open_day!=null&&P0[0].halted===false,'get_stock_prices: إحصاءات اليوم والإيقاف');
const f=(await db.query(`select last_factors f from public.stock_meta where server_id='${SV2}'`)).rows[0].f;
{const pf0=(await db.query(`select perf from public.stock_state where server_id='${SV2}'`)).rows;ok(new Set(pf0.map(x=>String(x.perf))).size>=8,'لكل شركة حركة مستقلة (مشي عشوائي): '+new Set(pf0.map(x=>String(x.perf))).size+' قيمة مختلفة');}
const perfs=(await db.query(`select sym,perf from public.stock_state where server_id='${SV2}'`)).rows;ok(perfs.every(x=>Math.abs(x.perf-1)<=0.0501),'خطوة الأداء ≤ 5% لكل تحديث');
// الأداء يتأثر بالمحفزات: مصنع قطاع + حدث عالمي
await db.exec(`update public.stock_meta set refreshed_at='epoch'`);await db.exec(`update public.server_players set state=state||'{"fac":{"petro":30},"comp":{"petro":1}}'::jsonb where user_id='${D}'`);
await db.exec(`insert into public.world_events(server_id,title,payload,ends_at) values('${SV2}','ارتفاع النفط','{"oil":1.3}',now()+interval '5 hours')`);
await as(C,`select * from public.get_stock_prices('${SV2}')`);const f2=(await db.query(`select last_factors f from public.stock_meta where server_id='${SV2}'`)).rows[0].f;
ok(f2.petro.ev>1.25&&f2.petro.fac>0.9,'مصنع القطاع والحدث العالمي يؤثران على هدف petro: '+JSON.stringify(f2.petro));ok(f2.cars.ev==1&&f2.cars.fac==0,'الشركات الأخرى لا تتأثر بنفس النسبة');
ok(f2.petro.target>f2.cars.target,'هدف petro أعلى من cars');
// تحديث محدود المعدل: استدعاءات متكررة لا تعيد الحساب
const before2=(await db.query(`select refreshed_at r from public.stock_meta where server_id='${SV2}'`)).rows[0].r;await as(C,`select * from public.get_stock_prices('${SV2}')`);ok(String((await db.query(`select refreshed_at r from public.stock_meta where server_id='${SV2}'`)).rows[0].r)==String(before2),'التحديث محدود المعدل (لا استهلاك زائد)');
// عرض السعر قبل التأكيد + انزلاق السعر
r=await as(C,`select public.quote_stock('${SV2}','us',10,'buy') q`);ok(!r.e&&r.r[0].q.price>0&&r.r[0].q.amount>0,'quote_stock يعيد السعر والمبلغ');const q=r.r[0].q;
r=await as(C,`select public.trade_stock('${SV2}','op-slip-0001','us',10,'buy',null,${q.price*0.9}) t`);ok(r.e&&/PRICE_MOVED/.test(r.e),'تغير السعر أكثر من 2% عن المتوقع: إعادة الموافقة');
r=await as(C,`select public.trade_stock('${SV2}','op-slip-0002','us',10,'buy',null,${q.price}) t`);ok(!r.e&&r.r[0].t.ok,'السعر المتوقع ضمن التحمل: ينجح '+r.e);
// حد الحيازة
for(let i=0;i<5;i++)await as(C,`select public.trade_stock('${SV2}','op-hold-000${i}','cn',1000,'buy')`);
r=await as(C,`select public.trade_stock('${SV2}','op-hold-9999','cn',1000,'buy')`);ok(r.e&&/HOLD_LIMIT/.test(r.e),'حد الحيازة 5000 سهم لكل شركة');
// إيقاف التداول عند تقلب غير طبيعي
await db.exec(`update public.stock_snap set price=price*2 where server_id='${SV2}' and sym='fr'`);await db.exec(`update public.stock_snap set ts=ts-interval '2 hours' where server_id='${SV2}'`);
r=await as(C,`select public.trade_stock('${SV2}','op-halt-0001','fr',1,'buy')`);ok(r.e&&/HALTED/.test(r.e),'إيقاف التداول عند تغير >25% خلال ساعة');
r=await as(C,`select halted from public.get_stock_prices('${SV2}') where sym='fr'`);ok(r.r[0].halted===true,'حالة الإيقاف تظهر في الأسعار');
r=await as(C,`select chg from public.get_stock_prices('${SV2}') where sym='us'`);ok(r.r[0].chg!=null,'نسبة التغير محسوبة من الخادم');
// سقف المخزن عند البيع
await db.exec(`update public.stock_snap set ts=ts-interval '3 hours' where server_id='${SV2}'`);await db.exec(`update public.econ_ledger set created_at=now()-interval '9 minutes'`);
await db.exec(`update public.server_players set state=jsonb_set(jsonb_set(state,'{res,gold}','49900'),'{lv,wh}','0') where user_id='${C}'`);
r=await as(C,`select public.trade_stock('${SV2}','op-cap-0001','us',10,'sell') t`);ok(!r.e&&r.r[0].t.gold<=50000.001&&r.r[0].t.lost_over_cap>0,'سقف المخزن يُطبَّق على الخادم '+JSON.stringify(r.r&&r.r[0].t));
// المدير: سبب إلزامي
r=await as(ADM,`select public.admin_set_stock_perf('${SV2}','us',1.2,'')`);ok(r.e&&/REASON_REQUIRED/.test(r.e),'تغيير الأداء بلا سبب مرفوض');
r=await as(ADM,`select public.admin_set_stock_perf('${SV2}','us',1.2,'تصحيح بعد حدث معلن')`);ok(!r.e,'تغيير الأداء بسبب مسجل');
ok((await db.query(`select count(*)::int c from public.audit_log where action='stock_perf' and detail->>'reason'='تصحيح بعد حدث معلن' and detail ? 'before'`)).rows[0].c==1,'سجل التدقيق: before/after/reason');
r=await as(D,`select * from public.get_stock_prices('${SV}')`);ok(r.e&&/NOT_JOINED/.test(r.e),'لا يطلع على أسعار سيرفر لم ينضم إليه');
console.log(`economy: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
