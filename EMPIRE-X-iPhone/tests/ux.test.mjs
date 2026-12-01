// المرحلة 2: سوق الوقود/الأدوية، عقود التوريد، زر إغلاق النوافذ، شريط الموارد، سجل الوزراء — Chrome حقيقي
import {createRequire} from 'module';const require=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import {fileURLToPath} from 'url';
const url='file://'+path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const p=await (await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'})).newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.addInitScript(()=>{window.__cloud={country:'de',name:'T',server:'x'}});await p.goto(url);await p.waitForTimeout(900);await p.evaluate(()=>{try{UXO.skip()}catch(e){}});
const T=k=>p.evaluate(k=>{try{closeM()}catch(e){};S.tab=k;view();return document.getElementById('main').innerText},k);
// سوق ووقود
let t=await T('shop');ok(/الوقود/.test(t)&&/الأدوية/.test(t),'الوقود والأدوية في السوق');
const px=await p.evaluate(()=>({f:mpr('fuel'),o:mpr('oil'),m:mpr('meds')}));ok(px.f>0&&px.m>0&&isFinite(px.f),'أسعار صالحة '+JSON.stringify(px));
const tr=await p.evaluate(()=>{S.res.gold=20000;S.res.fuel=5000;const g0=S.res.gold,f0=S.res.fuel;buyX('fuel');const a=[S.res.gold<g0,S.res.fuel==f0+1000];const g1=S.res.gold;sellX('fuel');return a.concat([S.res.gold>g1,S.res.fuel==f0])});ok(tr.every(Boolean),'شراء/بيع الوقود '+tr);
ok(await p.evaluate(()=>{S.ct=[];ctNew('fuel','buy');ctNew('meds','sell');return S.ct.length==2&&S.ct[0].k=='fuel'}),'عقد توريد وقود');
ok(await p.evaluate(()=>{const h=vCt();return /عقود التوريد/.test(h)&&/الوقود/.test(h)&&/الأدوية/.test(h)}),'عقود الوقود في واجهة العقود');
// ميزة التجارة حسب الدولة (لا نفط لألمانيا)
ok(await p.evaluate(()=>IDL.spec()!='oil'||MYC()!='de'),'تخصص ألمانيا ليس النفط');
// شريط الموارد
await p.evaluate(()=>{S.allRes=false;head()});const n1=await p.evaluate(()=>{const i=document.getElementById('tkin');window.__e=i;return i.querySelectorAll('span').length});
ok(n1==24,'شريط 12 مورد ×2 = '+n1);await p.evaluate(()=>{head();head()});ok(await p.evaluate(()=>document.getElementById('tkin')===window.__e),'العنصر المتحرك يبقى ثابتًا (لا يعيد الأنيميشن)');
ok(await p.evaluate(()=>getComputedStyle(document.getElementById('res')).display=='none'),'الشبكة القديمة مخفية');
await p.evaluate(()=>document.querySelector('#tkw span[data-k="fuel"]').click());await p.waitForTimeout(100);ok(/الوقود/.test(await p.evaluate(()=>document.getElementById('toast').innerText)),'تفاصيل المورد بالضغط');
await p.evaluate(()=>{S.allRes=true;head()});ok(await p.evaluate(()=>getComputedStyle(document.getElementById('res')).display!='none'),'العرض الثابت يعمل');
// نافذة الدولة: زر إغلاق
await T('map');await p.evaluate(()=>{window.dragged=false;tap2('fr')});await p.waitForTimeout(150);
ok(await p.evaluate(()=>!!document.querySelector('#mod .xcl')),'زر X في نافذة الدولة');
const vb=await p.evaluate(()=>JSON.stringify(V));await p.click('#mod .xcl');ok(await p.evaluate(()=>document.getElementById('mod').innerHTML==''),'X يغلق');ok(await p.evaluate(v=>JSON.stringify(V)==v,vb),'موضع التكبير محفوظ');
// وزراء: إقالة → مرشحون جدد + سجل
const c=await p.evaluate(()=>{S.res.gold=1e7;const a=[0,1,2].map(i=>cand('fin',i).name);fire('fin');const b=[0,1,2].map(i=>cand('fin',i).name);hire('fin',0);return{a,b,h:(S.cabHist||[]).map(x=>x.a),n:S.cabN,name:cabOf('fin').name}});
ok(c.a.length==3&&c.b.length==3&&c.a.join()!=c.b.join(),'مرشحون جدد بعد الإقالة '+JSON.stringify(c));ok(c.h.join()=='إقالة,تعيين','سجل: '+c.h);ok(c.name==c.b[0],'عُيّن أول مرشح جديد');
t=await T('cab');ok(/سجل التعيينات/.test(t)&&/undefined/.test(t)==false,'سجل الوزراء ظاهر بلا undefined');
// الأسهم: شركات الدولة، منع شراء غير المُدرجة، لا شركة أجنبية بدولة اللاعب
ok(await p.evaluate(()=>!FRC.some(x=>x[0]=='de')&&FRC.some(x=>x[0]=='sa')),'FRC: لا ألمانية لللاعب الألماني، والسعودية أجنبية');
ok(await p.evaluate(()=>{S.res.gold=1e6;S.comp={};const h=S.sh.cars||0;buySh('cars',10);const blocked=(S.sh.cars||0)==h;S.comp.cars=1;buySh('cars',10);return blocked&&(S.sh.cars||0)==h+10}),'منع شراء غير المُدرجة ثم السماح بعد الإدراج');
ok(await p.evaluate(()=>{S.res.gold=1e6;buySh('sa',10);return S.sh.sa==10&&stkAny('xx')==0&&isFinite(stkAny('sa'))}),'شراء سهم أجنبي (السعودية) وحماية معرّف مجهول');
ok(await p.evaluate(()=>{S.tab='bourse';view();return /مؤشر سوق ألمانيا/.test(document.getElementById('main').innerText)&&/شركة ألمانيا للسيارات/.test(document.getElementById('main').innerText)}),'بورصة ألمانيا باسمها وشركاتها');
ok(errs.length==0,'أخطاء JS '+errs.slice(0,2));
await b.close();console.log('UX:',pass,'passed,',fail,'failed');process.exit(fail?1:0)
