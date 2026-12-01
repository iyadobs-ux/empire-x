// Phase 2.2 / P0 — responsive shell + design system (real Chrome, 10 widths)
import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import {fileURLToPath} from 'url';import {execFileSync} from 'child_process';
const here=path.dirname(fileURLToPath(import.meta.url));
const url='file://'+path.resolve(here,'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
// game.html must embed the current src/ux files
try{execFileSync('python3',[path.resolve(here,'../tools/sync_ux.py'),'--check']);ok(true)}catch(e){ok(false,'sync_ux --check')}
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const W=[320,375,390,430,768,1024,1280,1440,1920,2560];
const SAMPLE=['state','h_eco','eco','city','map','dec','cab','ind','bourse','set','more'];
async function page(w,h,touch){const ctx=await b.newContext({viewport:{width:w,height:h},serviceWorkers:'block',hasTouch:touch,isMobile:false});const p=await ctx.newPage();p.errs=[];p.on('pageerror',e=>p.errs.push(e.message));
 await p.addInitScript(()=>{window.__cloud={country:'sa',name:'T',server:'x'}});await p.goto(url);await p.waitForTimeout(1700);await p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});return p}

// --- IA coverage (desktop page) ---
let p=await page(1440,900,false);
const SRC=(await import('fs')).readFileSync(path.resolve(here,'../src/game.html'),'utf8').match(/function view\(\)\{[^\n]*?F=\{([^}]*)\}/);
const ia=await p.evaluate(src=>{const keys=src?src.split(',').map(x=>x.split(':')[0].trim()).filter(k=>k&&k!='more'):[];
 const all=UX.secs.flatMap(s=>s.t);const dup=all.filter((t,i)=>all.indexOf(t)!=i);return{keys,all,dup,missing:keys.filter(k=>!all.includes(k)),extra:all.filter(k=>!keys.includes(k)),named:all.every(t=>UX.names[t])}},SRC&&SRC[1]);
ok(ia.keys.length>=35,'screen table parsed: '+ia.keys.length);ok(!ia.missing.length,'every screen in a section; missing '+ia.missing);ok(!ia.extra.length,'no unknown screen '+ia.extra);ok(!ia.dup.length,'no duplicates '+ia.dup);ok(ia.named,'all screens named');ok(ia.all.length===ia.keys.length,'5 sections cover '+ia.all.length);
// all screens render without the guard catching an error
const bad=await p.evaluate(keys=>keys.filter(k=>{const n=(window.__guard&&__guard.errs.length)||0;S.tab=k;nav();view();try{closeM()}catch(e){};const m=document.getElementById('main');return !m.querySelector('.mv')||((window.__guard&&__guard.errs.length)||0)>n}),ia.keys);
ok(!bad.length,'screens render in shell: '+bad);
// 'more' still lists every screen (audit tooling depends on it)
const more=await p.evaluate(()=>{S.tab='more';nav();view();return [...document.querySelectorAll('#main [onclick*="S.tab="]')].map(e=>e.getAttribute('onclick').match(/S\.tab='([a-z0-9_]+)'/)[1])});
ok(ia.keys.every(k=>more.includes(k)),'more lists all screens');
// desktop chrome
const dk=await p.evaluate(()=>({side:getComputedStyle(document.getElementById('side')).display,nav:getComputedStyle(document.getElementById('nav')).display,subs:document.querySelectorAll('#side .ux-subs button').length,legacyBack:[...document.querySelectorAll('#main button')].some(b=>/S\.tab='more'/.test(b.getAttribute('onclick')||''))}));
ok(dk.side=='flex'&&dk.nav=='none','desktop: sidebar shown, bottom nav hidden '+JSON.stringify(dk));ok(!dk.legacyBack,'legacy back button removed');
await p.evaluate(()=>{S.tab='eco';nav();view()});ok(await p.evaluate(()=>document.querySelectorAll('#side .ux-subs button').length==UX.secs[1].t.length&&!!document.querySelector('#side .ux-subs button.on')),'sidebar lists section screens with active item');
// collapse persists outside the save
await p.evaluate(()=>UX.side());ok(await p.evaluate(()=>document.documentElement.dataset.side=='c'&&JSON.parse(localStorage.ex_ui).side=='c'&&!('side' in S)&&document.getElementById('side').getBoundingClientRect().width<100),'sidebar collapses');await p.evaluate(()=>UX.side());
// modal centred on desktop + Escape closes
await p.evaluate(()=>{S.tab='city';nav();view();bmod('hq')});await p.waitForTimeout(150);
const md=await p.evaluate(()=>{const d=document.querySelector('#mod .modal>div').getBoundingClientRect();return{cy:(d.top+d.bottom)/2,b:d.bottom,h:innerHeight,x:!!document.querySelector('#mod .xcl')}});
ok(Math.abs(md.cy-md.h/2)<40&&md.b<md.h,'desktop modal centred '+JSON.stringify(md));ok(md.x,'modal close button');
await p.keyboard.press('Escape');ok(await p.evaluate(()=>document.getElementById('mod').innerHTML==''),'Escape closes modal');
// light mode: tokens switch, no game-state write
await p.evaluate(()=>UX.mode('light'));const lm=await p.evaluate(()=>({m:document.documentElement.dataset.mode,bg:getComputedStyle(document.body).backgroundColor,s:JSON.parse(localStorage.ex_ui).mode}));
ok(lm.m=='light'&&lm.s=='light'&&/243, 241, 236/.test(lm.bg),'light mode '+JSON.stringify(lm));await p.evaluate(()=>UX.mode('dark'));
ok(await p.evaluate(()=>{S.tab='set';view();return /المظهر/.test(document.getElementById('main').innerText)}),'appearance in settings');
ok(!p.errs.length,'no page errors desktop: '+p.errs.join('|'));await p.context().close();

// --- mobile: 2-tap reach, nav, FAB, targets ---
p=await page(390,844,true);
const mob=await p.evaluate(()=>({nav:document.querySelectorAll('#nav button').length,side:getComputedStyle(document.getElementById('side')).display}));
ok(mob.nav==5&&mob.side=='none','mobile: 5-tab bottom nav, no sidebar');
const reach=await p.evaluate(async()=>{const miss=[];for(const s of UX.secs){for(const t of s.t){document.querySelector(`#nav button[data-sec="${s.id}"]`).click();if(S.tab==t)continue;const tile=[...document.querySelectorAll('#main .ux-tile,#main .ux-chip')].find(e=>(e.getAttribute('onclick')||'').includes(`S.tab='${t}'`));if(!tile){miss.push(t);continue}tile.click();if(S.tab!=t)miss.push(t)}}return miss});
ok(!reach.length,'every screen within 2 taps: '+reach);
const tg=await p.evaluate(()=>{S.tab='eco';nav();view();const small=[...document.querySelectorAll('#nav button,.ux-chip,.xcl,.ux-tile')].filter(e=>{const r=e.getBoundingClientRect();return r.width&&r.height<44});return small.length});
ok(tg==0,'touch targets ≥44px: '+tg);
const fab=await p.evaluate(()=>{const f=document.getElementById('sc-fab');if(!f)return 'none';const a=f.getBoundingClientRect(),n=document.getElementById('nav').getBoundingClientRect();return a.bottom<=n.top});
ok(fab===true||fab==='none','chat button above bottom nav: '+fab);
await p.evaluate(()=>{S.tab='city';nav();view();bmod('hq')});await p.waitForTimeout(150);
const sh=await p.evaluate(()=>{const d=document.querySelector('#mod .modal>div').getBoundingClientRect();return{b:Math.round(d.bottom),h:innerHeight,top:d.top}});ok(Math.abs(sh.b-sh.h)<=1&&sh.top>0,'mobile bottom sheet '+JSON.stringify(sh));
ok(!p.errs.length,'no page errors mobile: '+p.errs.join('|'));await p.context().close();

// --- no horizontal scroll at any width, right chrome per breakpoint ---
for(const w of W){const h=w<768?740:(w<1024?1024:900);p=await page(w,h,w<1024);
 const r=await p.evaluate(tabs=>tabs.map(t=>{S.tab=t;nav();view();const ov=document.documentElement.scrollWidth-innerWidth,m=document.getElementById('main'),mo=[...m.querySelectorAll('.card')].filter(c=>c.getBoundingClientRect().right>innerWidth+1||c.getBoundingClientRect().left<-1).length;return [t,ov,mo]}).filter(x=>x[1]>0||x[2]>0),SAMPLE);
 ok(!r.length,`no overflow @${w}: `+JSON.stringify(r));
 const sd=await p.evaluate(()=>getComputedStyle(document.getElementById('side')).display);ok((w>=1024)==(sd=='flex'),`chrome @${w}: side=${sd}`);
 ok(!p.errs.length,`errors @${w}: `+p.errs.join('|'));await p.context().close()}
await b.close();console.log(`SHELL: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
