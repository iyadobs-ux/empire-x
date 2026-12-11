// محرك مشهد المدينة الطبقي: كل مبنى عنصر مستقل (مستوى/إنشاء/ضغط). مستقل تمامًا عن الأنظمة والـRPC؛ يتلقى الحالة عبر setState().
export class CityScene{
 constructor(cv,man,base='assets/'){this.cv=cv;this.g=cv.getContext('2d');this.m=man;this.base=base;this.img={};this.state={};this.W=3072;this.H=1728;this.t=0;this.fx=[];
  this.bld=man.filter(a=>a.cat=='building'&&a.pos).reduce((o,a)=>{const c=a.id.split('_')[1]==='energy'?'energy_plant':a.id.split('_').slice(1,-1).join('_');(o[c]??=[]).push(a);return o},{});
  Object.keys(this.bld).forEach(c=>this.state[c]={tier:1,building:false,until:0});}
 async init(base){try{this.slots=Object.fromEntries(Object.entries((await (await fetch('slots.json')).json()).buildings).map(([k,v])=>[k,v.pos]))}catch(e){}}
 load(){const need=this.m.filter(a=>a.status=='ready');return Promise.all(need.map(a=>new Promise(r=>{const i=new Image();i.onload=()=>{this.img[a.id]=i;r()};i.onerror=r;i.src=this.base+a.file.replace(/\.\w+$/,'.webp')})))}
 setState(code,s){Object.assign(this.state[code],s)}
 tierOf(c){return Math.min(this.state[c].tier,this.bld[c].length)}
 draw(){const g=this.g,t=this.t;g.clearRect(0,0,this.W,this.H);
  const L=this.m.filter(a=>a.cat=='scene_layer').sort((a,b)=>a.z-b.z);
  const sky=g.createLinearGradient(0,0,0,this.H);sky.addColorStop(0,'#3a2a5c');sky.addColorStop(.35,'#b0587a');sky.addColorStop(.6,'#e89a5a');sky.addColorStop(1,'#2a3a2a');g.fillStyle=sky;g.fillRect(0,0,this.W,this.H);
  const lay=a=>{const i=this.img[a.id];if(i)g.drawImage(i,0,a.y||0,a.w,a.h)};
  L.filter(a=>a.z<5).forEach(lay);
  const items=[];
  Object.entries(this.bld).forEach(([c,arr])=>{const s=this.state[c],a=arr[0],pos=(this.slots&&this.slots[c])||a.pos;const id=s.building?`b_${c}_construct`:arr[this.tierOf(c)-1].id;items.push({c,id,pos,a,s})});
  items.sort((p,q)=>p.pos[1]-q.pos[1]).forEach(o=>{const i=this.img[o.id],w=o.a.w,h=o.a.h,sc=o.c=='hq'?1:.6;o.box=[o.pos[0]-w*sc/2,o.pos[1]-h*sc,w*sc,h*sc];const[x,y]=o.box;
   if(i)g.drawImage(i,x,y,w*sc,h*sc);else this.ph(o,sc);
   if(o.s.building){g.fillStyle='#ffd870';g.font='bold 40px sans-serif';g.textAlign='center';g.fillText('⚒ يُبنى…',o.pos[0],y+h*sc*.35)}});
  L.filter(a=>a.z>=5).forEach(lay);
  this.items=items;
  this.fx=this.fx.filter(f=>(f.t+=.02)<1);this.fx.forEach(f=>{g.strokeStyle=`rgba(255,220,120,${1-f.t})`;g.lineWidth=14*(1-f.t)+2;g.beginPath();g.arc(f.x,f.y,f.t*320,0,7);g.stroke()})}
 ph(o,sc){const g=this.g,[x,y,w,h]=o.box,tier=this.tierOf(o.c),bh=h*(.38+.1*tier),bw=w*.55;g.save();g.globalAlpha=.9;
  const gr=g.createLinearGradient(0,o.pos[1]-bh,0,o.pos[1]);gr.addColorStop(0,['#d9c9a0','#e0c47a','#e8b95a','#f0a23a','#ffd060'][Math.min(4,tier-1)]);gr.addColorStop(1,'#8a6a40');g.fillStyle=gr;g.strokeStyle='#ffd870';g.lineWidth=5;g.setLineDash(o.s.building?[18,12]:[]);
  g.beginPath();g.roundRect(o.pos[0]-bw/2,o.pos[1]-bh,bw,bh,14);g.fill();g.stroke();g.setLineDash([]);g.fillStyle='#1b1408';g.font='bold 34px sans-serif';g.textAlign='center';g.fillText(o.id.replace('b_',''),o.pos[0],o.pos[1]-bh/2);g.fillText('مؤقت — بلا فن',o.pos[0],o.pos[1]-bh/2+42);g.restore()}
 hit(wx,wy){return[...(this.items||[])].reverse().find(o=>o.box&&wx>=o.box[0]&&wx<=o.box[0]+o.box[2]&&wy>=o.box[1]&&wy<=o.box[1]+o.box[3])}
 upgrade(c){const s=this.state[c];s.building=true;const o=this.items.find(i=>i.c==c);this.fx.push({x:o.pos[0],y:o.pos[1]-100,t:0});setTimeout(()=>{s.building=false;s.tier=s.tier%this.bld[c].length+1;this.fx.push({x:o.pos[0],y:o.pos[1]-100,t:0})},1400)}
}
