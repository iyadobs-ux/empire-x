// فحص النسخة المنشورة وقاعدة Supabase الفعلية.
// الاستخدام:  SITE_URL=https://نطاقك node live.check.mjs
// اختياري:    SUPABASE_URL / SUPABASE_KEY (وإلا تُقرأ من config.js المنشور أو المحلي)
//             TEST_EMAIL / TEST_PASSWORD  حساب تجريبي مؤكَّد (قراءة فقط: الدخول، الملف الشخصي، السيرفرات)
//             LIVE_WRITE=1                يكتب في القاعدة للحساب التجريبي فقط: حجز دولة + حفظ صحيح + حفظ مخالف واحد (للتحقق من 0004)
// خلف وكيل HTTPS على Node 22:  NODE_USE_ENV_PROXY=1
import fs from 'fs';
const E=process.env;let pass=0,fail=0,warn=0;
const ok=(c,m)=>{if(c){pass++;console.log('  ✅',m)}else{fail++;console.log('  ❌',m)}};
const note=m=>{warn++;console.log('  ⚠️ ',m)};
const get=async(u,o={})=>{try{const r=await fetch(u,{redirect:'manual',...o});return{s:r.status,h:r.headers,t:await r.text()}}catch(e){return{s:0,t:String(e.cause||e)}}};
let SUPA=E.SUPABASE_URL,KEY=E.SUPABASE_KEY;
const site=(E.SITE_URL||'').replace(/\/$/,'');
if(site){console.log('\n# الموقع المنشور: '+site);
 const r=await get(site+'/');
 if(r.s>=300&&r.s<400&&/sso-api|vercel\.com\/login/.test(r.h.get('location')||''))ok(false,'الموقع محمي بـ Vercel Deployment Protection (تحويل لتسجيل دخول Vercel): اللاعبون لا يستطيعون الوصول. عطّلها للإنتاج أو استخدم النطاق العام');
 else{ok(r.s==200,'الصفحة الرئيسية 200 ('+r.s+')');
  ok(!/_next\/static/.test(r.t),'ليست تطبيق Next.js آخر (النطاق يخص هذا المشروع)');
  ok(/__guard/.test(r.t)&&/id="gamejs"/.test(r.t),'النسخة الحالية من اللعبة (حارس التشغيل + gamejs)');
  ok(/cloud\.js/.test(r.t)&&/config\.js/.test(r.t),'طبقة الحسابات محمّلة (config.js + cloud.js)');
  ok((r.h.get('x-content-type-options')||'')=='nosniff','ترويسات الأمان مطبقة (nosniff)');
  for(const f of['config.js','cloud.js','social.js','vendor/supabase.js','sw.js','manifest.webmanifest','admin.html','icon-192.png','favicon.png']){const x=await get(site+'/'+f);ok(x.s==200,f+' → '+x.s);if(f=='config.js'&&x.s==200){const m=x.t.match(/SUPABASE_URL:?"?:?\s*"([^"]+)"/),k=x.t.match(/SUPABASE_ANON_KEY"?:\s*"([^"]+)"/);if(m&&!SUPA)SUPA=m[1];if(k&&!KEY)KEY=k[1];ok(!!m&&!!k,'config.js يحوي رابط Supabase ومفتاحه العام');ok(!/sb_secret_|service_role/.test(x.t),'لا مفتاح سري في config.js')}}
  const lg=await get(site+'/legacy/index-v1.html');ok(lg.s==404,'النسخة القديمة غير منشورة (/legacy → '+lg.s+')');
  const sw=await get(site+'/sw.js');ok(/no-cache/.test(sw.h&&sw.h.get('cache-control')||''),'sw.js بلا تخزين مؤقت')}}
else note('SITE_URL غير محدد: تخطّي فحص الموقع');
if(!SUPA||!KEY){try{const c=fs.readFileSync(new URL('../deploy/public/config.js',import.meta.url),'utf8');SUPA=SUPA||c.match(/SUPABASE_URL:"([^"]+)"/)[1];KEY=KEY||c.match(/SUPABASE_ANON_KEY:"([^"]+)"/)[1]}catch(e){}}
if(!SUPA||!KEY){console.log('لا إعدادات Supabase');process.exit(1)}
console.log('\n# Supabase: '+SUPA);
const H=t=>({apikey:KEY,Authorization:'Bearer '+(t||KEY),'Content-Type':'application/json'});
const rpc=async(n,a,t)=>{const r=await get(`${SUPA}/rest/v1/rpc/${n}`,{method:'POST',headers:H(t),body:JSON.stringify(a||{})});let j=null;try{j=JSON.parse(r.t)}catch(e){}return{s:r.s,j}};
{const r=await get(SUPA+'/auth/v1/health',{headers:H()});ok(r.s==200,'خدمة المصادقة تعمل ('+r.s+')')}
{const r=await get(SUPA+'/auth/v1/settings',{headers:H()});let s={};try{s=JSON.parse(r.t)}catch(e){}
 ok(s.external&&s.external.email===true,'تسجيل الدخول بالبريد مفعّل');ok(s.disable_signup===false,'إنشاء الحسابات مفتوح');
 if(s.mailer_autoconfirm===false)console.log('  ℹ️  تأكيد البريد مطلوب عند التسجيل (رابط التأكيد يعتمد على Site URL في إعدادات المصادقة)');
 if(s.external&&!s.external.google)console.log('  ℹ️  Google غير مفعّل (GOOGLE:false في config.js متوافق)')}
// وجود الدوال وإغلاقها أمام الزوار: "permission denied" = موجودة ومغلقة، PGRST202 = غير موجودة
const Z='00000000-0000-0000-0000-000000000000';
const FN={'0001':[['join_server',{p_server:Z,p_country:'sa'}],['save_state',{p_server:Z,p_state:{},p_version:0,p_score:0}],['load_state',{p_server:Z}],['claim_gift',{p_gift:Z}],['admin_players',{p_q:''}]],'0002':[['infra_violations',{o:{},n:{},el:0,gold_allow:0}]],'0003':[['send_message',{p_channel:'x',p_body:'x',p_client_id:'x'}],['create_alliance',{p_server:Z,p_name:'x'}],['heartbeat',{}]]};
for(const [m,list] of Object.entries(FN)){const res=[];for(const [n,a] of list){const r=await rpc(n,a);res.push([n,r.j&&r.j.code])}
 const missing=res.filter(x=>x[1]=='PGRST202').map(x=>x[0]),open=res.filter(x=>x[1]!='42501'&&x[1]!='PGRST202').map(x=>x[0]+':'+x[1]);
 ok(!missing.length,`دوال ${m} موجودة`+(missing.length?' — مفقود: '+missing.join(','):''));ok(!open.length,`دوال ${m} مغلقة أمام الزوار`+(open.length?' — مفتوح: '+open.join(','):''))}
{const r=await get(`${SUPA}/rest/v1/server_players?select=id&limit=1`,{headers:H()});ok(r.s==401||r.s==403||/42501/.test(r.t),'الزوار لا يقرؤون حالات اللاعبين')}
// حساب تجريبي
if(E.TEST_EMAIL&&E.TEST_PASSWORD){console.log('\n# حساب تجريبي');
 const r=await get(SUPA+'/auth/v1/token?grant_type=password',{method:'POST',headers:H(),body:JSON.stringify({email:E.TEST_EMAIL,password:E.TEST_PASSWORD})});let tok=null;try{tok=JSON.parse(r.t).access_token}catch(e){}
 ok(!!tok,'تسجيل الدخول ('+r.s+')');
 if(tok){const p=await rpc('my_profile',{},tok);ok(p.s==200&&p.j&&p.j.id,'my_profile');
  const sv=await rpc('list_servers',{},tok);ok(sv.s==200&&Array.isArray(sv.j),'list_servers: '+(Array.isArray(sv.j)?sv.j.map(s=>s.name+' '+s.players+'/'+s.max_players+' '+s.status).join(' | '):JSON.stringify(sv.j)));
  if(Array.isArray(sv.j)){ok(sv.j.length>0,'يوجد سيرفر واحد على الأقل');ok(sv.j.every(s=>s.max_players<=174),'سعة السيرفرات ≤ 174 (من 0004)')}
  const now=await rpc('server_now',{},tok);ok(now.s==200,'ساعة الخادم');
  if(E.LIVE_WRITE=='1'&&Array.isArray(sv.j)){console.log('\n# فحص كتابة (حساب تجريبي فقط)');
   const s=sv.j.find(x=>x.status=='open'&&!x.is_private);if(!s){note('لا سيرفر عام مفتوح')}else{
    let ld=await rpc('load_state',{p_server:s.id},tok);
    if(ld.s!=200){const tk=await rpc('taken_countries',{p_server:s.id},tok);const used=new Set(tk.j||[]);const c=['ye','ly','sd','so','mr','dj','km','ps','sy','lb'].find(x=>!used.has(x));const j=await rpc('join_server',{p_server:s.id,p_country:c},tok);ok(j.s==200,'حجز دولة '+c+' '+JSON.stringify(j.j));ld=await rpc('load_state',{p_server:s.id},tok)}
    ok(ld.s==200,'load_state');const v=ld.j.version,base=ld.j.state&&ld.j.state.res?ld.j.state:{res:{gold:100},start:Date.now()-1000};
    const good=await rpc('save_state',{p_server:s.id,p_state:{...base,last:Date.now()},p_version:v,p_score:0},tok);ok(good.s==200&&good.j&&good.j.version==v+1,'حفظ صحيح مقبول '+JSON.stringify(good.j));
    const bad=await rpc('save_state',{p_server:s.id,p_state:{...base,res:{...base.res,gold:-5},last:Date.now()},p_version:v+1,p_score:0},tok);
    if(bad.s==200&&bad.j&&bad.j.rejected===true)ok(true,'0004 مطبّق: الحفظ المخالف يُرفض ويُسجَّل ('+JSON.stringify(bad.j.violations)+')');
    else ok(false,'0004 غير مطبّق: الرد '+bad.s+' '+JSON.stringify(bad.j))}}}}
else note('TEST_EMAIL/TEST_PASSWORD غير محددين: تخطّي فحص الدخول و0004');
console.log(`\nLIVE: ${pass} passed, ${fail} failed, ${warn} warnings`);process.exit(fail?1:0);
