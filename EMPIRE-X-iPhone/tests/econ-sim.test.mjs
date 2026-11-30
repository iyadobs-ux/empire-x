// محاكاة اقتصادية طويلة في Chrome حقيقي بساعة وهمية: كل مؤقتات اللعبة تعمل كما في اللعب الفعلي (3 ساعات لعب لكل دولة)
process.argv[3]='lib';
const {ok,mk,port,db,b,srv}=await import('./browser.test.mjs');
const C='#cloudov ',base=`http://localhost:${port}`,HOURS=Number(process.env.SIM_HOURS||3);
const report=[];
async function play(country,email){
 const {ctx,p,errs}=await mk({width:1280,height:800});await p.clock.install();
 await p.goto(base+'/');await p.waitForSelector(C+'#sw');await p.click(C+'#sw');await p.fill(C+'#em',email);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','محاكاة');await p.click(C+'#go');
 await p.waitForSelector(C+'.pick',{timeout:20000});await p.click(C+'.pick');await p.waitForSelector(C+'#cs');
 const has=await p.evaluate(c=>[...document.querySelectorAll('#cloudov #cs option')].some(o=>o.value===c&&!o.disabled),country);
 await p.selectOption(C+'#cs',has?country:await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].find(o=>!o.disabled&&o.value).value));await p.click(C+'#jn');
 await p.waitForFunction(()=>typeof S=='object'&&S&&S.res,null,{timeout:30000});await p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});
 const t0=Date.now();let decided=0;
 for(let h=0;h<HOURS*6;h++){await p.clock.runFor(10*60*1000);  // 10 دقائق لعب لكل خطوة
  decided+=await p.evaluate(()=>{let n=0;try{closeM()}catch(e){}try{for(let i=(S.dec||[]).length-1;i>=0;i--){const sc=decOf(S.dec[i].id);if(!sc)continue;const oi=Math.floor(Math.random()*sc.opts.length);if(can(sc.opts[oi].c)){decide(i,oi);n++}}}catch(e){window.__simErr=(window.__simErr||[]).concat(String(e.message))}return n})}
 const scan=await p.evaluate(()=>{const bad=[],neg=[];let nums=0;(function walk(o,path,d){if(d>8||o==null)return;if(typeof o==='number'){nums++;if(!isFinite(o))bad.push(path+'='+o);else if(o<0&&/^S\.(res|army|lv|stk|mil|pop|fac)\b/.test(path))neg.push(path+'='+Math.round(o));return}if(typeof o==='object'){for(const k in o)walk(o[k],path+'.'+k,d+1)}})(S,'S',0);
   return {nums,bad:bad.slice(0,15),badN:bad.length,neg:neg.slice(0,15),negN:neg.length,res:Object.fromEntries(Object.entries(S.res).map(([k,v])=>[k,Math.round(v)])),t:S.t,cap:capv(),simErr:window.__simErr||[],guard:(window.__guard&&__guard.errs)||[],gpanel:!!document.getElementById('gpanel'),dec:(S.decH||[]).length}});
 report.push({country:has?country:'(fallback)',secs:Math.round((Date.now()-t0)/1000),decided,...scan});
 ok(scan.badN===0,`${country}: لا NaN/Infinity في ${scan.nums} قيمة رقمية بعد ${HOURS} ساعات `+scan.bad.join(' '));
 ok(scan.negN===0,`${country}: لا قيم سالبة في الموارد/الجيش/المستويات `+scan.neg.join(' '));
 ok(Object.values(scan.res).every(v=>v>=0&&v<=scan.cap*1.001),`${country}: الموارد ضمن [0، السعة] `+JSON.stringify(scan.res)+' cap='+scan.cap);
 ok(!scan.gpanel&&!scan.guard.filter(e=>!/clock_skew/.test(e)).length&&!errs.length&&!scan.simErr.length,`${country}: بلا أخطاء تشغيل `+JSON.stringify(scan.guard.concat(errs,scan.simErr)).slice(0,300));
 ok(scan.t>=HOURS*3600*0.99,`${country}: الحلقة الرئيسية عملت ${scan.t} دورة`);
 await ctx.close()}
await play('sa','sim-sa@x.com');await play('us','sim-us@x.com');await play('mv','sim-mv@x.com');
console.log('SIMREPORT '+JSON.stringify(report));console.log('ECON-SIM: '+globalThis.__sum());await b.close();srv.close();process.exit(0)
