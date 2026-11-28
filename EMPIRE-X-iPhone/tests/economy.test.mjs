// حماية الاقتصاد: دفتر العمليات، أسعار موحدة، تداول ذرّي، منع التكرار والتلاعب (Postgres حقيقي عبر pglite)
import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create role anon nologin; create role authenticated nologin; create role service_role nologin; grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;`);
for(const f of['0001_init','0002_infra_checks','0003_social','0004_hardening','0005_server_capacity','0006_economy_guard'])await db.exec(fs.readFileSync(`../supabase/migrations/${f}.sql`,'utf8'));
const as=async(u,sql,p)=>{await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${u}',false)`);try{return{r:(await db.query(sql,p||[])).rows}}catch(e){return{e:e.message}}finally{await db.exec('reset role')}};
const mk=async(email,name)=>(await db.query(`insert into auth.users(email,raw_user_meta_data) values($1,$2) returning id`,[email,JSON.stringify({name})])).rows[0].id;
const ADM=await mk('admin@x.com','م');await db.exec(`update public.profiles set is_admin=true where id='${ADM}'`);
const A=await mk('a@x.com','أ'),B=await mk('b@x.com','ب');
const SV=(await as(ADM,`select public.admin_create_server('اقتصاد',50,false,null) v`)).r[0].v;
await as(A,`select public.join_server('${SV}','sa')`);await as(B,`select public.join_server('${SV}','de')`);
const st=(gold,extra)=>({start:Date.now(),last:Date.now(),res:{gold,food:1000},sh:{},shc:{},comp:{},st2:{dia:20},...(extra||{})});
const save=async(u,s,v)=>(await as(u,`select save_state('${SV}',$1::jsonb,${v},0) s`,[JSON.stringify(s)]));
const gs=async u=>(await db.query(`select state,state_version v from public.server_players where user_id='${u}'`)).rows[0];
let r=await save(A,st(100000),0);ok(!r.e&&!r.r[0].s.rejected,'حفظ أولي A '+JSON.stringify(r));
r=await save(B,st(100000),0);ok(!r.e,'حفظ أولي B');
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
const us1=(await as(A,`select price from public.get_stock_prices('${SV}') where sym='us'`)).r[0].price;
ok(Number(us1)>340,'الشراء الكبير رفع السعر (طلب): '+us1);
const us2=(await as(B,`select price from public.get_stock_prices('${SV}') where sym='us'`)).r[0].price;ok(us1==us2,'اللاعب الآخر يرى نفس السعر');
// ---- الأداء (perf) بيد الإدارة فقط
r=await as(A,`select public.admin_set_stock_perf('${SV}','us',3)`);ok(r.e&&/ADMIN_ONLY/.test(r.e),'غير المدير لا يغير الأداء');
r=await as(ADM,`select public.admin_set_stock_perf('${SV}','us',0.5)`);ok(!r.e,'المدير يغير الأداء');
ok(Number((await as(A,`select price from public.get_stock_prices('${SV}') where sym='us'`)).r[0].price)<us1,'انخفاض الأداء يخفض السعر');
r=await as(ADM,`select public.admin_set_stock_perf('${SV}','us',99)`);ok(r.e,'أداء خارج النطاق مرفوض');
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
cur=await gs(A);await as(A,`select public.trade_stock('${SV}','op-ver-0001','kr',1,'buy')`);r=await save(A,cur.state,cur.v);ok(r.e&&/VERSION_CONFLICT/.test(r.e),'حفظ بنسخة قديمة بعد صفقة يُرفض (لا محو للصفقة)');
cur=await gs(A);r=await as(A,`select public.trade_stock('${SV}','op-ver-0002','kr',1,'buy',${cur.v-1})`);ok(r.e&&/VERSION_CONFLICT/.test(r.e),'تداول بنسخة قديمة مرفوض (جهاز قديم)');
r=await as(A,`select public.trade_stock('${SV}','op-ver-0003','kr',1,'buy',${cur.v}) t`);ok(!r.e&&r.r[0].t.version==cur.v+1,'تداول بنسخة حالية ينجح ويرفع النسخة '+r.e);
// ---- صلاحيات الدفتر
r=await as(B,`select count(*)::int c from public.econ_ledger where user_id='${A}'`);ok(r.r[0].c==0,'RLS: لا يرى دفتر غيره');
r=await as(A,`insert into public.econ_ledger(user_id,server_id,op_id,kind) values('${A}','${SV}','forged-op-1','x')`);ok(r.e,'لا كتابة مباشرة في الدفتر');
r=await as(A,`update public.stock_state set perf=3`);ok(r.e,'لا تعديل مباشر لحالة الأسهم');
// ---- طلبات متتابعة سريعة (تسلسلية داخل pglite لأن الجلسة واحدة): نفس المفتاح 20 مرة
let okc=0,dup=0;for(let i=0;i<20;i++){const x=await as(B,`select public.trade_stock('${SV}','op-burst-0001','fr',1,'buy') t`);if(x.r){x.r[0].t.duplicate?dup++:okc++}}
ok(okc<=1&&dup>=19||okc==0,'20 طلبًا بنفس المفتاح: تنفيذ واحد فقط ('+okc+'/'+dup+')');
console.log(`economy: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
