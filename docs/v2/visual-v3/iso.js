// Shared isometric scene (procedural, original). adapter A: {poly(pts,fill,stroke), circ(x,y,r,fill), clear(), glow(x,y,r,color)}
export function makeScene(P){
 const TW=44,TH=22,N=30,C=N/2;let seed=11;const rnd=()=>(seed=(seed*16807)%2147483647)/2147483647;
 const sh=(hex,k)=>{const n=parseInt(hex.slice(1),16),f=v=>Math.max(0,Math.min(255,v*k|0));return'#'+[16,8,0].map(s=>f((n>>s)&255).toString(16).padStart(2,'0')).join('')};
 const mix=(a,b,t)=>{const A=parseInt(a.slice(1),16),B=parseInt(b.slice(1),16),f=s=>(((A>>s)&255)*(1-t)+((B>>s)&255)*t|0);return'#'+[16,8,0].map(s=>f(s).toString(16).padStart(2,'0')).join('')};
 const land=(x,y)=>{const d=Math.hypot((x-C)*1,(y-C)*1.05);return d<11.5+Math.sin(x*.9)*.8+Math.cos(y*1.1)*.7};
 const H=(x,y)=>{let h=0;const m=(cx,cy,r,hh)=>{const d=Math.hypot(x-cx,y-cy);if(d<r)h=Math.max(h,(1-d/r)*hh)};m(6,7,5,40);m(23,8,4.5,30);m(24,21,3.5,14);return h};
 const items=[];const add=(d,f)=>items.push({d,f});
 const proj=(x,y,z=0)=>[P.cx+(x-y)*TW/2,P.cy+(x+y)*TH/2-z*1.7];
 const box=(x,y,z,w,d,h,c,o={})=>{const p=(a,b,e)=>proj(x+a,y+b,z+e);const top=o.top||sh(c,1.07),l=sh(c,.82),r=sh(c,.62);
  add(x+y+w+d,()=>{P.poly([p(0,d,0),p(w,d,0),p(w,d,h),p(0,d,h)],l);P.poly([p(w,0,0),p(w,d,0),p(w,d,h),p(w,0,h)],r);P.poly([p(0,0,h),p(w,0,h),p(w,d,h),p(0,d,h)],top);if(o.win)o.win(p,w,d,h)})};
 const roof=(x,y,z,w,d,h,c)=>{const p=(a,b,e)=>proj(x+a,y+b,z+e),m=[w/2,d/2,h];add(x+y+w+d+.01,()=>{P.poly([p(0,d,0),p(w,d,0),p(...m)],sh(c,.85));P.poly([p(w,0,0),p(w,d,0),p(...m)],sh(c,.62));P.poly([p(0,0,0),p(w,0,0),p(...m)],sh(c,1.05));P.poly([p(0,0,0),p(0,d,0),p(...m)],sh(c,.9))})};
 const cone=(x,y,z,r,h,c)=>{add(x+y+.9,()=>{const[a,b]=proj(x,y,z),[ta,tb]=proj(x,y,z+h);P.poly([[a-r,b],[a+r,b],[ta,tb]],c);P.poly([[a,b],[a+r,b],[ta,tb]],sh(c,.7));P.ell&&P.ell(a,b,r,r*.5,c)})};
 const cyl=(x,y,z,r,h,c)=>{add(x+y+.8,()=>{const[a,b]=proj(x,y,z),[,tb]=proj(x,y,z+h);const k=.5;P.poly([[a-r,b],[a-r,tb],[a+r,tb],[a+r,b]],sh(c,.85));P.poly([[a,b],[a,tb],[a+r,tb],[a+r,b]],sh(c,.62));P.circ(a,tb,r,sh(c,1.18),k)})};
 const tree=(x,y,s=1,pine)=>{const[a,b]=proj(x,y,0);add(x+y,()=>{P.circ(a+4,b+2,9*s,'#0004',.5);P.poly([[a-1.5*s,b],[a+1.5*s,b],[a+1.5*s,b-9*s],[a-1.5*s,b-9*s]],'#6b4423');if(pine)for(let i=0;i<3;i++){const w=(11-i*3)*s,y0=b-(5+i*6)*s;P.poly([[a-w,y0],[a+w,y0],[a,y0-11*s]],mix(P.pine,'#ffffff',i*.06))}else{[[0,-15,10],[-6,-11,8],[6,-11,8]].forEach(([dx,dy,r],i)=>P.circ(a+dx*s,b+dy*s,r*s,sh(P.leaf,.82+i*.12)))}})};
 // terrain
 const T0=P.grass;
 for(let y=0;y<N;y++)for(let x=0;x<N;x++){if(!land(x,y)){add(x+y-3,()=>{const[a,b]=proj(x,y,-6);P.poly([proj(x,y,-6),proj(x+1,y,-6),proj(x+1,y+1,-6),proj(x,y+1,-6)],P.water(x,y))});continue}
  const h=H(x,y),edge=!land(x+1,y)||!land(x,y+1),c=h>26?mix('#8e8c84','#f4f6f6',(h-26)/16):h>10?mix(T0,'#8a8576',h/40):(edge?P.sand:mix(T0,sh(T0,.85),((x*7+y*13)%5)/6));
  add(x+y-2,()=>{const q=[proj(x,y,h),proj(x+1,y,h),proj(x+1,y+1,h),proj(x,y+1,h)];if(h>0||edge){P.poly([proj(x,y+1,h),proj(x+1,y+1,h),proj(x+1,y+1,-6),proj(x,y+1,-6)],sh(edge?P.sand:'#6a5a40',.8));P.poly([proj(x+1,y,h),proj(x+1,y+1,h),proj(x+1,y+1,-6),proj(x+1,y,-6)],sh(edge?P.sand:'#6a5a40',.6))}P.poly(q,c)})}
 // plaza, roads
 const road=(pts)=>pts.forEach(([x,y])=>add(x+y-1,()=>P.poly([proj(x,y,0),proj(x+1,y,0),proj(x+1,y+1,0),proj(x,y+1,0)],P.road)));
 for(let x=11;x<19;x++)for(let y=11;y<19;y++)if(Math.hypot(x-14.5,y-15.3)<4.2)add(x+y-1,()=>P.poly([proj(x,y,0),proj(x+1,y,0),proj(x+1,y+1,0),proj(x,y+1,0)],((x+y)%2)?P.plaza:sh(P.plaza,.94)));
 road([[14,19],[14,20],[15,21],[15,22],[16,23],[16,24]]);road([[19,14],[20,14],[21,13],[22,13],[23,12]]);road([[9,14],[8,14],[7,15],[6,15],[5,16]]);road([[14,10],[14,9],[13,8],[13,7]]);road([[18,18],[19,19],[20,20],[21,21]]);
 // PALACE
 const px=12.6,py=11.2,pc=P.stone;
 box(px-.3,py-.3,0,4.2,3.6,6,sh(pc,.95),{top:sh(pc,1.1)});box(px,py,6,3.6,3,6,pc,{top:sh(pc,1.05)});
 box(px+.9,py+.6,12,1.8,1.5,12,pc);
 add(px+py+7.2,()=>{for(let i=0;i<5;i++){const q=proj(px+.3+i*.6,py+3,2.2);P.poly([q,[q[0]+5,q[1]+2.5],[q[0]+5,q[1]-12],[q[0],q[1]-14]],P.win)}const g=proj(px+1.5,py+3,0);P.poly([g,[g[0]+15,g[1]+7.5],[g[0]+15,g[1]-18],[g[0]+7.5,g[1]-27],[g[0],g[1]-18]],'#2b1c10')});
 cyl(px+1.8,py+1.35,24,17,5,P.gold);cone(px+1.8,py+1.35,28,26,22,P.gold);cone(px+1.8,py+1.35,40,3,14,P.gold);
 [[px-.1,py-.1],[px+3.3,py-.1],[px-.1,py+3.0],[px+3.3,py+3.0]].forEach(([x,y],i)=>{cyl(x+.2,y+.2,0,14,20,sh(pc,1.0));cyl(x+.2,y+.2,20,17,3,sh(pc,1.1));cone(x+.2,y+.2,23,19,14,i%2?P.roofB:P.roofA)});
 add(px+py+8,()=>{[[px+.5,py+3.1],[px+2.9,py+3.1]].forEach(([x,y],i)=>{const q=proj(x,y,10),w=Math.sin(P.t*3+i)*2;P.poly([[q[0],q[1]],[q[0]+9,q[1]+4.5],[q[0]+9+w,q[1]+32],[q[0],q[1]+28]],P.flag)})});
 // buildings
 const B=[[19,16,'barracks',3,'الثكنة'],[6,14,'market',2,'السوق'],[9,20,'farm',2,'المزرعة'],[22,9,'mine',1,'المنجم'],[16,22,'house',2],[19,21,'house',1,'',1],[5,9,'temple',2,'المعبد'],[11,23,'house',1,'',1],[21,13,'house',2,'',1],[24,18,'house',2,'',1]];
 B.forEach(([x,y,k,l,n,alt])=>{const s=1.2+l*.12;
  if(k=='farm'){for(let i=0;i<4;i++)box(x,y+i*.55,0,2.6,.4,3,P.wheat,{top:sh(P.wheat,1.08)});box(x+2.8,y,0,1.3,1.2,7,P.wall);roof(x+2.7,y-.1,7,1.5,1.4,6,P.roofA)}
  else if(k=='mine'){cone(x+1,y+1,0,22,22,'#8c8678');box(x+.5,y+1.8,0,1,.4,8,'#2a1b10');}
  else if(k=='barracks'){box(x,y,0,3.4,2.2,10+l,P.wall);roof(x-.1,y-.1,10+l,3.6,2.4,6,P.roofA);cyl(x-.3,y+2,0,5,18,P.stone);cone(x-.3,y+2,18,7,10,P.roofA)}
  else if(k=='market'){box(x,y,0,3,2.4,6,P.wall);for(let i=0;i<4;i++)box(x+i*.75,y-.1,6,.75,2.7,1.5,i%2?'#f2e6c8':'#c23c2c')}
  else if(k=='temple'){box(x,y,0,2.4,2.4,9,'#e2d8bc');cyl(x+1.2,y+1.2,9,12,4,P.roofB);cone(x+1.2,y+1.2,13,12,8,P.roofB);cone(x+1.2,y+1.2,21,1.5,6,P.gold)}
  else{box(x,y,0,s*1.3,s,6+l,P.wall);roof(x-.1,y-.1,6+l,s*1.3+.2,s+.2,5+l,alt?P.roofB:P.roofA)}});
 // trees
 for(let i=0;i<110;i++){const x=rnd()*N,y=rnd()*N;if(!land(Math.floor(x),Math.floor(y))||Math.hypot(x-14.5,y-14.5)<5||H(x,y)>20)continue;if(B.some(b=>Math.hypot(b[0]+1-x,b[1]+1-y)<2.4))continue;tree(x,y,.8+rnd()*.5,H(x,y)>12||rnd()>.55)}
 // people
 const walk=(path,col,n,sp)=>{for(let k=0;k<n;k++){const t0=k/n;add(0,null);const it=items[items.length-1];it.ppl={path,col,t0,sp}}};
 walk([[14,19],[15,22],[16,24]],'#c23c2c',3,.05);walk([[19,14],[22,13],[23,12]],'#2e7d5b',2,.04);walk([[9,14],[6,15],[5,16]],'#e0b13a',2,.045);walk([[18,18],[21,21]],'#3a5fa0',2,.05);
 for(let k=0;k<5;k++){const it={d:0,f:null,ppl:{path:[[19,19],[22.5,19],[22.5,21],[19,21],[19,19]],col:'#aab4c0',t0:k/5,sp:.05,sol:1}};items.push(it)}
 const draw=()=>{P.clear();const live=items.filter(i=>!i.ppl);items.filter(i=>i.ppl).forEach(i=>{const{path,t0,sp}=i.ppl,n=path.length-1,t=((P.t*sp+t0)%1),f=t*n,k=Math.min(n-1,f|0),u=f-k,a=path[k],b=path[k+1],x=a[0]+(b[0]-a[0])*u,y=a[1]+(b[1]-a[1])*u;i.d=x+y+.2;i.f=()=>{const[sx,sy]=proj(x,y,0),bob=Math.abs(Math.sin(P.t*9+t0*9))*1.2;P.circ(sx+1,sy+1,3.4,'#0005',.5);P.poly([[sx-2.2,sy-bob],[sx+2.2,sy-bob],[sx+1.6,sy-8-bob],[sx-1.6,sy-8-bob]],i.ppl.col);P.circ(sx,sy-10-bob,2.1,i.ppl.sol?'#c9cfd6':'#e0b080');if(i.ppl.sol)P.poly([[sx+2.5,sy-bob],[sx+3.2,sy-bob],[sx+3.2,sy-14-bob],[sx+2.5,sy-14-bob]],'#d9d9d9')}});
  items.filter(i=>i.f).sort((a,b)=>a.d-b.d).forEach(i=>i.f());P.after&&P.after(proj)};
 const marks=[[14.3,12.2,'القصر',3,44],...B.filter(b=>b[4]).map(b=>[b[0]+1,b[1]+1,b[4],b[3],12])];
 return{draw,proj,marks};
}
