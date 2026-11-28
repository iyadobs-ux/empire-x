// اللعبة على الكمبيوتر والجوال والأجهزة اللوحية (Chrome حقيقي بمحاكاة الأجهزة):
// تسجيل/دخول، ظهور المحتوى، التنقل بين التبويبات، عدم وجود تمرير أفقي، وعدم وجود أخطاء، في الوضع السحابي والمحلي.
process.argv[3]='lib';
const {ok,port,b,srv,db}=await import('./browser.test.mjs');
import {devices} from './pw.mjs';
const url=`http://localhost:${port}/`,C='#cloudov ';const SHOT=process.env.SHOT_DIR||'';
const DEV={
 'Desktop 1440':{viewport:{width:1440,height:900}},
 'Laptop 1280':{viewport:{width:1280,height:720}},
 'iPhone SE':devices['iPhone SE'],
 'iPhone 13':devices['iPhone 13'],
 'iPhone 14 Pro Max':devices['iPhone 14 Pro Max']||devices['iPhone 13 Pro Max'],
 'Pixel 7':devices['Pixel 7']||devices['Pixel 5'],
 'Galaxy S9+':devices['Galaxy S9+'],
 'iPad Mini':devices['iPad Mini'],
 'iPad Pro 11 landscape':devices['iPad Pro 11 landscape'],
 'Galaxy Tab S4':devices['Galaxy Tab S4'],
};
let n=0;
for(const [name,d] of Object.entries(DEV)){
 if(!d){ok(false,'missing device profile '+name);continue}
 const ctx=await b.newContext({...d,serviceWorkers:'block'});const p=await ctx.newPage();const errs=[];
 p.on('pageerror',e=>errs.push(e.message));p.on('console',m=>{if(m.type()=='error'&&!/WebSocket|realtime|404/i.test(m.text()))errs.push(m.text())});
 await p.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:'window.GAME_CONFIG={SUPABASE_URL:"http://localhost:'+port+'",SUPABASE_ANON_KEY:"anon",GOOGLE:false};'}));
 const tap=async s=>{if(d.hasTouch)await p.tap(s);else await p.click(s)};
 await p.goto(url);await p.waitForTimeout(1200);
 // شاشة الدخول ظاهرة وقابلة للاستخدام
 const login=await p.evaluate(()=>{const o=document.getElementById('cloudov');const r=o&&o.getBoundingClientRect();return{vis:!!o&&getComputedStyle(o).display!='none',w:r?r.width:0,over:document.documentElement.scrollWidth-innerWidth}});
 ok(login.vis&&login.over<=1,name+': login screen visible, no horizontal scroll '+JSON.stringify(login));
 // إنشاء حساب -> سيرفر -> دولة -> اللعبة
 n++;const cc=['sa','eg','ae','kw','qa','om','bh','jo','iq','ma','dz','tn'][n%12];
 await tap(C+'#sw');await p.fill(C+'#em',`dev${n}@x.com`);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','جهاز'+n);await tap(C+'#go');await p.waitForTimeout(1200);
 await tap(C+'.pick');await p.waitForTimeout(600);
 const free=await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].map(o=>o.value).filter(Boolean));
 await p.selectOption(C+'#cs',free.includes(cc)?cc:free[0]);await tap(C+'#jn');await p.waitForTimeout(3000);
 const g=await p.evaluate(()=>{const m=document.getElementById('main');return{len:m?m.innerText.length:-1,ov:getComputedStyle(document.getElementById('cloudov')).display,over:document.documentElement.scrollWidth-innerWidth,top:!!document.querySelector('.top'),acc:!!document.getElementById('acbtn'),fab:!!document.getElementById('sc-fab')}});
 ok(g.len>200&&g.ov=='none'&&g.acc,name+': game visible after signup '+JSON.stringify(g));
 ok(g.over<=1,name+': no horizontal overflow in game ('+g.over+'px)');
 if(SHOT)await p.screenshot({path:`${SHOT}/dev-${name.replace(/\W+/g,'_')}.png`});
 // التنقل بين كل التبويبات
 const tabs=await p.evaluate(()=>[...document.querySelectorAll('[data-tab],.tabs button,nav button,#tabs button,.nav button,.tab')].filter(e=>e.offsetParent).length);
 let visited=0,bad=[];
 for(let i=0;i<Math.min(tabs,8);i++){const t=await p.evaluate(i=>{const e=[...document.querySelectorAll('[data-tab],.tabs button,nav button,#tabs button,.nav button,.tab')].filter(e=>e.offsetParent)[i];if(!e)return null;e.click();return e.textContent.trim().slice(0,12)},i);await p.waitForTimeout(250);
  const s=await p.evaluate(()=>({len:document.getElementById('main').innerText.length,over:document.documentElement.scrollWidth-innerWidth}));if(s.len>50&&s.over<=1)visited++;else bad.push(t+':'+JSON.stringify(s))}
 ok(tabs>=4&&visited==Math.min(tabs,8),name+': all main tabs render ('+visited+'/'+Math.min(tabs,8)+') '+bad.join(' '));
 // الحفظ السحابي من هذا الجهاز
 await p.evaluate(()=>{S.res.gold+=1;save()});await p.evaluate(()=>document.getElementById('acbtn').click());await p.waitForTimeout(400);await tap('#ac_s');await p.waitForTimeout(1200);
 const v=(await db.query(`select sp.state_version v from public.server_players sp join auth.users u on u.id=sp.user_id where u.email=$1`,[`dev${n}@x.com`])).rows[0];
 ok(v&&v.v>=1,name+': cloud save works '+JSON.stringify(v));
 ok(errs.length==0,name+': no JS errors '+errs.slice(0,3).join('|'));
 await ctx.close();
 // الوضع المحلي (بلا إعدادات Supabase) على الجهاز نفسه
 const c2=await b.newContext({...d,serviceWorkers:'block'});const p2=await c2.newPage();const e2=[];p2.on('pageerror',e=>e2.push(e.message));
 await p2.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:'window.GAME_CONFIG={};'}));await p2.goto(url);await p2.waitForTimeout(2500);
 const l=await p2.evaluate(()=>{const m=document.getElementById('main');return{len:m?m.innerText.length:-1,over:document.documentElement.scrollWidth-innerWidth}});
 ok(l.len>200&&l.over<=1&&!e2.length,name+': local mode works '+JSON.stringify(l)+e2.join('|'));await c2.close();
}
console.log('DEVICES: '+globalThis.__sum());await b.close();srv.close();process.exit(globalThis.__fail()?1:0);
