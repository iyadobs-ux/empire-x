// لقطات واجهة قبل/بعد + فحوص الهيدر (الساعة، الشريط، زر المحادثة، التمرير الأفقي) على مقاسات متعددة
// node ui-shots.mjs ../deploy/public lib <outdir> [widths]
process.argv[3]='lib';const OUT=process.argv[4]||'/tmp/shots';const W=(process.argv[5]||'360,390,768,1280').split(',').map(Number);
import fs from 'fs';fs.mkdirSync(OUT,{recursive:true});
const {ok,port,b,srv}=await import('./browser.test.mjs');
const C='#cloudov ',base=`http://localhost:${port}`,CFG=`window.GAME_CONFIG={SUPABASE_URL:"http://localhost:${port}",SUPABASE_ANON_KEY:"anon",GOOGLE:false};`;
let n=0;const report={};
for(const w of W){
 const ctx=await b.newContext({viewport:{width:w,height:w<700?800:900},deviceScaleFactor:1,isMobile:w<700,hasTouch:w<700,serviceWorkers:'block'});
 await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:CFG}));
 if(process.env.CSP){const vj=JSON.parse(fs.readFileSync('../../vercel.json','utf8'));const csp=vj.headers.find(x=>x.source=='/(.*)').headers.find(x=>x.key=='Content-Security-Policy').value.replace(/ upgrade-insecure-requests/,'');
  await ctx.route(u=>/\/(index\.html)?(\?.*)?$/.test(new URL(u).pathname+new URL(u).search)&&new URL(u).port==String(port),async r=>{const res=await r.fetch();r.fulfill({response:res,headers:{...res.headers(),'content-security-policy':csp}})})}const p=await ctx.newPage();const errs=[];
 p.on('pageerror',e=>errs.push(e.message));p.on('console',m=>{if(/Content Security Policy|Refused to/.test(m.text()))errs.push('CSP:'+m.text().slice(0,160));if(m.type()==='error'&&!/Failed to load resource/.test(m.text()))errs.push(m.text())});
 await p.goto(base+'/');await p.waitForSelector(C+'#sw');await p.click(C+'#sw');await p.fill(C+'#em',`shot${w}_${n++}@x.com`);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','يود');await p.click(C+'#go');await p.waitForSelector(C+'.pick',{timeout:20000});await p.click(C+'.pick');await p.waitForSelector(C+'#cs');
 await p.waitForFunction(()=>[...document.querySelectorAll('#cloudov #cs option')].some(o=>!o.disabled&&o.value),null,{timeout:10000});await p.selectOption(C+'#cs',await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].find(o=>!o.disabled&&o.value).value));await p.click(C+'#jn');
 await p.waitForFunction(()=>typeof S=='object'&&S&&S.res&&document.getElementById('nm'),null,{timeout:30000});await p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});await p.waitForTimeout(1500);
 const r={};
 for(const tab of ['state','map','city','more']){
  const has=await p.evaluate(t=>{try{S.tab=t;nav();view();closeM();return true}catch(e){return e.message}},tab);await p.waitForTimeout(600);
  await p.evaluate(()=>{if(!window.__cspL){window.__cspL=1;document.addEventListener('securitypolicyviolation',()=>window.__cspv=(window.__cspv||0)+1);const i=new Image();i.src='http://127.0.0.2/x.png'}});await p.waitForTimeout(150);r[tab]=await p.evaluate(()=>{const tm=document.getElementById('tm');const top=document.querySelector('.top');const nav=document.getElementById('nav');const fab=document.querySelector('.sc-fab,#sc-fab,[class*=fab]');
   const lh=tm?parseFloat(getComputedStyle(tm).lineHeight)||16:0;
   const clipped=[...document.querySelectorAll('.top *')].filter(e=>e.children.length==0&&e.scrollWidth>e.clientWidth+1&&getComputedStyle(e).overflow!='visible'&&!e.closest('.tk,#res')).length;
   const fr=fab&&fab.getBoundingClientRect(),nr=nav.getBoundingClientRect();
   return {cspOn:window.__cspv||0,clockLines:tm?Math.round(tm.getBoundingClientRect().height/lh):0,topH:Math.round(top.getBoundingClientRect().height),hOverflow:document.documentElement.scrollWidth-innerWidth,clipped,
    fabOverNav:!!(fr&&fr.bottom>nr.top&&fr.top<nr.bottom),fabSize:fr?Math.round(fr.width):0,navH:Math.round(nr.height)}});
  await p.screenshot({path:`${OUT}/${w}_${tab}.png`});
 }
 report[w]={...r,errs:errs.slice(0,5)};await ctx.close()}
console.log('UISHOTS '+JSON.stringify(report));await b.close();srv.close();process.exit(0)
