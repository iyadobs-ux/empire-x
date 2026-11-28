// متصفح Chrome حقيقي: عدم فقدان تقدم اللاعب في كل حالات فشل الحفظ السحابي
// انقطاع الاتصال ثم عودته، الدخول من جهازين، الرفض المتكرر (نافذة الاستعادة)، الإصلاح التلقائي، وحفظ التقدم المحلي القديم.
process.argv[3]='lib';
const {ok,mk,port,b,srv,db}=await import('./browser.test.mjs');
const url=`http://localhost:${port}/`,C='#cloudov ';
const row=async email=>(await db.query(`select sp.state_version v,sp.violations,(sp.state->'res'->>'gold')::numeric g,(sp.state->>'start') st from public.server_players sp join auth.users u on u.id=sp.user_id where u.email=$1`,[email])).rows[0];
const backups=p=>p.evaluate(()=>Object.keys(localStorage).filter(k=>k.startsWith('wk2_cloud_backup_')).map(k=>({k,v:localStorage.getItem(k)})));
const sync=async p=>{await p.evaluate(()=>document.getElementById('acbtn').click());await p.waitForSelector('#ac_s');await p.click('#ac_s');await p.waitForTimeout(1200)};
const toasts=p=>p.evaluate(()=>document.body.innerText);
async function signup(p,email,cc){await p.goto(url);await p.waitForTimeout(1200);await p.click(C+'#sw');await p.fill(C+'#em',email);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','لاعب');await p.click(C+'#go');await p.waitForTimeout(1200);await p.click(C+'.pick');await p.waitForTimeout(600);await p.selectOption(C+'#cs',cc);await p.click(C+'#jn');await p.waitForTimeout(3000)}
const alive=p=>p.evaluate(()=>{const m=document.getElementById('main');return !!m&&m.innerText.length>200&&typeof S=='object'});

// 1) تقدم محلي سابق (النسخة القديمة أو الوضع المحلي) يُحفظ كنسخة احتياطية قبل استبداله بنسخة الخادم
const D1=await mk();const p=D1.p;
await p.goto(url);await p.waitForTimeout(800);
await p.evaluate(()=>localStorage.setItem('wk2',JSON.stringify({res:{gold:777777,food:1},start:1,legacy:true})));
await signup(p,'rec@x.com','jo');
ok(await alive(p),'game starts after signup');
{const bk=await backups(p);ok(bk.some(x=>x.v.includes('777777')&&x.k.includes('_local_')),'legacy local progress kept as backup: '+bk.map(x=>x.k).join(','))}

// 2) انقطاع الاتصال: الحفظ يفشل دون فقدان، ثم يُزامَن تلقائيًا عند عودة الاتصال
await sync(p);const r0=await row('rec@x.com');ok(r0&&r0.v>=1,'first cloud save: '+JSON.stringify(r0));
await p.route('**/rest/v1/**',r=>r.abort('internetdisconnected'));
await p.evaluate(()=>{S.res.gold=(S.res.gold||0)+1234;save()});await sync(p);
ok((await row('rec@x.com')).v==r0.v,'offline: nothing written while disconnected');
ok(/لا يوجد اتصال|تعذّر الاتصال/.test(await toasts(p)),'offline: player is told progress is kept locally');
const goldLocal=await p.evaluate(()=>S.res.gold);
await p.unroute('**/rest/v1/**');await p.evaluate(()=>window.dispatchEvent(new Event('online')));await p.waitForTimeout(2000);
{const r=await row('rec@x.com');ok(r.v==r0.v+1&&Math.abs(r.g-goldLocal)<50,'reconnect: progress synced automatically ('+JSON.stringify(r)+' local '+goldLocal+')')}
const realErrs=()=>D1.errs.filter(e=>!/ERR_INTERNET_DISCONNECTED/.test(e));ok(realErrs().length==0,'no page errors (device 1): '+realErrs().join('|'));

// 3) جهازان للحساب نفسه: لا كتابة فوق تقدم أحدث، ونسخة احتياطية على الجهاز المتأخر
const D2=await mk();const p2=D2.p;await p2.goto(url);await p2.waitForTimeout(500);
const ls=await p.evaluate(()=>JSON.stringify(Object.fromEntries(Object.keys(localStorage).filter(k=>!k.startsWith('wk2')).map(k=>[k,localStorage.getItem(k)]))));
await p2.evaluate(s=>{const o=JSON.parse(s);for(const k in o)localStorage.setItem(k,o[k])},ls);await p2.reload();await p2.waitForTimeout(3000);
ok(await alive(p2),'device 2 opens the same account and server directly');
await p.evaluate(()=>{S.res.gold+=10;save()});await sync(p);
const vA=(await row('rec@x.com')).v;
await p2.evaluate(()=>{S.res.gold+=20;save()});await sync(p2);
ok((await row('rec@x.com')).v==vA,'device 2 (stale) did not overwrite device 1');
ok(/جلسة أخرى/.test(await toasts(p2)),'device 2 sees the "another session" dialog');
ok((await backups(p2)).some(x=>x.k.includes('_conflict_')),'device 2 progress kept as a local backup');
await D2.ctx.close();

// 4) إصلاح تلقائي: تاريخ بدء خاطئ يُعاد لقيمة الخادم ويُقبل الحفظ دون نافذة
await p.reload();await p.waitForTimeout(3000);
{const before=await row('rec@x.com');await p.evaluate(()=>{S.start=5;S.res.gold+=5;save()});await sync(p);const r=await row('rec@x.com');
 ok(r.v>before.v&&r.st==before.st,'start_changed auto-fixed: save accepted with the server start ('+JSON.stringify(before)+' -> '+JSON.stringify(r)+')');
 ok(!(await p.$('#cloudrec')),'no recovery dialog for an auto-fixable issue')}

// 5) رفض متكرر لا يُصلَح تلقائيًا: نافذة استعادة، نسخة احتياطية، ثم استعادة آخر حفظ مقبول
{const before=await row('rec@x.com');
 await p.evaluate(()=>{S.res.gold=-5;save()});await sync(p);
 ok(!(await p.$('#cloudrec'))&&/رفض/.test(await toasts(p)),'first rejection: toast only');
 await sync(p);ok(!!(await p.$('#cloudrec')),'second rejection: recovery dialog shown');
 const r=await row('rec@x.com');ok(r.v==before.v&&r.g==before.g&&r.violations-before.violations==2,'server progress untouched; violations counted once per attempt: '+JSON.stringify(r));
 ok((await backups(p)).some(x=>x.k.includes('_rejected_')),'rejected local progress kept as backup');
 ok((await backups(p)).length<=3,'backups are capped (<=3)');
 await p.click('#rc_s');await p.waitForTimeout(3500);
 ok(await alive(p),'after restore: game running');
 const g=await p.evaluate(()=>S.res.gold);ok(Math.abs(g-before.g)<50,'after restore: last accepted server progress loaded (gold '+g+' vs '+before.g+')');
 ok((await backups(p)).some(x=>x.k.includes('_rejected_')),'backup still available after restore');
 await p.evaluate(()=>{S.res.gold+=3;save()});await sync(p);{const r2=await row('rec@x.com');ok(r2.v>before.v&&r2.violations==r.violations,'saving works again after restore: '+JSON.stringify(r2)+' txt:'+(await toasts(p)).slice(-200))}}
ok(realErrs().length==0,'no page errors (whole run): '+realErrs().join('|'));
await D1.ctx.close();
console.log('RECOVERY: '+globalThis.__sum());await b.close();srv.close();process.exit(globalThis.__fail()?1:0);
