/* EMPIRE X — Presidential advisor + unified decision card (Phase 2.2 / B)
   Every number shown comes from the game's own functions (rate, capv, mpr, spr, ucost, dur,
   descFx, can, miss). The advisor never acts on its own: each item only links to the screen.
   No formula or balance is changed. */
(function(){
"use strict";
var W=window,D=document;
function G(){try{return (typeof S!=="undefined"&&S)||null}catch(e){return null}}
function esc(t){return String(t==null?"":t).replace(/[&<>"]/g,function(c){return{"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c]})}
function T(f,d){try{return f()}catch(e){return d}}
function track(n,p){try{W.UX&&UX.track&&UX.track(n,p)}catch(e){}}
function go(t){return "UXA.go('"+t+"')"}

/* ---------- advisor: candidates from live state ---------- */
function cands(){var s=G();if(!s)return[];var L=[],r=T(function(){return rate()},{}),cp=T(function(){return capv()},0);
 // 1) a resource that will run out
 Object.keys(T(function(){return RN},{})).forEach(function(k){var p=r[k];if(!(p<0)||!s.res)return;var secs=s.res[k]/-p;if(!isFinite(secs)||secs>7200)return;
  var buy=T(function(){return Math.ceil(mpr(k)*(1+spr())*1000)},null);
  L.push({id:"run_"+k,w:secs<1800?100:80,lv:secs<1800?"crit":"imp",t:RN[k]+" "+RNM[k]+" ينفد خلال "+hms(secs|0),why:"الاستهلاك أعلى من الإنتاج بـ"+fmt(-p*3600)+" في الساعة.",
   chips:[["الإجراء","زيادة الإنتاج أو الشراء"],buy?["تكلفة شراء 1,000",nf(buy)+" 🪙"]:null,["الخطر إن تُرك","توقف ما يعتمد على "+RNM[k]]],go:"city",alt:buy?["سوق الموارد","shop"]:null})});
 // 1b) food stock near the satisfaction threshold (satV: +10 above 500, −15 below → 25 points)
 T(function(){var f=s.res.food,p=r.food||0;if(f>500&&f<900&&p<0){L.push({id:"food_sat",w:88,lv:"crit",t:"مخزون الغذاء يقترب من 500",why:"تحت 500 ينخفض رضا المواطنين 25 نقطة، وقد يهبط ترتيبك العالمي بشدة.",chips:[["المخزون",fmt(f)],["الاستهلاك",fmt(-p*3600)+"/س"]],go:"city",alt:["سوق الموارد","shop"]})}
  else if(f<=500&&!L.some(function(x){return x.id=="run_food"})){L.push({id:"food_sat",w:92,lv:"crit",t:"الغذاء تحت 500: رضا المواطنين منخفض 25 نقطة",why:"ارفع المخزون فوق 500 لاستعادة الرضا.",chips:[["المخزون",fmt(f)]],go:"shop",alt:["المدينة","city"]})}},0);
 // 2) the decision that expires first
 var dl=(s.dec||[]).map(function(q,i){var sc=T(function(){return decOf(q.id)},null);return sc?{q:q,i:i,sc:sc,left:12*3600-(Date.now()-q.ts)/1000}:null}).filter(Boolean).sort(function(a,b){return a.left-b.left});
 if(dl.length){var d=dl[0];L.push({id:"dec",w:d.left<7200?90:(dl.length>=4?75:60),lv:d.left<7200?"crit":"imp",t:(dl.length>1?dl.length+" قرارات بانتظارك":"قرار بانتظارك")+": "+d.sc.t,why:"ينتهي خلال "+hms(Math.max(0,d.left)|0)+(dl.length>=5?". الحد الأقصى 5 قرارات؛ لن يصلك جديد قبل البت.":"."),
  chips:[["الخيارات",d.sc.opts.length+""],["المتاح الآن",d.sc.opts.filter(function(o){return T(function(){return can(o.c)},false)}).length+" من "+d.sc.opts.length]],go:"dec"})}
 // 3) missions ready to claim
 var ready=T(function(){return MIS.filter(function(x){return !s.m.cl[x.id]&&(s.st[x.k]-s.m.base[x.k])>=x.n&&!(typeof isProt==="function"&&isProt()&&(x.k=="atk"||x.k=="conq"))})},[]);
 if(ready.length)L.push({id:"mis",w:70,lv:"imp",t:ready.length==1?"مكافأة مهمة جاهزة: "+ready[0].t:ready.length+" مكافآت مهام جاهزة",why:"أكملت شروطها؛ الاستلام يدوي.",chips:[["الجائزة",T(function(){return cs(ready[0].r)},"")]],go:"mis"});
 // 4) storage full → value lost
 Object.keys(T(function(){return RN},{})).forEach(function(k){if(!s.res||!cp||k=="gold")return;if(s.res[k]>=cp*.98&&(r[k]||0)>0){var mk=T(function(){return k in MKB},false),g=mk?T(function(){var v=Math.floor(mpr(k)*(1-spr())*1000*(k==IDL.spec()?1.1:1));return isFinite(v)?v:null},null):null;
  L.push({id:"full_"+k,w:55,lv:"imp",t:"مخزن "+RN[k]+" "+RNM[k]+" ممتلئ",why:"الإنتاج الزائد يضيع حتى تبيع أو ترفع السعة.",chips:[g?["بيع 1,000","+"+nf(g)+" 🪙"]:null,["البديل","ترقية المخازن"]],go:g?"shop":"city"})}});
 // 5) unrest
 var un=T(function(){return unrest()},0);if(un>=60)L.push({id:"unrest",w:85,lv:"crit",t:"اضطراب داخلي مرتفع ("+Math.round(un)+"%)",why:"تراجع الشعبية والاستقرار يرفع خطر الأزمات.",chips:[["أين","مؤشرات الرئاسة"]],go:"pres"});
 // 6) minister about to resign (loyalty < 25 triggers resignation)
 T(function(){MIN.forEach(function(m){var o=cabOf(m[0]);if(o&&o.loy<30&&o.name!="وزير بالإنابة")L.push({id:"min_"+m[0],w:50,lv:"imp",t:"ولاء "+m[2]+" منخفض ("+Math.round(o.loy)+"%)",why:"تحت 25% يستقيل الوزير وتحدث فضيحة.",chips:[["الإجراء","استبدال أو مراجعة"]],go:"cab"})})},0);
 // 7) idle build slot → cheapest affordable upgrade
 T(function(){if(Object.keys(s.q||{}).length>=2)return;var best=null;Object.keys(B).forEach(function(k){var l=s.lv[k]||0;if(s.q[k]||l>=100||(k!="hq"&&l>s.lv.hq))return;var c=ucost(k);if(!can(c))return;var tot=Object.keys(c).reduce(function(a,x){return a+c[x]},0);if(!best||tot<best.tot)best={k:k,c:c,tot:tot,l:l}});
  if(best){var b=B[best.k];L.push({id:"build",w:45,lv:"info",t:"خانة بناء متاحة: "+(best.l?"ترقية ":"بناء ")+b.n,why:b.d+".",chips:[["التكلفة",cs(best.c)],["المدة",hms(dur(best.l+1)|0)],b.rate?["الفائدة","رفع إنتاج "+RNM[b.rate[0]]]:["الفائدة","يرفع مستوى الدولة"]],go:"city"})}},0);
 // 8) research available (useful while waiting for buildings)
 T(function(){var mx=Math.min(10,2+s.lv.lab),sc=(wevOn("sci")?.75:1)*(1-s.bud.edu/200),best=null;RSCH.forEach(function(x){var l=RSC(x.k);if(l>=mx)return;var c=cost({gold:300*Math.pow(1.5,l),rp:40*Math.pow(1.5,l)},sc);if(can(c)&&(!best||c.gold<best.c.gold))best={x:x,c:c,l:l}});
  if(best)L.push({id:"rsc",w:40,lv:"info",t:"بحث متاح: "+best.x.n+" (م"+(best.l+1)+")",why:"نشاط مفيد أثناء انتظار المشاريع؛ يُنفذ فورًا.",chips:[["التكلفة",cs(best.c)]],go:"rsc"})},0);
 return L.sort(function(a,b){return b.w-a.w})}

function chips(c){return '<div class="ux-ach">'+c.filter(Boolean).map(function(x){return "<span><small>"+esc(x[0])+"</small><b>"+esc(x[1])+"</b></span>"}).join("")+"</div>"}
var LV={crit:["حرج","var(--ds-bad)"],imp:["مهم","var(--gold)"],info:["فرصة","var(--ds-info)"]};
function advisorCard(){var L=cands();
 if(!L.length)return '<section class="card ux-adv" aria-label="المستشار"><div class="row"><b>🧭 المستشار</b></div><p class="ux-adv-ok">لا شيء عاجل الآن. فرصة جيدة لإكمال المهام اليومية أو التخطيط لمشروع أكبر.</p><button class="b ux-adv-go" onclick="'+go("mis")+'">المهام</button></section>';
 var p=L[0],rest=L.slice(1,3);
 return '<section class="card ux-adv" aria-label="المستشار"><div class="row"><b>🧭 المستشار يوصي</b><small>'+L.length+" ملاحظة</small></div>"+
  '<div class="ux-adv-p" data-id="'+p.id+'"><span class="ux-lv" style="color:'+LV[p.lv][1]+'">'+LV[p.lv][0]+"</span><b>"+esc(p.t)+"</b><small>"+esc(p.why)+"</small>"+chips(p.chips)+'<div class="ux-adv-b"><button class="b ux-adv-go" onclick="UXA.click(\''+p.id+'\');'+go(p.go)+'">انتقل الآن</button>'+(p.alt?'<button class="b ux-adv-alt" onclick="UXA.click(\''+p.id+'\');'+go(p.alt[1])+'">'+esc(p.alt[0])+"</button>":"")+"</div></div>"+
  (rest.length?'<div class="ux-adv-s">'+rest.map(function(x){return '<button class="ux-adv-r" onclick="UXA.click(\''+x.id+'\');'+go(x.go)+'"><span class="ux-dot2" style="background:'+LV[x.lv][1]+'"></span><span><b>'+esc(x.t)+"</b><small>"+esc(x.why)+'</small></span><span aria-hidden="true">‹</span></button>'}).join("")+"</div>":"")+
  '<small class="ux-adv-n">المستشار يقترح ولا ينفذ شيئًا نيابة عنك.</small></section>'}

/* ---------- state status: indicators needing attention, projects, threats, absence ---------- */
function statusCard(){var s=G();if(!s)return "";var out=[];
 var ind=T(function(){return indRows().map(function(x){return{n:x[0],v:Math.round(x[1]),g:x[2]?x[1]:100-x[1]}}).filter(function(x){return x.g<60}).sort(function(a,b){return a.g-b.g}).slice(0,3)},[]);
 out.push('<div class="ux-st-s"><small>مؤشرات تحتاج تدخلك</small>'+(ind.length?ind.map(function(x){return '<button class="ux-st-i" onclick="'+go("pres")+'"><span>'+esc(x.n)+'</span><b style="color:'+(x.g<35?"var(--ds-bad)":"var(--ds-amber)")+'">'+x.v+"%</b></button>"}).join(""):'<span class="ux-st-ok">كل المؤشرات في نطاق جيد</span>')+"</div>");
 var q=Object.keys(s.q||{});out.push('<div class="ux-st-s"><small>مشاريع قيد التنفيذ ('+q.length+"/2)</small>"+(q.length?q.map(function(k){var left=Math.max(0,s.q[k]-Date.now()),tot=(s.qd&&s.qd[k])||1;return '<button class="ux-st-p" onclick="'+go("city")+'"><span>'+B[k].e+" "+esc(B[k].n)+" ← م"+((s.lv[k]||0)+1)+"</span><small>"+hms(left/1000|0)+'</small><i style="width:'+Math.max(0,Math.min(100,100-left/tot*100))+'%"></i></button>'}).join(""):'<button class="ux-st-p empty" onclick="'+go("city")+'"><span>لا مشاريع — ابدأ مشروعًا</span></button>')+"</div>");
 var th=T(function(){return threatLv()},["—",""]),wars=Object.keys(s.rel||{}).filter(function(k){return s.rel[k]=="war"}).length;
 out.push('<div class="ux-st-s ux-st-row"><small>التهديدات</small><b style="color:'+(th[0]=="مرتفع"?"var(--ds-bad)":th[0]=="متوسط"?"var(--ds-amber)":"var(--ds-ok)")+'">'+th[0]+"</b><small>"+(wars?wars+" حرب قائمة":"لا حروب قائمة")+"</small></div>");
 var a=W.awayInfo;if(a&&a.e>=300){var top=Object.keys(a.d||{}).filter(function(k){return Math.abs(a.d[k])>=1}).sort(function(x,y){return Math.abs(a.d[y])-Math.abs(a.d[x])}).slice(0,3).map(function(k){return RN[k]+" "+(a.d[k]>0?"+":"")+fmt(a.d[k])}).join(" · ");
  out.push('<div class="ux-st-s ux-st-row"><small>أثناء غيابك ('+hms(Math.min(a.e,28800)|0)+')</small><span>'+esc(top)+'</span><button class="ux-link" onclick="try{showAway()}catch(e){}">التقرير</button></div>')}
 return '<section class="card ux-status" aria-label="حالة الدولة"><b>📍 حالة الدولة</b>'+out.join("")+"</section>"}

/* ---------- unified decision card ---------- */
var GOOD={sat:1,stab:1,inv:1,loy:1,trust:1,pop:1,infl:1};
function split(fx){var g=[],b=[],n=[];if(!fx)return{g:g,b:b,n:n};
 if(fx.res)Object.keys(fx.res).forEach(function(k){var v=fx.res[k],t=(v>0?"+":"")+nf(v)+" "+RN[k]+" "+RNM[k];(v>=0?g:b).push(t)});
 ["sat","stab"].forEach(function(k){if(fx[k]){var t=(k=="sat"?"رضا المواطنين ":"الاستقرار ")+(fx[k]>0?"+":"")+fx[k]+"%";(fx[k]>0?g:b).push(t)}});
 if(fx.mod)Object.keys(fx.mod).forEach(function(k){var v=Math.round((fx.mod[k]-1)*100),t="إنتاج "+RNM[k]+" "+(v>0?"+":"")+v+"%";(v>=0?g:b).push(t)});
 if(fx.inv)(fx.inv>0?g:b).push("ثقة المستثمرين "+(fx.inv>0?"+":"")+fx.inv);if(fx.loy)(fx.loy>0?g:b).push("ولاء الشعب "+(fx.loy>0?"+":"")+fx.loy);if(fx.trust)(fx.trust>0?g:b).push("الثقة بالحكومة "+(fx.trust>0?"+":"")+fx.trust);
 if(fx.pop)(fx.pop>0?g:b).push("شعبية الرئيس "+(fx.pop>0?"+":"")+fx.pop);if(fx.corr)(fx.corr<0?g:b).push("الفساد "+(fx.corr>0?"+":"")+fx.corr);if(fx.unAdj)(fx.unAdj<0?g:b).push("البطالة "+(fx.unAdj>0?"+":"")+fx.unAdj);
 if(fx.rel)(fx.rel.d>0?g:b).push("العلاقات مع "+fx.rel.n+" دول "+(fx.rel.d>0?"+":"")+fx.rel.d);if(fx.infl)g.push("نفوذ دولي +"+fx.infl);if(fx.rate)n.push("سعر الفائدة +"+fx.rate+"%");if(fx.fire)b.push("إقالة الوزير المعني");if(fx.aid)n.push("يُحتسب كمساعدة إنسانية");if(fx.next)n.push("قد تتبعه أحداث لاحقة");
 if(fx.gamble)n.push("نتيجة غير مضمونة: نجاح "+Math.round(fx.gamble.p*100)+"%");return{g:g,b:b,n:n}}
function hrs(h){return h==1?"ساعة":h==2?"ساعتان":(h>=3&&h<=10)?h+" ساعات":h+" ساعة"}
function areas(fx){var a=[];if(!fx)return a;if(fx.res||fx.mod||fx.inv||fx.rate||fx.unAdj)a.push("الاقتصاد");if(fx.sat||fx.loy||fx.trust||fx.pop)a.push("المجتمع");if(fx.stab||fx.corr||fx.fire)a.push("السياسة");if(fx.rel||fx.infl||fx.aid)a.push("العلاقات الدولية");return a}
function decCard(o,i,oi,rec,id){var ok=T(function(){return can(o.c)},false),fx=o.fx||{},x=split(fx),costN=Object.keys(o.c||{}).length,gm=fx.gamble;
 var dur=fx.h&&(fx.sat||fx.stab||fx.mod)?hrs(fx.h):"فوري";
 return '<div class="ux-dc'+(rec?" rec":"")+(ok?"":" no")+'"><div class="ux-dch"><b>'+esc(o.t)+"</b>"+(rec?'<em>توصية الوزير</em>':"")+"</div>"+
  '<div class="ux-dcg"><span><small>التكلفة</small><b>'+(costN?T(function(){return cs(o.c)},""):"مجاني")+'</b></span><span><small>المدة</small><b>'+dur+'</b></span><span><small>الأثر على</small><b>'+(areas(fx).join("، ")||"—")+"</b></span></div>"+
  (x.g.length?'<div class="ux-dcl good"><small>الفائدة</small><span>'+x.g.map(esc).join(" · ")+"</span></div>":"")+
  ((x.b.length||gm)?'<div class="ux-dcl risk"><small>المخاطر</small><span>'+x.b.map(esc).join(" · ")+(gm?(x.b.length?" · ":"")+"إن فشلت: "+esc(T(function(){return descFx(gm.lose)},"")):"")+"</span></div>":"")+
  (x.n.length?'<div class="ux-dcl"><small>ملاحظات</small><span>'+x.n.map(esc).join(" · ")+"</span></div>":"")+
  '<div class="ux-dcf"><small class="'+(ok?"ok":"bad")+'">'+(ok?"✓ الشروط متوفرة":"ينقصك: "+esc(T(function(){return miss(o.c)},"")))+'</small><button class="b'+(ok?" ux-pri":"")+'" '+(ok?"":'aria-disabled="true" ')+'onclick="'+("UXA.confirm("+i+","+oi+",'"+esc(id)+"')")+'">اعتماد</button></div></div>'}
function vDec2(){var s=G(),L=s.dec||[];
 return '<div class="card"><b>🗳️ القرارات الرئاسية</b><br><small>تصلك قرارات كل 5 دقائق تقريبًا وتتجمع حتى 5، وتنتهي بعد 12 ساعة بلا عقوبة. قبل الاعتماد ترى التكلفة والفائدة والمخاطر والمدة لكل خيار، محسوبة من قواعد اللعبة نفسها. توصية الوزير تتحسن مع كفاءته وقد تخطئ.</small></div>'+
 (L.map(function(q,i){var sc=T(function(){return decOf(q.id)},null);if(!sc)return "";var left=12*3600-(Date.now()-q.ts)/1000,rc=T(function(){return recOf(q,sc)},null);
  return '<div class="card ux-dec"'+(sc.secret?' style="border-color:#8a6dd8"':sc.intl?' style="border-color:#3b82d6"':"")+'><div class="row"><b>'+(sc.urgent?"🔴 عاجل — ":"")+esc(sc.t)+'</b><small>⏳ '+hms(Math.max(0,left)|0)+"</small></div><small>"+esc(sc.d)+"</small>"+(rc?'<div style="margin-top:4px"><small style="color:var(--gold)">💡 '+rc.m[1]+" "+rc.m[2]+" (كفاءة "+Math.round(rc.c)+"%) يوصي بـ: "+esc(sc.opts[rc.idx].t)+"</small></div>":"")+
   '<div class="ux-dcs">'+sc.opts.map(function(o,oi){return decCard(o,i,oi,rc&&rc.idx===oi,q.id)}).join("")+"</div></div>"}).join("")||'<div class="card"><small>لا توجد قرارات الآن — ستصلك قرارات جديدة قريبًا.</small></div>')+
 '<details class="card ux-fold"><summary>📜 سجل القرارات ('+(s.decH||[]).length+")</summary>"+((s.decH||[]).map(function(x){return '<div style="padding:4px 0;border-bottom:1px solid var(--line)"><small>'+ago(x.ts)+" — "+esc(x.t)+" ← <b>"+esc(x.o)+"</b></small></div>"}).join("")||"<small>لم تتخذ قرارات بعد.</small>")+"</details>"+
 ((s.fx||[]).filter(function(x){return x.until>Date.now()}).length?'<div class="card"><b>⚙️ قرارات سارية</b>'+s.fx.filter(function(x){return x.until>Date.now()}).map(function(x){return '<div style="padding:3px 0"><small>'+descFx({sat:x.sat,stab:x.stab,mod:x.mod,h:1}).replace(/لمدة 1 س/g,"")+" • ينتهي بعد "+hms(((x.until-Date.now())/1000)|0)+"</small></div>"}).join("")+"</div>":"")}

/* ---------- clear result after a decision ---------- */
function measure(){var s=G(),m={};T(function(){indRows().forEach(function(x){m[x[0]]=[Math.round(x[1]),x[2]]})},0);T(function(){Object.keys(RN).forEach(function(k){m["r:"+k]=Math.round(s.res[k])})},0);return m}
function result(sc,o,out,a,b){var m=D.getElementById("mod");if(!m)return;var fx=o.fx||{},rows=[];
 Object.keys(b).forEach(function(k){var d=b[k]&&a[k]?(k.indexOf("r:")===0?b[k]-a[k]:b[k][0]-a[k][0]):0;if(!d)return;var good=k.indexOf("r:")===0?d>0:(b[k][1]?d>0:d<0);rows.push('<div class="row"><small>'+(k.indexOf("r:")===0?RN[k.slice(2)]+" "+RNM[k.slice(2)]:esc(k))+'</small><b style="color:'+(good?"var(--ds-ok)":"var(--ds-bad)")+'">'+(d>0?"+":"")+(k.indexOf("r:")===0?nf(d):d+"%")+"</b></div>")});
 var later=[];if(fx.h&&(fx.sat||fx.stab||fx.mod))later.push("آثار مؤقتة تستمر "+hrs(fx.h)+" (تظهر في «قرارات سارية»)");if(fx.next)later.push("قد يتبعه قرار أو حدث لاحق");if(fx.gamble)later.push(out?String(out).replace(/^ — /,""):"نتيجة احتمالية");
 m.innerHTML='<div class="modal" onclick="if(event.target==this)closeM()"><div role="dialog" aria-modal="true" aria-label="نتيجة القرار"><h3>✅ '+esc(sc.t)+'</h3><p style="margin:2px 0 10px;color:var(--mut)">اخترت: <b style="color:var(--tx)">'+esc(o.t)+'</b> · التكلفة الفعلية: '+(Object.keys(o.c||{}).length?esc(cs(o.c)):"مجاني")+'</p>'+
  '<div class="card" style="margin:0 0 8px"><small>ما تغيّر فعلًا الآن</small>'+(rows.join("")||'<div><small>لا تغيّر فوري في المؤشرات أو الموارد</small></div>')+"</div>"+
  (areas(fx).length?'<p style="margin:0 0 6px;font-size:13px;color:var(--mut)">القطاعات المتأثرة: '+areas(fx).join("، ")+"</p>":"")+(later.length?'<p style="margin:0 0 10px;font-size:13px;color:var(--mut)">'+later.map(esc).join(" · ")+"</p>":"")+
  '<div style="display:flex;gap:8px"><button class="b" style="flex:2" onclick="closeM();UXA.go(\'state\')">التالي: توصية المستشار</button><button class="b" style="flex:1;background:var(--ds-s2);color:var(--tx)" onclick="closeM()">إغلاق</button></div></div></div>'}

/* ---------- dashboard: essentials first, details folded ---------- */
function fold(title,html){var inner=String(html||"").replace(/^<div class="card">/,"").replace(/<\/div>$/,"");return '<details class="card ux-fold"><summary>'+title+"</summary>"+inner+"</details>"}

function ready(){try{return typeof S!=="undefined"&&S&&typeof W.view==="function"&&W.UX&&UX.secs&&W.UXO}catch(e){return false}}
var done=false;
function install(){if(done||!ready())return done;done=true;
 W.UXA={go:function(t){S.tab=t;nav();view()},click:function(id){track("advisor_click",{id:id})},list:cands,
  confirm:function(i,oi,id){var s=G();if(id){var k=(s.dec||[]).findIndex(function(x){return x.id===id});if(k<0){try{toast("انتهت صلاحية هذا القرار أو نُفّذ")}catch(e){}try{W.view()}catch(e){}return}i=k}var q=s.dec&&s.dec[i],sc=q&&T(function(){return decOf(q.id)},null),o=sc&&sc.opts[oi];if(!o)return;if(!T(function(){return can(o.c)},false)){try{toast("ينقصك: "+miss(o.c))}catch(e){}return}
   var x=split(o.fx||{}),m=D.getElementById("mod");m.innerHTML='<div class="modal" onclick="if(event.target==this)closeM()"><div role="dialog" aria-modal="true" aria-label="تأكيد القرار"><h3>تأكيد القرار</h3><p style="margin:2px 0 10px;color:var(--mut)">'+esc(sc.t)+'</p><div class="card" style="margin:0 0 10px"><b>'+esc(o.t)+'</b><div class="ux-dcl"><small>التكلفة</small><span>'+(Object.keys(o.c||{}).length?esc(cs(o.c)):"مجاني")+"</span></div>"+(x.g.length?'<div class="ux-dcl good"><small>الفائدة</small><span>'+x.g.map(esc).join(" · ")+"</span></div>":"")+((x.b.length||(o.fx&&o.fx.gamble))?'<div class="ux-dcl risk"><small>المخاطر</small><span>'+x.b.map(esc).join(" · ")+(o.fx&&o.fx.gamble?(x.b.length?" · ":"")+"نتيجة غير مضمونة":"")+"</span></div>":"")+'</div><div style="display:flex;gap:8px"><button class="b ux-pri" style="flex:2;background:var(--gold);color:var(--ds-on-gold);font-weight:600" onclick="'+("closeM();decide("+i+","+oi+",'"+esc(q.id)+"')")+'">تأكيد</button><button class="b" style="flex:1;background:var(--ds-s2);color:var(--tx)" onclick="closeM()">تراجع</button></div></div></div>'},
  status:statusCard};
 W.vDec=vDec2;
 ["sellX","buyX"].forEach(function(n){var f=W[n];if(typeof f==="function")W[n]=function(k){if(!T(function(){return k in MKB},false)){try{toast("هذا المورد لا يُتداول في السوق")}catch(e){}return}return f.apply(this,arguments)}});
 var d0=W.decide;W.decide=function(i,oi,id){var s=G();
  if(id){var k=(s.dec||[]).findIndex(function(x){return x.id===id});if(k<0){try{toast("انتهت صلاحية هذا القرار أو نُفّذ")}catch(e){}try{W.view()}catch(e){}return}i=k}
  var q=s&&s.dec&&s.dec[i],sc=q&&T(function(){return decOf(q.id)},null),o=sc&&sc.opts[oi],n0=(s.decH||[]).length;
  if(q&&sc&&!o){try{toast("خيار غير صالح")}catch(e){}return}
  if(o&&!T(function(){return can(o.c)},true)){try{toast("ينقصك: "+miss(o.c))}catch(e){}return}
  var before=measure();var r=d0.call(this,i,oi);
  try{if(o&&(s.decH||[]).length>n0){var h=s.decH[0],out=String(h.o||"").slice(String(o.t).length),after=measure();setTimeout(function(){result(sc,o,out,before,after)},0);track("decision",{id:q.id,oi:oi})}}catch(e){}return r};
 var vs=W.vState;W.vState=function(){var w0=W.vWin;W.vWin=function(){return fold("🏁 مسارات الفوز",w0.apply(this,arguments))};
  try{var h=vs.apply(this,arguments)}finally{W.vWin=w0}
  var NT='<div class="card" id="news" style="margin-top:8px">',ni=h.lastIndexOf(NT);if(ni>=0)h=h.slice(0,ni)+'<details class="card ux-fold"><summary>📰 الأخبار العالمية</summary><div id="news">'+h.slice(ni+NT.length)+"</details>";
  var a=advisorCard()+statusCard(),i=h.indexOf('<section class="card ux-goal"'),j=h.indexOf("</section>",h.indexOf('class="ux-hero"'));
  // order: banner → first goal (if any) → advisor → the rest
  if(i>=0){var e=h.indexOf("</section>",i)+10;return h.slice(0,e)+a+h.slice(e)}if(j>=0)return h.slice(0,j+10)+a+h.slice(j+10);return a+h};
 try{W.view()}catch(e){}return true}
if(!install()){var t=setInterval(function(){if(install())clearInterval(t)},90)}
})();
