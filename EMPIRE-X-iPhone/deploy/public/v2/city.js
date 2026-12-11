/* EMPIRE X 2.0 — مشهد المدينة (Canvas 2.5D إجرائي). يعرض حالة الخادم فقط؛ لا يحسب شيئًا. */
(function(){
var W=360,H=440;
// مواضع القطع (إحداثيات منطقية) — القصر في المركز
var PLOTS={hq:{x:180,y:200,s:1.35},treasury:{x:262,y:150,s:1},farm:{x:92,y:158,s:1},lumberyard:{x:68,y:262,s:1},quarry:{x:292,y:262,s:1},mine:{x:232,y:332,s:1},warehouse:{x:122,y:338,s:1}};
var COL={hq:['#e8c766','#b8902f','#7a5d16'],treasury:['#f1d77a','#c9a227','#8a6d12'],farm:['#8fbf5a','#5f8f33','#3d6120'],lumberyard:['#b08457','#7d5a35','#4d3620'],quarry:['#b9b9b0','#8a8a82','#5b5b55'],mine:['#8a93a3','#5d6573','#383e49'],warehouse:['#c9b27a','#9c8650','#6b5a33']};
var C={cv:null,cx:null,data:null,sel:null,hint:null,t0:0,raf:0,parts:[],onTap:null,dpr:1,sc:1,ox:0,oy:0,lang:'ar'};
function sh(hex,f){var n=parseInt(hex.slice(1),16),r=n>>16,g=n>>8&255,b=n&255;r=Math.min(255,r*f|0);g=Math.min(255,g*f|0);b=Math.min(255,b*f|0);return'rgb('+r+','+g+','+b+')'}
function resize(){var cv=C.cv,r=cv.getBoundingClientRect();C.dpr=Math.min(2,window.devicePixelRatio||1);cv.width=r.width*C.dpr;cv.height=r.height*C.dpr;
 C.sc=Math.min(cv.width/W,cv.height/H);C.ox=(cv.width-W*C.sc)/2;C.oy=(cv.height-H*C.sc)/2}
function tile(cx,x,y,w,h,fill,stroke){cx.beginPath();cx.moveTo(x,y-h/2);cx.lineTo(x+w/2,y);cx.lineTo(x,y+h/2);cx.lineTo(x-w/2,y);cx.closePath();cx.fillStyle=fill;cx.fill();if(stroke){cx.strokeStyle=stroke;cx.lineWidth=1;cx.stroke()}}
function box(cx,x,y,w,d,h,c){ // مكعب إيزومتري: القاعدة مركزها (x,y)
 var hw=w/2,hd=d/2;
 cx.fillStyle=c[1];cx.beginPath();cx.moveTo(x-hw,y);cx.lineTo(x,y+hd);cx.lineTo(x,y+hd-h);cx.lineTo(x-hw,y-h);cx.fill();
 cx.fillStyle=c[2];cx.beginPath();cx.moveTo(x+hw,y);cx.lineTo(x,y+hd);cx.lineTo(x,y+hd-h);cx.lineTo(x+hw,y-h);cx.fill();
 cx.fillStyle=c[0];cx.beginPath();cx.moveTo(x,y-hd-h);cx.lineTo(x+hw,y-h);cx.lineTo(x,y+hd-h);cx.lineTo(x-hw,y-h);cx.fill()}
function drawB(cx,code,p,lvl,t,busy){
 var c=COL[code],k=Math.min(1,.55+lvl*.045)*p.s,x=p.x,y=p.y,w=54*k,d=30*k,h=(18+Math.min(lvl,20)*2.2)*k;
 if(code==='hq'){box(cx,x,y,w*1.1,d*1.1,h*1.1,c);box(cx,x,y-h*1.1,w*.7,d*.7,h*.55,c);
  cx.fillStyle='#e8c766';cx.beginPath();cx.moveTo(x,y-h*1.65-d*.35-16*k);cx.lineTo(x+7*k,y-h*1.65-d*.35);cx.lineTo(x-7*k,y-h*1.65-d*.35);cx.fill();
  cx.strokeStyle='#e8c766';cx.lineWidth=1.5;cx.beginPath();cx.moveTo(x,y-h*1.65-d*.35);cx.lineTo(x,y-h*1.65-d*.35-26*k);cx.stroke();
  cx.fillStyle='#2e8b57';var fl=Math.sin(t*3)*2;cx.beginPath();cx.moveTo(x,y-h*1.65-d*.35-26*k);cx.lineTo(x+14*k+fl,y-h*1.65-d*.35-21*k);cx.lineTo(x,y-h*1.65-d*.35-16*k);cx.fill()}
 else if(code==='treasury'){box(cx,x,y,w,d,h*.8,c);cx.fillStyle='#fff3b0';var g=.5+.5*Math.sin(t*2.4);cx.globalAlpha=.4+.5*g;cx.beginPath();cx.arc(x,y-h*.8-d/2-4,5*k,0,7);cx.fill();cx.globalAlpha=1}
 else if(code==='farm'){tile(cx,x,y,w*1.3,d*1.3,'#6b8f3a');for(var i=-2;i<=2;i++){cx.strokeStyle='#9bc45a';cx.lineWidth=2;cx.beginPath();cx.moveTo(x+i*8*k-14*k,y+i*4*k-6*k);cx.lineTo(x+i*8*k+14*k,y+i*4*k+8*k);cx.stroke()}box(cx,x-14*k,y-6*k,22*k,13*k,h*.6,c)}
 else if(code==='lumberyard'){box(cx,x,y,w*.9,d*.9,h*.55,c);for(var j=0;j<3;j++){cx.fillStyle='#3d6a2c';cx.beginPath();cx.moveTo(x-26*k+j*13*k,y-10*k);cx.lineTo(x-20*k+j*13*k,y-30*k);cx.lineTo(x-14*k+j*13*k,y-10*k);cx.fill()}}
 else if(code==='quarry'){tile(cx,x,y+4*k,w*1.2,d*1.2,'#6e6e66');box(cx,x-8*k,y,w*.6,d*.6,h*.7,c);box(cx,x+12*k,y+4*k,w*.4,d*.4,h*.4,c)}
 else if(code==='mine'){box(cx,x,y,w,d,h*.6,c);cx.fillStyle='#14171c';cx.beginPath();cx.ellipse(x,y-h*.2,9*k,8*k,0,Math.PI,0);cx.fill()}
 else{box(cx,x,y,w*1.1,d*1.1,h*.7,c);cx.fillStyle='rgba(0,0,0,.35)';cx.fillRect(x-7*k,y-h*.35,14*k,h*.35)}
 // مستوى
 cx.fillStyle='rgba(0,0,0,.65)';cx.beginPath();cx.arc(x,y+d/2+13,10,0,7);cx.fill();cx.strokeStyle='#c9a227';cx.lineWidth=1.2;cx.stroke();cx.fillStyle='#f1d77a';cx.font='bold 11px sans-serif';cx.textAlign='center';cx.textBaseline='middle';cx.fillText(lvl,x,y+d/2+13);
 if(busy){cx.save();cx.strokeStyle='#e8c766';cx.lineWidth=1.5;cx.setLineDash([3,3]);cx.lineDashOffset=-t*10;for(var s=0;s<3;s++){cx.beginPath();cx.moveTo(x-w/2-4+s*10,y-h-d/2-2);cx.lineTo(x-w/2-4+s*10,y+d/2);cx.stroke()}cx.restore()}}
function plot(cx,code,p,locked,t,hint){
 tile(cx,p.x,p.y+4,92*p.s,52*p.s,'rgba(20,30,22,.75)','rgba(201,162,39,'+(hint?(.5+.5*Math.sin(t*5)):.25)+')');
 if(hint){cx.fillStyle='rgba(232,199,102,'+(.15+.15*Math.sin(t*5))+')';cx.beginPath();cx.moveTo(p.x,p.y+4-26*p.s);cx.lineTo(p.x+46*p.s,p.y+4);cx.lineTo(p.x,p.y+4+26*p.s);cx.lineTo(p.x-46*p.s,p.y+4);cx.fill()}
 cx.fillStyle=locked?'#6a6a6a':'#c9a227';cx.font='bold 22px sans-serif';cx.textAlign='center';cx.textBaseline='middle';cx.fillText(locked?'🔒':'+',p.x,p.y+2)}
function frame(ts){
 var cx=C.cx,cv=C.cv;if(!C.t0)C.t0=ts;var t=(ts-C.t0)/1000;
 cx.setTransform(1,0,0,1,0,0);cx.clearRect(0,0,cv.width,cv.height);
 var g=cx.createLinearGradient(0,0,0,cv.height);g.addColorStop(0,'#050a08');g.addColorStop(.55,'#0d1a14');g.addColorStop(1,'#14231b');cx.fillStyle=g;cx.fillRect(0,0,cv.width,cv.height);
 cx.setTransform(C.sc,0,0,C.sc,C.ox,C.oy);
 // توهج
 var rg=cx.createRadialGradient(180,190,10,180,200,230);rg.addColorStop(0,'rgba(201,162,39,.22)');rg.addColorStop(1,'rgba(201,162,39,0)');cx.fillStyle=rg;cx.fillRect(0,0,W,H);
 // أرضية: شبكة معينات
 for(var gy=0;gy<14;gy++)for(var gx=0;gx<8;gx++){var X=gx*52+(gy%2?26:0)-10,Y=gy*30+40;tile(cx,X,Y,52,30,(gx+gy)%2?'#16271d':'#122019','rgba(201,162,39,.05)')}
 var d=C.data;if(d){
  var order=Object.keys(PLOTS).sort(function(a,b){return PLOTS[a].y-PLOTS[b].y});
  var busyCodes={};(d.queue||[]).forEach(function(q){busyCodes[q.code]=q});
  order.forEach(function(code){var b=(d.buildings||[]).find(function(x){return x.code===code}),p=PLOTS[code];if(!b)return;
   var lvl=b.level|0,locked=b.locked,q=busyCodes[code];
   if(lvl<1&&!q){plot(cx,code,p,locked,t,C.hint===code)}
   else{tile(cx,p.x,p.y+4,92*p.s,52*p.s,'rgba(20,30,22,.6)','rgba(201,162,39,.35)');
    if(lvl>=1)drawB(cx,code,p,lvl,t,!!q);else{tile(cx,p.x,p.y+4,92*p.s,52*p.s,'rgba(201,162,39,.12)');drawB(cx,code,p,1,t,true);cx.globalAlpha=.55;cx.fillStyle='#0d1a14';cx.fillRect(p.x-30,p.y-40,60,56);cx.globalAlpha=1}
    if(q){var tot=Math.max(1,q.total_s||1),left=Math.max(0,(new Date(q.ends_at).getTime()-Date.now())/1000),pr=Math.min(1,1-left/tot);
     cx.strokeStyle='rgba(255,255,255,.15)';cx.lineWidth=3;cx.beginPath();cx.arc(p.x,p.y-52*p.s,11,0,7);cx.stroke();cx.strokeStyle='#e8c766';cx.beginPath();cx.arc(p.x,p.y-52*p.s,11,-Math.PI/2,-Math.PI/2+pr*6.283);cx.stroke();
     cx.fillStyle='#e8c766';cx.font='bold 9px sans-serif';cx.textAlign='center';cx.textBaseline='middle';cx.fillText(left>=60?Math.ceil(left/60)+'m':Math.ceil(left)+'s',p.x,p.y-52*p.s)}
    if(C.hint===code){cx.strokeStyle='rgba(232,199,102,'+(.5+.5*Math.sin(t*5))+')';cx.lineWidth=2;cx.beginPath();cx.arc(p.x,p.y-12,46,0,7);cx.stroke()}}
   if(C.sel===code){cx.strokeStyle='#fff';cx.lineWidth=1.5;cx.setLineDash([4,3]);cx.beginPath();cx.arc(p.x,p.y-8,44*p.s,0,7);cx.stroke();cx.setLineDash([])}
  });
  // جزيئات دخان من القصر والمزرعة
  if(Math.random()<.08){C.parts.push({x:PLOTS.farm.x-14,y:PLOTS.farm.y-26,a:1,vx:.15,vy:-.35,r:3})}
  if(Math.random()<.06){C.parts.push({x:PLOTS.treasury.x+(Math.random()*20-10),y:PLOTS.treasury.y-32,a:1,vx:0,vy:-.25,r:2,gold:1})}
  C.parts=C.parts.filter(function(p){p.x+=p.vx;p.y+=p.vy;p.a-=.012;if(p.a<=0)return false;cx.fillStyle=p.gold?'rgba(241,215,122,'+p.a+')':'rgba(200,200,200,'+p.a*.35+')';cx.beginPath();cx.arc(p.x,p.y,p.r,0,7);cx.fill();return true});
 }
 C.raf=requestAnimationFrame(frame)}
C.mount=function(cv,onTap){C.cv=cv;C.cx=cv.getContext('2d');C.onTap=onTap;resize();window.addEventListener('resize',resize);
 cv.addEventListener('pointerdown',function(e){var r=cv.getBoundingClientRect(),px=(e.clientX-r.left)*C.dpr,py=(e.clientY-r.top)*C.dpr,x=(px-C.ox)/C.sc,y=(py-C.oy)/C.sc,best=null,bd=1e9;
  Object.keys(PLOTS).forEach(function(k){var p=PLOTS[k],dx=x-p.x,dy=(y-(p.y-8))*1.0,dd=dx*dx+dy*dy;if(dd<46*46*p.s*p.s&&dd<bd){bd=dd;best=k}});
  if(best){C.sel=best;C.onTap&&C.onTap(best)}});
 cancelAnimationFrame(C.raf);C.t0=0;C.raf=requestAnimationFrame(frame)};
C.update=function(d){C.data=d};C.select=function(c){C.sel=c};C.setHint=function(c){C.hint=c};C.resize=resize;
C.unmount=function(){cancelAnimationFrame(C.raf);window.removeEventListener('resize',resize)};
window.City=C;
})();
