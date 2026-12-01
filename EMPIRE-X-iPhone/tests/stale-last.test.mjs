// لاعب جوال: الصفحة في الخلفية ثم عودة ⇒ S.last قديم. يجب ألا يُرفض الحفظ كـclock_skew ولا تُحتسب مخالفة.
process.argv[3]='lib';
const {ok,mk,port,db,b}=await import('./browser.test.mjs');
const C='#cloudov ';const base=`http://localhost:${port}`;
await db.exec(`insert into public.game_settings(key,value) values('max_clock_skew_sec','600') on conflict (key) do update set value=excluded.value`).catch(()=>{});
const {ctx,p,errs}=await mk({width:412,height:915});await p.goto(base+'/');await p.waitForSelector(C+'#sw');await p.click(C+'#sw');await p.fill(C+'#em','bg@x.com');await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','خلفية');await p.click(C+'#go');
await p.waitForSelector(C+'.pick',{timeout:15000});await p.click(C+'.pick');await p.waitForSelector(C+'#cs');{const v=await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].find(o=>!o.disabled&&o.value)?.value);await p.selectOption(C+'#cs',v)}await p.click(C+'#jn');
await p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:30000});await p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});
const U=(await db.query(`select id from auth.users where email='bg@x.com'`)).rows[0].id;
// محاكاة تعليق 20 دقيقة: S.last قديم، ثم حفظ سحابي عند العودة
await p.evaluate(()=>{S.last=Date.now()-20*60*1000;S.res.gold=(S.res.gold||0)+1});await p.evaluate(()=>window.__cloudSave&&window.__cloudSave());await p.waitForTimeout(2500);
const r=(await db.query(`select violations,(state->>'last')::numeric last_ms,last_saved from public.server_players where user_id=$1`,[U])).rows[0];
ok(r.violations===0,'لا مخالفة بعد العودة من الخلفية ('+r.violations+')');
ok(Math.abs(Number(r.last_ms)-Date.now())<120000,'آخر وقت محفوظ حديث (لا clock_skew)');
const rej=(await db.query(`select count(*)::int c from public.audit_log where action='save_rejected'`)).rows[0].c;ok(rej===0,'لا حفظ مرفوض ('+rej+')');
ok(!errs.length,'بلا أخطاء '+errs.join('|'));await ctx.close();
console.log('STALE-LAST: '+globalThis.__sum());process.exit(/ 0 failed/.test(globalThis.__sum())?0:1)
