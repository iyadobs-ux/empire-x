process.argv[3]='lib';
const {ok,port,b,srv}=await import('./browser.test.mjs');
const FAKE=globalThis.__FAKE;FAKE.google=true;FAKE.confirm=true;
const ctx=await b.newContext({serviceWorkers:'block'});await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:`window.GAME_CONFIG={SUPABASE_URL:"http://localhost:${port}",SUPABASE_ANON_KEY:"sb_publishable_x"};`}));
const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.goto(`http://localhost:${port}/diag.html`);await p.waitForTimeout(12000);
const t=await p.evaluate(()=>document.getElementById('o').innerText);
ok(/Publishable/.test(t),'diag: يتعرف على نوع المفتاح');ok(/تأكيد البريد الإلكتروني[\s\S]*مفعّل/.test(t),'diag: يقرأ حالة تأكيد البريد');ok(/Google[\s\S]*مفعّل/.test(t),'diag: يقرأ حالة Google');
ok(/إغلاق الدوال الداخلية[\s\S]{0,40}/.test(t)&&!/دالة داخلية قابلة للاستدعاء/.test(t),'diag: الدوال الداخلية مغلقة');ok(/لست مسجّلًا/.test(t),'diag: يطلب تسجيل الدخول لفحص الحساب');
ok(/النتيجة:/.test(await p.textContent('#sm')),'diag: يعرض ملخصًا: '+(await p.textContent('#sm')).trim().slice(0,60));ok(!errs.length,'diag بلا أخطاء JS '+errs.join('|'));
console.log('DIAG: '+globalThis.__sum());await b.close();srv.close();process.exit(0)
