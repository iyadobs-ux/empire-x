/* EMPIRE X 2.0 — مدينة 2.5D سينمائية (Canvas إجرائي). تعرض بيانات الخادم فقط: المبنى/المستوى/الطابور/معدل الإنتاج. */
(function(){
var W=1000,YO=260,H=800+YO,R=Scene.rng;
var PL={hq:{x:500,y:340,s:1.35,nm:'hq'},treasury:{x:735,y:395,s:1},warehouse:{x:262,y:392,s:1},farm:{x:195,y:560,s:1},lumberyard:{x:105,y:420,s:1},quarry:{x:872,y:520,s:1},mine:{x:850,y:392,s:1},energy_plant:{x:640,y:600,s:1},water_well:{x:380,y:610,s:.9},pharmacy:{x:320,y:300,s:.95},market:{x:700,y:268,s:1},barracks:{x:140,y:300,s:1}};
var HIT={hq:[-120,-215,120,20],treasury:[-70,-120,70,20],warehouse:[-85,-100,85,18],farm:[-90,-120,90,20],lumberyard:[-75,-95,75,20],quarry:[-85,-110,85,20],mine:[-80,-105,80,20],energy_plant:[-80,-120,80,20],water_well:[-60,-90,60,18],pharmacy:[-70,-100,70,20],market:[-85,-100,85,20],barracks:[-85,-105,85,20]};
var C={cv:null,cx:null,dpr:1,data:null,sel:null,hint:null,view:{s:1,x:0,y:0,min:.5,max:3},cache:{},stat:null,front:null,parts:[],people:[],fl:[],onTap:null,dead:false,lang:'ar',t0:0,enter:0,low:false,flash:{},sizes:{},cfg:null,lv:'mid',lastT:0,fa:0,fc:0};
var Q={low:{dpr:1,K:1,fps:30,ppl:5,fx:0},mid:{dpr:1.5,K:1.3,fps:60,ppl:9,fx:1},high:{dpr:2,K:2,fps:60,ppl:14,fx:2}};
function sh(h,f){var n=parseInt(h.slice(1),16),r=Math.min(255,(n>>16)*f|0),g=Math.min(255,(n>>8&255)*f|0),b=Math.min(255,(n&255)*f|0);return'rgb('+r+','+g+','+b+')'}
function lg(x,x0,y0,x1,y1,a,b){var g=x.createLinearGradient(x0,y0,x1,y1);g.addColorStop(0,a);g.addColorStop(1,b);return g}
function brick(x,X,Y,w,h,base,rows){x.fillStyle=lg(x,X,Y,X+w,Y,sh(base,1.12),sh(base,.8));x.fillRect(X,Y,w,h);x.strokeStyle='rgba(0,0,0,.16)';x.lineWidth=.8;var rh=h/(rows||6);for(var i=1;i<(rows||6);i++){x.beginPath();x.moveTo(X,Y+i*rh);x.lineTo(X+w,Y+i*rh);x.stroke();for(var k=(i%2)*10;k<w;k+=20){x.beginPath();x.moveTo(X+k,Y+(i-1)*rh);x.lineTo(X+k,Y+i*rh);x.stroke()}}x.fillStyle='rgba(0,0,0,.22)';x.fillRect(X,Y+h-3,w,3)}
function roof(x,X,Y,w,h,col,over){x.fillStyle=lg(x,X,Y,X,Y+h,sh(col,1.25),sh(col,.75));x.beginPath();x.moveTo(X-(over||6),Y+h);x.lineTo(X+w*.18,Y);x.lineTo(X+w*.82,Y);x.lineTo(X+w+(over||6),Y+h);x.closePath();x.fill();x.strokeStyle='rgba(0,0,0,.22)';x.lineWidth=.8;for(var i=1;i<5;i++){var yy=Y+h*i/5,k=(over||6)*i/5;x.beginPath();x.moveTo(X-k+ (w*.18*(1-i/5)) *0,yy);x.lineTo(X+w+k-(w*.18*(1-i/5))*0,yy);x.stroke()}x.fillStyle='rgba(255,255,255,.12)';x.beginPath();x.moveTo(X+w*.18,Y);x.lineTo(X+w*.5,Y);x.lineTo(X+w*.5,Y+h);x.lineTo(X-6,Y+h);x.fill()}
function cone(x,cx,by,w,h,col){x.fillStyle=lg(x,cx-w/2,0,cx+w/2,0,sh(col,1.3),sh(col,.65));x.beginPath();x.moveTo(cx-w/2-3,by);x.lineTo(cx,by-h);x.lineTo(cx+w/2+3,by);x.closePath();x.fill();x.fillStyle='#e8c766';x.beginPath();x.arc(cx,by-h-2,2.5,0,7);x.fill()}
function tower(x,cx,by,w,h,wall,rcol,rh){x.fillStyle=lg(x,cx-w/2,0,cx+w/2,0,sh(wall,1.18),sh(wall,.7));x.fillRect(cx-w/2,by-h,w,h);x.strokeStyle='rgba(0,0,0,.15)';for(var y=by-h+8;y<by;y+=9){x.beginPath();x.moveTo(cx-w/2,y);x.lineTo(cx+w/2,y);x.stroke()}x.fillStyle='#4a3a2a';x.fillRect(cx-w/2-2,by-h-3,w+4,5);win(x,cx,by-h*.55,w*.22,w*.34);if(h>60)win(x,cx,by-h*.8,w*.22,w*.34);cone(x,cx,by-h-3,w+8,rh||w*1.1,rcol)}
function win(x,cx,cy,w,h){x.fillStyle='#ffd27a';x.beginPath();x.moveTo(cx-w/2,cy+h/2);x.lineTo(cx-w/2,cy-h/4);x.arc(cx,cy-h/4,w/2,Math.PI,0);x.lineTo(cx+w/2,cy+h/2);x.fill();x.strokeStyle='#3a2a1a';x.lineWidth=1;x.stroke();x.fillStyle='rgba(255,255,255,.35)';x.fillRect(cx-.5,cy-h/2,1,h)}
function door(x,cx,by,w,h,glow){x.fillStyle='#1a1008';x.beginPath();x.moveTo(cx-w/2,by);x.lineTo(cx-w/2,by-h+w/2);x.arc(cx,by-h+w/2,w/2,Math.PI,0);x.lineTo(cx+w/2,by);x.fill();if(glow){var g=x.createRadialGradient(cx,by-h/2,1,cx,by-h/2,w);g.addColorStop(0,'rgba(255,190,90,.8)');g.addColorStop(1,'rgba(255,190,90,0)');x.fillStyle=g;x.fillRect(cx-w,by-h,w*2,h)}x.strokeStyle='#8a6a22';x.lineWidth=2;x.beginPath();x.moveTo(cx-w/2,by);x.lineTo(cx-w/2,by-h+w/2);x.arc(cx,by-h+w/2,w/2,Math.PI,0);x.lineTo(cx+w/2,by);x.stroke()}
function shadow(x,cx,by,w){var g=x.createRadialGradient(cx+8,by,2,cx+8,by,w);g.addColorStop(0,'rgba(0,0,0,.45)');g.addColorStop(1,'rgba(0,0,0,0)');x.save();x.translate(0,by);x.scale(1,.28);x.translate(0,-by);x.fillStyle=g;x.beginPath();x.arc(cx+8,by,w,0,7);x.fill();x.restore()}
function crate(x,X,Y,s){x.fillStyle=lg(x,X,Y,X,Y+s,'#c99a5a','#8a5f2b');x.fillRect(X,Y,s,s);x.strokeStyle='#4a2c12';x.lineWidth=1.2;x.strokeRect(X,Y,s,s);x.beginPath();x.moveTo(X,Y);x.lineTo(X+s,Y+s);x.moveTo(X+s,Y);x.lineTo(X,Y+s);x.stroke()}
// ---- مبانٍ (تُرسم مرة لكل مستوى) ----
var TIER=function(l){return l>=11?2:l>=6?1:0};
var DRAW={
hq:function(x,l,w,by){var t=TIER(l),cx=w/2,wall=['#b9a27a','#cdbb94','#e0d2ae'][t],rc=['#7a4a2a','#1f6b4a','#1f7a56'][t],n=Math.min(5,2+((l/4)|0));
 shadow(x,cx,by,150);brick(x,cx-120,by-60,240,60,wall,5);for(var i=0;i<n;i++){var tx=cx-105+i*(210/(n-1||1));tower(x,tx,by-54,28,60+((i%2)*26)+t*8,wall,rc,40)}
 brick(x,cx-72,by-125,144,80,wall,7);x.fillStyle=lg(x,0,by-170,0,by-120,sh(rc,1.2),sh(rc,.7));x.beginPath();x.moveTo(cx-84,by-125);x.lineTo(cx-52,by-168);x.lineTo(cx+52,by-168);x.lineTo(cx+84,by-125);x.fill();
 tower(x,cx-52,by-125,26,72,wall,rc,44);tower(x,cx+52,by-125,26,72,wall,rc,44);brick(x,cx-34,by-190,68,68,wall,6);
 // قبة/برج مركزي
 x.fillStyle=lg(x,cx-34,0,cx+34,0,sh(rc,1.4),sh(rc,.6));x.beginPath();x.moveTo(cx-40,by-190);x.quadraticCurveTo(cx,by-290-t*8,cx+40,by-190);x.fill();x.fillStyle='#e8c766';x.fillRect(cx-1.5,by-262-t*8,3,32);
 if(t>0){x.strokeStyle='#e8c766';x.lineWidth=2;x.strokeRect(cx-36,by-192,72,3)}win(x,cx,by-160,14,24);win(x,cx-20,by-152,10,18);win(x,cx+20,by-152,10,18);
 door(x,cx,by,40,46,true);for(var s=0;s<4;s++){x.fillStyle=sh('#9a9588',1-s*.05);x.fillRect(cx-30-s*5,by+s*4,60+s*10,4)}
 x.fillStyle='#1f7a46';x.fillRect(cx-9,by-110,18,40);x.fillStyle='#f1d77a';x.font='bold 18px Lalezar,serif';x.textAlign='center';x.fillText('X',cx,by-83);
 for(var k=-1;k<=1;k+=2)for(var j=0;j<2;j++)win(x,cx+k*(86+j*22),by-34,10,18)},
treasury:function(x,l,w,by){var t=TIER(l),cx=w/2,wall=['#c9b78a','#e0d0a2','#efe2bd'][t];shadow(x,cx,by,90);brick(x,cx-62,by-62,124,62,wall,5);
 for(var i=0;i<5;i++){var px=cx-52+i*26;x.fillStyle=lg(x,px-6,0,px+6,0,'#f4ecd2','#a89a74');x.fillRect(px-6,by-60,12,58)}
 x.fillStyle=sh(wall,.8);x.beginPath();x.moveTo(cx-72,by-62);x.lineTo(cx,by-92);x.lineTo(cx+72,by-62);x.fill();x.fillStyle=lg(x,0,by-130,0,by-80,'#fff3b0','#a67c12');x.beginPath();x.moveTo(cx-34,by-84);x.quadraticCurveTo(cx,by-150-t*6,cx+34,by-84);x.fill();x.strokeStyle='#6b4a08';x.lineWidth=1.2;x.stroke();
 x.fillStyle='#e8c766';x.beginPath();x.arc(cx,by-122-t*6,3,0,7);x.fill();door(x,cx,by,26,36,true);x.fillStyle='#f1d77a';x.beginPath();x.arc(cx,by-72,6,0,7);x.fill()},
warehouse:function(x,l,w,by){var t=TIER(l),cx=w/2,wall=['#9a7a4e','#b09468','#c4ac82'][t];shadow(x,cx,by,100);brick(x,cx-72,by-54,144,54,wall,6);roof(x,cx-72,by-96,144,44,['#7a3a2a','#8a4a30','#3a6a50'][t],10);
 door(x,cx-28,by,34,38,false);door(x,cx+28,by,34,38,false);x.strokeStyle='#4a2c12';x.lineWidth=2;[-28,28].forEach(function(o){x.beginPath();x.moveTo(cx+o,by-38);x.lineTo(cx+o,by);x.moveTo(cx+o-17,by-20);x.lineTo(cx+o+17,by-20);x.stroke()});
 crate(x,cx-92,by-26,22);crate(x,cx-70,by-20,18);crate(x,cx+78,by-24,24);x.fillStyle='#6a4a22';x.fillRect(cx+86,by-12,14,12);x.fillRect(cx+102,by-10,12,10)},
farm:function(x,l,w,by){var t=TIER(l),cx=w/2,wall=['#cdb88a','#d8c79c','#e6d8b4'][t];shadow(x,cx,by,90);
 brick(x,cx-50,by-44,100,44,wall,4);roof(x,cx-50,by-84,100,42,['#a8552a','#a8452a','#2a6a8a'][t],8);door(x,cx-16,by,22,30,true);win(x,cx+22,by-24,12,16);
 // طاحونة
 var mx=cx+62;x.fillStyle=lg(x,mx-14,0,mx+14,0,'#e8dcc0','#9a8a68');x.beginPath();x.moveTo(mx-16,by);x.lineTo(mx-9,by-74);x.lineTo(mx+9,by-74);x.lineTo(mx+16,by);x.fill();cone(x,mx,by-74,26,22,'#8a4a2a');
 // صوامع وسياج
 x.strokeStyle='#6a4a22';x.lineWidth=2;for(var i=0;i<7;i++){x.beginPath();x.moveTo(cx-90+i*10,by+4);x.lineTo(cx-90+i*10,by-8);x.stroke()}x.beginPath();x.moveTo(cx-90,by-4);x.lineTo(cx-30,by-4);x.stroke();
 x.fillStyle='#e3c050';for(var h=0;h<3;h++){x.beginPath();x.ellipse(cx-70+h*14,by+10,8,5,0,0,7);x.fill();x.strokeStyle='#8a6a22';x.lineWidth=1;x.stroke()}},
lumberyard:function(x,l,w,by){var t=TIER(l),cx=w/2;shadow(x,cx,by,80);var wall=['#8a5f3a','#9a7048','#b08a5a'][t];x.fillStyle=lg(x,cx-48,by-40,cx-48,by,sh(wall,1.2),sh(wall,.7));x.fillRect(cx-48,by-40,96,40);x.strokeStyle='rgba(0,0,0,.35)';x.lineWidth=1.4;for(var i=0;i<6;i++){x.beginPath();x.moveTo(cx-48,by-6-i*6.5);x.lineTo(cx+48,by-6-i*6.5);x.stroke()}
 roof(x,cx-48,by-76,96,38,['#5a3a1e','#6a4a2a','#3a5a3a'][t],8);door(x,cx-12,by,20,28,true);
 // أكوام جذوع
 for(var r=0;r<3;r++)for(var k=0;k<4-r;k++){var lx=cx+52+k*13+r*6,ly=by-6-r*11;x.fillStyle='#8a5a2b';x.beginPath();x.ellipse(lx,ly,6,6,0,0,7);x.fill();x.fillStyle='#e6bd86';x.beginPath();x.ellipse(lx-1,ly,4.4,5,0,0,7);x.fill();x.strokeStyle='#7a4a1a';x.lineWidth=.8;x.beginPath();x.arc(lx-1,ly,2.2,0,7);x.stroke()}
 // منشار/جذع
 x.fillStyle='#6a4a22';x.fillRect(cx-86,by-14,34,8);x.fillStyle='#c9ced4';x.beginPath();x.arc(cx-64,by-24,12,0,7);x.fill();x.strokeStyle='#5d6772';x.lineWidth=1.5;x.stroke()},
energy_plant:function(x,l,w,by){var t=TIER(l),cx=w/2;shadow(x,cx,by,100);brick(x,cx-70,by-50,140,50,['#7d8794','#8d98a6','#a3aebb'][t],5);
 for(var i=0;i<2;i++){var px=cx-40+i*50;x.fillStyle=lg(x,px-14,0,px+14,0,'#c9ced6','#6e7580');x.beginPath();x.moveTo(px-16,by-50);x.lineTo(px-10,by-118);x.lineTo(px+10,by-118);x.lineTo(px+16,by-50);x.fill()}
 x.fillStyle='#f1d77a';x.beginPath();x.moveTo(cx+52,by-96);x.lineTo(cx+40,by-70);x.lineTo(cx+50,by-70);x.lineTo(cx+44,by-48);x.lineTo(cx+62,by-76);x.lineTo(cx+52,by-76);x.closePath();x.fill();door(x,cx,by,24,32,false)},
water_well:function(x,l,w,by){var t=TIER(l),cx=w/2;shadow(x,cx,by,80);x.fillStyle=lg(x,cx-40,0,cx+40,0,'#a9a39a','#6e695f');x.beginPath();x.ellipse(cx,by-22,40,16,0,0,7);x.fill();x.fillStyle=lg(x,0,by-22,0,by,'#9c968c','#6a655b');x.fillRect(cx-40,by-22,80,22);
 x.fillStyle='#2f7fb8';x.beginPath();x.ellipse(cx,by-24,32,11,0,0,7);x.fill();x.fillStyle='#7b5230';x.fillRect(cx-38,by-80,6,58);x.fillRect(cx+32,by-80,6,58);roof(x,cx-48,by-104,96,28,['#7a3a2a','#8a4a30','#3a6a50'][t],6)},
pharmacy:function(x,l,w,by){var t=TIER(l),cx=w/2,wall=['#d9d2c2','#e8e2d2','#f2eee2'][t];shadow(x,cx,by,90);brick(x,cx-62,by-64,124,64,wall,4);roof(x,cx-62,by-100,124,38,['#2f7a62','#3a8a70','#46a082'][t],8);
 x.fillStyle='#f4f4f0';x.beginPath();x.arc(cx,by-72,15,0,7);x.fill();x.fillStyle='#1f7a46';x.fillRect(cx-3,by-84,6,24);x.fillRect(cx-12,by-75,24,6);door(x,cx,by,26,36,true);win(x,cx-44,by-44,12,18);win(x,cx+44,by-44,12,18)},
market:function(x,l,w,by){var t=TIER(l),cx=w/2;shadow(x,cx,by,110);for(var i=0;i<3;i++){var px=cx-78+i*52;x.fillStyle=['#a33a2a','#e8c766','#1f7a46'][i];x.beginPath();x.moveTo(px,by-70);x.lineTo(px+50,by-70);x.lineTo(px+56,by-48);x.lineTo(px-6,by-48);x.fill();
 x.fillStyle='#6b4a28';x.fillRect(px+2,by-48,4,48);x.fillRect(px+44,by-48,4,48);x.fillStyle=lg(x,0,by-26,0,by-8,'#b88a52','#7a5a30');x.fillRect(px-4,by-26,58,18);x.fillStyle=['#d94f3a','#f1d77a','#8ac060'][i];x.beginPath();x.arc(px+16,by-30,5,0,7);x.arc(px+34,by-30,5,0,7);x.fill()}},
barracks:function(x,l,w,by){var t=TIER(l),cx=w/2,wall=['#7c6b58','#8e7c66','#a28f78'][t];shadow(x,cx,by,100);brick(x,cx-72,by-58,144,58,wall,6);roof(x,cx-72,by-92,144,36,['#5a3a2a','#6a4630','#7a3030'][t],8);
 x.fillStyle='#3a4a6a';x.fillRect(cx-3,by-132,4,42);x.fillStyle='#a33a2a';x.beginPath();x.moveTo(cx+1,by-132);x.lineTo(cx+28,by-122);x.lineTo(cx+1,by-112);x.fill();door(x,cx,by,30,38,true);win(x,cx-52,by-36,10,16);win(x,cx+52,by-36,10,16)},
quarry:function(x,l,w,by){var t=TIER(l),cx=w/2;shadow(x,cx,by,100);
 x.fillStyle=lg(x,0,by-92,0,by,'#b8b8b0','#6a6a64');x.beginPath();x.moveTo(cx-90,by);x.lineTo(cx-70,by-60);x.lineTo(cx-30,by-92);x.lineTo(cx+10,by-70);x.lineTo(cx+50,by-96);x.lineTo(cx+92,by-40);x.lineTo(cx+90,by);x.fill();
 x.fillStyle='rgba(0,0,0,.18)';x.beginPath();x.moveTo(cx+10,by-70);x.lineTo(cx+50,by-96);x.lineTo(cx+92,by-40);x.lineTo(cx+90,by);x.lineTo(cx+20,by);x.fill();
 x.strokeStyle='rgba(0,0,0,.28)';x.lineWidth=1.2;for(var i=0;i<4;i++){x.beginPath();x.moveTo(cx-80+i*10,by-14-i*14);x.lineTo(cx+70-i*8,by-14-i*14);x.stroke()}
 x.fillStyle='#d9d9d2';x.fillRect(cx-60,by-16,26,16);x.fillRect(cx-30,by-10,20,10);x.fillStyle='#a9a9a2';x.fillRect(cx-60,by-16,26,4);
 // رافعة
 x.strokeStyle='#5a3a1e';x.lineWidth=4;x.beginPath();x.moveTo(cx+40,by);x.lineTo(cx+40,by-78);x.lineTo(cx+8,by-62);x.stroke();x.lineWidth=1.5;x.beginPath();x.moveTo(cx+8,by-62);x.lineTo(cx+8,by-34);x.stroke();x.fillStyle='#b8b8b0';x.fillRect(cx+1,by-34,14,10)},
mine:function(x,l,w,by){var t=TIER(l),cx=w/2;shadow(x,cx,by,100);x.fillStyle=lg(x,0,by-100,0,by,'#8b8f9a','#3d424d');x.beginPath();x.moveTo(cx-95,by);x.lineTo(cx-60,by-70);x.lineTo(cx-10,by-104);x.lineTo(cx+36,by-76);x.lineTo(cx+95,by);x.fill();
 x.fillStyle='rgba(255,255,255,.55)';x.beginPath();x.moveTo(cx-10,by-104);x.lineTo(cx+6,by-82);x.lineTo(cx-4,by-88);x.lineTo(cx-14,by-80);x.lineTo(cx-24,by-90);x.fill();
 x.fillStyle='#0d0f14';x.beginPath();x.moveTo(cx-26,by);x.lineTo(cx-26,by-34);x.quadraticCurveTo(cx,by-54,cx+26,by-34);x.lineTo(cx+26,by);x.fill();var g=x.createRadialGradient(cx,by-14,2,cx,by-14,28);g.addColorStop(0,'rgba(255,170,70,.5)');g.addColorStop(1,'rgba(255,170,70,0)');x.fillStyle=g;x.fillRect(cx-30,by-44,60,50);
 x.strokeStyle='#6a4a22';x.lineWidth=5;x.beginPath();x.moveTo(cx-28,by);x.lineTo(cx-28,by-36);x.lineTo(cx+28,by-36);x.lineTo(cx+28,by);x.stroke();
 x.strokeStyle='#4a4f5a';x.lineWidth=3;x.beginPath();x.moveTo(cx-16,by+2);x.lineTo(cx-60,by+16);x.moveTo(cx+16,by+2);x.lineTo(cx-10,by+16);x.stroke();x.fillStyle='#6a6f7a';x.fillRect(cx-70,by+2,26,12);x.fillStyle='#c9ced4';x.fillRect(cx-68,by,22,5)}
};
function sprite(code,l){var k=code+':'+Math.max(1,l|0);if(C.cache[k])return C.cache[k];var w=280,h=300,K=C.cfg.K,c=Scene.mkCanvas(w*K,h*K),x=c.getContext('2d');x.scale(K,K);DRAW[code](x,Math.max(1,l|0),w,h-14);return C.cache[k]={c:c,w:w,h:h,by:h-14,K:K}}
// ---- ثابت: سماء + أرض + طرق + أسوار + أشجار ----
function ellipsePt(a,rx,ry,cx,cy){return[cx+rx*Math.cos(a),cy+ry*Math.sin(a)]}
function buildStatic(){
 var K=C.cfg.K,back=Scene.mkCanvas(W*K,H*K),bx=back.getContext('2d');bx.scale(K,K);var r=R(21);bx.fillStyle='#04061a';bx.fillRect(0,0,W,YO+20);bx.fillStyle='#fff';for(var si=0;si<90;si++){bx.globalAlpha=r()*.8;bx.fillRect(r()*W,r()*YO,1.4,1.4)}bx.globalAlpha=1;bx.translate(0,YO);
 var sky=bx.createLinearGradient(0,-YO,0,230);sky.addColorStop(0,'#04061a');sky.addColorStop(.38,'#141a42');sky.addColorStop(.62,'#5a3a70');sky.addColorStop(.85,'#e0705e');sky.addColorStop(1,'#ffc47e');bx.fillStyle=sky;bx.fillRect(0,-YO,W,YO+260);
 var sun=bx.createRadialGradient(760,170,2,760,170,260);sun.addColorStop(0,'rgba(255,240,190,1)');sun.addColorStop(.1,'rgba(255,200,120,.8)');sun.addColorStop(1,'rgba(255,140,90,0)');bx.fillStyle=sun;bx.fillRect(0,0,W,300);
 bx.save();bx.beginPath();bx.rect(0,0,W,300);bx.clip();Scene.ridge(bx,W,300,205,115,31,'#5a3f70','#2a2552',true,'rgba(255,190,120,.5)');Scene.ridge(bx,W,300,235,72,47,'#35305a','#1c2142',false,'rgba(255,170,110,.35)');Scene.ridge(bx,W,330,262,46,59,'#1f3a3a','#10242a',false,null);bx.restore();
 // أرض
 var gr=bx.createLinearGradient(0,235,0,H);gr.addColorStop(0,'#5d8a3c');gr.addColorStop(.35,'#4a7a32');gr.addColorStop(1,'#2e5a28');bx.fillStyle=gr;bx.beginPath();bx.moveTo(0,262);bx.quadraticCurveTo(250,232,500,250);bx.quadraticCurveTo(760,232,W,262);bx.lineTo(W,H);bx.lineTo(0,H);bx.fill();
 for(var i=0;i<170;i++){var px=r()*W,py=270+r()*(H-270),rr=20+r()*60;bx.fillStyle=r()<.5?'rgba(150,200,80,.10)':'rgba(10,50,20,.12)';bx.beginPath();bx.ellipse(px,py,rr,rr*.38,0,0,7);bx.fill()}
 // سور خلفي
 var cx0=500,cy0=500,rx=470,ry=250;
 function wallSeg(a0,a1,front){var N=26;for(var i=0;i<N;i++){var a=a0+(a1-a0)*i/N,b=a0+(a1-a0)*(i+1)/N,p=ellipsePt(a,rx,ry,cx0,cy0),q=ellipsePt(b,rx,ry,cx0,cy0);var hgt=34;bx.fillStyle=lg(bx,p[0],p[1]-hgt,p[0],p[1],'#cbbf9c','#8f8366');bx.beginPath();bx.moveTo(p[0],p[1]);bx.lineTo(q[0],q[1]);bx.lineTo(q[0],q[1]-hgt);bx.lineTo(p[0],p[1]-hgt);bx.fill();bx.strokeStyle='rgba(0,0,0,.2)';bx.lineWidth=.8;bx.beginPath();bx.moveTo(p[0],p[1]-hgt/2);bx.lineTo(q[0],q[1]-hgt/2);bx.stroke();bx.fillStyle='#d8cdac';bx.fillRect(p[0]-4,p[1]-hgt-8,8,8)}
  for(var k=0;k<=N;k+=5){var a2=a0+(a1-a0)*k/N,pt=ellipsePt(a2,rx,ry,cx0,cy0);bx.fillStyle=lg(bx,pt[0]-12,0,pt[0]+12,0,'#d4c8a4','#7f7458');bx.fillRect(pt[0]-12,pt[1]-70,24,70);bx.fillStyle='#1f6b4a';bx.beginPath();bx.moveTo(pt[0]-16,pt[1]-70);bx.lineTo(pt[0],pt[1]-100);bx.lineTo(pt[0]+16,pt[1]-70);bx.fill();win(bx,pt[0],pt[1]-45,7,12)}}
 wallSeg(Math.PI,Math.PI*2,false);
 // مسارات حجرية
 function road(pts,wd){bx.lineCap='round';bx.lineJoin='round';[[wd+6,'#6f6650'],[wd,'#c9bb94'],[wd*.55,'#d8ccaa']].forEach(function(s){bx.lineWidth=s[0];bx.strokeStyle=s[1];bx.beginPath();bx.moveTo(pts[0][0],pts[0][1]);for(var i=1;i<pts.length;i++){var m=[(pts[i-1][0]+pts[i][0])/2,(pts[i-1][1]+pts[i][1])/2];bx.quadraticCurveTo(pts[i-1][0],pts[i-1][1],m[0],m[1])}bx.lineTo(pts[pts.length-1][0],pts[pts.length-1][1]);bx.stroke()})}
 var plaza=[470,585];Object.keys(PL).forEach(function(k){var p=PL[k];road([[plaza[0],plaza[1]-10],[(plaza[0]+p.x)/2+(k==='farm'?-30:20),(plaza[1]+p.y)/2+12],[p.x,p.y+6]],k==='hq'?26:16)});road([[500,760],[490,700],[plaza[0],plaza[1]+20]],34);
 // ساحة + نافورة
 bx.fillStyle='#bfb18a';bx.beginPath();bx.ellipse(plaza[0],plaza[1],96,44,0,0,7);bx.fill();bx.strokeStyle='#6f6650';bx.lineWidth=3;bx.stroke();bx.strokeStyle='rgba(0,0,0,.14)';bx.lineWidth=1;for(var a=0;a<18;a++){bx.beginPath();bx.ellipse(plaza[0],plaza[1],96-a*4,44-a*1.9,0,0,7);bx.stroke()}
 bx.fillStyle='#a79a74';bx.beginPath();bx.ellipse(plaza[0],plaza[1]+4,34,15,0,0,7);bx.fill();bx.fillStyle='#4fa6d9';bx.beginPath();bx.ellipse(plaza[0],plaza[1]+1,28,12,0,0,7);bx.fill();bx.fillStyle='#d8ccaa';bx.fillRect(plaza[0]-5,plaza[1]-26,10,26);bx.beginPath();bx.ellipse(plaza[0],plaza[1]-26,14,5,0,0,7);bx.fill();
 // حقول المزرعة
 var fx=PL.farm.x-90,fy=PL.farm.y+14;for(var row=0;row<4;row++){for(var col=0;col<3;col++){bx.save();bx.translate(fx-40+col*66+row*14,fy+row*18);bx.fillStyle=['#e3c050','#8ab84a','#c99a3a'][(row+col)%3];bx.beginPath();bx.moveTo(0,0);bx.lineTo(54,-8);bx.lineTo(62,10);bx.lineTo(8,18);bx.fill();bx.strokeStyle='rgba(0,0,0,.2)';for(var l=1;l<5;l++){bx.beginPath();bx.moveTo(l*11,l*-1.6+2);bx.lineTo(l*11+8,l*-1.6+20);bx.stroke()}bx.restore()}}
 // صخور حول المحجر والجبل خلف المنجم
 function rock(x0,y0,s){bx.fillStyle=lg(bx,x0,y0-s,x0,y0,'#a8a8a0','#62625c');bx.beginPath();bx.moveTo(x0-s,y0);bx.lineTo(x0-s*.6,y0-s*.8);bx.lineTo(x0+s*.2,y0-s);bx.lineTo(x0+s,y0-s*.3);bx.lineTo(x0+s*.9,y0);bx.fill();bx.fillStyle='rgba(0,0,0,.2)';bx.beginPath();bx.moveTo(x0+s*.2,y0-s);bx.lineTo(x0+s,y0-s*.3);bx.lineTo(x0+s*.9,y0);bx.lineTo(x0+s*.3,y0);bx.fill()}
 function house(x0,y0,sc,col,rc){bx.save();bx.translate(x0,y0);bx.scale(sc,sc);var g=bx.createRadialGradient(8,2,2,8,2,34);g.addColorStop(0,'rgba(0,0,0,.4)');g.addColorStop(1,'rgba(0,0,0,0)');bx.fillStyle=g;bx.beginPath();bx.ellipse(8,2,34,10,0,0,7);bx.fill();brick(bx,-20,-26,40,26,col,3);roof(bx,-20,-48,40,24,rc,5);bx.fillStyle='#ffd27a';bx.fillRect(-4,-18,8,10);bx.fillStyle='#4a2c12';bx.fillRect(8,-16,6,16);bx.restore()}
 [[345,575,1,'#d8c79c','#a8452a'],[612,650,1.05,'#cdb88a','#7a4a2a'],[372,655,.95,'#e0d2ae','#a8452a'],[650,505,.9,'#cdb88a','#2a6a8a'],[565,440,.85,'#d8c79c','#a8452a'],[395,470,.9,'#e0d2ae','#7a4a2a'],[300,500,.85,'#cdb88a','#a8452a'],[690,455,.85,'#d8c79c','#7a4a2a'],[555,710,.9,'#cdb88a','#a8452a'],[420,705,.9,'#e0d2ae','#a8452a']].forEach(function(h){house(h[0],h[1],h[2],h[3],h[4])});
 // ثكنة (زخرفية) وساحة عرض
 bx.save();bx.translate(700,610);bx.fillStyle='rgba(0,0,0,.35)';bx.beginPath();bx.ellipse(8,4,80,16,0,0,7);bx.fill();brick(bx,-62,-46,124,46,'#a89878',5);roof(bx,-62,-80,124,36,'#8a3a2a',8);door(bx,0,0,28,34,true);bx.fillStyle='#c0392b';bx.fillRect(-52,-36,10,22);bx.fillRect(42,-36,10,22);bx.restore();
 for(var q=0;q<9;q++)rock(930+r()*60-30,430+q*28+r()*10,14+r()*16);for(var q2=0;q2<4;q2++)rock(790+q2*50,450+r()*10,10+r()*10);
 // الشجر الخلفي
 for(var t=0;t<70;t++){var tx=r()*W,ty=268+r()*60;if(tx>360&&tx<640&&ty>250)continue;Scene.pine(bx,tx,ty,26+r()*18,'#2f7a4a','#164a2e')}
 var front=Scene.mkCanvas(W*K,H*K),fx2=front.getContext('2d');fx2.scale(K,K);fx2.translate(0,YO);var oldbx=bx;bx=fx2;wallSeg(0,Math.PI,true);
 // بوابة
 var gp=ellipsePt(Math.PI/2,rx,ry,cx0,cy0);fx2.fillStyle=lg(fx2,gp[0]-60,0,gp[0]+60,0,'#d4c8a4','#7f7458');fx2.fillRect(gp[0]-58,gp[1]-84,116,84);fx2.fillStyle='#1f6b4a';[-1,1].forEach(function(s){fx2.beginPath();fx2.moveTo(gp[0]+s*58-18,gp[1]-84);fx2.lineTo(gp[0]+s*58,gp[1]-120);fx2.lineTo(gp[0]+s*58+18,gp[1]-84);fx2.fill()});door(fx2,gp[0],gp[1],54,66,true);fx2.fillStyle='#1f7a46';fx2.fillRect(gp[0]-10,gp[1]-80,20,26);fx2.fillStyle='#f1d77a';fx2.font='bold 16px Lalezar,serif';fx2.textAlign='center';fx2.fillText('X',gp[0],gp[1]-60);
 // أشجار أمامية وشجيرات
 for(var f=0;f<26;f++){var ex=r()<.5?r()*220:780+r()*220,ey=620+r()*170;Scene.pine(fx2,ex,ey,50+r()*40,'#2f7a4a','#12402a')}
 var shade=fx2.createLinearGradient(0,H*.8,0,H);shade.addColorStop(0,'rgba(0,0,0,0)');shade.addColorStop(1,'rgba(0,0,0,.45)');fx2.fillStyle=shade;fx2.fillRect(0,H*.8,W,H*.2);
 C.stat=back;C.front=front;C.K=K}
function pathPoints(){return[[[500,740],[470,600],[262,420],[195,580],[470,600],[735,430],[850,430],[470,600]],[[470,590],[600,560],[690,600],[620,640],[540,620]]]}
function initPeople(){C.people=[];var P=pathPoints()[0],r=R(3);for(var i=0;i<C.cfg.ppl;i++)C.people.push({k:0,p:(r()*P.length)|0,u:r(),sp:.12+r()*.08,col:['#c9873a','#4a7ab8','#a8484a','#6a9a52'][i%4],kind:'c'});
 for(var s=0;s<C.cfg.ppl;s++)C.people.push({k:1,row:(s/4)|0,col2:s%4,kind:'s'})}
function figure(x,X,Y,col,t,sc,soldier){var b=Math.sin(t*9+X)*1.2;x.fillStyle='rgba(0,0,0,.3)';x.beginPath();x.ellipse(X,Y,5*sc,2*sc,0,0,7);x.fill();x.fillStyle=col;x.fillRect(X-3*sc,Y-12*sc+b,6*sc,8*sc);x.fillStyle=soldier?'#9aa0aa':'#e8c8a0';x.beginPath();x.arc(X,Y-15*sc+b,3.2*sc,0,7);x.fill();x.strokeStyle=col;x.lineWidth=1.6*sc;x.beginPath();x.moveTo(X-3*sc,Y-11*sc+b);x.lineTo(X-5*sc,Y-6*sc+b+Math.sin(t*9)*1.5);x.moveTo(X+3*sc,Y-11*sc+b);x.lineTo(X+5*sc,Y-6*sc+b-Math.sin(t*9)*1.5);x.stroke();if(!soldier){x.fillStyle='#c9a05a';x.beginPath();x.ellipse(X,Y-18*sc+b,5*sc,1.6*sc,0,0,7);x.fill();x.fillRect(X-2.2*sc,Y-20*sc+b,4.4*sc,2.4*sc)}if(soldier){x.fillStyle='#c0392b';x.fillRect(X-1*sc,Y-20*sc+b,2*sc,3*sc);x.strokeStyle='#d8d8d8';x.lineWidth=1;x.beginPath();x.moveTo(X+4*sc,Y-4*sc);x.lineTo(X+4*sc,Y-20*sc);x.stroke()}x.fillStyle='#2a2f3a';x.fillRect(X-3*sc,Y-4*sc+b*.3,2*sc,4*sc);x.fillRect(X+1*sc,Y-4*sc-b*.3,2*sc,4*sc)}
function resize(){var cv=C.cv,r=cv.getBoundingClientRect();C.dpr=Math.min(C.cfg.dpr,window.devicePixelRatio||1);cv.width=Math.max(2,r.width*C.dpr);cv.height=Math.max(2,r.height*C.dpr);var cover=Math.max(cv.width/W,cv.height/H);C.view.min=cover;C.view.max=cover*3.2;if(!C.view.init){C.view.s=cover*1.12;C.view.x=cv.width/2-500*C.view.s;C.view.y=cv.height*.5-(YO+360)*C.view.s;C.view.init=1}clamp()}
function clamp(){var v=C.view,vw=W*v.s,vh=H*v.s;v.x=vw<=C.cv.width?(C.cv.width-vw)/2:Math.min(0,Math.max(C.cv.width-vw,v.x));v.y=vh<=C.cv.height?(C.cv.height-vh)/2:Math.min(0,Math.max(C.cv.height-vh,v.y))}
function w2s(x,y){return[x*C.view.s+C.view.x,(y+YO)*C.view.s+C.view.y]}
function zoomAt(X,Y,f){var v=C.view,ns=Math.max(v.min,Math.min(v.max,v.s*f)),k=ns/v.s;v.x=X-(X-v.x)*k;v.y=Y-(Y-v.y)*k;v.s=ns;clamp()}
function pill(x,X,Y,name,lvl,state,sel){x.save();x.setTransform(1,0,0,1,0,0);var d=C.dpr,fs=12.5*d;x.font='700 '+fs+'px Cairo,sans-serif';var tw=x.measureText(name).width,bw=tw+(lvl!=null?44*d:22*d),bh=24*d,L=X-bw/2,T=Y;
 x.fillStyle='rgba(6,12,10,.86)';x.beginPath();x.roundRect(L,T,bw,bh,bh/2);x.fill();var g=x.createLinearGradient(0,T,0,T+bh);g.addColorStop(0,sel?'#fff3b0':'#e8c766');g.addColorStop(1,sel?'#e8b92f':'#8a6410');x.strokeStyle=g;x.lineWidth=1.8*d;x.stroke();x.fillStyle=state==='lock'?'#8a8f98':'#f6ecc8';x.textAlign='center';x.textBaseline='middle';x.fillText(name,X+(lvl!=null?-8*d:0),T+bh/2+.5*d);
 if(lvl!=null){var r=bh*.62,cxx=L+bw-r-3*d,cy=T+bh/2;var gg=x.createRadialGradient(cxx,cy-r*.3,1,cxx,cy,r);var TC=lvl>=20?['#c8ffe6','#0e8f5a']:lvl>=10?['#fff3b0','#a67c12']:lvl>=5?['#f4f7fa','#7d8a96']:['#f2cfa6','#8a5a2b'];gg.addColorStop(0,TC[0]);gg.addColorStop(1,TC[1]);if(lvl>=10){x.save();x.shadowColor=lvl>=20?'#33e0a0':'#ffd25a';x.shadowBlur=10*d;x.beginPath();x.arc(cxx,cy,r,0,6.3);x.strokeStyle='rgba(255,255,255,.01)';x.stroke();x.restore()}x.fillStyle=gg;x.beginPath();x.arc(cxx,cy,r,0,7);x.fill();x.strokeStyle='#4a3208';x.lineWidth=1.2*d;x.stroke();x.fillStyle='#2a1c04';x.font='800 '+fs*.95+'px Cairo,sans-serif';x.fillText(lvl,cxx,cy+.5*d)}x.restore()}
function frame(ts){if(C.dead)return;if(C.cfg.fps<60&&ts-C.lastT<1000/C.cfg.fps-3){C.raf=requestAnimationFrame(frame);return}var dtf=ts-C.lastT;C.lastT=ts;if(C.q==='auto'&&dtf<500){C.fa+=dtf;if(++C.fc>=90){var av=C.fa/C.fc;C.fa=0;C.fc=0;if(av>30&&C.lv!=='low'){C.lv=C.lv==='high'?'mid':'low';C.cfg=Q[C.lv];C.low=C.lv==='low';C.stat=null;C.front=null;C.cache={};buildStatic();initPeople();resize()}}}if(!C.t0)C.t0=ts;var t=(ts-C.t0)/1000,cx=C.cx,cv=C.cv,v=C.view;
 var en=Math.min(1,t/2.2),ee=1-Math.pow(1-en,3);
 cx.setTransform(1,0,0,1,0,0);cx.fillStyle='#050a08';cx.fillRect(0,0,cv.width,cv.height);
 var zs=C.enter&&en<1?(1+(1-ee)*.55):1;cx.save();if(zs!==1){cx.translate(cv.width/2,cv.height/2);cx.scale(zs,zs);cx.translate(-cv.width/2,-cv.height/2)}
 cx.setTransform(v.s,0,0,v.s,v.x,v.y);if(zs!==1){cx.setTransform(v.s*zs,0,0,v.s*zs,(v.x-cv.width/2)*zs+cv.width/2,(v.y-cv.height/2)*zs+cv.height/2)}
 cx.drawImage(C.stat,0,0,W,H);cx.save();cx.translate(0,YO);
 // سحب وطيور
 cx.fillStyle='rgba(255,210,180,.18)';for(var i=0;i<4;i++){var gx=((t*6+i*300)%1400)-200,gy=40+i*38;cx.beginPath();cx.ellipse(gx,gy,120,14,0,0,7);cx.fill()}
 cx.strokeStyle='rgba(20,20,30,.7)';cx.lineWidth=1.6;for(var b=0;b<3;b++){var bx0=((t*30+b*200)%1200)-100,by0=70+b*22+Math.sin(t*2+b)*6,fl=Math.sin(t*10+b)*4;cx.beginPath();cx.moveTo(bx0-7,by0-fl);cx.quadraticCurveTo(bx0-3,by0-3,bx0,by0);cx.quadraticCurveTo(bx0+3,by0-3,bx0+7,by0-fl);cx.stroke()}
 var d=C.data,items=[];
 if(d){var qs={};(d.queue||[]).forEach(function(q){qs[q.code]=q});Object.keys(PL).forEach(function(code){var b=(d.buildings||[]).find(function(z){return z.code===code});if(b)items.push({code:code,b:b,q:qs[code],y:PL[code].y})});
  // أشخاص
  C.people.forEach(function(p){if(p.kind==='c'){var P=pathPoints()[0],a=P[p.p],b2=P[(p.p+1)%P.length];p.u+=p.sp*.012;if(p.u>=1){p.u=0;p.p=(p.p+1)%P.length;a=P[p.p];b2=P[(p.p+1)%P.length]}p.X=a[0]+(b2[0]-a[0])*p.u;p.Y=a[1]+(b2[1]-a[1])*p.u;items.push({person:p,y:p.Y})}else{var ox=560+p.col2*20,oy=600+p.row*16;p.X=ox+Math.sin(t*.6)*30;p.Y=oy+Math.cos(t*.6)*6;items.push({person:p,y:p.Y})}});
  items.sort(function(a,b){return a.y-b.y});
  items.forEach(function(it){if(it.person){var p=it.person;figure(cx,p.X,p.Y,p.kind==='s'?'#8a2a2a':p.col,t+p.p,1.25,p.kind==='s');return}
   var P=PL[it.code],b=it.b,lvl=b.level|0,q=it.q,fl=C.flash[it.code];
   if(lvl<1){ // موقع بناء
    cx.save();cx.translate(P.x,P.y);cx.fillStyle='rgba(90,64,34,.75)';cx.beginPath();cx.ellipse(0,0,66,28,0,0,7);cx.fill();cx.strokeStyle='#d8aa2e';cx.lineWidth=2;cx.setLineDash([8,6]);cx.stroke();cx.setLineDash([]);cx.fillStyle='#b9a27a';for(var k=0;k<5;k++)cx.fillRect(-40+k*18,-4+(k%2)*8,12,8);cx.strokeStyle='#6a4a22';cx.lineWidth=3;cx.beginPath();cx.moveTo(-50,-4);cx.lineTo(-50,-34);cx.moveTo(50,-4);cx.lineTo(50,-34);cx.moveTo(-50,-30);cx.lineTo(50,-30);cx.stroke();cx.restore();
    if(q){var tt0=Math.max(1,q.total_s||1),pr1=Math.min(1,Math.max(0,1-(new Date(q.ends_at).getTime()-Date.now())/1000/tt0)),sp1=sprite(it.code,1);cx.save();cx.translate(P.x,P.y);cx.scale(P.s,P.s);cx.beginPath();cx.rect(-sp1.w/2,-sp1.by+sp1.h*(1-pr1),sp1.w,sp1.h*pr1+1);cx.clip();cx.globalAlpha=.92;cx.drawImage(sp1.c,-sp1.w/2,-sp1.by,sp1.w,sp1.h);cx.restore()}
    if(C.hint===it.code){var pu=.5+.5*Math.sin(t*5);cx.strokeStyle='rgba(255,226,122,'+(.5+.5*pu)+')';cx.lineWidth=4;cx.beginPath();cx.ellipse(P.x,P.y,78+pu*6,34+pu*3,0,0,7);cx.stroke()}
   }else{var sp=sprite(it.code,lvl),s=P.s;cx.save();cx.translate(P.x,P.y);cx.scale(s,s);if(fl)cx.globalAlpha=1;cx.drawImage(sp.c,-sp.w/2,-sp.by,sp.w,sp.h);if(fl&&fl>0){cx.globalCompositeOperation='lighter';cx.globalAlpha=Math.min(1,fl);cx.drawImage(sp.c,-sp.w/2,-sp.by,sp.w,sp.h);cx.globalCompositeOperation='source-over';cx.globalAlpha=1}cx.restore()}
   // رايات متحركة وطاحونة ودخان
   if(it.code==='hq'&&lvl>=1){for(var f=-1;f<=1;f+=2){var fx=P.x+f*70*P.s,fy=P.y-150*P.s;cx.strokeStyle='#d9d9d9';cx.lineWidth=1.6;cx.beginPath();cx.moveTo(fx,fy);cx.lineTo(fx,fy-34);cx.stroke();cx.fillStyle='#1f7a46';cx.beginPath();cx.moveTo(fx,fy-34);for(var u=0;u<=1;u+=.25)cx.lineTo(fx+u*26*f,fy-34+Math.sin(t*5-u*4)*3*u);for(var u2=1;u2>=0;u2-=.25)cx.lineTo(fx+u2*26*f,fy-22+Math.sin(t*5-u2*4)*3*u2);cx.fill()}
    cx.fillStyle='#e0402f';var cxx=P.x,cyy=P.y-285*P.s*.78;cx.beginPath();cx.moveTo(cxx,cyy);for(var uu=0;uu<=1;uu+=.25)cx.lineTo(cxx+uu*30,cyy+Math.sin(t*5-uu*4)*3*uu);for(var uu2=1;uu2>=0;uu2-=.25)cx.lineTo(cxx+uu2*30,cyy+11+Math.sin(t*5-uu2*4)*3*uu2);cx.fill()}
   if(it.code==='farm'&&lvl>=1){var mx=P.x+62,my=P.y-14-74;cx.save();cx.translate(mx,my);cx.rotate(t*1.1);cx.strokeStyle='#e8dcc0';cx.lineWidth=4;cx.lineCap='round';for(var bl=0;bl<4;bl++){cx.rotate(Math.PI/2);cx.beginPath();cx.moveTo(0,0);cx.lineTo(0,-30);cx.stroke()}cx.restore()}
   if(lvl>=1&&(it.code==='farm'||it.code==='hq'||it.code==='lumberyard')&&!C.low&&Math.random()<.05)C.parts.push({x:P.x+(it.code==='farm'?-30:it.code==='hq'?-80:-20)*P.s,y:P.y-90*P.s,vx:.1,vy:-.35,a:.5,r:4,k:'smoke'});
   if(lvl>=1&&b.produces&&Number(b.out_h)>0&&!C.low&&Math.random()<.006)C.parts.push({x:P.x,y:P.y-100*P.s,vx:0,vy:-.5,a:1,r:0,k:'float',txt:'+'+Math.round(b.out_h)+'/س',res:b.produces});
   if(!q&&(b.full||b.can)&&!(b.locked&&lvl<1)){var by0=P.y+(lvl<1?-60:HIT[it.code][1]*P.s)-14+Math.sin(t*4)*3;cx.save();cx.translate(P.x,by0);if(b.full){cx.fillStyle='#d63b2a';cx.beginPath();cx.arc(0,0,13,0,7);cx.fill();cx.strokeStyle='#fff3b0';cx.lineWidth=2;cx.stroke();cx.fillStyle='#fff';cx.fillRect(-1.6,-7,3.2,9);cx.fillRect(-1.6,4,3.2,3.2)}else{cx.fillStyle='#1f9d55';cx.beginPath();cx.arc(0,0,13,0,7);cx.fill();cx.strokeStyle='#fff3b0';cx.lineWidth=2;cx.stroke();cx.fillStyle='#fff';cx.beginPath();cx.moveTo(0,-7);cx.lineTo(8,2);cx.lineTo(3,2);cx.lineTo(3,7);cx.lineTo(-3,7);cx.lineTo(-3,2);cx.lineTo(-8,2);cx.fill()}cx.restore()}
   if(q){ // سقالات وغبار وشرر
    var tot=Math.max(1,it.tot||1);cx.save();cx.translate(P.x,P.y);cx.strokeStyle='#8a6a3a';cx.lineWidth=3;var hh=95*P.s;cx.beginPath();cx.moveTo(-60,0);cx.lineTo(-60,-hh);cx.moveTo(60,0);cx.lineTo(60,-hh);cx.moveTo(-60,-hh*.4);cx.lineTo(60,-hh*.4);cx.moveTo(-60,-hh*.75);cx.lineTo(60,-hh*.75);cx.moveTo(-60,0);cx.lineTo(60,-hh*.4);cx.moveTo(60,0);cx.lineTo(-60,-hh*.4);cx.stroke();cx.fillStyle='#a07a42';cx.fillRect(-64,-hh*.4-3,128,5);cx.fillRect(-64,-hh*.75-3,128,5);cx.restore();
    if(Math.random()<.35)C.parts.push({x:P.x+(Math.random()-.5)*100,y:P.y-Math.random()*40,vx:(Math.random()-.5)*.6,vy:-.4,a:.7,r:5,k:'dust'});if(Math.random()<.12)C.parts.push({x:P.x+(Math.random()-.5)*60,y:P.y-30-Math.random()*40,vx:(Math.random()-.5)*1.5,vy:-1.2,a:1,r:2,k:'spark'})}
  });
  // جزيئات
  C.parts=C.parts.filter(function(p){p.x+=p.vx;p.y+=p.vy;p.a-=p.k==='float'?.006:p.k==='spark'?.03:.012;if(p.k==='smoke'||p.k==='dust')p.r+=.12;if(p.k==='spark')p.vy+=.06;if(p.a<=0)return false;
   if(p.k==='float'){cx.save();cx.globalAlpha=Math.min(1,p.a);cx.font='800 15px Cairo,sans-serif';cx.textAlign='center';cx.lineWidth=3;cx.strokeStyle='rgba(0,0,0,.7)';cx.strokeText(p.txt,p.x,p.y);cx.fillStyle='#ffe27a';cx.fillText(p.txt,p.x,p.y);cx.restore()}
   else{cx.globalAlpha=p.a*(p.k==='smoke'?.45:p.k==='dust'?.4:1);cx.fillStyle=p.k==='spark'?'#ffd27a':p.k==='dust'?'#cdb88a':'#cfcfcf';cx.beginPath();cx.arc(p.x,p.y,p.r,0,7);cx.fill();cx.globalAlpha=1}return true});
  if(C.parts.length>220)C.parts.splice(0,60)}
 if(C.cfg.fx>=1){[[425,548],[515,548],[330,610],[615,612],[470,672],[560,690],[380,690]].forEach(function(L,i){var fl=.75+.25*Math.sin(t*7+i*2);cx.fillStyle='#3a2a1a';cx.fillRect(L[0]-1.5,L[1]-26,3,26);cx.fillStyle='#ffd27a';cx.beginPath();cx.arc(L[0],L[1]-28,3.2,0,7);cx.fill();if(C.cfg.fx>=2||i<4){cx.globalCompositeOperation='lighter';var g=cx.createRadialGradient(L[0],L[1]-28,1,L[0],L[1]-28,34);g.addColorStop(0,'rgba(255,190,90,'+.5*fl+')');g.addColorStop(1,'rgba(255,190,90,0)');cx.fillStyle=g;cx.fillRect(L[0]-34,L[1]-62,68,68);cx.globalCompositeOperation='source-over'}})}
 // نافورة
 for(var w=0;w<6;w++){var wy=((t*1.2+w/6)%1);cx.fillStyle='rgba(180,230,255,'+(1-wy)*.8+')';cx.beginPath();cx.arc(470+Math.sin(w*2.1)*wy*12,585-26+wy*(-18+wy*34),2,0,7);cx.fill()}
 cx.restore();cx.drawImage(C.front,0,0,W,H);if(C.cfg.fx>=1){[440,560].forEach(function(X,i){var fl=Math.sin(t*11+i*3)*2,Y=YO+742;cx.fillStyle='#5a3a1e';cx.fillRect(X-2,Y-6,4,26);cx.fillStyle='#ff9a2e';cx.beginPath();cx.ellipse(X,Y-12,4.5,8+fl,0,0,7);cx.fill();cx.fillStyle='#ffe27a';cx.beginPath();cx.ellipse(X,Y-10,2,4,0,0,7);cx.fill()})}
 // إضاءة غروب خفيفة
 cx.globalCompositeOperation='soft-light';var wl=cx.createLinearGradient(0,0,W,H);wl.addColorStop(0,'rgba(255,160,90,.30)');wl.addColorStop(1,'rgba(40,40,120,.28)');cx.fillStyle=wl;cx.fillRect(0,0,W,H);cx.globalCompositeOperation='source-over';
 cx.restore();
 // تسميات
 if(d){items.forEach(function(it){if(it.person)return;var P=PL[it.code],b=it.b,s=w2s(P.x,P.y+14),nm=C.lang==='ar'?(b.name_ar||it.code):(b.name_en||it.code);var lvl=b.level|0;
  if(b.locked&&lvl<1)pill(cx,s[0],s[1],nm,null,'lock',false);else if(lvl<1)pill(cx,s[0],s[1],(C.lang==='ar'?'ابنِ ':'Build ')+nm,null,'free',C.sel===it.code);else pill(cx,s[0],s[1],nm,lvl,'ok',C.sel===it.code)})}
 // تقدم البناء فوق المبنى
 if(d)(d.queue||[]).forEach(function(q){var P=PL[q.code];if(!P)return;var s=w2s(P.x,P.y-130*P.s),left=Math.max(0,(new Date(q.ends_at).getTime()-Date.now())/1000),tot=Math.max(1,q.total_s||1),pr=Math.min(1,1-left/tot),r=17*C.dpr;cx.save();cx.setTransform(1,0,0,1,0,0);cx.fillStyle='rgba(6,12,10,.85)';cx.beginPath();cx.arc(s[0],s[1],r+3*C.dpr,0,7);cx.fill();cx.lineWidth=4*C.dpr;cx.strokeStyle='rgba(255,255,255,.18)';cx.beginPath();cx.arc(s[0],s[1],r,0,7);cx.stroke();cx.strokeStyle='#ffd45a';cx.beginPath();cx.arc(s[0],s[1],r,-Math.PI/2,-Math.PI/2+pr*6.283);cx.stroke();cx.fillStyle='#fff3b0';cx.font='800 '+11*C.dpr+'px Cairo,sans-serif';cx.textAlign='center';cx.textBaseline='middle';cx.fillText(left>=60?Math.ceil(left/60)+'د':Math.ceil(left)+'ث',s[0],s[1]);cx.restore()});
 // توهج الاكتمال
 Object.keys(C.flash).forEach(function(k){C.flash[k]-=.02;if(C.flash[k]<=0)delete C.flash[k]});
 C.raf=requestAnimationFrame(frame)}
function hit(ex,ey){var r=C.cv.getBoundingClientRect(),X=(ex-r.left)*C.dpr,Y=(ey-r.top)*C.dpr,wx=(X-C.view.x)/C.view.s,wy=(Y-C.view.y)/C.view.s-YO,best=null,bd=1e9;Object.keys(PL).forEach(function(k){var P=PL[k],h=HIT[k],lv=((C.data&&C.data.buildings.find(function(b){return b.code===k})||{}).level|0),hh=lv<1?[-70,-40,70,30]:h,s=P.s;if(wx>=P.x+hh[0]*s&&wx<=P.x+hh[2]*s&&wy>=P.y+hh[1]*s&&wy<=P.y+hh[3]*s){var dd=Math.abs(wy-P.y);if(dd<bd){bd=dd;best=k}}});return best}
var ptr={},moved=0,pin=null;
C.mount=function(cv,onTap){C.cv=cv;C.cx=cv.getContext('2d');C.onTap=onTap;C.dead=false;C.t0=0;C.enter=C.enter||0;C.parts=[];C.view.init=0;if(!C.stat)buildStatic();initPeople();resize();window.addEventListener('resize',resize);
 cv.addEventListener('pointerdown',function(e){cv.setPointerCapture(e.pointerId);ptr[e.pointerId]={x:e.clientX,y:e.clientY};moved=0;if(Object.keys(ptr).length===2){var a=Object.values(ptr);pin=Math.hypot(a[0].x-a[1].x,a[0].y-a[1].y)}});
 cv.addEventListener('pointermove',function(e){var p=ptr[e.pointerId];if(!p)return;var dx=e.clientX-p.x,dy=e.clientY-p.y;p.x=e.clientX;p.y=e.clientY;var n=Object.keys(ptr).length;if(n===1){C.view.x+=dx*C.dpr;C.view.y+=dy*C.dpr;moved+=Math.abs(dx)+Math.abs(dy);clamp()}else if(n===2&&pin){var a=Object.values(ptr),nd=Math.hypot(a[0].x-a[1].x,a[0].y-a[1].y),r=cv.getBoundingClientRect();zoomAt(((a[0].x+a[1].x)/2-r.left)*C.dpr,((a[0].y+a[1].y)/2-r.top)*C.dpr,nd/pin);pin=nd;moved+=20}});
 function up(e){var one=Object.keys(ptr).length===1;delete ptr[e.pointerId];if(Object.keys(ptr).length<2)pin=null;if(one&&moved<9&&e.type==='pointerup'){var k=hit(e.clientX,e.clientY);if(k){C.sel=k;C.onTap&&C.onTap(k)}else C.onTap&&C.onTap(null)}}
 cv.addEventListener('pointerup',up);cv.addEventListener('pointercancel',up);cv.addEventListener('wheel',function(e){e.preventDefault();var r=cv.getBoundingClientRect();zoomAt((e.clientX-r.left)*C.dpr,(e.clientY-r.top)*C.dpr,e.deltaY<0?1.12:.89)},{passive:false});
 cancelAnimationFrame(C.raf);C.raf=requestAnimationFrame(frame)};
C.update=function(d){C.data=d;if(d&&d.queue)d.queue.forEach(function(q){var it=q;it.tot=q.total_s})};
C.pos=function(code){var P=PL[code];if(!P)return null;var s=w2s(P.x,P.y-20*P.s);return[s[0]/C.dpr,s[1]/C.dpr]};C.select=function(c){C.sel=c};C.setHint=function(c){C.hint=c};C.setLang=function(l){C.lang=l};C.cinematic=function(){C.enter=1;C.t0=0};
C.zoom=function(f){zoomAt(C.cv.width/2,C.cv.height/2,f)};C.focus=function(code){var P=PL[code];if(!P)return;var v=C.view;v.s=Math.max(v.s,v.min*1.8);v.x=C.cv.width/2-P.x*v.s;v.y=C.cv.height*.45-(P.y+YO)*v.s;clamp()};
C.burst=function(code){C.flash[code]=1;var P=PL[code];if(!P)return;for(var i=0;i<26;i++)C.parts.push({x:P.x+(Math.random()-.5)*90,y:P.y-Math.random()*90,vx:(Math.random()-.5)*2.4,vy:-1-Math.random()*1.8,a:1,r:2.5,k:'spark'})};
C.resolve=function(q){if(q!=='auto')return q;var n=navigator.hardwareConcurrency||4,m=navigator.deviceMemory||4;return(n<=4||m<=2)?'low':(n<=6||m<=4)?'mid':'high'};C.setQuality=function(q){C.q=q;C.lv=C.resolve(q);C.cfg=Q[C.lv];C.low=C.lv==='low';C.stat=null;C.front=null;C.cache={};if(C.cv&&!C.dead){buildStatic();initPeople();resize()}};C.setQuality(localStorage.getItem('exv2.q')||'auto');C.resize=resize;C.unmount=function(){C.dead=true;cancelAnimationFrame(C.raf);window.removeEventListener('resize',resize)};
window.City=C;
})();
