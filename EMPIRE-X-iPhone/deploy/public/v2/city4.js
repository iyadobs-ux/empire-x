/* مدينة v4: عاصمة ايزومترية 2.5D مولَّدة برمجيًا (iso.js) — مباني تتغير بصريًا بالمستوى، سقالات ورافعات أثناء البناء، دخان وسيارات وإضاءة.
   نفس واجهة window.City (mount/update/select/pos/burst/cinematic/setHint/setLang/setQuality/unmount/focus). للرجوع: ?legacy=1 (v1) أو ?legacy=3 (لوحة v3). */
(function(){
if(/[?&]legacy=[13]/.test(location.search)||!window.ISO)return;
var I=ISO,PW=I.PW,PH=I.PH,RM=window.matchMedia&&matchMedia('(prefers-reduced-motion: reduce)').matches;
var NAME={hq:['القصر','Palace'],treasury:['الخزينة','Treasury'],market:['السوق','Market'],farm:['المزرعة','Farm'],lumberyard:['الأخشاب','Lumber'],quarry:['المحجر','Quarry'],mine:['منجم الحديد','Iron Mine'],warehouse:['المستودع','Warehouse'],barracks:['الثكنة','Barracks'],energy_plant:['الطاقة','Power'],water_well:['بئر المياه','Well'],pharmacy:['الدواء','Pharmacy']};
var SL={};Object.keys(I.ENT).forEach(function(k){SL[k]=I.anchor(k)});
var C={lang:'ar',data:null,sel:null,hint:null,view:{s:1,x:0,y:0},rings:[],sp:[],smoke:[],t:0,low:false,dpr:1,dead:false,cin:0,fn:0,fa:0};
C.setLang=function(l){C.lang=l};
C.resolve=function(q){if(q&&q!=='auto')return q;var n=navigator.hardwareConcurrency||4,m=navigator.deviceMemory||4;return(n<=4||m<=2)?'low':(n<=6||m<=4)?'mid':'high'};
var CFG={min:{fps:24,K:.8,dpr:.8,cars:0,ppl:0},low:{fps:30,K:1,dpr:1,cars:2,ppl:0},mid:{fps:45,K:1.25,dpr:1.5,cars:5,ppl:20},high:{fps:60,K:2,dpr:2,cars:8,ppl:40}};
C.stats=function(){return{draws:C.nd||0,level:C.lv,quality:C.q}};C.setQuality=function(q){C.q=q;C.lv=C.resolve(q);C.low=C.lv==='low'||C.lv==='min';C.cfg=CFG[C.lv];C.gnd=null;C.spr={}};C.setQuality(localStorage.getItem('exv2.q')||'auto');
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
var LC={},LCn=0;
function paintLbl(g,x,y,bw,bh,sc,big,lk,sel,lv,txt){var sx=x+bw/2,sy=y+bh/2;g.font='800 '+(big?17:14)*sc+'px Cairo,Lalezar,system-ui,sans-serif';
 g.save();g.shadowColor='#000c';g.shadowBlur=10;g.shadowOffsetY=3;rr(g,x,y,bw,bh,bh/2);var gr=g.createLinearGradient(0,y,0,y+bh);gr.addColorStop(0,lk?'#1b2030f2':'#1a2238f2');gr.addColorStop(1,'#080d1af2');g.fillStyle=gr;g.fill();g.restore();
 g.lineWidth=(sel?3:1.8)*sc;g.strokeStyle=sel?'#fff2b0':lk?'#8a7a52':'#e2b957';rr(g,x,y,bw,bh,bh/2);g.stroke();
 var cx=x+bh/2,cy=sy,r=bh/2-1;g.beginPath();g.arc(cx,cy,r,0,6.283);var g2=g.createRadialGradient(cx,cy-r*.4,1,cx,cy,r);g2.addColorStop(0,lk?'#3a3a3a':'#4b3f1c');g2.addColorStop(1,'#0c1020');g.fillStyle=g2;g.fill();g.lineWidth=2*sc;g.strokeStyle=lk?'#7a6a40':'#e2b957';g.stroke();
 g.textAlign='center';g.textBaseline='middle';g.fillStyle=lk?'#9a9a9a':'#ffe08a';g.font='900 '+(big?17:14)*sc+'px Cairo,system-ui,sans-serif';
 if(lk)g.fillText('🔒',cx,cy+1);else g.fillText(lv<1?'+':String(lv),cx,cy+1);
 g.font='800 '+(big?17:14)*sc+'px Cairo,Lalezar,system-ui,sans-serif';g.fillStyle=lk?'#b5ab8a':'#fff3cf';g.fillText(txt,sx+bh/2-6*sc,sy+1)}
function label(g,code,sx,sy,t){var b=bs(code);if(!b)return;var lv=b.level|0,lk=b.locked,q=qOf(code),big=code==='hq',sc=Math.max(.74,Math.min(1.15,C.view.s*1.15))*(big?1.12:1);
 var txt=nmOf(code),f=(big?17:14)*sc;g.font='800 '+f+'px Cairo,Lalezar,system-ui,sans-serif';var tw=g.measureText(txt).width,bh=(big?36:30)*sc,bw=tw+bh+16*sc;sx=Math.max(bw/2+6,Math.min(C.w-bw/2-6,sx));sy=Math.max(TOP+bh/2+4,Math.min(C.h-BOT-bh/2-4,sy));var x=sx-bw/2,y=sy-bh/2;for(var tr=0;tr<8;tr++){var hitp=placed.find(function(r){return x<r[0]+r[2]+3&&x+bw+3>r[0]&&y<r[1]+r[3]+3&&y+bh+3>r[1]});if(!hitp)break;sy=hitp[1]+hitp[3]+bh/2+(q?20*sc:5);if(sy>C.h-BOT-bh/2-4)sy=Math.min(sy,hitp[1]-bh/2-5);y=sy-bh/2}placed.push([x,y,bw,bh+(q?17*sc:0)]);
 var sel=C.sel===code,hint=C.hint===code;
 var P=16,lkey=[txt,lv,lk?1:0,sel?1:0,big?1:0,sc.toFixed(2),Math.round(bw),Math.round(bh),C.dpr].join('|'),le=LC[lkey];
 if(!le){if(++LCn>120){LC={};LCn=0}var c2=document.createElement('canvas');c2.width=Math.ceil((bw+2*P)*C.dpr);c2.height=Math.ceil((bh+2*P)*C.dpr);var h2=c2.getContext('2d');h2.setTransform(C.dpr,0,0,C.dpr,0,0);paintLbl(h2,P,P,bw,bh,sc,big,lk,sel,lv,txt);le=LC[lkey]={c:c2,w:bw+2*P,h:bh+2*P}}
 g.drawImage(le.c,x-P,y-P,le.w,le.h);
 if(sel||hint){g.save();g.globalAlpha=.5+.4*Math.sin(t*5);g.shadowColor='#ffd45a';g.shadowBlur=18;g.strokeStyle='#ffd45a';rr(g,x-2,y-2,bw+4,bh+4,bh/2+2);g.stroke();g.restore()}
 var cx=x+bh/2,cy=sy,r=bh/2-1;g.textAlign='center';g.textBaseline='middle';
 if(q){var p=Math.max(0,Math.min(1,1-(new Date(q.ends_at)-Date.now())/1000/(q.total_s||q.tot||60)));g.beginPath();g.arc(cx,cy,r+3*sc,-1.57,-1.57+6.283*p);g.lineWidth=3*sc;g.strokeStyle='#5fe08a';g.stroke()}

 if(b.can&&!q){var ax=x+bw-4*sc,ay=y-2*sc,bob=Math.sin(t*4)*2*sc;g.beginPath();g.arc(ax,ay+bob,9*sc,0,6.283);g.fillStyle='#2fb15a';g.fill();g.strokeStyle='#fff';g.lineWidth=1.5;g.stroke();g.fillStyle='#fff';g.font='900 '+12*sc+'px sans-serif';g.fillText('▲',ax,ay+bob+1)}
 if(b.full&&!q){var ax2=x+bw-4*sc,ay2=y-2*sc;g.beginPath();g.arc(ax2,ay2,8*sc,0,6.283);g.fillStyle='#e8a021';g.fill();g.fillStyle='#fff';g.font='900 '+11*sc+'px sans-serif';g.fillText('!',ax2,ay2+1)}
 if(q){var rem=Math.max(0,(new Date(q.ends_at)-Date.now())/1000),tx=rem<60?Math.ceil(rem)+'s':rem<3600?Math.ceil(rem/60)+'m':Math.floor(rem/3600)+'h';g.font='800 '+10*sc+'px Cairo,sans-serif';var w2=g.measureText(tx).width+14*sc;rr(g,sx-w2/2,y+bh+2,w2,15*sc,7*sc);g.fillStyle='#0b1226ee';g.fill();g.strokeStyle='#5fe08a';g.lineWidth=1;g.stroke();g.fillStyle='#bff5cc';g.fillText('⚒ '+tx,sx,y+bh+9.5*sc)}
 rects[code]=[x,y,bw,bh+(q?18*sc:0)]}

function minS(){return Math.max(C.w/PW*1.0,.42*(C.h-TOP-BOT)/PH)}
function defS(){return Math.max(minS(),Math.min(1.0,(C.h-TOP-BOT)/(PH*.74))*(C.w<600?.74:.9))}
function clamp(){var v=C.view;v.s=Math.max(minS(),Math.min(2.4,v.s));var w=PW*v.s,h=PH*v.s;v.x=w<=C.w?(C.w-w)/2:Math.min(0,Math.max(C.w-w,v.x));v.y=h<=C.h-TOP-BOT?TOP+((C.h-TOP-BOT)-h)/2:Math.min(TOP,Math.max(C.h-BOT-h,v.y))}
function resize(){chrome();var r=C.cv.getBoundingClientRect();C.dpr=Math.min(window.devicePixelRatio||1,C.cfg.dpr);C.w=r.width;C.h=r.height;C.cv.width=r.width*C.dpr;C.cv.height=r.height*C.dpr;if(!C.view.init){C.view.s=defS();var a=SL.hq;C.view.x=C.w/2-a[0]*C.view.s;C.view.y=TOP+(C.h-TOP-BOT)/2-(a[1]+60)*C.view.s;C.view.init=1}clamp()}
function hqLv(){var b=bs('hq');return b?b.level|0:1}
var order=Object.keys(I.ENT).concat(Object.keys(I.DEC)).sort(function(a,b){var A=I.ENT[a]||I.DEC[a],B=I.ENT[b]||I.DEC[b];return(A.x+A.y+A.w+A.d)-(B.x+B.y+B.w+B.d)});
function spr(code,lv){var k=code+':'+lv;return C.spr[k]||(C.spr[k]=I.sprite(code,lv,C.cfg.K))}
function foot(g,e,col,lw,dash){var a=I.P(e.x,e.y,0),b=I.P(e.x+e.w,e.y,0),c=I.P(e.x+e.w,e.y+e.d,0),d=I.P(e.x,e.y+e.d,0);g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.lineTo(c[0],c[1]);g.lineTo(d[0],d[1]);g.closePath();if(dash)g.setLineDash(dash);g.strokeStyle=col;g.lineWidth=lw;g.stroke();g.setLineDash([])}
function scaffold(g,e,t,prog){var H=Math.min(e.H*.55,40+e.w*8),n=6;g.save();g.strokeStyle='rgba(235,200,120,.85)';g.lineWidth=1.4;
 var L=[[e.x,e.y+e.d],[e.x+e.w,e.y+e.d]],R=[[e.x+e.w,e.y],[e.x+e.w,e.y+e.d]];[L,R].forEach(function(f){for(var i=0;i<=n;i++){var u=i/n,p0=I.P(f[0][0]+(f[1][0]-f[0][0])*u,f[0][1]+(f[1][1]-f[0][1])*u,0),p1=I.P(f[0][0]+(f[1][0]-f[0][0])*u,f[0][1]+(f[1][1]-f[0][1])*u,H);g.beginPath();g.moveTo(p0[0],p0[1]);g.lineTo(p1[0],p1[1]);g.stroke()}for(var j=0;j<=3;j++){var z=H*j/3,a=I.P(f[0][0],f[0][1],z),b=I.P(f[1][0],f[1][1],z);g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke()}});
 // رافعة برجية تدور
 var bx=e.x+e.w+.2,by=e.y-.2,base=I.P(bx,by,0),top=I.P(bx,by,H+34);g.strokeStyle='#e2b957';g.lineWidth=3;g.beginPath();g.moveTo(base[0],base[1]);g.lineTo(top[0],top[1]);g.stroke();
 var ang=RM?.6:t*.7,jx=Math.cos(ang)*46,jy=Math.sin(ang)*20;g.lineWidth=3;g.beginPath();g.moveTo(top[0]-jx*.35,top[1]-jy*.35);g.lineTo(top[0]+jx,top[1]+jy);g.stroke();
 var hk=RM?20:20+Math.sin(t*2)*8;g.lineWidth=1;g.beginPath();g.moveTo(top[0]+jx*.85,top[1]+jy*.85);g.lineTo(top[0]+jx*.85,top[1]+jy*.85+hk);g.stroke();g.fillStyle='#c0392b';g.fillRect(top[0]+jx*.85-4,top[1]+jy*.85+hk,8,6);
 // غبار
 if(!RM)for(var k=0;k<4;k++){var a2=(t*.8+k*.25)%1,c=I.P(e.x+e.w/2+(k-1.5)*.5,e.y+e.d,0);g.fillStyle='rgba(210,190,150,'+.28*(1-a2)+')';g.beginPath();g.arc(c[0]+(k-1.5)*10,c[1]-a2*26,6+a2*10,0,7);g.fill()}
 g.restore()}
var EMIT={energy_plant:[[14.7,20.9,44],[15.9,21.1,44]],lumberyard:[[23.4,5.3,34]],factory:[[7.6,11.4,36],[6.8,11.2,30]]};
var CARS=[];function initCars(){CARS=[];var R=I.roads;for(var i=0;i<C.cfg.cars;i++){var r=R[i%4];CARS.push({r:r,u:(i*.37)%1,sp:(.018+.01*(i%3))*(i%2?1:-1),col:['#e2b957','#c0392b','#e8eef0','#2f8f5b','#4a7ab8'][i%5]})}}
function carsLayer(g,dt){CARS.forEach(function(c){if(!RM)c.u=(c.u+c.sp*dt+1)%1;var r=c.r,x=r[0]+(r[2]-r[0])*c.u,y=r[1]+(r[3]-r[1])*c.u,off=c.sp>0?.18:-.18;if(r[0]===r[2])x+=off;else y+=off;var p=I.P(x,y,0);g.fillStyle='rgba(0,0,0,.35)';g.beginPath();g.ellipse(p[0],p[1]+1,8,3.5,0,0,7);g.fill();g.fillStyle=c.col;g.fillRect(p[0]-6,p[1]-7,12,6);g.fillStyle='rgba(255,255,255,.45)';g.fillRect(p[0]-3,p[1]-6,6,2);g.fillStyle='#ffe9a0';g.fillRect(p[0]+(c.sp>0?4:-6),p[1]-5,2,2)})}
function smokeLayer(g,dt,t){if(RM||C.low)return;if(!C.smk||C.smk<t){C.smk=t+.35;Object.keys(EMIT).forEach(function(k){var d=I.ENT[k]?bs(k):{level:hqLv()>=5?1:0};if(!d||(d.level|0)<1)return;EMIT[k].forEach(function(e){var p=I.P(e[0],e[1],e[2]);C.smoke.push({x:p[0],y:p[1],a:1,r:4,vx:.18+Math.random()*.1,vy:-.35})})});}
 C.smoke=C.smoke.filter(function(p){return p.a>0.02});C.smoke.forEach(function(p){p.x+=p.vx*dt*60;p.y+=p.vy*dt*60;p.r+=.07*dt*60;p.a-=.006*dt*60;g.fillStyle='rgba(235,238,245,'+(p.a*.55).toFixed(3)+')';g.beginPath();g.arc(p.x,p.y,p.r,0,7);g.fill()})}
function cloudShadow(g,t){if(RM||C.low)return;for(var i=0;i<3;i++){var x=((t*9+i*700)%(PW+800))-400,y=500+i*220;var r=g.createRadialGradient(x,y,0,x,y,200);r.addColorStop(0,'rgba(5,10,25,.22)');r.addColorStop(1,'rgba(5,10,25,0)');g.fillStyle=r;g.fillRect(x-200,y-100,400,200)}}
function fxLayer(g,t){C.rings=C.rings.filter(function(r){return(r.t+=.025)<1});C.rings.forEach(function(r){g.strokeStyle='rgba(255,220,120,'+(1-r.t)+')';g.lineWidth=6*(1-r.t)+1;g.beginPath();g.ellipse(r.x,r.y,r.t*180,r.t*90,0,0,6.283);g.stroke()});
 C.sp=C.sp.filter(function(p){return(p.l-=.02)>0});C.sp.forEach(function(p){p.x+=p.vx;p.y+=p.vy;p.vy+=.12;g.globalAlpha=p.l;g.fillStyle='#ffd870';g.beginPath();g.arc(p.x,p.y,2.5*p.l+.5,0,6.3);g.fill()});g.globalAlpha=1}
function plot(g,k,e,need){foot(g,e,'rgba(226,185,87,.55)',2,[8,6]);var p=I.P(e.x+e.w/2,e.y+e.d/2,0);g.fillStyle='rgba(10,16,30,.16)';g.beginPath();g.moveTo(p[0],p[1]-0);var q=[I.P(e.x,e.y,0),I.P(e.x+e.w,e.y,0),I.P(e.x+e.w,e.y+e.d,0),I.P(e.x,e.y+e.d,0)];g.moveTo(q[0][0],q[0][1]);q.forEach(function(a){g.lineTo(a[0],a[1])});g.fill();
 if(need){g.fillStyle='#e8d9a6';g.font='800 15px Cairo,sans-serif';g.textAlign='center';g.fillText((C.lang==='ar'?'🔒 قصر ':'🔒 HQ ')+need,p[0],p[1]+5)}}
function ghost(g,code,a){var b=bs(code),s=spr(code,1);g.globalAlpha=a;g.drawImage(s.c,s.x,s.y,s.w,s.h);g.globalAlpha=1}
function draw(ts){if(C.dead)return;C.raf=requestAnimationFrame(draw);if(C.cfg.fps<60&&ts-(C.lt||0)<1000/C.cfg.fps-3)return;C.nd=(C.nd||0)+1;var dtr=ts-(C.lt||ts);var dt=Math.min(.1,(dtr/1000)||.016);C.lt=ts;if(C.q==='auto'&&dtr>0&&dtr<500&&!document.hidden){C.fa=(C.fa||0)+dtr;if(++C.fn>=(C.lv==='low'?40:60)){var av=C.fa/C.fn;C.fa=0;C.fn=0;if(av>(C.lv==='low'?36:26)&&C.lv!=='min'){C.lv=C.lv==='high'?'mid':C.lv==='mid'?'low':'min';C.low=C.lv==='low'||C.lv==='min';C.cfg=CFG[C.lv];C.gnd=null;C.spr={};C.vg=null;LC={};try{resize()}catch(e){}}}}var t=ts/1000,g=C.cx;g.setTransform(C.dpr,0,0,C.dpr,0,0);
 var sk=g.createLinearGradient(0,0,0,C.h);sk.addColorStop(0,'#0e3a4c');sk.addColorStop(1,'#061622');g.fillStyle=sk;g.fillRect(0,0,C.w,C.h);
 if(!C.gnd){C.gnd=I.ground(Math.min(C.cfg.K,1.25),C.low);C.gk=Math.min(C.cfg.K,1.25)}
 if(C.cin>0){C.cin-=.012;var kk=Math.max(0,C.cin),e2=kk*kk;C.view.s=C.tgt*(1+.5*e2);var a=SL.hq;C.view.x=C.w/2-a[0]*C.view.s;C.view.y=TOP+(C.h-TOP-BOT)/2-(a[1]+60)*C.view.s}
 clamp();var v=C.view;g.save();g.translate(v.x,v.y);g.scale(v.s,v.s);g.drawImage(C.gnd,0,0,PW,PH);
 // ظلال السحب + شبه ماء متحرك
 if(!RM&&!C.low){g.strokeStyle='rgba(180,230,240,.10)';g.lineWidth=1.5;for(var i=0;i<14;i++){var wx=(i*173+t*6)%PW,wy=1000+(i%5)*55;g.beginPath();g.moveTo(wx,wy);g.lineTo(wx+26,wy);g.stroke()}}
 var H=hqLv(),qd={};if(C.data&&C.data.queue)C.data.queue.forEach(function(q){qd[q.code]=q});
 order.forEach(function(k){var e=I.ENT[k]||I.DEC[k];if(I.DEC[k]){if(H>=e.hq){var s=spr(k,H);g.drawImage(s.c,s.x,s.y,s.w,s.h)}else plot(g,k,e,e.hq);return}
  var b=bs(k);if(!b){return}var lv=b.level|0;
  if(b.locked){plot(g,k,e,0);ghost(g,k,.34)}else if(lv<1){plot(g,k,e,0);ghost(g,k,.45+.12*Math.sin(t*3))}else{var s=spr(k,lv);var fl=C.flash&&C.flash[k]>0?C.flash[k]:0;g.drawImage(s.c,s.x,s.y,s.w,s.h);if(fl>0){g.globalCompositeOperation='lighter';g.globalAlpha=Math.min(.6,fl*.6);g.drawImage(s.c,s.x,s.y,s.w,s.h);g.globalAlpha=1;g.globalCompositeOperation='source-over';C.flash[k]=fl-.02}}
  if(qd[k])scaffold(g,e,t,0);
  if(C.sel===k||C.hint===k){var pu=.5+.5*Math.sin(t*5);foot(g,e,C.sel===k?'rgba(255,242,176,'+(.7+.3*pu)+')':'rgba(255,212,90,'+(.4+.5*pu)+')',3.5)}});
 carsLayer(g,dt);smokeLayer(g,dt,t);cloudShadow(g,t);fxLayer(g,t);g.restore();
 if(!C.vg||C.vg.width!==C.cv.width||C.vg.height!==C.cv.height){var vc=document.createElement('canvas');vc.width=C.cv.width;vc.height=C.cv.height;var vx=vc.getContext('2d');vx.setTransform(C.dpr,0,0,C.dpr,0,0);var vg=vx.createRadialGradient(C.w/2,C.h/2,Math.min(C.w,C.h)*.45,C.w/2,C.h/2,Math.max(C.w,C.h)*.8);vg.addColorStop(0,'rgba(0,0,0,0)');vg.addColorStop(1,'rgba(2,6,14,.34)');vx.fillStyle=vg;vx.fillRect(0,0,C.w,C.h);C.vg=vc}g.save();g.setTransform(1,0,0,1,0,0);g.drawImage(C.vg,0,0);g.restore();
 rects={};placed=[];if(C.data){Object.keys(SL).sort(function(a,b){return SL[a][1]-SL[b][1]}).forEach(function(k){var p=toS(SL[k]);label(g,k,p[0],p[1],t)})}}
function inPoly(p,x,y){var c=false;for(var i=0,j=p.length-1;i<p.length;j=i++){if((p[i][1]>y)!==(p[j][1]>y)&&x<(p[j][0]-p[i][0])*(y-p[i][1])/(p[j][1]-p[i][1])+p[i][0])c=!c}return c}
function hit(ex,ey){var r=C.cv.getBoundingClientRect(),x=ex-r.left,y=ey-r.top,best=null;Object.keys(rects).forEach(function(k){var q=rects[k];if(x>=q[0]-6&&x<=q[0]+q[2]+6&&y>=q[1]-8&&y<=q[1]+q[3]+8)best=k});if(best)return best;
 var wx=(x-C.view.x)/C.view.s,wy=(y-C.view.y)/C.view.s,bd=-1;Object.keys(I.ENT).forEach(function(k){if(inPoly(I.hit(k),wx,wy)){var e=I.ENT[k],d=e.x+e.y+e.w+e.d;if(d>bd){bd=d;best=k}}});return best}
C.mount=function(cv,onTap){C.cv=cv;C.cx=cv.getContext('2d');C.onTap=onTap;C.dead=false;C.view.init=0;C.flash={};C.smoke=[];C.lt=0;initCars();
 resize();C.tgt=defS();window.addEventListener('resize',resize);
 var P={},pd=0,moved=0,sx0=0;
 cv.onpointerdown=function(e){cv.setPointerCapture(e.pointerId);P[e.pointerId]=[e.clientX,e.clientY];moved=0;C.cin=0};
 cv.onpointermove=function(e){var o=P[e.pointerId];if(!o)return;P[e.pointerId]=[e.clientX,e.clientY];var ks=Object.keys(P);if(ks.length===2){var a=P[ks[0]],b=P[ks[1]],d=Math.hypot(a[0]-b[0],a[1]-b[1]);if(pd){var cx=(a[0]+b[0])/2,cy=(a[1]+b[1])/2-cv.getBoundingClientRect().top,k=d/pd,ns=Math.max(minS(),Math.min(2.4,C.view.s*k)),r=ns/C.view.s;C.view.x=cx-(cx-C.view.x)*r;C.view.y=cy-(cy-C.view.y)*r;C.view.s=ns}pd=d;moved=99}else{C.view.x+=e.clientX-o[0];C.view.y+=e.clientY-o[1];moved+=Math.abs(e.clientX-o[0])+Math.abs(e.clientY-o[1])}};
 cv.onpointerup=function(e){var was=P[e.pointerId];delete P[e.pointerId];pd=0;if(was&&moved<8){var k=hit(e.clientX,e.clientY);if(C.onTap)C.onTap(k||null)}};
 cv.onpointercancel=function(e){delete P[e.pointerId];pd=0};
 cv.onwheel=function(e){var r=cv.getBoundingClientRect(),x=e.clientX-r.left,y=e.clientY-r.top,k=e.deltaY<0?1.1:.9,ns=Math.max(minS(),Math.min(2.4,C.view.s*k)),q=ns/C.view.s;C.view.x=x-(x-C.view.x)*q;C.view.y=y-(y-C.view.y)*q;C.view.s=ns};
 cancelAnimationFrame(C.raf);C.raf=requestAnimationFrame(draw)};
C.unmount=function(){C.dead=true;cancelAnimationFrame(C.raf);window.removeEventListener('resize',resize)};
C.update=function(d){C.data=d;if(d&&d.queue)d.queue.forEach(function(q){q.tot=q.total_s})};
C.select=function(k){C.sel=k};C.focus=function(code){var p=SL[code];if(!p)return;var v=C.view;v.x=C.w/2-p[0]*v.s;v.y=TOP+(C.h-TOP-BOT)/2-p[1]*v.s;clamp()};C.setHint=function(h){C.hint=h};
C.pos=function(code){var p=SL[code];if(!p)return null;var s=toS(p);return[s[0],s[1]]};
C.burst=function(code){var p=SL[code]||SL.hq;C.flash=C.flash||{};C.flash[code]=1;C.rings.push({x:p[0],y:p[1]+60,t:0});for(var i=0;i<30;i++){var a=Math.random()*6.28,sp=1+Math.random()*3;C.sp.push({x:p[0],y:p[1],vx:Math.cos(a)*sp,vy:Math.sin(a)*sp-1.5,l:1})}};
C.cinematic=function(){C.cin=1};
window.City1=window.City0||window.City;window.City=C;
})();
