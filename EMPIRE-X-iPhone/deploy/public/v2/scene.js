/* EMPIRE X 2.0 — مشاهد سينمائية إجرائية (Canvas): منظر طبيعي، قاعة العرش، علم متموّج، ألعاب نارية. */
(function(){
function rng(s){return function(){s=(s*1664525+1013904223)>>>0;return s/4294967296}}
function lerp(a,b,t){return a+(b-a)*t}
function mkCanvas(w,h){var c=document.createElement('canvas');c.width=w;c.height=h;return c}
function ridge(ctx,w,h,base,amp,seed,col1,col2,snow,rim){
 var r=rng(seed),N=128,y=new Array(N+1);y[0]=r()*.5;y[N]=r()*.5;
 (function md(a,b,d){if(b-a<2)return;var m=(a+b)>>1;y[m]=(y[a]+y[b])/2+(r()-.5)*d;md(a,m,d*.55);md(m,b,d*.55)})(0,N,1.1);
 var mn=1e9,mx=-1e9;y.forEach(function(v){mn=Math.min(mn,v);mx=Math.max(mx,v)});
 var pts=y.map(function(v,i){return[i/N*w,base-amp*(v-mn)/(mx-mn)]});
 var g=ctx.createLinearGradient(0,base-amp,0,h);g.addColorStop(0,col1);g.addColorStop(1,col2);
 ctx.fillStyle=g;ctx.beginPath();ctx.moveTo(0,h);pts.forEach(function(p){ctx.lineTo(p[0],p[1])});ctx.lineTo(w,h);ctx.fill();
 ctx.save();ctx.beginPath();ctx.moveTo(0,h);pts.forEach(function(p){ctx.lineTo(p[0],p[1])});ctx.lineTo(w,h);ctx.clip();
 for(var i=2;i<pts.length-2;i++){var p=pts[i];if(p[1]<pts[i-1][1]&&p[1]<=pts[i+1][1]&&p[1]<pts[i-2][1]){var R=pts[Math.min(pts.length-1,i+4)],L=pts[Math.max(0,i-4)];
   ctx.fillStyle='rgba(0,0,10,.16)';ctx.beginPath();ctx.moveTo(p[0],p[1]);ctx.lineTo(R[0],R[1]);ctx.lineTo(R[0]-6,h);ctx.lineTo(p[0]+3,h);ctx.fill();
   ctx.fillStyle='rgba(255,170,110,.07)';ctx.beginPath();ctx.moveTo(p[0],p[1]);ctx.lineTo(L[0],L[1]);ctx.lineTo(L[0]+8,base+amp*.3);ctx.lineTo(p[0]-3,base+amp*.3);ctx.fill();
   if(snow&&p[1]<base-amp*.55){ctx.fillStyle='rgba(255,244,232,.93)';var d=(base-amp*.55-p[1])*.9+10;ctx.beginPath();ctx.moveTo(p[0],p[1]);ctx.lineTo(p[0]+d*.55,p[1]+d);ctx.lineTo(p[0]+d*.2,p[1]+d*.7);ctx.lineTo(p[0]-d*.05,p[1]+d*1.15);ctx.lineTo(p[0]-d*.3,p[1]+d*.72);ctx.lineTo(p[0]-d*.6,p[1]+d);ctx.fill()}}}
 ctx.restore();
 if(rim){ctx.strokeStyle=rim;ctx.lineWidth=1.6;ctx.beginPath();pts.forEach(function(p,i){i?ctx.lineTo(p[0],p[1]):ctx.moveTo(p[0],p[1])});ctx.stroke()}
 return pts}
function pine(ctx,x,y,s,c1,c2){ctx.fillStyle='#1a120a';ctx.fillRect(x-s*.04,y-s*.12,s*.08,s*.14);for(var i=0;i<4;i++){var w=s*(.5-i*.08),yy=y-s*.15-i*s*.2;var g=ctx.createLinearGradient(x-w,yy,x+w,yy);g.addColorStop(0,c1);g.addColorStop(1,c2);ctx.fillStyle=g;ctx.beginPath();ctx.moveTo(x,yy-s*.32);ctx.lineTo(x+w,yy);ctx.lineTo(x-w,yy);ctx.fill()}}
function castle(ctx,x,y,s,dark){
 var wall=dark?'#1c2230':'#5a4a72',lit='#ffd98a';
 function tower(tx,tw,th,roof,col){ctx.fillStyle=col||wall;ctx.fillRect(tx,y-th,tw,th);ctx.fillStyle='#10141d';ctx.fillRect(tx-tw*.08,y-th,tw*1.16,tw*.12);
  if(roof){var g=ctx.createLinearGradient(tx,0,tx+tw,0);g.addColorStop(0,'#1f6b4a');g.addColorStop(1,'#0f3a28');ctx.fillStyle=g;ctx.beginPath();ctx.moveTo(tx-tw*.18,y-th);ctx.lineTo(tx+tw/2,y-th-roof);ctx.lineTo(tx+tw*1.18,y-th);ctx.fill();ctx.fillStyle='#e8c766';ctx.fillRect(tx+tw/2-.8,y-th-roof-s*.08,1.6,s*.08)}
  ctx.fillStyle=lit;for(var wy=y-th+tw*.4;wy<y-tw*.5;wy+=tw*.9){ctx.globalAlpha=.55+Math.random()*.0;ctx.fillRect(tx+tw*.4,wy,tw*.2,tw*.32)}ctx.globalAlpha=1}
 ctx.fillStyle=wall;ctx.fillRect(x-s*1.3,y-s*.28,s*2.6,s*.28);for(var i=-6;i<=6;i++)ctx.fillRect(x+i*s*.2-s*.05,y-s*.34,s*.1,s*.08);
 tower(x-s*1.25,s*.28,s*.7,s*.3);tower(x+s*.97,s*.28,s*.7,s*.3);tower(x-s*.78,s*.3,s*.95,s*.38);tower(x+s*.48,s*.3,s*.95,s*.38);
 tower(x-s*.28,s*.56,s*1.5,s*.7,'#252c3d');
 var g=ctx.createRadialGradient(x,y-s*.12,2,x,y-s*.12,s*.3);g.addColorStop(0,'rgba(255,200,90,.95)');g.addColorStop(1,'rgba(255,200,90,0)');ctx.fillStyle=g;ctx.fillRect(x-s*.3,y-s*.4,s*.6,s*.5);
 ctx.fillStyle='#0a0d14';ctx.beginPath();ctx.moveTo(x-s*.11,y);ctx.lineTo(x-s*.11,y-s*.14);ctx.arc(x,y-s*.14,s*.11,Math.PI,0);ctx.lineTo(x+s*.11,y);ctx.fill();
 // راية الإمبراطورية
 ctx.fillStyle='#1f7a46';ctx.fillRect(x-s*.08,y-s*1.05,s*.16,s*.4);ctx.fillStyle='#f1d77a';ctx.font='bold '+(s*.14)+'px serif';ctx.textAlign='center';ctx.fillText('X',x,y-s*.8)}
function build(w,h,mode){
 var c=mkCanvas(w,h),x=c.getContext('2d'),horizon=h*.62;
 var sky=x.createLinearGradient(0,0,0,horizon);sky.addColorStop(0,'#0b1330');sky.addColorStop(.35,'#3a2a5a');sky.addColorStop(.62,'#c4586a');sky.addColorStop(.85,'#ff9d5c');sky.addColorStop(1,'#ffd08a');x.fillStyle=sky;x.fillRect(0,0,w,h);
 var sx=w*.7,sy=horizon-h*.05,sg=x.createRadialGradient(sx,sy,2,sx,sy,w*.7);sg.addColorStop(0,'rgba(255,240,190,1)');sg.addColorStop(.08,'rgba(255,210,130,.85)');sg.addColorStop(.3,'rgba(255,150,90,.35)');sg.addColorStop(1,'rgba(255,120,80,0)');x.fillStyle=sg;x.fillRect(0,0,w,h);
 var r=rng(7);x.fillStyle='#fff';for(var i=0;i<70;i++){x.globalAlpha=r()*.8;x.fillRect(r()*w,r()*horizon*.5,1.2,1.2)}x.globalAlpha=1;
 var L=[];
 L.push(ridge(x,w,h,horizon-h*.02,h*.2,3,'#5a3a68','#2a2250',true,'rgba(255,190,120,.55)'));
 L.push(ridge(x,w,h,horizon+h*.03,h*.15,11,'#3a2f55','#1c2140',true,'rgba(255,170,110,.4)'));
 var hz=x.createLinearGradient(0,horizon-h*.09,0,horizon+h*.07);hz.addColorStop(0,'rgba(255,160,110,0)');hz.addColorStop(.5,'rgba(255,170,120,.28)');hz.addColorStop(1,'rgba(255,160,110,0)');x.fillStyle=hz;x.fillRect(0,horizon-h*.09,w,h*.16);
 var farC=castle;
 x.save();x.fillStyle='#10202a';x.beginPath();x.ellipse(w*.5,horizon+h*.115,w*.55,h*.075,0,Math.PI,0);x.fill();farC(x,w*.5,horizon+h*.085,Math.min(w*.3,h*.22),false);x.restore();
 L.push(ridge(x,w,h,horizon+h*.1,h*.09,23,'#1d3a35','#0e1f24',false,'rgba(255,170,100,.3)'));
 // أشجار بعيدة
 var rr=rng(5);for(var t=0;t<46;t++){var tx=rr()*w;if(tx>w*.22&&tx<w*.78&&t%3)continue;var tx2=tx;ty=horizon+h*.1+rr()*h*.05,ts=h*(.04+rr()*.03);pine(x,tx2,ty+ts*.3,ts,'#1f5a3a','#0f3324')}
 var fg=x.createLinearGradient(0,horizon+h*.12,0,h);fg.addColorStop(0,'#12301f');fg.addColorStop(1,'#050a08');x.fillStyle=fg;x.fillRect(0,horizon+h*.12,w,h);
 var f2=rng(9);for(var k=0;k<26;k++){var fx=f2()*w,fy=horizon+h*.16+f2()*h*.28,fs=h*(.07+f2()*.07)*(fy/h+.3);if(fx>w*.25&&fx<w*.75)continue;pine(x,fx,fy+fs*.3,fs,'#164a2e','#0a2418')}
 var gy=horizon+h*.095,rg=x.createLinearGradient(0,gy,0,h);rg.addColorStop(0,'rgba(255,200,120,.55)');rg.addColorStop(1,'rgba(120,90,50,.15)');x.fillStyle=rg;x.beginPath();x.moveTo(w*.49,gy);x.bezierCurveTo(w*.46,h*.8,w*.62,h*.86,w*.7,h);x.lineTo(w*.28,h);x.bezierCurveTo(w*.42,h*.86,w*.44,h*.8,w*.51,gy);x.fill();
 var mg=x.createLinearGradient(0,horizon+h*.08,0,horizon+h*.3);mg.addColorStop(0,'rgba(255,190,150,.22)');mg.addColorStop(1,'rgba(255,190,150,0)');x.fillStyle=mg;x.fillRect(0,horizon+h*.08,w,h*.22);
 var v=x.createRadialGradient(w/2,h/2,Math.min(w,h)*.3,w/2,h/2,Math.max(w,h)*.75);v.addColorStop(0,'rgba(0,0,0,0)');v.addColorStop(1,'rgba(0,0,0,.72)');x.fillStyle=v;x.fillRect(0,0,w,h);
 return c}
function buildThrone(w,h){
 var c=mkCanvas(w,h),x=c.getContext('2d');
 var wall=x.createLinearGradient(0,0,0,h);wall.addColorStop(0,'#0a0f1c');wall.addColorStop(.6,'#151b2c');wall.addColorStop(1,'#07090f');x.fillStyle=wall;x.fillRect(0,0,w,h);
 // نوافذ مقوّسة بإضاءة الغروب
 [w*.22,w*.78].forEach(function(cx){var ww=w*.2,wh=h*.42,top=h*.1;x.save();x.beginPath();x.moveTo(cx-ww/2,top+wh);x.lineTo(cx-ww/2,top+ww/2);x.arc(cx,top+ww/2,ww/2,Math.PI,0);x.lineTo(cx+ww/2,top+wh);x.closePath();x.clip();var g=x.createLinearGradient(0,top,0,top+wh);g.addColorStop(0,'#5a3a78');g.addColorStop(.5,'#e8785c');g.addColorStop(1,'#ffcf86');x.fillStyle=g;x.fillRect(cx-ww/2,top,ww,wh);x.strokeStyle='#07090f';x.lineWidth=3;x.beginPath();x.moveTo(cx,top);x.lineTo(cx,top+wh);x.moveTo(cx-ww/2,top+wh*.45);x.lineTo(cx+ww/2,top+wh*.45);x.stroke();x.restore();x.strokeStyle='#8a6a22';x.lineWidth=4;x.beginPath();x.moveTo(cx-ww/2,top+wh);x.lineTo(cx-ww/2,top+ww/2);x.arc(cx,top+ww/2,ww/2,Math.PI,0);x.lineTo(cx+ww/2,top+wh);x.stroke()});
 // أعمدة
 [.04,.5,.96].forEach(function(p,i){if(i===1)return;var cx=w*p,cw=w*.07;var g=x.createLinearGradient(cx-cw,0,cx+cw,0);g.addColorStop(0,'#0c1018');g.addColorStop(.5,'#2a3142');g.addColorStop(1,'#0c1018');x.fillStyle=g;x.fillRect(cx-cw/2,0,cw,h);x.fillStyle='#8a6a22';x.fillRect(cx-cw*.65,h*.62,cw*1.3,h*.03)});
 // أرضية + سجادة ملكية
 var fl=x.createLinearGradient(0,h*.62,0,h);fl.addColorStop(0,'#1a1f2e');fl.addColorStop(1,'#05070b');x.fillStyle=fl;x.fillRect(0,h*.62,w,h*.38);
 x.fillStyle='#6b1a22';x.beginPath();x.moveTo(w*.44,h*.62);x.lineTo(w*.56,h*.62);x.lineTo(w*.8,h);x.lineTo(w*.2,h);x.fill();
 x.strokeStyle='#d8aa2e';x.lineWidth=3;x.beginPath();x.moveTo(w*.44,h*.62);x.lineTo(w*.2,h);x.moveTo(w*.56,h*.62);x.lineTo(w*.8,h);x.stroke();
 // العرش
 var tx=w/2,ty=h*.62;[0,1,2].forEach(function(k){x.fillStyle=['#2a2f3d','#3a4052','#4a5166'][k];x.fillRect(tx-w*(.2-k*.04),ty-h*.012*k,w*(.4-k*.08),h*.02)});ty-=h*.02;var gl=x.createRadialGradient(tx,ty-h*.16,4,tx,ty-h*.16,w*.4);gl.addColorStop(0,'rgba(255,200,110,.55)');gl.addColorStop(1,'rgba(255,200,110,0)');x.fillStyle=gl;x.fillRect(0,0,w,h);
 var tw=w*.17,bh=h*.34,tg=x.createLinearGradient(tx-tw,0,tx+tw,0);tg.addColorStop(0,'#7a5410');tg.addColorStop(.35,'#f6dc86');tg.addColorStop(.6,'#c9a227');tg.addColorStop(1,'#6a4608');
 x.fillStyle=tg;x.beginPath();x.moveTo(tx-tw*.62,ty);x.lineTo(tx-tw*.62,ty-bh*.78);x.quadraticCurveTo(tx-tw*.62,ty-bh,tx,ty-bh*1.08);x.quadraticCurveTo(tx+tw*.62,ty-bh,tx+tw*.62,ty-bh*.78);x.lineTo(tx+tw*.62,ty);x.closePath();x.fill();x.strokeStyle='#3a2504';x.lineWidth=2;x.stroke();
 x.fillStyle='#6b1a22';x.beginPath();x.moveTo(tx-tw*.46,ty-h*.05);x.lineTo(tx-tw*.46,ty-bh*.76);x.quadraticCurveTo(tx-tw*.46,ty-bh*.93,tx,ty-bh*.99);x.quadraticCurveTo(tx+tw*.46,ty-bh*.93,tx+tw*.46,ty-bh*.76);x.lineTo(tx+tw*.46,ty-h*.05);x.fill();
 x.fillStyle='#1f7a46';x.fillRect(tx-tw*.12,ty-bh*.75,tw*.24,bh*.4);x.fillStyle='#f1d77a';x.font='bold '+(w*.06)+'px Lalezar,serif';x.textAlign='center';x.fillText('X',tx,ty-bh*.5);
 x.fillStyle='#f1d77a';for(var st=0;st<7;st++){x.beginPath();x.arc(tx-tw*.46+st*tw*.92/6,ty-bh*.8-Math.sin(st/6*Math.PI)*bh*.17,w*.006,0,7);x.fill()}
 x.fillStyle=tg;x.fillRect(tx-tw*.9,ty-h*.12,tw*.3,h*.13);x.fillRect(tx+tw*.6,ty-h*.12,tw*.3,h*.13);x.fillStyle='#f1d77a';x.beginPath();x.arc(tx-tw*.75,ty-h*.12,w*.016,0,7);x.arc(tx+tw*.75,ty-h*.12,w*.016,0,7);x.fill();
 x.fillStyle='#8a1f2a';x.fillRect(tx-tw*.6,ty-h*.075,tw*1.2,h*.04);x.fillStyle=tg;x.fillRect(tx-tw*.7,ty-h*.035,tw*1.4,h*.05);
 var v=x.createRadialGradient(w/2,h*.45,Math.min(w,h)*.2,w/2,h/2,Math.max(w,h)*.8);v.addColorStop(0,'rgba(0,0,0,0)');v.addColorStop(1,'rgba(0,0,0,.8)');x.fillStyle=v;x.fillRect(0,0,w,h);
 return c}
function Backdrop(cv,o){
 o=o||{};var mode=o.mode||'auth',cx=cv.getContext('2d'),st={t:0,raf:0,stat:null,parts:[],zoom:1,dead:false,w:0,h:0,speed:o.speed||1},low=(navigator.hardwareConcurrency||4)<=4;
 function size(){var r=cv.getBoundingClientRect(),d=Math.min(window.devicePixelRatio||1,low?1.25:1.75);cv.width=Math.max(2,r.width*d);cv.height=Math.max(2,r.height*d);st.w=cv.width;st.h=cv.height;st.stat=mode==='throne'?buildThrone(st.w,st.h):build(st.w,st.h,mode);var n=low?22:46;st.parts=[];for(var i=0;i<n;i++)st.parts.push({x:Math.random()*st.w,y:Math.random()*st.h,v:.2+Math.random()*.5,p:Math.random()*6,s:1+Math.random()*2})}
 size();var rz=function(){size()};window.addEventListener('resize',rz);
 var last=0,clouds=[];for(var i=0;i<5;i++)clouds.push({x:Math.random(),y:.08+Math.random()*.3,s:.12+Math.random()*.16,v:.002+Math.random()*.003});
 function frame(ts){if(st.dead)return;var dt=Math.min(.05,(ts-last)/1000||.016);last=ts;if(low&&((ts/16)|0)%2)return void(st.raf=requestAnimationFrame(frame));st.t+=dt*st.speed;var w=st.w,h=st.h,t=st.t;
  cx.setTransform(1,0,0,1,0,0);cx.clearRect(0,0,w,h);
  var z=st.zoom*(1+Math.min(t,16)*.006),dx=Math.sin(t*.15)*w*.012,dy=-Math.min(t,16)*h*.003;
  cx.save();cx.translate(w/2+dx,h/2+dy);cx.scale(z,z);cx.translate(-w/2,-h/2);cx.drawImage(st.stat,0,0);
  if(mode!=='throne'){clouds.forEach(function(c){c.x=(c.x+c.v*dt*30)%1.4;var gx=(c.x-.2)*w,gy=c.y*h,s=c.s*w;var g=cx.createRadialGradient(gx,gy,0,gx,gy,s);g.addColorStop(0,'rgba(255,200,170,.28)');g.addColorStop(1,'rgba(255,200,170,0)');cx.fillStyle=g;cx.save();cx.translate(gx,gy);cx.scale(2.6,.55);cx.translate(-gx,-gy);cx.beginPath();cx.arc(gx,gy,s,0,7);cx.fill();cx.restore()})}
  else{ // أشعة ضوء
   cx.globalCompositeOperation='lighter';[.22,.78].forEach(function(p,i){var gx=w*p,g=cx.createLinearGradient(gx,h*.1,gx+(i?-1:1)*w*.18,h*.9);g.addColorStop(0,'rgba(255,190,120,'+(.2+.04*Math.sin(t*.8+i))+')');g.addColorStop(1,'rgba(255,190,120,0)');cx.fillStyle=g;cx.beginPath();cx.moveTo(gx-w*.09,h*.1);cx.lineTo(gx+w*.09,h*.1);cx.lineTo(gx+(i?-1:1)*w*.3,h*.95);cx.lineTo(gx+(i?-1:1)*w*.05,h*.95);cx.fill()});cx.globalCompositeOperation='source-over';
   // رايات متمايلة
   [.15,.85].forEach(function(p){var bx=w*p,by=h*.08,bw=w*.09,bh=h*.34;cx.fillStyle='#8a6a22';cx.fillRect(bx-bw*.6,by-4,bw*1.2,5);cx.beginPath();cx.moveTo(bx-bw/2,by);for(var yy=0;yy<=bh;yy+=8)cx.lineTo(bx-bw/2+Math.sin(t*1.6+yy*.04+p*9)*3,by+yy);cx.lineTo(bx,by+bh+bw*.25);for(var yy2=bh;yy2>=0;yy2-=8)cx.lineTo(bx+bw/2+Math.sin(t*1.6+yy2*.04+p*9)*3,by+yy2);cx.closePath();var g=cx.createLinearGradient(bx-bw/2,0,bx+bw/2,0);g.addColorStop(0,'#1a6b42');g.addColorStop(1,'#0e3d26');cx.fillStyle=g;cx.fill();cx.strokeStyle='#d8aa2e';cx.lineWidth=2;cx.stroke();cx.fillStyle='#f1d77a';cx.font='bold '+(bw*.55)+'px Lalezar,serif';cx.textAlign='center';cx.fillText('X',bx,by+bh*.45)});
   // مشاعل
   [.36,.64].forEach(function(p,i){var fx=w*p,fy=h*.55;var fl=.7+.3*Math.sin(t*9+i*2)+Math.random()*.15;var g=cx.createRadialGradient(fx,fy,1,fx,fy,w*.13*fl);g.addColorStop(0,'rgba(255,200,100,.7)');g.addColorStop(1,'rgba(255,120,40,0)');cx.fillStyle=g;cx.fillRect(fx-w*.2,fy-w*.2,w*.4,w*.4);cx.fillStyle='#ffd27a';cx.beginPath();cx.ellipse(fx,fy-4,3.5*fl,8*fl,0,0,7);cx.fill()})}
  cx.restore();
  // جزيئات: جمر/يراعات صاعدة
  cx.fillStyle='#ffd27a';st.parts.forEach(function(p){p.y-=p.v*60*dt;p.x+=Math.sin(t+p.p)*12*dt;if(p.y<-5){p.y=h+5;p.x=Math.random()*w}cx.globalAlpha=.25+.6*Math.abs(Math.sin(t*1.4+p.p));cx.beginPath();cx.arc(p.x,p.y,p.s*(w/700),0,7);cx.fill()});cx.globalAlpha=1;
  st.raf=requestAnimationFrame(frame)}
 st.raf=requestAnimationFrame(frame);
 return{stop:function(){st.dead=true;cancelAnimationFrame(st.raf);window.removeEventListener('resize',rz)},state:st}}
// علم على راية متموّجة
function FlagBanner(cv,f,o){o=o||{};var cx=cv.getContext('2d'),dead=false,raise=o.raise?0:1,t0=0,low=(navigator.hardwareConcurrency||4)<=4;
 function frame(ts){if(dead)return;if(!t0)t0=ts;var t=(ts-t0)/1000,W=cv.width=cv.clientWidth*Math.min(2,window.devicePixelRatio||1),H=cv.height=cv.clientHeight*Math.min(2,window.devicePixelRatio||1);cx.clearRect(0,0,W,H);
  if(o.raise&&raise<1)raise=Math.min(1,t/(o.raise||2));var e=1-Math.pow(1-raise,3);
  var px=W*.12,top=H*.04,bot=H*.98;var g=cx.createLinearGradient(px-5,0,px+5,0);g.addColorStop(0,'#6b5a2a');g.addColorStop(.5,'#f1d77a');g.addColorStop(1,'#6b5a2a');cx.fillStyle=g;cx.fillRect(px-W*.012,top,W*.024,bot-top);cx.fillStyle='#f1d77a';cx.beginPath();cx.arc(px,top,W*.03,0,7);cx.fill();
  var fw=W*.78,fh=H*.5,fy=lerp(bot-fh,top+H*.05,e),N=26,col=[];
  var p=f.pat||'stripes',a=f.c1||'#c9a227',b=f.c2||'#2e8b57',ic=f.icon||'★';
  // نرسم العلم أولًا على لوحة ثم نقطّعه إلى شرائح عمودية تتموج
  var fc=mkCanvas(220,150),fx=fc.getContext('2d');
  if(p==='stripes'){fx.fillStyle=a;fx.fillRect(0,0,220,50);fx.fillStyle=b;fx.fillRect(0,50,220,50);fx.fillStyle=a;fx.fillRect(0,100,220,50)}else if(p==='cross'){fx.fillStyle=a;fx.fillRect(0,0,220,150);fx.fillStyle=b;fx.fillRect(70,0,34,150);fx.fillRect(0,58,220,34)}else{fx.fillStyle=a;fx.fillRect(0,0,220,150);fx.fillStyle=b;fx.fillRect(110,0,110,150)}
  fx.fillStyle='#fff';fx.strokeStyle='rgba(0,0,0,.45)';fx.lineWidth=3;fx.font='bold 74px serif';fx.textAlign='center';fx.textBaseline='middle';fx.strokeText(ic,110,78);fx.fillText(ic,110,78);
  var sw=fw/N;for(var i=0;i<N;i++){var u=i/N,amp=(H*.022)*u*(low?.7:1),wy=Math.sin(t*3.2-u*7)*amp,sh=1+Math.cos(t*3.2-u*7)*.07*u;cx.drawImage(fc,u*220,0,220/N+1,150,px+i*sw,fy+wy,sw+1,fh);cx.fillStyle='rgba(0,0,0,'+(.18-.18*sh+.05*u).toFixed(3)+')';cx.fillRect(px+i*sw,fy+wy,sw+1,fh);cx.fillStyle='rgba(255,255,255,'+Math.max(0,(sh-1)*1.4).toFixed(3)+')';cx.fillRect(px+i*sw,fy+wy,sw+1,fh)}
  cx.strokeStyle='#f1d77a';cx.lineWidth=2;cx.strokeRect(px,fy,0,fh);
  requestAnimationFrame(frame)}
 requestAnimationFrame(frame);return{stop:function(){dead=true}}}
// ألعاب نارية/قصاصات احتفال
function Fireworks(cv){var cx=cv.getContext('2d'),dead=false,P=[],last=0,low=(navigator.hardwareConcurrency||4)<=4;
 function burst(x,y,col){var n=low?26:46;for(var i=0;i<n;i++){var a=Math.random()*6.283,s=60+Math.random()*180;P.push({x:x,y:y,vx:Math.cos(a)*s,vy:Math.sin(a)*s,l:1,c:col||['#f1d77a','#2e8b57','#ff8a5c','#fff'][i%4]})}}
 var tm=0;function frame(ts){if(dead)return;var dt=Math.min(.05,(ts-last)/1000||.016);last=ts;var W=cv.width=cv.clientWidth,H=cv.height=cv.clientHeight;cx.clearRect(0,0,W,H);tm+=dt;if(tm>.45&&tm<4.5&&Math.random()<.06)burst(W*(.15+Math.random()*.7),H*(.12+Math.random()*.35));
  P=P.filter(function(p){p.vy+=140*dt;p.x+=p.vx*dt;p.y+=p.vy*dt;p.vx*=.985;p.l-=dt*.7;if(p.l<=0)return false;cx.globalAlpha=p.l;cx.fillStyle=p.c;cx.beginPath();cx.arc(p.x,p.y,2.2,0,7);cx.fill();return true});cx.globalAlpha=1;requestAnimationFrame(frame)}
 requestAnimationFrame(frame);return{stop:function(){dead=true},burst:burst}}
window.Scene={Backdrop:Backdrop,FlagBanner:FlagBanner,Fireworks:Fireworks,rng:rng,pine:pine,ridge:ridge,mkCanvas:mkCanvas};
})();
