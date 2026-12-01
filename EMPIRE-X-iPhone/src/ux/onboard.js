/* EMPIRE X — First 5 minutes (Phase 2.2 / A)
   - Interactive guided tour (spotlight on the real element), skippable and resumable.
   - "Your first goal": first project → first decision → first mission, tracked from real state.
   - Offline / reconnect banner.
   No rewards and no economic effect: progress markers only (S.onb). */
(function(){
"use strict";
var W=window,D=document;
function G(){try{return (typeof S!=="undefined"&&S)||null}catch(e){return null}}
function sv(){try{W.save&&W.save()}catch(e){}}
function track(n,p){try{W.UX&&UX.track&&UX.track(n,p)}catch(e){}}

/* ---------- first goal ---------- */
function lvSum(){var s=G();if(!s||!s.lv)return 0;var t=0;for(var k in s.lv)t+=+s.lv[k]||0;return t}
function claims(){var s=G();return s&&s.m&&s.m.cl?Object.keys(s.m.cl).length:0}
function ensure(){var s=G();if(!s)return null;if(!s.onb||typeof s.onb!=="object")s.onb={t0:Date.now(),lv0:lvSum(),d0:(s.decH||[]).length,m0:claims(),done:0};return s.onb}
var STEPS=[
 {id:"build",t:"ابدأ أول مشروع",d:"ابنِ أو طوّر مبنى في مدينتك — المزرعة ومقر الحكومة بداية جيدة.",go:"city",ok:function(o,s){return lvSum()>o.lv0||Object.keys(s.q||{}).length>0}},
 {id:"dec",t:"اتخذ أول قرار رئاسي",d:"راجع التكلفة والنتيجة ثم اعتمد قرارًا واحدًا.",go:"dec",ok:function(o,s){return (s.decH||[]).length>o.d0}},
 {id:"mis",t:"أنجز أول مهمة",d:"افتح المهام واستلم مكافأة أول مهمة مكتملة.",go:"mis",ok:function(o){return !!o.mis||claims()>o.m0}}
];
function progress(){var s=G(),o=ensure();if(!o)return null;var st=STEPS.map(function(x){return !!x.ok(o,s)});return{o:o,st:st,n:st.filter(Boolean).length}}
function goalCard(){var p=progress();if(!p||p.o.done||p.o.hide)return "";
 var next=p.st.indexOf(false);
 return '<section class="card ux-goal" aria-label="هدفك الأول"><div class="row"><b>🎯 هدفك الأول</b><small>'+p.n+' / 3 · نحو 5 دقائق</small></div><div class="bar" style="margin:8px 0 10px"><i style="width:'+Math.round(p.n/3*100)+'%;background:var(--gold)"></i></div>'+
  STEPS.map(function(x,i){var done=p.st[i],cur=i===next;return '<div class="ux-step'+(done?" ok":"")+(cur?" cur":"")+'"><span class="ux-dot" aria-hidden="true">'+(done?"✓":i+1)+'</span><span class="ux-st"><b>'+x.t+"</b>"+(cur?"<small>"+x.d+"</small>":"")+"</span>"+(cur?'<button class="b" onclick="S.tab=\''+x.go+'\';nav();view()">ابدأ</button>':"")+"</div>"}).join("")+
  '<div class="ux-goal-f"><button class="ux-link" onclick="UXO.hide()">إخفاء</button></div></section>'}
var last=null;
function check(){try{var s0=G();if(s0&&s0.tutDone&&D.getElementById("coach"))close(false)}catch(e){}var p=progress();if(!p||p.o.done)return;if(last){var nw=p.st.findIndex(function(v,i){return v&&!last[i]});if(nw>=0){track("goal_step",{id:STEPS[nw].id,n:p.n});
 if(p.n===3){p.o.done=Date.now();sv();track("goal_done",{sec:Math.round((Date.now()-p.o.t0)/1000)});celebrate()}
 else{var nx=p.st.indexOf(false);try{W.toast("✅ أنجزت: "+STEPS[nw].t+" — التالي: "+STEPS[nx].t)}catch(e){}sv()}}}last=p.st.slice()}
function celebrate(){var s=G();if(s&&s.tab==="state")try{W.view()}catch(e){}try{W.toast("🏆 أنجزت هدفك الأول — التفاصيل في لوحة الدولة")}catch(e){}}
function doneCard(){var o=ensure();if(!o||!o.done||o.cel)return "";return '<section class="card ux-goal ux-done" aria-label="اكتمل هدفك الأول"><div class="row"><b>🏆 أحسنت يا سيادة '+esc(W.IDL&&IDL.title?IDL.title():"الرئيس")+'</b><button class="ux-link" onclick="UXO.ack()">إغلاق</button></div><p style="color:var(--mut);line-height:1.8;margin:6px 0 10px">أطلقت أول مشروع واتخذت أول قرار وأنجزت أول مهمة. <b style="color:var(--tx)">هدفك التالي:</b> أكمل مهام اليوم والأسبوع لتسرّع نمو دولتك.</p><button class="b" style="width:100%" onclick="UXO.ack();S.tab=\'mis\';nav();view()">افتح المهام</button></section>'}

/* ---------- national banner (command centre identity) ---------- */
function esc(t){return String(t==null?"":t).replace(/[&<>"]/g,function(c){return{"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c]})}
function hero(){try{var lv=kl(),rk=myRank(),nm=(W.__cloud&&W.__cloud.name)||"";
 return '<section class="ux-hero" aria-label="هوية الدولة"><div class="ux-hf" aria-hidden="true">'+MYF()+'</div><div class="ux-hm"><small>'+esc(IDL.title())+(nm?" · "+esc(nm):"")+"</small><h2>"+esc(MYO())+'</h2><div class="ux-hs"><span>المستوى <b>'+lv+"</b> · "+esc(tier(lv))+'</span><span>الترتيب العالمي <b>#'+rk+'</b></span><span>العاصمة <b>'+esc(IDL.cap())+'</b></span></div></div><button class="b ux-hb" onclick="S.tab=\'map\';nav();view()">الخريطة</button></section>'}catch(e){return ""}}

/* ---------- guided tour ---------- */
var TOUR=[
 {sel:null,t:"مرحبًا بك في مركز القيادة",d:"أنت تقود دولتك الآن: تبني وتنتج وتقرر وتتحالف. جولة قصيرة (أقل من دقيقة) تعرّفك بالأساسيات، ويمكنك تخطيها وإعادتها من الإعدادات."},
 {sel:".top",t:"موارد دولتك",d:"الذهب والغذاء وبقية الموارد مع معدل إنتاجها في الساعة. اضغط على أي مورد لتفاصيله.",tab:"state"},
 {sel:".ux-goal",t:"هدفك الأول",d:"ثلاث خطوات تبدأ بها: أول مشروع، أول قرار، أول مهمة. اضغط «ابدأ» لتنتقل مباشرة.",tab:"state"},
 {sel:"#side,#nav",t:"الأقسام الخمسة",d:"الدولة، الاقتصاد، الدفاع، العالم، الحكومة — كل شاشات اللعبة داخلها، وأي شاشة تصلها بنقرتين.",pick:true},
 {sel:"#bn",up:"button",t:"الإشعارات",d:"تنبيهات انتهاء البناء ونقص الموارد والأحداث المهمة تظهر هنا.",tab:"state"}
];
var ti=-1;
function el(st){if(!st.sel)return null;var L=st.sel.split(","),e=null;for(var i=0;i<L.length&&!e;i++){var c=D.querySelector(L[i]);if(c&&c.getBoundingClientRect().width>0)e=c}if(e&&st.up)e=e.closest(st.up)||e;return e}
function close(done){var c=D.getElementById("coach");if(c)c.remove();W.removeEventListener("resize",place);var s=G();if(s){if(done){s.tutDone=1;delete s.tutStep}sv()}ti=-1}
function place(){var c=D.getElementById("coach");if(!c||ti<0)return;var st=TOUR[ti],e=el(st),ring=c.querySelector(".cx-ring"),box=c.querySelector(".cx-box");
 if(!e){ring.style.display="none";c.classList.add("cx-c");box.style.cssText="";return}
 c.classList.remove("cx-c");try{e.scrollIntoView({block:"nearest"})}catch(x){}var r=e.getBoundingClientRect(),pad=6;
 ring.style.display="block";ring.style.cssText="display:block;top:"+(r.top-pad)+"px;left:"+(r.left-pad)+"px;width:"+(r.width+pad*2)+"px;height:"+(r.height+pad*2)+"px";
 var bw=Math.min(360,innerWidth-24),bh=box.offsetHeight||180,below=r.bottom+12+bh<innerHeight,top=below?r.bottom+12:Math.max(12,r.top-12-bh);
 if(r.height>innerHeight*.6){top=Math.max(12,innerHeight/2-bh/2)}var left=Math.min(Math.max(12,r.left+r.width/2-bw/2),innerWidth-bw-12);
 if(r.width<300&&r.height>innerHeight*.5){left=r.left>innerWidth/2?r.left-bw-16:r.right+16;left=Math.min(Math.max(12,left),innerWidth-bw-12)}
 box.style.cssText="top:"+top+"px;left:"+left+"px;width:"+bw+"px"}
function step(i){var s=G();if(!s)return;if(i>=TOUR.length){close(true);track("tutorial_complete",{});return}if(i<0)i=0;ti=i;s.tutStep=i;var st=TOUR[i];
 if(st.tab&&s.tab!==st.tab){s.tab=st.tab;try{W.nav();W.view()}catch(e){}}try{W.closeM()}catch(e){}
 var c=D.getElementById("coach");if(!c){c=D.createElement("div");c.id="coach";c.setAttribute("role","dialog");c.setAttribute("aria-modal","true");c.setAttribute("aria-labelledby","cx-t");D.body.appendChild(c);W.addEventListener("resize",place)}
 c.innerHTML='<div class="cx-ring"></div><div class="cx-box"><div class="row"><small>'+(i+1)+" / "+TOUR.length+'</small><button class="cx-skip" onclick="UXO.skip()">تخطي الجولة</button></div><h3 id="cx-t">'+st.t+"</h3><p>"+st.d+'</p><div class="cx-act">'+(i?'<button class="b cx-sec" onclick="UXO.step('+(i-1)+')">السابق</button>':"")+'<button class="b cx-pri" onclick="UXO.step('+(i+1)+')">'+(i==TOUR.length-1?"ابدأ اللعب":"التالي")+"</button></div></div>";
 requestAnimationFrame(place);setTimeout(place,120);var b=c.querySelector(".cx-pri");if(b)b.focus({preventScroll:true});track("tutorial_step",{i:i})}
function startTour(i){var s=G();if(!s)return;s.tutDone=0;step(typeof i==="number"?i:0)}

/* ---------- offline banner ---------- */
function net(){var on=navigator.onLine!==false,b=D.getElementById("netb");
 if(on){if(b){b.classList.add("ok");b.textContent="✅ عاد الاتصال — تجري المزامنة";setTimeout(function(){var x=D.getElementById("netb");if(x&&navigator.onLine!==false)x.remove()},2500)}try{W.__cloudSave&&W.__cloudSave()}catch(e){}return}
 if(!b){b=D.createElement("div");b.id="netb";b.setAttribute("role","status");var m=D.getElementById("main");if(m&&m.parentNode)m.parentNode.insertBefore(b,m);else D.body.appendChild(b)}
 b.classList.remove("ok");b.textContent="📴 غير متصل — تقدمك محفوظ على هذا الجهاز وسيُزامَن تلقائيًا عند عودة الاتصال"}

/* ---------- install ---------- */
function ready(){try{return typeof S!=="undefined"&&S&&typeof W.view==="function"&&W.UX&&UX.secs}catch(e){return false}}
var installed=false;
function install(){if(installed||!ready())return installed;installed=true;
 W.UXO={step:step,skip:function(){track("tutorial_skip",{i:ti});close(true)},start:startTour,hide:function(){var o=ensure();if(o){o.hide=1;sv();W.view()}},ack:function(){var o=ensure();if(o){o.cel=1;sv();W.view()}},goal:progress};
 W.tut=function(i){var s=G();if(s&&s.tutDone)return;step(typeof s.tutStep==="number"?s.tutStep:(i||0))};
 var vs=W.vState;if(typeof vs==="function")W.vState=function(){return hero()+goalCard()+doneCard()+vs.apply(this,arguments)};
 var st0=W.vSet;if(typeof st0==="function")W.vSet=function(){return '<div class="card"><b>🧭 الشرح والبداية</b><div style="display:flex;gap:8px;margin-top:8px;flex-wrap:wrap"><button class="b" style="flex:1" onclick="UXO.start(0)">إعادة الجولة التعريفية</button>'+(function(){var o=ensure();return o&&o.hide&&!o.done?'<button class="b" style="flex:1;background:var(--ds-s2);color:var(--tx)" onclick="S.onb.hide=0;save();S.tab=\'state\';nav();view()">إظهار «هدفك الأول»</button>':""})()+"</div></div>"+st0.apply(this,arguments)};
 ["claim","claim2"].forEach(function(n){var f=W[n];if(typeof f==="function")W[n]=function(){var s=G(),k=s&&JSON.stringify([s.m&&s.m.cl,s.per]);var r=f.apply(this,arguments);try{if(s&&JSON.stringify([s.m&&s.m.cl,s.per])!==k){var o=ensure();if(o&&!o.mis){o.mis=1;sv()}}}catch(e){}return r}});
 W.addEventListener("ex:mission",function(){var o=ensure();if(o&&!o.mis){o.mis=1;sv()}});
 ensure();check();setInterval(check,1500);
 W.addEventListener("online",net);W.addEventListener("offline",net);if(navigator.onLine===false)net();
 var s=G();if(s&&!s.tutDone&&typeof s.tutStep==="number"&&s.tutStep>0)setTimeout(function(){if(!D.getElementById("coach")&&!(D.getElementById("mod")||{}).innerHTML)step(s.tutStep)},900);
 try{W.view()}catch(e){}
 return true}
if(!install()){var t=setInterval(function(){if(install())clearInterval(t)},80)}
})();
