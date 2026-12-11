/* EMPIRE X — Admin Control Center (core). لا بيانات وهمية: كل ما يُعرض من دوال الخادم. كل النصوص القادمة من القاعدة تُدرج عبر textContent. */
// نطاق الإدارة لا يستخدم Service Worker اللعبة: إزالة أي تسجيل قديم (من زيارة سابقة خاطئة لجذر النطاق) حتى لا تُخدم ملفات مخزّنة
try{if(/^admin\./.test(location.hostname)&&navigator.serviceWorker&&navigator.serviceWorker.getRegistrations)navigator.serviceWorker.getRegistrations().then(function(rs){rs.forEach(function(r){r.unregister()})}).catch(function(){})}catch(e){}
(function(){'use strict';
var C=window.GAME_CONFIG||{},A=window.EXA={};
var LS={g:function(k){try{return localStorage.getItem(k)}catch(e){return null}},s:function(k,v){try{localStorage.setItem(k,v)}catch(e){}}};
// ===== اللغة
var T={ar:{title:'مركز التحكم',login:'تسجيل الدخول',email:'البريد الإلكتروني',password:'كلمة المرور',signin:'دخول',google:'الدخول عبر Google',logout:'تسجيل الخروج',loading:'جارٍ التحميل…',empty:'لا توجد بيانات',retry:'إعادة المحاولة',
 save:'حفظ',cancel:'إلغاء',close:'إغلاق',confirm:'تأكيد',reason:'السبب (إلزامي)',search:'بحث عن لاعب (اسم، معرّف، بريد)…',na:'غير متوفر',create:'إنشاء',edit:'تعديل',preview:'معاينة',export:'تصدير',csv:'CSV',excel:'Excel',pdf:'PDF/طباعة',
 dashboard:'لوحة المؤشرات',players:'اللاعبون',servers:'السيرفرات',countries:'الدول',events:'الأحداث الحية',missions:'المهام',rewards:'الجوائز والأكواد',economy:'الاقتصاد والبورصة',store:'المتجر والمالية',notify:'الإشعارات',support:'الدعم الفني',analytics:'التحليلات',game:'حالة اللعبة',team:'الفريق والصلاحيات',audit:'سجل التدقيق',errors:'سجل الأخطاء',
 g_ops:'التشغيل',g_content:'المحتوى',g_biz:'الأعمال',g_sys:'النظام',mfa_title:'التحقق بخطوتين (MFA)',mfa_enroll:'امسح الرمز بتطبيق المصادقة (Google Authenticator / Authy) ثم أدخل الرمز المكوّن من 6 أرقام',mfa_code:'رمز التحقق',mfa_verify:'تحقق',
 not_admin:'هذا الحساب ليس من فريق الإدارة.',suspended:'صلاحيات هذا الحساب موقوفة.',typed:'اكتب الكلمة التالية للتأكيد:',days:'يوم',vs_prev:'مقارنة بالفترة السابقة',staging:'🧪 STAGING — بيئة اختبار منفصلة',
 lang:'English',theme:'الوضع',idle:'انتهت الجلسة لعدم النشاط',done:'تم ✅',status:'الحالة',actions:'إجراءات',details:'التفاصيل',all:'الكل',yes:'نعم',no:'لا'},
 en:{title:'Control Center',login:'Sign in',email:'Email',password:'Password',signin:'Sign in',google:'Sign in with Google',logout:'Sign out',loading:'Loading…',empty:'No data',retry:'Retry',
 save:'Save',cancel:'Cancel',close:'Close',confirm:'Confirm',reason:'Reason (required)',search:'Search player (name, ID, email)…',na:'Not available',create:'Create',edit:'Edit',preview:'Preview',export:'Export',csv:'CSV',excel:'Excel',pdf:'PDF/Print',
 dashboard:'Dashboard',players:'Players',servers:'Servers',countries:'Countries',events:'Live Events',missions:'Missions',rewards:'Rewards & Codes',economy:'Economy & Market',store:'Store & Finance',notify:'Notifications',support:'Support',analytics:'Analytics',game:'Game State',team:'Team & Roles',audit:'Audit Log',errors:'Error log',
 g_ops:'Operations',g_content:'Content',g_biz:'Business',g_sys:'System',mfa_title:'Two-step verification (MFA)',mfa_enroll:'Scan with your authenticator app, then enter the 6-digit code',mfa_code:'Verification code',mfa_verify:'Verify',
 not_admin:'This account is not on the admin team.',suspended:'This admin account is suspended.',typed:'Type this word to confirm:',days:'days',vs_prev:'vs previous period',staging:'🧪 STAGING — isolated test environment',
 lang:'العربية',theme:'Theme',idle:'Session ended after inactivity',done:'Done ✅',status:'Status',actions:'Actions',details:'Details',all:'All',yes:'Yes',no:'No'}};
var lang=LS.g('exa_lang')==='en'?'en':'ar';A.lang=function(){return lang};
A.T=T;var t=A.t=function(k){return (T[lang]&&T[lang][k])||T.ar[k]||k};
var ERR={AUTH_REQUIRED:['سجّل الدخول أولًا','Sign in first'],ADMIN_ONLY:['ليست لديك صلاحية إدارية','Admin access required'],MFA_REQUIRED:['يتطلب التحقق بخطوتين','MFA required'],FORBIDDEN:['لا تملك صلاحية هذا الإجراء','You do not have permission for this action'],
 ESCALATION:['لا يمكن منح صلاحية مساوية أو أعلى من صلاحيتك','Cannot grant equal or higher privileges'],SELF_CHANGE:['لا يمكنك تعديل صلاحياتك بنفسك','You cannot change your own access'],SELF_ACTION:['لا يمكن تنفيذ الإجراء على حسابك','Not allowed on your own account'],
 REASON_REQUIRED:['السبب إلزامي (3 أحرف على الأقل)','Reason is required'],RATE_LIMIT:['محاولات كثيرة — انتظر قليلًا','Too many requests — wait a moment'],OUT_OF_RANGE:['القيمة خارج الحدود الآمنة','Value out of safe range'],
 BAD_CAPACITY:['السعة بين 1 و175','Capacity must be 1–175'],CAPACITY_BELOW_PLAYERS:['لا يمكن خفض السعة تحت عدد اللاعبين','Below current player count'],NOT_JOINED:['اللاعب غير منضم لهذا السيرفر','Player not on this server'],NO_STATE:['لا يوجد تقدم محفوظ لهذا اللاعب','Player has no saved progress'],
 ALREADY_CLAIMED:['تم الاستلام مسبقًا','Already claimed'],NOT_APPROVED:['الحملة غير معتمدة','Campaign not approved'],SECOND_APPROVER_REQUIRED:['يجب أن يعتمدها مسؤول آخر','Needs a second approver'],LOCKED_WHILE_ACTIVE:['لا يمكن تعديل آثار حدث نشط','Cannot change effects of an active event'],
 LOCKED_AFTER_APPROVAL:['لا تعديل بعد الاعتماد','Locked after approval'],REQUIRES_SEPARATE_APPROVAL:['يتطلب موافقة مستقلة خارج اللوحة','Requires separate approval'],MARKETING_LIMIT:['تجاوز حد الإشعارات التسويقية الأسبوعي','Weekly marketing limit reached'],
 PLAYER_NOTIFY_LIMIT:['تجاوز حد الإشعارات اليومية لهذا اللاعب','Daily limit for this player reached'],BAD_INVITE:['دعوة غير صالحة أو منتهية','Invalid or expired invite'],INVITE_EMAIL_MISMATCH:['الدعوة مرسلة لبريد آخر','Invite is for another email'],
 CODE_EXISTS:['الكود مستخدم','Code already exists'],BAD_DATE:['تاريخ غير صالح','Invalid date'],BAD_TEXT:['النص قصير أو طويل جدًا','Text length invalid'],BAD_VALUE:['قيمة غير صالحة','Invalid value'],NOT_FOUND:['غير موجود','Not found'],ARCHIVED:['مؤرشف','Archived']};
var emsg=A.emsg=function(e){var m=String((e&&e.message)||e||'');var k=Object.keys(ERR).filter(function(c){return m.indexOf(c)>=0})[0];if(k)return ERR[k][lang==='en'?1:0]+(m.indexOf(':')>0&&/^(FORBIDDEN|BAD_|AMOUNT|UNKNOWN)/.test(m)?' ('+m.split(':').slice(1).join(':')+')':'');
 if(/failed to fetch|network/i.test(m))return lang==='en'?'Network error':'تعذّر الاتصال بالخادم';var c=m.match(/^[A-Z][A-Z0-9_]{2,}(:[^ ]*)?(?=\s|$)/);return c?c[0]:(lang==='en'?'Unexpected error':'خطأ غير متوقع')};
// ===== DOM آمن
var el=A.el=function(tag,attrs){var e=document.createElement(tag);attrs=attrs||{};for(var k in attrs){var v=attrs[k];if(v==null||v===false)continue;
  if(k==='class')e.className=v;else if(k==='text')e.textContent=v;else if(k.slice(0,2)==='on'&&typeof v==='function')e.addEventListener(k.slice(2),v);else if(k==='style')e.setAttribute('style',v);else if(k==='html')e.innerHTML=v;else e.setAttribute(k,v===true?'':v)}
 for(var i=2;i<arguments.length;i++)add(e,arguments[i]);return e};
function add(e,c){if(c==null||c===false)return;if(Array.isArray(c))return c.forEach(function(x){add(e,x)});e.appendChild(typeof c==='object'?c:document.createTextNode(String(c)))}
A.clear=function(e){while(e.firstChild)e.removeChild(e.firstChild);return e};
var ISO=function(x){return '⁦'+x+'⁩'};
var fmt=A.fmt=function(n,d){if(n==null||n==='')return '—';var x=Number(n);if(!isFinite(x))return String(n);return x.toLocaleString('en-US',{maximumFractionDigits:d==null?1:d})};
var p2=function(n){return (n<10?'0':'')+n};
var SA_TZ='Asia/Riyadh',saFmt=null;try{saFmt=new Intl.DateTimeFormat('en-GB',{timeZone:SA_TZ,year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hour12:false})}catch(e){}
function saParts(d){var o={};if(saFmt){saFmt.formatToParts(d).forEach(function(p){o[p.type]=p.value});if(o.hour==='24')o.hour='00'}else{var x=new Date(d.getTime()+3*3600000);o={year:x.getUTCFullYear(),month:p2(x.getUTCMonth()+1),day:p2(x.getUTCDate()),hour:p2(x.getUTCHours()),minute:p2(x.getUTCMinutes()),second:p2(x.getUTCSeconds())}}return o}
// كل الأوقات تُعرض بتوقيت السعودية (UTC+3) بغض النظر عن جهاز المسؤول
A.dt=function(s){if(!s)return '—';var d=new Date(s);if(isNaN(d))return String(s);var o=saParts(d);return ISO(o.year+'/'+o.month+'/'+o.day+' '+o.hour+':'+o.minute)};
A.day=function(s){if(!s)return '—';if(/^\d{4}-\d{2}-\d{2}$/.test(String(s)))return ISO(String(s).replace(/-/g,'/'));var d=new Date(s);if(isNaN(d))return String(s);var o=saParts(d);return ISO(o.year+'/'+o.month+'/'+o.day)};
A.clock=function(s){var d=s?new Date(s):new Date();if(isNaN(d))return '—';var o=saParts(d);return ISO(o.hour+':'+o.minute+':'+o.second)};
A.ago=function(s){if(!s)return '—';var m=(Date.now()-new Date(s))/60000;if(isNaN(m))return '—';if(m<1)return lang==='en'?'now':'الآن';var u=m<60?[Math.round(m),'m','د']:m<1440?[Math.round(m/60),'h','س']:[Math.round(m/1440),'d','ي'];return lang==='en'?u[0]+u[1]+' ago':'منذ '+u[0]+' '+u[2]};
// ===== المصطلحات: لا رموز برمجية أمام المسؤول
var LBL={active:['نشط','Active'],banned:['محظور','Banned'],suspended:['موقوف','Suspended'],open:['مفتوح','Open'],closed:['مغلق','Closed'],maintenance:['صيانة','Maintenance'],scheduled:['مجدول','Scheduled'],
 draft:['مسودة','Draft'],published:['منشور','Published'],paused:['موقوف مؤقتًا','Paused'],ended:['منتهٍ','Ended'],archived:['مؤرشف','Archived'],approved:['معتمد','Approved'],sent:['أُرسل','Sent'],canceled:['ملغى','Canceled'],cancelled:['ملغى','Canceled'],
 expired:['منتهي الصلاحية','Expired'],pending:['قيد الانتظار','Pending'],resolved:['تم الحل','Resolved'],requested:['مطلوب','Requested'],rejected:['مرفوض','Rejected'],accepted:['مقبول','Accepted'],countered:['عرض مضاد','Countered'],
 actioned:['تم الإجراء','Actioned'],dismissed:['مرفوض','Dismissed'],paid:['مدفوع','Paid'],refunded:['مسترد','Refunded'],failed:['فشل','Failed'],queued:['في الطابور','Queued'],granted:['مسموح','Granted'],not_admin:['ليس مسؤولًا','Not admin'],mfa_required:['يتطلب MFA','MFA required'],
 low:['منخفضة','Low'],normal:['عادية','Normal'],high:['عالية','High'],urgent:['عاجلة','Urgent'],
 complaint:['شكوى','Complaint'],report:['بلاغ','Report'],bug:['خلل تقني','Bug'],account:['الحساب','Account'],purchase:['شراء','Purchase'],cheat:['غش','Cheating'],chat:['محادثة','Chat'],
 economic:['اقتصادي','Economic'],political:['سياسي','Political'],disaster:['كارثة','Disaster'],health:['صحي','Health'],sports:['رياضي','Sports'],tournament:['بطولة','Tournament'],national:['وطني','National'],science:['علمي','Science'],
 resources:['موارد','Resources'],energy:['طاقة','Energy'],trade:['تجارة','Trade'],seasonal:['موسمي','Seasonal'],admin:['إداري','Admin'],
 daily:['يومي','Daily'],weekly:['أسبوعي','Weekly'],monthly:['شهري','Monthly'],none:['بلا تكرار','None'],welcome:['ترحيبي','Welcome'],military:['عسكري','Military'],industrial:['صناعي','Industrial'],diplomatic:['دبلوماسي','Diplomatic'],
 group:['جماعي','Group'],server:['سيرفر','Server'],country:['دولة','Country'],player:['لاعب','Player'],all:['الجميع','All'],segment:['شريحة','Segment'],
 resource:['موارد','Resources'],stock:['سهم','Stock'],news:['خبر','News'],cosmetic:['تجميلي','Cosmetic'],badge:['شارة','Badge'],compensation:['تعويض','Compensation'],promo:['ترويجي','Promo'],
 diamonds:['ألماس','Diamonds'],bundle:['حزمة','Bundle'],offer:['عرض','Offer'],foreign:['أجنبي','Foreign'],
 system:['نظام','System'],update:['تحديث','Update'],event:['حدث','Event'],mission:['مهمة','Mission'],reward:['جائزة','Reward'],warning:['تحذير','Warning'],message:['رسالة','Message'],marketing:['تسويقي','Marketing'],
 manual:['يدوي','Manual'],auto:['تلقائي','Automatic'],code:['كود','Code'],gift:['هدية','Gift'],admin_adjust:['تعديل إداري','Admin adjustment'],admin_gift:['هدية إدارية','Admin gift'],
 stock_buy:['شراء أسهم','Stock buy'],stock_sell:['بيع أسهم','Stock sell'],res_sale:['بيع موارد','Resource sale'],invest:['استثمار','Investment'],aid:['مساعدة','Aid'],joint:['مشروع مشترك','Joint project'],
 mute:['كتم','Mute'],chat_ban:['منع المحادثة','Chat ban'],text:['نص','Text'],game:['اللعبة','Game'],
 gold:['الذهب','Gold'],food:['الغذاء','Food'],wood:['الأخشاب','Wood'],stone:['الحجر','Stone'],iron:['المعدات','Equipment'],oil:['النفط','Oil'],power:['الكهرباء','Power'],water:['المياه','Water'],fuel:['الوقود','Fuel'],meds:['الأدوية','Medicine'],rp:['الأبحاث','Research'],labor:['العمالة','Labor'],
 super_admin:['المالك','Super Admin'],general_manager:['المدير العام','General Manager'],operations_manager:['مدير التشغيل','Operations Manager'],content_manager:['مدير المحتوى','Content Manager'],finance_manager:['المدير المالي','Finance Manager'],
 marketing_manager:['مدير التسويق','Marketing Manager'],customer_support:['خدمة العملاء','Customer Support'],moderator:['المشرف','Moderator'],analyst:['المحلل','Analyst'],read_only:['مشاهدة فقط','Read Only']};
var ACT={player:['لاعب','Player'],team:['الفريق','Team'],event:['حدث','Event'],mission:['مهمة','Mission'],reward:['جائزة','Reward'],server:['سيرفر','Server'],notify:['إشعار','Notification'],economy:['اقتصاد','Economy'],store:['متجر','Store'],
 finance:['مالية','Finance'],support:['دعم','Support'],country:['دولة','Country'],game:['اللعبة','Game'],
 warn:['تحذير','warn'],ban:['حظر','ban'],unban:['رفع الحظر','unban'],suspend:['إيقاف','suspend'],message:['رسالة','message'],note:['ملاحظة','note'],gift:['هدية','gift'],adjust_balance:['تعديل رصيد','balance change'],chat_restrict:['تقييد المحادثة','chat restrict'],
 chat_lift:['رفع تقييد المحادثة','chat lift'],review_flag:['مراجعة اشتباه','flag review'],create:['إنشاء','create'],edit:['تعديل','edit'],state:['تغيير الحالة','state change'],code:['كود','code'],cancel:['إلغاء','cancel'],notify:['إشعار','notify'],
 setting:['إعداد','setting'],refund:['قرار استرداد','refund decision'],promo:['عرض','promo'],reply:['رد','reply'],flag:['علم','flag'],invite:['دعوة','invite'],accept_invite:['قبول دعوة','invite accepted'],revoke_invite:['سحب دعوة','invite revoked'],
 set_member:['تعديل عضو','member change'],override:['تخصيص صلاحية','permission override'],bootstrap_owner:['تفعيل المالك','owner bootstrap'],manage:['إدارة','manage'],view:['عرض','view'],save:['حفظ','save'],product:['منتج','product']};
var L2=function(d,k){var v=d[k];return v?v[lang==='en'?1:0]:null};
A.lbl=function(k){if(k==null||k==='')return '—';k=String(k);var v=L2(LBL,k);if(v)return v;if(/^[a-z_]+\.[a-z_]+$/.test(k)){var a=k.split('.');return (L2(ACT,a[1])||a[1].replace(/_/g,' '))+' · '+(L2(ACT,a[0])||a[0])}return k.replace(/_/g,' ')};
A.known=function(k){return typeof k==='string'&&!!LBL[k]};
A.maps={countries:{},servers:{}};
var STK={cars:['مصانع السيارات','Car factories'],planes:['مصانع الطائرات','Aircraft factories'],petro:['مصانع البتروكيماويات','Petrochemicals'],elec:['مصانع الإلكترونيات','Electronics'],food_p:['مصانع الأغذية','Food factories'],ships:['مصانع السفن','Shipyards'],pharma:['مصانع الأدوية','Pharmaceuticals'],defense:['مصانع الصناعات الدفاعية','Defense industries']};
A.cn=function(c){if(!c)return '—';c=String(c).toLowerCase();var x=A.maps.countries[c];return x?((x.flag?x.flag+' ':'')+(lang==='en'&&x.en?x.en:x.ar)):c.toUpperCase()};
A.stk=function(sym){if(!sym)return '—';var n=L2(STK,sym);if(n)return n;var x=A.maps.countries[sym];if(x)return (x.flag?x.flag+' ':'')+(lang==='en'&&x.en?x.en:x.ar)+(lang==='en'?' (foreign)':' (سهم أجنبي)');return sym};
A.srv=function(id,name){return name||A.maps.servers[id]||(id?String(id).slice(0,8):'—')};
// حزمة موارد بالكلمات: «الذهب 500 · ألماس 5»
A.bundle=function(b){if(b==null)return '—';if(typeof b!=='object')return String(b);var out=[];Object.keys(b).forEach(function(k){var v=b[k];if(k==='items'&&Array.isArray(v)){v.forEach(function(it){out.push(A.lbl(it.type)+(it.id?': '+it.id:''))});return}
  if(v&&typeof v==='object')out.push(A.lbl(k)+': '+A.bundle(v));else out.push(A.lbl(k)+' '+(typeof v==='number'?fmt(v):String(v)))});return out.length?out.join(' · '):'—'};
A.aud=function(a){if(!a||!a.type||a.type==='all')return lang==='en'?'All players':'جميع اللاعبين';var t=a.type,parts=[A.lbl(t)];
  if(a.server_id)parts.push(A.srv(a.server_id));if(a.country)parts.push(A.cn(a.country));if(Array.isArray(a.countries))parts.push(a.countries.map(A.cn).join('، '));if(Array.isArray(a.users))parts.push(a.users.length+(lang==='en'?' players':' لاعب'));
  if(a.level_min||a.level_max)parts.push((lang==='en'?'level ':'المستوى ')+(a.level_min||1)+'–'+(a.level_max||100));if(a.mission_id)parts.push(lang==='en'?'mission completers':'من أكمل مهمة');if(a.event_id)parts.push(lang==='en'?'event participants':'المشاركون في حدث');return parts.join(' · ')};
// قيمة عامة (سجل التدقيق والتفاصيل) بلا JSON خام
A.val=function(v){if(v==null)return '—';if(typeof v==='boolean')return v?t('yes'):t('no');if(typeof v==='number')return fmt(v,2);if(typeof v==='string')return A.known(v)?A.lbl(v):v;
  if(Array.isArray(v))return v.map(A.val).join('، ');return Object.keys(v).map(function(k){var x=v[k];return A.lbl(k)+': '+(k==='country'||k==='country_id'?A.cn(x):k==='sym'?A.stk(x):k==='bundle'||k==='reward'?A.bundle(x):A.val(x))}).join(' · ')};
A.pill=function(txt,kind){return el('span',{class:'pill '+(kind||''),text:A.known(txt)?A.lbl(txt):txt})};
A.na=function(){return el('span',{class:'na',text:t('na')})};
A.toast=function(m,kind){var x=el('div',{class:'toast '+(kind||''),role:'status',text:m});document.body.appendChild(x);setTimeout(function(){x.remove()},3800)};
A.loading=function(box){if(A._soft&&box.firstChild)return;A.clear(box).appendChild(el('div',{class:'state'},el('span',{class:'spin'}),' ',t('loading')))};
var BUILD=(document.currentScript&&(document.currentScript.src.match(/v=([\w.-]+)/)||[])[1])||'';
var CLIENT_ONLY=/^(REASON_REQUIRED)$/;
// تنقية الرسالة قبل حفظها: لا بريد ولا رموز ولا مفاتيح
A.scrub=function(m){return String(m||'').replace(/[\w.+-]+@[\w-]+\.[\w.-]+/g,'[email]').replace(/eyJ[\w-]+\.[\w-]+\.[\w-]*/g,'[token]').replace(/\b(sb_[a-z]+_[\w-]+|Bearer\s+\S+)/gi,'[key]').replace(/\b[A-Za-z0-9_\-]{32,}\b/g,'[redacted]').slice(0,300)};
A.report=function(e,ctx){if(e&&e.ref)return e.ref;var ref='EX-'+Date.now().toString(36).slice(-4).toUpperCase()+Math.random().toString(36).slice(2,6).toUpperCase();try{if(e&&typeof e==='object')e.ref=ref}catch(x){}
  var m=String((e&&e.message)||e||'');if(!CLIENT_ONLY.test(m)&&sb){try{sb.rpc('log_error',{p_msg:A.scrub(m),p_ctx:{src:'admin',ref:ref,rpc:(e&&e.rpc)||(ctx&&ctx.rpc)||'',code:String((e&&e.code)||''),page:(location.hash.split('?')[0]||'').slice(0,40),build:BUILD}}).then(function(){},function(){})}catch(x){}}return ref};
A.refEl=function(ref){return el('div',{class:'small muted ref'},(lang==='en'?'Reference: ':'رقم مرجعي: '),el('span',{class:'mono',text:ref}))};
A.error=function(box,e,retry){var ref=A.report(e);if(A._soft&&box.firstChild&&!box.querySelector(':scope > .state.err')){LV.lastErr=Date.now();paintBar();return}A.clear(box).appendChild(el('div',{class:'state err',role:'alert'},el('div',null,'⚠️ ',emsg(e)),A.refEl(ref),retry?el('button',{class:'btn s sm',style:'margin-top:8px',onclick:retry,text:t('retry')}):null))};
A.empty=function(txt){return el('div',{class:'state',text:txt||t('empty')})};
// ===== الخادم
var sb=null;A.sb=function(){return sb};
A.rpc=async function(name,args){var r;try{r=await sb.rpc(name,args||{})}catch(x){var ne=new Error(String((x&&x.message)||'network'));ne.rpc=name;throw ne}if(r.error){if(/ADMIN_ONLY|MFA_REQUIRED/.test(r.error.message||''))setTimeout(boot,50);var er=new Error(r.error.message||'ERROR');er.rpc=name;er.code=r.error.code||'';throw er}return r.data};
A.can=function(p){return !!(A.me&&A.me.perms&&A.me.perms.indexOf(p)>=0)};
// ===== نوافذ
A.modal=function(title,body,buttons){var bg=el('div',{class:'modal-bg',role:'dialog','aria-modal':'true'});var m=el('div',{class:'modal'},el('div',{class:'mh'},el('h3',{style:'margin:0',text:title}),el('span',{class:'sp'}),el('button',{class:'icon-btn','aria-label':t('close'),text:'✕',onclick:function(){bg.remove()}})),el('div',{class:'mb'},body),buttons?el('div',{class:'mf'},buttons):null);
 bg.appendChild(m);bg.addEventListener('click',function(e){if(e.target===bg)bg.remove()});document.body.appendChild(bg);return {close:function(){bg.remove()},el:m}};
// تأكيد إجراء حساس: سبب إلزامي + كلمة تأكيد مكتوبة عند الحاجة
A.confirm=function(o){return new Promise(function(res){var rs=el('textarea',{placeholder:t('reason'),'aria-label':t('reason')}),tw=o.typed?el('input',{'aria-label':'confirm word'}):null,fields=o.fields||null;
  var body=el('div',null,o.message?el('p',{text:o.message}):null,fields,o.noReason?null:el('label',{class:'f'},t('reason'),rs),o.typed?el('label',{class:'f'},t('typed')+' «'+o.typed+'»',tw):null);
  var ok=el('button',{class:'btn '+(o.danger?'d':''),text:o.okText||t('confirm')});var md=A.modal(o.title,body,[el('button',{class:'btn s',text:t('cancel'),onclick:function(){md.close();res(null)}}),ok]);
  ok.addEventListener('click',function(){var r=rs.value.trim();if(!o.noReason&&r.length<3){rs.focus();return A.toast(emsg('REASON_REQUIRED'),'bad')}if(o.typed&&tw.value.trim()!==o.typed){tw.focus();return}md.close();res({reason:r})})})};
A.run=async function(btn,fn,okMsg){if(btn)btn.disabled=true;try{var r=await fn();if(okMsg!==false)A.toast(okMsg||t('done'),'ok');return r}catch(e){var ref=A.report(e);A.toast(emsg(e)+' · '+ref,'bad');throw e}finally{if(btn)btn.disabled=false}};
A.opId=function(p){return (p||'op')+'-'+Date.now().toString(36)+'-'+Math.random().toString(36).slice(2,8)};
// ===== رسوم SVG (بلا مكتبات خارجية)
A.chart=function(series,o){o=o||{};var W=600,H=180,P=28,pts=series[0]||[],n=pts.length;var box=el('div',{class:'chart'});if(!n)return A.empty();
 var vals=[];series.forEach(function(s){s.forEach(function(p){if(p.v!=null)vals.push(Number(p.v))})});if(!vals.length){box.appendChild(el('div',{class:'state na',text:t('na')}));return box}
 var mx=Math.max.apply(null,vals.concat([1])),ns='http://www.w3.org/2000/svg',svg=document.createElementNS(ns,'svg');svg.setAttribute('viewBox','0 0 '+W+' '+H);svg.setAttribute('role','img');svg.setAttribute('aria-label',o.label||'');
 function X(i){return P+(W-2*P)*(n<2?0.5:i/(n-1))}function Y(v){return H-P-(H-2*P)*(v/mx)}
 var ax=document.createElementNS(ns,'line');ax.setAttribute('x1',P);ax.setAttribute('x2',W-P);ax.setAttribute('y1',H-P);ax.setAttribute('y2',H-P);ax.setAttribute('class','ax');svg.appendChild(ax);
 series.forEach(function(s,si){if(o.bars&&si===0){s.forEach(function(p,i){if(p.v==null)return;var r=document.createElementNS(ns,'rect'),bw=Math.max(2,(W-2*P)/n*0.7);r.setAttribute('x',X(i)-bw/2);r.setAttribute('y',Y(p.v));r.setAttribute('width',bw);r.setAttribute('height',Math.max(0,H-P-Y(p.v)));r.setAttribute('class','br');svg.appendChild(r)});return}
   var d='',pen=false;s.forEach(function(p,i){if(p.v==null){pen=false;return}d+=(pen?'L':'M')+X(i).toFixed(1)+' '+Y(p.v).toFixed(1)+' ';pen=true});var pa=document.createElementNS(ns,'path');pa.setAttribute('d',d);pa.setAttribute('class',si?'ln2':'ln');svg.appendChild(pa)});
 [0,Math.floor((n-1)/2),n-1].forEach(function(i){var tx=document.createElementNS(ns,'text');tx.setAttribute('x',X(i));tx.setAttribute('y',H-8);tx.setAttribute('text-anchor','middle');tx.textContent=String(pts[i].d||'').slice(5);svg.appendChild(tx)});
 var tm=document.createElementNS(ns,'text');tm.setAttribute('x',P);tm.setAttribute('y',12);tm.textContent=fmt(mx);svg.appendChild(tm);box.appendChild(svg);return box};
// ===== تصدير (CSV/Excel بترميز UTF-8 مع BOM، PDF عبر الطباعة)
A.download=function(name,rows,cols){cols=cols||Object.keys(rows[0]||{});var q=function(v){v=v==null?'':typeof v==='object'?JSON.stringify(v):String(v);if(/^[=+\-@]/.test(v))v="'"+v;return '"'+v.replace(/"/g,'""')+'"'};
 var csv='﻿'+cols.map(q).join(',')+'\n'+rows.map(function(r){return cols.map(function(c){return q(r[c])}).join(',')}).join('\n');var a=el('a',{href:URL.createObjectURL(new Blob([csv],{type:'text/csv;charset=utf-8'})),download:name});document.body.appendChild(a);a.click();setTimeout(function(){URL.revokeObjectURL(a.href);a.remove()},500)};
A.exportBar=function(name,getRows,perm){if(perm&&!A.can(perm))return null;return el('span',{class:'row no-print'},el('button',{class:'btn s sm',text:t('csv'),onclick:function(){A.download(name+'.csv',getRows())}}),el('button',{class:'btn s sm',text:t('excel'),onclick:function(){A.download(name+'-excel.csv',getRows())}}),el('button',{class:'btn s sm',text:t('pdf'),onclick:function(){window.print()}}))};
A.table=function(cols,rows,o){o=o||{};if(!rows||!rows.length)return A.empty(o.empty);var tb=el('tbody');rows.forEach(function(r){var tr=el('tr',{tabindex:o.onRow?'0':null,class:o.onRow?'click':null});if(o.onRow){tr.addEventListener('click',function(ev){if(ev.target.closest('button,a,input,select'))return;o.onRow(r)});tr.addEventListener('keydown',function(e){if(e.key==='Enter'&&e.target===tr)o.onRow(r)})}
  cols.forEach(function(c,i){var v=c.f?c.f(r):r[c.k];if(typeof v==='string'&&A.known(v))v=A.lbl(v);var isAct=!c.l||c.act;tr.appendChild(el('td',{'data-label':c.l||'',class:(isAct?'act':'')+(i===0?' first':'')+(typeof v==='number'?' num':'')},v==null||v===''?'—':typeof v==='number'?fmt(v):v))});tb.appendChild(tr)});
 return el('div',{class:'tw'},el('table',{class:'cards'},el('thead',null,el('tr',null,cols.map(function(c){return el('th',{text:c.l,onclick:c.sort?function(){c.sort()}:null,class:c.sort?'sortable':null})}))),tb))};
A.kpi=function(label,v,o){o=o||{};var d=null;if(o.prev!=null&&v!=null){var ch=o.prev?((v-o.prev)/o.prev*100):null;d=el('div',{class:'d '+(ch>0?'up':ch<0?'down':'muted'),text:(ch==null?'—':(ch>0?'▲ ':'▼ ')+fmt(Math.abs(ch))+'%')+' '+t('vs_prev')})}
 return el('div',{class:'card kpi'},el('div',{class:'l',text:label}),el('div',{class:'v','data-live':o.live||null},v==null?A.na():fmt(v,o.d)),o.sub?el('div',{class:'small muted',text:o.sub}):null,d)};
A.sections=[];A.section=function(s){A.sections.push(s)};
// ===== التحديث المستمر: Realtime (إشارات فقط) + تحديث دوري احتياطي كل 30 ثانية
var LIVE_TOPICS={dashboard:['*'],errors:[],players:['players'],servers:['servers','players'],events:['events'],missions:['missions'],rewards:['rewards'],store:['store'],support:['support'],notify:['notify'],team:['team'],audit:['*'],economy:['store','events','rewards'],game:['servers'],countries:[],analytics:[]};
var PRESENCE={dashboard:1,players:1,servers:1};
var LV=A.live={POLL:30000,rt:'off',lastOk:null,lastErr:null,next:0,timer:null,tick:null,ch:null,busy:false,sig:null,stats:null,polls:0,pending:false,page:null,refresher:null,bar:null};
function envName(){return staging()?'staging':(String(C.SUPABASE_URL||'').indexOf('rjkytwrgtxrnpwkalfyv')>0?'production':'local')}
A.onRefresh=function(fn){LV.refresher=fn};
function liveBar(){var dot=el('span',{class:'lv-dot'}),st=el('span',{class:'lv-st'}),last=el('span',{class:'lv-last'}),cd=el('span',{class:'lv-cd'}),env=envName();
 var btn=el('button',{class:'icon-btn lv-btn','aria-label':lang==='en'?'Refresh now':'تحديث الآن',title:lang==='en'?'Refresh now':'تحديث الآن',text:'⟳',onclick:function(){A.refreshNow(true)}});
 var bar=el('div',{class:'livebar',role:'status','aria-live':'polite'},el('span',{class:'lv-env '+env,text:env==='production'?(lang==='en'?'PRODUCTION · live data':'PRODUCTION · بيانات حقيقية'):env==='staging'?(lang==='en'?'STAGING · test data':'STAGING · بيانات اختبار'):'LOCAL'}),dot,st,last,cd,el('span',{class:'lv-tz',text:lang==='en'?'Saudi time':'توقيت السعودية'}),btn);
 LV.bar={root:bar,dot:dot,st:st,last:last,cd:cd,btn:btn};paintBar();return bar}
function paintBar(){var b=LV.bar;if(!b)return;var hidden=document.visibilityState==='hidden',E=lang==='en';
 var mode=LV.lastErr&&(!LV.lastOk||LV.lastErr>LV.lastOk)?'err':hidden?'pause':LV.rt==='live'?'live':'poll';
 b.root.setAttribute('data-mode',mode);
 b.st.textContent=mode==='err'?(E?'Update failed — showing last good data':'فشل التحديث — تُعرض آخر بيانات ناجحة'):mode==='pause'?(E?'Paused (tab hidden)':'متوقف مؤقتًا (الصفحة مخفية)'):mode==='live'?(E?'Live':'مباشر'):(E?'Auto-refresh':'تحديث دوري');
 b.last.textContent=(E?'Last update: ':'آخر تحديث: ')+(LV.lastOk?A.clock(LV.lastOk):'—');
 var sec=LV.next&&!hidden?Math.max(0,Math.ceil((LV.next-Date.now())/1000)):null;b.cd.textContent=LV.busy?(E?'Updating…':'جارٍ التحديث…'):sec==null?'':(E?'Next in ':'التالي خلال ')+sec+(E?'s':'ث');
 b.btn.disabled=LV.busy}
function schedule(ms){clearTimeout(LV.timer);if(document.visibilityState==='hidden'){LV.next=0;paintBar();return}LV.next=Date.now()+(ms==null?LV.POLL:ms);LV.timer=setTimeout(function(){poll(false)},ms==null?LV.POLL:ms)}
function topicsChanged(sig){if(!LV.sig)return null;var ch=[];Object.keys(sig||{}).forEach(function(k){if(LV.sig[k]!==sig[k])ch.push(k)});return ch}
function wants(page,changed){var tp=LIVE_TOPICS[page]||[];if(!changed||!changed.length)return false;if(tp.indexOf('*')>=0)return true;return changed.some(function(c){return tp.indexOf(c)>=0})}
// تطبيق العدادات في مكانها (بلا إعادة رسم): [data-live=key]
function applyStats(L){var map={online:L.online,accounts_total:L.accounts&&L.accounts.total,new_today:L.accounts&&L.accounts.new_today,accounts_confirmed:L.accounts&&L.accounts.confirmed,accounts_unconfirmed:L.accounts&&L.accounts.unconfirmed,accounts_joined:L.accounts&&L.accounts.joined,accounts_not_joined:L.accounts&&L.accounts.not_joined,reports_open:L.support&&L.support.reports_open,tickets_open:L.support&&L.support.tickets_open,
  events_active:L.content&&L.content.events_active,event_responses_today:L.content&&L.content.event_responses_today,mission_claims_today:L.content&&L.content.mission_claims_today,reward_claims_today:L.content&&L.content.reward_claims_today,
  purchases_today:L.store?L.store.purchases_today:undefined,revenue_today:L.store?L.store.revenue_today:undefined,errors_1h:L.errors_1h};
 (L.servers||[]).forEach(function(x){map['srv_online:'+x.id]=x.online;map['srv_players:'+x.id]=x.players});
 [].forEach.call(document.querySelectorAll('[data-live]'),function(n){var k=n.getAttribute('data-live');if(!(k in map)||map[k]===undefined)return;var v=map[k];var txt=v==null?t('na'):fmt(v,k==='revenue_today'?2:1);if(n.textContent!==txt){n.textContent=txt;n.classList.remove('flash');void n.offsetWidth;n.classList.add('flash')}});
 if(badgeEl){var n=(L.support.reports_open||0)+(L.support.tickets_open||0);badgeEl.textContent=n;badgeEl.style.display=n?'':'none'}
 if(LV.bar){LV.bar.root.setAttribute('data-online',L.online)}}
// تحديث الصفحة الحالية بهدوء: عبر دالة الصفحة إن سجّلتها (تحفظ الفلاتر)، وإلا رسم في صندوق مخفي ثم تبديل
function busyUser(){var a=document.activeElement;return !!document.querySelector('.modal-bg')||(a&&mainEl&&mainEl.contains(a)&&/INPUT|TEXTAREA|SELECT/.test(a.tagName))}
async function softRefresh(force){if(!mainEl||!LV.page)return;if(!force&&busyUser()){LV.pending=true;return}LV.pending=false;
 if(LV.refresher){A._soft=true;try{await LV.refresher(true)}finally{A._soft=false}return}
 var s=LV.page,old=mainEl.querySelector('.secbox');if(!old)return;var nb=el('div',{class:'secbox'}),saved=LV.refresher;A._soft=true;try{s.render(nb,LV.params||{})}catch(e){A._soft=false;return}A._soft=false;
 var t0=Date.now();while(Date.now()-t0<20000){await new Promise(function(r){setTimeout(r,120)});if(!nb.querySelector('.spin'))break}
 if(LV.page!==s||!old.isConnected)return;
 if(nb.querySelector(':scope > .state.err')&&old.textContent.trim()){LV.lastErr=Date.now();paintBar();return}
 var top=mainEl.scrollTop;old.replaceWith(nb);mainEl.scrollTop=top;LV.refresher=saved}
async function poll(forcePage){if(!A.me||!sb)return;if(document.visibilityState==='hidden'&&!forcePage){clearTimeout(LV.timer);LV.next=0;paintBar();return}if(LV.busy){LV.queued=true;return}LV.busy=true;LV.pollAt=Date.now();paintBar();
 try{var L=await A.rpc('admin_live_stats');LV.stats=L;LV.lastOk=Date.now();LV.polls++;var ch=topicsChanged(L.signals),first=!LV.sig;LV.sig=L.signals||{};applyStats(L);
  var page=LV.page&&LV.page.id,chg=wants(page,ch);if(!first&&(forcePage||LV.pending||chg||(PRESENCE[page]&&LV.polls%4===0)))await softRefresh(forcePage);
  // الخادم يخفف الإشارات (واحدة كل ثانيتين لكل موضوع): تحديث لاحق واحد يلتقط ما وقع داخل نافذة التخفيف
  if(chg&&!LV.trailing){LV.trailing=setTimeout(function(){LV.trailing=null;if(document.visibilityState!=='hidden')softRefresh(false)},2500)}}
 catch(e){LV.lastErr=Date.now();A.report(e,{rpc:'admin_live_stats'})}
 finally{LV.busy=false;schedule();paintBar();if(LV.queued){LV.queued=false;setTimeout(function(){poll(false)},300)}}}
A.refreshNow=function(force){clearTimeout(LV.timer);return poll(!!force)};
var rtDeb=null;
// مهم: supabase-js لا يمرر رمز ما بعد MFA (aal2) إلى Realtime تلقائيًا، وسياسة RLS تتطلبه
async function rtAuth(){try{var x=await sb.auth.getSession();var tk=x&&x.data&&x.data.session&&x.data.session.access_token;if(tk&&sb.realtime&&sb.realtime.setAuth)await sb.realtime.setAuth(tk)}catch(e){}}
async function rtStart(){if(LV.ch||LV.rtStarting||!sb||document.visibilityState==='hidden')return;LV.rtStarting=true;LV.rt='connecting';paintBar();await rtAuth();LV.rtStarting=false;if(LV.ch||!A.me||document.visibilityState==='hidden')return;
 try{LV.ch=sb.channel('exa-live').on('postgres_changes',{event:'*',schema:'public',table:'admin_live_signals'},function(){clearTimeout(rtDeb);rtDeb=setTimeout(function(){poll(false)},1500)})
  .subscribe(function(st){if(st==='SUBSCRIBED'){if(LV.everLive&&LV.rt!=='live')setTimeout(function(){if(Date.now()-(LV.pollAt||0)>3000)poll(false)},200);LV.everLive=true}LV.rt=st==='SUBSCRIBED'?'live':st==='CHANNEL_ERROR'||st==='TIMED_OUT'||st==='CLOSED'?'off':'connecting';paintBar()})}catch(e){LV.rt='off';LV.ch=null;paintBar()}}
function rtStop(){if(LV.ch){try{sb.removeChannel(LV.ch)}catch(e){}LV.ch=null}LV.rt='off'}
document.addEventListener('visibilitychange',function(){if(!A.me)return;if(document.visibilityState==='hidden'){clearTimeout(LV.timer);LV.next=0;rtStop();paintBar()}else{rtStart();poll(false)}});
setInterval(paintBar,1000);
function liveStart(){if(LV.started){return}LV.started=true;rtStart();poll(false)}
function liveStop(){LV.started=false;LV.everLive=false;clearTimeout(LV.timer);clearTimeout(LV.trailing);LV.trailing=null;rtStop();LV.sig=null;LV.lastOk=null;LV.lastErr=null}
// ===== الإقلاع والمصادقة
var root,idleT,IDLE=30*60*1000;
function staging(){var ref=(String(C.SUPABASE_URL||'').match(/^https?:\/\/([a-z0-9]+)\.supabase\.co/i)||[])[1];return ref&&ref!=='rjkytwrgtxrnpwkalfyv'}
function applyLang(){document.documentElement.lang=lang;document.documentElement.dir=lang==='ar'?'rtl':'ltr';document.title='EMPIRE X — '+t('title')+(staging()?' [STAGING]':'')}
function applyTheme(){document.documentElement.setAttribute('data-theme',LS.g('exa_theme')==='light'?'light':'dark')}
function resetIdle(){clearTimeout(idleT);idleT=setTimeout(async function(){try{await sb.auth.signOut({scope:'local'})}catch(e){}A.toast(t('idle'));boot()},IDLE)}
['click','keydown','touchstart'].forEach(function(ev){document.addEventListener(ev,function(){if(A.me)resetIdle()},{passive:true})});
function shell(content){A.clear(root);var st=staging();document.documentElement.classList.toggle('stg',!!st);var old=document.getElementById('stgbar');if(st&&!old)document.body.appendChild(el('div',{id:'stgbar',class:'staging',role:'status',text:t('staging')}));else if(old){if(st)old.textContent=t('staging');else old.remove()}root.appendChild(content)}
function loginView(msg){var em=el('input',{type:'email',autocomplete:'username','aria-label':t('email')}),pw=el('input',{type:'password',autocomplete:'current-password','aria-label':t('password')}),er=el('div',{class:'small',style:'color:var(--bad);min-height:18px',text:msg||''});
 var go=el('button',{class:'btn',style:'width:100%',text:t('signin')});
 async function sub(){er.textContent='';go.disabled=true;try{var r=await sb.auth.signInWithPassword({email:em.value.trim(),password:pw.value});if(r.error)throw r.error;boot()}catch(e){er.textContent=/invalid login/i.test(e.message||'')?(lang==='en'?'Wrong email or password':'البريد أو كلمة المرور غير صحيحة'):emsg(e)}finally{go.disabled=false}}
 go.addEventListener('click',sub);pw.addEventListener('keydown',function(e){if(e.key==='Enter')sub()});
 var gg=el('button',{class:'btn s',style:'width:100%;margin-top:8px',text:t('google'),onclick:function(){sb.auth.signInWithOAuth({provider:'google',options:{redirectTo:location.origin+location.pathname,queryParams:{prompt:'select_account'}}})}});
 shell(el('div',{class:'login'},el('div',{class:'card'},el('div',{class:'brand',style:'justify-content:center;font-size:22px'},'EMPIRE ',el('b',{text:'X'})),el('h1',{text:t('title')}),
  el('label',{class:'f'},t('email'),em),el('label',{class:'f',style:'margin-top:8px'},t('password'),pw),er,go,gg,
  el('div',{class:'row',style:'margin-top:12px;justify-content:center'},el('button',{class:'btn s sm',text:t('lang'),onclick:function(){lang=lang==='ar'?'en':'ar';LS.s('exa_lang',lang);applyLang();loginView()}})))))}
function deniedView(reason){shell(el('div',{class:'login'},el('div',{class:'card',style:'text-align:center'},el('h1',{text:'⛔'}),el('p',{text:reason==='SUSPENDED'?t('suspended'):t('not_admin')}),el('button',{class:'btn',text:t('logout'),onclick:logout}))))}
async function mfaView(){var box=el('div');shell(el('div',{class:'login'},el('div',{class:'card'},el('h1',{text:'🔐 '+t('mfa_title')}),box,el('button',{class:'btn s sm',style:'margin-top:10px',text:t('logout'),onclick:logout}))));A.loading(box);
 try{var lf=await sb.auth.mfa.listFactors();if(lf.error)throw lf.error;var fs=(lf.data&&lf.data.totp)||[],f=fs.filter(function(x){return x.status==='verified'})[0];var fid,qr=null,secret=null;
  // totp في listFactors يحوي المفعّل فقط؛ all يحوي غير المكتمل أيضًا: يُحذف أي إعداد سابق غير مكتمل قبل إنشاء إعداد جديد (منع تعارض الاسم والمفاتيح القديمة)
  var all=(lf.data&&lf.data.all)||[];f=f||all.filter(function(x){return x.factor_type==='totp'&&x.status==='verified'})[0];
  if(!f){for(var i=0;i<all.length;i++){if(all[i].status!=='verified'){try{await sb.auth.mfa.unenroll({factorId:all[i].id})}catch(x){}}}
   var envTag=staging()?'Staging':'Production';
   var en=await sb.auth.mfa.enroll({factorType:'totp',issuer:'EMPIRE X Admin '+envTag,friendlyName:'EMPIRE X Admin '+envTag+' '+new Date().toISOString().replace(/[-:.TZ]/g,'').slice(0,14)});if(en.error)throw en.error;fid=en.data.id;qr=en.data.totp&&en.data.totp.qr_code;secret=en.data.totp&&en.data.totp.secret}else fid=f.id;
  var code=el('input',{inputmode:'numeric',autocomplete:'one-time-code',maxlength:'9','aria-label':t('mfa_code'),style:'font-size:22px;letter-spacing:6px;text-align:center'}),er=el('div',{class:'small',style:'color:var(--bad);min-height:18px'}),vb=el('button',{class:'btn',style:'width:100%',text:t('mfa_verify')});
  A.clear(box);if(qr){box.appendChild(el('p',{class:'small',text:t('mfa_enroll')}));box.appendChild(el('p',{class:'small muted',text:(lang==='en'?'The entry appears in your authenticator as: ':'سيظهر في تطبيق المصادقة باسم: ')+'EMPIRE X Admin '+(staging()?'Staging':'Production')+(lang==='en'?' — delete any older EMPIRE X entries to avoid using the wrong code.':' — احذف أي إدخال قديم باسم EMPIRE X حتى لا تستخدم رمزًا خاطئًا.')}));box.appendChild(el('img',{src:qr,alt:'QR',style:'width:200px;height:200px;background:#fff;display:block;margin:8px auto;border-radius:8px'}));if(secret)box.appendChild(el('div',{class:'mono',style:'text-align:center;word-break:break-all',text:secret}))}
  box.appendChild(el('label',{class:'f'},t('mfa_code'),code));box.appendChild(er);box.appendChild(vb);
  async function verify(){er.textContent='';var c=String(code.value||'').replace(/[٠-٩]/g,function(d){return '٠١٢٣٤٥٦٧٨٩'.indexOf(d)}).replace(/\D/g,'');if(c.length!==6){er.textContent=lang==='en'?'Enter the 6-digit code':'أدخل الرمز المكوّن من 6 أرقام';return}
   vb.disabled=true;try{var ch=await sb.auth.mfa.challenge({factorId:fid});if(ch.error)throw ch.error;var v=await sb.auth.mfa.verify({factorId:fid,challengeId:ch.data.id,code:c});if(v.error)throw v.error;boot()}catch(e){er.textContent=mfaMsg(e);/* رمز خاطئ/منتهٍ/محاولات كثيرة = إدخال مستخدم وليس عطلًا: يُسجَّل في سجل الدخول لا في سجل الأخطاء */if(!/invalid|verification_failed|expired|rate|too many|429/i.test(String((e&&e.code||'')+' '+(e&&e.message||''))))try{A.report(e,{page:'mfa'})}catch(x){}}finally{vb.disabled=false}}
  vb.addEventListener('click',verify);code.addEventListener('keydown',function(e){if(e.key==='Enter')verify()});code.focus()}catch(e){var ref=A.report(e,{page:'mfa'});A.clear(box).appendChild(el('div',{class:'state err',role:'alert'},el('div',null,'⚠️ ',mfaMsg(e)),A.refEl(ref),el('button',{class:'btn s sm',style:'margin-top:8px',onclick:mfaView,text:t('retry')})))}}
// رسائل MFA واضحة بدل نص الخطأ الخام
function mfaMsg(e){var m=String((e&&(e.code||''))+' '+(e&&e.message||'')),en=lang==='en';
 if(/rate|too many|429/i.test(m))return en?'Too many attempts — wait a minute and try again.':'محاولات كثيرة — انتظر دقيقة ثم حاول مجددًا.';
 if(/name_conflict|already exists/i.test(m))return en?'An unfinished setup exists — reload the page to start a fresh one.':'يوجد إعداد سابق غير مكتمل — أعد تحميل الصفحة لبدء إعداد جديد.';
 if(/expired/i.test(m))return en?'The code expired — use the current code.':'انتهت صلاحية الرمز — استخدم الرمز الحالي.';
 if(/invalid|verification|incorrect/i.test(m))return en?'Wrong code. Use the "EMPIRE X Admin Production" entry and make sure your phone time is set automatically.':'رمز غير صحيح. استخدم إدخال «EMPIRE X Admin Production» في تطبيق المصادقة، وتأكد أن وقت الجوال مضبوط تلقائيًا.';
 return emsg(e)}
async function logout(){liveStop();try{await sb.auth.signOut({scope:'local'})}catch(e){}A.me=null;location.hash='';boot()}
A.logout=logout;
var boot=A.boot=async function(){applyLang();applyTheme();
 var H=location.hostname,ref=(String(C.SUPABASE_URL||'').match(/^https?:\/\/([a-z0-9]+)\.supabase\.co/i)||[])[1],OFF=H==='admin.empirexgame.com'||H==='empirexgame.com';
 if(ref==='rjkytwrgtxrnpwkalfyv'&&!OFF||OFF&&ref&&ref!=='rjkytwrgtxrnpwkalfyv'){shell(el('div',{class:'login'},el('div',{class:'card state err',text:'⛔ '+(lang==='en'?'This build is connected to the wrong database for this domain — stopped to protect player data.':'هذه النسخة مربوطة بقاعدة غير مخصصة لهذا النطاق — أُوقفت حمايةً لبيانات اللاعبين.')})));return}
 if(!C.SUPABASE_URL||!C.SUPABASE_ANON_KEY||!window.supabase){shell(el('div',{class:'login'},el('div',{class:'card state err',text:'⚠️ '+(lang==='en'?'Service not configured':'الخدمة غير مهيّأة')})));return}
 if(!sb)sb=window.supabase.createClient(C.SUPABASE_URL,C.SUPABASE_ANON_KEY,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true,storageKey:'exa-admin-auth'}});if(!A._authHook){A._authHook=1;try{sb.auth.onAuthStateChange(function(ev,ss){if(ss&&ss.access_token&&sb.realtime&&sb.realtime.setAuth&&/MFA|TOKEN_REFRESHED|SIGNED_IN/.test(ev)){try{sb.realtime.setAuth(ss.access_token)}catch(e){}}})}catch(e){}}
 var s=await sb.auth.getSession();if(!s.data||!s.data.session)return loginView();
 try{var u=await sb.auth.getUser();if(u.error||!u.data||!u.data.user){await sb.auth.signOut({scope:'local'});return loginView()}}catch(e){return loginView(emsg(e))}
 var inv=(location.hash.match(/invite=([A-Za-z0-9]{20,80})/)||[])[1];if(inv){try{await A.rpc('admin_accept_invite',{p_token:inv});A.toast(t('done'),'ok')}catch(e){A.toast(emsg(e),'bad')}history.replaceState(null,'',location.pathname)}
 var me;try{me=await A.rpc('admin_session')}catch(e){return loginView(emsg(e))}
 if(!me.ok){if(me.reason==='MFA_REQUIRED')return mfaView();return deniedView(me.reason)}
 A.me=me;resetIdle();try{var mp=await A.rpc('admin_name_maps');A.maps.countries=mp.countries||{};A.maps.servers=mp.servers||{}}catch(e){}layout()};
// ===== الهيكل
var mainEl,sideEl,badgeEl;
function layout(){var groups={g_ops:[],g_content:[],g_biz:[],g_sys:[]};A.sections.forEach(function(s){if(!s.perm||A.can(s.perm))groups[s.group].push(s)});
 sideEl=el('nav',{class:'side','aria-label':'sections'});Object.keys(groups).forEach(function(g){if(!groups[g].length)return;sideEl.appendChild(el('div',{class:'grp',text:t(g)}));groups[g].forEach(function(s){sideEl.appendChild(el('a',{href:'#/'+s.id,'data-id':s.id},el('span',{text:s.icon}),el('span',{text:t(s.id)})))})});
 var q=el('input',{class:'search',type:'search',placeholder:t('search'),'aria-label':t('search')});q.addEventListener('keydown',function(e){if(e.key==='Enter'&&q.value.trim()){location.hash='#/players?q='+encodeURIComponent(q.value.trim())}});
 badgeEl=el('span',{class:'badge',style:'display:none'});
 var top=el('header',{class:'top'},el('button',{class:'icon-btn burger','aria-label':'menu',text:'☰',onclick:function(){sideEl.classList.toggle('open')}}),el('div',{class:'brand'},'EMPIRE ',el('b',{text:'X'}),el('small',{text:t('title')})),
  A.can('players.view')?el('div',{class:'search'},q):el('span',{class:'sp'}),
  A.can('support.view')?el('button',{class:'icon-btn','aria-label':'alerts',onclick:function(){location.hash='#/support'}},'🔔',badgeEl):null,
  el('button',{class:'icon-btn',text:t('lang'),onclick:function(){lang=lang==='ar'?'en':'ar';LS.s('exa_lang',lang);applyLang();layout()}}),
  el('button',{class:'icon-btn','aria-label':t('theme'),text:'🌓',onclick:function(){LS.s('exa_theme',LS.g('exa_theme')==='light'?'dark':'light');applyTheme()}}),
  el('span',{class:'pill acc who',title:A.me.role,text:(A.me.name||'')+' · '+(lang==='en'?A.me.role_en:A.me.role_ar)}),el('button',{class:'btn s sm',text:t('logout'),onclick:logout}));
 top.style.minWidth='0';
 mainEl=el('main',{class:'main',id:'main',tabindex:'-1'});shell(el('div',{class:'app'},top,sideEl,mainEl));route();liveStart()}
async function refreshBadge(){if(!A.can('support.view')||!badgeEl)return;try{var d=await A.rpc('admin_tickets',{p_status:'open',p_limit:1});var n=(d.report&&d.report.open||0)+(d.chat_reports_open||0);badgeEl.textContent=n;badgeEl.style.display=n?'':'none'}catch(e){}}
function route(){if(!A.me||!mainEl)return;var h=location.hash.replace(/^#\/?/,''),id=h.split('?')[0]||'dashboard',params={};(h.split('?')[1]||'').split('&').forEach(function(kv){if(kv){var p=kv.split('=');params[decodeURIComponent(p[0])]=decodeURIComponent(p[1]||'')}});
 var s=A.sections.filter(function(x){return x.id===id&&(!x.perm||A.can(x.perm))})[0]||A.sections.filter(function(x){return !x.perm||A.can(x.perm)})[0];
 [].forEach.call(sideEl.querySelectorAll('a'),function(a){a.classList.toggle('on',a.getAttribute('data-id')===s.id)});sideEl.classList.remove('open');
 LV.page=s;LV.params=params;LV.refresher=null;LV.pending=false;A.clear(mainEl);mainEl.appendChild(liveBar());var h1=el('h1',{text:s.icon+' '+t(s.id)});mainEl.appendChild(h1);var box=el('div',{class:'secbox'});mainEl.appendChild(box);try{s.render(box,params)}catch(e){A.error(box,e)}if(LV.stats)applyStats(LV.stats)}
window.addEventListener('hashchange',route);A.route=route;A.refreshBadge=refreshBadge;
document.addEventListener('DOMContentLoaded',function(){root=document.getElementById('app');boot()});
})();
