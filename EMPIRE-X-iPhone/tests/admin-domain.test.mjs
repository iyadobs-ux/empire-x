// توجيه النطاقات (محاكاة ترتيب Vercel: redirects ← الملفات الموجودة ← rewrites):
// admin.empirexgame.com يجب أن يفتح لوحة الإدارة لا صفحة اللعبة (ملف index.html في الجذر يتقدم على rewrites)
import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
for(const f of ['../../vercel.json','../deploy/vercel.json']){
 const V=JSON.parse(fs.readFileSync(f,'utf8'));const PUB='../deploy/public';
 const match=(src,path)=>{const re=new RegExp('^'+src.replace(/:path\*/,'(.*)').replace(/\(\.\*\)/g,'(.*)')+'$');return re.exec(path)};
 const hostOk=(r,h)=>!r.has||r.has.every(x=>x.type!=='host'||x.value===h);
 function route(host,path){
  for(const r of V.redirects){const m=hostOk(r,host)&&match(r.source,path);if(m)return {redirect:r.destination.replace(':path*',m[1]||'').replace('$1',m[1]||'')}}
  const file=path.endsWith('/')?path+'index.html':path;if(fs.existsSync(PUB+file))return {file};
  for(const r of V.rewrites){const m=hostOk(r,host)&&match(r.source,path);if(m){const d=r.destination.replace(':path*',m[1]||'');const fl=d.endsWith('/')?d+'index.html':d;return {file:fl,rewrite:true}}}
  return {missing:path}}
 const A='admin.empirexgame.com',G='empirexgame.com';
 ok(route(A,'/').redirect==='/admin/',f+': جذر نطاق الإدارة ← /admin/ (لا صفحة اللعبة)');
 ok(route(A,'/index.html').redirect==='/admin/',f+': /index.html على نطاق الإدارة ← /admin/');
 const r=route(A,'/admin/');ok(r.file==='/admin/index.html'&&fs.readFileSync(PUB+r.file,'utf8').includes('admin.js'),f+': /admin/ على نطاق الإدارة = تطبيق الإدارة');
 ok(route(A,'/config.js').file==='/config.js'&&route(A,'/vendor/supabase.js').file==='/vendor/supabase.js',f+': إعدادات Production والمكتبة متاحة لنطاق الإدارة');
 ok(route(G,'/').file==='/index.html'&&fs.readFileSync(PUB+'/index.html','utf8').includes('id="gamejs"'),f+': empirexgame.com/ = اللعبة');
 ok(route(G,'/admin/').redirect==='https://admin.empirexgame.com/',f+': empirexgame.com/admin/ ← نطاق الإدارة');
 ok(route('www.empirexgame.com','/x').redirect==='https://empirexgame.com/x',f+': www ← النطاق الرسمي');
}
// كاشف البيئة في اللوحة: قاعدة الإنتاج = PRODUCTION، Staging = STAGING (لا علاقة له باسم النطاق)
const core=fs.readFileSync('../deploy/admin/core.js','utf8');
ok(/function staging\(\)\{[^}]*rjkytwrgtxrnpwkalfyv/.test(core),'اللوحة تحدد البيئة من مرجع قاعدة البيانات');
ok(/^admin\\\./.test('')||core.includes("/^admin\\./.test(location.hostname)"),'إزالة Service Worker اللعبة على نطاق الإدارة فقط');
// حارس اللعبة لم يُضعف: قاعدة الإنتاج على نطاق غير رسمي ما زالت تُوقف
const cloud=fs.readFileSync('../deploy/cloud.template.js','utf8');ok(cloud.includes('DBREF===PRODREF&&!isOfficialHost(HOSTN)'),'حماية ربط البيئة في اللعبة كما هي');
console.log('ADMIN-DOMAIN: '+pass+' passed, '+fail+' failed');process.exit(fail?1:0)
