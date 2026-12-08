// Bahrain added (owner approval 2026-12-01) + country list integrity (real Chrome)
import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import fs from 'fs';import {fileURLToPath} from 'url';
const here=path.dirname(fileURLToPath(import.meta.url)),file=path.resolve(here,'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const src=fs.readFileSync(file,'utf8'),i=src.indexOf('const TER='),T=JSON.parse(src.slice(i+10,src.indexOf('];',i)+1));
const ids=T.map(t=>t.id),names=T.map(t=>t.n);
ok(T.length===175,'175 countries '+T.length);ok(new Set(ids).size===ids.length,'no duplicate ids');ok(new Set(names).size===names.length,'no duplicate names');
ok(T.every(t=>/^[a-z]{2}$/.test(t.id)&&t.p&&isFinite(t.cx)&&isFinite(t.cy)&&t.d>=0&&t.ar>0),'every territory has id, shape, centre, defence, area');
const cloud=fs.readFileSync(path.resolve(here,'../deploy/public/cloud.js'),'utf8');ok(cloud.includes('["bh", "البحرين"]'),'Bahrain in the picker list');/* بيانات CMETA (العاصمة/اللقب) تخص ميزة الإعداد الأولي المؤجلة — تُستعاد معها */
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const p=await (await b.newContext({viewport:{width:1280,height:800},serviceWorkers:'block'})).newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.addInitScript(()=>{window.__cloud={country:'bh',name:'T',server:'x'}});await p.goto('file://'+file);await p.waitForTimeout(2300);
const r=await p.evaluate(()=>{try{UXO.skip()}catch(e){}const o={name:IDL.name(),cap:IDL.cap(),title:IDL.title(),flag:IDL.flag(),spec:IDL.spec(),own:Object.keys(S.own).filter(k=>k.startsWith('bh')).length};S.tab='map';nav();view();o.path=!!document.querySelector('#main [data-id="bh"],#main path[id="bh"],#main .t[data-c="bh"]')||document.getElementById('main').innerHTML.includes('"bh"')||document.getElementById('main').innerHTML.includes("'bh'");S.tab='state';nav();view();o.hero=(document.querySelector('.ux-hero')||document.getElementById('nm')).innerText;o.rank=(()=>{S.tab='rank';view();return /من 175/.test(document.getElementById('main').innerText)})();return o});
ok(r.name==='البحرين'&&r.cap==='المنامة'&&r.title==='ملك'&&r.spec==='oil'&&r.own===3,'playing as Bahrain: identity '+JSON.stringify(r));
ok(r.path,'Bahrain drawn on the world map');ok(/البحرين/.test(r.hero),'banner shows Bahrain');ok(r.rank,'ranking says of 175');
ok(!errs.length,'no page errors '+errs.join('|'));await b.close();console.log(`COUNTRY: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
