/* EMPIRE X — runtime i18n (Phase 2.2 / D). Arabic stays the source; English is applied to rendered
   text (text nodes + placeholder/title/aria-label) from window.EX_I18N_EN. Numbers are kept in order.
   Missing strings stay Arabic and are recorded in window.__i18nMiss (coverage tooling). */
(function(){
"use strict";
var W=window,D=document;
var UI=(function(){try{return JSON.parse(localStorage.getItem("ex_ui")||"{}")||{}}catch(e){return {}}})();
var DICT=W.EX_I18N_EN||{};
var AR=/[؀-ۿ][؀-ۿ\s،؛؟ً-ْ\-:0-9%+.()\/«»!]*[؀-ۿ]|[؀-ۿ]/g;
var NUM=/[0-9٠-٩]+(?:[.,][0-9]+)?/g;
W.__i18nMiss=W.__i18nMiss||{};
function lang(){return UI.lang==="en"?"en":"ar"}
function fill(tpl,nums){var i=0;return tpl.replace(/#/g,function(){return nums[i++]!=null?nums[i-1]:"#"})}
function lookup(seg){var t=seg.replace(/\s+/g," ").trim();if(!t)return seg;var nums=t.match(NUM)||[],k=t.replace(NUM,"#");
 if(DICT[k]!=null){if(/[\u0600-\u06FF]/.test(DICT[k]))return seg;return fill(DICT[k],nums)}
 // fall back: split on separators and translate each part
 var parts=t.split(/(\s*[:،؛·—()«»]\s*|\s+-\s+)/);if(parts.length>1){var any=false,out=parts.map(function(p){if(/^\s*[:،؛·—()«»]\s*$|^\s+-\s+$/.test(p))return p.replace("،",",").replace("؛",";");var n=p.match(NUM)||[],kk=p.trim().replace(NUM,"#");if(kk&&DICT[kk]!=null){any=true;return fill(DICT[kk],n)}if(kk&&/[؀-ۿ]/.test(kk))W.__i18nMiss[kk]=(W.__i18nMiss[kk]||0)+1;return p});if(any)return out.join("")}
 // fall back 2: greedy longest phrase match over words; accepted only when EVERY word is covered (no mixed Arabic/English text)
 var w=k.split(" "),res=[],i=0,ok=w.length>1;
 while(ok&&i<w.length){var hit=false;for(var L=Math.min(8,w.length-i);L>=1;L--){var ph=w.slice(i,i+L).join(" ");if(DICT[ph]!=null&&!/[\u0600-\u06FF]/.test(DICT[ph])){res.push(DICT[ph]);i+=L;hit=true;break}}if(!hit)ok=false}
 if(ok)return fill(res.join(" "),nums);
 if(/[؀-ۿ]/.test(k))W.__i18nMiss[k]=(W.__i18nMiss[k]||0)+1;return seg}
function tr(s){return String(s).replace(AR,function(m){return lookup(m)})}
function walk(root){if(!root)return;var tw=D.createTreeWalker(root,NodeFilter.SHOW_TEXT,null),n,L=[];while((n=tw.nextNode()))if(/[؀-ۿ]/.test(n.nodeValue)&&!(n.parentNode&&/^(SCRIPT|STYLE|TEXTAREA)$/.test(n.parentNode.nodeName)))L.push(n);
 L.forEach(function(x){var v=tr(x.nodeValue);if(v!==x.nodeValue)x.nodeValue=v});
 if(root.querySelectorAll)[].forEach.call(root.querySelectorAll("[placeholder],[title],[aria-label]"),function(e){["placeholder","title","aria-label"].forEach(function(a){var v=e.getAttribute(a);if(v&&/[؀-ۿ]/.test(v)){var t=tr(v);if(t!==v)e.setAttribute(a,t)}})})}
var pend=false,busy=false;
function schedule(){if(pend||lang()!=="en")return;pend=true;(W.requestAnimationFrame||setTimeout)(function(){pend=false;busy=true;try{walk(D.body);D.title=tr(D.title)}finally{busy=false}})}
function apply(){var en=lang()==="en";D.documentElement.setAttribute("lang",en?"en":"ar");D.documentElement.setAttribute("dir",en?"ltr":"rtl");if(en){walk(D.body);D.title=tr(D.title)}}
new MutationObserver(function(){if(!busy)schedule()}).observe(D.documentElement,{subtree:true,childList:true,characterData:true});
W.EXI18N={lang:lang,t:tr,set:function(l){UI=(function(){try{return JSON.parse(localStorage.getItem("ex_ui")||"{}")||{}}catch(e){return {}}})();UI.lang=l==="en"?"en":"ar";try{localStorage.setItem("ex_ui",JSON.stringify(UI))}catch(e){}try{W.UX&&UX.track&&UX.track("lang_change",{to:UI.lang});UX._flush&&UX._flush()}catch(e){}if(UI.lang==="ar"){location.reload();return}apply();try{W.nav&&W.nav();W.view&&W.view()}catch(e){}},
 coverage:function(){var m=W.__i18nMiss;return Object.keys(m).sort(function(a,b){return m[b]-m[a]})},reset:function(){W.__i18nMiss={}}};
apply();
})();
