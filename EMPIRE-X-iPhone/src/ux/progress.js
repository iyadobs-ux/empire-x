/* EMPIRE X — Missions, achievements, governor level, notification priority, return report (Phase 2.2 / C)
   Achievements are cosmetic (no rewards, no economic effect). Notifications are classified, never dropped
   except near-identical repeats within 60 minutes. */
(function(){
"use strict";
var W=window,D=document;
function G(){try{return (typeof S!=="undefined"&&S)||null}catch(e){return null}}
function esc(t){return String(t==null?"":t).replace(/[&<>"]/g,function(c){return{"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c]})}
function T(f,d){try{return f()}catch(e){return d}}
function sv(){try{W.save&&W.save()}catch(e){}}
function track(n,p){try{W.UX&&UX.track&&UX.track(n,p)}catch(e){}}

/* ---------- achievements (cosmetic) ---------- */
var ACH=[
 {id:"build",e:"🏗️",n:"البنّاء",d:"ترقيات المباني",v:function(s){return s.st.up||0},t:[10,50,200]},
 {id:"level",e:"👑",n:"نهضة الدولة",d:"مستوى الدولة",v:function(){return T(function(){return kl()},1)},t:[5,20,50]},
 {id:"dec",e:"🗳️",n:"صانع القرار",d:"قرارات رئاسية معتمدة",v:function(s){return s.st.dec||0},t:[5,25,100]},
 {id:"rs",e:"🔬",n:"العالِم",d:"أبحاث منجزة",v:function(s){return s.st.rs||0},t:[3,15,40]},
 {id:"tr",e:"🪖",n:"القائد العسكري",d:"جنود مدرَّبون",v:function(s){return s.st.tr||0},t:[100,1000,10000]},
 {id:"conq",e:"🗺️",n:"الفاتح",d:"أقاليم مُسيطر عليها",v:function(s){return s.st.conq||0},t:[1,5,20]},
 {id:"trd",e:"🤝",n:"التاجر",d:"اتفاقيات وصفقات تجارية",v:function(s){return s.st.trd||0},t:[1,10,40]},
 {id:"aid",e:"🕊️",n:"صوت الإنسانية",d:"مساعدات إنسانية",v:function(s){return s.st.aid||0},t:[1,5,20]},
 {id:"org",e:"🌐",n:"الدبلوماسي",d:"عضويات في منظمات دولية",v:function(s){return s.org?Object.keys(s.org).filter(function(k){return s.org[k]}).length:0},t:[1,3,6]},
 {id:"on",e:"⏱️",n:"الحاكم المثابر",d:"ساعات حكم داخل اللعبة",v:function(s){return Math.floor((s.st.on||0)/3600)},t:[1,10,50]}
];
var TN=["برونزي","فضي","ذهبي"],TC=["#c58b56","#aab4c3","var(--gold)"];
function tierOf(a,v){var t=-1;a.t.forEach(function(x,i){if(v>=x)t=i});return t}
function checkAch(){var s=G();if(!s||!s.st)return;s.ach=s.ach||{};var any=false;ACH.forEach(function(a){var t=tierOf(a,a.v(s)),was=s.ach[a.id]==null?-1:s.ach[a.id];if(t>was){s.ach[a.id]=t;any=true;if(was>=-1&&s.achInit)try{W.toast("🏅 إنجاز جديد: "+a.n+" ("+TN[t]+")")}catch(e){};track("achievement",{id:a.id,tier:t})}});s.achInit=1;if(any)sv()}
function achHtml(){var s=G();s.ach=s.ach||{};var got=ACH.filter(function(a){return (s.ach[a.id]==null?-1:s.ach[a.id])>=0}).length;
 return '<div class="card"><b>🏅 الإنجازات</b><br><small>أوسمة تجميلية تعكس تقدمك — بلا مكافآت ولا أثر على الاقتصاد. حصلت على '+got+" من "+ACH.length+'.</small></div><div class="ux-achs">'+ACH.map(function(a){var v=a.v(s),t=tierOf(a,v),nx=a.t[t+1];
  return '<div class="ux-ach-c'+(t>=0?" got":"")+'"><span class="e" aria-hidden="true">'+a.e+'</span><span class="m"><b>'+a.n+'</b><small>'+a.d+'</small>'+(nx!=null?'<span class="bar"><i style="width:'+Math.min(100,v/nx*100)+'%;background:var(--gold)"></i></span><small>'+nf(v)+" / "+nf(nx)+" للوسام "+TN[t+1]+"</small>":"<small>أعلى وسام ✓</small>")+'</span>'+(t>=0?'<em style="color:'+TC[t]+'">'+TN[t]+"</em>":"")+"</div>"}).join("")+"</div>"}

/* ---------- governor level explained (from kl()) ---------- */
function lvlHtml(){var s=G(),lv=T(function(){return kl()},1),sum=Object.keys(s.lv||{}).reduce(function(a,k){return a+(s.lv[k]||0)},0),prov=Object.keys(s.own||{}).length;
 var tiers=T(function(){return TIERS.slice().reverse()},[]),cur=T(function(){return tier(lv)},""),nxt=tiers.find(function(x){return x[0]>lv});
 var needUp=Math.max(0,(lv+1+1-Math.floor(prov/6))*2-sum);
 return '<div class="card"><b>👑 مستوى الحاكم والدولة</b><div class="ux-lvl"><span><small>المستوى</small><b>'+lv+'</b></span><span><small>الرتبة</small><b>'+esc(cur)+'</b></span><span><small>الرتبة التالية</small><b>'+(nxt?esc(nxt[1])+" (م"+nxt[0]+")":"الأعلى")+"</b></span></div>"+
  '<small>كيف يُحسب: نصف مجموع مستويات المباني ('+sum+') + سدس عدد الأقاليم ('+prov+') − 1، بحد أقصى 100.</small>'+
  '<div class="card" style="margin:10px 0 0;background:var(--ds-sunk)"><b>للمستوى '+(lv+1)+'</b><br><small>'+(lv>=100?"وصلت للحد الأقصى.":"تحتاج نحو "+Math.max(1,needUp)+" ترقية إضافية في المباني، أو 6 أقاليم جديدة.")+'</small><div style="margin-top:8px"><button class="b" onclick="S.tab=\'city\';nav();view()">المدينة والمباني</button></div></div></div>'}

/* ---------- missions: one screen, tabs ---------- */
var TABS=[["d","يومية"],["w","أسبوعية"],["m","شهرية"],["a","الإنجازات"],["l","مستوى الحاكم"]];
function vMis2(orig){var s=G(),h=orig.apply(this,[].slice.call(arguments,1)),i1=h.indexOf("<h3>📅"),i2=h.indexOf("<h3>🗓️"),i3=h.indexOf("<h3>📆"),i4=h.indexOf('<div class="card"><b>🔒');
 var head=i1>0?h.slice(0,i1):"",sec={d:i1>=0&&i2>i1?h.slice(i1,i2):"",w:i2>=0&&i3>i2?h.slice(i2,i3):"",m:i3>=0?h.slice(i3,i4>i3?i4:h.length):"",tail:i4>0?h.slice(i4):""};
 function ready(x){return (x.match(/<button class="b" +onclick="claim/g)||[]).length}
 var cur=s.misTab||"d";if(!sec.d&&cur=="d")cur="a";
 var tabs='<div class="ux-tabs" role="tablist">'+TABS.map(function(t){var n=sec[t[0]]?ready(sec[t[0]]):0;return '<button role="tab" aria-selected="'+(cur==t[0])+'" class="ux-chip'+(cur==t[0]?" on":"")+'" onclick="S.misTab=\''+t[0]+'\';view()">'+t[1]+(n?"<i>"+n+"</i>":"")+"</button>"}).join("")+"</div>";
 var body=cur=="a"?achHtml():cur=="l"?lvlHtml():(sec[cur]||'<div class="card"><small>لا مهام في هذا التبويب.</small></div>').replace(/^<h3>[^<]*<\/h3>/,"")+(cur=="d"?sec.tail:"");
 return head+tabs+body}

/* ---------- notifications: priority + de-duplication ---------- */
function prio(n){var t=String(n.n||"");if(/🔴|عاجل|⚠️|سين?فد|ينفد|هجوم|حرب|تمرّد|تمرد|احتجاج|أزمة|استقال|فضيحة|نقص/.test(t))return "crit";if(n.cat=="build"||/اكتمل|🗳️|قرار|🎁|🏆|🏅|جاهز/.test(t))return "imp";return "info"}
var PL={crit:["حرج","var(--ds-bad)"],imp:["مهم","var(--gold)"],info:["معلومة","var(--ds-info)"]};
function norm(t){return String(t).replace(/[0-9٠-٩:.,٪%+\-]+/g,"#").replace(/\s+/g," ").trim()}
function vNotes2(){var s=G();(s.notes||[]).forEach(function(x){x.r=1});sv();try{head()}catch(e){}s.np=s.np||"all";
 var L=(s.notes||[]).map(function(x){return{x:x,p:prio(x)}}),cnt={crit:0,imp:0,info:0};L.forEach(function(o){cnt[o.p]++});
 var F=L.filter(function(o){return s.np=="all"||o.p==s.np});
 var crit=s.np=="all"?F.filter(function(o){return o.p=="crit"&&o.x.ts&&Date.now()-o.x.ts<6*3600e3}):[],rest=F.filter(function(o){return crit.indexOf(o)<0});
 function row(o){var x=o.x;return '<button class="ux-note" '+(x.tab?'onclick="S.tab=\''+esc(x.tab)+'\';nav();view()"':"disabled")+'><span class="ux-dot2" style="background:'+PL[o.p][1]+'"></span><span class="m"><small style="color:'+PL[o.p][1]+'">'+PL[o.p][0]+'</small><b>'+esc(x.n)+'</b></span><small class="t">'+(x.ts?T(function(){return ago(x.ts)},x.t):esc(x.t))+(x.tab?" ‹":"")+"</small></button>"}
 return '<div class="card"><b>🔔 مركز الإشعارات</b><div class="ux-tabs" role="tablist" style="margin-top:8px">'+[["all","الكل",L.length],["crit","حرج",cnt.crit],["imp","مهم",cnt.imp],["info","معلومة",cnt.info]].map(function(c){return '<button role="tab" aria-selected="'+(s.np==c[0])+'" class="ux-chip'+(s.np==c[0]?" on":"")+'" onclick="S.np=\''+c[0]+'\';view()">'+c[1]+" ("+c[2]+")</button>"}).join("")+'</div><small>التنبيهات المتكررة نفسها تُدمج خلال ساعة.</small></div>'+
  (crit.length?'<div class="card ux-notes"><b>يحتاج انتباهك</b>'+crit.map(row).join("")+"</div>":"")+
  '<div class="card ux-notes">'+(rest.map(row).join("")||"<small>لا إشعارات.</small>")+"</div>"}

/* ---------- return report: "start here" ---------- */
function startHere(){var L=T(function(){return W.UXA?UXA.list().slice(0,3):[]},[]);if(!L.length)return "";
 return '<div class="card ux-start"><b>ابدأ من هنا</b>'+L.map(function(x,i){return '<button class="ux-adv-r" onclick="closeM();UXA.click(\''+x.id+'\');UXA.go(\''+x.go+'\')"><span class="ux-dot">'+(i+1)+'</span><span><b>'+esc(x.t)+"</b><small>"+esc(x.why)+'</small></span><span aria-hidden="true">‹</span></button>'}).join("")+"</div>"}

function ready(){try{return typeof S!=="undefined"&&S&&W.UXA&&W.UXO&&typeof W.view==="function"}catch(e){return false}}
var done=false;
function install(){if(done||!ready())return done;done=true;
 var m0=W.vMis;if(typeof m0==="function")W.vMis=function(){return vMis2.apply(this,[m0].concat([].slice.call(arguments)))};
 W.vNotes=vNotes2;
 var n0=W.notify;if(typeof n0==="function")W.notify=function(t){var s=G();if(s){var k=norm(t);if((s.notes||[]).some(function(x){return x.ts&&Date.now()-x.ts<3600e3&&norm(x.n)===k}))return}return n0.apply(this,arguments)};
 // return report: the game schedules showAway with a direct reference, so watch the modal instead of wrapping
 function addStart(){try{var box=D.querySelector("#mod .modal>div");if(box&&/مرحبًا بعودتك/.test(box.textContent)&&!box.querySelector(".ux-start")){var h=box.querySelector("h3"),sm=h&&h.nextElementSibling;(sm||h).insertAdjacentHTML("afterend",startHere());track("away_report_open",{})}}catch(e){}}
 var md=D.getElementById("mod");if(md)new MutationObserver(addStart).observe(md,{childList:true});addStart();
 W.UXP={ach:ACH,check:checkAch,prio:prio};
 checkAch();setInterval(checkAch,5000);
 try{W.view()}catch(e){}return true}
if(!install()){var t=setInterval(function(){if(install())clearInterval(t)},100)}
})();
