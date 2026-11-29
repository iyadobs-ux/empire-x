// فحص حي للقراءة فقط لبيئة Supabase/الموقع الحقيقية. لا ينشئ حسابات ولا يكتب بيانات. يستخدم المفتاح العام فقط.
// التشغيل (من جهازك): SUPABASE_URL=https://xxxx.supabase.co SUPABASE_PUBLISHABLE_KEY=sb_publishable_... SITE=https://empirexgame.com node tools/live_check.mjs
const U=process.env.SUPABASE_URL,K=process.env.SUPABASE_PUBLISHABLE_KEY,SITE=process.env.SITE;
if(/secret/i.test(K||'')){console.error('❌ هذا مفتاح سري! لا تستخدمه هنا — استخدم Publishable فقط.');process.exit(2)}
const res=[];const rec=(ok,name,info)=>{res.push(ok);console.log((ok?'✅':'❌'),name,info||'')};
const T=async(url,opt)=>{const t=performance.now();try{const r=await fetch(url,opt);return{r,ms:performance.now()-t}}catch(e){return{e:e.message,ms:performance.now()-t}}};
if(SITE){const x=await T(SITE);rec(x.r&&x.r.ok,'الموقع يفتح بلا تسجيل دخول',x.r?`HTTP ${x.r.status} ${x.ms.toFixed(0)}ms`:x.e);
  if(x.r&&x.r.ok){const h=await x.r.text();rec(/EMPIRE|امباير/.test(h),'صفحة اللعبة (وليس صفحة حماية Vercel)');rec(!/sb_secret_/.test(h),'لا مفتاح سري في الصفحة');
    const cfg=await T(SITE.replace(/\/$/,'')+'/config.js');if(cfg.r){const c=await cfg.r.text();rec(c.includes('sb_publishable_')&&!c.includes('sb_secret_'),'config.js يحتوي مفتاحًا عامًا فقط')}}
  const www=await T(SITE.replace('://','://www.'),{redirect:'manual'});rec(!!www.r,'www يستجيب',www.r?`HTTP ${www.r.status}`:www.e)}
if(U&&K){const h={apikey:K};
  const s=await T(U+'/auth/v1/settings',{headers:h});if(s.r&&s.r.ok){const j=await s.r.json();rec(true,'إعدادات Auth',`${s.ms.toFixed(0)}ms`);rec(j.external?.email===true,'تسجيل البريد مفعّل');rec(j.mailer_autoconfirm===false,'تأكيد البريد مطلوب (autoconfirm=false)');console.log('   Google مفعّل؟',!!j.external?.google,'| التسجيل مغلق؟',!!j.disable_signup)}else rec(false,'إعدادات Auth',s.r?s.r.status:s.e);
  const lat=[];for(let i=0;i<10;i++){const x=await T(U+'/auth/v1/health',{headers:h});if(x.r)lat.push(x.ms)}lat.sort((a,b)=>a-b);if(lat.length)rec(true,'زمن الاستجابة عبر الشبكة (10 طلبات health)',`p50=${lat[Math.floor(lat.length/2)].toFixed(0)}ms max=${lat[lat.length-1].toFixed(0)}ms`);
  for(const t of ['profiles','server_players','econ_ledger','purchases','audit_log','stock_state']){const x=await T(`${U}/rest/v1/${t}?select=*&limit=1`,{headers:{...h,Authorization:'Bearer '+K}});const body=x.r?await x.r.text():'';const leaked=x.r&&x.r.ok&&body.trim()!=='[]';rec(!!x.r&&!leaked,`RLS: ${t} لا يسرّب بيانات لغير المسجل`,x.r?`HTTP ${x.r.status}`:x.e)}
  const rpc=await T(U+'/rest/v1/rpc/save_state',{method:'POST',headers:{...h,'content-type':'application/json'},body:'{}'});rec(rpc.r&&rpc.r.status>=400,'save_state مرفوض لغير المسجل',rpc.r?`HTTP ${rpc.r.status}`:rpc.e);
  const tr=await T(U+'/rest/v1/rpc/trade_stock',{method:'POST',headers:{...h,'content-type':'application/json'},body:'{}'});rec(tr.r&&tr.r.status>=400,'trade_stock مرفوض لغير المسجل (وإن كان 404 فـ0006/0007 لم تُطبَّق بعد)',tr.r?`HTTP ${tr.r.status}`:tr.e)}
else console.log('ℹ️ لم يُمرَّر SUPABASE_URL/SUPABASE_PUBLISHABLE_KEY: تخطي فحوص Supabase');
console.log(`\nالنتيجة: ${res.filter(Boolean).length}/${res.length} ناجح`);process.exit(res.every(Boolean)?0:1);
