// توافق الأجهزة والأداء في Chrome حقيقي: هواتف Android/iPhone (مع إبطاء المعالج ×4 للهواتف) وأجهزة لوحية وكمبيوتر
process.argv[3]='lib';
const {ok,port,b,srv,db}=await import('./browser.test.mjs');
import {createRequire} from 'module';const {devices}=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/')('playwright');
const url=`http://localhost:${port}/`,C='#cloudov ';
const TABS='state map city army rank mis shop ev more eco dip rsc set bud notes dec pres bank rsv season cal sport biz store infra parl media secx ind bourse cab intel mega pol org tour'.split(' ');
const PROFILES=[
 ['Android صغير (Galaxy S8, 360px)',devices['Galaxy S8'],4],['Android (Pixel 7)',devices['Pixel 7'],4],
 ['iPhone SE (375px)',devices['iPhone SE'],4],['iPhone 14 Pro Max',devices['iPhone 14 Pro Max'],4],
 ['iPad Mini (لوحي)',devices['iPad Mini'],2],['كمبيوتر 1366×768',{viewport:{width:1366,height:768}},1],['كمبيوتر 1920×1080',{viewport:{width:1920,height:1080}},1]];
const rows=[];let n=0;const PICK=(process.env.DEV_SET||'0-6').split('-').map(Number);
for(const [name,dev,cpu] of PROFILES){n++;if(n-1<PICK[0]||n-1>PICK[1])continue;
 const ctx=await b.newContext({...dev,serviceWorkers:'block'});await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:`window.GAME_CONFIG={SUPABASE_URL:"http://localhost:${port}",SUPABASE_ANON_KEY:"anon",GOOGLE:false};`}));
 const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));p.on('console',m=>{if(m.type()=='error'&&!/WebSocket|realtime|status of 4\d\d/i.test(m.text()))errs.push('console:'+m.text())});
 if(cpu>1){const s=await ctx.newCDPSession(p);await s.send('Emulation.setCPUThrottlingRate',{rate:cpu})}
 let t0=Date.now();await p.goto(url);await p.waitForSelector(C+'#em',{timeout:30000});const tLogin=Date.now()-t0;
 await p.click(C+'#sw');await p.fill(C+'#em',`dev${n}@x.com`);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','جهاز'+n);
 t0=Date.now();await p.click(C+'#go');await p.waitForSelector(C+'.pick',{timeout:30000});await p.click(C+'.pick');await p.waitForSelector(C+'#cs');{const opts=await p.$$eval(C+'#cs option',o=>o.map(x=>x.value+(x.disabled?'(x)':'')));const want=['sa','eg','ae','kw','qa','om','jo'][n-1];if(!opts.includes(want))console.log('OPTS',name,opts.length,opts.slice(0,12).join(','),'… want',want,'present?',opts.some(v=>v.startsWith(want)));}await p.selectOption(C+'#cs',['sa','eg','ae','kw','qa','om','jo'][n-1]);
 await p.click(C+'#jn');await p.waitForFunction(()=>typeof S=='object'&&S&&S.res&&document.getElementById('main')?.innerText.length>200,null,{timeout:45000});const tGame=Date.now()-t0;
 await p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});
 const vw=await p.evaluate(()=>innerWidth);
 // كل الشاشات: لا خطأ، محتوى ظاهر، لا تمرير أفقي
 const bad=[],over=[];let slowest=['',0];
 for(const t of TABS){const r=await p.evaluate(t=>{const s=performance.now();try{S.tab=t;nav();view()}catch(e){return{err:e.message}}const d=performance.now()-s;const m=document.getElementById('main');return{ms:d,len:m.innerText.length,sw:document.documentElement.scrollWidth,mw:m.scrollWidth,cw:m.clientWidth}},t);
  if(r.err||r.len<20)bad.push(t+(r.err?':'+r.err:':empty'));if(r.sw>vw+2||r.mw>r.cw+4)over.push(t+`(${Math.max(r.sw-vw,r.mw-r.cw)}px)`);if(r.ms>slowest[1])slowest=[t,r.ms]}
 // تشغيل اللعبة 20 ثانية افتراضية: لا أخطاء، ولا تسرب ذاكرة واضح
 const mem0=await p.evaluate(()=>performance.memory?.usedJSHeapSize||0);await p.evaluate(()=>{S.tab='state';nav();view()});await p.waitForTimeout(6000);
 for(let i=0;i<3;i++)for(const t of TABS)await p.evaluate(t=>{try{S.tab=t;nav();view()}catch(e){}},t);
 const mem1=await p.evaluate(()=>{try{if(window.gc)gc()}catch(e){}return performance.memory?.usedJSHeapSize||0});
 // الخروج والدخول من جديد: حفظ الخادم ثم استعادة
 const modal=await p.evaluate(()=>{const m=document.getElementById('mod');const t=m&&m.innerText.trim().slice(0,60);try{closeM()}catch(e){}return t||''});if(modal)console.log('POPUP',name,'→',modal.replace(/\s+/g,' '));
 await p.evaluate(()=>{S.res.gold=4242;save();S.tab='set';nav();view()});await p.click('#st_lo');await p.waitForSelector(C+'#em',{timeout:30000});
 await p.fill(C+'#em',`dev${n}@x.com`);await p.fill(C+'#pw','secret1');await p.click(C+'#go');await p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:45000});
 const first=await p.evaluate(()=>({tab:S.tab,accard:!!document.getElementById('accard'),old:/غير مفعّلة بعد|إياد الطيار/.test(document.getElementById('main').innerText)}));
 ok(first.tab!='set'||(first.accard&&!first.old),name+': بعد الدخول من جديد تظهر بطاقة الحساب فورًا دون النص القديم '+JSON.stringify(first));
 const gold=await p.evaluate(()=>S.res.gold);
 const acc=await p.evaluate(()=>{const e=document.getElementById('acbtn');if(!e)return'missing';const r=e.getBoundingClientRect();return r.right<=innerWidth+1&&r.left>=0&&r.top>=0?'ok':'off'});
 ok(!bad.length,name+': كل الشاشات الـ36 تعمل '+bad.join(','));ok(!over.length,name+': لا تمرير أفقي '+over.join(','));ok(Math.abs(gold-4242)<5,name+': الخروج ثم الدخول يستعيد التقدم من الخادم ('+gold+')');
 ok(acc=='ok',name+': زر «حسابي» داخل الشاشة');ok(!errs.length,name+': بلا أخطاء JavaScript '+errs.slice(0,3).join(' | '));
 rows.push({name,vw,cpu:'×'+cpu,login:tLogin,game:tGame,slow:slowest[0]+' '+slowest[1].toFixed(0)+'ms',memMB:(mem1/1048576).toFixed(1),memGrowMB:((mem1-mem0)/1048576).toFixed(1)});
 await p.screenshot({path:`/tmp/dev_${n}.png`});await ctx.close()}
console.table(rows);
console.log('DEVICES: '+globalThis.__sum());await b.close();srv.close();process.exit(0)
