/* EMPIRE X 2.0 — طبقة الاتصال بالخادم. لا منطق لعبة هنا: كل العمليات RPC على Supabase (Staging). */
(function(){
var C=window.GAME_CONFIG||{},URL_=(C.SUPABASE_URL||'').replace(/\/$/,''),KEY=C.SUPABASE_ANON_KEY||'',SK='exv2.session';
var A={ready:!!(URL_&&KEY),url:URL_,session:null,online:true,onOnline:null,onAuthLost:null};
function load(){try{A.session=JSON.parse(localStorage.getItem(SK)||'null')}catch(e){A.session=null}}
function save(s){A.session=s;try{s?localStorage.setItem(SK,JSON.stringify(s)):localStorage.removeItem(SK)}catch(e){}}
function norm(j){if(!j||!j.access_token)return null;return{access_token:j.access_token,refresh_token:j.refresh_token,exp:Date.now()+(j.expires_in||3600)*1000-30000,user:j.user}}
function setOnline(v){if(A.online!==v){A.online=v;A.onOnline&&A.onOnline(v)}}
async function raw(path,opt,tok){
 var h={apikey:KEY,'Content-Type':'application/json'};if(tok)h.Authorization='Bearer '+tok;
 var r;try{r=await fetch(URL_+path,Object.assign({headers:h},opt))}catch(e){setOnline(false);var er=new Error('NETWORK');er.net=true;throw er}
 setOnline(true);var t=await r.text(),j=null;try{j=t?JSON.parse(t):null}catch(e){}
 if(!r.ok){var er2=new Error((j&&(j.message||j.msg||j.error_description||j.error))||('HTTP '+r.status));er2.status=r.status;er2.code=(j&&(j.code||j.error_code))||'';throw er2}
 return j}
async function refresh(){if(!A.session||!A.session.refresh_token)throw new Error('NO_SESSION');
 var j=await raw('/auth/v1/token?grant_type=refresh_token',{method:'POST',body:JSON.stringify({refresh_token:A.session.refresh_token})});var s=norm(j);if(!s)throw new Error('NO_SESSION');save(s);return s}
async function token(){if(!A.session)throw new Error('NO_SESSION');if(Date.now()>A.session.exp){try{await refresh()}catch(e){if(e.net)throw e;save(null);A.onAuthLost&&A.onAuthLost();throw e}}return A.session.access_token}
async function authed(path,opt){var tk=await token();try{return await raw(path,opt,tk)}catch(e){if(e.status===401){try{tk=(await refresh()).access_token}catch(x){if(x.net)throw x;save(null);A.onAuthLost&&A.onAuthLost();throw e}return raw(path,opt,tk)}throw e}}
A.init=load;A.uid=function(){var s=A.session;if(!s)return null;if(s.user&&s.user.id)return s.user.id;try{return JSON.parse(atob(s.access_token.split('.')[1].replace(/-/g,'+').replace(/_/g,'/'))).sub}catch(e){return null}};
A.signup=async function(email,password){var j=await raw('/auth/v1/signup',{method:'POST',body:JSON.stringify({email:email,password:password})});var s=norm(j);if(s){save(s);return{ok:true}}var u=j&&(j.user||j);if(u&&Array.isArray(u.identities)&&!u.identities.length)return{ok:false,exists:true};return{ok:false,confirm:true}};
A.recover=function(email){return raw('/auth/v1/recover?redirect_to='+encodeURIComponent(location.origin+location.pathname),{method:'POST',body:JSON.stringify({email:email})})};
A.providers=async function(){try{var ac=new AbortController(),tm=setTimeout(function(){ac.abort()},4000);var r=await fetch(URL_+'/auth/v1/settings',{headers:{apikey:KEY},signal:ac.signal});clearTimeout(tm);var j=await r.json();return{google:!!(j&&j.external&&j.external.google)}}catch(e){return{google:false}}};
A.google=function(){try{sessionStorage.setItem('exv2.oauth','google')}catch(e){}location.href=URL_+'/auth/v1/authorize?provider=google&redirect_to='+encodeURIComponent(location.origin+location.pathname)};
A.fromHash=function(){var qs=new URLSearchParams(location.search);if(qs.get('error')||qs.get('error_description')){var qe=(qs.get('error_description')||qs.get('error')||'').replace(/\+/g,' '),qc=qs.get('error_code')||qs.get('error')||'';history.replaceState(null,'',location.pathname);return'error:'+qc+':'+qe}var h=location.hash.replace(/^#/,''),p=new URLSearchParams(h);if(p.get('access_token')){var s={access_token:p.get('access_token'),refresh_token:p.get('refresh_token'),exp:Date.now()+(+p.get('expires_in')||3600)*1000-30000,user:null};save(s);try{sessionStorage.removeItem('exv2.oauth')}catch(e){}history.replaceState(null,'',location.pathname);return p.get('type')||'login'}var e=p.get('error_description');if(e){history.replaceState(null,'',location.pathname);return'error:'+(p.get('error_code')||p.get('error')||'')+':'+e.replace(/\+/g,' ')}return null};
A.setPassword=function(pw){return authed('/auth/v1/user',{method:'PUT',body:JSON.stringify({password:pw})})};
A.login=async function(email,password){var j=await raw('/auth/v1/token?grant_type=password',{method:'POST',body:JSON.stringify({email:email,password:password})});var s=norm(j);if(!s)throw new Error('LOGIN_FAILED');save(s);return s};
A.logout=function(){save(null)};
A.rpc=function(fn,args){return authed('/rest/v1/rpc/'+fn,{method:'POST',body:JSON.stringify(args||{})})};
A.select=function(q){return authed('/rest/v1/'+q,{method:'GET'})};

A.idem=function(){var a=new Uint8Array(12);(crypto.getRandomValues?crypto.getRandomValues(a):a.forEach(function(_,i){a[i]=Math.random()*256}));return Array.prototype.map.call(a,function(x){return('0'+x.toString(16)).slice(-2)}).join('')};
window.API=A;
})();
