// هوية الدولة: كل الدول الـ174 + ترحيل الحفظ القديم (سعودي) إلى دولة أخرى — متصفح Chrome حقيقي
import {createRequire} from 'module';const require=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import {fileURLToPath} from 'url';
const url='file://'+path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const ctx=await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'});
let p=await ctx.newPage();await p.goto(url);await p.waitForTimeout(700);
const ids=await p.evaluate(()=>TER.map(t=>t.id));ok(ids.length==175,'175 دولة (مع البحرين)');
const errs=new Set();let bad=[];
for(const c of ids){const q=await ctx.newPage();q.on('pageerror',e=>errs.add(c+e.message));
 await q.addInitScript(c=>{try{localStorage.clear()}catch(e){};window.__cloud={country:c,name:'T',server:'x'}},c);
 await q.goto(url);await q.waitForTimeout(200);
 const r=await q.evaluate(()=>{let t='';for(const k of['state','map','cab','sport','bourse','tour','cal','pres','shop']){try{closeM()}catch(e){};S.tab=k;view();t+=document.body.innerText+'\n'}
  const own=TER.filter(x=>cnt(x)==3).map(x=>x.id);const nm=document.getElementById('nm').innerText;
  const names=Object.values(S.cab||{}).map(x=>x.name).join()+CLUBS.map(x=>x[0]).join()+SEC.map(x=>x[2]).join();
  return{myc:S.myc,own,undef:(t.match(/undefined|NaN/g)||[]).length,sa:(nm+names).match(/السعود|هلال|العتيبي|العنزي|القحطاني/g)||[]}});
 const mineOk=r.own.length==1&&r.own[0]==c&&r.myc==c,leak=c!='sa'&&r.sa.length>0;
 if(!mineOk||r.undef||leak)bad.push([c,r]);await q.close()}
ok(bad.length==0,'تسرّب/خلل: '+JSON.stringify(bad.slice(0,3)));ok(errs.size==0,'أخطاء JS: '+[...errs].slice(0,3));
// ترحيل حفظ قديم (سعودي، بلا myc) إلى ألمانيا: يبقى التقدم، وتتبدّل الملكية، وتُبدَّل أسماء الوزراء
const save=await p.evaluate(()=>{const o=JSON.parse(JSON.stringify(S));delete o.myc;o.own={sa0:1,sa1:1,sa2:1,de0:1};o.res.gold=12345;o.sh={de:5,cars:3};o.shc={de:100};o.cab={fin:{name:"خالد العتيبي",comp:70,loy:60,sal:30}};return JSON.stringify(o)});
await p.close();
async function load(cc){const q=await ctx.newPage();await q.addInitScript(([s,c])=>{localStorage.setItem('wk2',s);if(c)window.__cloud={country:c,name:'T',server:'x'}},[save,cc]);await q.goto(url);await q.waitForTimeout(700);const r=await q.evaluate(()=>({myc:S.myc,own:Object.keys(S.own).sort().join(),gold:Math.floor(S.res.gold),fin:S.cab.fin.name,comp:S.cab.fin.comp,sh:JSON.stringify(S.sh),px:isFinite(stkAny('sa'))&&stkAny('de')==0}));await q.close();return r}
const de=await load('de');ok(de.myc=='de'&&de.own=='de0,de1,de2,sa0'&&de.gold==12345&&de.comp==70&&!/العتيبي/.test(de.fin),'ترحيل ألمانيا '+JSON.stringify(de));
ok(de.sh=='{"de":5,"cars":3}','الأسهم القديمة تبقى كما هي دون تحويل قسري '+de.sh);
const sa=await load(null);ok(sa.myc=='sa'&&sa.own=='de0,sa0,sa1,sa2'&&sa.fin=='خالد العتيبي','السعودية لا تتغير '+JSON.stringify(sa));
await b.close();console.log('IDENTITY:',pass,'passed,',fail,'failed');process.exit(fail?1:0);
