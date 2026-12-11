/* EMPIRE X 2.0 — خريطة العالم (نظام سداسي في الخلفية، تمثيل بصري تضاريسي). Canvas مع تكبير وتحريك. تعرض بيانات الخادم فقط. */
(function(){
var S3=Math.sqrt(3),SZ=34,R=Scene.rng;
var NB=[[1,0],[1,-1],[0,-1],[-1,0],[-1,1],[0,1]];
function px(c){return[SZ*S3*(c.q+c.r/2),SZ*1.5*c.r]}
function hexPath(x,cx,cy,s){x.beginPath();for(var i=0;i<6;i++){var a=Math.PI/180*(60*i-30);var X=cx+s*Math.cos(a),Y=cy+s*Math.sin(a);i?x.lineTo(X,Y):x.moveTo(X,Y)}x.closePath()}
var BASE={plains:['#8fc15a','#5f9a3c'],forest:['#3e7a45','#245a31'],mountain:['#9a9a9e','#5f6068'],water:['#2a77b8','#14497f'],desert:['#e2c47a','#b89548'],hills:['#9bb35c','#6e8a3c'],swamp:['#4f7a64','#2f5a49']};
function pine(x,cx,cy,s,r){x.fillStyle='#2a1a0e';x.fillRect(cx-s*.05,cy-s*.1,s*.1,s*.2);for(var i=0;i<3;i++){var w=s*(.42-i*.1),y=cy-s*.1-i*s*.26;var g=x.createLinearGradient(cx-w,y,cx+w,y);g.addColorStop(0,'#3f9a58');g.addColorStop(1,'#1c5a33');x.fillStyle=g;x.beginPath();x.moveTo(cx,y-s*.34);x.lineTo(cx+w,y);x.lineTo(cx-w,y);x.fill()}}
function peak(x,cx,cy,s,snow){var g=x.createLinearGradient(cx-s,cy,cx+s,cy);g.addColorStop(0,'#c9c9cf');g.addColorStop(.5,'#8a8a92');g.addColorStop(1,'#4f505a');x.fillStyle=g;x.beginPath();x.moveTo(cx-s*.62,cy);x.lineTo(cx-s*.05,cy-s*.95);x.lineTo(cx+s*.62,cy);x.closePath();x.fill();x.fillStyle='rgba(0,0,10,.25)';x.beginPath();x.moveTo(cx-s*.05,cy-s*.95);x.lineTo(cx+s*.62,cy);x.lineTo(cx+s*.1,cy);x.closePath();x.fill();if(snow){x.fillStyle='#fff';x.beginPath();x.moveTo(cx-s*.05,cy-s*.95);x.lineTo(cx+s*.2,cy-s*.5);x.lineTo(cx+s*.05,cy-s*.58);x.lineTo(cx-s*.08,cy-s*.45);x.lineTo(cx-s*.25,cy-s*.55);x.closePath();x.fill()}}
function deco(x,c,cx,cy,r){
 var t=c.terrain;
 if(t==='forest'){for(var i=0;i<5;i++)pine(x,cx+(r()-.5)*SZ*1.1,cy+(r()-.35)*SZ*.9,SZ*(.55+r()*.25),r)}
 else if(t==='mountain'){peak(x,cx-SZ*.3,cy+SZ*.2,SZ*.62,true);peak(x,cx+SZ*.28,cy+SZ*.28,SZ*.5,r()<.6);peak(x,cx,cy-SZ*.05,SZ*.8,true)}
 else if(t==='hills'){x.fillStyle='rgba(60,90,30,.45)';[[-.3,.1,.5],[.3,.25,.42],[0,-.15,.45]].forEach(function(m){x.beginPath();x.ellipse(cx+m[0]*SZ,cy+m[1]*SZ,SZ*m[2],SZ*m[2]*.55,0,Math.PI,0);x.fill()});x.fillStyle='rgba(255,255,200,.25)';x.beginPath();x.ellipse(cx-SZ*.3,cy+SZ*.05,SZ*.3,SZ*.1,0,Math.PI,0);x.fill()}
 else if(t==='desert'){x.strokeStyle='rgba(120,80,20,.5)';x.lineWidth=1.4;for(var d=0;d<4;d++){var yy=cy-SZ*.3+d*SZ*.22;x.beginPath();x.moveTo(cx-SZ*.6,yy);x.quadraticCurveTo(cx-SZ*.2,yy-SZ*.16,cx+SZ*.1,yy);x.quadraticCurveTo(cx+SZ*.35,yy+SZ*.1,cx+SZ*.6,yy-SZ*.04);x.stroke()}if(r()<.4){x.strokeStyle='#3f7a3a';x.lineWidth=3;x.lineCap='round';var qx=cx+(r()-.5)*SZ*.7,qy=cy+SZ*.2;x.beginPath();x.moveTo(qx,qy);x.lineTo(qx,qy-SZ*.3);x.moveTo(qx,qy-SZ*.12);x.lineTo(qx+SZ*.12,qy-SZ*.12);x.lineTo(qx+SZ*.12,qy-SZ*.24);x.stroke()}}
 else if(t==='swamp'){x.strokeStyle='rgba(20,60,45,.7)';x.lineWidth=1.3;for(var k=0;k<6;k++){var rx=cx+(r()-.5)*SZ*1.2,ry=cy+(r()-.2)*SZ*.8;x.beginPath();x.moveTo(rx,ry);x.lineTo(rx,ry-SZ*.25);x.moveTo(rx+3,ry);x.lineTo(rx+4,ry-SZ*.2);x.stroke()}x.fillStyle='rgba(90,160,190,.35)';x.beginPath();x.ellipse(cx,cy+SZ*.2,SZ*.45,SZ*.15,0,0,7);x.fill()}
 else if(t==='plains'){x.strokeStyle='rgba(30,80,20,.45)';x.lineWidth=1.2;for(var g=0;g<7;g++){var gx=cx+(r()-.5)*SZ*1.3,gy=cy+(r()-.4)*SZ;x.beginPath();x.moveTo(gx,gy);x.lineTo(gx-2,gy-5);x.moveTo(gx,gy);x.lineTo(gx+2,gy-6);x.stroke()}
  if(r()<.35){x.fillStyle='rgba(230,200,90,.55)';for(var f=0;f<3;f++)x.fillRect(cx-SZ*.45+f*SZ*.3,cy+SZ*.18,SZ*.22,SZ*.3)}
  if(r()<.12){x.fillStyle='#b88a52';x.fillRect(cx-5,cy-5,10,8);x.fillStyle='#a33a2a';x.beginPath();x.moveTo(cx-7,cy-5);x.lineTo(cx,cy-12);x.lineTo(cx+7,cy-5);x.fill()}}
}
function resGlyph(x,res,cx,cy){var C={wood:'#a8703a',stone:'#c9ccd2',iron:'#7d8794',food:'#e3c050',gold:'#f1d77a'}[res]||'#fff';x.fillStyle='rgba(8,14,10,.78)';x.beginPath();x.arc(cx,cy,SZ*.2,0,7);x.fill();x.strokeStyle=C;x.lineWidth=1.6;x.stroke();x.fillStyle=C;if(res==='wood'){x.fillRect(cx-4,cy-2,8,4)}else if(res==='stone'){x.beginPath();x.moveTo(cx-4,cy+3);x.lineTo(cx-2,cy-3);x.lineTo(cx+3,cy-3);x.lineTo(cx+5,cy+3);x.fill()}else if(res==='iron'){x.fillRect(cx-5,cy-1,10,4);x.fillRect(cx-3,cy-4,6,3)}else if(res==='food'){x.fillRect(cx-.8,cy-5,1.6,10);x.beginPath();x.ellipse(cx-3,cy-1,1.6,3,-.5,0,7);x.ellipse(cx+3,cy-1,1.6,3,.5,0,7);x.fill()}else{x.beginPath();x.arc(cx,cy,3.5,0,7);x.fill()}}
function Map(el,o){
 var cells=o.cells||[],byQR={},ids={},cv=document.createElement('canvas');cv.style.cssText='width:100%;height:100%;display:block;touch-action:none';el.innerHTML='';el.appendChild(cv);var cx=cv.getContext('2d');
 cells.forEach(function(c){byQR[c.q+','+c.r]=c;ids[c.id]=c;var p=px(c);c.x=p[0];c.y=p[1]});
 var minx=1e9,maxx=-1e9,miny=1e9,maxy=-1e9;cells.forEach(function(c){minx=Math.min(minx,c.x);maxx=Math.max(maxx,c.x);miny=Math.min(miny,c.y);maxy=Math.max(maxy,c.y)});
 var PAD=SZ*2,W=maxx-minx+PAD*2,H=maxy-miny+PAD*2,OX=-minx+PAD,OY=-miny+PAD;
 // مسافة إلى الماء (ارتفاع تقريبي) لتوليد الأنهار
 var dist={},q=[];cells.forEach(function(c){if(c.terrain==='water'){dist[c.id]=0;q.push(c)}});while(q.length){var c0=q.shift();NB.forEach(function(d){var n=byQR[(c0.q+d[0])+','+(c0.r+d[1])];if(n&&dist[n.id]==null){dist[n.id]=dist[c0.id]+1;q.push(n)}})}
 var rivers=[],rr=R(cells.length*7+3);
 cells.filter(function(c){return(c.terrain==='mountain'||c.terrain==='hills')&&dist[c.id]>=4}).sort(function(a,b){return(a.id*2654435761%97)-(b.id*2654435761%97)}).slice(0,4).forEach(function(s){var path=[s],cur=s,guard=0;while(dist[cur.id]>0&&guard++<30){var opts=NB.map(function(d){return byQR[(cur.q+d[0])+','+(cur.r+d[1])]}).filter(function(n){return n&&dist[n.id]<dist[cur.id]});if(!opts.length)break;cur=opts[(rr()*opts.length)|0];path.push(cur)}if(path.length>3)rivers.push(path)});
 // طبقة ثابتة
 var K=Math.min(2,Math.max(1,(window.devicePixelRatio||1)*.9)),st=Scene.mkCanvas(Math.ceil(W*K),Math.ceil(H*K)),sx=st.getContext('2d');sx.scale(K,K);sx.translate(OX,OY);
 var sea=sx.createRadialGradient(W/2-OX,H/2-OY,10,W/2-OX,H/2-OY,Math.max(W,H)*.7);sea.addColorStop(0,'#1f6aa8');sea.addColorStop(1,'#0b2f5a');sx.fillStyle=sea;sx.fillRect(-OX,-OY,W,H);
 var wr=R(5);sx.strokeStyle='rgba(255,255,255,.07)';sx.lineWidth=1.2;for(var wv=0;wv<260;wv++){var wx=wr()*W-OX,wy=wr()*H-OY;sx.beginPath();sx.moveTo(wx,wy);sx.quadraticCurveTo(wx+9,wy-4,wx+18,wy);sx.stroke()}
 cells.forEach(function(c){var b=BASE[c.terrain]||BASE.plains,g=sx.createRadialGradient(c.x-SZ*.25,c.y-SZ*.35,2,c.x,c.y,SZ*1.05);g.addColorStop(0,b[0]);g.addColorStop(1,b[1]);hexPath(sx,c.x,c.y,SZ*1.005);sx.fillStyle=g;sx.fill();if(c.terrain!=='water'){sx.strokeStyle='rgba(0,0,0,.22)';sx.lineWidth=.8;sx.stroke()}});
 // سواحل
 sx.lineCap='round';cells.forEach(function(c){if(c.terrain==='water')return;for(var i=0;i<6;i++){var n=byQR[(c.q+NB[i][0])+','+(c.r+NB[i][1])];if(n&&n.terrain!=='water')continue;var a1=Math.PI/180*(60*i-30-60+60),a0=Math.PI/180*(60*(i)-30),a2=Math.PI/180*(60*(i+1)-30);
   // اتجاه الجار i يقابل الضلع بين الزاويتين i-1 و i حسب ترتيب NB؛ نرسم الضلع الأقرب
   var ang=Math.atan2(NB[i][1]*1.5,S3*(NB[i][0]+NB[i][1]/2)),best=0,bd=9;for(var k=0;k<6;k++){var mid=Math.PI/180*(60*k);var dd=Math.abs(Math.atan2(Math.sin(mid-ang),Math.cos(mid-ang)));if(dd<bd){bd=dd;best=k}}
   var A=Math.PI/180*(60*best-30),B=Math.PI/180*(60*best+30);sx.strokeStyle='rgba(235,250,255,.8)';sx.lineWidth=3;sx.beginPath();sx.moveTo(c.x+SZ*Math.cos(A),c.y+SZ*Math.sin(A));sx.lineTo(c.x+SZ*Math.cos(B),c.y+SZ*Math.sin(B));sx.stroke()}});
 // أنهار
 rivers.forEach(function(p){var P=p.map(function(c,i){return[c.x+Math.sin(i*1.7)*4,c.y+Math.cos(i*1.3)*3]});var n=p.length;if(p[n-1].terrain==='water'){P[n-1]=[(p[n-1].x+p[n-2].x)/2,(p[n-1].y+p[n-2].y)/2]}
 sx.lineCap='round';sx.lineJoin='round';for(var pass=0;pass<2;pass++){sx.lineWidth=pass?3:5.5;sx.strokeStyle=pass?'#6fc3f0':'rgba(10,60,120,.75)';sx.beginPath();sx.moveTo(P[0][0],P[0][1]);for(var i=1;i<P.length;i++){var m=[(P[i-1][0]+P[i][0])/2,(P[i-1][1]+P[i][1])/2];sx.quadraticCurveTo(P[i-1][0],P[i-1][1],m[0],m[1])}sx.lineTo(P[P.length-1][0],P[P.length-1][1]);sx.stroke()}});
 cells.forEach(function(c){if(c.terrain==='water')return;var r=R(c.id*977+13);deco(sx,c,c.x,c.y+SZ*.05,r);if(c.resource_type)resGlyph(sx,c.resource_type,c.x+SZ*.46,c.y-SZ*.38)});
 // حالة
 var view={s:1,x:0,y:0},sel=o.sel||null,sug=(o.sug||[]).slice(),mine=o.mine||null,t0=performance.now(),dead=false,low=(navigator.hardwareConcurrency||4)<=4,drag=null,pin=null,moved=0;
 function fit(){var r=cv.getBoundingClientRect(),d=Math.min(window.devicePixelRatio||1,2);cv.width=r.width*d;cv.height=r.height*d;view.s=Math.min(cv.width/W,cv.height/H)*.98;view.min=view.s*.8;view.max=view.s*5;view.x=(cv.width-W*view.s)/2;view.y=(cv.height-H*view.s)/2;if(mine&&ids[mine]&&o.focusMine){view.s=view.min*2.4;view.x=cv.width/2-(ids[mine].x+OX)*view.s;view.y=cv.height/2-(ids[mine].y+OY)*view.s}clamp()}
 function clamp(){var vw=W*view.s,vh=H*view.s;view.x=vw<cv.width?(cv.width-vw)/2:Math.min(0,Math.max(cv.width-vw,view.x));view.y=vh<cv.height?(cv.height-vh)/2:Math.min(0,Math.max(cv.height-vh,view.y))}
 function toWorld(ex,ey){var r=cv.getBoundingClientRect(),d=cv.width/r.width,X=(ex-r.left)*d,Y=(ey-r.top)*d;return[(X-view.x)/view.s-OX,(Y-view.y)/view.s-OY]}
 function pick(ex,ey){var p=toWorld(ex,ey),best=null,bd=1e9;cells.forEach(function(c){var dx=c.x-p[0],dy=c.y-p[1],dd=dx*dx+dy*dy;if(dd<SZ*SZ*.95&&dd<bd){bd=dd;best=c}});return best}
 function zoomAt(ex,ey,f){var r=cv.getBoundingClientRect(),d=cv.width/r.width,X=(ex-r.left)*d,Y=(ey-r.top)*d,ns=Math.max(view.min,Math.min(view.max,view.s*f)),k=ns/view.s;view.x=X-(X-view.x)*k;view.y=Y-(Y-view.y)*k;view.s=ns;clamp()}
 var ptrs={};cv.addEventListener('pointerdown',function(e){cv.setPointerCapture(e.pointerId);ptrs[e.pointerId]={x:e.clientX,y:e.clientY};moved=0;if(Object.keys(ptrs).length===2){var a=Object.values(ptrs);pin={d:Math.hypot(a[0].x-a[1].x,a[0].y-a[1].y)}}});
 cv.addEventListener('pointermove',function(e){var p=ptrs[e.pointerId];if(!p)return;var dx=e.clientX-p.x,dy=e.clientY-p.y;p.x=e.clientX;p.y=e.clientY;var n=Object.keys(ptrs).length;if(n===1){var r=cv.getBoundingClientRect(),d=cv.width/r.width;view.x+=dx*d;view.y+=dy*d;moved+=Math.abs(dx)+Math.abs(dy);clamp()}else if(n===2&&pin){var a=Object.values(ptrs),nd=Math.hypot(a[0].x-a[1].x,a[0].y-a[1].y);zoomAt((a[0].x+a[1].x)/2,(a[0].y+a[1].y)/2,nd/pin.d);pin.d=nd;moved+=20}});
 function up(e){var wasOne=Object.keys(ptrs).length===1;delete ptrs[e.pointerId];if(Object.keys(ptrs).length<2)pin=null;if(wasOne&&moved<8&&e.type==='pointerup'){var c=pick(e.clientX,e.clientY);if(c&&o.onTap){sel=c.id;o.onTap(c,info(c))}}}
 cv.addEventListener('pointerup',up);cv.addEventListener('pointercancel',up);cv.addEventListener('wheel',function(e){e.preventDefault();zoomAt(e.clientX,e.clientY,e.deltaY<0?1.15:.87)},{passive:false});
 function info(c){var near=0,res={};NB.forEach(function(d){var n=byQR[(c.q+d[0])+','+(c.r+d[1])];if(n&&n.resource_type){near++;res[n.resource_type]=(res[n.resource_type]||0)+1}});return{near:near,res:res,dist:Math.max(Math.abs(c.q),Math.abs(c.r),Math.abs(c.q+c.r))}}
 // حدود الأراضي المملوكة
 function borders(){var out=[];cells.forEach(function(c){if(!c.owner_empire_id)return;for(var k=0;k<6;k++){var ang=Math.PI/180*(60*k),nx=c.q,ny=c.r;var cand=NB.map(function(d,i){var nn=byQR[(c.q+d[0])+','+(c.r+d[1])],ax=S3*(d[0]+d[1]/2),ay=1.5*d[1];return{n:nn,a:Math.atan2(ay,ax)}});var m=cand.find(function(z){var dd=Math.abs(Math.atan2(Math.sin(z.a-ang),Math.cos(z.a-ang)));return dd<.2});if(!m||!m.n||m.n.owner_empire_id!==c.owner_empire_id)out.push([c,k])}});return out}
 var bord=borders();
 function frame(ts){if(dead)return;var t=(ts-t0)/1000;cx.setTransform(1,0,0,1,0,0);cx.clearRect(0,0,cv.width,cv.height);cx.fillStyle='#0b2f5a';cx.fillRect(0,0,cv.width,cv.height);
  cx.setTransform(view.s,0,0,view.s,view.x,view.y);cx.drawImage(st,0,0,W,H);cx.translate(OX,OY);
  if(!low){cx.strokeStyle='rgba(255,255,255,.08)';cx.lineWidth=1.4;for(var i=0;i<26;i++){var wx=((i*137.5+t*8)%W)-OX,wy=((i*71.3)%H)-OY;cx.beginPath();cx.moveTo(wx,wy);cx.quadraticCurveTo(wx+9,wy-4+Math.sin(t+i)*2,wx+18,wy);cx.stroke()}}
  // حدود
  bord.forEach(function(b){var c=b[0],k=b[1],A=Math.PI/180*(60*k-30),B=Math.PI/180*(60*k+30),me=c.id===mine;cx.strokeStyle=me?'#ffe27a':'#ff7a6a';cx.lineWidth=me?4:3;cx.shadowColor=me?'#f1d77a':'#ff5a4a';cx.shadowBlur=8;cx.beginPath();cx.moveTo(c.x+SZ*Math.cos(A),c.y+SZ*Math.sin(A));cx.lineTo(c.x+SZ*Math.cos(B),c.y+SZ*Math.sin(B));cx.stroke();cx.shadowBlur=0});
  // مواقع مقترحة
  sug.forEach(function(id){var c=ids[id];if(!c)return;var p=.5+.5*Math.sin(t*3+id);hexPath(cx,c.x,c.y,SZ*.98);cx.fillStyle='rgba(255,226,122,'+(.1+.18*p)+')';cx.fill();cx.strokeStyle='rgba(255,226,122,'+(.65+.35*p)+')';cx.lineWidth=2.6;cx.stroke()});
  // مواقع الدول
  cells.forEach(function(c){if(!c.owner_empire_id)return;var me=c.id===mine,fx=c.x,fy=c.y-SZ*.1,s=me?1.25:1;cx.fillStyle='#3a4250';cx.fillRect(fx-9*s,fy-3*s,18*s,12*s);cx.fillStyle='#252c38';cx.fillRect(fx-9*s,fy-3*s,5*s,12*s);cx.fillRect(fx+4*s,fy-3*s,5*s,12*s);cx.fillStyle=me?'#e8c766':'#c0392b';cx.beginPath();cx.moveTo(fx-10*s,fy-3*s);cx.lineTo(fx-7*s,fy-11*s);cx.lineTo(fx-4*s,fy-3*s);cx.moveTo(fx+4*s,fy-3*s);cx.lineTo(fx+7*s,fy-11*s);cx.lineTo(fx+10*s,fy-3*s);cx.fill();cx.strokeStyle='#d9d9d9';cx.lineWidth=1.2;cx.beginPath();cx.moveTo(fx,fy-3*s);cx.lineTo(fx,fy-20*s);cx.stroke();var fl=Math.sin(t*4)*1.8;var fc=me&&o.flag?o.flag:null;if(fc){cx.fillStyle=fc.c1;cx.beginPath();cx.moveTo(fx,fy-20*s);cx.lineTo(fx+12*s+fl,fy-18*s);cx.lineTo(fx+12*s+fl,fy-12*s);cx.lineTo(fx,fy-13*s);cx.fill();cx.fillStyle=fc.c2;cx.beginPath();cx.moveTo(fx+6*s,fy-19*s);cx.lineTo(fx+12*s+fl,fy-18*s);cx.lineTo(fx+12*s+fl,fy-12*s);cx.lineTo(fx+6*s,fy-12.6*s);cx.fill()}else{cx.fillStyle=me?'#e8c766':'#e0584a';cx.beginPath();cx.moveTo(fx,fy-20*s);cx.lineTo(fx+12*s+fl,fy-17*s);cx.lineTo(fx,fy-13*s);cx.fill()}
   if(me&&o.name){cx.font='bold 13px Cairo,sans-serif';cx.textAlign='center';var tw=cx.measureText(o.name).width+16;cx.fillStyle='rgba(6,12,8,.82)';cx.beginPath();cx.roundRect(fx-tw/2,fy+12,tw,19,9);cx.fill();cx.strokeStyle='#d8aa2e';cx.lineWidth=1.2;cx.stroke();cx.fillStyle='#f1d77a';cx.fillText(o.name,fx,fy+26)}});
  if(sel&&ids[sel]){var c=ids[sel];hexPath(cx,c.x,c.y,SZ*1.02);cx.strokeStyle='#fff';cx.lineWidth=3;cx.setLineDash([6,4]);cx.lineDashOffset=-t*14;cx.stroke();cx.setLineDash([])}
  requestAnimationFrame(frame)}
 fit();requestAnimationFrame(frame);var rz=function(){fit()};window.addEventListener('resize',rz);
 return{setSel:function(id){sel=id},setSug:function(a){sug=a||[]},zoom:function(f){var r=cv.getBoundingClientRect();zoomAt(r.left+r.width/2,r.top+r.height/2,f)},reset:fit,destroy:function(){dead=true;window.removeEventListener('resize',rz)},info:info,cell:function(id){return ids[id]},pt:function(id){var c=ids[id],r=cv.getBoundingClientRect(),d=cv.width/r.width;return[r.left+((c.x+OX)*view.s+view.x)/d,r.top+((c.y+OY)*view.s+view.y)/d]}}}
window.WorldMap=Map;
})();
