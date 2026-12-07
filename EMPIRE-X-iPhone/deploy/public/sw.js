const V="ex-778ba272";const SHELL=["./","index.html","cloud.js","social.js","ux.css","ux.js","vendor/supabase.js","manifest.webmanifest","icon-192.png","favicon.png"];
self.addEventListener("install",e=>{e.waitUntil(caches.open(V).then(c=>Promise.all(SHELL.map(u=>c.add(u).catch(()=>0)))).then(()=>self.skipWaiting()))});
self.addEventListener("activate",e=>{e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!=V).map(x=>caches.delete(x)))).then(()=>self.clients.claim()))});
self.addEventListener("fetch",e=>{const u=new URL(e.request.url);if(e.request.method!="GET"||u.origin!=location.origin)return;
 if(/\/config\.js$/.test(u.pathname))return;
 if(e.request.mode=="navigate"&&/[?&#](code|access_token|error|type)=/.test(u.search+u.hash))return;
 e.respondWith(fetch(e.request,{cache:"no-cache"}).then(r=>{if(r.ok&&!u.search){const c=r.clone();caches.open(V).then(x=>x.put(e.request,c)).catch(()=>0)}return r}).catch(()=>caches.match(e.request).then(m=>m||caches.match("index.html"))))});
