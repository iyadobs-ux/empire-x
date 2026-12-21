/* مدينة v3: لوحة مدينة مرسومة (placeholder مؤقت حتى تصل أصول المباني المستقلة) + طبقات حيّة + عناصر تفاعلية حقيقية.
   نفس واجهة window.City القديمة (mount/update/select/pos/burst/cinematic/setHint/setLang/setQuality/unmount) فلا يتغير app.js.
   للرجوع للقديمة: ?legacy=1 */
(function(){
if(/[?&]legacy=1/.test(location.search))return;
var PW=1672,PH=941,IMG=new Image(),ready=false;IMG.onload=function(){ready=true};window.__loadPlate=function(){if(!IMG.src)IMG.src='art/city_plate.webp'};setTimeout(window.__loadPlate,20000);
var SL={hq:[830,376],treasury:[800,690],market:[430,545],farm:[240,605],lumberyard:[1480,545],quarry:[1590,610],mine:[1560,470],warehouse:[1330,650],barracks:[1275,560],energy_plant:[600,650],water_well:[700,560],pharmacy:[180,470]};
var NAME={hq:['القصر','Palace'],treasury:['الخزينة','Treasury'],market:['السوق','Market'],farm:['المزرعة','Farm'],lumberyard:['الأخشاب','Lumber'],quarry:['المحجر','Quarry'],mine:['منجم الحديد','Iron Mine'],warehouse:['المستودع','Warehouse'],barracks:['الثكنة','Barracks'],energy_plant:['الطاقة','Power'],water_well:['بئر المياه','Well'],pharmacy:['الدواء','Pharmacy']};
var C={lang:'ar',data:null,sel:null,hint:null,view:{s:1,x:0,y:0},parts:[],rings:[],t:0,low:false,dpr:1,dead:false,cin:0};
C.setLang=function(l){C.lang=l};
C.resolve=function(q){if(q&&q!=='auto')return q;var n=navigator.hardwareConcurrency||4,m=navigator.deviceMemory||4;return(n<=4||m<=2)?'low':(n<=6||m<=4)?'mid':'high'};
var CFG={low:{fps:30,K:1,dpr:1,ppl:0},mid:{fps:45,K:2,dpr:1.5,ppl:20},high:{fps:60,K:2,dpr:2,ppl:40}};C.setQuality=function(q){C.q=q;C.lv=C.resolve(q);C.low=C.lv==='low';C.cfg=CFG[C.lv]};C.setQuality(localStorage.getItem('exv2.q')||'auto');
var TOP=96,BOT=66;function chrome(){var h=document.getElementById('hud'),n=document.getElementById('nav');TOP=h?Math.round(h.getBoundingClientRect().height)+4:96;BOT=n?Math.round(n.getBoundingClientRect().height)+2:66}
function minS(){return Math.max(C.w/PW,.45*(C.h-TOP-BOT)/PH)}function defS(){return Math.max(minS(),(C.h-TOP-BOT)/PH*.78)}
function clamp(){var v=C.view;v.s=Math.max(minS(),Math.min(1.7,v.s));var w=PW*v.s,h=PH*v.s;v.x=w<=C.w?(C.w-w)/2:Math.min(0,Math.max(C.w-w,v.x));v.y=h<=C.h-TOP-BOT?TOP+((C.h-TOP-BOT)-h)/2:Math.min(TOP,Math.max(C.h-BOT-h,v.y))}
function toS(p){return[C.view.x+p[0]*C.view.s,C.view.y+p[1]*C.view.s]}
function resize(){chrome();var r=C.cv.getBoundingClientRect();C.dpr=Math.min(window.devicePixelRatio||1,C.cfg.dpr);C.w=r.width;C.h=r.height;C.cv.width=r.width*C.dpr;C.cv.height=r.height*C.dpr;if(!C.view.init){C.view.s=defS();C.view.x=C.w/2-830*C.view.s;C.view.y=TOP-40*C.view.s;C.view.init=1}clamp()}
function bs(code){return C.data&&C.data.buildings.find(function(b){return b.code===code})}
function nmOf(code){var b=bs(code),n=NAME[code]||[code,code];return b&&(b.name_ar||b.name_en)?(C.lang==='ar'?(b.name_ar||n[0]):(b.name_en||n[1])):(C.lang==='ar'?n[0]:n[1])}
function qOf(code){return C.data&&C.data.queue&&C.data.queue.find(function(q){return q.code===code})}
function rr(g,x,y,w,h,r){g.beginPath();g.moveTo(x+r,y);g.arcTo(x+w,y,x+w,y+h,r);g.arcTo(x+w,y+h,x,y+h,r);g.arcTo(x,y+h,x,y,r);g.arcTo(x,y,x+w,y,r);g.closePath()}
var rects={},placed=[];
function label(g,code,sx,sy,t){var b=bs(code);if(!b)return;var lv=b.level|0,lk=b.locked,q=qOf(code),big=code==='hq',sc=Math.max(.74,Math.min(1.15,C.view.s*1.15))*(big?1.12:1);
 var txt=nmOf(code),f=(big?17:14)*sc;g.font='800 '+f+'px Cairo,Lalezar,system-ui,sans-serif';var tw=g.measureText(txt).width,bh=(big?36:30)*sc,bw=tw+bh+16*sc;sx=Math.max(bw/2+6,Math.min(C.w-bw/2-6,sx));sy=Math.max(TOP+bh/2+4,Math.min(C.h-BOT-bh/2-4,sy));var x=sx-bw/2,y=sy-bh/2;for(var tr=0;tr<8;tr++){var hitp=placed.find(function(r){return x<r[0]+r[2]+3&&x+bw+3>r[0]&&y<r[1]+r[3]+3&&y+bh+3>r[1]});if(!hitp)break;sy=hitp[1]+hitp[3]+bh/2+(q?20*sc:5);if(sy>C.h-BOT-bh/2-4)sy=Math.min(sy,hitp[1]-bh/2-5);y=sy-bh/2}placed.push([x,y,bw,bh+(q?17*sc:0)]);
 var sel=C.sel===code,hint=C.hint===code;
 g.save();g.shadowColor='#000c';g.shadowBlur=10;g.shadowOffsetY=3;rr(g,x,y,bw,bh,bh/2);var gr=g.createLinearGradient(0,y,0,y+bh);gr.addColorStop(0,lk?'#1b2030f2':'#1a2238f2');gr.addColorStop(1,'#080d1af2');g.fillStyle=gr;g.fill();g.restore();
 g.lineWidth=(sel?3:1.8)*sc;g.strokeStyle=sel?'#fff2b0':lk?'#8a7a52':'#e2b957';rr(g,x,y,bw,bh,bh/2);g.stroke();
 if(sel||hint){g.save();g.globalAlpha=.5+.4*Math.sin(t*5);g.shadowColor='#ffd45a';g.shadowBlur=18;g.strokeStyle='#ffd45a';rr(g,x-2,y-2,bw+4,bh+4,bh/2+2);g.stroke();g.restore()}
 var cx=x+bh/2,cy=sy,r=bh/2-1;g.beginPath();g.arc(cx,cy,r,0,6.283);var g2=g.createRadialGradient(cx,cy-r*.4,1,cx,cy,r);g2.addColorStop(0,lk?'#3a3a3a':'#4b3f1c');g2.addColorStop(1,'#0c1020');g.fillStyle=g2;g.fill();g.lineWidth=2*sc;g.strokeStyle=lk?'#7a6a40':'#e2b957';g.stroke();
 g.textAlign='center';g.textBaseline='middle';g.fillStyle=lk?'#9a9a9a':'#ffe08a';g.font='900 '+(big?17:14)*sc+'px Cairo,system-ui,sans-serif';
 if(lk)g.fillText('🔒',cx,cy+1);else g.fillText(lv<1?'+':String(lv),cx,cy+1);
 if(q){var p=Math.max(0,Math.min(1,1-(new Date(q.ends_at)-Date.now())/1000/(q.total_s||q.tot||60)));g.beginPath();g.arc(cx,cy,r+3*sc,-1.57,-1.57+6.283*p);g.lineWidth=3*sc;g.strokeStyle='#5fe08a';g.stroke()}
 g.fillStyle=lk?'#b5ab8a':'#fff3cf';g.fillText(txt,sx+bh/2-6*sc+(0),sy+1);
 if(b.can&&!q){var ax=x+bw-4*sc,ay=y-2*sc,bob=Math.sin(t*4)*2*sc;g.beginPath();g.arc(ax,ay+bob,9*sc,0,6.283);g.fillStyle='#2fb15a';g.fill();g.strokeStyle='#fff';g.lineWidth=1.5;g.stroke();g.fillStyle='#fff';g.font='900 '+12*sc+'px sans-serif';g.fillText('▲',ax,ay+bob+1)}
 if(b.full&&!q){var ax2=x+bw-4*sc,ay2=y-2*sc;g.beginPath();g.arc(ax2,ay2,8*sc,0,6.283);g.fillStyle='#e8a021';g.fill();g.fillStyle='#fff';g.font='900 '+11*sc+'px sans-serif';g.fillText('!',ax2,ay2+1)}
 if(q){var rem=Math.max(0,(new Date(q.ends_at)-Date.now())/1000),tx=rem<60?Math.ceil(rem)+'s':rem<3600?Math.ceil(rem/60)+'m':Math.floor(rem/3600)+'h';g.font='800 '+10*sc+'px Cairo,sans-serif';var w2=g.measureText(tx).width+14*sc;rr(g,sx-w2/2,y+bh+2,w2,15*sc,7*sc);g.fillStyle='#0b1226ee';g.fill();g.strokeStyle='#5fe08a';g.lineWidth=1;g.stroke();g.fillStyle='#bff5cc';g.fillText('⚒ '+tx,sx,y+bh+9.5*sc)}
 rects[code]=[x,y,bw,bh+(q?18*sc:0)]}
function fxLayer(g,t){var v=C.view,s=v.s;g.save();g.translate(v.x,v.y);g.scale(s,s);
 // وهج النوافذ/المشاعل
 var gl=[[830,300,60],[740,320,34],[920,320,34],[1015,735,40],[410,770,26],[930,770,26],[1135,770,26],[1320,770,26],[600,300,30],[1070,300,30]];gl.forEach(function(p,i){var a=.35+.35*Math.sin(t*2.3+i*1.7);var r=g.createRadialGradient(p[0],p[1],0,p[0],p[1],p[2]);r.addColorStop(0,'rgba(255,200,100,'+a+')');r.addColorStop(1,'rgba(255,150,40,0)');g.fillStyle=r;g.fillRect(p[0]-p[2],p[1]-p[2],p[2]*2,p[2]*2)});
 // رذاذ الشلال والنافورة
 if(!C.low){for(var i=0;i<8;i++){var a=(t*1.3+i*.125)%1;g.fillStyle='rgba(225,242,255,'+(.8-a*.8)+')';g.fillRect(944+i*4,418+a*52,1.6,6)}for(i=0;i<6;i++){a=(t*2+i/6)%1;g.fillStyle='rgba(200,235,255,'+(1-a)+')';g.beginPath();g.arc(1000+Math.sin(i*5+t)*8,545-a*34,1.6,0,6.3);g.fill()}}
 // ضباب
 var m=g.createLinearGradient(0,0,PW,0);for(i=0;i<3;i++){var x=((t*14+i*560)%(PW+500))-250,y=860-i*70;var r2=g.createRadialGradient(x,y,0,x,y,260);r2.addColorStop(0,'rgba(190,200,225,.20)');r2.addColorStop(1,'rgba(190,200,225,0)');g.fillStyle=r2;g.fillRect(x-260,y-110,520,220)}
 // طيور ويراعات
 if(!C.low){C.parts.forEach(function(p){p.x+=p.vx;p.y+=p.vy;p.p+=.05;if(p.k==='b'){if(p.x>PW+20)p.x=-20;var w=Math.sin(p.p*4)*4;g.strokeStyle='rgba(20,24,44,.8)';g.lineWidth=1.5;g.beginPath();g.moveTo(p.x-6,p.y-w);g.quadraticCurveTo(p.x-2,p.y-2,p.x,p.y);g.quadraticCurveTo(p.x+2,p.y-2,p.x+6,p.y-w);g.stroke()}else{p.y-=.12;if(p.y<300)p.y=900;var a=.4+.6*Math.abs(Math.sin(p.p));g.fillStyle='rgba(255,214,120,'+a*.9+')';g.beginPath();g.arc(p.x+Math.sin(p.p)*6,p.y,1.5,0,6.3);g.fill();g.fillStyle='rgba(255,190,80,'+a*.15+')';g.beginPath();g.arc(p.x+Math.sin(p.p)*6,p.y,6,0,6.3);g.fill()}})}
 // حلقات الترقية
 C.rings=C.rings.filter(function(r){return(r.t+=.025)<1});C.rings.forEach(function(r){g.strokeStyle='rgba(255,220,120,'+(1-r.t)+')';g.lineWidth=6*(1-r.t)+1;g.beginPath();g.arc(r.x,r.y,r.t*150,0,6.283);g.stroke()});
 C.sp=(C.sp||[]).filter(function(p){return(p.l-=.02)>0});C.sp.forEach(function(p){p.x+=p.vx;p.y+=p.vy;p.vy+=.12;g.globalAlpha=p.l;g.fillStyle='#ffd870';g.beginPath();g.arc(p.x,p.y,2.5*p.l+.5,0,6.3);g.fill()});g.globalAlpha=1;
 g.restore()}
function draw(ts){if(C.dead)return;C.raf=requestAnimationFrame(draw);if(C.low&&(C.skip=!C.skip))return;var t=ts/1000,g=C.cx;g.setTransform(C.dpr,0,0,C.dpr,0,0);
 var sky=g.createLinearGradient(0,0,0,C.h);sky.addColorStop(0,'#2d2448');sky.addColorStop(.5,'#1a2038');sky.addColorStop(1,'#080d14');g.fillStyle=sky;g.fillRect(0,0,C.w,C.h);
 if(C.cin>0){C.cin-=.012;var k=Math.max(0,C.cin),e=k*k;C.view.s=C.tgt*(1+.5*e);C.view.x=C.w/2-830*C.view.s;C.view.y=TOP+(C.h-TOP-BOT-PH*C.view.s)/2}
 clamp();var v=C.view;
 if(ready){if(!C.bk){var o=document.createElement('canvas');o.width=24;o.height=40;var q=o.getContext('2d');q.drawImage(IMG,0,0,24,40);C.bk=o}g.save();g.imageSmoothingEnabled=true;g.globalAlpha=.55;g.drawImage(C.bk,0,0,C.w,C.h);g.restore();g.drawImage(IMG,v.x,v.y,PW*v.s,PH*v.s)}else{g.fillStyle='#d9b862';g.font='700 16px Cairo,sans-serif';g.textAlign='center';g.fillText('…',C.w/2,C.h/2)}
 fxLayer(g,t);
 // تعتيم الأطراف لدمج اللوحة مع الخلفية
 var ev=g.createLinearGradient(0,v.y,0,v.y+60);ev.addColorStop(0,'#2d2448');ev.addColorStop(1,'rgba(45,36,72,0)');if(v.y>TOP-1){g.fillStyle=ev;g.fillRect(0,v.y,C.w,40)}
 rects={};placed=[];if(C.data){Object.keys(SL).sort(function(a,b){return SL[a][1]-SL[b][1]}).forEach(function(k){var p=toS(SL[k]);label(g,k,p[0],p[1],t)})}}
function hit(ex,ey){var r=C.cv.getBoundingClientRect(),x=ex-r.left,y=ey-r.top,best=null;Object.keys(rects).forEach(function(k){var q=rects[k];if(x>=q[0]-6&&x<=q[0]+q[2]+6&&y>=q[1]-8&&y<=q[1]+q[3]+8)best=k});return best}
C.mount=function(cv,onTap){C.cv=cv;C.cx=cv.getContext('2d');C.onTap=onTap;C.dead=false;C.view.init=0;C.parts=[];for(var i=0;i<(C.low?0:40);i++)C.parts.push({k:i<5?'b':'f',x:Math.random()*PW,y:i<5?40+i*30:400+Math.random()*500,vx:i<5?.3+Math.random()*.3:0,vy:0,p:Math.random()*6});
 resize();C.tgt=defS();window.addEventListener('resize',resize);
 var P={},pd=0,moved=0,sx0=0;
 cv.onpointerdown=function(e){cv.setPointerCapture(e.pointerId);P[e.pointerId]=[e.clientX,e.clientY];moved=0;C.cin=0};
 cv.onpointermove=function(e){var o=P[e.pointerId];if(!o)return;P[e.pointerId]=[e.clientX,e.clientY];var ks=Object.keys(P);if(ks.length===2){var a=P[ks[0]],b=P[ks[1]],d=Math.hypot(a[0]-b[0],a[1]-b[1]);if(pd){var cx=(a[0]+b[0])/2,cy=(a[1]+b[1])/2-cv.getBoundingClientRect().top,k=d/pd,ns=Math.max(minS(),Math.min(1.7,C.view.s*k)),r=ns/C.view.s;C.view.x=cx-(cx-C.view.x)*r;C.view.y=cy-(cy-C.view.y)*r;C.view.s=ns}pd=d;moved=99}else{C.view.x+=e.clientX-o[0];C.view.y+=e.clientY-o[1];moved+=Math.abs(e.clientX-o[0])+Math.abs(e.clientY-o[1])}};
 cv.onpointerup=function(e){var was=P[e.pointerId];delete P[e.pointerId];pd=0;if(was&&moved<8){var k=hit(e.clientX,e.clientY);if(C.onTap)C.onTap(k||null)}};
 cv.onpointercancel=function(e){delete P[e.pointerId];pd=0};
 cv.onwheel=function(e){var r=cv.getBoundingClientRect(),x=e.clientX-r.left,y=e.clientY-r.top,k=e.deltaY<0?1.1:.9,ns=Math.max(minS(),Math.min(1.7,C.view.s*k)),q=ns/C.view.s;C.view.x=x-(x-C.view.x)*q;C.view.y=y-(y-C.view.y)*q;C.view.s=ns};
 cancelAnimationFrame(C.raf);C.raf=requestAnimationFrame(draw)};
C.unmount=function(){C.dead=true;cancelAnimationFrame(C.raf);window.removeEventListener('resize',resize)};
C.update=function(d){C.data=d;if(d&&d.queue)d.queue.forEach(function(q){q.tot=q.total_s})};
C.select=function(k){C.sel=k};C.focus=function(code){var p=SL[code];if(!p)return;var v=C.view;v.x=C.w/2-p[0]*v.s;v.y=TOP+(C.h-TOP-BOT)/2-p[1]*v.s;clamp()};C.setHint=function(h){C.hint=h};
C.pos=function(code){var p=SL[code];if(!p)return null;var s=toS(p);return[s[0],s[1]]};
C.burst=function(code){var p=SL[code]||SL.hq;C.rings.push({x:p[0],y:p[1],t:0});C.sp=C.sp||[];for(var i=0;i<30;i++){var a=Math.random()*6.28,sp=1+Math.random()*3;C.sp.push({x:p[0],y:p[1],vx:Math.cos(a)*sp,vy:Math.sin(a)*sp-1.5,l:1})}};
C.cinematic=function(){C.cin=1};
window.City0=window.City;window.City=C;
})();
