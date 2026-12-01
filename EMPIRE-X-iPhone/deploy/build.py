import re,json,os,pathlib,subprocess,sys
root=pathlib.Path(__file__).resolve().parent.parent
src=root/'src'/'game.html';out=root/'deploy'/'public';out.mkdir(parents=True,exist_ok=True)
B=json.load(open(root/'brand'/'brand.json',encoding='utf-8'));logo=(root/'brand'/'logo.svg').read_text(encoding='utf-8').strip()
site=(os.environ.get('SITE_URL') or B.get('siteUrl') or '').rstrip('/')
subprocess.check_call([sys.executable,str(root/'brand'/'gen_assets.py')])
h=src.read_text(encoding='utf-8')
BR={**B,'logo':logo}
blk=('/*BRAND_BEGIN*/const BRAND=window.EMPIRE_BRAND||'+json.dumps(BR,ensure_ascii=False)+';document.title=BRAND.en+" | "+BRAND.ar;function brandLogo(z){return \'<span style="display:inline-block;width:\'+z+\'px;height:\'+z+\'px;vertical-align:middle">\'+BRAND.logo.replace("<svg ","<svg width=\'100%\' height=\'100%\' ")+"</span>"}/*BRAND_END*/\n')
h=re.sub(r'/\*BRAND_BEGIN\*/.*?/\*BRAND_END\*/\n',lambda m:blk,h,flags=re.S)
src.write_text(h,encoding='utf-8')
def rep(a,b):
    global h
    assert a in h,a[:70];h=h.replace(a,b,1)
ids=re.findall(r'"id":"([a-z]{2})","n":"([^"]+)"',h);seen={};[seen.setdefault(i,n) for i,n in ids]
countries=sorted(seen.items(),key=lambda x:x[1])
title=f"{B['en']} | {B['ar']} — {B['tagEn']}"
img=(site+'/' if site else '')+'og-image.png'
ld=json.dumps({"@context":"https://schema.org","@type":"VideoGame","name":B['en'],"alternateName":B['ar'],"description":B['descEn'],"inLanguage":["ar","en"],"genre":"Strategy","gamePlatform":"Web","applicationCategory":"Game","image":img},ensure_ascii=False)
seo=f'''<title>{title}</title><meta name="description" content="{B['descAr']} | {B['descEn']}"><meta name="application-name" content="{B['en']}"><meta name="apple-mobile-web-app-title" content="{B['en']}">
<link rel="manifest" href="manifest.webmanifest"><meta name="theme-color" content="{B['navy']}"><meta name="apple-mobile-web-app-capable" content="yes"><meta name="mobile-web-app-capable" content="yes"><meta name="apple-mobile-web-app-status-bar-style" content="black-translucent"><link rel="apple-touch-icon" href="apple-touch-icon.png"><link rel="icon" href="favicon.png">
<meta property="og:type" content="website"><meta property="og:site_name" content="{B['en']}"><meta property="og:title" content="{title}"><meta property="og:description" content="{B['descAr']}"><meta property="og:image" content="{img}"><meta property="og:locale" content="ar_SA"><meta property="og:locale:alternate" content="en_US">{('<meta property="og:url" content="%s/"><link rel="canonical" href="%s/">'%(site,site)) if site else ''}
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:title" content="{title}"><meta name="twitter:description" content="{B['descEn']}"><meta name="twitter:image" content="{img}">
<script type="application/ld+json">{ld}</script><script>window.EMPIRE_BRAND={json.dumps(BR,ensure_ascii=False)}</script>'''
h=re.sub(r'<title>.*?</title>(<meta name="application-name"[^>]*>)?',lambda m:seo,h,count=1,flags=re.S)
rep('<script>\n/*BRAND_BEGIN*/','<script id="gamejs" type="text/plain">\n/*BRAND_BEGIN*/') if '<script>\n/*BRAND_BEGIN*/' in h else rep('<script>/*BRAND_BEGIN*/','<script id="gamejs" type="text/plain">/*BRAND_BEGIN*/')
rep('function save(){S.last=Date.now();','function save(){S.last=Date.now();try{window.__cloudSave&&window.__cloudSave()}catch(e){}')
rep('function resetGame(){','function resetGame(){if(window.__cloud)return toast("إعادة التعيين غير متاحة في السيرفر");')
# Phase 2.2/A: descriptive country meta for the picker (same tables as IDL in game.html; no gameplay data)
import re as _re
def _obj(name):
    m=_re.search(r'var '+name+r'=\{(.*?)\};',h,_re.S);assert m,name
    return {(a or b):v for a,b,v in _re.findall(r'(?:"([^"]+)"|([^\s:,{"]+)):"([^"]*)"',m.group(1))}
_CAP=_obj('CAP');_K=_obj('K');_TITLE={c:t for t,cs in _K.items() for c in cs.split()}
_g=_re.search(r'specOf:function\(c\)\{var g=\{(.*?)\};',h,_re.S);assert _g
_SP={c:k for k,cs in _re.findall(r'(\w+):"([^"]*)"',_g.group(1)) for c in cs.split()}
def _hs(x):
    a=7
    for ch in x:a=(a*31+ord(ch))&0xFFFFFFFF
    return a
_D=["food","wood","stone","iron","gold"]
CMETA={c:[_CAP.get(c,n),_TITLE.get(c,"الرئيس"),_SP.get(c,_D[_hs(c)%5])] for c,n in countries}
assert len(CMETA)==len(countries)
tpl=(root/'deploy'/'cloud.template.js').read_text(encoding='utf-8').replace('/*COUNTRIES*/[]',json.dumps([[a,b] for a,b in countries],ensure_ascii=False)).replace('/*CMETA*/{}',json.dumps(CMETA,ensure_ascii=False,separators=(',',':')))
(out/'cloud.js').write_text(tpl,encoding='utf-8')
(out/'social.js').write_text((root/'deploy'/'social.js').read_text(encoding='utf-8'),encoding='utf-8')
import hashlib as _hl
bid=_hl.md5((h+tpl+(root/'deploy'/'social.js').read_text(encoding='utf-8')).encode('utf-8')).hexdigest()[:8]
tail='<script>window.__BUILD="'+bid+'"</script>\n<script src="config.js"></script>\n<script src="vendor/supabase.js"></script>\n<script src="cloud.js"></script>\n<script src="social.js"></script>\n<script>if("serviceWorker" in navigator&&location.protocol.startsWith("http")){var __had=!!navigator.serviceWorker.controller,__rl=false;navigator.serviceWorker.addEventListener("controllerchange",function(){if(__had&&!__rl&&!/access_token|code=|type=|error/.test(location.search+location.hash)){__rl=true;location.reload()}});navigator.serviceWorker.register("sw.js",{updateViaCache:"none"}).then(function(r){try{r.update()}catch(e){}}).catch(function(){})}</script>\n</body>'
assert '</body>' in h;h=h.replace('</body>',tail,1)
(out/'index.html').write_text(h,encoding='utf-8')
(out/'diag.html').write_text((root/'deploy'/'diag.template.html').read_text(encoding='utf-8').replace('{{EN}}',B['en']),encoding='utf-8')
(out/'admin.html').write_text((root/'deploy'/'admin.template.html').read_text(encoding='utf-8').replace('{{EN}}',B['en']).replace('{{AR}}',B['ar']),encoding='utf-8')
man={"name":f"{B['en']} | {B['ar']}","short_name":B['en'],"description":B['descAr'],"lang":"ar","dir":"rtl","start_url":"./","scope":"./","display":"standalone","orientation":"portrait","background_color":B['navy'],"theme_color":B['navy'],"icons":[{"src":"icon-192.png","sizes":"192x192","type":"image/png","purpose":"any"},{"src":"icon-512.png","sizes":"512x512","type":"image/png","purpose":"any maskable"}]}
(out/'manifest.webmanifest').write_text(json.dumps(man,ensure_ascii=False),encoding='utf-8')
import hashlib
ver=hashlib.md5((h+tpl).encode('utf-8')).hexdigest()[:8]
SW=("const V=\"ex-"+ver+"\";const SHELL=[\"./\",\"index.html\",\"cloud.js\",\"social.js\",\"vendor/supabase.js\",\"manifest.webmanifest\",\"icon-192.png\",\"favicon.png\"];\n"
"self.addEventListener(\"install\",e=>{e.waitUntil(caches.open(V).then(c=>Promise.all(SHELL.map(u=>c.add(u).catch(()=>0)))).then(()=>self.skipWaiting()))});\n"
"self.addEventListener(\"activate\",e=>{e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!=V).map(x=>caches.delete(x)))).then(()=>self.clients.claim()))});\n"
"self.addEventListener(\"fetch\",e=>{const u=new URL(e.request.url);if(e.request.method!=\"GET\"||u.origin!=location.origin)return;\n"
" if(/\\/config\\.js$/.test(u.pathname))return;\n"
" if(e.request.mode==\"navigate\"&&/[?&#](code|access_token|error|type)=/.test(u.search+u.hash))return;\n"
" e.respondWith(fetch(e.request,{cache:\"no-cache\"}).then(r=>{if(r.ok&&!u.search){const c=r.clone();caches.open(V).then(x=>x.put(e.request,c)).catch(()=>0)}return r}).catch(()=>caches.match(e.request).then(m=>m||caches.match(\"index.html\"))))});\n")
(out/'sw.js').write_text(SW,encoding='utf-8')
# لوحة الإدارة: تطبيق مستقل تمامًا عن واجهة اللاعبين (يُقدَّم على /admin/ وعلى admin.empirexgame.com)
adir=out/'admin'; adir.mkdir(exist_ok=True)
ajs=''.join((root/'deploy'/'admin'/n).read_text(encoding='utf-8') for n in ('core.js','ops.js','content.js'))
acss=(root/'deploy'/'admin'/'admin.css').read_text(encoding='utf-8')
abid=hashlib.md5((ajs+acss).encode('utf-8')).hexdigest()[:8]
(adir/'admin.js').write_text(ajs,encoding='utf-8'); (adir/'admin.css').write_text(acss,encoding='utf-8')
(adir/'index.html').write_text((root/'deploy'/'admin'/'index.template.html').read_text(encoding='utf-8').replace('{{BUILD}}',abid),encoding='utf-8')
if site:
    (out/'robots.txt').write_text('User-agent: *\nAllow: /\nDisallow: /admin.html\nDisallow: /diag.html\nSitemap: %s/sitemap.xml\n'%site,encoding='utf-8')
    (out/'sitemap.xml').write_text('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>%s/</loc></url></urlset>\n'%site,encoding='utf-8')
print('built',len(countries),'countries;',len(h),'bytes')
# Phase 2.2: self-hosted UI font
import shutil as _sh;_sh.copytree(root/'src'/'fonts',out/'fonts',dirs_exist_ok=True)
