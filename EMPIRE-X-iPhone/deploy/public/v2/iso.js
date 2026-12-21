/* عالم المدينة 2.5D (ايزومتري) مولَّد برمجيًا بالكامل — Canvas فقط، بلا أصول خارجية (لا ترخيص مطلوب).
   ISO.ground(K) أرضية ثابتة، ISO.sprite(code,lv,K) مبنى مرسوم حسب المستوى، ISO.ENT مواقع الكيانات. */
(function(){
var TW=64,TH=32,N=28,OX=1000,OY=300,PW=2000,PH=1340;
function P(x,y,z){return[OX+(x-y)*TW/2,OY+(x+y)*TH/2-(z||0)]}
function hx(h){var n=parseInt(h.slice(1),16);return[n>>16,n>>8&255,n&255]}
function sh(h,f){var c=hx(h);return'rgb('+Math.min(255,c[0]*f|0)+','+Math.min(255,c[1]*f|0)+','+Math.min(255,c[2]*f|0)+')'}
function rnd(a,b,c){var n=Math.sin(a*127.1+b*311.7+(c||0)*74.7)*43758.5453;return n-Math.floor(n)}
function poly(g,p,f,s,lw){g.beginPath();for(var i=0;i<p.length;i++)i?g.lineTo(p[i][0],p[i][1]):g.moveTo(p[i][0],p[i][1]);g.closePath();if(f){g.fillStyle=f;g.fill()}if(s){g.strokeStyle=s;g.lineWidth=lw||1;g.stroke()}}
function quad(g,a,b,c,d,f,s){poly(g,[a,b,c,d],f,s)}
function vg(g,p,c0,c1){var y0=1e9,y1=-1e9;p.forEach(function(q){y0=Math.min(y0,q[1]);y1=Math.max(y1,q[1])});var r=g.createLinearGradient(0,y0,0,y1+.01);r.addColorStop(0,c0);r.addColorStop(1,c1);return r}
function face(g,p,col,f){poly(g,p,vg(g,p,sh(col,f*1.1),sh(col,f*.88)))}
function box(g,x,y,w,d,h,col,o){o=o||{};var z=o.z||0,t=z+h;
 face(g,[P(x,y+d,z),P(x+w,y+d,z),P(x+w,y+d,t),P(x,y+d,t)],col,.93);
 face(g,[P(x+w,y,z),P(x+w,y+d,z),P(x+w,y+d,t),P(x+w,y,t)],col,.62);
 var tp=[P(x,y,t),P(x+w,y,t),P(x+w,y+d,t),P(x,y+d,t)];poly(g,tp,vg(g,tp,sh(o.top||col,1.2),sh(o.top||col,1.05)));
 g.strokeStyle='rgba(255,255,255,.22)';g.lineWidth=1;g.beginPath();g.moveTo(tp[3][0],tp[3][1]);g.lineTo(tp[2][0],tp[2][1]);g.lineTo(tp[1][0],tp[1][1]);g.stroke()}
function wins(g,x,y,w,d,z0,h,side,nc,nr,seed,lit,col){for(var i=0;i<nc;i++)for(var j=0;j<nr;j++){var u0=(i+.22)/nc,u1=(i+.78)/nc,v0=(j+.28)/nr,v1=(j+.72)/nr;
 var pt=function(u,v){return side==='l'?P(x+u*w,y+d,z0+v*h):P(x+w,y+u*d,z0+v*h)};
 var on=rnd(i,j,seed)<(lit==null?.6:lit);quad(g,pt(u0,v0),pt(u1,v0),pt(u1,v1),pt(u0,v1),on?(col||'#ffd27a'):'#27324a')}}
function cyl(g,cx,cy,r,h,col,o){o=o||{};var z=o.z||0,tp=o.tp||1,c=P(cx,cy,z),rx=r*TW*.7071,ry=r*TH*.7071,rt=rx*tp;
 var gr=g.createLinearGradient(c[0]-rx,0,c[0]+rx,0);gr.addColorStop(0,sh(col,1.25));gr.addColorStop(.5,sh(col,.95));gr.addColorStop(1,sh(col,.55));
 g.fillStyle=gr;g.beginPath();g.moveTo(c[0]-rx,c[1]);g.ellipse(c[0],c[1],rx,ry,0,Math.PI,0,true);g.lineTo(c[0]+rt,c[1]-h);g.ellipse(c[0],c[1]-h,rt,ry*tp,0,0,Math.PI,false);g.closePath();g.fill();
 g.fillStyle=sh(o.top||col,1.2);g.beginPath();g.ellipse(c[0],c[1]-h,rt,ry*tp,0,0,7);g.fill()}
function dome(g,cx,cy,r,h,col,z){var c=P(cx,cy,z),rx=r*TW*.7071,ry=r*TH*.7071;var gr=g.createRadialGradient(c[0]-rx*.35,c[1]-h*.7,1,c[0],c[1]-h*.3,Math.max(rx,h));gr.addColorStop(0,sh(col,1.5));gr.addColorStop(.6,sh(col,1));gr.addColorStop(1,sh(col,.6));g.fillStyle=gr;g.beginPath();g.moveTo(c[0]-rx,c[1]);g.bezierCurveTo(c[0]-rx,c[1]-h*1.35,c[0]+rx,c[1]-h*1.35,c[0]+rx,c[1]);g.ellipse(c[0],c[1],rx,ry,0,0,Math.PI,false);g.closePath();g.fill()}
function cone(g,cx,cy,r,h,col,z){var c=P(cx,cy,z),rx=r*TW*.7071,ry=r*TH*.7071;var gr=g.createLinearGradient(c[0]-rx,0,c[0]+rx,0);gr.addColorStop(0,sh(col,1.3));gr.addColorStop(1,sh(col,.55));g.fillStyle=gr;g.beginPath();g.moveTo(c[0]-rx,c[1]);g.lineTo(c[0],c[1]-h);g.lineTo(c[0]+rx,c[1]);g.ellipse(c[0],c[1],rx,ry,0,0,Math.PI,false);g.closePath();g.fill()}
function hip(g,x,y,w,d,z,rh,col){var a=P(x+w/2,y+d/2,z+rh);poly(g,[P(x+w,y,z),P(x+w,y+d,z),a],sh(col,.6));poly(g,[P(x,y+d,z),P(x+w,y+d,z),a],vg(g,[P(x,y+d,z),a],sh(col,1.2),sh(col,.9)))}
function gable(g,x,y,w,d,z,rh,col){var r0=P(x,y+d/2,z+rh),r1=P(x+w,y+d/2,z+rh);poly(g,[P(x+w,y,z),P(x+w,y+d,z),r1],sh(col,.58));var f=[P(x,y+d,z),P(x+w,y+d,z),r1,r0];poly(g,f,vg(g,f,sh(col,1.25),sh(col,.9)));g.strokeStyle='rgba(0,0,0,.22)';for(var i=1;i<5;i++){var t=i/5,a=P(x,y+d-d/2*t,z+rh*t),b=P(x+w,y+d-d/2*t,z+rh*t);g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke()}}
function pad(g,x,y,w,d,c,b){quad(g,P(x,y,0),P(x+w,y,0),P(x+w,y+d,0),P(x,y+d,0),c,b||'rgba(0,0,0,.28)')}
function pole(g,x,y,z0,z1,c,lw){var a=P(x,y,z0),b=P(x,y,z1);g.strokeStyle=c||'#9aa3b2';g.lineWidth=lw||2;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke()}
function flag(g,x,y,z,c){pole(g,x,y,z,z+28,'#c9ced8',1.6);var b=P(x,y,z+28);poly(g,[[b[0],b[1]],[b[0]+16,b[1]+4],[b[0],b[1]+9]],c||'#c0392b')}
function tree(g,x,y,s){s=s||1;var c=P(x,y,0);g.fillStyle='rgba(0,0,0,.28)';g.beginPath();g.ellipse(c[0]+3,c[1]+1,9*s,4*s,0,0,7);g.fill();g.fillStyle='#5a3d22';g.fillRect(c[0]-1.5*s,c[1]-9*s,3*s,9*s);
 [['#1f6b3f',0,-14],['#2f8a53',-3,-19],['#3da565',2,-22]].forEach(function(q,i){var r=g.createRadialGradient(c[0]+q[1]*s-2,c[1]+q[2]*s-3,1,c[0]+q[1]*s,c[1]+q[2]*s,10*s);r.addColorStop(0,sh(q[0],1.4));r.addColorStop(1,q[0]);g.fillStyle=r;g.beginPath();g.ellipse(c[0]+q[1]*s,c[1]+q[2]*s,(10-i)*s,(8-i)*s,0,0,7);g.fill()})}
function crate(g,x,y,z,s,c){box(g,x,y,s,s,s*28,c||'#a8763e',{z:z})}
function stripes(g,x,y,w,d,z,cols,n,side){for(var i=0;i<n;i++){var u0=i/n,u1=(i+1)/n;quad(g,P(x+u0*w,y+d,z),P(x+u1*w,y+d,z),P(x+u1*w,y+d+.35,z+6),P(x+u0*w,y+d+.35,z+6),cols[i%cols.length])}}
var COL={stone:'#d9cdb0',cream:'#efe6cf',gold:'#e2b957',red:'#a8433a',brick:'#a2604a',steel:'#8d97a8',glass:'#5f8fb3',wood:'#9a6a3a',white:'#f1f1ec',dark:'#303748',conc:'#aab0ba'};
function stg(l){return l>=18?3:l>=10?2:l>=4?1:0}
var A={};
A.hq=function(g,l,s){var h=30+s*9+Math.min(l,30)*.7;pad(g,10.4,10.4,7.2,7.2,'#dcd2b6','#9a8a54');pad(g,11,11,6,6,'#cdbf98');
 [[11.1,11.1],[16,11.1],[11.1,16],[16,16]].forEach(function(p,i){pad(g,p[0],p[1],.9,.9,'#2c7a4c');tree(g,p[0]+.45,p[1]+.5,.8)});
 box(g,11.6,11.6,4.8,4.8,5,COL.stone);box(g,12.4,12.2,3.2,3.4,h,COL.cream,{z:5,top:'#e8dcc0'});
 wins(g,12.4,12.2,3.2,3.4,5,h,'l',5,Math.max(3,Math.round(h/9)),1);wins(g,12.4,12.2,3.2,3.4,5,h,'r',4,Math.max(3,Math.round(h/9)),2);
 if(s>=1){box(g,11.6,12.8,.9,2.8,h*.6,COL.cream,{z:5});box(g,15.5,12.8,.9,2.8,h*.6,COL.cream,{z:5});wins(g,11.6,12.8,.9,2.8,5,h*.6,'l',2,3,3);wins(g,15.5,12.8,.9,2.8,5,h*.6,'r',2,3,4)}
 for(var i=0;i<5;i++)cyl(g,12.6+i*.7,15.75,.11,h*.72,'#f6efdc',{z:5});
 var pz=5+h*.72,pl=[P(12.4,15.7,pz),P(15.6,15.7,pz),P(14,15.7,pz+9)];poly(g,pl,COL.gold,'#8a6a1a');
 var dz=5+h;cyl(g,14,13.9,.95,8,COL.cream,{z:dz});dome(g,14,13.9,1.05,30+s*4,COL.gold,dz+8);pole(g,14,13.9,dz+8+30+s*4,dz+22+30+s*4,'#caa43a',2);
 if(s>=2){[[12.5,12.4],[15.5,12.4]].forEach(function(p){cyl(g,p[0],p[1],.42,h*.55,COL.cream,{z:5});cone(g,p[0],p[1],.5,15,'#2f8f5b',5+h*.55)})}
 if(s>=3){cyl(g,14,13.9,1.45,6,COL.stone,{z:dz-6});}
 flag(g,16.3,12,5+h*.4,'#2f8f5b')};
A.treasury=function(g,l,s){var h=18+s*7+Math.min(l,30)*.5;pad(g,20.5,10.5,5,5,'#cfc4a6','#8a7a4a');tree(g,20.7,10.8,.7);tree(g,25.1,10.8,.7);
 box(g,21,11,4,4,3,COL.stone);box(g,21.3,11.3,3.4,3.4,h,'#e6dcc2',{z:3});wins(g,21.3,11.3,3.4,3.4,3,h,'l',4,Math.max(2,Math.round(h/9)),5);wins(g,21.3,11.3,3.4,3.4,3,h,'r',4,Math.max(2,Math.round(h/9)),6);
 for(var i=0;i<5;i++)cyl(g,21.5+i*.7,14.9,.1,h*.8,'#f6efdc',{z:3});poly(g,[P(21.3,14.8,3+h*.8),P(24.7,14.8,3+h*.8),P(23,14.8,3+h*.8+10)],COL.gold,'#8a6a1a');
 if(s>=1){dome(g,23,13,.9,22,COL.gold,3+h)}if(s>=2){box(g,20.6,11.6,.7,2.8,h*.6,COL.stone,{z:3});box(g,24.7,11.6,.7,2.8,h*.6,COL.stone,{z:3})}
 var c=P(23,14.9,3+h*.4);g.fillStyle=COL.gold;g.beginPath();g.arc(c[0],c[1],5,0,7);g.fill();g.fillStyle='#6a4a0a';g.font='700 7px sans-serif';g.textAlign='center';g.fillText('$',c[0],c[1]+2.5)};
A.market=function(g,l,s){var h=9+s*6;pad(g,.5,10.6,6,6,'#cdbd96','#8a7a4a');
 box(g,1,11,4,4,h,'#d9c08a');wins(g,1,11,4,4,0,h,'l',4,1,7,.7);wins(g,1,11,4,4,0,h,'r',3,1,8,.7);
 stripes(g,1,11,4,4,h*.6,['#b23a3a','#f1e6c8'],8);stripes(g,1,11,4,4,h*.6,['#2f8f5b','#f1e6c8'],8);
 if(s>=1){box(g,1.4,11.4,3.2,3.2,10,'#e0cc9a',{z:h});wins(g,1.4,11.4,3.2,3.2,h,10,'l',3,1,9)}
 if(s>=2){box(g,1.8,11.8,2.4,2.4,12,'#e8d8aa',{z:h+10});cone(g,3,13,1.3,16,'#b23a3a',h+22)}else if(s>=1)hip(g,1.4,11.4,3.2,3.2,h+10,7,'#b23a3a');else hip(g,1,11,4,4,h,6,'#b23a3a');
 for(var i=0;i<3;i++){box(g,.6+i*1.8,15.6,1.3,.8,5,'#8a5a2a');box(g,.6+i*1.8,15.5,1.3,1,2,['#c0392b','#e8b92f','#2f8f5b'][i],{z:5})}
 flag(g,5,11.2,h+(s>=1?10:6)+4,'#e8b92f')};
A.warehouse=function(g,l,s){var h=14+s*3;pad(g,10.6,.6,6.6,4.8,'#aeb3bc','#6d7380');
 box(g,11,1,5,3,h,COL.conc);gable(g,11,1,5,3,h,6,'#6c7a90');
 for(var i=0;i<3;i++){var a=P(11.5+i*1.5,4,0),b=P(12.5+i*1.5,4,0),c=P(12.5+i*1.5,4,h*.75),d=P(11.5+i*1.5,4,h*.75);quad(g,a,b,c,d,'#3a4256','#1d2230')}
 crate(g,16.4,1.4,0,.8);crate(g,16.4,2.4,0,.8);crate(g,16.9,1.9,0,.8,'#8a5f2b');crate(g,16.4,1.9,.8*28,.7,'#c99a5a');
 if(s>=1){box(g,11,4.5,3,.8,10,COL.conc);gable(g,11,4.5,3,.8,10,3,'#6c7a90')}
 if(s>=2){pole(g,16.8,3.6,0,50,'#e2b957',3);var p=P(16.8,3.6,50),q=P(14.6,3.6,50);g.strokeStyle='#e2b957';g.lineWidth=3;g.beginPath();g.moveTo(p[0],p[1]);g.lineTo(q[0],q[1]);g.stroke()}};
A.barracks=function(g,l,s){var h=14+s*4;pad(g,20.6,-.4,6,5,'#b9a77c','#7a6a40');
 box(g,21,0,5,.5,10+s,'#c5b58c');box(g,21,3.5,5,.5,10+s,'#c5b58c');box(g,21,0,.5,4,10+s,'#c5b58c');box(g,25.5,0,.5,4,10+s,'#c5b58c');
 [[20.8,-.2],[25.4,-.2],[20.8,3.4],[25.4,3.4]].forEach(function(p,i){box(g,p[0],p[1],.9,.9,h+8,'#b8a678');for(var k=0;k<3;k++)box(g,p[0]+k*.33,p[1],.2,.9,3,'#b8a678',{z:h+8});});
 box(g,22.2,1,2.6,2,h+4,'#cdbd92');wins(g,22.2,1,2.6,2,0,h+4,'l',3,2,11,.5);hip(g,22.2,1,2.6,2,h+4,8,'#8a2f2a');flag(g,23.5,2,h+10,'#c0392b');
 if(s>=1){for(var i=0;i<4;i++)box(g,21.6+i*.8,3.1,.5,.3,3,'#6a5a30')}
 if(s>=2){cyl(g,21.8,2,.35,8,'#7a7a82',{z:0});var c=P(21.8,2,12);g.fillStyle='#4a4a52';g.fillRect(c[0],c[1]-3,12,3)}};
A.lumberyard=function(g,l,s){pad(g,20.6,4.6,6,4,'#6e5a3a','#4a3a22');
 for(var i=0;i<5;i++)tree(g,26.6,4.9+i*.6,.9);
 box(g,21,5,3,2,10+s*3,COL.wood);wins(g,21,5,3,2,0,10+s*3,'l',3,1,13,.4);gable(g,21,5,3,2,10+s*3,6,'#6a3d1d');cyl(g,23.4,5.3,.18,22,'#6b6b6b',{z:10});
 for(var i=0;i<4;i++)for(var j=0;j<=(i<3?1:0);j++)cyl(g,24.2+i*.45,7.4+j*.15,.2,8,'#b07a45',{z:j*7,top:'#d9a463'});
 if(s>=1)box(g,24.3,5.2,1.6,1.4,8,'#8a5a2a');if(s>=2){pole(g,25.2,8.2,0,40,'#c9a227',3);var p=P(25.2,8.2,40);g.strokeStyle='#c9a227';g.lineWidth=2;g.beginPath();g.moveTo(p[0],p[1]);g.lineTo(p[0]-26,p[1]+8);g.stroke()}};
A.mine=function(g,l,s){pad(g,0.4,0.4,4.2,4.2,'#6a625a','#40382e');
 [[1,1,1.6],[2.5,2,1.3],[1.2,2.6,1.1]].forEach(function(q){var c=P(q[0]+.5,q[1]+.5,0);var r=g.createRadialGradient(c[0]-10,c[1]-30,2,c[0],c[1]-14,48);r.addColorStop(0,'#9a928a');r.addColorStop(1,'#4a443e');g.fillStyle=r;g.beginPath();g.ellipse(c[0],c[1]-8,40*q[2]*.6,34*q[2]*.6,0,Math.PI,0);g.lineTo(c[0]+40*q[2]*.6,c[1]);g.lineTo(c[0]-40*q[2]*.6,c[1]);g.fill()});
 var e=P(2.2,3.2,0);g.fillStyle='#120e0a';g.beginPath();g.ellipse(e[0],e[1]-8,14,16,0,Math.PI,0);g.lineTo(e[0]+14,e[1]);g.lineTo(e[0]-14,e[1]);g.fill();g.strokeStyle='#7a5a2a';g.lineWidth=3;g.stroke();
 var h=48+s*14,b=P(3.3,1.6,0),t=P(3.3,1.6,h);g.strokeStyle='#5a4a3a';g.lineWidth=4;g.beginPath();g.moveTo(b[0]-16,b[1]);g.lineTo(t[0],t[1]);g.moveTo(b[0]+16,b[1]);g.lineTo(t[0],t[1]);g.stroke();g.strokeStyle='#caa43a';g.lineWidth=3;g.beginPath();g.arc(t[0],t[1]+4,7,0,7);g.stroke();
 for(var i=0;i<=s;i++){var c=P(1.6+i*.5,3.9,0);g.fillStyle='#3a3a42';g.fillRect(c[0]-6,c[1]-8,12,8);g.fillStyle='#d98a2a';g.fillRect(c[0]-5,c[1]-11,10,3)}
 if(s>=2){box(g,3.8,2.8,1.1,1,12,'#6a7280');}if(s>=1){pole(g,.9,.9,0,22,'#c9a227',2)}};
A.quarry=function(g,l,s){pad(g,3.6,3.6,5,5,'#7a756e','#4a463f');
 for(var i=0;i<4;i++){var m=.45*i;quad(g,P(4+m,4+m,0),P(8-m,4+m,0),P(8-m,8-m,0),P(4+m,8-m,0),['#bdb6a8','#a69f92','#8d867a','#6d675d'][i],'rgba(0,0,0,.35)')}
 for(var i=0;i<(2+s*2);i++){box(g,7.2-(i%3)*.4,4.1+i*.2,.45,.4,6+(i%2)*3,'#c8c1b2')}
 var p=P(4.4,4.4,0);pole(g,4.4,4.4,0,36+s*8,'#d98a2a',3);var q=P(4.4,4.4,36+s*8);g.strokeStyle='#d98a2a';g.lineWidth=3;g.beginPath();g.moveTo(q[0],q[1]);g.lineTo(q[0]+44,q[1]+18);g.stroke();
 box(g,6.6,7.3,.8,.5,6,'#e2b957');if(s>=1)box(g,7,7.6,.6,.4,5,'#b0762a')};
A.energy_plant=function(g,l,s){pad(g,10.6,19.6,6.6,5,'#8f949e','#5a5f6a');
 box(g,11,20,2.6,2.6,16+s*3,COL.conc);wins(g,11,20,2.6,2.6,0,16+s*3,'l',3,2,15,.5,'#9fd0ff');box(g,11,22.7,2.6,1,8,COL.steel);
 for(var i=0;i<(1+(s>=1)+(s>=3));i++)cyl(g,14.7+i*1.2,20.9+i*.2,.62,40,'#cfd3da',{z:0,tp:.72,top:'#9aa0aa'});
 cyl(g,14,23.4,.22,56+s*6,'#b8433a',{z:0,tp:.85});cyl(g,14,23.4,.23,6,'#f1f1ec',{z:30,tp:.85});
 if(s>=2){for(var i=0;i<4;i++){var a=P(15.5+i*.6,23.3,10),b=P(16+i*.6,23.3,10),c=P(16+i*.6,22.7,16),d=P(15.5+i*.6,22.7,16);quad(g,a,b,c,d,'#2c5f9a','#9fc8ff')}}
 [[11,24.6],[16.6,24.6]].forEach(function(p){pole(g,p[0],p[1],0,30,'#6a7280',2);var t=P(p[0],p[1],30);g.strokeStyle='#6a7280';g.lineWidth=2;g.beginPath();g.moveTo(t[0]-10,t[1]+2);g.lineTo(t[0]+10,t[1]+2);g.stroke()})};
A.water_well=function(g,l,s){pad(g,16.6,20.6,2,2,'#7a8a6a','#4a5a3a');cyl(g,17.5,21.5,.45,8,'#9a9a98',{z:0,top:'#1a4a7a'});box(g,17.1,21.1,.12,.12,18,'#6a4a2a');box(g,17.9,21.1,.12,.12,18,'#6a4a2a');gable(g,16.9,21,1.2,.9,18,5,'#7a4a2a');
 if(s>=1){[[18.2,20.2],[18.8,20.2],[18.2,20.8],[18.8,20.8]].forEach(function(p){pole(g,p[0],p[1],0,26,'#6a7280',2)});cyl(g,18.5,20.5,.5,12,'#8fb8d8',{z:26,tp:.9})}};
A.pharmacy=function(g,l,s){var h=14+s*8;pad(g,.6,19.6,4.2,4.2,'#cfd6da','#8a949a');
 box(g,1,20,3,3,h,COL.white);wins(g,1,20,3,3,0,h,'l',3,Math.max(2,Math.round(h/8)),17,.5,'#bfe8ff');wins(g,1,20,3,3,0,h,'r',3,Math.max(2,Math.round(h/8)),18,.5,'#bfe8ff');
 var c=P(2.5,23,h*.55);g.fillStyle='#2f8f5b';g.fillRect(c[0]-4,c[1]-11,8,22);g.fillRect(c[0]-11,c[1]-4,22,8);
 if(s>=1){box(g,1.3,20.3,2.4,2.4,8,'#e8eef0',{z:h});}if(s>=2){var hp=P(2.5,21.5,h+9);g.fillStyle='#2a3a4a';g.beginPath();g.ellipse(hp[0],hp[1],16,8,0,0,7);g.fill();g.fillStyle='#e8eef0';g.font='900 9px sans-serif';g.textAlign='center';g.fillText('H',hp[0],hp[1]+3)}
 tree(g,.9,23.3,.7);tree(g,4.2,19.9,.7)};
A.farm=function(g,l,s){pad(g,20.6,19.6,6.8,5.8,'#6a8a3a','#3a5a1a');var n=2+s*2;
 for(var i=0;i<n;i++){var xx=21+(i%3)*2,yy=20+Math.floor(i/3)*2.2;quad(g,P(xx,yy,0),P(xx+1.8,yy,0),P(xx+1.8,yy+2,0),P(xx,yy+2,0),i%2?'#c9b24a':'#7fb04a','rgba(0,0,0,.3)');for(var k=1;k<5;k++){var a=P(xx,yy+k*.4,0),b=P(xx+1.8,yy+k*.4,0);g.strokeStyle='rgba(0,0,0,.2)';g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke()}}
 box(g,25,22.6,1.8,1.6,9,'#a8433a');gable(g,25,22.6,1.8,1.6,9,6,'#6a3028');cyl(g,24.6,24.2,.28,17,'#c9ced8',{z:0,tp:.9});dome(g,24.6,24.2,.3,9,'#8a94a6',17);
 if(s>=1){var w=P(21.3,24.6,0);pole(g,21.3,24.6,0,34,'#e8dcc0',3);var t=P(21.3,24.6,34);g.strokeStyle='#e8dcc0';g.lineWidth=2;for(var k=0;k<4;k++){var a=k*1.57+.4;g.beginPath();g.moveTo(t[0],t[1]);g.lineTo(t[0]+Math.cos(a)*14,t[1]+Math.sin(a)*14);g.stroke()}}
 tree(g,20.8,24.9,.8)};
/* عناصر الزينة: تُفتح بصريًا بمستوى القصر (لا تفاعل مباشر) */
A.ministries=function(g,l,s){[[21,16,2.4,2.4],[24.2,16,2.6,2.4]].forEach(function(r,i){pad(g,r[0]-.3,r[1]-.3,r[2]+.6,r[3]+.6,'#d3c8aa','#8a7a4a');box(g,r[0],r[1],r[2],r[3],16+i*4,'#e9dfc6');wins(g,r[0],r[1],r[2],r[3],0,16+i*4,'l',3,2,20+i,.6);for(var k=0;k<4;k++)cyl(g,r[0]+.3+k*(r[2]-.6)/3,r[1]+r[3]-.05,.09,13+i*4,'#f6efdc');flag(g,r[0]+r[2]/2,r[1]+r[3]/2,16+i*4,['#2f8f5b','#e2b957'][i])})};
A.factory=function(g,l,s){pad(g,4.6,10.6,3.8,3.8,'#8c9099','#585d68');box(g,5,11,3,3,10,'#a9744f');for(var i=0;i<3;i++){var a=P(5+i,14,10),b=P(6+i,14,10),c=P(6+i,14,18),d=P(5+i,14,14);poly(g,[a,b,c,d],'#7a8aa0','#2a3040')}wins(g,5,11,3,3,0,10,'l',3,1,22,.6);cyl(g,7.6,11.4,.2,34,'#a8433a',{tp:.85});cyl(g,6.8,11.2,.18,28,'#a8433a',{tp:.85})};
A.towers=function(g,l,s){[[1,16,2,2,52],[3.6,16.4,2,2,38],[6,16.2,1.7,1.7,28]].forEach(function(r,i){box(g,r[0],r[1],r[2],r[3],r[4],'#6d93b8',{top:'#8fb4d4'});wins(g,r[0],r[1],r[2],r[3],0,r[4],'l',3,Math.round(r[4]/7),30+i,.5,'#ffe2a0');wins(g,r[0],r[1],r[2],r[3],0,r[4],'r',3,Math.round(r[4]/7),40+i,.5,'#ffe2a0')})};
A.airport=function(g,l,s){pad(g,10,5,8,4,'#6d727c','#444955');quad(g,P(10.2,7.5,0),P(17.8,7.5,0),P(17.8,8.7,0),P(10.2,8.7,0),'#2e3340');for(var i=0;i<6;i++){var a=P(10.6+i*1.2,8.1,0),b=P(11.2+i*1.2,8.1,0);g.strokeStyle='#f1f1ec';g.lineWidth=2;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke()}
 box(g,10.4,5.4,3,1.6,8,'#cfd6da');wins(g,10.4,5.4,3,1.6,0,8,'l',4,1,50,.6,'#bfe8ff');cyl(g,14.4,5.8,.22,34,'#e8eef0',{tp:.9});box(g,14.1,5.5,.6,.6,6,'#5f8fb3',{z:34});
 var c=P(15.6,7,6);g.fillStyle='#f1f1ec';g.beginPath();g.moveTo(c[0]-34,c[1]+6);g.lineTo(c[0]+30,c[1]-4);g.lineTo(c[0]+36,c[1]-2);g.lineTo(c[0]+30,c[1]+2);g.lineTo(c[0]-30,c[1]+12);g.fill();g.fillStyle='#2f8f5b';g.beginPath();g.moveTo(c[0]-6,c[1]+3);g.lineTo(c[0]+10,c[1]-14);g.lineTo(c[0]+16,c[1]-12);g.lineTo(c[0]+8,c[1]+2);g.fill()};
A.port=function(g,l,s){quad(g,P(8,24,0),P(21,24,0),P(21,26,0),P(8,26,0),'#6a7078','#40454e');for(var i=0;i<6;i++)crate(g,9+i*.9,24.3,0,.7,['#c0392b','#2f6fa8','#e8b92f','#2f8f5b'][i%4]);
 var a=P(15,24,0),b=P(15,24,46);g.strokeStyle='#e2b957';g.lineWidth=4;g.beginPath();g.moveTo(a[0]-12,a[1]);g.lineTo(b[0],b[1]);g.moveTo(a[0]+12,a[1]);g.lineTo(b[0],b[1]);g.moveTo(b[0]-6,b[1]);g.lineTo(b[0]+50,b[1]);g.stroke();
 var s0=P(16,27.4,0);g.fillStyle='#2a3a4e';g.beginPath();g.moveTo(s0[0]-60,s0[1]-6);g.lineTo(s0[0]+70,s0[1]-6);g.lineTo(s0[0]+52,s0[1]+14);g.lineTo(s0[0]-40,s0[1]+14);g.fill();g.fillStyle='#c0392b';g.fillRect(s0[0]-50,s0[1]-18,100,12);g.fillStyle='#e2b957';g.fillRect(s0[0]-10,s0[1]-30,24,12)};
A.university=function(g,l,s){pad(g,4.6,19.6,4,4.2,'#cfd6c4','#7a8a6a');box(g,5,20,3,3,14,'#e0d4b4');wins(g,5,20,3,3,0,14,'l',4,2,60,.6);wins(g,5,20,3,3,0,14,'r',3,2,61,.6);cyl(g,6.5,21.5,.8,6,'#e0d4b4',{z:14});dome(g,6.5,21.5,.85,24,'#2f8f5b',20);for(var i=0;i<4;i++)cyl(g,5.3+i*.7,22.9,.08,11,'#f6efdc');tree(g,4.9,23.4,.6);tree(g,8,23.4,.6)};
var ENT={hq:{x:11,y:11,w:6,d:6,H:240,A:A.hq},treasury:{x:21,y:11,w:4,d:4,H:140,A:A.treasury},market:{x:1,y:11,w:4,d:4,H:120,A:A.market},warehouse:{x:11,y:1,w:5,d:3,H:100,A:A.warehouse},barracks:{x:21,y:0,w:5,d:4,H:120,A:A.barracks},lumberyard:{x:21,y:5,w:5,d:3,H:70,A:A.lumberyard},mine:{x:1,y:1,w:3,d:3,H:130,A:A.mine},quarry:{x:4,y:4,w:4,d:4,H:100,A:A.quarry},energy_plant:{x:11,y:20,w:5,d:4,H:160,A:A.energy_plant},water_well:{x:17,y:21,w:1,d:1,H:60,A:A.water_well},pharmacy:{x:1,y:20,w:3,d:3,H:110,A:A.pharmacy},farm:{x:21,y:20,w:6,d:5,H:70,A:A.farm}};
var DEC={ministries:{x:21,y:16,w:5,d:2.4,H:80,A:A.ministries,hq:3},factory:{x:5,y:11,w:3,d:3,H:90,A:A.factory,hq:5},port:{x:8,y:24,w:13,d:4,H:80,A:A.port,hq:6},university:{x:5,y:20,w:3,d:3,H:90,A:A.university,hq:7},airport:{x:10,y:5,w:8,d:4,H:80,A:A.airport,hq:8},towers:{x:1,y:16,w:6,d:2,H:120,A:A.towers,hq:10}};
function bbox(e,pad_){var x0=P(e.x-1,e.y+e.d+1,0)[0]-pad_,x1=P(e.x+e.w+1,e.y-1,0)[0]+pad_,y0=P(e.x-1,e.y-1,e.H)[1]-pad_,y1=P(e.x+e.w+1,e.y+e.d+1,0)[1]+pad_;return[x0|0,y0|0,Math.ceil(x1-x0),Math.ceil(y1-y0)]}
var cache={};
function sprite(code,lv,K,dec){var e=ENT[code]||DEC[code],key=code+':'+lv+':'+K;if(cache[key])return cache[key];Object.keys(cache).forEach(function(k){if(k.indexOf(code+':')===0)delete cache[k]});
 var b=bbox(e,30),c=document.createElement('canvas');c.width=Math.ceil(b[2]*K);c.height=Math.ceil(b[3]*K);var g=c.getContext('2d');g.scale(K,K);g.translate(-b[0],-b[1]);
 // ظل ناعم متدرج (3 طبقات) + ظل تلامس عند القاعدة
 g.save();var f=[P(e.x,e.y,0),P(e.x+e.w,e.y,0),P(e.x+e.w,e.y+e.d,0),P(e.x,e.y+e.d,0)],cxs=(f[0][0]+f[2][0])/2,cys=(f[0][1]+f[2][1])/2;
 [[.07,1.22,1],[.10,1.08,.78],[.14,.96,.5]].forEach(function(L){g.globalAlpha=L[0];g.fillStyle='#02060c';g.beginPath();f.forEach(function(p,i){var X=cxs+(p[0]-cxs)*L[1]+e.H*.20*L[2],Y=cys+(p[1]-cys)*L[1]+e.H*.075*L[2];i?g.lineTo(X,Y):g.moveTo(X,Y)});g.closePath();g.fill()});
 g.globalAlpha=.34;var ao=g.createRadialGradient(cxs,cys,2,cxs,cys,Math.max(e.w,e.d)*TW*.62);ao.addColorStop(0,'rgba(0,0,0,.55)');ao.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=ao;g.beginPath();g.ellipse(cxs,cys,(e.w+e.d)*TW*.36,(e.w+e.d)*TH*.40,0,0,7);g.fill();g.restore();
 e.A(g,Math.max(1,lv),stg(lv));return cache[key]={c:c,x:b[0],y:b[1],w:b[2],h:b[3]}}
function rockZone(x,y){return x<9&&y<9}
function ground(K,low){var c=document.createElement('canvas');c.width=PW*K;c.height=PH*K;var g=c.getContext('2d');g.scale(K,K);
 var sea=g.createLinearGradient(0,0,0,PH);sea.addColorStop(0,'#0d3a4a');sea.addColorStop(.6,'#0a2a3c');sea.addColorStop(1,'#061622');g.fillStyle=sea;g.fillRect(0,0,PW,PH);
 poly(g,[P(-2,-2,0),P(N+2,-2,0),P(N+2,N+2,0),P(-2,N+2,0)],'#14566a');poly(g,[P(-1,-1,0),P(N+1,-1,0),P(N+1,N+1,0),P(-1,N+1,0)],'#1b6e80');
 var L=[P(0,N,0),P(N,N,0),P(N,N,-26),P(0,N,-26)],R=[P(N,0,0),P(N,N,0),P(N,N,-26),P(N,0,-26)];poly(g,L,'#4a3a2a');poly(g,R,'#2e2418');poly(g,[P(0,N,0),P(N,N,0),P(N,N,-6),P(0,N,-6)],'#2f7a4a');poly(g,[P(N,0,0),P(N,N,0),P(N,N,-6),P(N,0,-6)],'#1f5a38');
 for(var x=0;x<N;x++)for(var y=0;y<N;y++){var w=y>=26&&x<20&&x>=7,r=rockZone(x,y),v=rnd(x,y),col;
  if(w)col='#1b6e80';else if(y>=24&&x>=7&&x<21)col='#8f8a7e';else if(r)col=sh('#7a7268',.85+v*.3);else col=sh(x>18&&y<9?'#2d6a40':'#2b6d49',.85+v*.32);
  var q=[P(x,y,0),P(x+1,y,0),P(x+1,y+1,0),P(x,y+1,0)];poly(g,q,col,w?'rgba(255,255,255,.05)':'rgba(0,0,0,.06)');if(!w&&!r&&!(y>=24&&x>=7&&x<21)){var nz=Math.sin(x*.55)*Math.cos(y*.47)+Math.sin((x+y)*.21);poly(g,q,nz>0?'rgba(190,230,120,'+Math.min(.14,nz*.07)+')':'rgba(0,20,10,'+Math.min(.16,-nz*.08)+')')}}
 // ظلال محيطة تحت المباني + حصى متناثر + رغوة الشاطئ
 Object.keys(ENT).forEach(function(k){var e=ENT[k],c=P(e.x+e.w/2,e.y+e.d/2,0),rx=(e.w+e.d)*TW*.42,ry=(e.w+e.d)*TH*.46,ao=g.createRadialGradient(c[0],c[1],2,c[0],c[1],rx);ao.addColorStop(0,'rgba(0,0,0,.30)');ao.addColorStop(1,'rgba(0,0,0,0)');g.save();g.translate(c[0],c[1]);g.scale(1,ry/rx);g.translate(-c[0],-c[1]);g.fillStyle=ao;g.beginPath();g.arc(c[0],c[1],rx,0,7);g.fill();g.restore()});
 for(var i=0;i<90;i++){var gx=rnd(i,7)*N,gy=rnd(i,8)*N;if(rockZone(gx,gy)||gy>24)continue;var gp=P(gx,gy,0);g.fillStyle=i%3?'rgba(255,250,200,.10)':'rgba(10,40,20,.14)';g.beginPath();g.ellipse(gp[0],gp[1],1.4+rnd(i,9)*2.2,.8+rnd(i,10),0,0,7);g.fill()}
 g.strokeStyle='rgba(255,255,255,.22)';g.lineWidth=1.6;for(var sx=0;sx<N;sx+=1){var a=P(sx,N,0),b=P(sx+1,N,0);g.beginPath();g.moveTo(a[0],a[1]+2);g.lineTo(b[0],b[1]+2);g.stroke()}
 // طرق
 var RW='#2b303c';function road(x,y,w,d){quad(g,P(x,y,0),P(x+w,y,0),P(x+w,y+d,0),P(x,y+d,0),RW,'#1a1e27')}
 for(var i=0;i<2;i++){var k=9+i*10;road(0,k,N,1);road(k,0,1,N)}
 g.strokeStyle='rgba(226,185,87,.7)';g.setLineDash([8,8]);g.lineWidth=1.5;[9.5,19.5].forEach(function(k){var a=P(0,k,0),b=P(N,k,0);g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();a=P(k,0,0);b=P(k,N,0);g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke()});g.setLineDash([]);
 // أرصفة حول القصر
 pad(g,10,10,8,8,'#bfb391','#8a7a4a');
 // أضواء الشوارع
 if(!low)for(var i=1;i<N;i+=3)[9,19].forEach(function(k){[[i,k+.1],[k+.1,i]].forEach(function(p){var s=P(p[0],p[1],0),t=P(p[0],p[1],16);g.strokeStyle='#59606e';g.lineWidth=1.5;g.beginPath();g.moveTo(s[0],s[1]);g.lineTo(t[0],t[1]);g.stroke();var r=g.createRadialGradient(t[0],t[1],0,t[0],t[1],12);r.addColorStop(0,'rgba(255,210,120,.9)');r.addColorStop(1,'rgba(255,170,60,0)');g.fillStyle=r;g.fillRect(t[0]-12,t[1]-12,24,24)})});
 // أشجار حافة
 for(var i=0;i<40;i++){var tx=rnd(i,1)*N,ty=rnd(i,2)*N;if(rockZone(tx,ty)||ty>24||(tx>=9&&tx<=10)||(tx>=19&&tx<=20)||(ty>=9&&ty<=10)||(ty>=19&&ty<=20))continue;if(tx>10&&tx<18&&ty>10&&ty<18)continue;tree(g,tx,ty,.8+rnd(i,3)*.3)}
 return c}
function stageOf(l){return stg(l)}
window.ISO={TW:TW,TH:TH,N:N,PW:PW,PH:PH,P:P,ENT:ENT,DEC:DEC,sprite:sprite,ground:ground,stg:stg,poly:poly,rnd:rnd,sh:sh,
 hit:function(code){var e=ENT[code];if(!e)return null;var H=e.H;return[P(e.x,e.y,H),P(e.x+e.w,e.y,H),P(e.x+e.w,e.y,0),P(e.x+e.w,e.y+e.d,0),P(e.x,e.y+e.d,0),P(e.x,e.y+e.d,H)]},
 anchor:function(code){var e=ENT[code]||DEC[code];return P(e.x+e.w/2,e.y+e.d/2,e.H*.8)},
 roads:[[0,9.5,N,9.5],[0,19.5,N,19.5],[9.5,0,9.5,N],[19.5,0,19.5,N]]};

/* ===== طبقة الحياة: دورة نهار/ليل بالساعة الحقيقية، طيور، سكان، بناء، وميض ترقية. تُركَّب فوق Canvas العاصمة دون تغيير واجهة City ===== */
(function(){
var RMQ=window.matchMedia&&matchMedia('(prefers-reduced-motion: reduce)');
// مفاتيح اللون حسب الساعة: [ساعة, r,g,b, alpha, ليلية 0..1]
var KEYS=[[0,12,22,62,.42,1],[4.5,14,24,66,.38,1],[5.5,255,140,90,.20,.45],[7,255,200,150,.09,.1],[9,255,240,210,0,0],[16,255,236,200,0,0],[17.5,255,150,70,.17,.1],[19,200,90,90,.24,.4],[20.5,18,28,78,.34,.85],[22,12,22,62,.42,1],[24,12,22,62,.42,1]];
function skyAt(h){for(var i=1;i<KEYS.length;i++){if(h<=KEYS[i][0]){var a=KEYS[i-1],b=KEYS[i],u=(h-a[0])/(b[0]-a[0]||1);return[0,1,2,3,4,5].map(function(j){return j?a[j]+(b[j]-a[j])*u:0}).slice(1)}}return KEYS[0].slice(1)}
function hourNow(){if(typeof window.__exv2Hour==="number")return window.__exv2Hour;var d=new Date();return d.getHours()+d.getMinutes()/60+d.getSeconds()/3600}
function inPoly(p,x,y){var c=false;for(var i=0,j=p.length-1;i<p.length;j=i++){if((p[i][1]>y)!==(p[j][1]>y)&&x<(p[j][0]-p[i][0])*(y-p[i][1])/(p[j][1]-p[i][1])+p[i][0])c=!c}return c}
var HITS=null;function hits(){if(HITS)return HITS;HITS=Object.keys(ENT).map(function(k){var e=ENT[k];return{k:k,d:e.x+e.y+e.w+e.d,p:window.ISO.hit(k)}});return HITS}
function FX(C){
 var ov=document.createElement('canvas');ov.setAttribute('aria-hidden','true');ov.className='lifefx';ov.style.cssText='position:absolute;inset:0;width:100%;height:100%;pointer-events:none;display:block';
 var g=ov.getContext('2d'),st={dead:false,data:null,eff:[],birds:[],walk:[],dust:[],t0:performance.now(),lt:0,hr:hourNow(),hrT:0,dpr:1,raf:0,lvl:{},started:0},v={s:1,x:0,y:0,ok:false};
 var cv=C.cv;cv.parentNode.insertBefore(ov,cv.nextSibling);
 function lowQ(){return C.lv==='low'||C.lv==='min'||(navigator.hardwareConcurrency||4)<=2}
 function view(){var a=ISO.anchor('hq'),b=ISO.anchor('market'),p=C.pos&&C.pos('hq'),q=C.pos&&C.pos('market');if(!p||!q||!a||!b)return v.ok=false;var s=(p[0]-q[0])/(a[0]-b[0]);if(!isFinite(s)||s<=0)return v.ok=false;v.s=s;v.x=p[0]-a[0]*s;v.y=p[1]-a[1]*s;return v.ok=true}
 function S(wx,wy){return[v.x+wx*v.s,v.y+wy*v.s]}
 function size(){var w=cv.clientWidth,h=cv.clientHeight;st.dpr=Math.min(window.devicePixelRatio||1,lowQ()?1:1.5);var W=Math.round(w*st.dpr),H=Math.round(h*st.dpr);if(ov.width!==W||ov.height!==H){ov.width=W;ov.height=H}st.w=w;st.h=h}
 function bsOf(c){return st.data&&st.data.buildings&&st.data.buildings.find(function(b){return b.code===c})}
 function maxBirds(){return lowQ()?0:C.lv==='high'?7:4}
 function spawnBird(){var n=3+((Math.random()*3)|0),dir=Math.random()<.5?1:-1,y=ISO.PH*(.08+Math.random()*.35);st.birds.push({x:dir>0?-120:ISO.PW+120,y:y,dir:dir,n:n,sp:46+Math.random()*30,ph:Math.random()*6,k:(Math.random()*40)|0})}
 function initWalkers(){st.walk=[];var n=lowQ()?0:Math.min(C.lv==='high'?16:9,((C.cfg&&C.cfg.ppl)||10));var R=ISO.roads;for(var i=0;i<n;i++){var r=R[i%4];st.walk.push({r:r,u:Math.random(),sp:(.006+Math.random()*.006)*(i%2?1:-1),off:(i%3-1)*.22,col:['#e8c766','#c0392b','#e8eef0','#2f8f5b','#4a7ab8','#d98a2a'][i%6],ph:Math.random()*6})}}
 initWalkers();
 function lamps(){var out=[];for(var i=1;i<ISO.N;i+=3)[9,19].forEach(function(k){out.push([i,k+.1],[k+.1,i])});return out}
 var LAMPS=lamps();
 function nightK(){return skyAt(st.hr)[4]}
 function tint(a){var k=skyAt(st.hr);if(k[3]>.003){g.fillStyle='rgba('+(k[0]|0)+','+(k[1]|0)+','+(k[2]|0)+','+k[3].toFixed(3)+')';g.fillRect(0,0,ov.width,ov.height)}}
 function glow(sx,sy,r,rgb,al){var q=g.createRadialGradient(sx,sy,0,sx,sy,r);q.addColorStop(0,'rgba('+rgb+','+al+')');q.addColorStop(1,'rgba('+rgb+',0)');g.fillStyle=q;g.fillRect(sx-r,sy-r,r*2,r*2)}
 function night(t,RM){var nk=nightK();if(nk<.04)return;var d=st.dpr,fl=RM?0:1,ph;
  Object.keys(ISO.ENT).forEach(function(k){var b=bsOf(k);if(!b||b.locked||(b.level|0)<1)return;var p=S.apply(0,ISO.anchor(k)),a=p;var f=1+(fl?.05*Math.sin(t*2.2+k.length):0);glow(a[0]*d,(a[1]+ISO.ENT[k].H*.15*v.s)*d,(60+(b.level|0)*1.2)*v.s*d,'255,190,100',.30*nk*f)});
  if(v.s>.3)LAMPS.forEach(function(l,i){var P0=ISO.P(l[0],l[1],16),p=S(P0[0],P0[1]);if(p[0]<-30||p[0]>st.w+30||p[1]<-30||p[1]>st.h+30)return;var f=fl?.85+.15*Math.sin(t*3+i):1;glow(p[0]*d,p[1]*d,15*v.s*d,'255,206,120',.55*nk*f)})}
 function person(p,col,t,ph,RM){var d=st.dpr,sc=Math.max(v.s,.8)*d*1.15,X=p[0]*d,Y=p[1]*d,b=RM?0:Math.abs(Math.sin(t*7+ph))*1.2*sc;g.fillStyle='rgba(0,0,0,.28)';g.beginPath();g.ellipse(X,Y+.5*sc,3.2*sc,1.3*sc,0,0,7);g.fill();g.fillStyle=col;g.fillRect(X-1.6*sc,Y-7*sc-b,3.2*sc,5*sc);g.fillStyle='#f0cfa4';g.beginPath();g.arc(X,Y-8.6*sc-b,1.7*sc,0,7);g.fill()}
 function hidden(wx,wy){var key=0;var H=hits();var d=(function(){return wx})();return false}
 function occluded(rx,ry,depth){var H=hits(),wx=rx,wy=ry;for(var i=0;i<H.length;i++){if(H[i].d>depth&&inPoly(H[i].p,wx,wy))return true}return false}
 function walkers(dt,t,RM){st.walk.forEach(function(w){if(!RM)w.u=(w.u+w.sp*dt+1)%1;var r=w.r,x=r[0]+(r[2]-r[0])*w.u,y=r[1]+(r[3]-r[1])*w.u;if(r[0]===r[2])x+=w.off;else y+=w.off;var P0=ISO.P(x,y,0);if(occluded(P0[0],P0[1]-6,x+y+1))return;var p=S(P0[0],P0[1]);if(p[0]<-20||p[0]>st.w+20||p[1]<-20||p[1]>st.h+20)return;person(p,w.col,t,w.ph,RM)})}
 function birds(dt,t){var d=st.dpr;if(st.birds.length<1&&Math.random()<dt*.05&&maxBirds())spawnBird();
  st.birds=st.birds.filter(function(b){return b.x>-200&&b.x<ISO.PW+200});st.birds.forEach(function(b){b.x+=b.dir*b.sp*dt;for(var i=0;i<b.n;i++){var ox=-b.dir*i*22,oy=(i%2?1:-1)*Math.ceil(i/2)*10+Math.sin(t*.8+i)*2,p=S(b.x+ox,b.y+oy),fl=Math.sin(t*9+i+b.ph),X=p[0]*d,Y=p[1]*d,sc=Math.max(v.s,.7)*d*1.5;if(X<-30||X>ov.width+30)continue;g.strokeStyle='rgba(20,28,40,.75)';g.lineWidth=1.6*d;g.lineCap='round';g.beginPath();g.moveTo(X-7*sc,Y-fl*4*sc);g.quadraticCurveTo(X-3*sc,Y-fl*4*sc-3*sc,X,Y);g.quadraticCurveTo(X+3*sc,Y-fl*4*sc-3*sc,X+7*sc,Y-fl*4*sc);g.stroke()}})}
 function construction(dt,t,RM){var q=st.data&&st.data.queue;if(!q)return;var d=st.dpr;q.forEach(function(it){var e=ISO.ENT[it.code]||ISO.DEC[it.code];if(!e)return;var tot=it.total_s||it.tot||60,pr=Math.max(0,Math.min(1,1-(new Date(it.ends_at)-Date.now())/1000/tot));
  // حدود موقع البناء بخطوط تحذير متحركة + ظل أخضر متصاعد بحسب التقدم
  var f=[ISO.P(e.x,e.y,0),ISO.P(e.x+e.w,e.y,0),ISO.P(e.x+e.w,e.y+e.d,0),ISO.P(e.x,e.y+e.d,0)].map(function(p){var s=S(p[0],p[1]);return[s[0]*d,s[1]*d]});
  g.save();g.beginPath();f.forEach(function(p,i){i?g.lineTo(p[0],p[1]):g.moveTo(p[0],p[1])});g.closePath();g.setLineDash([10*d,8*d]);g.lineDashOffset=RM?0:-t*24*d;g.strokeStyle='rgba(255,208,70,.95)';g.lineWidth=2.4*d;g.stroke();g.setLineDash([10*d,8*d]);g.lineDashOffset=RM?8*d:-t*24*d+9*d;g.strokeStyle='rgba(20,20,20,.7)';g.stroke();g.restore();
  // شريط تقدم صاعد عمودي على جانب المبنى
  var a=S.apply(0,ISO.anchor(it.code)),bx=(a[0]+e.w*ISO.TW*.34*v.s)*d,by=(a[1]+e.H*.2*v.s)*d,bw=5*d,bh=Math.min(70,e.H*.45)*v.s*d;g.fillStyle='rgba(8,14,24,.7)';g.fillRect(bx,by-bh,bw,bh);var gr=g.createLinearGradient(0,by,0,by-bh);gr.addColorStop(0,'#2fb15a');gr.addColorStop(1,'#9af0a8');g.fillStyle=gr;g.fillRect(bx,by-bh*pr,bw,bh*pr);
  if(RM)return;
  // شرر لحام وغبار وعمال
  var c=ISO.P(e.x+e.w/2,e.y+e.d/2,0);if(Math.random()<dt*7&&st.dust.length<(lowQ()?20:60)){st.dust.push({x:c[0]+(Math.random()-.5)*e.w*ISO.TW*.5,y:c[1]+(Math.random()-.5)*e.d*ISO.TH*.4,vx:(Math.random()-.5)*14,vy:-10-Math.random()*16,l:1,r:3+Math.random()*4,sp:Math.random()<.3})}
  for(var i=0;i<2;i++){var u=(t*.18+i*.5)%1,w=ISO.P(e.x+u*e.w,e.y+e.d+.25,0),p=S(w[0],w[1]);person([p[0],p[1]],i?'#e8c766':'#e06a3a',t,i*2,false)}})}
 function particles(dt,RM){if(RM){st.dust.length=0;return}var d=st.dpr;st.dust=st.dust.filter(function(p){return(p.l-=dt*(p.sp?1.8:.8))>0});st.dust.forEach(function(p){p.x+=p.vx*dt;p.y+=p.vy*dt;if(!p.sp)p.r+=dt*6;var s=S(p.x,p.y);if(p.sp){g.fillStyle='rgba(255,220,120,'+p.l+')';g.beginPath();g.arc(s[0]*d,s[1]*d,1.6*d*v.s*2,0,7);g.fill()}else{g.fillStyle='rgba(214,196,160,'+(p.l*.28).toFixed(3)+')';g.beginPath();g.arc(s[0]*d,s[1]*d,p.r*v.s*d,0,7);g.fill()}})}
 function effects(dt,t,RM){var d=st.dpr,now=performance.now();st.eff=st.eff.filter(function(e){return now-e.t0<1700});st.eff.forEach(function(e){var u=(now-e.t0)/1700,a=1-u,p=S(e.x,e.y),X=p[0]*d,Y=p[1]*d,sc=v.s*d;
  if(RM){g.fillStyle='rgba(255,230,140,'+(.3*a)+')';g.fillRect(0,0,ov.width,ov.height);return}
  // عمود ضوء ذهبي صاعد + حلقة + نجوم + نص المستوى
  var bw=(46+30*Math.sin(u*3.14))*sc,bh=(160+120*u)*sc,gr=g.createLinearGradient(0,Y,0,Y-bh);gr.addColorStop(0,'rgba(255,226,120,'+(.55*a)+')');gr.addColorStop(1,'rgba(255,226,120,0)');g.fillStyle=gr;g.fillRect(X-bw/2,Y-bh,bw,bh);
  glow(X,Y,120*sc*(.5+u),'255,214,100',.45*a);
  g.strokeStyle='rgba(255,236,160,'+a+')';g.lineWidth=(5*(1-u)+1)*d;g.beginPath();g.ellipse(X,Y+30*sc,u*150*sc,u*75*sc,0,0,7);g.stroke();
  for(var i=0;i<10;i++){var an=i*.628+e.t0*.001,rr=(20+u*110)*sc;var sx=X+Math.cos(an)*rr,sy=Y-u*90*sc+Math.sin(an)*rr*.5;g.fillStyle='rgba(255,245,200,'+a+')';var z=(3.2*(1-u)+.8)*d;g.save();g.translate(sx,sy);g.rotate(an);g.fillRect(-z,-z*.25,z*2,z*.5);g.fillRect(-z*.25,-z,z*.5,z*2);g.restore()}
  if(e.lv){g.font='900 '+Math.round(22*sc*Math.max(.8,Math.min(1.4,1)))+'px Cairo,Lalezar,sans-serif';g.textAlign='center';g.fillStyle='rgba(255,240,170,'+Math.min(1,a*1.6)+')';g.strokeStyle='rgba(60,40,0,'+a+')';g.lineWidth=3*d;var tx='Lv '+e.lv,ty=Y-(125+u*70)*sc;g.strokeText(tx,X,ty);g.fillText(tx,X,ty)}})}
 function draw(ts){if(st.dead)return;st.raf=requestAnimationFrame(draw);if(document.hidden||!cv.isConnected)return;var RM=!!(RMQ&&RMQ.matches),fps=C.lv==='min'?10:lowQ()?15:(C.lv==='mid'?40:60);if(ts-st.lt<1000/fps-3)return;var dt=Math.min(.1,(ts-(st.lt||ts))/1000);st.lt=ts;
  if(RM&&!st.eff.length&&ts-st.hrT<20000&&st.drawn)return;if(ts-st.hrT>20000||!st.drawn)st.hr=hourNow(),st.hrT=ts;
  size();if(!view()){g.clearRect(0,0,ov.width,ov.height);return}st.drawn=1;var t=(ts-st.t0)/1000;g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,ov.width,ov.height);
  var d=st.dpr;
  walkers(dt,t,RM);construction(dt,t,RM);if(!RM&&maxBirds())birds(dt,t);particles(dt,RM);effects(dt,t,RM);tint();night(t,RM)}
 function add(code,a,lv){var n=performance.now();if(st.eff.some(function(e){return e.code===code&&n-e.t0<1500}))return;st.eff.push({code:code,x:a[0],y:a[1]+ISO.ENT[code].H*.35,t0:n,lv:lv})}
 st.raf=requestAnimationFrame(draw);
 return{update:function(d){var prev=st.data;st.data=d;if(d&&d.buildings)d.buildings.forEach(function(b){var o=st.lvl[b.code];st.lvl[b.code]=b.level|0;if(o!=null&&(b.level|0)>o&&ISO.ENT[b.code]){var a=ISO.anchor(b.code);add(b.code,a,b.level|0)}})},
  burst:function(code,lv){var e=ISO.ENT[code];if(!e)return;var a=ISO.anchor(code),b=bsOf(code);add(code,a,b?(b.level|0):0)},
  stop:function(){st.dead=true;cancelAnimationFrame(st.raf);if(ov.parentNode)ov.parentNode.removeChild(ov)},init:initWalkers}}
function wrap(C){if(!C||C.__fx||typeof C.mount!=='function')return;C.__fx=1;var m=C.mount,u=C.update,b=C.burst,un=C.unmount,fx=null,last=null;
 C.mount=function(cv,tap){if(fx){fx.stop();fx=null}var r=m.apply(this,arguments);try{fx=FX(C);if(last)fx.update(last)}catch(e){console.log('fx',e)}return r};
 C.update=function(d){last=d;if(fx)fx.update(d);return u&&u.apply(this,arguments)};
 C.burst=function(code){if(fx)try{fx.burst(code)}catch(e){}return b&&b.apply(this,arguments)};
 C.unmount=function(){if(fx){fx.stop();fx=null}return un&&un.apply(this,arguments)}}
var cur=window.City;try{Object.defineProperty(window,'City',{configurable:true,get:function(){return cur},set:function(v){cur=v;if(v&&v.cv!==undefined||v&&v.mount)wrap(v)}})}catch(e){}
if(cur)wrap(cur);
})();

})();
