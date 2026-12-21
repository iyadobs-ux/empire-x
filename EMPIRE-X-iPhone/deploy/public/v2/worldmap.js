/* EMPIRE X 2.0 — خريطة العالم (نظام سداسي في الخلفية، تمثيل بصري تضاريسي). Canvas مع تكبير وتحريك. تعرض بيانات الخادم فقط. */
(function(){
var S3=Math.sqrt(3),SZ=34,R=Scene.rng;
var NB=[[1,0],[1,-1],[0,-1],[-1,0],[-1,1],[0,1]];
function px(c){return[SZ*S3*(c.q+c.r/2),SZ*1.5*c.r]}
function hexPath(x,cx,cy,s){x.beginPath();for(var i=0;i<6;i++){var a=Math.PI/180*(60*i-30);var X=cx+s*Math.cos(a),Y=cy+s*Math.sin(a);i?x.lineTo(X,Y):x.moveTo(X,Y)}x.closePath()}
var BASE={plains:['#87975b','#697b49'],forest:['#476c48','#35543b'],mountain:['#88877b','#64665e'],water:['#24566b','#194354'],desert:['#c4ab75','#a38a59'],hills:['#92945e','#717b4d'],swamp:['#56786b','#3e6054']};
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

var RMQ=window.matchMedia&&matchMedia('(prefers-reduced-motion: reduce)');
var TN={plains:['سهول','Plains'],forest:['غابات','Forest'],mountain:['جبال','Mountains'],water:['مياه','Water'],desert:['صحراء','Desert'],hills:['تلال','Hills'],swamp:['مستنقعات','Swamp']};
var RN={wood:['أخشاب','Wood'],stone:['حجر','Stone'],iron:['حديد','Iron'],food:['غذاء','Food'],gold:['ذهب','Gold']};
function mix(a,b,t){function h(s){var n=parseInt(s.slice(1),16);return[n>>16,n>>8&255,n&255]}var A=h(a),B=h(b);return'rgb('+(A[0]+(B[0]-A[0])*t|0)+','+(A[1]+(B[1]-A[1])*t|0)+','+(A[2]+(B[2]-A[2])*t|0)+')'}
function rr(x,X,Y,w,h,r){x.beginPath();x.moveTo(X+r,Y);x.arcTo(X+w,Y,X+w,Y+h,r);x.arcTo(X+w,Y+h,X,Y+h,r);x.arcTo(X,Y+h,X,Y,r);x.arcTo(X,Y,X+w,Y,r);x.closePath()}
// اتجاه الجار -> رقم ضلع السداسي (ضلع k بين الزاويتين 60k-30 و60k+30)
var EDGE=NB.map(function(d){var a=Math.atan2(1.5*d[1],S3*(d[0]+d[1]/2));return((Math.round(a/(Math.PI/3))%6)+6)%6});
function Map(el,o){
 var made=[];function mkc(w,h){var c=Scene.mkCanvas(w,h);made.push(c);return c}function freeAll(){made.forEach(function(c){try{c.width=0;c.height=0}catch(e){}});made.length=0}
 var cells=o.cells||[],byQR={},ids={},cv=document.createElement('canvas');cv.style.cssText='width:100%;height:100%;display:block;touch-action:none';el.innerHTML='';el.appendChild(cv);var cx=cv.getContext('2d');
 var RM=!!(RMQ&&RMQ.matches),lang=document.documentElement.lang==='en'?1:0;
 cells.forEach(function(c){byQR[c.q+','+c.r]=c;ids[c.id]=c;var p=px(c);c.x=p[0];c.y=p[1]});
 function nbr(c,i){return byQR[(c.q+NB[i][0])+','+(c.r+NB[i][1])]}
 var minx=1e9,maxx=-1e9,miny=1e9,maxy=-1e9;cells.forEach(function(c){minx=Math.min(minx,c.x);maxx=Math.max(maxx,c.x);miny=Math.min(miny,c.y);maxy=Math.max(maxy,c.y)});
 if(!cells.length){minx=maxx=miny=maxy=0}
 var PAD=SZ*2.2,W=maxx-minx+PAD*2,H=maxy-miny+PAD*2,OX=-minx+PAD,OY=-miny+PAD;
 // مسافة إلى الماء / إلى اليابسة
 function bfs(test){var d={},q=[];cells.forEach(function(c){if(test(c)){d[c.id]=0;q.push(c)}});for(var h=0;h<q.length;h++){var c0=q[h];NB.forEach(function(_,i){var n=nbr(c0,i);if(n&&d[n.id]==null){d[n.id]=d[c0.id]+1;q.push(n)}})}return d}
 var dist=bfs(function(c){return c.terrain==='water'}),dl=bfs(function(c){return c.terrain!=='water'});
 // ارتفاع ناعم (متوسط ضوضاء الجيران) لتظليل الأحياء
 var nz={};cells.forEach(function(c){nz[c.id]=Scene.rng(c.q*73856093^c.r*19349663^7)()});
 var elev={};cells.forEach(function(c){var s=nz[c.id]*2,n=2;NB.forEach(function(_,i){var m=nbr(c,i);if(m){s+=nz[m.id];n++}});elev[c.id]=s/n});
 var rivers=[],rr0=R(cells.length*7+3);
 cells.filter(function(c){return(c.terrain==='mountain'||c.terrain==='hills')&&dist[c.id]>=4}).sort(function(a,b){return(a.id*2654435761%97)-(b.id*2654435761%97)}).slice(0,4).forEach(function(s){var path=[s],cur=s,guard=0;while(dist[cur.id]>0&&guard++<30){var opts=NB.map(function(_,i){return nbr(cur,i)}).filter(function(n){return n&&dist[n.id]<dist[cur.id]});if(!opts.length)break;cur=opts[(rr0()*opts.length)|0];path.push(cur)}if(path.length>3)rivers.push(path)});
 var K=Math.min(2,Math.max(1,(window.devicePixelRatio||1)*.9));if(W*H>9e6)K=Math.min(K,1.25);
 var low=(navigator.hardwareConcurrency||4)<=4;
 // ===== طبقة البحر (معتمة) =====
 var seaC=mkc(Math.ceil(W*K),Math.ceil(H*K)),sx=seaC.getContext('2d');sx.scale(K,K);sx.translate(OX,OY);
 var sea=sx.createRadialGradient(W/2-OX,H/2-OY,10,W/2-OX,H/2-OY,Math.max(W,H)*.72);sea.addColorStop(0,'#1f6078');sea.addColorStop(1,'#0a2438');sx.fillStyle=sea;sx.fillRect(-OX,-OY,W,H);
 cells.forEach(function(c){if(c.terrain!=='water')return;var d=Math.min(dl[c.id]==null?4:dl[c.id],4),col=mix('#3aa3b0','#123e56',Math.min(1,(d-1)/3));hexPath(sx,c.x,c.y,SZ*1.04);sx.fillStyle=col;sx.globalAlpha=.9;sx.fill();sx.globalAlpha=1});
 var sg=R(11);sx.fillStyle='rgba(255,255,255,.05)';for(var s0=0;s0<220;s0++){sx.beginPath();sx.arc(sg()*W-OX,sg()*H-OY,.8+sg()*1.6,0,7);sx.fill()}
 // نمط أمواج قابل للتبليط
 var TL=256,wt=mkc(TL,TL),wx=wt.getContext('2d'),wr=R(5);wx.lineCap='round';
 for(var wv=0;wv<46;wv++){var X=wr()*TL,Y=wr()*TL,L=10+wr()*16;wx.strokeStyle='rgba(255,255,255,'+(.10+wr()*.14)+')';wx.lineWidth=1+wr()*1.1;[[0,0],[-TL,0],[TL,0],[0,-TL],[0,TL]].forEach(function(of){wx.beginPath();wx.moveTo(X+of[0],Y+of[1]);wx.quadraticCurveTo(X+of[0]+L/2,Y+of[1]-4,X+of[0]+L,Y+of[1]);wx.stroke()})}
 var wpat=cx.createPattern(wt,'repeat');
 // ===== طبقة اليابسة (شفافة) =====
 var landC=mkc(Math.ceil(W*K),Math.ceil(H*K)),lx=landC.getContext('2d');lx.scale(K,K);lx.translate(OX,OY);
 var land=cells.filter(function(c){return c.terrain!=='water'}),coast=[];
 lx.save();lx.shadowColor='rgba(0,8,20,.55)';lx.shadowBlur=16;lx.shadowOffsetY=6;lx.fillStyle='#000';lx.beginPath();land.forEach(function(c){for(var i=0;i<6;i++){var a=Math.PI/180*(60*i-30),X=c.x+SZ*Math.cos(a),Y=c.y+SZ*Math.sin(a);i?lx.lineTo(X,Y):lx.moveTo(X,Y);if(i===5)lx.closePath()}});lx.fill();lx.restore();
 land.forEach(function(c){var b=BASE[c.terrain]||BASE.plains,e=elev[c.id],g=lx.createRadialGradient(c.x-SZ*.25,c.y-SZ*.35,2,c.x,c.y,SZ*1.05);g.addColorStop(0,b[0]);g.addColorStop(1,b[1]);hexPath(lx,c.x,c.y,SZ*1.006);lx.fillStyle=g;lx.fill();
  lx.save();lx.clip();
  // ضوء من أعلى اليسار وظل أسفل اليمين + ارتفاع
  var lg=lx.createLinearGradient(c.x-SZ,c.y-SZ,c.x+SZ,c.y+SZ);lg.addColorStop(0,'rgba(255,248,214,.16)');lg.addColorStop(.5,'rgba(255,255,255,0)');lg.addColorStop(1,'rgba(6,16,10,.20)');lx.fillStyle=lg;lx.fillRect(c.x-SZ,c.y-SZ,SZ*2,SZ*2);
  lx.fillStyle=e>.5?'rgba(255,250,215,'+((e-.5)*.30)+')':'rgba(8,24,14,'+((.5-e)*.30)+')';lx.fillRect(c.x-SZ,c.y-SZ,SZ*2,SZ*2);
  // دمج الحواف بين الأحياء + شاطئ رملي
  for(var i=0;i<6;i++){var n=nbr(c,i),k=EDGE[i],mx=c.x+SZ*.866*Math.cos(Math.PI/3*k),my=c.y+SZ*.866*Math.sin(Math.PI/3*k),ux=Math.cos(Math.PI/3*k),uy=Math.sin(Math.PI/3*k);
   var col=null,al=.6,w=.62;if(!n||n.terrain==='water'){col='#d8c58c';al=.50;w=.40}else if(n.terrain!==c.terrain){col=(BASE[n.terrain]||BASE.plains)[0]}
   if(col){var eg=lx.createLinearGradient(mx,my,mx-ux*SZ*w,my-uy*SZ*w);eg.addColorStop(0,col);eg.addColorStop(1,'rgba(0,0,0,0)');lx.globalAlpha=al;lx.fillStyle=eg;lx.fillRect(c.x-SZ,c.y-SZ,SZ*2,SZ*2);lx.globalAlpha=1}}
  var grain=R(c.id*431+19),NG=low?40:70;for(var j=0;j<NG;j++){lx.fillStyle=j%2?'rgba(255,239,187,.08)':'rgba(20,30,17,.09)';lx.fillRect(c.x+(grain()-.5)*SZ*2,c.y+(grain()-.5)*SZ*2,1+grain()*2,1+grain()*2)}
  lx.restore();hexPath(lx,c.x,c.y,SZ*1.006);lx.strokeStyle='rgba(20,30,16,.10)';lx.lineWidth=.6;lx.stroke()});
 // سواحل (رمل + سطر زبد يُحرَّك)
 land.forEach(function(c){for(var i=0;i<6;i++){var n=nbr(c,i);if(n&&n.terrain!=='water')continue;var k=EDGE[i],A=Math.PI/180*(60*k-30),B=Math.PI/180*(60*k+30),a=[c.x+SZ*Math.cos(A),c.y+SZ*Math.sin(A)],b=[c.x+SZ*Math.cos(B),c.y+SZ*Math.sin(B)];coast.push([a,b]);
  lx.lineCap='round';lx.strokeStyle='rgba(235,222,170,.40)';lx.lineWidth=5;lx.beginPath();lx.moveTo(a[0],a[1]);lx.lineTo(b[0],b[1]);lx.stroke();lx.strokeStyle='rgba(205,188,139,.78)';lx.lineWidth=1.7;lx.beginPath();lx.moveTo(a[0],a[1]);lx.lineTo(b[0],b[1]);lx.stroke()}});
 rivers.forEach(function(p){var P=p.map(function(c,i){return[c.x+Math.sin(i*1.7)*4,c.y+Math.cos(i*1.3)*3]});var n=p.length;if(p[n-1].terrain==='water'){P[n-1]=[(p[n-1].x+p[n-2].x)/2,(p[n-1].y+p[n-2].y)/2]}
 lx.lineCap='round';lx.lineJoin='round';for(var pass=0;pass<2;pass++){lx.lineWidth=pass?3:5.5;lx.strokeStyle=pass?'#6fc3f0':'rgba(10,60,120,.75)';lx.beginPath();lx.moveTo(P[0][0],P[0][1]);for(var i=1;i<P.length;i++){var m=[(P[i-1][0]+P[i][0])/2,(P[i-1][1]+P[i][1])/2];lx.quadraticCurveTo(P[i-1][0],P[i-1][1],m[0],m[1])}lx.lineTo(P[P.length-1][0],P[P.length-1][1]);lx.stroke()}});
 land.slice().sort(function(a,b){return a.y-b.y}).forEach(function(c){var r=R(c.id*977+13);deco(lx,c,c.x,c.y+SZ*.05,r);if(c.resource_type)resGlyph(lx,c.resource_type,c.x+SZ*.46,c.y-SZ*.38)});
 // ===== خريطة مصغّرة (طبقة ثابتة) =====
 var MW=96,MH=Math.max(40,Math.min(120,Math.round(MW*H/Math.max(1,W)))),mini=mkc(MW*2,MH*2),mn=mini.getContext('2d');mn.scale(2*MW/W,2*MH/H);mn.translate(OX,OY);mn.fillStyle='#0f3347';mn.fillRect(-OX,-OY,W,H);
 var MC={plains:'#7f9254',forest:'#3f6a45',mountain:'#8b8a82',water:'#1d5068',desert:'#c3aa72',hills:'#8c915b',swamp:'#4f7566'};
 cells.forEach(function(c){hexPath(mn,c.x,c.y,SZ*1.15);mn.fillStyle=MC[c.terrain]||MC.plains;mn.fill()});
 // ===== حالة =====
 var view={s:1,x:0,y:0},sel=o.sel||null,sug=(o.sug||[]).slice(),mine=o.mine||null,t0=performance.now(),dead=false,drag=null,pin=null,moved=0,dirty=true,vel={x:0,y:0,on:false},zt=null,selT=0,frames=0,lastTs=0,flyOn=false;
 // مجموعات الأراضي المملوكة حسب النوع (أنا/حليف/تهديد/آخر)
 function kindOf(c){var oid=c.owner_empire_id;if(!oid)return null;var col=o.tint&&o.tint[oid];if(c.id===mine||col==='#ffe27a')return'me';if(col==='#5aa9ff')return'ally';if(o.threat&&o.threat[oid])return'thr';return'oth'}
 var KC={me:['#ffe27a','255,226,122'],ally:['#5aa9ff','90,169,255'],thr:['#ff5a50','255,90,80'],oth:['#ff8a7a','255,138,122']};
 var owned=cells.filter(function(c){return c.owner_empire_id}),bord={me:[],ally:[],thr:[],oth:[]},tintG={me:[],ally:[],thr:[],oth:[]};
 owned.forEach(function(c){var kd=kindOf(c);tintG[kd].push(c);for(var i=0;i<6;i++){var n=nbr(c,i);if(!n||n.owner_empire_id!==c.owner_empire_id){var k=EDGE[i];bord[kd].push([c.x+SZ*Math.cos(Math.PI/180*(60*k-30)),c.y+SZ*Math.sin(Math.PI/180*(60*k-30)),c.x+SZ*Math.cos(Math.PI/180*(60*k+30)),c.y+SZ*Math.sin(Math.PI/180*(60*k+30))])}}});
 // عواصم: خلية لكل دولة (عاصمتي أو أقرب خلية للمركز)
 var caps={};owned.forEach(function(c){var oid=c.owner_empire_id;if(c.id===mine){caps[oid]=c;return}if(!caps[oid]||(caps[oid].id!==mine&&c.id<caps[oid].id))caps[oid]=c});
 // حافة الضباب (خلايا الحافة الخارجية للعالم)
 var rim=cells.filter(function(c){for(var i=0;i<6;i++)if(!nbr(c,i))return true;return false}),FOG=[];(function(){var rg=R(31),lim=low?36:80,step=Math.max(1,Math.ceil(rim.length/lim));rim.forEach(function(c,i){if(i%step)return;FOG.push({x:c.x+(rg()-.5)*SZ,y:c.y+(rg()-.5)*SZ,r:SZ*(1.8+rg()*1.4),p:rg()*6.28,sp:.15+rg()*.2})})})();
 var fogCells=rim.slice(0,400);
 var MM={x:0,y:0,w:MW,h:MH};
 function mmPlace(){var r=cv.getBoundingClientRect(),d=cv.width/Math.max(1,r.width),rtl=getComputedStyle(el).direction==='rtl',m=8*d,top=(8+3*46+4)*d;if(r.width<420*1&&r.height<300)top=(8+3*46)*d;MM.w=MW*d;MM.h=MH*d;MM.x=rtl?m:cv.width-m-MM.w;MM.y=top;MM.d=d}
 function fit(){var r=cv.getBoundingClientRect(),d=Math.min(window.devicePixelRatio||1,2);cv.width=Math.max(1,r.width*d);cv.height=Math.max(1,r.height*d);view.s=Math.min(cv.width/W,cv.height/H)*.98;view.min=view.s*.8;view.max=view.s*5;view.x=(cv.width-W*view.s)/2;view.y=(cv.height-H*view.s)/2;if(mine&&ids[mine]&&o.focusMine){view.s=view.min*2.4;view.x=cv.width/2-(ids[mine].x+OX)*view.s;view.y=cv.height/2-(ids[mine].y+OY)*view.s}vel.on=false;zt=null;mmPlace();clamp();dirty=true}
 function clamp(){var vw=W*view.s,vh=H*view.s;view.x=vw<cv.width?(cv.width-vw)/2:Math.min(0,Math.max(cv.width-vw,view.x));view.y=vh<cv.height?(cv.height-vh)/2:Math.min(0,Math.max(cv.height-vh,view.y))}
 function toWorld(ex,ey){var r=cv.getBoundingClientRect(),d=cv.width/r.width,X=(ex-r.left)*d,Y=(ey-r.top)*d;return[(X-view.x)/view.s-OX,(Y-view.y)/view.s-OY]}
 function pick(ex,ey){var p=toWorld(ex,ey),best=null,bd=1e9;cells.forEach(function(c){var dx=c.x-p[0],dy=c.y-p[1],dd=dx*dx+dy*dy;if(dd<SZ*SZ*.95&&dd<bd){bd=dd;best=c}});return best}
 function zoomTo(X,Y,ns){ns=Math.max(view.min,Math.min(view.max,ns));var k=ns/view.s;view.x=X-(X-view.x)*k;view.y=Y-(Y-view.y)*k;view.s=ns;clamp();dirty=true}
 function zoomAt(ex,ey,f,smooth){var r=cv.getBoundingClientRect(),d=cv.width/r.width,X=(ex-r.left)*d,Y=(ey-r.top)*d;if(smooth&&!RM){var base=zt?zt.s:view.s;zt={s:Math.max(view.min,Math.min(view.max,base*f)),X:X,Y:Y};dirty=true}else zoomTo(X,Y,view.s*f)}
 function inMM(ex,ey){if(view.s/view.min<1.4)return null;var r=cv.getBoundingClientRect(),d=cv.width/r.width,X=(ex-r.left)*d,Y=(ey-r.top)*d;return X>=MM.x&&X<=MM.x+MM.w&&Y>=MM.y&&Y<=MM.y+MM.h?[X,Y]:null}
 function mmJump(P){var wx=(P[0]-MM.x)/MM.w*W,wy=(P[1]-MM.y)/MM.h*H;view.x=cv.width/2-wx*view.s;view.y=cv.height/2-wy*view.s;vel.on=false;clamp();dirty=true}
 var ptrs={},onMM=false;
 cv.addEventListener('pointerdown',function(e){cv.setPointerCapture(e.pointerId);var m=inMM(e.clientX,e.clientY);if(m&&!Object.keys(ptrs).length){onMM=true;mmJump(m);return}onMM=false;ptrs[e.pointerId]={x:e.clientX,y:e.clientY};moved=0;vel.on=false;vel.x=vel.y=0;zt=null;flyOn=false;if(Object.keys(ptrs).length===2){var a=Object.values(ptrs);pin={d:Math.hypot(a[0].x-a[1].x,a[0].y-a[1].y)}}});
 cv.addEventListener('pointermove',function(e){if(onMM){var m=inMM(e.clientX,e.clientY);if(m)mmJump(m);return}var p=ptrs[e.pointerId];if(!p)return;var dx=e.clientX-p.x,dy=e.clientY-p.y;p.x=e.clientX;p.y=e.clientY;var n=Object.keys(ptrs).length;if(n===1){var r=cv.getBoundingClientRect(),d=cv.width/r.width;view.x+=dx*d;view.y+=dy*d;moved+=Math.abs(dx)+Math.abs(dy);vel.x=vel.x*.6+dx*d*.4;vel.y=vel.y*.6+dy*d*.4;clamp();dirty=true}else if(n===2&&pin){var a=Object.values(ptrs),nd=Math.hypot(a[0].x-a[1].x,a[0].y-a[1].y),r2=cv.getBoundingClientRect(),d2=cv.width/r2.width;zoomTo(((a[0].x+a[1].x)/2-r2.left)*d2,((a[0].y+a[1].y)/2-r2.top)*d2,view.s*nd/pin.d);pin.d=nd;moved+=20}});
 function up(e){if(onMM){onMM=false;return}var wasOne=Object.keys(ptrs).length===1;delete ptrs[e.pointerId];if(Object.keys(ptrs).length<2)pin=null;if(wasOne&&moved<8&&e.type==='pointerup'){var c=pick(e.clientX,e.clientY);if(c&&o.onTap){sel=c.id;selT=performance.now();dirty=true;o.onTap(c,info(c))}}else if(wasOne&&moved>=8&&!RM&&e.type==='pointerup'&&Math.hypot(vel.x,vel.y)>.4){vel.on=true}}
 cv.addEventListener('pointerup',up);cv.addEventListener('pointercancel',up);cv.addEventListener('wheel',function(e){e.preventDefault();zoomAt(e.clientX,e.clientY,e.deltaY<0?1.18:.85,true)},{passive:false});
 function info(c){var near=0,res={};NB.forEach(function(d){var n=byQR[(c.q+d[0])+','+(c.r+d[1])];if(n&&n.resource_type){near++;res[n.resource_type]=(res[n.resource_type]||0)+1}});return{near:near,res:res,dist:Math.max(Math.abs(c.q),Math.abs(c.r),Math.abs(c.q+c.r))}}
 // ===== رسم =====
 function keep(x,c,t,kd,s){var fx=c.x,fy=c.y-SZ*.1,me=kd==='me',col=KC[kd][0];
  x.fillStyle='rgba(0,0,0,.28)';x.beginPath();x.ellipse(fx+3*s,fy+9*s,13*s,4*s,0,0,7);x.fill();
  x.fillStyle='#3a4250';x.fillRect(fx-9*s,fy-3*s,18*s,12*s);x.fillStyle='#252c38';x.fillRect(fx-9*s,fy-3*s,5*s,12*s);x.fillRect(fx+4*s,fy-3*s,5*s,12*s);x.fillStyle='rgba(255,226,140,.8)';x.fillRect(fx-1.5*s,fy+2*s,3*s,4*s);
  x.fillStyle=me?'#e8c766':col;x.beginPath();x.moveTo(fx-10*s,fy-3*s);x.lineTo(fx-7*s,fy-11*s);x.lineTo(fx-4*s,fy-3*s);x.moveTo(fx+4*s,fy-3*s);x.lineTo(fx+7*s,fy-11*s);x.lineTo(fx+10*s,fy-3*s);x.fill();
  x.strokeStyle='#d9d9d9';x.lineWidth=1.2;x.beginPath();x.moveTo(fx,fy-3*s);x.lineTo(fx,fy-21*s);x.stroke();
  var fc=me&&o.flag?o.flag:null,a=RM?0:1,w=function(u){return Math.sin(t*4-u*3)*1.6*u*a};
  var c1=fc?fc.c1:(me?'#e8c766':col),c2=fc?fc.c2:c1;
  [[0,.5,c1],[.5,1,c2]].forEach(function(h){x.fillStyle=h[2];x.beginPath();x.moveTo(fx+h[0]*12*s,fy-21*s+h[0]*3*s+w(h[0]));for(var u=h[0];u<=h[1]+.001;u+=.125)x.lineTo(fx+u*12*s,fy-21*s+u*3*s+w(u));for(var u2=h[1];u2>=h[0]-.001;u2-=.125)x.lineTo(fx+u2*12*s,fy-14.5*s+u2*3*s+w(u2));x.closePath();x.fill()});
  x.strokeStyle='rgba(0,0,0,.25)';x.lineWidth=.6;x.beginPath();x.moveTo(fx,fy-21*s);x.lineTo(fx,fy-14.5*s);x.stroke()}
 function pill(x,txt,X,Y,col,bg,small){x.font=(small?'700 11px':'800 13px')+' Cairo,Lalezar,sans-serif';x.textAlign='center';x.textBaseline='middle';var tw=x.measureText(txt).width+(small?14:20),h=small?17:21;rr(x,X-tw/2,Y-h/2,tw,h,h/2);x.fillStyle=bg;x.fill();x.strokeStyle=col;x.lineWidth=1.2;x.stroke();x.fillStyle=col;x.fillText(txt,X,Y+.5)}
 function frame(ts){if(dead)return;requestAnimationFrame(frame);frames++;if(frames>4&&!cv.isConnected){dead=true;window.removeEventListener('resize',rz);try{document.removeEventListener('visibilitychange',vis)}catch(e){}freeAll();try{if(RMQ&&RMQ.removeEventListener)RMQ.removeEventListener('change',mqh)}catch(e){}return}
  if(document.hidden)return;var dt=Math.min(64,ts-(lastTs||ts));lastTs=ts;RM=!!(RMQ&&RMQ.matches);
  // قصور ذاتي للتحريك + تنعيم التكبير
  if(vel.on){view.x+=vel.x*dt/16;view.y+=vel.y*dt/16;var f=Math.exp(-dt*.0042);vel.x*=f;vel.y*=f;var ox=view.x,oy=view.y;clamp();if(ox!==view.x)vel.x=0;if(oy!==view.y)vel.y=0;dirty=true;if(Math.hypot(vel.x,vel.y)<.05)vel.on=false}
  if(zt){var k=1-Math.exp(-dt*.018);var ns=view.s+(zt.s-view.s)*k;if(Math.abs(ns-zt.s)<zt.s*.002){ns=zt.s;zoomTo(zt.X,zt.Y,ns);zt=null}else zoomTo(zt.X,zt.Y,ns)}
  if(RM&&!dirty)return;dirty=false;
  var t=RM?3:(ts-t0)/1000;
  cx.setTransform(1,0,0,1,0,0);cx.clearRect(0,0,cv.width,cv.height);cx.fillStyle='#0a2438';cx.fillRect(0,0,cv.width,cv.height);
  cx.setTransform(view.s,0,0,view.s,view.x,view.y);cx.drawImage(seaC,0,0,W,H);
  // أمواج متحركة (طبقتان)
  cx.save();cx.beginPath();cx.rect(0,0,W,H);cx.clip();cx.fillStyle=wpat;
  var dx1=(t*7)%TL,dy1=(Math.sin(t*.4)*6),dx2=-(t*4.5)%TL;
  cx.globalAlpha=.9;cx.save();cx.translate(dx1,dy1);cx.fillRect(-dx1,-dy1,W+TL,H+TL);cx.restore();
  if(!low){cx.globalAlpha=.55;cx.save();cx.scale(1.6,1.6);cx.translate(dx2,t*3%TL);cx.fillRect(-dx2,-(t*3%TL),W/1.6+TL,H/1.6+TL);cx.restore()}
  cx.restore();cx.globalAlpha=1;
  cx.drawImage(landC,0,0,W,H);cx.translate(OX,OY);
  // زبد الشواطئ
  if(coast.length){cx.lineCap='round';cx.strokeStyle='rgba(255,255,255,'+(.42+.22*Math.sin(t*1.6))+')';cx.lineWidth=2.4;cx.setLineDash([7,9]);cx.lineDashOffset=-t*6;cx.beginPath();coast.forEach(function(s){cx.moveTo(s[0][0],s[0][1]);cx.lineTo(s[1][0],s[1][1])});cx.stroke();cx.setLineDash([])}
  // تلوين الأراضي
  ['oth','thr','ally','me'].forEach(function(kd){var L=tintG[kd];if(!L.length)return;var p=.5+.5*Math.sin(t*1.8+(kd==='thr'?1.5:0));cx.fillStyle='rgba('+KC[kd][1]+','+(.17+.08*p)+')';cx.beginPath();L.forEach(function(c){for(var i=0;i<6;i++){var a=Math.PI/180*(60*i-30),X=c.x+SZ*.99*Math.cos(a),Y=c.y+SZ*.99*Math.sin(a);i?cx.lineTo(X,Y):cx.moveTo(X,Y);if(i===5)cx.closePath()}});cx.fill()});
  // مواقع مقترحة
  sug.forEach(function(id){var c=ids[id];if(!c)return;var p=.5+.5*Math.sin(t*3+id);hexPath(cx,c.x,c.y,SZ*.98);cx.fillStyle='rgba(255,226,122,'+(.12+.2*p)+')';cx.fill();cx.strokeStyle='rgba(255,226,122,'+(.65+.35*p)+')';cx.lineWidth=2.6;cx.stroke();var rp=(t*.9+id*.13)%1;hexPath(cx,c.x,c.y,SZ*(1+.5*rp));cx.strokeStyle='rgba(255,226,122,'+(.5*(1-rp))+')';cx.lineWidth=2;cx.stroke()});
  // توهج الحدود
  ['oth','ally','thr','me'].forEach(function(kd){var L=bord[kd];if(!L.length)return;var sp=kd==='thr'?4:kd==='me'?2.2:1.6,p=.5+.5*Math.sin(t*sp),rgb=KC[kd][1];cx.lineCap='round';cx.beginPath();L.forEach(function(s){cx.moveTo(s[0],s[1]);cx.lineTo(s[2],s[3])});
   cx.strokeStyle='rgba('+rgb+','+(.16+.22*p)+')';cx.lineWidth=(kd==='me'?9:7)+3*p;cx.stroke();cx.strokeStyle='rgba('+rgb+',.95)';cx.lineWidth=kd==='me'?3.6:2.6;cx.stroke()});
  // مؤشرات تهديد: نبض حول الأراضي
  if(o.threat&&tintG.thr.length){var p=.5+.5*Math.sin(t*3);tintG.thr.forEach(function(c){hexPath(cx,c.x,c.y,SZ*(1.05+.12*p));cx.strokeStyle='rgba(255,90,80,'+(.3+.5*p)+')';cx.lineWidth=2.2;cx.stroke()})}
  // قلاع/عواصم
  owned.forEach(function(c){var kd=kindOf(c),me=c.id===mine;keep(cx,c,t,kd,me?1.25:(caps[c.owner_empire_id]===c?1.05:.9))});
  // ضباب الحافة
  if(!RM||true){FOG.forEach(function(f){var X=f.x+Math.sin(t*f.sp+f.p)*10,Y=f.y+Math.cos(t*f.sp*.8+f.p)*5,g=cx.createRadialGradient(X,Y,0,X,Y,f.r);g.addColorStop(0,'rgba(190,210,222,.30)');g.addColorStop(1,'rgba(190,210,222,0)');cx.fillStyle=g;cx.fillRect(X-f.r,Y-f.r,f.r*2,f.r*2)})}
  // تحديد
  if(sel&&ids[sel]){var c=ids[sel],ph=RM?.5:(ts-selT)/1000,pu=.5+.5*Math.sin(t*5);hexPath(cx,c.x,c.y,SZ*1.02);cx.fillStyle='rgba(255,255,255,'+(.08+.06*pu)+')';cx.fill();cx.strokeStyle='#fff';cx.lineWidth=3;cx.setLineDash([6,4]);cx.lineDashOffset=-t*14;cx.stroke();cx.setLineDash([]);
   var rp=RM?0:(ph*1.3)%1;hexPath(cx,c.x,c.y,SZ*(1.05+.7*rp));cx.strokeStyle='rgba(255,255,255,'+(.7*(1-rp))+')';cx.lineWidth=2.5;cx.stroke();
   var by=c.y-SZ*1.1-(RM?0:Math.abs(Math.sin(t*3))*3);cx.fillStyle='#ffe27a';cx.beginPath();cx.moveTo(c.x,by+8);cx.lineTo(c.x-7,by-3);cx.lineTo(c.x+7,by-3);cx.fill()}
  // ===== طبقة الشاشة =====
  cx.setTransform(1,0,0,1,0,0);var d=MM.d||1;
  // تلاشي الحواف (ضباب الحرب خارج العالم)
  var vg=cx.createRadialGradient(cv.width/2,cv.height/2,Math.min(cv.width,cv.height)*.42,cv.width/2,cv.height/2,Math.max(cv.width,cv.height)*.78);vg.addColorStop(0,'rgba(4,14,24,0)');vg.addColorStop(1,'rgba(4,14,24,.5)');cx.fillStyle=vg;cx.fillRect(0,0,cv.width,cv.height);
  // تسميات العواصم
  var ls=Math.max(.8,Math.min(1.5,view.s*.55))*d;
  function sp(c){return[(c.x+OX)*view.s+view.x,(c.y+OY)*view.s+view.y]}
  Object.keys(caps).forEach(function(oid){var c=caps[oid],me=c.id===mine,nm=me?o.name:(o.names&&o.names[oid]);if(!nm&&(me||view.s<view.min*1.8))return;if(!nm)nm=lang?'State':'دولة';var p=sp(c),kd=kindOf(c),col=KC[kd][0];if(p[0]<-60||p[0]>cv.width+60||p[1]<-40||p[1]>cv.height+40)return;
   cx.save();cx.translate(p[0],p[1]+SZ*view.s*.62);cx.scale(ls,ls);var fc=me&&o.flag;if(fc){cx.font='800 13px Cairo,sans-serif';var tw=cx.measureText(nm).width+36;rr(cx,-tw/2,-11,tw,22,11);cx.fillStyle='rgba(6,12,8,.86)';cx.fill();cx.strokeStyle='#d8aa2e';cx.lineWidth=1.3;cx.stroke();cx.fillStyle=fc.c1;cx.fillRect(-tw/2+7,-6,9,12);cx.fillStyle=fc.c2;cx.fillRect(-tw/2+11.5,-6,4.5,12);cx.strokeStyle='rgba(255,255,255,.5)';cx.lineWidth=.8;cx.strokeRect(-tw/2+7,-6,9,12);cx.fillStyle='#f1d77a';cx.textAlign='center';cx.textBaseline='middle';cx.fillText(nm,6,.5)}else pill(cx,nm,0,0,col,'rgba(6,12,8,.78)',true);cx.restore()});
  // بطاقة التحديد
  if(sel&&ids[sel]){var c=ids[sel],p=sp(c),tn=(TN[c.terrain]||[c.terrain,c.terrain])[lang],rn=c.resource_type?(RN[c.resource_type]||[c.resource_type,c.resource_type])[lang]:'',txt=tn+(rn?' · '+rn:''),k=Math.min(1,(ts-selT)/180),sc=(.7+.3*k)*d*Math.max(.9,Math.min(1.3,view.s*.6));cx.save();cx.globalAlpha=RM?1:k;cx.translate(p[0],p[1]-SZ*view.s*1.45-14*d);cx.scale(sc,sc);pill(cx,txt,0,0,'#ffe27a','rgba(8,14,12,.9)',false);cx.restore()}
  // خريطة مصغّرة
  var mk=Math.max(0,Math.min(1,(view.s/view.min-1.35)*2));if(mk>.02){cx.save();cx.globalAlpha=.94*mk;rr(cx,MM.x-2*d,MM.y-2*d,MM.w+4*d,MM.h+4*d,8*d);cx.fillStyle='rgba(6,12,8,.85)';cx.fill();cx.clip();cx.drawImage(mini,MM.x,MM.y,MM.w,MM.h);cx.globalAlpha=mk;
  var mx=MM.w/W,my=MM.h/H;[['oth'],['ally'],['thr'],['me']].forEach(function(a){var kd=a[0];cx.fillStyle=KC[kd][0];tintG[kd].forEach(function(c){cx.fillRect(MM.x+(c.x+OX)*mx-1.5*d,MM.y+(c.y+OY)*my-1.5*d,3*d,3*d)})});
  if(mine&&ids[mine]){var mc=ids[mine],pr=RM?0:(t*.8)%1;cx.strokeStyle='rgba(255,226,122,'+(.8*(1-pr))+')';cx.lineWidth=1.5*d;cx.beginPath();cx.arc(MM.x+(mc.x+OX)*mx,MM.y+(mc.y+OY)*my,(3+pr*7)*d,0,7);cx.stroke();cx.fillStyle='#fff';cx.beginPath();cx.arc(MM.x+(mc.x+OX)*mx,MM.y+(mc.y+OY)*my,2.4*d,0,7);cx.fill()}
  var vx0=-view.x/view.s*mx,vy0=-view.y/view.s*my,vw=cv.width/view.s*mx,vh=cv.height/view.s*my;cx.strokeStyle='#fff';cx.lineWidth=1.4*d;cx.strokeRect(MM.x+Math.max(0,vx0),MM.y+Math.max(0,vy0),Math.min(MM.w,vw),Math.min(MM.h,vh));cx.restore();
  cx.save();cx.globalAlpha=mk;rr(cx,MM.x,MM.y,MM.w,MM.h,7*d);cx.strokeStyle='#8a6a1a';cx.lineWidth=1.6*d;cx.stroke();cx.restore()}}
 var rz=function(){fit()};window.addEventListener('resize',rz);
 var mqh=function(){dirty=true};var mql=RMQ&&RMQ.addEventListener&&RMQ.addEventListener('change',mqh);
 var vis=function(){dirty=true;lastTs=0};document.addEventListener('visibilitychange',vis);
 fit();requestAnimationFrame(frame);
 return{setSel:function(id){sel=id;selT=performance.now();dirty=true},setSug:function(a){sug=a||[];dirty=true},zoom:function(f){var r=cv.getBoundingClientRect();zoomAt(r.left+r.width/2,r.top+r.height/2,f,true)},reset:fit,destroy:function(){dead=true;window.removeEventListener('resize',rz);document.removeEventListener('visibilitychange',vis);try{if(RMQ&&RMQ.removeEventListener)RMQ.removeEventListener('change',mqh)}catch(e){}freeAll()},info:info,cell:function(id){return ids[id]},fly:function(id,ms,done){var c=ids[id];if(!c)return;vel.on=false;zt=null;var s0=view.s,x0=view.x,y0=view.y,s1=view.min*3.4,x1=cv.width/2-(c.x+OX)*s1,y1=cv.height/2-(c.y+OY)*s1,t1=performance.now();if(RM)ms=0;(function st(n){var u=ms>0?Math.min(1,(n-t1)/ms):1,e=u<.5?2*u*u:1-Math.pow(-2*u+2,2)/2;view.s=s0+(s1-s0)*e;view.x=x0+(x1-x0)*e;view.y=y0+(y1-y0)*e;dirty=true;if(u<1&&!dead)requestAnimationFrame(st);else done&&done()})(t1)},pt:function(id){var c=ids[id],r=cv.getBoundingClientRect(),d=cv.width/r.width;return[r.left+((c.x+OX)*view.s+view.x)/d,r.top+((c.y+OY)*view.s+view.y)/d]}}}
window.WorldMap=Map;
})();
