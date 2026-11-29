// اعتماد الدومين الرسمي: SEO، إعادة التوجيه، روابط البريد/OAuth، وعدم تسرب نطاقات قديمة
import {JSDOM} from 'jsdom';import fs from 'fs';
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const P='../deploy/public/',D='https://empirexgame.com';
const idx=fs.readFileSync(P+'index.html','utf8'),cloud=fs.readFileSync(P+'cloud.js','utf8');
ok(idx.includes(`rel="canonical" href="${D}/"`),'canonical');ok(idx.includes(`og:url" content="${D}/"`),'og:url');ok(idx.includes(`og:image" content="${D}/og-image.png"`),'og:image مطلق');
ok(fs.readFileSync(P+'robots.txt','utf8').includes(`Sitemap: ${D}/sitemap.xml`),'robots.txt');ok(fs.readFileSync(P+'robots.txt','utf8').includes('Disallow: /admin.html'),'robots يمنع admin');
ok(fs.readFileSync(P+'sitemap.xml','utf8').includes(`<loc>${D}/</loc>`),'sitemap');
const v=JSON.parse(fs.readFileSync('../deploy/vercel.json','utf8'));
ok(v.redirects&&v.redirects[0].has[0].value=='www.empirexgame.com'&&v.redirects[0].destination==D+'/$1'&&v.redirects[0].permanent===true,'www → الدومين الرئيسي (308)');
ok(v.headers[0].headers.some(h=>h.key=='Strict-Transport-Security'),'HSTS');
{const rp='../../vercel.json';if(fs.existsSync(rp)){const R=JSON.parse(fs.readFileSync(rp,'utf8'));ok(JSON.stringify(R.headers)==JSON.stringify(v.headers)&&JSON.stringify(R.redirects)==JSON.stringify(v.redirects),'vercel.json في الجذر = deploy/vercel.json (نفس الترويسات الأمنية والتحويل أيًّا كان Root Directory)')}}
const man=JSON.parse(fs.readFileSync(P+'manifest.webmanifest','utf8'));ok(man.start_url=='./'&&man.scope=='./','manifest نسبي (يعمل على أي نطاق ويصلح لتطبيقات الجوال)');
// لا نطاقات قديمة ثابتة في الكود المنشور
for(const f of ['index.html','cloud.js','social.js','sw.js'])ok(!/empire-x-swart|vercel\.app/.test(fs.readFileSync(P+f,'utf8')),'لا نطاق vercel.app ثابت في '+f);
// siteBase حسب النطاق
const base=url=>{const d=new JSDOM(`<!doctype html><body></body>`,{runScripts:'outside-only',url});const w=d.window;w.eval(cloud.match(/var OFFICIAL=[^]*?window\.__siteBase=siteBase;/)[0]);return w.__siteBase()};
ok(base('https://empirexgame.com/play')==D,'الإنتاج → origin');
ok(base('https://www.empirexgame.com/')==D,'www → الدومين الرسمي');
ok(base('http://localhost:3000/')=='http://localhost:3000','localhost للتطوير');
ok(base('https://empire-x-git-review-auth-multiplayer-check-empire-x3.vercel.app/')=='https://empire-x-git-review-auth-multiplayer-check-empire-x3.vercel.app','معاينة المشروع تبقى على نفسها');
ok(base('https://evil.example.com/')==D,'نطاق غريب → الرسمي (لا تسريب روابط التأكيد)');
ok(base('https://empire-x.evil.com/')==D,'نطاق يشبه الاسم لكن ليس vercel.app → الرسمي');
ok((cloud.match(/siteBase\(\)/g)||[]).length>=6&&cloud.includes('emailRedirectTo'),'الحسابات/OAuth/الاستعادة تستخدم siteBase');
console.log(`DOMAIN: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
