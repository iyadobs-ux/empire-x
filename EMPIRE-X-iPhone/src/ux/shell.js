/* EMPIRE X — Responsive shell v1 (Phase 2.2 / P0)
   Information architecture: 5 sections covering every existing screen (no screen removed).
   UI prefs live in localStorage "ex_ui" (outside the game save). */
(function(){
"use strict";
var W=window,D=document;
var UI=(function(){try{return JSON.parse(localStorage.getItem("ex_ui")||"{}")||{}}catch(e){return {}}})();
function saveUI(){try{localStorage.setItem("ex_ui",JSON.stringify(UI))}catch(e){}}

var IC={
 home:'<path d="M3 10.5 12 4l9 6.5"/><path d="M5 9.5V20h14V9.5"/><path d="M10 20v-5h4v5"/>',
 chart:'<path d="M4 20V10"/><path d="M10 20V5"/><path d="M16 20v-7"/><path d="M22 20H2"/>',
 shield:'<path d="M12 3 20 6v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/>',
 globe:'<circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>',
 gov:'<path d="M4 21h16"/><path d="M6 21v-9M10 21v-9M14 21v-9M18 21v-9"/><path d="M3 10 12 4l9 6z"/>',
 cog:'<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
 moon:'<path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/>',
 sun:'<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
 side:'<path d="M9 6l6 6-6 6"/>'
};
function ic(k,cls){return '<svg class="ux-ic'+(cls?" "+cls:"")+'" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+IC[k]+'</svg>'}

/* Sections → screens. Every key of view()'s screen table appears exactly once. */
var SECS=[
 {id:"state",n:"الدولة",ic:"home",d:"لوحتك اليومية: الوضع العام، القرارات، المهام والإشعارات",t:["state","city","dec","mis","notes"]},
 {id:"eco",n:"الاقتصاد",ic:"chart",d:"المال والإنتاج والاستثمار والمشاريع",t:["eco","bud","bank","bourse","biz","ind","infra","mega","tour","store","shop","rsv","rsc"]},
 {id:"def",n:"الدفاع",ic:"shield",d:"الجيش والأمن الوطني والاستخبارات",t:["army","secx","intel"]},
 {id:"world",n:"العالم",ic:"globe",d:"الخريطة والعلاقات الدولية والترتيب",t:["map","dip","org","ev","rank","season"]},
 {id:"gov",n:"الحكومة",ic:"gov",d:"الوزراء والبرلمان والتوجه والمجتمع",t:["cab","pres","parl","pol","media","cal","sport","set"]}
];
var NM={state:["🏛️","لوحة الدولة","الوضع العام وأهم المؤشرات"],city:["🏙️","المدينة والمباني","البناء والترقيات وطابور البناء"],dec:["🗳️","القرارات الرئاسية","قرارات بانتظار اعتمادك"],mis:["📜","المهام","اليومية والأسبوعية والشهرية"],notes:["🔔","الإشعارات","كل ما حدث في دولتك"],
 eco:["💰","الاقتصاد","الدخل والإنتاج والضرائب"],bud:["📊","الميزانية","الإيرادات والمصروفات"],bank:["🏦","البنك المركزي","الفائدة والقروض والمالية"],bourse:["📈","البورصة","الأسهم والتداول"],biz:["💼","الأعمال والاستثمار","الشركات والاستثمارات"],ind:["🏭","الصناعة","المصانع وسلاسل الإنتاج"],infra:["🏗️","البنية التحتية","الطرق والطاقة والمرافق"],mega:["🏛️","المشاريع الوطنية","مشاريع كبرى طويلة المدى"],tour:["✈️","السياحة","المعالم والإيرادات السياحية"],store:["🛒","متجر الدولة","مشتريات الدولة"],shop:["⚖️","سوق الموارد","بيع وشراء الموارد"],rsv:["⭐","الاحتياطيات","الاحتياطي والتصنيف الائتماني"],rsc:["🔬","الأبحاث","تطوير التقنيات"],
 army:["🪖","الجيش","الوحدات والتدريب والقوة"],secx:["🛡️","الأمن الوطني","الاستقرار والأمن الداخلي"],intel:["🕵️","الاستخبارات","العمليات والمعلومات"],
 map:["🌍","الخريطة","الأقاليم والدول"],dip:["🤝","الدبلوماسية","العلاقات والاتفاقيات"],org:["🌐","المنظمات الدولية","العضوية والتصويت"],ev:["🚨","الأحداث العالمية","أحداث تؤثر على دولتك"],rank:["🏆","الترتيب العالمي","موقعك بين الدول"],season:["🎖️","الموسم والأوسمة","تقدمك في الموسم"],
 cab:["👔","مجلس الوزراء","الوزراء والكفاءة والولاء"],pres:["📊","مؤشرات الرئاسة","الرضا والاستقرار والشعبية"],parl:["🏛️","البرلمان والانتخابات","التشريعات والانتخابات"],pol:["🧭","التوجه السياسي","فلسفة إدارة الدولة"],media:["📺","الإعلام","الرأي العام والحملات"],cal:["📅","التقويم والفعاليات","المناسبات القادمة"],sport:["⚽","الرياضة والدوري","الأندية والبطولات"],set:["⚙️","الإعدادات","الحساب والمظهر واللغة"]};
var PRIMARY={state:"state",eco:"eco",def:"army",world:"map",gov:"cab"};

function secOf(t){if(!t)return SECS[0];if(t.indexOf("h_")===0)t=t.slice(2);for(var i=0;i<SECS.length;i++){if(SECS[i].id===t||SECS[i].t.indexOf(t)>=0)return SECS[i]}return null}
function S_(){try{return (typeof S!=="undefined"&&S)||{}}catch(e){return {}}}
function badge(t){try{var S=S_();if(t==="dec")return (S.dec||[]).length||0;if(t==="pres")return (typeof W.unrest==="function"&&W.unrest()>=60)?"!":0;if(t==="notes"){var e=D.getElementById("bn");return e&&e.style.display!=="none"?(e.textContent||"!"):0}}catch(e){}return 0}
function secBadge(s){var n=0;s.t.forEach(function(t){var b=badge(t);if(b)n+=(b==="!"?1:+b||0)});return n}
function go(t){return "S.tab='"+t+"';nav();view()"}
function isDesk(){return W.matchMedia&&W.matchMedia("(min-width:1024px)").matches}

/* ---- bottom nav (mobile/tablet) + sidebar (desktop) ---- */
function renderNav(){
 var S=S_(),cur=secOf(S.tab),nv=D.getElementById("nav");
 if(nv)nv.innerHTML=SECS.map(function(s){var on=cur&&cur.id===s.id,b=secBadge(s),dest=s.id==="state"?"state":"h_"+s.id;
  return '<button class="'+(on?"on":"")+'" data-sec="'+s.id+'" aria-label="'+s.n+'"'+(on?' aria-current="page"':"")+' onclick="'+go(dest)+'">'+ic(s.ic)+"<span>"+s.n+"</span>"+(b?'<em class="ux-bd">'+b+"</em>":"")+"</button>"}).join("");
 var sd=D.getElementById("side");if(!sd)return;
 sd.innerHTML='<div class="ux-brand"><b>EMPIRE</b><span>X</span></div>'+SECS.map(function(s){var on=cur&&cur.id===s.id,b=secBadge(s);
  return '<button class="ux-sec'+(on?" on":"")+'" data-sec="'+s.id+'" title="'+s.n+'" onclick="'+go(PRIMARY[s.id])+'">'+ic(s.ic)+"<span>"+s.n+"</span>"+(b&&!on?'<em class="ux-bd">'+b+"</em>":"")+"</button>"+
  (on?'<div class="ux-subs">'+s.t.map(function(t){var bb=badge(t);return '<button class="'+(S.tab===t?"on":"")+'" onclick="'+go(t)+'">'+NM[t][1]+(bb?"<i>"+bb+"</i>":"")+"</button>"}).join("")+"</div>":"")}).join("")+
  '<div class="ux-foot"><button class="ux-sec" onclick="EXI18N.set(EXI18N.lang()===\'en\'?\'ar\':\'en\')" title="Language">'+ic("globe")+"<span>"+(W.EXI18N&&EXI18N.lang()==="en"?"العربية":"English")+'</span></button><button class="ux-sec" onclick="UX.mode()" title="الوضع الفاتح/الداكن">'+ic(UI.mode==="light"?"moon":"sun")+"<span>"+(UI.mode==="light"?"الوضع الداكن":"الوضع الفاتح")+'</span></button><button class="ux-sec" onclick="UX.side()" title="طي القائمة" aria-label="طي القائمة">'+ic("side",UI.side==="c"?"flip":"")+"<span>"+(UI.side==="c"?"توسيع القائمة":"طي القائمة")+"</span></button></div>";
}

/* ---- hubs ---- */
function tiles(s){var S=S_();return '<div class="ux-tiles">'+s.t.map(function(t){var n=NM[t],b=badge(t);return '<button class="ux-tile" onclick="'+go(t)+'"><span class="e" aria-hidden="true">'+n[0]+"</span><b>"+n[1]+"</b><small>"+n[2]+"</small>"+(b?"<i>"+b+"</i>":"")+"</button>"}).join("")+"</div>"}
function hub(id){var s=secOf(id)||SECS[0];return '<div class="ux-hub"><h2>'+s.n+"</h2><p>"+s.d+"</p>"+tiles(s)+"</div>"}
function allHub(){return '<div class="ux-hub">'+SECS.map(function(s){return "<h2>"+s.n+"</h2><p>"+s.d+"</p>"+tiles(s)}).join("")+"</div>"}

function subnav(t){var s=secOf(t);if(!s||!NM[t])return "";
 return '<div class="ux-sub"><div class="ux-crumb">'+(t===PRIMARY[s.id]?"":'<button onclick="'+go(s.id==="state"?"state":"h_"+s.id)+'">'+s.n+"</button><span aria-hidden=\"true\">‹</span>")+"<b>"+NM[t][1]+'</b></div><div class="ux-chips" role="tablist">'+s.t.map(function(x){var b=badge(x);return '<button role="tab" aria-selected="'+(x===t)+'" class="ux-chip'+(x===t?" on":"")+'" onclick="'+go(x)+'">'+NM[x][1]+(b?"<i>"+b+"</i>":"")+"</button>"}).join("")+"</div></div>"}

/* ---- wire into the game ---- */
function install(){
 var app=D.getElementById("app");if(!app||D.getElementById("side"))return false;
 var sd=D.createElement("aside");sd.id="side";sd.setAttribute("aria-label","الأقسام");app.insertBefore(sd,app.firstChild);
 D.getElementById("nav").setAttribute("aria-label","الأقسام الرئيسية");
 try{if(typeof THEMES!=="undefined"&&THEMES[0]&&THEMES[0].id==="navy"){THEMES[0].v={"--bg":"#0B1220","--card":"#121E35","--line":"#1E2C47"};typeof applyTheme==="function"&&applyTheme()}}catch(e){}
 var v0=W.view;
 W.view=function(){
  var S=S_(),m=D.getElementById("main");
  if(m&&S.tab&&S.tab.indexOf("h_")===0){m.innerHTML='<div class="mv" data-tab="h">'+hub(S.tab.slice(2))+"</div>";m.scrollTop=0;return}
  var r=v0.apply(this,arguments);
  try{if(!m)return r;var y=m.scrollTop,f=m.firstElementChild;
   if(f&&f.tagName==="BUTTON"&&/S\.tab='more'/.test(f.getAttribute("onclick")||""))f.remove();
   var w=D.createElement("div");w.className="mv";w.setAttribute("data-tab",S.tab==="more"?"h":S.tab);
   while(m.firstChild)w.appendChild(m.firstChild);m.appendChild(w);
   if(S.tab!=="more")w.insertAdjacentHTML("afterbegin",subnav(S.tab));
   m.scrollTop=y}catch(e){}
  return r};
 W.vMore=function(){return allHub()};
 W.nav=function(){try{renderNav()}catch(e){}};
 var vs0=W.vSet;if(typeof vs0==="function")W.vSet=function(){return modeCard()+vs0.apply(this,arguments)};
 D.addEventListener("keydown",function(e){if(e.key==="Escape"){var md=D.getElementById("mod");if(md&&md.innerHTML){try{W.closeM()}catch(x){}}}});
 W.matchMedia&&W.matchMedia("(min-width:1024px)").addEventListener("change",function(){try{renderNav()}catch(e){}});
 return true}

function modeCard(){var m=UI.mode||"dark";function b(k,t){return '<button class="b" style="flex:1;'+(m===k?"":"background:var(--ds-s2);color:var(--tx)")+'" onclick="UX.mode(\''+k+'\')">'+t+"</button>"}
 var en=W.EXI18N&&EXI18N.lang()==="en";function l(k,t){return '<button class="b" style="flex:1;'+((en?"en":"ar")===k?"":"background:var(--ds-s2);color:var(--tx)")+'" onclick="EXI18N.set(\''+k+'\')">'+t+"</button>"}
 return '<div class="card"><b>🎨 المظهر</b><div style="display:flex;gap:8px;margin-top:8px">'+b("dark","داكن")+b("light","فاتح")+b("auto","حسب الجهاز")+'</div><b style="display:block;margin-top:12px">🌐 Language</b><div style="display:flex;gap:8px;margin-top:8px">'+l("ar","العربية")+l("en","English")+"</div></div>"}
function applyMode(){var m=UI.mode||"dark";if(m==="auto")m=(W.matchMedia&&W.matchMedia("(prefers-color-scheme: light)").matches)?"light":"dark";D.documentElement.setAttribute("data-mode",m);var mc=D.querySelector('meta[name=theme-color]');if(mc)mc.setAttribute("content",m==="light"?"#F3F1EC":"#0B1220")}
function applySide(){if(UI.side==="c")D.documentElement.setAttribute("data-side","c");else D.documentElement.removeAttribute("data-side")}

var TQ=[],OUT=[],SESS=(Math.random().toString(36).slice(2,10)+Date.now().toString(36)).slice(0,20),DIS=false,FAILS=0,lastTab=null,lastErr=0;
/* Player-experience analytics (0021): events are queued and sent in small batches via window.__uxSend (set by the cloud layer).
   No personal data: fixed event names + tiny props. Sending stops for the session if the server does not know the function (e.g. Production before 0021). */
function device(){var w=W.innerWidth||0;return w<700?"mobile":w<1100?"tablet":"desktop"}
function flush(){if(DIS||!OUT.length||typeof W.__uxSend!=="function"||(W.navigator&&W.navigator.onLine===false))return;
 var rows=OUT.splice(0,50),srv=null;try{srv=W.__cloud&&W.__cloud.server||null}catch(e){}
 var meta={lang:(W.EXI18N&&EXI18N.lang())||"ar",device:device(),server:srv};
 try{var pr=W.__uxSend(rows,SESS,meta);if(pr&&pr.then)pr.then(function(r){if(r&&r.error){var m=String(r.error.message||"")+String(r.error.code||"");if(/PGRST202|42883|404|not find|does not exist/i.test(m)){DIS=true;OUT.length=0}else{FAILS++;if(FAILS<4)OUT=rows.concat(OUT).slice(0,100)}}else FAILS=0},function(){FAILS++;if(FAILS<4)OUT=rows.concat(OUT).slice(0,100)})}catch(e){}}
function track(n,p){var tab=(S_().tab||"");var ev={n:n,p:p||{},t:Date.now(),tab:tab};TQ.push(ev);if(TQ.length>200)TQ.shift();if(!DIS){OUT.push(ev);if(OUT.length>100)OUT.shift();if(OUT.length>=20)flush()}}
setInterval(function(){try{var t=S_().tab||"";if(lastTab!==null&&t&&t!==lastTab)track("screen_view",{tab:t});if(t)lastTab=t}catch(e){}flush()},4000);
W.addEventListener("pagehide",flush);D.addEventListener("visibilitychange",function(){if(D.hidden)flush()});
W.addEventListener("error",function(){var n=Date.now();if(n-lastErr>30000){lastErr=n;track("error_seen",{})}});
W.UX={secs:SECS,track:track,_tq:TQ,_out:OUT,_flush:flush,sess:function(){return SESS},names:NM,secOf:secOf,
 mode:function(k){UI.mode=k||(D.documentElement.getAttribute("data-mode")==="light"?"dark":"light");saveUI();applyMode();try{renderNav();if(S_().tab==="set")W.view()}catch(e){}},
 side:function(){UI.side=UI.side==="c"?"":"c";saveUI();applySide();renderNav()}};

applyMode();applySide();
/* The cloud build keeps the game script inert (type=text/plain) until the player joins, so wait for it. */
function ready(){try{return typeof S!=="undefined"&&S&&typeof W.view==="function"&&typeof W.nav==="function"}catch(e){return false}}
function boot(){if(!ready())return false;if(install()){try{W.nav();W.view()}catch(e){}}return true}
var started=false;function boot2(){var r=boot();if(r&&!started){started=true;track("session_start",{})}return r}
if(!boot2()){var bt=setInterval(function(){if(boot2())clearInterval(bt)},60)}
})();
