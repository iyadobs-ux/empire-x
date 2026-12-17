# معاينة محلية لعالم ISO: python3 iso_preview.py LV OUT.png  (يرسم كل المباني بمستوى LV)
import sys,os,asyncio
from playwright.sync_api import sync_playwright
LV=int(sys.argv[1]) if len(sys.argv)>1 else 5; OUT=sys.argv[2] if len(sys.argv)>2 else '/tmp/iso.png'
D=os.path.abspath(os.path.join(os.path.dirname(__file__),'../../deploy/public/v2'))
html="""<body style="margin:0;background:#000"><canvas id=c width=2000 height=1340></canvas><script src="file://%s/iso.js"></script><script>
var I=ISO,g=c.getContext('2d');g.drawImage(I.ground(1,false),0,0);var L=%d;var list=[];Object.keys(I.ENT).concat(Object.keys(I.DEC)).forEach(function(k){list.push(k)});
list.sort(function(a,b){var A=I.ENT[a]||I.DEC[a],B=I.ENT[b]||I.DEC[b];return(A.x+A.y+A.w+A.d)-(B.x+B.y+B.w+B.d)});
list.forEach(function(k){var s=I.sprite(k,L,1);g.drawImage(s.c,s.x,s.y)});</script>"""%(D,LV)
open('/tmp/iso.html','w').write(html)
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--allow-file-access-from-files']);pg=b.new_page(viewport={'width':2000,'height':1340})
    errs=[];pg.on('pageerror',lambda e:errs.append(str(e)));pg.goto('file:///tmp/iso.html');pg.wait_for_timeout(500);pg.screenshot(path=OUT);print('errors',errs);b.close()
